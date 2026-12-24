import Foundation
import CryptoKit

/// Reads the finished ElevenLabs request, so these checks cover what the hosts are told to do.
/// Reports every miss before stopping.
struct DirectionFixtures {
    private static var misses = 0
    private static func check(_ passed: Bool, _ behavior: String, _ detail: @autoclosure () -> String = "") {
        if !passed { misses += 1 }
        let note = passed || detail().isEmpty ? "" : "\n     got: " + detail().prefix(400)
        FileHandle.standardError.write(Data(((passed ? "PASS " : "FAIL ") + behavior + note + "\n").utf8))
    }

    private static func episode(_ chapters: [[SpokenLine]], solo: Bool = false, style: String = "Conversation") -> Episode {
        var options = Episode.demo.options
        options.solo = solo
        options.style = style
        let sections = chapters.enumerated().map { SectionDraft(title:"Chapter \($0.offset + 1)",lines:$0.element,source:"Fixture") }
        return Episode(pieces:Episode.demo.pieces,options:options,
                       draft:Draft(title:"Fixture",sections:sections,takeaways:[],quiz:[],notice:""))
    }
    private static func a(_ text: String) -> SpokenLine { SpokenLine(host:0,text:text) }
    private static func b(_ text: String) -> SpokenLine { SpokenLine(host:1,text:text) }

    private struct Sent { let model: String, turns: [String] }
    private static func send(_ block: Block, solo: Bool = false) throws -> Sent {
        let request = try Eleven.speechRequest(block.lines,voiceA:"abc",voiceB:solo ? "" : "def",solo:solo,key:"dummy-test")
        let body = try JSONSerialization.jsonObject(with:request.httpBody!) as! [String:Any]
        let turns = (body["inputs"] as? [[String:String]])?.map { $0["text"]! } ?? [body["text"] as! String]
        return Sent(model:body["model_id"] as! String,turns:turns)
    }
    private static func spoken(_ ep: Episode) throws -> [String] {
        let solo = ep.options.solo
        return try Producer.plan(ep,RenderSettings(solo:solo)).flatMap { try send($0,solo:solo).turns }
    }
    private static func withoutNotes(_ text: String) -> String {
        text.replacingOccurrences(of:#"\[[a-z ]+\] "#,with:"",options:.regularExpression)
    }
    private static func notes(_ text: String) -> [String] {
        text.components(separatedBy:"[").dropFirst().compactMap { $0.components(separatedBy:"]").first }
    }
    private static func oldName(_ block: Block, _ settings: RenderSettings, solo: Bool) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var data = Data("folio2|\(settings.paid)|\(settings.a)|\(settings.b)|\(solo)|".utf8)
        data.append(try encoder.encode(block.lines))
        return SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
    }

    static func main() throws {
        let preferences = UserDefaults.standard
        preferences.set(true,forKey:"useEleven")
        preferences.set("abc",forKey:"voiceA")
        preferences.set("def",forKey:"voiceB")
        defer {
            for key in ["useEleven","voiceA","voiceB","pronounce"] { preferences.removeObject(forKey:key) }
        }
        var lunch = Episode.demo
        lunch.sample = false

        try model(lunch)
        try expression(lunch)
        try restraint(lunch)
        try fidelity(lunch)
        try limits()
        try cache(lunch)
        for turn in try spoken(lunch) { FileHandle.standardError.write(Data(("  » " + turn + "\n").utf8)) }
        guard misses == 0 else { throw FolioError("\(misses) performance checks failed.") }
    }

    private static func model(_ lunch: Episode) throws {
        let pair = try send(Producer.plan(lunch,RenderSettings())[0]).model
        check(pair == "eleven_v4","Two hosts record with Eleven v4",pair)
        var alone = lunch
        alone.options.solo = true
        let solo = try send(Producer.plan(alone,RenderSettings(solo:true))[0],solo:true).model
        check(solo == "eleven_v4","A solo host records with Eleven v4",solo)
    }

    private static func expression(_ lunch: Episode) throws {
        let turns = try spoken(lunch)
        check(turns[0].hasPrefix("[excited] Five people"),"The first words of an episode are excited",turns[0])
        check(turns[1].hasPrefix("["),"The second host answers with energy",turns[1])
        check(turns[1].contains("] If you owned the place"),"A question later in a line gets its own note",turns[1])

        let questions = try spoken(episode([[a("The tide is rising.")],[
            a("Why does the moon pull harder on one side?"),b("The near side sits closer."),
            a("Why is there a bulge on the far side?"),b("The Earth is pulled away from that water."),
            a("Why do some days have one tide?"),b("The coast gets in the way.")]]))
        let asked = questions.filter { $0.hasSuffix("?") }.flatMap(notes)
        check(asked.count == 3 && Set(asked).count > 1,"Repeated questions vary in delivery",asked.joined(separator:", "))

        let solo = try spoken(episode([[a("The tide is rising. Why does it turn? The moon has moved on.")]],solo:true))[0]
        check(solo.contains("] Why does it turn? [") ,"A solo host answers in a different tone than the question",solo)

        let doctor = try spoken(episode([[a("The bridge held.")],[a("The bridge held. Did Dr. Smith agree?")]])).last!
        check(doctor.contains("held. [") && doctor.hasSuffix("] Did Dr. Smith agree?"),"A title such as Dr. does not split a question",doctor)
    }

