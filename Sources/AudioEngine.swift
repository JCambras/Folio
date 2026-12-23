import Foundation
import AVFoundation
import AudioToolbox
import Accelerate
import Darwin

/// The renderer writes to a sibling first. Cancelling a render never damages a
/// previously approved master. Only a single chapter's speech files and a mono
/// PCM stream need to exist at a time.
enum FolioAudio {
    private static let fm = FileManager.default
    private static let sampleRate = 44_100

    static var preferredExtension: String {
        if MediaTool.url != nil { return "mp3" }
        var size: UInt32 = 0
        guard AudioFormatGetPropertyInfo(kAudioFormatProperty_EncodeFormatIDs, 0, nil, &size) == noErr,
              size > 0 else { return "wav" }
        var formats = [UInt32](repeating: 0, count: Int(size)/4)
        guard AudioFormatGetProperty(kAudioFormatProperty_EncodeFormatIDs, 0, nil, &size, &formats) == noErr else { return "wav" }
        return formats.contains(kAudioFormatMPEG4AAC) ? "m4a" : "wav"
    }

    static func duration(_ url: URL) throws -> Double {
        if let file = try? AVAudioFile(forReading: url), file.length > 0 {
            let seconds = Double(file.length) / file.processingFormat.sampleRate
            if seconds.isFinite, seconds > 0 { return seconds }
        }
        // A machine with a restricted Core Audio service can still validate a
        // frame-based MPEG stream. No estimate from nominal bitrate or file size.
        if url.pathExtension.lowercased() == "mp3",
           let data = try? Data(contentsOf: url, options: .mappedIfSafe),
           let info = mpegInfo(data) { return info.seconds }
        throw FolioError("The audio in \(url.lastPathComponent) is missing or unreadable. Recreate this section.")
    }

    private struct MPEG {
        var seconds: Double = 0
        var payload = 0
        var end = 0
        var sampleRate = 0
        var channels = 0
    }

    /// Accept MPEG-1, 2 and 2.5 Layer III with ID3v2 tags and variable bitrates.
    private static func mpegInfo(_ data: Data) -> MPEG? {
        let high = [0,32,40,48,56,64,80,96,112,128,160,192,224,256,320,0]
        let low = [0,8,16,24,32,40,48,56,64,80,96,112,128,144,160,0]
        guard data.count >= 10 else { return nil }
        var pos = 0
        if data.prefix(3) == Data("ID3".utf8) {
            pos = 10 + (6..<10).reduce(0) { ($0 << 7) + Int(data[$1] & 127) }
            if data[5] & 16 != 0 { pos += 10 }
        }
        var result = MPEG()
        var first = true
        while pos + 4 <= data.count {
            let b = data[pos+1], c = data[pos+2], d = data[pos+3]
            if data.count - pos == 128, data[pos..<(pos+3)] == Data("TAG".utf8) { break }
            let version = (b >> 3) & 3, hz = Int((c >> 2) & 3)
            guard data[pos] == 255, b & 224 == 224, (b >> 1) & 3 == 1,
                  version != 1, hz < 3 else { return nil }
            let rate = [44_100, 48_000, 32_000][hz] / (version == 3 ? 1 : version == 2 ? 2 : 4)
            let bitrate = (version == 3 ? high : low)[Int(c >> 4)]
            let size = (version == 3 ? 144_000 : 72_000) * bitrate / rate + Int((c >> 1) & 1)
            let channels = (d >> 6) == 3 ? 1 : 2
            guard bitrate > 0, size >= 8, pos + size <= data.count else { return nil }
            if first {
                first = false
                result.payload = pos
                result.sampleRate = rate
                result.channels = channels
                let side = version == 3 ? (channels == 1 ? 17 : 32) : (channels == 1 ? 9 : 17)
                let at = pos + 4 + (b & 1 == 0 ? 2 : 0) + side
                if at + 4 <= pos + size {
                    let mark = data[at..<(at+4)]
                    if mark == Data("Xing".utf8) || mark == Data("Info".utf8) {
                        pos += size
                        result.payload = pos
                        continue
                    }
                }
            }
            guard rate == result.sampleRate, channels == result.channels else { return nil }
            result.seconds += Double(version == 3 ? 1_152 : 576) / Double(rate)
            pos += size
            result.end = pos
        }
        return result.seconds > 0 ? result : nil
    }

