import AppKit
import CoreText
import SwiftUI
import Vision

/// Exercise the actual views with synthetic projects, independent of the user's
/// episodes and credentials. No screenshots of the Mac desktop are taken.
@main @MainActor
enum SceneChecks {
    static let scenes = ["studio", "producer", "ask", "bookshelf", "loaded", "hosts", "player", "reader", "library", "options"]
    static let tabs = ["reader":"Transcript", "guide":"Guide", "sources":"Sources", "chapters":"Chapters"]
    static let sizes = [(1110, 738), (800, 628)]

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task {
            do {
                try await render()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data(("Folio scenes failed: \(error)\n").utf8))
                exit(1)
            }
        }
        app.run()
    }

    static func render() async throws {
        guard CommandLine.arguments.count >= 2,
              ProcessInfo.processInfo.environment["FOLIO_TEST_ROOT"] != nil,
              FileManager.default.fileExists(atPath:FolioPaths.root.appendingPathComponent(".isolated").path),
              Bundle.main.bundleIdentifier != "com.cambras.folio.studio"
        else { throw FolioError("Use Tests/Scenes/render.sh for an isolated run.") }

        let out = URL(fileURLWithPath:CommandLine.arguments[1], isDirectory:true)
        let selected = CommandLine.arguments.count > 2 ? Array(CommandLine.arguments.dropFirst(2)) : scenes
        let allowed = scenes + ["docked", "browsing", "host-start", "cover", "guide", "chapters", "sources", "script", "working", "welcome"]
        guard selected.allSatisfy(allowed.contains) else { throw FolioError("Choose from \(allowed.joined(separator:", ")).") }
        let preferences = UserDefaults.standard
        let domain = "FolioScenes"
        guard ProcessInfo.processInfo.processName == domain else { throw FolioError("Expected the dedicated FolioScenes executable.") }
        preferences.removePersistentDomain(forName:domain)
        defer { preferences.removePersistentDomain(forName:domain) }
        preferences.set(false,forKey:"useEleven")

        print("Creating isolated studio…"); fflush(stdout)
        let vm = Studio()
        guard vm.showFirstEpisodeGuide else { throw FolioError("Fresh Studio should offer a first episode guide") }
        for (width, height) in sizes {
            let size = NSSize(width:CGFloat(width), height:CGFloat(height))
            try await capture(RootView(vm:vm).frame(width:size.width, height:size.height), size:size,
                              destination:out.appendingPathComponent("first-episode-\(width).png"), settle:.milliseconds(120))
        }
        vm.skipFirstEpisodeGuide()
        guard !vm.showFirstEpisodeGuide, !Studio().showFirstEpisodeGuide, vm.page == .create else {
            throw FolioError("Skip should leave Studio ready to use and survive reopening")
        }
        preferences.removePersistentDomain(forName:domain)
        print("PASS first episode guide can be skipped permanently")
        var demo = Episode.demo
        demo.duration = 92
        demo.marks = [0, 30, 62]
        demo.position = 37
        demo.voiceNote = "Folio Originals"
        demo.created = Date(timeIntervalSince1970:1737460800)
        let audio = FolioPaths.root.appendingPathComponent("Lesson.mp3")
        let clips = (0...2).map { URL(fileURLWithPath:"Assets/demo-\($0).mp3") }
        let lengths = try await FolioAudio.mix(clips, to: audio, speed: 1)
        demo.duration = lengths.reduce(0,+)
        demo.marks = [0, lengths[0], lengths[0]+lengths[1]]
        let peaks = await FolioAudio.waveform(audio, duration: demo.duration)
        precondition(peaks.count > 300)
        try attachClip(audio,to:&demo)
        try await verifyOfflineEpisode(demo)
        preferences.removePersistentDomain(forName:domain)
        try await verifyStudio(demo, out: out)
        try await verifyInterruptedBrief()
        try await verifyProducerPlan()
        try await verifyAskImport()
        try await verifyClaimReview()
        try await verifyLongEpisode()
        try await verifyBilling()
        try await verifyStaleEditionWrites()
        try await verifyDeeper(demo)
        try await verifyPDFCoverage()
        try await verifyRemovedGap()
        try await verifySameNamedGaps()
        try await verifySavedGapRepair(demo)
        try await verifyExplanations(demo)
        vm.current = demo
        vm.script = demo.draft
        vm.deck.duration = demo.duration
        vm.deck.elapsed = demo.position
        vm.deck.peaks = peaks
        vm.deck.title = demo.draft.title

        var shelf = [Episode]()
        let titles = ["Why the sky is blue", "A pocket guide to the tides", "The clock inside a sunflower"]
        for (index, title) in titles.enumerated() {
            var book = demo
            book.id = UUID(uuidString:"97D60E0\(index)-8BA0-48B4-A94F-2FAACBF3D01C")!
            book.created = demo.created.addingTimeInterval(86400 * Double(index+1))
            book.draft.title = title
            book.sample = false
            book.jacketID = "press/\(index+1)/\(book.id.uuidString)"
            book.filename = nil
            book.voiceNote = "Mac voices"
            book.options.seconds = 600
            book.duration = index == 2 ? 0 : 600
            book.position = index == 1 ? 162 : 0
            if index != 2 { try attachClip(audio,to:&book) }
            shelf.append(book)
        }
        vm.library = shelf.reversed() + [demo]

        guard Mona.isAvailable else { throw FolioError("The interface must load its own typeface") }
        try await verifyTypeAndFolds()
        print("Rendering scenes…"); fflush(stdout)
        let trees = try samplePDF()
        let preview = await SourcePreview.load(trees)
        precondition(preview.detail == "2 pages" && preview.image?.width == 120)
        let notes = await SourcePreview.load(InputItem(label: "Notes", body: "A three-word idea."))
        precondition(notes.detail == "3 words")
        let recording = await SourcePreview.load(InputItem(label: "Recording", url: audio))
        precondition(recording.detail == stamp(demo.duration))
        print("PASS local two-page PDF thumbnail, pasted word count and audio duration")
        let references = selected.contains("hosts") ? try hostTranscripts() : []
        for scene in selected {
            preferences.set(tabs[scene] != nil,forKey:"readerOpen")
            preferences.set(tabs[scene] ?? "Transcript",forKey:"readerTab")
            if vm.docked { vm.expandPlayer() }
            vm.items = []
            vm.creationMode = scene == "producer" ? .producer : .quick
            vm.loading = ""
            vm.library = scene == "welcome" ? [] : shelf.reversed() + [demo]
            switch scene {
            case "producer", "loaded", "cover", "docked", "browsing":
                vm.jacket.printID = UUID(uuidString:"2EFD90E4-AE21-4062-972C-0BEC2513D0B1")!
                vm.jacket.palette = 1
                vm.page = .create
                vm.items = [trees]
                if scene == "docked" || scene == "browsing" {
                    vm.pick(demo)
                    guard vm.deck.player != nil else { throw FolioError(vm.problem ?? "The local player was not ready.") }
                    vm.deck.seek(37)
                    let player = vm.deck.player
                    vm.openEpisodes()
                    precondition(vm.docked && vm.page == .library && vm.deck.player === player)
                    vm.home()
                    precondition(vm.docked && vm.page == .create && vm.deck.elapsed == 37)
                    vm.pick(demo)
                    precondition(!vm.docked && vm.page == .play && vm.deck.player === player)
                    vm.home()
                    precondition(vm.items.first?.id == trees.id && vm.docked)
                    if scene == "browsing" { vm.openEpisodes() }
                    vm.deck.peaks = peaks
                }
            case "player", "reader", "guide", "sources", "chapters":
                if scene == "player" {
                    // The accessibility slider can update while the player is being unloaded.
                    vm.closePlayer()
                    vm.page = .play
                    let empty = RootView(vm:vm).frame(width:800,height:628)
                    try await capture(empty, size:NSSize(width:800,height:628),
                                      destination:out.appendingPathComponent("stopped.png"), settle:.milliseconds(120))
                    print("PASS stopped player tolerates a zero-duration timeline")
                }
                vm.pick(demo)
                guard vm.page == .play, vm.deck.duration > 0 else { throw FolioError("Could not reopen recording") }
                vm.deck.seek(37)
                vm.deck.peaks = peaks
            case "script": vm.page = .script
            case "ask": vm.openQuestion()
            case "bookshelf":
                for name in ["The Time Machine","The Great Gatsby","The Art of Noticing","A Room of One’s Own","The Hidden Life of Trees"] {
                    try vm.confirmBook(title:name,author:"Sample book")
                }
                if let book = vm.shelf?.books.first {
                    vm.library[0].bookID = book.id
                    vm.library[1].bookID = book.id
                }
                vm.openBookshelf()
            case "library", "welcome": vm.page = .library
            case "working": vm.page = .script; vm.loading = "Recording part 2 of 3"; vm.progress = 0.5
            default: vm.page = .create
            }
            let sheet = scene == "hosts" || scene == "host-start"
            for (width,height) in (sheet ? [(736, 628)] : sizes) {
                for dark in [true,false] {
                    let name = "\(scene)-\(width)-\(dark ? "dark" : "light").png"
                    let size = NSSize(width:width,height:height)
                    let appearance: NSAppearance.Name = dark ? .darkAqua : .aqua
                    NSApp.appearance = NSAppearance(named:appearance)
                    let content: AnyView
                    switch scene {
                    case "hosts", "host-start":
                        content = AnyView(PersonaStudio(selected: .constant(nil), initialFiles: scene == "hosts" ? references : []))
                    case "options": content = AnyView(OtherPanel(vm:vm,panel:.options).onSheet(.canary))
                    case "cover": content = AnyView(JacketEditor(jacket:.constant(vm.jacket),suggestion:vm.jacketTitle))
                    default: content = AnyView(RootView(vm:vm))
                    }
                    let view = content.environment(\.colorScheme,dark ? .dark : .light).frame(width:size.width,height:size.height).background(Color.paper)
                    try await capture(view, size:size, destination:out.appendingPathComponent(name),
                                      settle: scene == "hosts" ? .milliseconds(900) : .milliseconds(270))
                    if !dark { try describe(out.appendingPathComponent(name), width: width) }
                    try inspect(out.appendingPathComponent(name), scene: scene, dark: dark, width: width)
                    print(name)
                    fflush(stdout)
                }
            }
        }
    }

    /// Synthetic first-page art for the local preview test.
    static func samplePDF() throws -> InputItem {
        let file = FolioPaths.root.appendingPathComponent("The Hidden Life of Trees.pdf")
        var frame = CGRect(x: 0, y: 0, width: 240, height: 312)
        guard let pdf = CGContext(file as CFURL, mediaBox: &frame, nil) else {
            throw FolioError("Could not generate a PDF fixture.")
        }
        for _ in 0..<2 {
            pdf.beginPDFPage(nil)
            pdf.setFillColor(CGColor(red: 0.10, green: 0.48, blue: 0.41, alpha: 1))
            pdf.fill(CGRect(x: 25, y: 235, width: 134, height: 37))
            pdf.setFillColor(CGColor(gray: 0.18, alpha: 1))
            for line in 0..<11 {
                let w = line % 4 == 3 ? 107 : 190
                pdf.fill(CGRect(x: 25, y: 207 - line * 15, width: w, height: 5))
            }
            pdf.endPDFPage()
        }
        pdf.closePDF()
        return InputItem(label: file.lastPathComponent, url: file)
    }

    static func hostTranscripts() throws -> [URL] {
        let subjects = [
            "a train timetable", "a shelf of library books", "a school garden", "a crowded bus",
            "a pair of running shoes", "a bowl of cherries", "a weather balloon", "a pocket watch",
            "a roll of film", "a chessboard"
        ]
        precondition(subjects.count == 10 && Set(subjects).count == 10)
        return try subjects.enumerated().map { i, subject in
            let file = FolioPaths.root.appendingPathComponent("Reference-\(i + 1).txt")
            let dialogue = """
            Host: What can \(subject) teach us about measuring change?
            Guest: First we decide what to count. A surprising result can disappear when we measure the right thing.
            Host: Which numbers would change your mind?
            Guest: Imagine running the experiment twice, changing only one detail.
            Host: What should we try tomorrow?
            Guest: For example, predict the result, then look at the data. See how close you came.
            """
            try dialogue.write(to: file, atomically: true, encoding: .utf8)
            return file
        }
    }

    static func verifyPendingPhoto() async throws {
        let original = Studio()
        let bytes = Data("clipboard image fixture".utf8)
        original.addPhoto(bytes)
        original.create()
        original.stop()
        await original.task?.value
        original.shutdown()
        guard case .pending(let checkpoint)? = try CreationBrief.load() else {
            throw FolioError("Missing photo checkpoint")
        }
        defer { try? FileManager.default.removeItem(at: CreationBrief.file) }
        var options = checkpoint.options
        options.hostA = "Ada"
        options.hostB = "Max"
        options.persona = "Use examples"
        options.cast = HostCast(first: .eleanor, second: .marcus,
                                voices: MacVoices(a: "fixture-voice-a", b: "fixture-voice-b"))
        options.style = "Close reading"
        options.level = "Advanced"
        options.solo.toggle()
        var pending = CreationBrief(items:checkpoint.items, options:options, book:nil,
                                    jacket:checkpoint.jacket, review:true, voices:checkpoint.voices)
        try pending.save()
        let resumed = Studio()
        guard resumed.items.first?.clipboardPhoto == bytes, resumed.target == options else {
            throw FolioError("Photo and host direction must survive quitting with different defaults")
        }
        pending.reviewing = true
        pending.pieces = [SourcePiece(label:"unreadable", text:"")]
        try pending.save()
        let review = Studio()
        review.removeSource(0)
        guard case .pending(let skipped)? = try CreationBrief.load(),
              skipped.pieces.isEmpty, skipped.removedGaps == pending.pieces else {
            throw FolioError("Removing a gap must preserve its evidence")
        }
        review.undoMove()
        guard case .pending(let restored)? = try CreationBrief.load(),
              restored.pieces == pending.pieces, restored.removedGaps.isEmpty else {
            throw FolioError("Undo must restore the gap exactly once")
        }
    }

    static func verifyAppendedReview() async throws {
        defer { try? FileManager.default.removeItem(at: CreationBrief.file) }
        let studio = Studio()
        studio.home()
        studio.addText("First note.")
        studio.addText("First note.")
        studio.create()
        await studio.task?.value
        guard studio.pieces.count == 2 else { throw FolioError("Expected duplicate review") }
        studio.correctSource(0, text:"Corrected note.")
        let corrected = studio.pieces[0]
        let skipped = studio.pieces[1].passageID
        studio.skipSource(1)
        studio.home()
        studio.addText("New note.")
        studio.create()
        studio.stop()
        await studio.task?.value
        let resumed = Studio()
        var writes = 0
        resumed.writeDraft = { _,_,_ in writes += 1; throw CancellationError() }
        resumed.create()
        await resumed.task?.value
        guard resumed.page == .sources, writes == 0, resumed.pieces.count == 2,
              resumed.pieces.first == corrected, resumed.pieces.last?.text == "New note.",
              case .pending(let saved)? = try CreationBrief.load(), saved.imported == 3,
              saved.removedGaps.map(\.passageID) == [skipped] else {
            throw FolioError("Appending after Back must preserve corrections and skips and return to review")
        }
        resumed.home()
        resumed.addText("Another note.")
        resumed.create()
        await resumed.task?.value
        resumed.correctSource(0, text:"Correction made after adding a file.")
        let latest = resumed.pieces
        resumed.home()
        resumed.undoMove()
        guard Studio().pieces == Array(latest.dropLast()) else {
            throw FolioError("Undo Add reverted a later correction to an existing capture")
        }
        resumed.undoMove()
        guard Studio().pieces == latest else { throw FolioError("Redo Add lost a reviewed capture") }
    }

    static func verifyStaleImport() async throws {
        defer { try? FileManager.default.removeItem(at:CreationBrief.file) }
        let importing = Studio()
        importing.addText("Material removed during import.")
        importing.addText("Material removed during import.")
        importing.create()
        // Both windows run on MainActor. Clear the checkpoint synchronously
        // before the pending import task gets a chance to publish its result.
        let other = Studio()
        other.items = []
        guard try CreationBrief.load() == nil else { throw FolioError("Clear did not remove the pending import") }
        await importing.task?.value
        guard importing.problem != nil, try CreationBrief.load() == nil else {
            throw FolioError("A stale import restored private material after Clear")
        }
    }

    static func verifyReorderedReview() async throws {
        defer { try? FileManager.default.removeItem(at:CreationBrief.file) }
        let studio = Studio()
        studio.home()
        studio.creationMode = .producer
        studio.addText("First evidence from a project meeting.")
        studio.addText("Private note to remove.")
        studio.addText("Last evidence from a project meeting.")
        let root = FolioPaths.root
        let first = root.appendingPathComponent("first/page.jpg")
        let last = root.appendingPathComponent("last/page.jpg")
        studio.accept([first], explicit:true)
        studio.create()
        await studio.task?.value
        guard studio.page == .sources, studio.pieces.count == 4 else { throw FolioError("Expected source review") }
        studio.correctSource(0, text:"First evidence with the corrected number.")
        let originals = studio.pieces
        studio.skipSource(3)
        studio.home()
        studio.priorItems = studio.items
        studio.items.remove(at:1)
        studio.priorItems = studio.items
        studio.items.swapAt(0,1)
        let reordered = Studio()
        guard reordered.page == .sources,
              reordered.pieces.map(\.passageID) == [originals[2].passageID, originals[0].passageID],
              reordered.pieces.last?.text == originals[0].text,
              !reordered.items.contains(where:{ $0.body == "Private note to remove." }) else {
            throw FolioError("Reordering or removing a file must retain the other reviewed passages after restart")
        }
        reordered.home()
        reordered.accept([last], explicit:true)
        reordered.priorItems = reordered.items
        reordered.items.swapAt(1,3) // New file before a previously reviewed one.
        reordered.create()
        reordered.stop()
        await reordered.task?.value
        let resumed = Studio()
        resumed.create()
        await resumed.task?.value
        guard resumed.page == .sources, resumed.pieces.count == 3,
              resumed.pieces.last?.passageID == originals[0].passageID,
              resumed.pieces.last?.text == originals[0].text,
              case .pending(let saved)? = try CreationBrief.load(),
              saved.removedGaps.map(\.passageID) == [originals[3].passageID],
              saved.pieces[1].isGap, saved.pieces[1].label != saved.removedGaps.first?.label else {
            throw FolioError("Resume must keep the skipped namesake distinct from the new gap")
        }
        let review = Studio()
        var offered = [String]()
        try await review.makeScript { offered = $0; return false }
        guard offered.count == 2, Set(offered).count == 2 else { throw FolioError("Ambiguous omission approval") }
        review.home()
        review.priorItems = review.items
        review.items = []
        guard try CreationBrief.load() == nil, Studio().items.isEmpty else {
            throw FolioError("Cleared private material reappeared on restart")
        }
        review.undoMove()
        guard Studio().pieces == saved.pieces else { throw FolioError("Undo Clear lost reviewed corrections") }
        let current = Studio()
        current.correctSource(1, text:"The newly added page confirms the revised timeline.")
        resumed.correctSource(1, text:"An edit from the stale review.")
        guard resumed.problem != nil, Studio().pieces == current.pieces else {
            throw FolioError("A stale review replaced a more recent correction")
        }
        let skipped = saved.removedGaps[0].label
        try await current.makeScript { $0 == [skipped] }
        guard let episode = current.current, episode.gaps == saved.removedGaps,
              episode.transcript().contains("Skipped " + skipped),
              episode.transcript(true).contains("Skipped " + skipped) else {
            throw FolioError("Repair must leave only the skipped namesake in the transcript and guide")
        }
        current.home()
        try FileManager.default.removeItem(at:episode.dir)
        print("PASS reordered, removed, skipped and cleared sources survive interruption without mixing up namesakes")
    }

    static func verifyInterruptedBrief() async throws {
        try await verifyStaleImport()
        try await verifyReorderedReview()
        try await verifyAppendedReview()
        try await verifyPreferencesAfterImport()
        try await verifyPendingPhoto()
        let studio = Studio()
        studio.defaults.set("secret-sentinel",forKey:"apiKey")
        defer { studio.defaults.removeObject(forKey:"apiKey") }
        studio.home()
        let book = try studio.confirmBook(title:"The Sample",author:"Reader")
        studio.plan(book:book)
        studio.plan(question:"How do averages work?")
        studio.seconds = 300
        studio.flexible = true
        studio.addText(Episode.demo.pieces[0].text)
        studio.addText(Episode.demo.pieces[0].text) // Duplicate warning pauses at Sources.
        studio.create()
        studio.stop()
        await studio.task?.value
        let resumed = Studio()
        guard resumed.page == .create, resumed.selectedBook == book, resumed.reviewPlan,
              resumed.target == studio.target, resumed.items.count == 2 else {
            throw FolioError("An interrupted import must reopen with its book, question and clock")
        }
        resumed.create()
        await resumed.task?.value
        guard resumed.page == .sources, resumed.pieces.count == 2 else {
            throw FolioError("Resuming import must reach source review")
        }
        resumed.pieces[1].text = "A correction made at review."
        let correction = resumed.pieces
        resumed.home()
        resumed.creationMode = .producer
        resumed.create()
        await resumed.task?.value
        guard resumed.page == .sources, resumed.pieces == correction else {
            throw FolioError("Returning in Producer Mode must preserve source corrections")
        }
        let review = Studio()
        guard review.page == .sources, review.pieces == resumed.pieces, review.reviewPlan else {
            throw FolioError("Reopening must preserve corrected evidence")
        }
        let checkpoint = try Data(contentsOf:CreationBrief.file)
        guard checkpoint.range(of:Data("secret-sentinel".utf8)) == nil else {
            throw FolioError("The active brief included private credentials")
        }
        let stale = review.reviewRevision
        review.pieces[1].text = "The final correction."
        var writes = 0
        var requests = 0
        review.recordBlock = { _,_,_ in requests += 1; throw CancellationError() }
        review.writeDraft = { _,_,_ in
            writes += 1
            var draft = Episode.demo.draft
            draft.notice = ""
            return draft
        }
        review.write(revision:stale)
        await review.task?.value
        guard writes == 0 else { throw FolioError("Stale review started a draft") }
        let latest = review.reviewRevision
        review.write(revision:latest)
        review.write(revision:latest)
        await review.task?.value
        review.write(revision:latest)
        await review.task?.value
        let script = Studio()
        guard writes == 1, requests == 0, script.page == .script,
              script.current?.id == review.current?.id, script.current?.bookID == book.id,
              script.current?.options == resumed.target, script.current?.pieces == review.pieces else {
            throw FolioError("One approved review must reopen exactly one draft without recording")
        }
        script.home()
        print("PASS import interruption, source corrections and one current review survive reopening")
    }

    static func verifyProducerPlan() async throws {
        let studio = Studio()
        studio.home()
        studio.creationMode = .producer
        studio.question = "Which average should we use?"
        studio.episodePlan.thesis = "A single number can disguise variation."
        studio.episodePlan.conclusion = "Check how the values are distributed."
        studio.addText(Episode.demo.pieces[0].text)
        studio.creationMode = .quick
        guard studio.requiresScriptReview else { throw FolioError("A hidden Producer plan must still require review") }
        studio.creationMode = .producer
        studio.create()
        studio.stop()
        await studio.task?.value
        let resumed = Studio()
        guard resumed.creationMode == .producer, resumed.question == studio.question,
              resumed.items == studio.items, resumed.episodePlan == studio.episodePlan else {
            throw FolioError("Producer plan or material lost across mode switch and restart")
        }
        resumed.recordBlock = { _,_,_ in throw FolioError("Producer recorded without approval") }
        resumed.create()
        await resumed.task?.value
        let lines = resumed.script.sections.flatMap { $0.lines.map(\.text) }
        if let episode = resumed.current, let opening = resumed.script.sections.first {
            let claims = ClaimReview.review(opening, in:episode.pieces)
            guard claims.first?.first?.kind == .commentary, claims.dropFirst().first?.first?.kind == .unsupported
            else { throw FolioError("An opening question is commentary, but a thesis needs evidence") }
        }
        guard resumed.problem == nil, resumed.page == .script, lines.first == studio.question,
              lines.dropFirst().first == studio.episodePlan.thesis, lines.last == studio.episodePlan.conclusion else {
            throw FolioError("The edited plan did not reach the local script")
        }
        resumed.home()
        print("PASS Producer plan survives switching and interrupted import and reaches the editable script")
    }

    // The bundled audio contains a standalone “Exactly.” Preserve its transcript,
    // but remove that filler from copies submitted as new, ordinary recordings.
    static func recordingDraft(_ source: Draft) -> Draft {
        var draft = source
        let opening = draft.sections[2].lines[0].text
        precondition(opening.hasPrefix("Exactly. "))
        draft.sections[2].lines[0].text = String(opening.dropFirst("Exactly. ".count))
        return draft
    }

    static func verifyOfflineEpisode(_ demo: Episode) async throws {
        let source = FolioPaths.root.appendingPathComponent("Delta.txt")
        try "The delta grows because river sediment settles in calm water. Sand and clay collect near the mouth of the river. New channels carry water around the growing banks of sediment."
            .write(to:source, atomically:true, encoding:.utf8)
        let studio = Studio()
        studio.pick(demo)
        guard studio.page == .play, studio.showFirstEpisodeGuide else {
            throw FolioError("A playable demo must not count as making an episode")
        }
        studio.closePlayer()
        var keyChecks = 0, providerCalls = 0, localClips = 0
        studio.confirmTransmission = { _ in fatalError("Mac narration cannot request disclosure") }
        studio.hasVoiceKey = { keyChecks += 1; return false }
        studio.recordBlock = { block, settings, _ in
            guard !settings.paid else {
                providerCalls += 1
                throw FolioError("Unexpected online narration")
            }
            localClips += 1
            try FileManager.default.createDirectory(at:block.file.deletingLastPathComponent(),withIntermediateDirectories:true)
            try FileManager.default.copyItem(at:FolioPaths.root.appendingPathComponent("preview.wav"),to:block.file)
        }
        studio.home()
        studio.seconds = 300
        studio.accept([FolioPaths.root.appendingPathComponent("missing.txt")],explicit:true)
        studio.create()
        await studio.task?.value
        guard studio.page == .sources, studio.pieces.first?.isGap == true, studio.showFirstEpisodeGuide,
              studio.firstEpisodeHelp.contains("guided reading") else {
            throw FolioError("Keep the first episode recoverable when the file and model are missing")
        }
        studio.replaceSource(0, with:source)
        await studio.task?.value
        studio.write(revision:studio.reviewRevision)
        await studio.task?.value
        guard !Writer.available, studio.page == .script, studio.script.notice.contains("Guided reading"),
              studio.script.notice.contains("Apple Intelligence is unavailable") else {
            throw FolioError(studio.problem ?? "Explain missing writing assets before local recording")
        }
        studio.script.title = "Sediment at the river mouth"
        studio.render()
        await studio.task?.value
        guard studio.page == .play, studio.deck.duration > 0, !studio.showFirstEpisodeGuide else {
            throw FolioError(studio.problem ?? "First recording should open the player and finish the guide")
        }
        studio.deck.stop()
        let reopened = Studio()
        guard !reopened.showFirstEpisodeGuide, reopened.seconds == 300,
              let episode = reopened.library.first(where:{ $0.matchesSearch("SEDIMENT AT THE") }),
              episode.finished, episode.spent == 0, localClips > 0, keyChecks == 0, providerCalls == 0 else {
            throw FolioError(studio.problem ?? "Local recording or offline search failed")
        }
        let export = FolioPaths.root.appendingPathComponent("Delta.mp3")
        try await CoverExport.write(episode,audio:true,to:export)
        try studio.deck.load(export,title:episode.draft.title)
        guard studio.deck.duration > 0 else { throw FolioError("Offline export did not open") }
        studio.deck.stop()
        studio.home()
        try FileManager.default.removeItem(at:episode.dir)
        print("PASS offline import, guided reading, local fixture audio, search and playable export without key access or provider calls")
    }

    static func verifyClaimReview() async throws {
        var episode = Episode.demo
        episode.sample = false
        let north = SourcePiece(label:"page.jpg", text:"The northern station counted 14 birds during the spring migration census.")
        let south = SourcePiece(label:"page.jpg", text:"The southern station counted 21 birds.")
        episode.pieces = [north,south]
        episode.options.persona = "The southern station counted 99 birds."
        episode.draft.sections = [SectionDraft(title:"Survey", lines:[
            .init(host:0,text:south.text + " " + episode.options.persona)
        ], source:"page.jpg", passageIDs:[north.passageID!,south.passageID!])]
        try episode.save()
        let studio = Studio()
        studio.pick(episode)
        var requests = 0
        studio.recordBlock = { _,_,_ in requests += 1; throw CancellationError() }
        studio.render(preview:true)
        await studio.task?.value
        guard requests == 0, studio.problem?.contains("99 birds") == true, studio.current?.spent == 0
        else { throw FolioError("A style-only number must block preview before a request") }
        studio.problem = nil
        studio.script.sections[0].lines[0].text = south.text
        studio.render()
        await studio.task?.value
        guard requests == 1 else { throw FolioError("Correcting the claim should allow recording") }
        var section = studio.script.sections[0]
        let claims = ClaimReview.review(section, in:episode.pieces)
        guard claims.first?.first?.support?.passageID == south.passageID else {
            throw FolioError("A quotation should lead to the exact page, even with identical labels")
        }
        section.lines[0].text = "The southern station saw 21 birds."
        let pending = ClaimReview.review(section, in:episode.pieces)[0][0]
        guard pending.kind == .unsupported, pending.candidates.map(\.piece) == [south] else {
            throw FolioError("Similar wording must require a passage check before narration")
        }
        section.lines[0].reviews = [pending.candidates[0].approval(.paraphrase)]
        let saved = try JSONDecoder().decode(SectionDraft.self, from:JSONEncoder().encode(section))
        guard ClaimReview.review(saved, in:episode.pieces)[0][0].kind == .paraphrase else {
            throw FolioError("Review should survive reopening")
        }
        section.lines[0].text = "The southern station saw 14 birds."
        guard ClaimReview.review(section, in:episode.pieces)[0][0].kind == .unsupported else {
            throw FolioError("An edit must invalidate the previous review")
        }
        let objection = "But the second observer disputed the count."
        let repeated = "Great point, great point, but the second observer disputed the count."
        let substantive = "Great point, but this depends on the count."
        let notes = SourcePiece(label:"Interview", text:"Great question, great question! Great point! " + objection + " " + repeated + " " + substantive)
        episode.pieces.append(notes)
        var revised = saved
        revised.passageIDs?.append(notes.passageID!)
        revised.lines.append(.init(host:1,text:"Great question, great question! Great point! Great point! " + repeated))
        episode.draft.sections = [revised]
        try episode.save()
        studio.pick(episode)
        studio.problem = nil
        studio.render()
        await studio.task?.value
        guard requests == 1, studio.problem?.contains("Exchange 2") == true else {
            throw FolioError("Even praise copied from the interview must block recording at the affected exchange")
        }
        revised.lines[0].text = "The southern station saw 99 birds."
        studio.script.sections = [revised]
        studio.problem = nil
        studio.render(preview:true)
        await studio.task?.value
        guard requests == 1, studio.problem?.contains("Exchange 1") == true,
              studio.problem?.contains("99 birds") == true else {
            throw FolioError("An earlier confirmation authorized an edited figure")
        }
        let feedback = ClaimReview.review(revised, in:episode.pieces)
        guard let correction = ClaimReview.revision(feedback[0]), correction == saved.lines[0].text,
              let reply = ClaimReview.revision(feedback[1]), reply == objection else {
            throw FolioError("Restore the approved paraphrase and preserve the supported disagreement")
        }
        var uncertain = revised
        uncertain.passageIDs?.removeAll { $0 == south.passageID }
        guard ClaimReview.revision(ClaimReview.review(uncertain,in:episode.pieces)[0]) == nil else {
            throw FolioError("A withdrawn source passage cannot restore an old paraphrase")
        }
        uncertain = revised
        uncertain.lines[0].text = "Great point, great point, the southern station saw 99 birds."
        let combined = ClaimReview.review(uncertain,in:episode.pieces)[0]
        guard combined.first?.kind == .filler, ClaimReview.revision(combined) == correction else {
            throw FolioError("Remove repeated praise and restore the approved figure in the same revision")
        }
        uncertain.lines[0].text = "The southern station counted 99 birds."
        guard ClaimReview.revision(ClaimReview.review(uncertain,in:episode.pieces)[0]) == south.text else {
            throw FolioError("A single figure can be corrected from an otherwise identical source sentence")
        }
        for statement in ["The southern station counted 99 birds during the spring migration census.",
                          "The southern station counted 99 birds, but the second observer disputed the count."] {
            uncertain.lines[0].text = statement
            let checks = ClaimReview.review(uncertain,in:episode.pieces)[0]
            guard checks.contains(where: \.blocksRecording), ClaimReview.revision(checks) == nil else {
                throw FolioError("A figure correction must preserve the subject and the entire statement")
            }
        }
        let numbered = SourcePiece(label:"By station",text:"Station 21 counted 14 birds.")
        uncertain.passageIDs?.append(numbered.passageID!)
        uncertain.lines[0].text = "Station 99 counted 15 birds."
        guard ClaimReview.revision(ClaimReview.review(uncertain,in:episode.pieces + [numbered])[0]) == nil else {
            throw FolioError("A new sentence cannot swap multiple numbers from another station")
        }
        uncertain.lines[1].text = substantive
        guard ClaimReview.review(uncertain,in:episode.pieces)[1].first?.kind == .quotation else {
            throw FolioError("Keep substantive dialogue that begins with praise")
        }
        uncertain.lines[1].text = "Great point, great point, but the station closed early."
        let unresolved = ClaimReview.review(uncertain,in:episode.pieces)[1]
        guard unresolved.first?.kind == .filler, ClaimReview.revision(unresolved) == nil else {
            throw FolioError("Removing repeated praise must not discard an unresolved statement")
        }
        revised.lines[0].text = correction
        revised.lines[1].text = reply
        let rechecked = ClaimReview.review(revised,in:episode.pieces)
        guard rechecked[0].first?.kind == .paraphrase, rechecked[1].first?.kind == .quotation else {
            throw FolioError("Recheck the repaired paraphrase and disagreement against their sources")
        }
        studio.problem = nil
        studio.script.sections = [revised]
        studio.render(preview:true)
        await studio.task?.value
        guard requests == 2, studio.problem == nil else { throw FolioError("Recheck the corrected script before recording") }

        // Reopen a paid edition with its approved paraphrase and cached take.
        let defaults = UserDefaults.standard
        defaults.set(true,forKey:"useEleven")
        defaults.set("first",forKey:"voiceA")
        defaults.set("second",forKey:"voiceB")
        defer {
            defaults.set(false,forKey:"useEleven")
            for key in ["voiceA","voiceB"] { defaults.removeObject(forKey:key) }
        }
        episode.draft.sections = [saved]
        let clip = URL(fileURLWithPath:"Assets/demo-2.mp3")
        let settings = RenderSettings(solo:episode.options.solo)
        let blocks = Producer.plan(episode,settings)
        guard blocks.count == 1, let opening = blocks.first else {
            throw FolioError("Expected a single take for the approved edition")
        }
        try FileManager.default.createDirectory(at:opening.file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try FileManager.default.copyItem(at:clip,to:opening.file)
        episode.spent = opening.estimate
        episode = try await Producer.master(episode,blocks:blocks,config:settings)
        episode.position = 7
        try episode.save()
        guard let master = episode.file else { throw FolioError("Expected the approved master") }
        let recordedAudio = try Data(contentsOf:master)
        let previousEdition = try Data(contentsOf:episode.archive)
        let reopened = Studio()
        guard let approved = reopened.library.first(where:{ $0.id == episode.id }),
              let chapter = approved.draft.sections.first,
              ClaimReview.review(chapter,in:approved.pieces)[0][0].kind == .paraphrase else {
            throw FolioError("The paid edition did not reopen with its approval")
        }
        reopened.pick(approved)
        guard reopened.page == .play else { throw FolioError("The approved edition must reopen in the player") }
        // Edit script in the player, then use its Preview opening action.
        reopened.deck.pause()
        reopened.page = .script
        var approvalChecks = 0
        reopened.hasVoiceKey = { approvalChecks += 1; return false }
        reopened.confirmCredits = { _ in approvalChecks += 1; return false }
        reopened.recordBlock = { _,_,_ in requests += 1; throw CancellationError() }
        reopened.render(preview:true)
        await reopened.task?.value
        guard reopened.page == .script, reopened.isExcerpt, reopened.problem == nil,
              approvalChecks == 0, requests == 2 else {
            throw FolioError("Previewing a reviewed opening must reuse its take")
        }
        reopened.render()
        await reopened.task?.value
        guard reopened.page == .play, !reopened.isExcerpt, reopened.problem == nil,
              reopened.current?.id == approved.id,
              Episode.library().filter({ $0.episodeID == approved.episodeID }).count == 1,
              approvalChecks == 0, requests == 2, abs(reopened.deck.elapsed - approved.position) < 0.05,
              let unchanged = Episode.library().first(where:{ $0.id == episode.id }),
              unchanged.draft == approved.draft, unchanged.spent == approved.spent,
              unchanged.duration == approved.duration, unchanged.marks == approved.marks,
              unchanged.voiceNote == approved.voiceNote, unchanged.position == approved.position,
              try Data(contentsOf:unchanged.archive) == previousEdition,
              let file = unchanged.file, file == approved.file,
              try Data(contentsOf:file) == recordedAudio else {
            throw FolioError("Recording an unchanged approved edition must reopen the same master at the saved position")
        }
        var renamed = approved
        renamed.draft.title += " (revised)"
        guard !Producer.matchesSavedMix(renamed,blocks:blocks,config:settings) else {
            throw FolioError("A renamed edition must follow the normal recording path")
        }
        var legacy = approved
        legacy.recordedMixFingerprint = nil
        guard !Producer.matchesSavedMix(legacy,blocks:blocks,config:settings) else {
            throw FolioError("An older edition has no saved mix settings to verify")
        }
        reopened.closePlayer()
        let shortClip = URL(fileURLWithPath:"Assets/demo-1.mp3")
        let shortDuration = try FolioAudio.encodedDuration(shortClip)
        guard shortDuration < approved.duration - 0.5 else {
            throw FolioError("Expected a readable fixture shorter than the approved master")
        }
        try Data(contentsOf:shortClip).write(to:master,options:.atomic)
        reopened.pick(approved)
        reopened.page = .script
        reopened.render()
        await reopened.task?.value
        guard reopened.page == .play, reopened.problem == nil, approvalChecks == 0, requests == 2,
              let repaired = reopened.current, let repairedFile = repaired.file, repairedFile != master,
              repaired.id != approved.id, repaired.previous()?.id == approved.id,
              Episode.library().first(where: { $0.id == approved.id })?.file == master,
              abs(repaired.duration - approved.duration) < 0.1, repaired.spent == approved.spent else {
            throw FolioError("A short master must be rebuilt from cached audio without another request")
        }
        defaults.set("third",forKey:"voiceA")
        reopened.deck.pause()
        reopened.page = .script
        reopened.render()
        await reopened.task?.value
        guard reopened.page == .script, approvalChecks == 1, requests == 2,
              reopened.problem?.contains("connect your key") == true,
              reopened.current?.id == repaired.id,
              Episode.library().filter({ $0.episodeID == approved.episodeID }).count == 2,
              reopened.current?.file == repairedFile, reopened.current?.spent == approved.spent else {
            throw FolioError("A new voice selection must use the normal provider checks")
        }
        reopened.closePlayer()
        print("PASS edited exchanges need review and unchanged paid editions reopen without another request")

        let prompt = "Great question! What would you check? Where would you start? The station closed early. Did it count 99 birds?"
        section.lines = [SpokenLine(host:0,text:prompt,studyPrompt:prompt)]
        guard ClaimReview.review(section, in:episode.pieces).first?.map(\.kind)
                == [.filler, .commentary, .commentary, .unsupported, .unsupported] else {
            throw FolioError("Review each sentence of a study prompt without exempting filler, claims or figures")
        }
        let report = SourcePiece(label:"Tank report",text:"""
            The pressure inside the tank fell during the inspection because water escaped through the damaged seal.
            The inspector found a narrow crack along the joint after opening the outer housing.
            A technician replaced the seal and tested the joint again while the inspector watched for leaks.
            """)
        var options = episode.options
        options.seconds = 45
        options.persona = ""
        options.cast = nil
        for style in ["Story", "Conversation"] {
            options.style = style
            let draft = try await Writer.draft(sources:[report],options:options,after:[],model:{ _,_,_,_ in "" }) { _ in }
            guard let opening = draft.sections.first?.lines.first, opening.studyPrompt == opening.text,
                  let chapter = draft.sections.first else {
                throw FolioError("Expected an annotated opening question for guided reading")
            }
            let reviewed = ClaimReview.review(chapter, in:[report])
            guard reviewed.first?.first?.kind == .commentary,
                  !reviewed.flatMap({ $0 }).contains(where: \.blocksRecording) else {
                throw FolioError("The guided question and original evidence must pass source review")
            }
        }
        try FileManager.default.removeItem(at:episode.dir)
        print("PASS unsupported style-only figure blocks preview until corrected")
        print("PASS guided reading and multi-question prompts distinguish commentary from unverified claims")
    }

    static func verifyPreferencesAfterImport() async throws {
        let defaults = UserDefaults.standard
        let previous = ["review", "level", "useEleven"].map { ($0, defaults.object(forKey:$0)) }
        defer { for (key, value) in previous { defaults.set(value,forKey:key) } }
        defaults.set(false,forKey:"review")
        defaults.set(false,forKey:"useEleven")
        defaults.set("Everyday",forKey:"level")
        let studio = Studio()
        studio.home()
        let evidence = "Ice floats because it is less dense than liquid water."
        studio.addText(evidence)
        studio.addText(evidence)
        studio.create()
        await studio.task?.value
        guard studio.page == .sources, case .pending(let checkpoint)? = try CreationBrief.load(),
              !checkpoint.review else { throw FolioError("Expected an import that paused without script review enabled") }
        defaults.set("Advanced",forKey:"level")
        defaults.set(true,forKey:"review")
        var requestedLevel: String?
        var requests = 0
        studio.writeDraft = { sources, options, _ in
            requestedLevel = options.level
            var draft = Episode.demo.draft
            draft.notice = ""
            draft.sections = [.init(title:"Ice",lines:[.init(host:0,text:evidence)],source:sources[0].label)]
            draft.sections[0].passageIDs = sources[0].passageID.map { [$0] }
            return draft
        }
        studio.recordBlock = { _,_,_ in requests += 1; throw CancellationError() }
        studio.write(revision:studio.reviewRevision)
        await studio.task?.value
        guard requestedLevel == "Advanced", studio.current?.options.level == "Advanced",
              studio.page == .script, studio.problem == nil, requests == 0 else {
            throw FolioError("Honor writing preferences and script review changed during source review")
        }
        let saved = studio.current
        studio.home()
        if let saved { try FileManager.default.removeItem(at:saved.dir) }
        print("PASS source review honors new writing and narration preferences")
    }

    static func verifyAskImport() async throws {
        let source = FolioPaths.root.appendingPathComponent("averages.txt")
        try Episode.demo.pieces[0].text.write(to:source,atomically:true,encoding:.utf8)
        let defaults = UserDefaults.standard
        defaults.set(false,forKey:"review")
        defaults.set(100_000,forKey:"creditCap")
        defaults.set("first",forKey:"voiceA")
        defaults.set("second",forKey:"voiceB")
        defer {
            defaults.set(false,forKey:"useEleven")
            for key in ["voiceA","voiceB","creditCap"] { defaults.removeObject(forKey:key) }
        }
        enum Route { case typed, prefilled, producer, ordinary }
        for (route,paid) in [(Route.typed,true),(.typed,false),(.prefilled,true),(.producer,false),(.ordinary,false)] {
            defaults.set(paid,forKey:"useEleven")
            let studio = Studio()
            // Offline guided reading always adds a notice, which alone would force review.
            studio.writeDraft = { _,_,_ in
                var draft = recordingDraft(Episode.demo.draft)
                draft.notice = ""
                return draft
            }
            studio.hasVoiceKey = { true }
            studio.confirmTransmission = { _ in true }
            var requests = [Bool]()
            studio.recordBlock = { _,settings,_ in
                requests.append(settings.paid)
                throw CancellationError() // Stop at the first request, before mixing or playback.
            }
            let question = "Why do averages mislead?"
            switch route {
            case .typed:
                studio.openQuestion()
                studio.question = question
                studio.home()
            case .prefilled:
                studio.question = question
                studio.openQuestion()
                studio.home()
            case .producer:
                guard studio.creationMode == .quick else { throw FolioError("Studio must start in Quick Create") }
                studio.creationMode = .producer
                studio.question = question
            case .ordinary:
                studio.question = question // A Studio focus alone is not an Ask Folio request.
            }
            studio.accept([source],explicit:true)
            studio.create()
            await studio.task?.value
            if route == .ordinary {
                guard requests == [paid] else { throw FolioError("Studio must honor automatic recording") }
                print("PASS ordinary Studio import records with review off")
                continue
            }
            guard studio.problem == nil, studio.page == .script,
                  studio.current?.options.focus == question, !studio.script.sections.isEmpty,
                  studio.script.notice.isEmpty, requests.isEmpty, studio.current?.spent == 0 else {
                throw FolioError("Ask Folio and Producer Mode must show editable chapters before narration")
            }
            studio.render()
            await studio.task?.value
            guard requests == [paid] else { throw FolioError("Record must start the selected voice provider") }
            print("PASS Studio (\(route)) → Add files waits for Record with \(paid ? "paid" : "local") voices")
        }
    }

    /// The opening clip lasts about 30 seconds, so three chapters cannot fit a 30-second limit.
    static func verifyLongEpisode() async throws {
        let defaults = UserDefaults.standard
        let keys = ["useEleven","voiceA","voiceB","creditCap",Pace.store]
        defaults.set(true,forKey:"useEleven")
        defaults.set("first",forKey:"voiceA")
        defaults.set("second",forKey:"voiceB")
        defaults.set(100_000,forKey:"creditCap")
        defaults.removeObject(forKey:Pace.store)
        defer { for key in keys { defaults.removeObject(forKey:key) } }

        var episode = Episode.demo
        episode.id = UUID()
        episode.sample = false
        episode.draft = recordingDraft(episode.draft)
        episode.options.seconds = 30
        try episode.save()
        let blocks = Producer.plan(episode,RenderSettings())
        let clip = URL(fileURLWithPath:"Assets/demo-0.mp3")
        let studio = Studio()
        studio.hasVoiceKey = { true }
        studio.confirmTransmission = { _ in true }
        var sent = 0, asked = 0, answer = false
        studio.acceptLength = { _ in asked += 1; return answer }
        studio.recordBlock = { block,_,_ in
            sent += 1
            try FileManager.default.createDirectory(at:block.file.deletingLastPathComponent(),withIntermediateDirectories:true)
            try FileManager.default.copyItem(at:clip,to:block.file)
        }
        studio.pick(episode)
        studio.render()
        await studio.task?.value
        guard studio.problem == nil, sent == 1, asked == 1, studio.current?.spent == blocks[0].estimate,
              studio.current?.finished == false, studio.script == episode.draft, !studio.note.isEmpty else {
            throw FolioError("An episode that will run long must stop after the opening and keep the script")
        }
        print("PASS a long paid episode stops after the opening, before the rest is charged")

        answer = true
        studio.render()
        await studio.task?.value
        guard studio.problem == nil, sent == 1, asked == 2, let cut = studio.current,
              !cut.finished, cut.options.seconds == 30, cut.draft.sections.count == 2,
              cut.draft.sections.last == episode.draft.sections.last,
              Episode.library().first(where:{ $0.id == cut.id })?.draft == cut.draft else {
            throw FolioError(studio.problem ?? "Shortening must save the conclusion and stop before a paid retry")
        }
        var retryCost = 0
        studio.confirmCredits = { retryCost = $0; return false }
        var retry = cut
        retry.options.seconds = 300
        try studio.retain(retry)
        studio.render()
        await studio.task?.value
        guard retryCost > 0, sent == 1, studio.current?.spent == cut.spent else {
            throw FolioError("Declining the new estimate must block paid retries even below the credit cap")
        }

        // All segments are now cached. Require an actual mix, even when
        // the duration estimate alone predicts it will be over budget.
        for block in Producer.plan(cut,RenderSettings()) where !block.cached {
            try FileManager.default.copyItem(at:clip,to:block.file)
        }
        answer = false
        try studio.retain(cut)
        studio.render()
        await studio.task?.value
        guard asked == 3, sent == 1, studio.current?.finished == false,
              Episode.library().first(where:{ $0.id == cut.id })?.draft == cut.draft else {
            throw FolioError("A second overrun must retain the shortened draft without another charge")
        }
        studio.closePlayer()
        try FileManager.default.removeItem(at:cut.dir)
        defaults.removeObject(forKey:"lastPlayed")
        print("PASS a shorter draft is recoverable without authorizing more narration")
    }

    static func verifyBilling() async throws {
        let defaults = UserDefaults.standard
        defaults.set(true,forKey:"useEleven")
        defaults.set("first",forKey:"voiceA")
        defaults.set("second",forKey:"voiceB")
        defaults.set(1,forKey:"creditCap")
        defer {
            for key in ["voiceA","voiceB","creditCap","useEleven"] { defaults.removeObject(forKey:key) }
        }
        var episode = Episode.demo
        episode.id = UUID()
        episode.sample = false
        episode.draft = recordingDraft(episode.draft)
        try episode.save()
        defer { try? FileManager.default.removeItem(at:episode.dir) }
        let studio = Studio()
        studio.pick(episode)
        studio.hasVoiceKey = { true }
        studio.confirmTransmission = { _ in true }
        var requests = 0, estimates = [Int]()
        studio.recordBlock = { _,_,_ in requests += 1; throw CancellationError() }
        studio.confirmCredits = { estimates.append($0); return true }
        studio.render(preview:true)
        await studio.task?.value
        guard requests == 0, estimates.isEmpty, studio.current?.spent == 0,
              studio.problem?.contains("allowance") == true else {
            throw FolioError("Confirmation cannot override the episode limit")
        }
        studio.problem = nil
        defaults.set(100_000,forKey:"creditCap")
        var inspected = [Eleven.SpeechPreview]()
        studio.confirmTransmission = { inspected = $0; return false }
        studio.render(preview:true)
        await studio.task?.value
        guard inspected.count == 1, inspected[0].destination.host == "api.elevenlabs.io",
              requests == 0, estimates.isEmpty, studio.current?.spent == 0 else {
            throw FolioError("A spending allowance cannot authorize transmission of the opening")
        }
        studio.confirmTransmission = { _ in true }
        defaults.set(0,forKey:"creditCap")
        studio.confirmCredits = { estimate in
            estimates.append(estimate)
            defaults.set("changed",forKey:"voiceA")
            return true
        }
        studio.render(preview:true)
        await studio.task?.value
        guard estimates.count == 1, requests == 0, studio.current?.spent == 0,
              studio.problem?.contains("voice settings changed") == true else {
            throw FolioError("Changing voice during approval must invalidate the estimate")
        }
        studio.problem = nil
        let estimate = Producer.plan(episode,RenderSettings())[0].estimate
        studio.confirmCredits = { estimates.append($0); return true }
        studio.render(preview:true)
        studio.render(preview:true)
        await studio.task?.value
        guard requests == 1, estimates.count == 2, estimates.last == estimate,
              let interrupted = Episode.library().first(where:{ $0.id == episode.id }),
              interrupted.spent == estimate else {
            throw FolioError("Save the attempted charge before dispatch and submit only once")
        }
        defaults.set(100_000,forKey:"creditCap")
        defaults.set("replacement",forKey:"voiceA")
        let reopened = Studio()
        reopened.pick(interrupted)
        reopened.script.sections[0].lines[0].text = "Five people are having lunch."
        reopened.hasVoiceKey = { true }
        reopened.confirmTransmission = { _ in true }
        reopened.recordBlock = studio.recordBlock
        reopened.confirmCredits = { estimates.append($0); return false }
        reopened.render(preview:true)
        await reopened.task?.value
        guard requests == 1, estimates.count == 3, reopened.current?.spent == estimate else {
            throw FolioError("A new script or voice cannot silently retry an interrupted recording")
        }
        // A successful response may be lost later with the entire cache.
        let clip = URL(fileURLWithPath:"Assets/demo-0.mp3")
        reopened.confirmCredits = { estimates.append($0); return true }
        reopened.recordBlock = { block,_,_ in
            requests += 1
            try FileManager.default.copyItem(at:clip,to:block.file)
        }
        reopened.render(preview:true)
        await reopened.task?.value
        reopened.closePlayer()
        guard let saved = reopened.current, requests == 2, estimates.count == 4 else {
            throw FolioError("Explicit review permits one new recording")
        }
        try FileManager.default.removeItem(at:saved.dir.appendingPathComponent("Segments"))
        reopened.confirmCredits = { estimates.append($0); return false }
        reopened.render(preview:true)
        await reopened.task?.value
        guard requests == 2, estimates.count == 5, reopened.current?.spent == saved.spent else {
            throw FolioError("Losing cached audio must not silently repeat a paid request")
        }
        var recut = Episode(pieces:saved.pieces,options:saved.options,draft:saved.draft)
        recut.originalID = saved.episodeID
        try recut.save()
        defer { try? FileManager.default.removeItem(at:recut.dir) }
        defaults.set(saved.spent,forKey:"creditCap")
        reopened.pick(recut)
        reopened.render(preview:true)
        await reopened.task?.value
        guard requests == 2, reopened.problem != nil, estimates.count == 5 else {
            throw FolioError("A recut must count previous attempts against the episode allowance")
        }
        // B alone holds the new attempt. Remove B and save a stale copy of A
        // before relaunching. A different voice also changes the segment hash.
        defaults.set(100_000,forKey:"creditCap")
        defaults.set("third",forKey:"voiceA")
        reopened.confirmCredits = { _ in true }
        reopened.recordBlock = studio.recordBlock
        reopened.render(preview:true)
        await reopened.task?.value
        guard requests == 3, let charged = reopened.current, charged.id == recut.id,
              charged.spent > saved.spent, charged.outstanding != nil else {
            throw FolioError("The new edition should have one interrupted request")
        }
        try FileManager.default.removeItem(at:recut.dir)
        try saved.save()
        let relaunched = Studio()
        guard let original = Episode.library().first(where: { $0.id == saved.id }) else {
            throw FolioError("The original edition must survive")
        }
        relaunched.pick(original)
        relaunched.hasVoiceKey = { true }
        relaunched.confirmTransmission = { _ in true }
        relaunched.recordBlock = studio.recordBlock
        var reviews = 0
        relaunched.confirmCredits = { _ in reviews += 1; return false }
        defaults.set("fourth",forKey:"voiceA")
        let next = Producer.plan(original,RenderSettings())[0].estimate
        defaults.set(charged.spent + next - 1,forKey:"creditCap")
        relaunched.render(preview:true)
        await relaunched.task?.value
        guard requests == 3, reviews == 0, relaunched.problem?.contains("allowance") == true else {
            throw FolioError("Removing an edition must not restore the episode allowance")
        }
        relaunched.problem = nil
        defaults.set(charged.spent + next,forKey:"creditCap")
        relaunched.render(preview:true)
        await relaunched.task?.value
        guard requests == 3, reviews == 1, relaunched.problem == nil else {
            throw FolioError("A removed edition's interrupted attempt needs review, counted exactly once")
        }
        print("PASS deleted edition charges and uncertainty survive relaunch")
        print("PASS paid approval, changed voice, interrupted delivery, cache loss and episode cap")

        // Another editor saves while a paid response is in flight.
        defaults.set(0,forKey:"creditCap")
        var fresh = Episode.demo
        fresh.id = UUID()
        fresh.sample = false
        fresh.draft = recordingDraft(fresh.draft)
        try fresh.save()
        defer { try? FileManager.default.removeItem(at:fresh.dir) }
        var playingEdition = fresh
        playingEdition.id = UUID()
        playingEdition.originalID = fresh.episodeID
        try attachClip(clip,to:&playingEdition)
        try playingEdition.save()
        defer { try? FileManager.default.removeItem(at:playingEdition.dir) }
        let listener = Studio()
        listener.pick(playingEdition)
        listener.writeExplanation = { _,_,_ in "An explanation during recording." }
        var spokeWhileRecording = false
        listener.readExplanation = { _,_ in spokeWhileRecording = true }
        defer { listener.closePlayer() }
        relaunched.pick(fresh)
        relaunched.confirmCredits = { _ in true }
        var delivered = 0
        relaunched.recordBlock = { block,_,_ in
            delivered += 1
            listener.explain()
            await listener.asideTask?.value
            guard listener.panel == nil, !spokeWhileRecording,
                  listener.problem?.contains("already recording") == true,
                  Episode.library().first(where:{ $0.id == playingEdition.id })?.answers.isEmpty == true else {
                throw FolioError("An explanation must not write another edition during recording")
            }
            var other = fresh
            other.draft.title = "Newer work"
            try other.save()
            try FileManager.default.copyItem(at:clip,to:block.file)
        }
        relaunched.render(preview:true)
        await relaunched.task?.value
        guard delivered == 1, relaunched.problem != nil,
              Episode.library().first(where:{ $0.id == fresh.id })?.draft.title == "Newer work" else {
            throw FolioError("A late paid response must not overwrite a newer draft")
        }
        relaunched.render(preview:true)
        await relaunched.task?.value
        guard delivered == 1, relaunched.problem != nil,
              Episode.library().first(where:{ $0.id == fresh.id })?.draft.title == "Newer work" else {
            throw FolioError("Stale preview must stop before saving or resending")
        }
        print("PASS late audio and stale retries preserve the newer draft")
    }

    static func verifyStaleEditionWrites() async throws {
        var draft = Episode.demo
        draft.sample = false
        try draft.save()
        defer { try? FileManager.default.removeItem(at:draft.dir) }
        let editor = Studio()
        editor.pick(draft)
        draft.spent = 17
        draft.outstanding = "pending.mp3"
        try draft.save()
        editor.script.title = "Second draft"
        var finished = try editor.applyEdits()
        guard finished.spent == 17, finished.outstanding == draft.outstanding else {
            throw FolioError("Saving an edit must preserve another window’s pending request")
        }
        let archive = try Data(contentsOf:finished.archive)
        try attachClip(URL(fileURLWithPath:"Assets/demo-0.mp3"), to:&finished)
        try finished.save()
        editor.undoScript()
        guard editor.problem != nil, editor.script == finished.draft,
              try Data(contentsOf:finished.archive) == archive,
              Episode.library().first(where:{ $0.id == finished.id })?.file == finished.file else {
            throw FolioError("Undo in a stale editor must preserve the newer recording and undo history")
        }

        var sample = Episode.demo
        try attachClip(URL(fileURLWithPath:"Assets/demo-0.mp3"), to:&sample)
        try sample.save()
        let listener = Studio()
        listener.pick(sample)
        listener.explain()
        // Both run on the main actor. Remove the edition before the answer task runs.
        try FileManager.default.removeItem(at:sample.dir)
        await listener.asideTask?.value
        guard !FileManager.default.fileExists(atPath:sample.dir.path), listener.panel == nil,
              listener.explanation.isEmpty, listener.problem?.contains("couldn’t be saved") == true else {
            throw FolioError("An explanation must not recreate a removed edition")
        }
        listener.closePlayer()
        print("PASS stale Undo and explanations leave newer and removed editions alone")
    }

    static func verifyDeeper(_ sample: Episode) async throws {
        var heard = sample
        heard.id = UUID()
        heard.sample = false
        heard.options.seconds = 300
        heard.options.flexible = true
        heard.bookID = UUID()
        heard.pieces.append(SourcePiece(label:"Second visit",text:"""
            Restaurants often print a suggested tip beside the total. A table that shares dishes may argue about who pays for the wine. \
            Splitting a bill evenly is quick, yet the person who ordered soup pays for somebody else's steak. \
            Some cafés ask each guest to pay at the counter because it avoids the argument entirely.
            """))
        guard let recording = sample.file else { throw FolioError("Expected the demo recording") }
        try FileManager.default.createDirectory(at:heard.dir,withIntermediateDirectories:true)
        try FileManager.default.copyItem(at:recording,to:heard.dir.appendingPathComponent(recording.lastPathComponent))
        try heard.save()
        let studio = Studio()
        studio.recordBlock = { _,_,_ in throw FolioError("Going deeper must wait for a review before recording") }
        studio.pick(heard)
        studio.deepen(5)
        await studio.task?.value
        guard studio.problem == nil, studio.page == .script, let next = studio.current, next.id != heard.id,
              next.episodeID != heard.episodeID, next.follows?.part == 2, next.follows?.title == heard.draft.title,
              !next.finished, next.spent == 0,
              next.options.seconds == 300, next.options.limit == 300, heard.options.limit == 360,
              next.bookID == heard.bookID, next.key == heard.key else {
            throw FolioError(studio.problem ?? "Going deeper must open a second part for review")
        }
        let script = next.draft.sections.flatMap(\.lines).map(\.text).joined(separator:" ")
        guard script.contains("suggested tip"), !script.contains("billionaire walks in"),
              Episode.library().contains(where:{ $0.id == heard.id && $0.finished }) else {
            throw FolioError("Part two must use new material and leave part one alone")
        }
        for episode in [heard,next] { try FileManager.default.removeItem(at:episode.dir) }
        print("PASS Go deeper opens part two for review with new material, the same book and the same cover")
    }

    static func verifySavedGapRepair(_ sample: Episode) async throws {
        var original = sample
        original.id = UUID()
        original.sample = false
        original.bookID = UUID()
        let first = SourcePiece(label:"Item 1 · page.jpg", text:"", warning:"Unreadable", sourceOrder:0)
        let last = SourcePiece(label:"Item 3 · page.jpg", text:"", sourceOrder:2)
        original.pieces[0].text = "Some restaurants divide the bill equally among all the diners at a table."
        original.pieces[0].sourceOrder = 1
        // Keep the plan supported so the preview reaches the paid approval check.
        let plan = EpisodePlan(thesis:"A tip is an extra payment for the server.",
                               conclusion:original.pieces[0].text)
        original.options.episodePlan = plan
        original.options.focus = "How do we split the bill?"
        original.gaps = [first, last]
        original.omissions = [first.label, last.label]
        try attachClip(sample.file!, to:&original)
        try original.save()
        let studio = Studio()
        studio.pick(studio.library.first { $0.id == original.id }!)
        var requests = 0
        studio.recordBlock = { _,_,_ in requests += 1; throw CancellationError() }
        let text = plan.thesis + " Some restaurants add it automatically for groups of six or more."
        studio.repairGap(first.passageID!, text:text)
        studio.stop()
        await studio.task?.value
        guard studio.current?.id == original.id, Episode.library().filter({ $0.bookID == original.bookID }).count == 1
        else { throw FolioError("Cancelling repair must keep only the original") }

        studio.repairGap(first.passageID!, text:text)
        await studio.task?.value
        let saved = Episode.library()
        guard studio.page == .script, requests == 0,
              let revised = saved.first(where:{ $0.id == studio.current?.id }), revised.id != original.id,
              revised.episodeID == original.episodeID,
              revised.bookID == original.bookID, !revised.finished, revised.spent == 0,
              revised.pieces.first?.passageID == first.passageID, revised.pieces.first?.captureID == first.captureID,
              revised.pieces.first?.text == text, revised.pieces.first?.warning == "",
              revised.draft.sections.contains(where:{ $0.passageIDs?.contains(first.passageID!) == true }),
              revised.gaps == [last], revised.omissions == [last.label],
              revised.transcript(true).contains("Skipped " + last.label + "."),
              let old = saved.first(where:{ $0.id == original.id }), old.finished, old.file == original.file,
              old.draft == original.draft, old.gaps == original.gaps, old.pieces == original.pieces,
              try Data(contentsOf:old.file!) == Data(contentsOf:sample.file!)
        else { throw FolioError(studio.problem ?? "Reopen both versions with distinct evidence and unchanged audio") }
        let defaults = UserDefaults.standard
        defaults.set(true,forKey:"useEleven")
        defaults.set(100_000,forKey:"creditCap")
        defaults.set("first",forKey:"voiceA")
        defaults.set("second",forKey:"voiceB")
        defer {
            defaults.set(false,forKey:"useEleven")
            for key in ["voiceA","voiceB","creditCap"] { defaults.removeObject(forKey:key) }
        }
        studio.pick(revised)
        studio.script.notice = "" // Exercise the repair rule without a guided reading warning.
        studio.hasVoiceKey = { true }
        studio.confirmTransmission = { _ in true }
        var estimates = [Int]()
        studio.confirmCredits = { estimates.append($0); return false }
        studio.render(preview:true)
        await studio.task?.value
        guard estimates.count == 1, estimates[0] > 0, requests == 0, studio.current?.spent == 0
        else { throw FolioError("Even a below-cap paid preview needs approval after repair") }
        let declinedEstimate = estimates[0]
        studio.confirmCredits = { estimates.append($0); return true }
        studio.render(preview:true)
        await studio.task?.value
        guard estimates == [declinedEstimate, declinedEstimate], requests == 1
        else { throw FolioError("Approving the repaired preview must start exactly one recording request") }
        studio.recut(60)
        await studio.task?.value
        guard let cut = studio.current, cut.id != revised.id else { throw FolioError("Missing repaired recut") }
        for edition in [revised, cut] {
            let lines = edition.draft.sections.flatMap(\.lines).map(\.text)
            guard lines.starts(with:[original.options.focus, plan.thesis]), lines.last == plan.conclusion,
                  lines.filter({ $0 == plan.thesis }).count == 1 else {
                throw FolioError("Repair and recut must honor the saved Producer plan exactly once")
            }
        }
        for episode in [original,revised,cut] { try FileManager.default.removeItem(at:episode.dir) }
        print("PASS cancel and retry a saved repair, review a new draft and reopen the untouched recording")
    }

    static func verifySameNamedGaps() async throws {
        let root = FolioPaths.root
        let files = try ["a", "b"].map { name -> URL in
            let folder = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent("page.jpg")
            try Data(name.utf8).write(to: file)
            return file
        }
        let notes = root.appendingPathComponent("water.txt")
        try "Rivers carry water to the ocean.".write(to: notes, atomically: true, encoding: .utf8)
        let studio = Studio()
        studio.plan(question: "Where does the water go?")
        studio.accept(files + [files[0], notes], explicit: true)
        studio.create()
        await studio.task?.value
        guard studio.page == .sources, studio.pieces.count == 3 else {
            throw FolioError("A repeated file must appear only once")
        }
        let pages = Array(studio.pieces.prefix(2))
        guard Set(pages.compactMap(\.captureID)).count == 2 else {
            throw FolioError("Each imported file needs a distinct capture identity")
        }
        studio.pieces.append(pages[1])
        var offered = [String]()
        try await studio.makeScript { offered = $0; return false }
        guard offered == pages.map(\.label), Set(offered).count == 2 else {
            throw FolioError("Review must distinguish two unreadable page.jpg files and count a repeated view once")
        }
        studio.pieces[0].text = "Streams carry rainwater down the hillside."
        studio.removeSource(1)
        try await studio.makeScript { $0 == [pages[1].label] }
        guard let saved = studio.current, let reopened = Episode.library().first(where: { $0.id == saved.id }),
              reopened.pieces.first?.passageID == pages[0].passageID,
              reopened.pieces.first?.captureID == pages[0].captureID, reopened.gaps == [pages[1]],
              reopened.omissions == [pages[1].label], let note = reopened.coverageNote else {
            throw FolioError("Repairing one page must leave the other gap after reopening")
        }
        for output in [note, reopened.transcript(), reopened.transcript(true)] {
            guard output.components(separatedBy: pages[1].label).count == 2 else {
                throw FolioError("Disclose the remaining page once per output")
            }
        }
        try FileManager.default.removeItem(at: reopened.dir)
        print("PASS same-named captures survive correction, approval, reopening and export")
    }

    static func verifyPDFCoverage() async throws {
        let url = FolioPaths.root.appendingPathComponent("reading.pdf")
        var box = CGRect(x: 0, y: 0, width: 850, height: 600)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { throw FolioError("Cannot create PDF") }
        pdf.beginPDFPage(nil)
        let line = NSAttributedString(string: "Water flows downhill from the mountain slopes to the rivers below. Streams carry rainwater to the ocean.",
                                      attributes: [.font: NSFont.systemFont(ofSize: 12)])
        pdf.textPosition = CGPoint(x: 20, y: 400)
        CTLineDraw(CTLineCreateWithAttributedString(line), pdf)
        pdf.endPDFPage()
        pdf.beginPDFPage(nil)
        pdf.endPDFPage()
        pdf.closePDF()

        let studio = Studio()
        studio.plan(question: "Where does the water go?")
        studio.accept([url])
        studio.create()
        await studio.task?.value
        guard studio.page == .sources, studio.pieces.count == 2,
              studio.sourceCoverage.contains("1 of 2 PDF pages readable (50%)") else {
            throw FolioError("Show the known two-page PDF total before writing")
        }
        let page = studio.pieces[0]
        studio.pieces[0].warning = "Check the extracted text."
        guard studio.pieces.map(\.reviewStatus) == ["Uncertain", "Missing"], !studio.sourceCoverage.contains("%")
        else { throw FolioError("An uncertain reading cannot establish a percentage") }
        studio.correctSource(0, text: "  ")
        do {
            try await studio.makeScript { _ in false }
            throw FolioError("Empty pages cannot become an episode")
        } catch let error as FolioError where error.message.contains("No readable source") {}
        studio.correctSource(0, text: page.text)
        studio.correctSource(1, text: "Additional details about mountain slopes.")
        guard studio.pieces[0].reviewStatus == "Readable", studio.sourceCoverage.contains("100%")
        else { throw FolioError("Correcting both pages must restore the PDF total") }
        studio.skipSource(1)
        studio.undoMove()
        guard Studio().sourceCoverage.contains("100%") else { throw FolioError("Undo retained a skipped page") }
        studio.undoMove()
        let resumed = Studio()
        guard resumed.sourceCoverage.contains("50%") else { throw FolioError("Review lost a skipped page") }
        try await resumed.makeScript { $0 == ["reading.pdf · p. 2"] }
        guard let saved = resumed.current, let episode = Episode.library().first(where: { $0.id == saved.id }),
              episode.transcript().contains("1 of 2 PDF pages readable (50%)"),
              episode.transcript(true).contains("Partial source. Skipped reading.pdf · p. 2") else {
            throw FolioError("Keep the skipped PDF page in the denominator after reopening")
        }
        try FileManager.default.removeItem(at: episode.dir)
        print("PASS known PDF coverage survives a skip and reopening")
    }

    static func verifyRemovedGap() async throws {
        guard let ffmpeg = MediaTool.url else { throw FolioError("Missing ffmpeg") }
        let root = FolioPaths.root
        let video = root.appendingPathComponent("pages.mp4")
        for (index, line) in ["Rain falls on the mountain slopes.", "", "Rivers carry water to the ocean."].enumerated() {
            let page = NSImage(size: NSSize(width: 1280, height: 720))
            page.lockFocus()
            (line.isEmpty ? NSColor.black : NSColor.white).setFill()
            NSRect(origin: .zero, size: page.size).fill()
            (line as NSString).draw(at: NSPoint(x: 60, y: 330), withAttributes: [
                .font: NSFont.systemFont(ofSize: 50, weight: .bold), .foregroundColor: NSColor.black
            ])
            page.unlockFocus()
            guard let tiff = page.tiffRepresentation,
                  let bytes = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
            else { throw FolioError("Cannot render page") }
            try bytes.write(to: root.appendingPathComponent("page-\(index).png"))
        }
        let encode = Process()
        encode.executableURL = ffmpeg
        encode.arguments = ["-nostdin", "-loglevel", "error", "-y", "-framerate", "1/2", "-i",
                            root.appendingPathComponent("page-%d.png").path, "-an", "-vf", "fps=10",
                            "-c:v", "libx264", "-g", "10", "-pix_fmt", "yuv420p", video.path]
        try encode.run()
        encode.waitUntilExit()
        guard encode.terminationStatus == 0 else { throw FolioError("Cannot encode silent pages") }

        let studio = Studio()
        studio.plan(question: "Where does the water go?")
        studio.accept([video])
        studio.create()
        await studio.task?.value
        let pages = studio.pieces
        let gap = "pages.mp4 · 00:02"
        guard studio.page == .sources, pages.count == 3, pages[1].label == gap,
              pages[1].text.isEmpty, !pages[0].text.isEmpty, !pages[2].text.isEmpty
        else { throw FolioError(studio.problem ?? "Expected two readable pages around a blank interval") }
        studio.removeSource(1)
        var prompts = [[String]]()
        try await studio.makeScript { prompts.append($0); return false }
        guard prompts == [[gap]], studio.page == .sources, studio.pieces == [pages[0], pages[2]]
        else { throw FolioError("Removing a gap must still offer review with the exact timestamp") }
        studio.start("Writing with the approved gap") {
            try await studio.makeScript { $0 == [gap] }
        }
        await studio.task?.value
        guard !studio.active, studio.problem == nil, studio.page == .script,
              let draft = studio.current, let reopened = Episode.library().first(where: { $0.id == draft.id })
        else { throw FolioError("Missing approved draft") }
        for episode in [draft, reopened] {
            guard episode.pieces == [pages[0], pages[2]], episode.omissions == [gap],
                  let sources = episode.coverageNote, !sources.contains("%") else { throw FolioError("Missing source coverage") }
            for tab in [ReaderTab.sources, .transcript, .guide] {
                let pane = ReaderPane(episode:episode, current:0, deck:studio.deck,
                                      tab:.constant(tab), browsing:.constant(nil), textSize:.constant(20))
                guard pane.coverageNotice == sources else {
                    throw FolioError("Missing skipped source in " + tab.rawValue)
                }
            }
            for output in [sources, episode.transcript(), episode.transcript(true)] {
                guard output.contains("Partial source"), output.contains("Coverage unknown"),
                      output.components(separatedBy: gap).count == 2
                else { throw FolioError("Each output must disclose the skipped timestamp exactly once") }
            }
        }
        print("PASS removed video gap survives confirmation and reopening in all three outputs")

        let replacement = root.appendingPathComponent("replacement.txt")
        let restored = "Streams carry rainwater down the hillside."
        try restored.write(to: replacement, atomically: true, encoding: .utf8)
        for useFile in [true, false] {
            studio.plan(question: "Where does the water go?")
            studio.page = .sources
            studio.pieces = pages
            studio.removeSource(1)
            studio.undoMove()
            guard studio.pieces == pages else { throw FolioError("Undo must restore the original interval") }
            if useFile {
                studio.replaceSource(1, with: replacement)
                await studio.task?.value
            } else {
                studio.pieces[1].text = restored
            }
            studio.start("Writing from repaired pages") {
                try await studio.makeScript { _ in preconditionFailure("Resolved gaps need no confirmation") }
            }
            await studio.task?.value
            guard !studio.active, studio.problem == nil, studio.page == .script,
                  let saved = studio.current, saved.id != draft.id,
                  let complete = Episode.library().first(where: { $0.id == saved.id }),
                  complete.pieces.count == 3, complete.pieces[1].text.contains(restored),
                  complete.pieces[1].passageID == pages[1].passageID,
                  complete.pieces[1].captureID == pages[1].captureID,
                  complete.omissions == nil, complete.coverageNote?.contains("Coverage unknown") == true,
                  complete.transcript().contains("Coverage unknown"), complete.transcript(true).contains("Coverage unknown"),
                  !complete.transcript().contains("Partial source"),
                  !complete.transcript(true).contains("Partial source")
            else { throw FolioError("Repaired material must replace the gap without a stale omission") }
        }
        studio.plan(question: "Review all gaps")
        studio.page = .sources
        let blank = SourcePiece(label: "book.pdf · p. 9", text: "  \n")
        studio.pieces = pages + [blank, blank]
        studio.removeSource(0) // A readable page removed deliberately is not a gap.
        studio.removeSource(2)
        studio.removeSource(0)
        studio.undoMove()
        var combined = [String]()
        try await studio.makeScript { combined = $0; return false }
        guard combined.count == 2, Set(combined) == Set([gap, blank.label])
        else { throw FolioError("Report each removed or visible gap once, excluding readable removals") }
        print("PASS Undo, replacement and typed corrections clear gaps without claiming full video coverage")
    }

    static func verifyStudio(_ sample: Episode, out: URL) async throws {
        let local = Studio()
        local.defaults.set(false,forKey:"review")
        defer { local.defaults.set(false,forKey:"review") }
        guard local.page == .create else { throw FolioError("Folio should open in Studio") }
        local.seconds = 300
        local.openBookshelf()
        guard local.page == .bookshelf else { throw FolioError("Missing Bookshelf") }
        local.bookMatches = [
            BookMatch(title:"The Time Machlne",confidence:0.8499),
            BookMatch(title:"The Invisible Man",confidence:0.85),
            BookMatch(title:"The War of the Worlds",confidence:0.8501)
        ]
        guard local.bookMatches.map(\.include) == [false, true, true],
              local.bookMatches.map(\.isLowConfidence) == [true, false, false] else {
            throw FolioError("Only matches below 85% should start unchecked with a warning")
        }
        local.bookMatches[0].include = true
        local.bookMatches[0].title = "The Time Machine"
        local.bookMatches[0].author = "H. G. Wells"
        local.bookMatches[1].include = false
        local.bookMatches[2].include = false
        local.saveMatches()
        let savedShelf = try Bookshelf()
        guard let book = savedShelf.books.first, savedShelf.books == [book], local.shelf?.books == [book],
              book.title == "The Time Machine", book.author == "H. G. Wells" else {
            throw FolioError("Only the corrected, selected title should survive reopening")
        }
        print("PASS confirmed books persist and skipped titles stay off the shelf")
        local.plan(book:book)
        guard local.page == .create, local.items.isEmpty, local.library.isEmpty,
              local.selectedBook?.id == book.id, local.target.seconds == 300 else {
            throw FolioError("A title alone should open a plan and never supply evidence")
        }
        local.openQuestion()
        guard local.page == .ask else { throw FolioError("Ask Folio should be optional") }
        local.plan(question:"  Why do averages mislead?  ")
        for (requested, maximum) in [(300,360), (1020,1200), (1800,1980), (304,364)] {
            local.seconds = requested
            var preview: Int?
            local.offerExtraTime { limit in
                preview = limit
                return false
            }
            guard preview == maximum, local.target.limit == Double(requested) else {
                throw FolioError("Cancel must preserve the strict limit after previewing the maximum")
            }
        }
        local.seconds = 300
        local.offerExtraTime { $0 == 360 }
        guard Studio().target.limit == 360 else {
            throw FolioError("Reopening must preserve the approved five-minute extension")
        }
        guard local.page == .create, local.target.focus == "Why do averages mislead?",
              local.target.limit == 360, local.selectedBook == book, local.items.isEmpty, local.reviewPlan else {
            throw FolioError("Ask Folio must keep the chosen book and time without treating the question as evidence")
        }
        print("PASS Studio → Bookshelf → Studio retains the clock without making up a source")
        local.addText("# A different kind of average\n\n" + sample.pieces[0].text)
        precondition(local.jacketTitle == "A different kind of average")
        local.jacket.title = "  Measuring the middle  "
        local.jacket.palette = 2
        let originalKey = local.jacket.key
        precondition(originalKey.hasPrefix("sheet/2/") && Stock.of(originalKey) == Stock.palette[2])
        var classic = sample
        classic.sample = false
        classic.jacketID = "print/2/\(local.jacket.printID.uuidString)"
        let decoded = try JSONDecoder().decode(Episode.self, from: JSONEncoder().encode(classic))
        precondition(decoded.key == classic.jacketID)
        classic.jacketID = "color/3/\(local.jacket.printID.uuidString)"
        let previous = try JSONDecoder().decode(Episode.self, from: JSONEncoder().encode(classic))
        precondition(previous.key == classic.jacketID)
        precondition(Set(Jacket.labels.indices.map { local.jacket.key(for: $0) }).count == Stock.palette.count)
        local.priorItems = local.items
        local.items = []
        local.undoMove()
        precondition(local.jacket.key == originalKey && local.jacketTitle == "Measuring the middle")
        var revised: Int?
        local.changeDuration(60) { limit in
            revised = limit
            return false
        }
        guard revised == 72, local.target.limit == 60, Studio().target.limit == 60 else {
            throw FolioError("A duration edit must preview the revised maximum and discard stale approval")
        }
        local.offerExtraTime { $0 == 72 }
        let missing = SourcePiece(label:"pages.mp4 · 00:02",text:"",warning:"Unreadable frame")
        local.pieces = sample.pieces + [missing]
        try await local.makeScript(confirmOmission: { _ in false })
        guard local.library.isEmpty, local.pieces.last == missing else { throw FolioError("Review must preserve the gap and pause writing") }
        local.start("Writing from approved pages") {
            try await local.makeScript(confirmOmission: { $0 == [missing.label] })
        }
        await local.task?.value
        let saved = Episode.library()
        guard local.page == .script, !local.reviewPlan, local.current?.finished == false else {
            throw FolioError("An Ask Folio plan pauses at the outline before recording and leaves the next plan alone")
        }
        guard let first = saved.first, first.pieces == sample.pieces,
              first.transcript().contains(missing.label), first.transcript(true).contains(missing.label) else {
            throw FolioError("A skipped page must be disclosed, never cited as evidence")
        }
        print("PASS approved gaps persist in the transcript and guide, outside the evidence")
        guard saved.first?.bookID == book.id, saved.first?.options.focus == "Why do averages mislead?",
              saved.first?.options.limit == 72, local.target.limit == 60, local.selectedBook == nil, local.target.focus.isEmpty else {
            throw FolioError("The question and book belong to the saved episode, not the next one")
        }
        print("PASS Ask Folio and Bookshelf feed a single saved brief in Studio")
        precondition(saved.first?.draft.title == "Measuring the middle" && saved.first?.key == originalKey)
        precondition(local.items.isEmpty && local.jacket.customTitle.isEmpty)
        let legacy = try JSONDecoder().decode(Episode.self,from:JSONEncoder().encode(sample))
        precondition(legacy.key == "sample")
        precondition(TimelineScale.time(at: -5, width: 400, duration: 100) == 0)
        precondition(TimelineScale.time(at: 250, width: 400, duration: 100) == 62.5)
        precondition(TimelineScale.time(at: 410, width: 400, duration: 100) == 100)
        precondition(TimelineScale.chapter(at: 54, marks: [0,30,54]) == 2)
        var original = sample
        original.sample = false
        original.draft = recordingDraft(original.draft)
        original.bookID = book.id
        original.options.focus = "Why do averages mislead?"
        try local.retain(original)
        local.script = original.draft
        local.script.sections[0].lines[0].text = "Keep my edited opening."
        var expected = local.script
        local.section = 1
        local.regenerate()
        await local.task?.value
        guard local.script.sections[1] != expected.sections[1] else {
            throw FolioError(local.problem ?? "New take did not replace the second chapter")
        }
        local.section = 2
        local.script.sections[2].title = "Keep my edited closing."
        expected.sections[2].title = local.script.sections[2].title
        local.undoScript()
        guard local.script == expected, local.section == 1, local.current?.draft == original.draft,
              local.current?.finished == true else {
            throw FolioError("Undoing a new take must preserve other edits and the saved mix")
        }
        local.undoScript()
        guard local.script == original.draft, !local.canUndoScript else {
            throw FolioError("The next Undo must return to the saved draft without stale history")
        }
        print("PASS Undo reverts just the new take before reverting unsaved edits")
        local.section = 1
        local.removeChapter()
        guard local.script.takeaways != original.draft.takeaways, local.script.quiz != original.draft.quiz else {
            throw FolioError("Chapter removal did not update the listening guide")
        }
        local.undoScript()
        guard local.script == original.draft, !local.canUndoScript else {
            throw FolioError("Undo must restore the entire saved guide before applying edits")
        }
        local.section = 1
        local.removeChapter()
        let shorter = try local.applyEdits()
        guard shorter.draft.sections == [original.draft.sections[0], original.draft.sections[2]],
              !shorter.draft.takeaways.contains(sample.draft.takeaways[1]),
              !shorter.draft.quiz.contains(sample.draft.quiz[1]),
              !shorter.finished, shorter.previous()?.finished == true,
              shorter.previous()?.draft == original.draft else { throw FolioError("Edits damaged the prior recording or guide") }
        guard let recording = original.file, let opening = Producer.plan(shorter, RenderSettings()).first else {
            throw FolioError("Expected a recording and an opening block")
        }
        let audio = try Data(contentsOf:recording)
        let fixture = FolioPaths.root.appendingPathComponent("preview.wav")
        try FileManager.default.createDirectory(at:opening.file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try FileManager.default.copyItem(at:fixture,to:opening.file)
        guard opening.cached else { throw FolioError("Expected a cached opening for offline preview") }
        local.render(preview:true)
        await local.task?.value
        guard !local.active, local.problem == nil, local.isExcerpt else {
            throw FolioError(local.problem ?? "Preview did not open")
        }
        local.section = 1
        local.removeChapter()
        let edited = try local.applyEdits()
        guard edited.draft.sections.count == 1, !edited.finished, !local.isExcerpt else {
            throw FolioError("A second edit must stop the preview and save a one-chapter draft")
        }
        let reopened = Studio()
        guard let draft = reopened.library.first(where:{ $0.id == edited.id }), draft.draft == edited.draft,
              draft.id != original.id, draft.episodeID == original.id,
              reopened.library.contains(where:{ $0.id == original.id && $0.finished && $0.draft == original.draft }) else {
            throw FolioError("The latest draft must survive reopening")
        }
        reopened.pick(draft)
        reopened.undoScript()
        guard let restored = Episode.library().first(where:{ $0.id == original.id }),
              restored.finished, restored.draft == original.draft, reopened.script == original.draft,
              restored.marks == original.marks, restored.duration == original.duration,
              let file = restored.file, file == recording, try Data(contentsOf:file) == audio,
              try FolioAudio.duration(file) > 0 else {
            throw FolioError("Undo after preview and two edits must recover the matching script, markers and recording")
        }
        print("PASS repeated edits preserve the playable edition across relaunch")

        // A new title keeps the playable file. Failed replacement mixes must not consume Undo.
        reopened.script.title = "Another title"
        let renamed = try reopened.applyEdits()
        reopened.render()
        reopened.stop()
        await reopened.task?.value
        guard !reopened.active, reopened.problem == nil, renamed.previous()?.draft == original.draft else {
            throw FolioError("Cancelling a recording must leave the prior edition available")
        }
        for block in Producer.plan(renamed,RenderSettings()) where !block.cached {
            try FileManager.default.copyItem(at:fixture,to:block.file)
            guard block.cached else { throw FolioError("Missing local recording fixture") }
        }
        var declined = false
        reopened.acceptLength = { _ in declined = true; return false }
        reopened.render()
        await reopened.task?.value
        guard declined, !reopened.active, reopened.problem == nil,
              reopened.note.contains("The complete mix runs"),
              reopened.script == renamed.draft, reopened.current?.draft == renamed.draft else {
            throw FolioError(reopened.problem ?? "Expected the overlong mix to be rejected")
        }
        reopened.problem = nil
        guard renamed.previous()?.draft == original.draft else {
            throw FolioError("A rejected mix must not replace the prior edition on disk")
        }
        reopened.undoScript()
        guard reopened.script == original.draft, reopened.current?.file == recording else {
            throw FolioError("Failed recordings must leave Undo available in Studio")
        }
        print("PASS cancelled and overlong recordings preserve the prior edition")

        reopened.recut(60)
        await reopened.task?.value
        guard let cut = reopened.current, cut.id != original.id, cut.bookID == book.id,
              cut.options.focus == original.options.focus, cut.options.seconds == 60,
              Episode.library().contains(where:{ $0.id == original.id && $0.finished }) else {
            throw FolioError("Creating a shorter edition must keep the original available")
        }
        print("PASS chapter removal updates the guide, Undo restores audio, and a new cut preserves the original")
        try await verifyEditions(reopened, original: original, cut: cut, recording: recording)
        let png = out.appendingPathComponent("sample-cover.png")
        try await CoverExport.write(sample, audio: false, to: png)
        let dimensions = NSBitmapImageRep(data: try Data(contentsOf:png))
        precondition(dimensions?.pixelsWide == 1200 && dimensions?.pixelsHigh == 1200)
        let mp3 = FolioPaths.root.appendingPathComponent("Tagged.mp3")
        try await CoverExport.write(sample, audio: true, to: mp3)
        let data = try Data(contentsOf: mp3)
        for tag in ["APIC", "TIT2", "TPE1"] {
            precondition(data.range(of: Data(tag.utf8)) != nil)
        }
        let savedTime = try FolioAudio.duration(mp3)
        precondition(abs(savedTime - sample.duration) < 0.2)
        print("PASS cover selection, undo and persistence, seek math, PNG and tagged MP3 export")
    }

    static func verifyEditions(_ studio: Studio, original: Episode, cut: Episode, recording: URL) async throws {
        let originalBytes = try Data(contentsOf:recording)
        studio.recut(45)
        await studio.task?.value
        guard let second = studio.current, second.id != cut.id else {
            throw FolioError(studio.problem ?? "Expected a recut of the first cut")
        }
        // A legacy entry has no lineage, even with the same title, book and cover.
        var unrelated = original
        unrelated.id = UUID()
        try attachClip(recording, to: &unrelated)
        try unrelated.save()
        var expected = [original]
        for (index, draft) in [cut, second].enumerated() {
            var edition = draft
            edition.draft.title = "Cut \(index + 1)"
            edition.draft.sections[0].source = "Reading \(index + 1)"
            edition.marks = [0, Double(index + 5)]
            edition.duration = original.duration
            try attachClip(recording, to: &edition)
            try edition.save()
            expected.append(edition)
        }
        for (index, edition) in expected.enumerated() {
            studio.pick(edition)
            studio.deck.seek(Double(index + 10))
        }
        studio.closePlayer()
        let reopened = Studio()
        guard let group = reopened.episodeGroups.first(where: { $0.id == original.id }),
              Set(group.editions.filter(\.finished).map(\.id)) == Set(expected.map(\.id)),
              group.editions.filter({ !$0.finished }).count == 2,
              reopened.episodeGroups.first(where: { $0.id == unrelated.id })?.editions.count == 1 else {
            throw FolioError("Recuts must stay together without absorbing same-title legacy entries")
        }
        for (index, edition) in expected.enumerated() {
            guard let saved = group.editions.first(where: { $0.id == edition.id }) else {
                throw FolioError("Missing edition")
            }
            reopened.pick(saved)
            guard reopened.page == .play, reopened.deck.elapsed == Double(index + 10),
                  reopened.current?.marks == edition.marks, reopened.script == edition.draft else {
                throw FolioError("Each edition must restore its own position, chapters, title and sources")
            }
        }
        reopened.closePlayer()
        reopened.pick(expected[2])
        reopened.editScript(chapter:0)
        reopened.script.title = "An interrupted edit"
        // Make the destination unavailable during the next write, then remount it.
        let fm = FileManager.default
        let detached = FolioPaths.root.appendingPathComponent("Detached")
        try fm.moveItem(at:expected[2].dir,to:detached)
        reopened.script.title = "Failed write"
        try fm.moveItem(at:detached,to:expected[2].dir)
        guard reopened.problem != nil else { throw FolioError("A failed autosave must be reported") }
        let recovered = Studio()
        guard let latest = recovered.library.first(where:{ $0.id == expected[2].id }),
              latest.draft == expected[2].draft, latest.finished else {
            throw FolioError("Autosave must leave the completed edition untouched")
        }
        recovered.pick(latest)
        recovered.editScript(chapter:0)
        guard recovered.script.title == "An interrupted edit" else {
            throw FolioError("Reopening the editor must recover uncommitted changes")
        }
        let revision = try recovered.applyEdits()
        let opening = Producer.plan(revision, RenderSettings())[0]
        try FileManager.default.copyItem(at:FolioPaths.root.appendingPathComponent("preview.wav"),to:opening.file)
        for _ in 0..<2 {
            recovered.render(preview:true)
            await recovered.task?.value
            guard recovered.isExcerpt else { throw FolioError(recovered.problem ?? "Failed repeated preview") }
        }
        recovered.closePlayer()
        let restored = Studio()
        guard let earliest = restored.library.first(where:{ $0.id == original.id }),
              let audio = earliest.file, try Data(contentsOf:audio) == originalBytes else {
            throw FolioError("Missing original master after two previews")
        }
        restored.pick(earliest)
        guard restored.deck.elapsed == 10, restored.script == original.draft, restored.current?.marks == original.marks else {
            throw FolioError("The earliest recording must reopen with its own script, position and markers")
        }
        restored.closePlayer()
        print("PASS interrupted edits and repeated previews preserve three playable editions")
        print("PASS recuts resume independently after reopening and unrelated legacy entries stay separate")
    }

    static func verifyExplanations(_ sample: Episode) async throws {
        var a = sample
        a.id = UUID()
        a.sample = false
        try attachClip(sample.file!, to:&a)
        try a.save()
        var b = try a.revision(a.draft)
        b.draft.title = "A different cut"
        b.draft.takeaways = ["Check the middle bill."]
        b.duration = 40
        b.marks = [0, 12, 28]
        b.position = 21
        b.filename = "Edition.wav"
        try FileManager.default.copyItem(at:FolioPaths.root.appendingPathComponent("preview.wav"), to:b.file!)
        try b.save()
        defer {
            try? FileManager.default.removeItem(at:a.dir)
            try? FileManager.default.removeItem(at:b.dir)
        }
        let aBytes = try Data(contentsOf:a.file!)
        let bBytes = try Data(contentsOf:b.file!)
        let studio = Studio()
        var finish: (() -> Void)?
        studio.readExplanation = { _, completion in finish = completion }
        studio.pick(a)
        // Hold the writer across a switch, even when cancellation is requested.
        var delayed: CheckedContinuation<String, Never>?
        studio.writeExplanation = { _, _, _ in
            await withCheckedContinuation { delayed = $0 }
        }
        studio.deck.seek(10)
        studio.deck.play()
        guard studio.deck.playing else { throw FolioError("Could not start edition A") }
        studio.explain()
        let pending = studio.asideTask
        for _ in 0..<100 where delayed == nil { try await Task.sleep(for:.milliseconds(10)) }
        guard let answer = delayed else { throw FolioError("Expected a pending answer") }
        studio.pick(b)
        answer.resume(returning:"A delayed answer")
        await pending?.value
        guard studio.current?.id == b.id, studio.panel == nil, finish == nil,
              !studio.deck.playing, studio.deck.elapsed == 21 else {
            throw FolioError("An answer prepared for A must not reach B")
        }

        studio.pick(a)
        for playing in [true, false] {
            studio.writeExplanation = { _, _, _ in throw FolioError("Simulated failure") }
            studio.deck.seek(10)
            if playing { studio.deck.play() }
            guard studio.deck.playing == playing else { throw FolioError("Unexpected starting state") }
            studio.explain()
            let moment = studio.deck.elapsed
            await studio.asideTask?.value
            guard studio.panel == nil, studio.problem != nil, finish == nil,
                  studio.deck.playing == playing, studio.deck.elapsed == moment else {
                throw FolioError("A failed answer must report the error and restore the paused moment")
            }
            studio.problem = nil
            studio.deck.pause()
        }
        // An unreadable manifest must prevent an explanation from saving.
        let manifest = a.dir.appendingPathComponent("Episode.json")
        let backup = a.dir.appendingPathComponent("SavedManifest.json")
        let files = FileManager.default
        studio.writeExplanation = { _, _, _ in "An answer that cannot be saved." }
        for playing in [true, false] {
            studio.deck.seek(10)
            if playing { studio.deck.play() }
            try files.moveItem(at:manifest,to:backup)
            try files.createDirectory(at:manifest,withIntermediateDirectories:false)
            studio.explain()
            let moment = studio.deck.elapsed
            await studio.asideTask?.value
            try files.removeItem(at:manifest)
            try files.moveItem(at:backup,to:manifest)
            guard studio.panel == nil, studio.problem?.contains("saved") == true,
                  finish == nil, studio.current?.answers == a.answers,
                  studio.deck.playing == playing, studio.deck.elapsed == moment else {
                throw FolioError("A failed cache write must end the explanation and restore playback")
            }
            studio.problem = nil
            studio.deck.pause()
        }
        var latest = a
        latest.spent = 17
        let attempt = UUID()
        latest.requests = [attempt:Episode.Request(segment:"pending.mp3",credits:17)]
        latest.outstanding = "pending.mp3"
        latest.position = 19
        latest.answers["other exchange"] = "Another window’s answer."
        studio.writeExplanation = { _, _, _ in "A fresh explanation." }
        studio.deck.seek(10)
        studio.explain()
        try latest.save()
        await studio.asideTask?.value
        guard let merged = Episode.library().first(where:{ $0.id == a.id }),
              merged.spent == 17, merged.position == 19,
              merged.requests?[attempt]?.credits == 17,
              merged.outstanding == latest.outstanding,
              merged.answers["other exchange"] == "Another window’s answer.",
              merged.answers.values.contains("A fresh explanation."),
              studio.current?.position == 10, studio.deck.elapsed == 10,
              studio.panel == .explanation else {
            throw FolioError("Caching an answer must preserve newer credits, saved position and answers")
        }
        studio.panel = nil
        studio.writeExplanation = Writer.alternative
        for playing in [true, false] {
            for cancel in [false, true] {
                finish = nil
                studio.deck.seek(10)
                if playing { studio.deck.play() }
                guard studio.deck.playing == playing else { throw FolioError("Unexpected starting state") }
                studio.explain()
                let moment = studio.deck.elapsed
                await studio.asideTask?.value
                guard let completed = finish, studio.panel == .explanation, !studio.deck.playing,
                      abs(moment - 10) < 0.25 else { throw FolioError("Expected an answer at the selected sentence") }
                // A media-key seek during the answer must not change its return point.
                studio.deck.skip(15)
                guard studio.explanationPosition == moment else {
                    throw FolioError("The explanation must display its original return point")
                }
                if cancel { studio.panel = nil } else { completed() }
                guard studio.panel == nil, studio.deck.elapsed == moment, studio.deck.playing == playing else {
                    throw FolioError("Finishing or cancelling should restore the same moment and playback state")
                }
                studio.deck.pause()
            }
        }
        finish = nil
        studio.explain()
        await studio.asideTask?.value
        guard let cancelledFinish = finish else { throw FolioError("Expected a spoken explanation") }
        studio.panel = nil
        finish = nil
        studio.explain()
        await studio.asideTask?.value
        guard let currentFinish = finish else { throw FolioError("Expected a new spoken explanation") }
        cancelledFinish()
        guard studio.panel == .explanation, !studio.deck.playing else {
            throw FolioError("An old callback must not close a new explanation on the same player")
        }
        currentFinish()

        finish = nil
        studio.deck.seek(10)
        studio.deck.play()
        guard let player = studio.deck.player, studio.deck.playing else {
            throw FolioError("Could not start edition A")
        }
        // Freeze the audio clock at the tail while retaining the deck's playing state.
        player.pause()
        let tail = studio.deck.duration - 0.10
        studio.deck.seek(tail)
        studio.explain()
        let tailReturn = studio.deck.elapsed
        await studio.asideTask?.value
        guard let tailFinish = finish, abs(tailReturn - tail) < 0.01 else {
            throw FolioError("Expected an explanation just before the end")
        }
        tailFinish()
        guard studio.deck.playing, studio.deck.elapsed == tailReturn else {
            throw FolioError("Returning from an explanation near the end must resume at that moment")
        }
        studio.deck.pause()
        studio.deck.seek(tail)
        studio.deck.play()
        guard studio.deck.playing, studio.deck.elapsed == 0 else {
            throw FolioError("Playing normally from the end must restart the edition")
        }
        studio.deck.pause()

        finish = nil
        studio.deck.seek(10)
        studio.deck.play()
        guard studio.deck.playing else { throw FolioError("Could not start edition A") }
        studio.explain()
        await studio.asideTask?.value
        let returnPoint = studio.deck.elapsed
        guard let lateFinish = finish, !studio.deck.playing else {
            throw FolioError("Expected a spoken explanation while A is paused")
        }
        studio.pick(b)
        lateFinish()
        guard studio.current?.id == b.id, studio.panel == nil,
              !studio.deck.playing, studio.deck.elapsed == 21 else {
            throw FolioError("A late explanation must not start or move edition B")
        }
        studio.closePlayer()
        let reopened = Studio()
        for (expected, position, bytes) in [(a, returnPoint, aBytes), (b, 21.0, bBytes)] {
            guard let edition = reopened.library.first(where:{ $0.id == expected.id }),
                  let file = edition.file, try Data(contentsOf:file) == bytes,
                  edition.transcript() == expected.transcript(),
                  edition.transcript(true) == expected.transcript(true) else {
                throw FolioError("An explanation changed a saved recording, transcript or guide")
            }
            reopened.pick(edition)
            guard reopened.page == .play, reopened.deck.elapsed == position, !reopened.deck.playing else {
                throw FolioError("Each edition should reopen at its own saved position")
            }
        }
        reopened.closePlayer()
        reopened.pick(b)
        var spokeOutdatedAnswer = false
        reopened.readExplanation = { _, _ in spokeOutdatedAnswer = true }
        reopened.writeExplanation = { _, _, _ in "An answer for a stale edition." }
        var changed = b
        changed.draft.title = "Edited in another window"
        reopened.explain()
        try changed.save()
        await reopened.asideTask?.value
        guard reopened.panel == nil, !spokeOutdatedAnswer, !reopened.deck.playing,
              reopened.deck.elapsed == 21, reopened.problem?.contains("couldn’t be saved") == true,
              let saved = Episode.library().first(where:{ $0.id == b.id }),
              saved.draft == changed.draft, saved.answers == b.answers else {
            throw FolioError("A late answer must not overwrite a changed edition")
        }
        reopened.pick(changed)
        reopened.problem = nil
        reopened.deck.play()
        guard reopened.deck.playing else { throw FolioError("Could not start edition B") }
        reopened.explain()
        let deletedPosition = reopened.deck.elapsed
        try files.removeItem(at:b.dir)
        await reopened.asideTask?.value
        guard !files.fileExists(atPath:b.dir.path), reopened.panel == nil, !spokeOutdatedAnswer,
              reopened.problem?.contains("couldn’t be saved") == true,
              reopened.deck.playing, reopened.deck.elapsed == deletedPosition else {
            throw FolioError("A late answer must not recreate a deleted edition")
        }
        reopened.closePlayer()
        print("PASS explanation completion, cancellation, failure and delayed callbacks preserve both editions")
    }

    /// File existence controls the draft badge. Playback is never started.
    static func attachClip(_ source:URL, to episode:inout Episode) throws {
        try FileManager.default.createDirectory(at:episode.dir,withIntermediateDirectories:true)
        episode.filename = "Clip.mp3"
        try FileManager.default.copyItem(at:source,to:episode.file!)
    }

    /// Read back a picture in the colors it was drawn with.
    struct Print {
        let bitmap: NSBitmapImageRep
        let scale: Int
        var width: Int { bitmap.pixelsWide / scale }
        var height: Int { bitmap.pixelsHigh / scale }

        init(_ file: URL, width: Int) throws {
            guard let page = NSBitmapImageRep(data: try Data(contentsOf: file)),
                  let shot = page.converting(to: .sRGB, renderingIntent: .default) else {
                throw FolioError("Could not read \(file.lastPathComponent)")
            }
            bitmap = shot
            scale = max(1, shot.pixelsWide / width)
        }

        func matches(_ color: Int, _ x: Int, _ y: Int) -> Bool {
            guard let pixel = bitmap.colorAt(x: x * scale, y: y * scale) else { return false }
            let found = [pixel.redComponent, pixel.greenComponent, pixel.blueComponent]
            for (shift, channel) in zip([16, 8, 0], found) {
                let wanted = Double((color >> shift) & 255) / 255
                if abs(wanted - Double(channel)) >= 0.035 { return false }
            }
            return true
        }

        /// The rows between the first and last that hold a color.
        func rows(of color: Int) -> ClosedRange<Int>? {
            let hits = (0..<height).filter { y in (0..<width).contains { matches(color, $0, y) } }
            return hits.isEmpty ? nil : hits[0]...hits[hits.count - 1]
        }
    }

    /// The parts of the look that would fail quietly: a missing typeface, clipped titles and flaps that stay shut.
    static func verifyTypeAndFolds() async throws {
        let narrow = Mona.measure("Listening time", 480, 78), wide = Mona.measure("Listening time", 480, 112)
        let light = Mona.measure("Listening time", 460, 100), bold = Mona.measure("Listening time", 840, 100)
        guard wide > narrow * 1.2, bold > light * 1.04 else { throw FolioError("The typeface ignores its width or weight") }
        // A spoken line is bolder and a little narrower, so it keeps the same line breaks.
        let line = "The two bills in the middle don’t budge. The median only cares which values occupy those spots."
        guard abs(Mona.measure(line, 680, 97) / Mona.measure(line, 460, 100) - 1) < 0.02 else {
            throw FolioError("A spoken line would rewrap")
        }
        let folder = FolioPaths.root
        let face = Stock.canary.front
        for (text, lines) in [("HEN", 1), ("HEN HEN", 2)] {
            let title = Headline(text, size: 100, fitting: 260, lines: lines).padding(30)
                .frame(width: 340, height: 330, alignment: .topLeading).background(.ground).onSheet(.canary).environment(\.colorScheme, .light)
            let file = folder.appendingPathComponent("title-\(lines).png")
            try await capture(title, size: NSSize(width: 340, height: 330), destination: file, settle: .milliseconds(60), minimum: 0)
            guard let ink = try Print(file, width: 340).rows(of: face.ink) else { throw FolioError("The title is missing") }
            // Capitals are 73 points tall at this size, and the next line sits 98 below.
            let expected = 73 + (lines - 1) * 98
            print("Title of \(lines) line(s): ink from \(ink.lowerBound) to \(ink.upperBound), expected \(expected) tall")
            guard abs(ink.count - expected) <= 5 else { throw FolioError("A title is clipped or spaced incorrectly") }
        }
        for seconds in [300, 600, 1200, 2400, 900] {
            let sheet = TimeSheetPicker(seconds: seconds) { _ in }.frame(width: 566, height: 400)
                .background(.shade).onSheet(.canary).environment(\.colorScheme, .light)
            let file = folder.appendingPathComponent("time-\(seconds).png")
            try await capture(sheet, size: NSSize(width: 566, height: 400), destination: file, settle: .milliseconds(60), minimum: 0)
            let shot = try Print(file, width: 566)
            let tones = [face.ink, face.tone1, face.tone2, face.tone1]
            for (index, region) in TimeSheet.regions.enumerated() {
                // Sample beside the lower right corner, clear of the labels and of all but the largest number.
                if seconds == 2400 && index < 2 { continue }
                let x = Int(region.maxX * 566) - 9, y = Int((region.minY + region.height * 0.9) * 400)
                let expected = TimeSheet.fills(seconds)[index] > 0.9 ? tones[index] : face.shade
                guard shot.matches(expected, x, y) else {
                    throw FolioError("At \(seconds) seconds, part \(TimeSheet.stops[index]) of the time sheet has the wrong side up")
                }
            }
        }
        print("PASS type axes, title metrics and the time sheet at five lengths")
    }

    /// Check that a page is printed on its own paper, and that nothing runs off it.
    static func inspect(_ file: URL, scene: String, dark: Bool, width: Int) throws {
        let pages: [String: Stock] = ["studio": .canary, "ask": .tomato, "library": .stone, "welcome": .stone, "bookshelf": .stone,
                                      "loaded": Stock.palette[1], "host-start": .lilac, "reader": .rose, "player": .rose,
                                      "script": .rose, "sources": .rose, "guide": .rose, "chapters": .rose, "working": .rose]
        guard let stock = pages[scene] else { return }
        let shot = try Print(file, width: width)
        let face = dark ? stock.back : stock.front
        guard shot.matches(face.ground, 6, 6) else { throw FolioError("\(file.lastPathComponent) should be printed on \(stock.name)") }
        if scene == "player" || scene == "reader" {
            // Playback is 37 seconds in. The heard part is turned over and the rest is not.
            let y = scene == "player" ? 250 : width == 800 ? 135 : 185
            guard shot.matches(face.ink, 4, y), shot.matches(face.shade, shot.width - 4, y) else {
                throw FolioError("\(file.lastPathComponent) should turn over what was heard")
            }
        }
        guard ["studio", "loaded", "ask", "library", "welcome", "working"].contains(scene) else { return }
        // Every page keeps a clear margin. The fold may cross it.
        let fold = Int((Double(shot.width) * Double(RootView.fold)).rounded())
        func clear(_ x: Int, _ y: Int) -> Bool {
            if x >= fold && x <= fold + 27 { return true }
            return shot.matches(face.ground, x, y) || shot.matches(face.shade, x, y)
        }
        let right = shot.width - 1, bottom = shot.height - 1
        let rows = 0..<shot.height, columns = 0..<shot.width
        var crossed = [String]()
        if !rows.allSatisfy({ clear(3, $0) && clear(12, $0) }) { crossed.append("left") }
        if !rows.allSatisfy({ clear(right - 3, $0) && clear(right - 10, $0) }) { crossed.append("right") }
        if !columns.allSatisfy({ clear($0, 2) && clear($0, 7) }) { crossed.append("top") }
        if !columns.allSatisfy({ clear($0, bottom - 2) && clear($0, bottom - 7) }) { crossed.append("bottom") }
        if !crossed.isEmpty { print("NOTE \(file.lastPathComponent) reaches the \(crossed.joined(separator: ", ")) edge") }
    }

    /// Read a page back with the same text recognition Folio uses for books. The log then
    /// shows what a person can read on each page and where, so a layout can be reviewed without a Mac.
    static func describe(_ file: URL, width: Int) throws {
        guard let page = NSBitmapImageRep(data: try Data(contentsOf: file))?.cgImage,
              let large = CGContext(data: nil, width: page.width * 2, height: page.height * 2, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw FolioError("Could not read \(file.lastPathComponent)") }
        large.interpolationQuality = .high
        large.draw(page, in: CGRect(x: 0, y: 0, width: page.width * 2, height: page.height * 2))
        guard let image = large.makeImage() else { throw FolioError("Could not enlarge \(file.lastPathComponent)") }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.minimumTextHeight = 0.006
        try VNImageRequestHandler(cgImage: image).perform([request])
        let scale = CGFloat(width) / CGFloat(page.width)
        let w = CGFloat(page.width) * scale, h = CGFloat(page.height) * scale
        print("::group::Text on \(file.lastPathComponent)")
        for found in request.results ?? [] {
            guard let text = found.topCandidates(1).first?.string else { continue }
            let box = found.boundingBox
            let x = Int(box.minX * w), y = Int((1 - box.maxY) * h)
            print("\(x),\(y) \(Int(box.width * w))x\(Int(box.height * h)) " + text)
        }
        print("::endgroup::")
    }

    static func capture<Content:View>(_ content:Content, size:NSSize, destination:URL, settle:Duration, minimum:Int = 8000) async throws {
        let frame = NSRect(origin:.zero,size:size)
        let window = NSWindow(contentRect:frame, styleMask:.borderless, backing:.buffered, defer:false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }
        let hosted = NSHostingView(rootView:content)
        hosted.frame = frame
        window.contentView = hosted
        hosted.layoutSubtreeIfNeeded()
        // Host Studio also parses ten files and transitions to the host cards.
        try await Task.sleep(for: settle)
        hosted.layoutSubtreeIfNeeded()
        guard let rep = hosted.bitmapImageRepForCachingDisplay(in:hosted.bounds) else {
            throw FolioError("AppKit could not allocate a capture surface.")
        }
        hosted.cacheDisplay(in:hosted.bounds,to:rep)
        guard let data = rep.representation(using:.png,properties:[:]), data.count > minimum else {
            throw FolioError("Empty frame for \(destination.lastPathComponent)")
        }
        try data.write(to:destination,options:.atomic)
    }
}
