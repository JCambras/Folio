import Foundation

@main struct OfflineChecks {
    static func main() async throws {
        guard let destination = ProcessInfo.processInfo.environment["FOLIO_TEST_ROOT"],
              destination.hasPrefix("/"), destination.hasSuffix("/fixtures"),
              FolioPaths.root.path == destination,
              FileManager.default.fileExists(atPath: destination + "/.isolated"),
              ProcessInfo.processInfo.environment["FOLIO_READING_MODE"] == "1"
        else { throw FolioError("Use Tests/check.sh to provide an isolated scratch directory.") }
        try DirectionFixtures.main()
        try await ElevenFixtures.main()
        try await PaceFixtures.main()
        try await recordingRoundTrip()
        try await PersonaFixtures.main()
        try editedGuide()
        try await WriterFixtures.main()
        try await DeeperFixtures.main()
        try await EvidenceFixtures.main()
        try await AudioFixtures.main()
        print("All offline checks passed.")
    }

    static func editedGuide() throws {
        let river = SectionDraft(title:"Rivers",
            lines:[SpokenLine(host:0,text:"The river carries sediment from the mountains to the ocean.")],
            source:"R", keyIdea:"Rivers carry sediment.", recall:"What flows downstream?\nAnswer — Water")
        let island = SectionDraft(title:"Islands",
            lines:[SpokenLine(host:0,text:"Volcanoes form islands as lava cools under the sea.")],
            source:"I", keyIdea:"Volcanoes can form islands.", recall:"What forms islands?\nAnswer — Volcanoes")
        let glacier = SectionDraft(title:"Glaciers",
            lines:[SpokenLine(host:0,text:"A glacier carves deep valleys through the rock as it moves.")],
            source:"G", keyIdea:"Ice shapes valleys.", recall:"What freezes into ice?\nAnswer — water")
        var draft = Draft(title:"Landforms", sections:[river,island,glacier],
                          takeaways:["Old guide"], quiz:["Volcanoes"], notice:"")
        draft.removeChapter(at:1)
        let fresh = Writer.guide(for:[river,glacier])
        precondition(draft.takeaways == ["Rivers carry sediment.","Ice shapes valleys."])
        precondition(draft.takeaways == fresh.takeaways && draft.quiz == fresh.quiz)
        let answers = draft.quiz.compactMap { $0.components(separatedBy:"Answer — ").last?.lowercased() }
        precondition(answers.count == 3 && Set(answers).count == 3 && answers.first == "water")
        precondition(!draft.quiz.joined().lowercased().contains("volcano"))

        let json = """
        {"title":"Landforms","notice":"","sections":[
            {"title":"Rivers","lines":[],"source":"R"},
            {"title":"Islands","lines":[],"source":"I"},
            {"title":"Glaciers","lines":[],"source":"G"}],
        "takeaways":["Sediment","Lava","Ice"],"quiz":["River?","Island?","Glacier?"]}
        """
        let saved = try JSONDecoder().decode(Draft.self,from:Data(json.utf8))
        var legacy = saved
        legacy.removeChapter(at:1)
        precondition(legacy.takeaways == ["Sediment","Ice"] && legacy.quiz == ["River?","Glacier?"])
        var repeated = saved
        repeated.sections[0].lines = river.lines
        let retained = repeated.sections[0]
        repeated.removeChapter(at:1)
        precondition(repeated.quiz.count == 3 && Writer.isSupplement(repeated.quiz[2]))
        repeated.removeChapter(at:1)
        precondition(repeated.sections == [retained] && repeated.quiz.first == "River?")
        precondition(repeated.takeaways == ["Sediment"] && !repeated.quiz.contains("Glacier?"))
        var sparse = saved
        sparse.takeaways = ["Lava"]
        sparse.quiz = ["Island?"]
        sparse.removeChapter(at:1)
        precondition(sparse.takeaways == ["Rivers","Glaciers"])
        precondition(sparse.quiz.count == 2 && sparse.quiz[0].contains("Rivers") && sparse.quiz[1].contains("Glaciers"))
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
        guard settings.paid, let opening = plan.first,
              let next = plan.dropFirst().first(where:{ $0.file != opening.file }) else {
            throw FolioError("Expected two distinct fixture requests")
        }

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
        let silence = try Data(contentsOf:FolioPaths.root.appendingPathComponent("silent.mp3"))
        VoiceFixtureURLProtocol.bytes = silence
        do {
            try await Producer.render(opening,settings,solo:false)
            throw FolioError("A silent response was published")
        } catch let error as FolioError {
            guard error.message.contains("silent"), VoiceFixtureURLProtocol.seen.count == 2,
                  FileManager.default.fileExists(atPath:opening.marker.path),
                  !FileManager.default.fileExists(atPath:opening.file.path), opening.uncertain else { throw error }
        }
        try silence.write(to:opening.file)
        precondition(!opening.cached && opening.uncertain)
        VoiceFixtureURLProtocol.bytes = try Data(contentsOf:FolioPaths.root.appendingPathComponent("voice-2.mp3"))
        let stopped = Task {
            VoiceFixtureURLProtocol.cancelAfterWrite = true
            defer { VoiceFixtureURLProtocol.cancelAfterWrite = false }
            try await Producer.render(opening,settings,solo:false)
            precondition(Task.isCancelled && opening.cached && !opening.uncertain)
            try await Producer.render(next,settings,solo:false)
        }
        do { try await stopped.value; fatalError("Recording continued after Stop") }
        catch is CancellationError {}
        precondition(opening.cached && !FileManager.default.fileExists(atPath:opening.marker.path))
        precondition(VoiceFixtureURLProtocol.seen.count == 3 && !next.cached)
        try await Producer.render(opening,settings,solo:false)
        precondition(VoiceFixtureURLProtocol.seen.count == 3 && opening.cached && !opening.uncertain)
        print("PASS a late stop keeps the valid paid reply, skips the next request and reuses the recording")
        for part in plan { try await Producer.render(part,settings,solo:false) }
        precondition(VoiceFixtureURLProtocol.seen.count == 2 + Set(plan.map(\.file)).count)
        let finished = try await Producer.master(episode,blocks:plan,config:settings)
        try finished.save()
        guard let reopened = Episode.library().first(where: { $0.id == episode.id }),
              let audio = reopened.file, reopened.finished, reopened.duration <= options.limit,
              reopened.draft == draft, reopened.pieces == pages, reopened.marks.count == draft.sections.count,
              try FolioAudio.duration(audio) > 0 else { throw FolioError("Could not reopen the generated episode") }
        try await selectiveRecording(settings)
        print("PASS imported file to saved MP3, single simulated 503, explicit resume and zero repeat requests for cached audio")
    }