    private static func scratch() throws -> URL {
        let url = fm.temporaryDirectory.appendingPathComponent("FolioAudio-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: url, withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        return url
    }

    private static func run(_ tool: URL, _ arguments: [String], output: FileHandle? = nil,
                            timeout: Double, failure: String) async throws {
        try Task.checkCancellation()
        let p = Process()
        p.executableURL = tool
        p.arguments = arguments
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = output ?? FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        let start = ProcessInfo.processInfo.systemUptime
        do {
            while p.isRunning {
                if ProcessInfo.processInfo.systemUptime - start >= timeout {
                    throw FolioError("The audio renderer timed out. \(failure)")
                }
                try await Task.sleep(nanoseconds: 25_000_000)
            }
        } catch {
            if p.isRunning { p.terminate() }
            throw error
        }
        try Task.checkCancellation()
        guard p.terminationStatus == 0 else { throw FolioError(failure) }
    }

    /// A single sequential decode avoids repeated seeks in long variable-bitrate MP3s.
    /// FFmpeg returns only an RMS envelope. The temporary file never contains speech.
    static func waveform(_ url: URL, duration: Double) async -> [CGFloat] {
        guard let tool = MediaTool.url, duration.isFinite, (0.01...86400).contains(duration),
              let root = try? scratch() else { return [] }
        defer { try? fm.removeItem(at: root) }
        let stats = root.appendingPathComponent("envelope")
        guard fm.createFile(atPath: stats.path, contents: nil),
              let handle = try? FileHandle(forWritingTo: stats) else { return [] }
        defer { try? handle.close() }
        let window = Int(ceil(duration * 12000 / 384))
        let filters = "aformat=channel_layouts=mono,aresample=12000,asetnsamples=n=\(window):p=0,"
            + "astats=metadata=1:reset=1:measure_perchannel=none:measure_overall=RMS_level,"
            + "ametadata=print:key=lavfi.astats.Overall.RMS_level:file=-"
        do {
            try await run(tool, ["-nostdin", "-v", "error", "-i", url.path, "-map", "0:a:0",
                                 "-af", filters, "-f", "null", "-"], output: handle,
                          timeout: max(12, duration / 60), failure: "Couldn’t analyze this recording.")
            let data = try String(contentsOf: stats, encoding: .utf8)
            return data.split(separator: "\n").compactMap { line -> CGFloat? in
                guard line.hasPrefix("lavfi.astats.Overall.RMS_level=") else { return nil }
                let number = line.split(separator: "=").last.flatMap { Double($0) } ?? -80
                return CGFloat(min(1, max(0.065, pow(10, (number + 11) / 31))))
            }
        } catch { return [] }
    }

    /// Copy the audio stream unchanged. Never overwrite the local master or
    /// replace the user's export until the complete tagged file is ready.
    static func exportMP3(_ master: URL, title: String, hosts: String, cover: Data, to destination: URL) async throws {
        guard let tool = MediaTool.url else { throw FolioError("The MP3 helper is missing.") }
        guard master.resolvingSymlinksInPath() != destination.resolvingSymlinksInPath() else {
            throw FolioError("Choose a different location so your original recording stays intact.")
        }
        let root = try scratch()
        defer { try? fm.removeItem(at: root) }
        let image = root.appendingPathComponent("Cover.jpg")
        let tagged = root.appendingPathComponent("Episode.mp3")
        try cover.write(to: image)
        let args = ["-v", "error", "-nostdin", "-i", master.path, "-i", image.path,
                    "-map", "0:a:0", "-map", "1:v:0", "-map_metadata", "-1", "-c", "copy",
                    "-id3v2_version", "3", "-metadata", "title=" + title, "-metadata", "artist=" + hosts,
                    "-metadata", "album=Folio", "-metadata:s:v", "comment=Cover (front)",
                    "-disposition:v:0", "attached_pic", tagged.path]
        try await run(tool, args, timeout: 120, failure: "Couldn’t save the MP3 with its cover. Your recording is still in Episodes.")
        try Task.checkCancellation()
        try Data(contentsOf: tagged, options: .mappedIfSafe).write(to: destination, options: .atomic)
    }

    /// A second path for machines whose higher quality voices are only exposed
    /// through AVFoundation. The audio callback is not guaranteed a main queue.
    private final class SpeechCapture: @unchecked Sendable {
        let path: URL
        private let lock = NSLock()
        private var recording: AVAudioFile?
        private var finished = false
        private var received = false
        @MainActor private var speaker: AVSpeechSynthesizer?
        init(_ path: URL) { self.path = path }

        @MainActor func begin(_ text: String, host: Int, rate: Double) {
            let speech = AVSpeechSynthesizer()
            speaker = speech
            let voices = AVSpeechSynthesisVoice.speechVoices()
                .filter { $0.language.hasPrefix("en") }
                .sorted { $0.quality.rawValue > $1.quality.rawValue }
            let request = AVSpeechUtterance(string: text)
            request.voice = voices.first { $0.gender == (host == 0 ? .male : .female) }
                ?? AVSpeechSynthesisVoice(language: host == 0 ? "en-GB" : "en-US")
            request.rate = AVSpeechUtteranceDefaultSpeechRate * Float(min(1.3, max(0.7, rate)) * 0.95)
            speech.write(request) { [weak self] buffer in self?.consume(buffer) }
        }

        private func consume(_ buffer: AVAudioBuffer) {
            lock.lock()
            defer { lock.unlock() }
            guard !finished else { return }
            guard let part = buffer as? AVAudioPCMBuffer, part.frameLength > 1 else {
                recording?.close()
                finished = true
                return
            }
            do {
                if recording == nil {
                    recording = try AVAudioFile(forWriting: path, settings: part.format.settings,
                                                commonFormat: part.format.commonFormat,
                                                interleaved: part.format.isInterleaved)
                }
                try recording?.write(from: part)
                received = true
            } catch {
                recording?.close()
                finished = true
                received = false
            }
        }

        private func status() -> (Bool, Bool) {
            lock.lock()
            defer { lock.unlock() }
            return (finished, received)
        }

        @MainActor private func stop() {
            speaker?.stopSpeaking(at: .immediate)
            speaker = nil
            lock.lock()
            defer { lock.unlock() }
            if !finished { recording?.close() }
            finished = true
        }

        func render(_ line: String, host: Int, rate: Double) async throws -> Bool {
            try Task.checkCancellation()
            let start = ProcessInfo.processInfo.systemUptime
            await begin(line, host: host, rate: rate)
            do {
                while true {
                    try Task.checkCancellation()
                    let (done, hasSpeech) = status()
                    if done { await stop(); return hasSpeech }
                    let elapsed = ProcessInfo.processInfo.systemUptime - start
                    if (!hasSpeech && elapsed > 7) || elapsed > max(30, Double(line.count) * 0.10) {
                        await stop()
                        return false
                    }
                    try await Task.sleep(nanoseconds: 35_000_000)
                }
            } catch {
                await stop()
                throw error
            }
        }
    }

    /// Runs the macOS speech renderer with private, short-lived input files so
    /// book passages never appear in process arguments. No speech data is sent.
    static func speak(_ lines: [SpokenLine], to url: URL, rate: Double) async throws {
        try Task.checkCancellation()
        guard !lines.isEmpty, rate.isFinite, rate > 0 else { throw FolioError("Add a spoken line to this section.") }
        let dir = try scratch()
        defer { try? fm.removeItem(at: dir) }
        let input = dir.appendingPathComponent("words.txt")
        let wpm = String(Int((145 * min(1.35, max(0.75, rate))).rounded()))
        var pieces: [URL] = []
        let available = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
        let names = Set(available.map(\.name))
        let a = ["Daniel", "Alex", "Aaron", "Oliver", "Eddy"].first(where: names.contains)
        let b = ["Samantha", "Karen", "Moira", "Serena", "Flo"].first(where: names.contains)
        for (index, line) in lines.enumerated() {
            try Task.checkCancellation()
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "[[", with: "").replacingOccurrences(of: "]]", with: "")
            guard !text.isEmpty else { continue }
            try text.write(to: input, atomically: true, encoding: .utf8)
            let out = dir.appendingPathComponent("voice-\(index).aiff")
            let voice = line.host == 0 ? a : b
            var rendered = false
            for candidate in [voice, nil] {
                try Task.checkCancellation()
                if fm.fileExists(atPath: out.path) { try fm.removeItem(at: out) }
                let args = (candidate.map { ["-v", $0] } ?? []) + ["-r", wpm, "-o", out.path, "-f", input.path]
                do {
                    try await run(URL(fileURLWithPath: "/usr/bin/say"), args,
                                  timeout: max(30, Double(text.count) * 0.10),
                                  failure: "Check your installed Mac voices.")
                    if (try duration(out)) > 0.04 { rendered = true; break }
                } catch is CancellationError { throw CancellationError() }
                catch { if candidate == nil { break } }
            }
            if !rendered {
                let retry = dir.appendingPathComponent("voice-\(index).caf")
                let backup = SpeechCapture(retry)
                if try await backup.render(text, host: line.host, rate: rate),
                   (try? duration(retry)) ?? 0 > 0.04 {
                    pieces.append(retry)
                    continue
                }
            }
            guard rendered else {
                throw FolioError("The Mac voice returned no speech. Download an English system voice in Accessibility settings or choose ElevenLabs. Your script is intact.")
            }
            pieces.append(out)
        }
        guard !pieces.isEmpty else { throw FolioError("This section has no spoken text.") }
        _ = try await mix(pieces, to: url, speed: 1)
    }

