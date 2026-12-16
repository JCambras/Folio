// Standalone, offline integration fixture. Use a dedicated absolute FOLIO_TEST_ROOT.
// First run with FOLIO_READING_MODE=1 to write native episodes and voices.json.
// Provide WAV speech at each row's target (or supply already assembled block WAVs).
// A second run with --mix renders MP3s and measures both final cuts.
import Foundation

@main
struct LongCut {
    private struct VoiceJob: Codable, Equatable {
        let host: Int
        let text: String
        let target: String
        let block: String
    }
    private struct Project: Codable {
        let id: String
        let seconds: Int
        let words: Int
    }

    private static let fm = FileManager.default
    private static let settings = RenderSettings(sample: true)
    private static let root = FolioPaths.root
    private static let voices = root.appendingPathComponent("voices.json")
    private static let projects = root.appendingPathComponent("projects.json")

    private static var material: [SourcePiece] {
        // This synthetic series intentionally repeats some sentences and changes
        // others by one number. It exercises de-duplication and source mapping.
        (1...50).map { id -> SourcePiece in
            let x = 10 + id
            let text = """
            Bicycle \(id) had a starting price of \(x*100) dollars. During a promotion its store manager cut its original price by ten percent.
            The discount on this particular model was \(x*10) dollars. The reduced price on the replacement sticker was \(x*90) dollars.
            Sales staff expected this experiment to be short. A few days later, a new order arrived and the owner restored the previous price of \(x*100) dollars.
            A customer guessed that the new price could be reversed by adding ten percent of \(x*90) dollars.
            If that customer were right, the two transactions would cancel. Instead, the second transaction would only add \(x*9) dollars.
            The restored total using this approach would be \(x*99) dollars. One tenth of the original discount would be missing, in this case \(x) dollars.
            That is why the starting price matters when comparing discounts and increases. A larger starting value means each percentage point is worth more actual cash.
            Another option is to record the original discount as a dollar value of \(x*10). To reverse the promotion the manager could choose this figure without calculating a new percentage.
            """
            return SourcePiece(label:"Sample · p. \(id)", text:text)
        }
    }

    private static func jobs(_ episodes: [Episode]) throws -> [VoiceJob] {
        let targets = root.appendingPathComponent("utterances",isDirectory:true)
        try fm.createDirectory(at:targets,withIntermediateDirectories:true)
        var result = [VoiceJob]()
        for ep in episodes {
            for block in Producer.plan(ep,settings) {
                try fm.createDirectory(at:block.file.deletingLastPathComponent(),withIntermediateDirectories:true)
                for line in block.lines {
                    let name = String(format:"%04d.wav",result.count+1)
                    result.append(VoiceJob(host:line.host, text:line.text,
                                           target:targets.appendingPathComponent(name).path,
                                           block:block.file.path))
                }
            }
        }
        return result
    }