    // The script preview and a saved revision should agree, even though they
    // read their audio from different edition directories.
    static func selectiveRecording(_ settings: RenderSettings) async throws {
        var episode = Episode.demo
        episode.sample = false
        for i in episode.draft.sections.indices {
            episode.draft.sections[i].lines = [SpokenLine(host:0,text:"Chapter \(i + 1).")]
        }
        let initial = Producer.plan(episode,settings)
        for block in initial { try await Producer.render(block,settings,solo:false) }
        let original = try await Producer.master(episode,blocks:initial,config:settings)
        try original.save()
        let originalBytes = try Data(contentsOf:original.file!)
        VoiceFixtureURLProtocol.seen = []
        var edited = original
        edited.draft.sections[1].lines[0].text = "A revised middle."
        let review = Producer.review(Producer.plan(edited,settings))
        precondition(review.pending.map(\.section) == [1] && review.credits == 17)
        precondition(abs(review.savedSeconds - 26) < 0.25 && VoiceFixtureURLProtocol.seen.isEmpty)
        precondition(review.summary.contains("0:26") && review.details[1].contains("Record · 17 credits"))
        precondition(review.details[0].contains("Reuse") && review.details[2].contains("Reuse"))
        UserDefaults.standard.set("alternate",forKey:"voiceA")
        precondition(Producer.review(Producer.plan(edited,RenderSettings())).pending.count == 3)
        UserDefaults.standard.set(settings.a,forKey:"voiceA")
        let revision = try original.revision(edited.draft)
        let plan = Producer.plan(revision,settings)
        for block in plan { try await Producer.render(block,settings,solo:false) }
        precondition(VoiceFixtureURLProtocol.seen.count == 1 && Producer.review(plan).credits == 0)
        let finished = try await Producer.master(revision,blocks:plan,config:settings)
        precondition(finished.marks.count == 3 && finished.finished)
        try FileManager.default.removeItem(at:plan[1].file)
        let missing = Producer.review(plan + [plan[1]])
        precondition(missing.pending.count == 1 && missing.credits == 17)
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await Producer.render(plan[1],settings,solo:false)
        }
        do { try await cancelled.value; fatalError("Cancelled regeneration proceeded") }
        catch is CancellationError {}
        precondition(VoiceFixtureURLProtocol.seen.count == 1)
        let retained = try Data(contentsOf:original.file!)
        precondition(retained == originalBytes)
        print("PASS script preview, one simulated request for an edited chapter and a checked mix with the original intact")
        try await otherCuts(of:original,settings:settings)
    }

    static func otherCuts(of original: Episode, settings: RenderSettings) async throws {
        var cut = Episode(pieces:original.pieces,options:original.options,draft:original.draft)
        cut.draft.sections.removeLast()
        cut.draft.sections[1].lines[0].text = "A revised middle."
        precondition(Producer.review(Producer.plan(cut,settings)).reusable == 0)
        cut.originalID = original.episodeID
        try cut.save()
        let plan = Producer.plan(cut,settings)
        let review = Producer.review(plan)
        precondition(review.reusable == 1 && review.pending.map(\.section) == [1] && review.credits == 17)
        cut.repairedPassageID = UUID()
        precondition(Producer.review(Producer.plan(cut,settings)).reusable == 1)
        UserDefaults.standard.set("alternate",forKey:"voiceA")
        precondition(Producer.review(Producer.plan(cut,RenderSettings())).pending.count == 2)
        UserDefaults.standard.set(settings.a,forKey:"voiceA")

        let prior = Producer.plan(original,settings)
        try Data().write(to:prior[1].marker)
        try FileManager.default.removeItem(at:prior[1].file)
        precondition(Producer.review(Producer.plan(cut,settings)).pending.first?.uncertain == true)
        VoiceFixtureURLProtocol.seen = []
        for block in plan { try await Producer.render(block,settings,solo:false) }
        let finished = try await Producer.master(cut,blocks:plan,config:settings)
        precondition(VoiceFixtureURLProtocol.seen.count == 1 && finished.marks.count == 2)
        precondition(!FileManager.default.fileExists(atPath:plan[0].file.path))
        precondition(FileManager.default.fileExists(atPath:prior[1].marker.path))
        try Data("broken".utf8).write(to:prior[0].file)
        precondition(Producer.review(Producer.plan(cut,settings)).pending.map(\.section) == [0])
        print("PASS other cuts reuse only intact matching paid audio and preserve unresolved charges")
    }
}
