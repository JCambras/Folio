import Foundation

@main enum CreationChecks {
    static func require(_ condition: Bool, _ message: String) throws {
        if !condition { throw FolioError(message) }
        print("PASS \(message)")
    }
    static func main() async {
        do {
            guard ProcessInfo.processInfo.environment["FOLIO_TEST_ROOT"] != nil,
                  FileManager.default.fileExists(atPath:FolioPaths.root.appendingPathComponent(".isolated").path),
                  ProcessInfo.processInfo.processName == "FolioCreationChecks"
            else { throw FolioError("Use Tests/creation.sh") }
            UserDefaults.standard.set(false,forKey:"useEleven")
            try await timing()
            try await duplicatePages()
            try legacyEvidence()
            try interruptedRequest()
        } catch {
            FileHandle.standardError.write(Data("FAIL \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
    static func interruptedRequest() throws {
        let defaults = UserDefaults.standard
        defaults.set(true,forKey:"useEleven")
        defer { defaults.set(false,forKey:"useEleven") }
        var episode = Episode.demo
        episode.id = UUID()
        episode.sample = false
        let paid = RenderSettings()
        let first = Producer.plan(episode,paid)[0]
        try FileManager.default.createDirectory(at:first.file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try Data("Simulated lost response".utf8).write(to:first.marker)
        try require(Producer.plan(episode,paid)[0].uncertain,"An interrupted paid request needs a billing check")
        episode.draft.sections[0].lines[0].text = "Here is a different opening."
        let revised = Producer.plan(episode,paid)[0]
        try require(first.file != revised.file && revised.uncertain,
                    "Changing the script cannot bypass an unresolved charge")
        var unrelated = episode
        unrelated.id = UUID()
        try require(!Producer.plan(unrelated,paid)[0].uncertain && !Producer.plan(episode,RenderSettings(sample:true))[0].uncertain,
                    "Billing checks stay within the affected project and provider")
        try FileManager.default.copyItem(at:URL(fileURLWithPath:"Assets/demo-0.mp3"),to:first.file)
        try require(!Producer.plan(episode,paid)[0].uncertain,"Valid saved audio resolves an interrupted file move")
    }
    static func legacyEvidence() throws {
        let json = #"[{"label":"page.jpg","text":"Rain","warning":""},{"label":"page.jpg","text":"Snow","warning":""}]"#
        var episode = Episode.demo
        episode.pieces = try JSONDecoder().decode([SourcePiece].self, from: Data(json.utf8))
        let section = SectionDraft(title: "Weather", lines: [], source: "page.jpg")
        episode.draft.sections = [section]
        episode.omissions = ["page.jpg"]
        try require(section.references(in: episode.pieces).isEmpty,
                    "A legacy name alone cannot select between two pages")
        try require(episode.coverageNote?.contains("Ambiguous") == true &&
                    episode.transcript().contains("Ambiguous") && episode.transcript(true).contains("Ambiguous"),
                    "Earlier drafts disclose ambiguous names in Sources and both exports")
        episode.omissions = nil
        try require(episode.transcript().contains("Ambiguous"),
                    "Legacy chapter references remain uncertain even with no known gap")
    }
    static func duplicatePages() async throws {
        let first = SourcePiece(label:"page.jpg", text:String(repeating:"A whale uses echolocation to estimate the distance to moving prey by timing an echo in deep ocean water while hunting in the dark. ", count:6))
        let second = SourcePiece(label:"page.jpg", text:"Gravity in a vacuum accelerates different masses at the same rate. Air resistance changes how a feather falls.")
        let evidence = [first,second]
        var options = Episode.demo.options
        options.seconds = 5
        options.focus = "Gravity in a vacuum"
        let draft = try await Writer.write(sources:evidence,options:options,progress:{_ in})
        let chapter = draft.sections[0]
        try require(ReaderIndex.references(for:chapter,in:evidence) == [second],
                    "The gravity chapter opens only the cited page even with duplicate filenames")
    }
    static func timing() async throws {
        var ep = Episode.demo
        ep.sample = false
        ep.options.seconds = 300
        try ep.save()
        let clip = FolioPaths.root.appendingPathComponent("long.mp3")
        let blocks = [Block(section:0, lines:[], file:clip, estimate:0)]
        let local = RenderSettings(sample:true)
        var finished = false
        do {
            let candidate = try await Producer.master(ep,blocks:blocks,config:local)
            try candidate.save()
            finished = candidate.finished
        } catch let rejection as FolioError {
            guard rejection.message.contains("5:00") else { throw rejection }
        }
        try require(!finished && Episode.library().first?.finished == false,
                    "A 5:38 source exceeding the five-minute limit stays a draft")
        var json = try JSONSerialization.jsonObject(with:JSONEncoder().encode(ep.options)) as! [String:Any]
        json["flexible"] = true
        ep.options = try JSONDecoder().decode(WriteOptions.self,from:JSONSerialization.data(withJSONObject:json))
        let allowed = try await Producer.master(ep,blocks:blocks,config:local)
        try require(allowed.finished && (337...340).contains(allowed.duration),
                    "Take your time can keep a complete 5:38 recording for a five-minute target")
        ep.options.seconds = 2400
        try require(ep.options.limit == 2580, "A flexible 40-minute plan allows at most 43 minutes")
        ep.options.seconds = 92
        ep.options.flexible = false
        let originals = (0..<3).map { Block(section:$0,lines:[],file:URL(fileURLWithPath:"Assets/demo-\($0).mp3"),estimate:0) }
        let tight = try await Producer.master(ep,blocks:originals,config:local)
        try require(tight.duration <= 92 && tight.duration > 90 && tight.marks.count == 3,
                    "Allow for encoder padding without cutting the last chapter")
        ep.options.seconds = 300
        var exact = blocks
        exact[0].file = FolioPaths.root.appendingPathComponent("exact.wav")
        let five = try await Producer.master(ep,blocks:exact,config:local)
        try require((299...300).contains(five.duration), "Five minutes of speech fits after MP3 encoding")
    }
}