    // Planning revisits earlier segments before each paid request. Cache only
    // successful scans, never a path alone. A replacement changes the inode,
    // and editing a file then restoring its modification date changes ctime.
    private static let checkedDurations: NSCache<NSString, NSNumber> = {
        let cache = NSCache<NSString, NSNumber>()
        cache.countLimit = 1_024
        return cache
    }()

    private struct RecordingVersion: Equatable {
        let file: String
        let key: NSString

        init(_ url: URL) throws {
            var info = stat()
            guard stat(url.path, &info) == 0, info.st_size > 100 else {
                throw FolioError("No audio returned. Check your voice selection.")
            }
            let modified = info.st_mtimespec, changed = info.st_ctimespec
            file = "\(info.st_dev):\(info.st_ino):\(info.st_size):\(modified.tv_sec):\(modified.tv_nsec)"
            key = "\(file):\(changed.tv_sec):\(changed.tv_nsec)" as NSString
        }
    }

    static func checkedRecordingDuration(_ url: URL) throws -> Double {
        let version = try RecordingVersion(url)
        if let seconds = checkedDurations.object(forKey:version.key) { return seconds.doubleValue }
        let seconds = try validateRecording(url, version:version, cancellable:true)
        checkedDurations.setObject(NSNumber(value:seconds),forKey:version.key)
        return seconds
    }