    private static func restraint(_ lunch: Episode) throws {
        let grave = try spoken(episode([[
            a("In 1845 the famine reached every county. A million people died!"),
            b("Who counted the victims?"),
            a("Priests kept lists of the funerals.")]]))
        let bright: Set<String> = ["excited","delighted","enthusiastically","eagerly","animated","surprised"]
        let used = grave.flatMap(notes)
        check(!used.isEmpty && bright.isDisjoint(with:used),"Loss and violence are never read brightly",grave.joined(separator:" / "))

        let briefing = try spoken(episode([[a("Revenue fell four percent."),b("What should we check first?")]],style:"Executive briefing"))
        check(briefing[0].hasPrefix("[confidently] "),"An executive briefing opens with confidence",briefing[0])

        let plain = try spoken(lunch)
        let sentences = plain.joined(separator:" ").components(separatedBy:". ").count
        let given = plain.flatMap(notes).count
        check(given > 0 && given * 2 < sentences,"Most sentences are left to the hosts","\(given) notes for \(sentences) sentences")
    }

    private static func fidelity(_ lunch: Episode) throws {
        var script = lunch.draft.sections.flatMap(\.lines).map(\.text)
        check(try spoken(lunch).map(withoutNotes) == script,"Notes never change a word of the script")

        let quotes = episode([[a("“Wait!” she said. But who heard it? Nobody… or so we thought!"),b("Prices rose 3.5% in the U.S. last year. Really?")]])
        script = quotes.draft.sections.flatMap(\.lines).map(\.text)
        let performed = try spoken(quotes)
        check(performed.map(withoutNotes) == script,"Quotes, decimals and initials survive",performed.joined(separator:" / "))

        let cited = try spoken(episode([[a("Lava cools under the sea [12] and builds islands [laughs].")]]))[0]
        check(cited.contains("sea (12) and") && cited.contains("(laughs)"),"Brackets from a source are never performed as notes",cited)

        UserDefaults.standard.set("excited=EX-cited",forKey:"pronounce")
        let respelled = try spoken(episode([[a("An excited crowd filled the square.")]]))[0]
        UserDefaults.standard.removeObject(forKey:"pronounce")
        check(respelled == "[excited] An EX-cited crowd filled the square.","Custom pronunciations leave notes alone",respelled)

        let term = episode([[a("Euler and Eulerian paths.")]])
        UserDefaults.standard.set("Euler = OY-ler\nler = wrong",forKey:"pronounce")
        UserDefaults.standard.set(false,forKey:"useEleven")
        let mac = Producer.plan(term,RenderSettings()).flatMap(\.lines).map(\.text)
        UserDefaults.standard.set(true,forKey:"useEleven")
        let cloud = try spoken(term).map(withoutNotes)
        UserDefaults.standard.removeObject(forKey:"pronounce")
        check(mac == ["OY-ler and Eulerian paths."] && cloud == mac,
              "Both voices pronounce a whole term once, leaving longer words alone")
        check(term.draft.sections.first?.lines.first?.text == "Euler and Eulerian paths.",
              "The script preserves the original spelling")

        let local = Producer.plan(lunch,RenderSettings(sample:true)).flatMap(\.lines).map(\.text)
        check(local == lunch.draft.sections.flatMap(\.lines).map(\.text),"Mac voices read the plain script")
    }

    private static func limits() throws {
        let volley = (0..<120).map { SpokenLine(host:$0 % 2,text:"But why did turn number \($0) matter? It really did! Imagine the alternative that they had in mind.") }
        for solo in [false,true] {
            let ep = episode([volley],solo:solo)
            let blocks = Producer.plan(ep,RenderSettings(solo:solo))
            let sizes = try blocks.map { try send($0,solo:solo).turns.reduce(0) { $0 + $1.unicodeScalars.count } }
            check(sizes.max()! <= 2_000,"Notes keep a \(solo ? "solo" : "two-host") request within 2,000 characters","\(sizes.max()!)")
            check(sizes == blocks.map(\.estimate),"The \(solo ? "solo" : "two-host") estimate counts every character sent")
        }
        let solid = Producer.plan(episode([[a("Tides turn.")],[a(String(repeating:"wave ",count:900) + "stop?")]]),RenderSettings())
        check(try solid.allSatisfy { try send($0).turns.reduce(0) { $0 + $1.unicodeScalars.count } <= 2_000 },"One very long line still fits")
    }

    private static func cache(_ lunch: Episode) throws {
        let settings = RenderSettings()
        let before = Producer.plan(lunch,settings)
        let stale = try Set(before.map { try oldName($0,settings,solo:false) })
        check(before.allSatisfy { !stale.contains($0.file.deletingPathExtension().lastPathComponent) },"A v3 recording is never reused in a v4 episode")

        var edited = lunch
        edited.draft.sections[2].lines[0].text = "Exactly! Is tomorrow different?"
        let after = Producer.plan(edited,settings)
        check(before.filter { $0.section < 2 }.map(\.file) == after.filter { $0.section < 2 }.map(\.file) && before.last!.file != after.last!.file,
              "Editing one chapter leaves paid audio for the others in place")

        let local = RenderSettings(sample:true)
        let saved = Producer.plan(lunch,local)
        check(try saved.allSatisfy { $0.file.deletingPathExtension().lastPathComponent == (try oldName($0,local,solo:false)) },
              "Saved Mac voice recordings are still found")
    }
}
