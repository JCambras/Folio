import Foundation

/// Voices read at different speeds. These checks cover what Folio does with what it hears.
struct PaceFixtures {
    private static var misses = 0
    private static func check(_ passed: Bool, _ behavior: String, _ detail: @autoclosure () -> String = "") {
        if !passed { misses += 1 }
        let note = passed || detail().isEmpty ? "" : "\n     got: " + detail()
        FileHandle.standardError.write(Data(((passed ? "PASS " : "FAIL ") + behavior + note + "\n").utf8))
    }

    /// 37 words to open, then 360 more. The fixture clip lasts 13 seconds, or about 170 words a minute.
    private static func episode(limit: Int) -> Episode {
        func line(_ host: Int, _ words: Int) -> SpokenLine {
            SpokenLine(host:host,text:Array(repeating:"tide",count:words-1).joined(separator:" ") + " turns.")
        }
        var options = Episode.demo.options
        options.seconds = limit
        let chapter = SectionDraft(title:"Tides",lines:[line(0,18),line(1,19)] + (0..<6).map { line($0 % 2,60) },source:"Fixture")
        return Episode(pieces:Episode.demo.pieces,options:options,
                       draft:Draft(title:"Tides",sections:[chapter],takeaways:[],quiz:[],notice:""))
    }
    private static func near(_ value: Double?, _ target: Double, _ margin: Double) -> Bool {
        value.map { abs($0 - target) < margin } ?? false
    }
    private static func say(_ value: Double?) -> String { value.map { String(format:"%.1f",$0) } ?? "nothing" }

    static func main() async throws {
        let preferences = UserDefaults.standard
        let keys = ["useEleven","voiceA","voiceB",Pace.store]
        for key in keys { preferences.removeObject(forKey:key) }
        preferences.set(true,forKey:"useEleven")
        preferences.set("abc",forKey:"voiceA")
        preferences.set("def",forKey:"voiceB")
        defer {
            for key in keys { preferences.removeObject(forKey:key) }
            VoiceFixtureURLProtocol.responseCode = 200
            VoiceFixtureURLProtocol.seen = []
        }
        remembering()
        preferences.removeObject(forKey:Pace.store)
        try await planning()
        guard misses == 0 else { throw FolioError("\(misses) pace checks failed.") }
    }

    private static func remembering() {
        check(Pace.planned("new|voices") == 145,"Voices Folio hasn’t heard are planned at 145 words a minute")
        Pace.hear(words:340,seconds:120,voices:"quick|pair")
        check(near(Pace.planned("quick|pair"),170,0.5),"A measured recording sets the pace for those voices",say(Pace.planned("quick|pair")))
        check(Pace.planned("new|voices") == 145,"Other voices keep their own pace")
        Pace.hear(words:60,seconds:0.5,voices:"broken|clip")
        Pace.hear(words:3,seconds:60,voices:"broken|clip")
        check(Pace.planned("broken|clip") == 145,"Damaged or silent clips teach it nothing")
        for _ in 0..<3 { Pace.hear(words:1_000,seconds:1_000/140*60,voices:"changed|voice") }
        for _ in 0..<3 { Pace.hear(words:1_000,seconds:1_000/180*60,voices:"changed|voice") }
        check((158...175).contains(Pace.planned("changed|voice")),"Recent recordings count for more",say(Pace.planned("changed|voice")))
        check(Pace.planned(nil) == 145,"Mac voices keep the pace Folio gives them")
    }

    private static func planning() async throws {
        let settings = RenderSettings()
        let tight = episode(limit:120), roomy = episode(limit:135)
        let blocks = Producer.plan(tight,settings)
        check(blocks[0].words == 37 && blocks.reduce(0) { $0 + $1.words } == 397,"Delivery notes are not counted as spoken words",
              "\(blocks.map(\.words))")
        check(Producer.overrun(tight,blocks,settings) == nil,"No warning before there is anything to go on")

        VoiceFixtureURLProtocol.responseCode = 200
        VoiceFixtureURLProtocol.bytes = try Data(contentsOf:FolioPaths.root.appendingPathComponent("voice-2.mp3"))
        try await Producer.render(blocks[0],settings,solo:false)
        check(near(settings.pace,170,3),"Recording the opening teaches Folio the pace",say(settings.pace))
        let expected = Producer.overrun(tight,blocks,settings)
        check(near(expected,139.5,2.5),"The opening alone shows that the episode will run long",say(expected))

        let other = Producer.plan(roomy,settings)
        check(Producer.overrun(roomy,other,settings) == nil,"No warning when the final mix can close the gap")
        let next = episode(limit:120)
        check(near(Producer.overrun(next,Producer.plan(next,settings),settings),139.5,2.5),"With familiar voices the warning comes before any spending")

        UserDefaults.standard.removeObject(forKey:Pace.store)
        check(near(Producer.overrun(tight,blocks,settings),139.5,2.5),"Saved audio is enough to judge an older draft")
        let mac = RenderSettings(sample:true)
        check(mac.pace == 145 && Producer.overrun(tight,Producer.plan(tight,mac),mac) == nil,"Mac voices never trigger a cost warning")

        let before = Producer.lengthWarning(139.5,tight,Array(blocks.suffix(2)))
        let during = Producer.lengthWarning(139.5,tight,blocks)
        check(before.title == "This episode may run 2:20" && before.detail.contains("2:00") && before.detail.contains("Nothing has been sent"),
              "Before spending, the warning says nothing was sent",before.title + " / " + before.detail)
        check(during.detail.contains("The rest hasn’t been sent") && during.accept == "Let it run 2:20",
              "After the opening, the warning says what is saved",during.detail + " / " + during.accept)
        let longer = Producer.allowed(tight,Array(repeating:blocks[0],count:12))
        check(longer.options.limit > 156 && longer.options.limit < 160,"Letting it run makes room for the whole recording",say(longer.options.limit))
        check(Producer.allowed(tight,[blocks[0]]).options == tight.options,"A recording that fits keeps the chosen length")

        var options = Episode.demo.options
        options.seconds = 300
        func words() async throws -> Int {
            try await Writer.write(sources:WriterFixtures.material,options:options,progress:{ _ in })
                .sections.flatMap(\.lines).reduce(0) { $0 + $1.text.split(whereSeparator:\.isWhitespace).count }
        }
        let standard = try await words()
        Pace.hear(words:850,seconds:300,voices:settings.voices)
        let quick = try await words()
        check(abs(standard - 725) < 40 && abs(quick - 850) < 45,"A five-minute script is written to fit the voices",
              "\(standard) words, then \(quick)")
    }
}
