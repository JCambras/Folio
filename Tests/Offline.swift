import Foundation

@main struct OfflineChecks {
    static func main() async throws {
        guard let destination = ProcessInfo.processInfo.environment["FOLIO_TEST_ROOT"],
              destination.hasPrefix("/"), destination.hasSuffix("/fixtures"),
              FolioPaths.root.path == destination,
              FileManager.default.fileExists(atPath: destination + "/.isolated"),
              ProcessInfo.processInfo.environment["FOLIO_READING_MODE"] == "1"
        else { throw FolioError("Use Tests/check.sh to provide an isolated scratch directory.") }
        try await ElevenFixtures.main()
        try await recordingRoundTrip()
        try await PersonaFixtures.main()
        try await WriterFixtures.main()
        try await AudioFixtures.main()
        print("All offline checks passed.")
    }

    /// Use the intercepted transport from check.sh and real encoded clips.
    static func recordingRoundTrip() async throws {
        let preferences = UserDefaults.standard
        preferences.set(true,forKey:"useEleven")
        preferences.set("abc",forKey:"voiceA")
        preferences.set("def",forKey:"voiceB")
        defer {
            for key in ["useEleven","voiceA","voiceB"] { preferences.removeObject(forKey:key) }
        }
        let document = FolioPaths.root.appendingPathComponent("Six receipts.txt")
        let lesson = Episode.demo.pieces[0].text
        try lesson.write(to:document,atomically:true,encoding:.utf8)
        let pages = try await Importer.read(document) { _ in }
        let options = Episode.demo.options
        let draft = try await Writer.write(sources:pages,options:options,progress:{_ in})
        let episode = Episode(pieces:pages,options:options,draft:draft)
        try episode.save()
        let settings = RenderSettings()
        let plan = Producer.plan(episode,settings)
        guard settings.paid, let opening = plan.first else { throw FolioError("Missing fixture plan") }

        VoiceFixtureURLProtocol.seen = []
        VoiceFixtureURLProtocol.responseCode = 503
        do {
            try await Producer.render(opening,settings,solo:false)
            throw FolioError("Expected fixture service failure")
        } catch let error as FolioError {
            guard VoiceFixtureURLProtocol.seen.count == 1, opening.uncertain, !opening.cached else { throw error }
        }
        // Simulate the listener checking the charge and explicitly resuming.
        VoiceFixtureURLProtocol.responseCode = 200
        VoiceFixtureURLProtocol.bytes = try Data(contentsOf:FolioPaths.root.appendingPathComponent("voice-2.mp3"))
        try await Producer.render(opening,settings,solo:false)
        try await Producer.render(opening,settings,solo:false)
        precondition(VoiceFixtureURLProtocol.seen.count == 2 && opening.cached && !opening.uncertain)
        for part in plan { try await Producer.render(part,settings,solo:false) }
        precondition(VoiceFixtureURLProtocol.seen.count == 1 + Set(plan.map(\.file)).count)
        let finished = try await Producer.master(episode,blocks:plan,config:settings)
        try finished.save()
        guard let reopened = Episode.library().first(where: { $0.id == episode.id }),
              let audio = reopened.file, reopened.finished, reopened.duration <= options.limit,
              reopened.draft == draft, reopened.pieces == pages, reopened.marks.count == draft.sections.count,
              try FolioAudio.duration(audio) > 0 else { throw FolioError("Could not reopen the generated episode") }
        print("PASS imported file to saved MP3, single simulated 503, explicit resume and zero repeat requests for cached audio")
    }
}