    // Finish a paid reply already received, even if Stop was pressed during
    // the write. Studio checks cancellation before the next part or the mix.
    static func publishRecording(_ temp: URL, to destination: URL, paid: Bool) throws -> Double {
        let version = try RecordingVersion(temp)
        let seconds = try validateRecording(temp, version:version, cancellable:!paid)
        guard rename(temp.path, destination.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue:errno) ?? .EIO) }
        // A rename can change ctime. Use the version Studio will read.
        if let published = try? RecordingVersion(destination), published.file == version.file {
            checkedDurations.setObject(NSNumber(value:seconds),forKey:published.key)
        }
        return seconds
    }

    private static func validateRecording(_ url: URL, version: RecordingVersion, cancellable: Bool) throws -> Double {
        guard let seconds = try? duration(url), seconds.isFinite, seconds > 0.04 else {
            throw FolioError("No audio returned. Check your voice selection.")
        }
        try inspect(url, spans:[seconds], cancellable:cancellable)
        guard try RecordingVersion(url) == version else { throw FolioError("The recording changed during validation.") }
        return seconds
    }

    /// Core Audio can't open every valid recording on every Mac. The bundled decoder can,
    /// and its plain samples need no system codec.
    private struct Samples {
        let format: AVAudioFormat
        let length: Int64
        private let file: AVAudioFile?
        private let decoded: FileHandle?
        private var read: Int64 = 0
        var position: Int64 { file?.framePosition ?? read }

        init(_ url: URL, cancellable: Bool) throws {
            if let opened = try? AVAudioFile(forReading:url) {
                file = opened
                decoded = nil
                format = opened.processingFormat
                length = opened.length
                return
            }
            let samples = try FolioAudio.decode(url, cancellable:cancellable)
            guard let mono = AVAudioFormat(standardFormatWithSampleRate:Double(sampleRate), channels:1) else {
                throw FolioError("Could not check speech levels.")
            }
            file = nil
            decoded = samples
            format = mono
            length = Int64(try samples.seekToEnd() / 2)
            try samples.seek(toOffset:0)
        }

        mutating func fill(_ buffer: AVAudioPCMBuffer, _ frames: AVAudioFrameCount) throws {
            if let file {
                try file.read(into:buffer, frameCount:frames)
                return
            }
            buffer.frameLength = 0
            guard let data = try decoded?.read(upToCount:Int(frames) * 2), data.count >= 2,
                  let output = buffer.floatChannelData?[0] else { return }
            let count = data.count / 2
            data.withUnsafeBytes { raw in
                guard let input = raw.bindMemory(to:Int16.self).baseAddress else { return }
                var scale = Float(1) / 32_768
                vDSP_vflt16(input, 1, output, 1, vDSP_Length(count))
                vDSP_vsmul(output, 1, &scale, output, 1, vDSP_Length(count))
            }
            buffer.frameLength = AVAudioFrameCount(count)
            read += Int64(count)
        }
    }

    private static func decode(_ url: URL, cancellable: Bool) throws -> FileHandle {
        let failure = FolioError("Cannot check the audio in \(url.lastPathComponent).")
        guard let tool = MediaTool.url else { throw failure }
        let folder = try scratch()
        // The open handle keeps the samples readable after the folder is gone.
        defer { try? fm.removeItem(at:folder) }
        let pcm = folder.appendingPathComponent("levels.pcm")
        let p = Process()
        p.executableURL = tool
        p.arguments = ["-nostdin","-hide_banner","-loglevel","error","-xerror","-y","-protocol_whitelist","file,pipe",
                       "-i",url.path,"-map","0:a:0","-ar",String(sampleRate),"-ac","1","-f","s16le",pcm.path]
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        let deadline = ProcessInfo.processInfo.systemUptime + 300
        while p.isRunning {
            let stopped = cancellable && Task.isCancelled
            if stopped || ProcessInfo.processInfo.systemUptime > deadline {
                p.terminate()
                p.waitUntilExit()
                if stopped { throw CancellationError() }
                throw failure
            }
            usleep(20_000)
        }
        guard p.terminationStatus == 0 else { throw failure }
        return try FileHandle(forReadingFrom:pcm)
    }

    // Check speech before normalization can disguise clipped or missing input.
    // Scan in 100 ms windows to keep memory bounded even for long recordings.
    static func inspect(_ url: URL, spans: [Double] = [], cancellable: Bool = true) throws {
        var audio = try Samples(url, cancellable:cancellable)
        let format = audio.format
        let window = AVAudioFrameCount(max(1, format.sampleRate / 10))
        guard let buffer = AVAudioPCMBuffer(pcmFormat:format, frameCapacity:window) else {
            throw FolioError("Could not check speech levels.")
        }
        var audible = false
        var section = 0, boundary = spans.first ?? .infinity
        var strongest = [Float](repeating:0,count:spans.count)
        var quietSeconds = 0.0
        while audio.position < audio.length {
            if cancellable { try Task.checkCancellation() }
            let remaining = audio.length - audio.position
            try audio.fill(buffer, AVAudioFrameCount(min(Int64(window),remaining)))
            guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
            let count = vDSP_Length(buffer.frameLength)
            var level:Float = 0
            for channel in 0..<Int(format.channelCount) {
                let samples = channels[channel]
                var rms:Float = 0, peak:Float = 0
                vDSP_rmsqv(samples, 1, &rms, count)
                vDSP_maxmgv(samples, 1, &peak, count)
                guard rms.isFinite else { throw FolioError("Invalid audio samples.") }
                level = max(level,rms)
                if peak >= 0.9999 {
                    var clipped = 0
                    for i in 0..<Int(count) {
                        clipped = abs(samples[i]) >= 0.9999 ? clipped + 1 : 0
                        if clipped >= 8 { throw FolioError("The recording clips. Recreate this section at a lower level.") }
                    }
                }
            }
            if level > 0.0001 { audible = true }
            guard !spans.isEmpty else { continue }
            let midpoint = (Double(audio.position) - Double(count)/2) / format.sampleRate
            while section + 1 < spans.count && midpoint >= boundary {
                section += 1
                boundary += spans[section]
            }
            strongest[section] = max(strongest[section],level)
            quietSeconds = level < 0.0001 ? quietSeconds + Double(count)/format.sampleRate : 0
            if quietSeconds >= 3 {
                throw FolioError("Long silence in the mix. Check the speech and joins near " + stamp(midpoint) + ".")
            }
        }
        // Compare the strongest 100 ms of neighboring clips. Normal pauses
        // shouldn't count against a speaker. A tenfold difference is 20 dB.
        for (left,right) in zip(strongest,strongest.dropFirst()) {
            if max(left,right) > 10 * min(left,right) {
                throw FolioError("Unbalanced speech at a join. Check the volume of neighboring sections.")
            }
        }
        guard audible else { throw FolioError("The recording is silent. Recreate this section.") }
    }

    /// Returns measured segment lengths. The sum matches the delivered master,
    /// including the small amount of codec priming in some playback tools.
    static func mix(_ urls: [URL], to url: URL, speed: Double, music: Bool = false) async throws -> [Double] {
        try Task.checkCancellation()
        guard !urls.isEmpty, speed.isFinite, (0.5...2).contains(speed) else {
            throw FolioError("Check the audio inputs and narration speed.")
        }
        let ext = url.pathExtension.lowercased()
        guard ["mp3","m4a","wav","caf"].contains(ext) else {
            throw FolioError("Choose MP3, M4A, WAV or CAF as the audio format.")
        }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temp = url.deletingLastPathComponent().appendingPathComponent(".folio-" + UUID().uuidString + "." + ext)
        defer { try? fm.removeItem(at: temp) }
        for input in urls { try inspect(input) }
        let durations: [Double]
        if let ffmpeg = MediaTool.url {
            durations = try await process(urls, to: temp, speed: speed, executable: ffmpeg, music: music)
        } else if ext == "mp3" {
            durations = try joinCompressed(urls, to: temp)
        } else {
            durations = try nativeMix(urls, to: temp)
        }
        try Task.checkCancellation()
        let total = durations.reduce(0, +)
        let measured = try duration(temp)
        guard measured > 0, total > 0, abs(measured - total) < max(0.25, total * 0.015) else {
            throw FolioError("The audio length failed verification. Keep your cached sections and retry.")
        }
        let spans = durations.map { $0 * measured / total }
        try inspect(temp,spans:spans)
        try Task.checkCancellation()
        guard rename(temp.path, url.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        return spans
    }

    /// Decode only one source at a time and encode the complete programme
    /// exactly once. The short fades remove clicks without deleting phonemes.
    private static func process(_ urls: [URL], to dest: URL, speed: Double, executable: URL, music: Bool) async throws -> [Double] {
        let dir = try scratch()
        defer { try? fm.removeItem(at: dir) }
        let pcm = dir.appendingPathComponent("master.pcm")
        guard fm.createFile(atPath: pcm.path, contents: nil) else { throw FolioError("Unable to create the audio workspace.") }
        let sink = try FileHandle(forWritingTo: pcm)
        defer { try? sink.close() }
        let basic = ["-nostdin","-hide_banner","-loglevel","error","-xerror","-y","-filter_threads","1","-protocol_whitelist","file,pipe"]
        var durations = [Double]()
        var offset: UInt64 = 0
        for url in urls {
            try Task.checkCancellation()
            let sourceDuration = try duration(url)
            var filters = ["aresample=44100","aformat=sample_fmts=fltp:channel_layouts=mono",
                           "highpass=f=55","dynaudnorm=f=180:g=9:p=0.86:m=6:r=0.115:b=1:t=0.005"]
            if abs(speed - 1) > 0.0001 { filters.append("atempo=\(speed)") }
            filters += ["alimiter=limit=0.87:level=0:latency=1", "afade=t=in:d=0.003"]
            let args = basic + ["-i",url.path,"-map","0:a:0","-af",filters.joined(separator: ","),
                                "-ar",String(sampleRate),"-ac","1","-f","s16le","pipe:1"]
            try await run(executable, args, output: sink, timeout: max(45, sourceDuration),
                          failure: "Couldn't decode \(url.lastPathComponent). Check free space and retry this section.")
            let end = try sink.seekToEnd()
            guard end > offset, (end - offset).isMultiple(of: 2) else { throw FolioError("An audio section is empty. Recreate it and try again.") }
            let seconds = Double(end - offset) / Double(sampleRate * 2)
            guard abs(seconds - sourceDuration / speed) < max(0.20, sourceDuration * 0.03) else {
                throw FolioError("A section ended early. Your original audio is still available.")
            }
            try fadeEnd(pcm, end: end, length: end - offset)
            durations.append(seconds)
            offset = end
        }
        try sink.close()
        if music { try addSignature(pcm, bytes:offset) }
        let codec: [String]
        switch dest.pathExtension {
        case "mp3": codec = ["-c:a","libmp3lame","-b:a","128k","-write_xing","1"]
        case "m4a": codec = ["-c:a","aac","-b:a","112k","-movflags","+faststart"]
        default: codec = ["-c:a","pcm_s16le"]
        }
        let args = basic + ["-f","s16le","-ar",String(sampleRate),"-ac","1","-i",pcm.path] + codec + [dest.path]
        try await run(executable, args, timeout: max(60, durations.reduce(0, +)),
                      failure: "Couldn't encode the final episode. Check your available disk space.")
        return durations
    }

    // Original four-note closing motif. It sits quietly under the last phrase
    // and never extends the requested time or changes cached narration.
    private static func addSignature(_ url:URL,bytes:UInt64)throws {
        let count=min(4*sampleRate,Int(bytes/2))
        guard count>sampleRate*3 else{return}
        let file=try FileHandle(forUpdating:url)
        defer {try? file.close()}
        let start=bytes-UInt64(2*count)
        try file.seek(toOffset:start)
        guard var data=try file.read(upToCount:count*2),data.count==count*2 else{throw FolioError("Couldn't read the last phrase for the closing music.")}
        let tones=[(0.0,293.665),(0.43,440.0),(0.93,554.365),(1.55,369.994)]
        data.withUnsafeMutableBytes { raw in
            let audio=raw.bindMemory(to:Int16.self)
            for i in 0..<count {
                let t=Double(i)/Double(sampleRate)
                var signal=0.0
                for (entry,frequency) in tones where t>entry {
                    let dt=t-entry, phase=dt*frequency*2*Double.pi
                    let envelope=(1-exp(-32*dt))*exp(-1.7*dt)
                    signal+=envelope*(sin(phase)+0.23*sin(phase*2.003)+0.05*sin(phase*3.0))
                }
                let fade=min(1,Double(count-1-i)/Double(sampleRate)*3)
                audio[i]=Int16(clamping:Int(audio[i])+Int(810*signal*fade))
            }
        }
        try file.seek(toOffset:start)
        try file.write(contentsOf:data)
    }

    private static func fadeEnd(_ pcm: URL, end: UInt64, length: UInt64) throws {
        let frames = min(160, Int(length / 8))
        guard frames >= 2 else { return }
        let f = try FileHandle(forUpdating: pcm)
        defer { try? f.close() }
        let start = end - UInt64(frames * 2)
        try f.seek(toOffset: start)
        guard var bytes = try f.read(upToCount: frames * 2), bytes.count == frames * 2 else { throw FolioError("The mix was interrupted.") }
        bytes.withUnsafeMutableBytes { raw in
            let samples = raw.bindMemory(to: Int16.self)
            for i in 0..<frames { samples[i] = Int16(Int(samples[i]) * (frames - 1 - i) / frames) }
        }
        try f.seek(toOffset: start)
        try f.write(contentsOf: bytes)
    }

    /// Without a transcoder, preserve original CBR or VBR speech frames. Strip
    /// per-file tags and seek tables so one header cannot hide later chapters.
    private static func joinCompressed(_ urls: [URL], to url: URL) throws -> [Double] {
        guard fm.createFile(atPath: url.path, contents: nil) else { throw FolioError("Can't write the MP3.") }
        let out = try FileHandle(forWritingTo: url)
        defer { try? out.close() }
        var lengths: [Double] = []
        var format: MPEG?
        for u in urls {
            try Task.checkCancellation()
            let data = try Data(contentsOf: u, options: .mappedIfSafe)
            guard let m = mpegInfo(data), format == nil || (format?.sampleRate == m.sampleRate && format?.channels == m.channels) else {
                throw FolioError("This audio needs the MP3 encoder. Try M4A or WAV for this mix.")
            }
            format = m
            try out.write(contentsOf: data[m.payload..<m.end])
            lengths.append(m.seconds)
        }
        return lengths
    }

    /// Fallback for Macs without an external encoder. Keep native timing and
    /// report it exactly rather than accelerating speech or adding silence.
    private static func nativeMix(_ urls: [URL], to url: URL) throws -> [Double] {
        let aac = url.pathExtension == "m4a"
        var settings: [String: Any] = [AVFormatIDKey: aac ? kAudioFormatMPEG4AAC : kAudioFormatLinearPCM,
                                       AVSampleRateKey: Double(sampleRate), AVNumberOfChannelsKey: 1]
        if aac { settings[AVEncoderBitRateKey] = 96_000 }
        else { settings[AVLinearPCMBitDepthKey] = 16 }
        let out = try AVAudioFile(forWriting: url, settings: settings)
        defer { out.close() }
        var spans: [Double] = []
        for path in urls {
            try Task.checkCancellation()
            let source = try AVAudioFile(forReading: path)
            let fmt = source.processingFormat
            guard let input = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 8192),
                  let buffer = AVAudioPCMBuffer(pcmFormat: out.processingFormat, frameCapacity: 8192),
                  let converter = AVAudioConverter(from: fmt, to: out.processingFormat) else {
                throw FolioError("This Mac cannot convert the audio format.")
            }
            var peak: Float = 0, energy: Double = 0, count = 0
            while true {
                try Task.checkCancellation()
                let remaining = source.length - source.framePosition
                guard remaining > 0 else { break }
                try source.read(into: input, frameCount: UInt32(min(Int64(input.frameCapacity), remaining)))
                guard input.frameLength > 0 else { break }
                guard let samples = input.floatChannelData else { throw FolioError("Missing speech samples.") }
                for c in 0..<Int(fmt.channelCount) {
                    for i in 0..<Int(input.frameLength) {
                        let value = samples[c][i]
                        peak = max(peak, abs(value))
                        energy += Double(value * value)
                        count += 1
                    }
                }
            }
            guard count > 0, peak > 0 else { throw FolioError("The recording is silent.") }
            source.framePosition = 0
            let gain = min(6, 0.87 / peak, 0.115 / Float(sqrt(energy / Double(count))))
            let estimate = Int(Double(source.length) * Double(sampleRate) / fmt.sampleRate)
            var written = 0
            while true {
                try Task.checkCancellation()
                var conversionError: NSError?
                var readError: Error?
                let status = converter.convert(to: buffer, error: &conversionError) { packets, flag in
                    do {
                        let remaining = source.length - source.framePosition
                        if remaining <= 0 { flag.pointee = .endOfStream; return nil }
                        let n = min(Int64(packets), Int64(input.frameCapacity), remaining)
                        try source.read(into: input, frameCount: UInt32(n))
                        if input.frameLength > 0 { flag.pointee = .haveData; return input }
                    } catch { readError = error }
                    flag.pointee = .endOfStream
                    return nil
                }
                if let error = readError { throw error }
                if let error = conversionError { throw error }
                if status == .error { throw FolioError("Audio conversion failed.") }
                if buffer.frameLength > 0, let samples = buffer.floatChannelData?[0] {
                    for i in 0..<Int(buffer.frameLength) {
                        let pos = written + i
                        let edge = min(140, pos, max(0, estimate - pos - 1))
                        samples[i] = max(-0.9, min(0.9, samples[i] * gain * Float(edge) / 140))
                    }
                    try out.write(from: buffer)
                    written += Int(buffer.frameLength)
                }
                if status == .endOfStream || buffer.frameLength == 0 { break }
            }
            guard written > 0, abs(written - estimate) < max(2000, estimate / 100) else {
                throw FolioError("The audio segment could not be decoded completely.")
            }
            spans.append(Double(written) / Double(sampleRate))
        }
        return spans
    }
}
