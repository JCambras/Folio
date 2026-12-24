import Foundation
import AVFoundation

struct AudioFixtures {
    // Deterministic tones test elapsed time and clip boundaries, not speech quality.
    static func main() async throws {
        let root = FolioPaths.root
        let a = root.appendingPathComponent("voice-1.aiff")
        let b = root.appendingPathComponent("voice-2.mp3")
        let clip = root.appendingPathComponent("change.mp3")
        let original = try Data(contentsOf:b)
        try original.write(to:clip)
        let block = Block(section:0,lines:[],file:clip,estimate:0)
        let fm = FileManager.default
        let fixedDate = Date(timeIntervalSince1970:1_700_000_000)
        try fm.setAttributes([.modificationDate:fixedDate],ofItemAtPath:clip.path)
        precondition(block.cached)
        // A cancelled task can reuse a previous check but cannot start a new scan.
        let warm = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return block.cached
        }
        let reused = await warm.value
        precondition(reused)
        try Data(repeating:0,count:original.count).write(to:clip)
        try fm.setAttributes([.modificationDate:fixedDate],ofItemAtPath:clip.path)
        precondition(!block.cached)
        try original.write(to:clip,options:.atomic)
        precondition(block.cached)
        try fm.removeItem(at:clip)
        precondition(!block.cached)
        print("PASS unchanged audio reuses validation, changed and missing files do not")
        let fallback = root.appendingPathComponent("decoder-fallback.mp3")
        let unavailable: (URL) throws -> AVAudioFile = { _ in throw FolioError("Native decoder unavailable") }
        let spans = try await FolioAudio.mix([a,b],to:fallback,speed:1,openForInspection:unavailable)
        precondition(spans.count == 2 && abs(spans.reduce(0,+) - 30) < 0.15)
        let inspected = try Data(contentsOf:fallback)
        let silence = root.appendingPathComponent("silent.wav")
        do {
            _ = try await FolioAudio.mix([a,silence],to:fallback,speed:1,openForInspection:unavailable)
            fatalError("Fallback decoder accepted silent audio")
        } catch let error as FolioError {
            precondition(error.message.contains("silent"))
        }
        let retained = try Data(contentsOf:fallback)
        precondition(inspected == retained)
        print("PASS alternate decoder preserves audio checks and the previous master")
        let musical=root.appendingPathComponent("ending.mp3")
        _=try await FolioAudio.mix([a,b],to:musical,speed:1,music:true)
        let length=try FolioAudio.duration(musical)
        precondition(abs(length-30)<0.15)
        print("PASS optional musical ending without runtime drift")
        let master = root.appendingPathComponent("master.mp3")
        precondition(FolioAudio.preferredExtension == "mp3")
        for (seconds, speed) in [(300,1.0),(1200,1.0),(300,1.04)] {
            let files = Array(repeating: [a,b], count: seconds/30).flatMap { $0 }
            let parts = try await FolioAudio.mix(files, to:master, speed:speed)
            let duration = try FolioAudio.duration(master)
            let expected = Double(seconds)/speed
            precondition(parts.count == files.count && parts.allSatisfy { $0 > 0 })
            precondition(abs(duration - expected) < 0.5)
            precondition(abs(duration - parts.reduce(0,+)) < 0.001)
            print(String(format:"MP3 test tones · %d seconds at %.2fx · %.3f seconds measured",seconds,speed,duration))
        }
        let envelope = await FolioAudio.waveform(master, duration: try FolioAudio.duration(master))
        precondition((380...386).contains(envelope.count) && envelope.allSatisfy { $0 > 0.07 && $0 <= 1 })
        print("PASS sequential MP3 waveform with \(envelope.count) measured samples")
        let before = try Data(contentsOf:master)
        for name in ["silent.wav","clipped.wav"] {
            let bad = root.appendingPathComponent(name)
            do {
                _ = try await FolioAudio.mix([a,bad],to:master,speed:1)
                fatalError("Accepted \(name)")
            } catch is FolioError {}
            let retained = try Data(contentsOf:master)
            precondition(retained == before)
        }
        print("PASS silent and clipped sections rejected before replacing a master")
        for pair in [["tail.wav","head.wav"],["voice-1.aiff","quiet.wav"]] {
            let clips = pair.map { root.appendingPathComponent($0) }
            do {
                _ = try await FolioAudio.mix(clips,to:master,speed:1)
                fatalError("Accepted a bad join in \(pair)")
            } catch let error as FolioError {
                precondition(error.message.contains("join"))
            }
            let retained = try Data(contentsOf:master)
            precondition(retained == before)
        }
        print("PASS gaps and abrupt level changes rejected at joins")
        let invalid = root.appendingPathComponent("invalid.mp3")
        try Data([0,1,2,3,4]).write(to:invalid)
        do { _ = try await FolioAudio.mix([invalid],to:master,speed:1); fatalError("Invalid audio accepted") }
        catch is FolioError {}
        let job = Task { try await FolioAudio.mix(Array(repeating:[a,b],count:30).flatMap{$0},to:master,speed:1) }
        try await Task.sleep(nanoseconds:100_000_000)
        job.cancel()
        do { _ = try await job.value; fatalError("Cancellation ignored") }
        catch is CancellationError {}
        let after = try Data(contentsOf:master)
        precondition(before == after)
        print("PASS master timing, malformed input and cancellation without damaging the previous mix")
    }
}