    private static func prepare() async throws {
        guard !fm.fileExists(atPath:voices.path) && !fm.fileExists(atPath:projects.path) else {
            throw FolioError("An existing plan was found. Choose a fresh test root or run --mix.")
        }
        let pieces = material
        var cuts = [Episode]()
        for seconds in [300,1200] {
            let options = WriteOptions(seconds:seconds,focus:"",style:"Conversation",level:"Everyday",
                                       solo:false,hostA:"Sara",hostB:"Kelly",persona:"")
            let draft = try await Writer.write(sources:pieces,options:options) { _ in }
            let episode = Episode(pieces:pieces,options:options,draft:draft,sample:false)
            guard episode.words > 0, episode.draft.quiz.count == 3, !episode.sample,
                  !episode.draft.sections.contains(where: {$0.source.isEmpty}),
                  Set(draft.sections.flatMap(\.lines).map(\.host)) == [0,1] else {
                throw FolioError("Missing script, questions, source references, or speaker assignments.")
            }
            try episode.save()
            cuts.append(episode)
            print("Prepared \(seconds)s · \(episode.words) words · \(episode.draft.sections.count) chapters · \(episode.dir.path)")
        }
        guard cuts[0].pieces == cuts[1].pieces, cuts[0].words < cuts[1].words else {
            throw FolioError("The two cuts must use identical sources at different lengths.")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting=[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        try encoder.encode(cuts.map { Project(id:$0.id.uuidString,seconds:$0.options.seconds,words:$0.words) }).write(to:projects,options:.atomic)
        let queue = try jobs(cuts)
        try encoder.encode(queue).write(to:voices,options:.atomic)
        print("Queued \(queue.count) utterances · \(Set(queue.map(\.block)).count) blocks · \(voices.path)")
    }

    private static func mix() async throws {
        guard FolioAudio.preferredExtension == "mp3" else {
            throw FolioError("Place the bundled ffmpeg next to this test executable.")
        }
        let index = try JSONDecoder().decode([Project].self, from:Data(contentsOf:projects))
        let queue = try JSONDecoder().decode([VoiceJob].self, from:Data(contentsOf:voices))
        let saved = Episode.library()
        let cuts = try index.map { project -> Episode in
            guard let ep=saved.first(where:{$0.id.uuidString == project.id}), ep.words==project.words,
                  ep.options.seconds==project.seconds, !ep.sample else {
                throw FolioError("The planned episode could not be reloaded.")
            }
            return ep
        }
        guard cuts.map(\.options.seconds) == [300,1200], cuts[0].pieces == cuts[1].pieces, try jobs(cuts) == queue else {
            throw FolioError("The episode or its speech plan changed before mixing.")
        }
        var row = 0
        var report = [String]()
        for episode in cuts {
            let plan = Producer.plan(episode,settings)
            for block in plan {
                let voices = queue[row..<(row + block.lines.count)].map { URL(fileURLWithPath:$0.target) }
                row += block.lines.count
                if !block.cached {
                    guard let missing = voices.first(where:{ !fm.fileExists(atPath:$0.path) }) else {
                        _ = try await FolioAudio.mix(voices,to:block.file,speed:1.0)
                        continue
                    }
                    throw FolioError("Missing \(missing.path). Supply utterances or the completed block WAV.")
                }
                _ = try FolioAudio.duration(block.file)
            }
            let master = try await Producer.master(episode,blocks:plan,config:settings)
            try master.save()
            guard let track=master.file, track.pathExtension=="mp3", master.finished,
                  master.marks.count==master.draft.sections.count,
                  master.marks.first==0, master.marks == master.marks.sorted(),
                  master.duration > (master.marks.last ?? 0), master.spent==0 else {
                throw FolioError("Invalid final MP3, chapter offsets, or credit usage.")
            }
            let duration = try FolioAudio.duration(track)
            let delta = duration - Double(episode.options.seconds)
            let summary = String(format:"%ds requested · %.3fs measured · %+.3fs · %d chapters · %@",
                                 episode.options.seconds,duration,delta,master.marks.count,
                                 master.timeNote ?? "within tolerance")
            print(summary)
            print(track.path)
            report += [summary,track.path]
        }
        try report.joined(separator:"\n").write(to:root.appendingPathComponent("measurements.txt"),atomically:true,encoding:.utf8)
    }

    static func main() async {
        do {
            guard let isolatedRoot=ProcessInfo.processInfo.environment["FOLIO_TEST_ROOT"], isolatedRoot.hasPrefix("/"), !settings.paid else {
                throw FolioError("Set FOLIO_TEST_ROOT to a dedicated absolute scratch directory.")
            }
            if CommandLine.arguments.contains("--mix") { try await mix() }
            else { try await prepare() }
        } catch {
            FileHandle.standardError.write(Data(("LongCut failed. "+error.localizedDescription+"\n").utf8))
            exit(1)
        }
    }
}
