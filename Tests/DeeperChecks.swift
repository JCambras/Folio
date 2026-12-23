import Foundation

/// Finish an episode, ask for more, and hear something new.
struct DeeperFixtures {
    private static var misses = 0
    private static func check(_ passed: Bool, _ behavior: String, _ detail: @autoclosure () -> String = "") {
        if !passed { misses += 1 }
        let note = passed || detail().isEmpty ? "" : "\n     got: " + detail().prefix(500)
        FileHandle.standardError.write(Data(((passed ? "PASS " : "FAIL ") + behavior + note + "\n").utf8))
    }
    private static func options(_ seconds: Int) -> WriteOptions {
        var options = Episode.demo.options
        options.seconds = seconds
        return options
    }
    private static func spoken(_ sections: [SectionDraft]) -> String {
        sections.flatMap(\.lines).map(\.text).joined(separator:" ")
    }
    private static func statements(_ sections: [SectionDraft]) -> Set<String> {
        Set(spoken(sections).components(separatedBy:". ").map { $0.trimmingCharacters(in:CharacterSet(charactersIn:". ")) }
            .filter { !$0.contains("?") && $0.split(separator:" ").count > 5 })
    }
    private static func more(_ pages: [SourcePiece], _ seconds: Int, after heard: [SectionDraft]) async throws -> Draft {
        try await Writer.draft(sources:pages,options:options(seconds),after:heard,progress:{ _ in })
    }

    static func main() async throws {
        try await series()
        try await recognition()
        try await runningOut()
        guard misses == 0 else { throw FolioError("\(misses) go deeper checks failed.") }
    }

    private static func series() async throws {
        let pages = WriterFixtures.material
        var first = Episode(pieces:pages,options:options(300),draft:try await Writer.write(sources:pages,options:options(300),progress:{ _ in }))
        first.draft.title = "The price of a bicycle"
        let two = first.continuation
        check(two.part == 2 && two.title == "The price of a bicycle" && two.heard == first.draft.sections,"The next part knows what came before")

        var second = Episode(pieces:pages,options:options(600),draft:try await more(pages,600,after:two.heard))
        second.follows = two
        let repeated = statements(first.draft.sections).intersection(statements(second.draft.sections))
        check(repeated.isEmpty,"Part two repeats nothing from part one","\(repeated.count) repeated, such as “\(repeated.first ?? "")”")
        check(abs(Double(second.words)*60/145 - 600) < 40,"Part two is as long as the listener asked","\(second.words) words")
        let opening = second.draft.sections[0].lines[0].text
        check(opening.contains("?") && ["at the introduction","simple version","leave out","trip you up"].contains { opening.contains($0) },"Part two opens with a harder question",opening)

        let three = second.continuation
        check(three.part == 3 && three.heard.count == first.draft.sections.count + second.draft.sections.count,"Part three remembers both earlier parts")
        let third = try await more(pages,300,after:three.heard)
        check(statements(third.sections).isDisjoint(with:statements(three.heard)),"Part three repeats nothing from either")

        check(second.transcript().contains("Part 2") && second.transcript().contains("The price of a bicycle"),"The transcript says what it follows")
        for (heard,offered) in [(92.0,5),(300,15),(480,20),(2400,20)] {
            first.duration = heard
            check(first.minutesDeeper == offered,"After \(stamp(heard)), Folio offers \(offered) more minutes","\(first.minutesDeeper)")
        }
        first.duration = 0
        check(!first.transcript().contains("Part "),"A first episode has no part number")
        let reopened = try JSONDecoder().decode(Episode.self,from:JSONEncoder().encode(second))
        check(reopened.follows == two,"The connection survives reopening")
        let plain = try await Writer.write(sources:pages,options:options(300),progress:{ _ in })
        check(plain.sections == first.draft.sections,"A new episode is written just as before")
    }

    private static func recognition() async throws {
        let pipes = SourcePiece(label:"Pipes · p. 1",text:"A frozen pipe can split because ice takes up more room than water. Foam sleeves slow the loss of heat on cold nights, which buys a homeowner several hours. A tap left dripping relieves pressure between the ice and the closed valve.")
        let lakes = SourcePiece(label:"Lakes · p. 2",text:"Because ice takes up more room than water, a frozen pipe can split. Lakes freeze from the top down, so fish survive the winter in the water below. The floating ice shields that water from the freezing air above it.")
        let heard = SectionDraft(title:"Frozen pipes",lines:[
            SpokenLine(host:0,text:"Why would a frozen pipe split?"),
            SpokenLine(host:1,text:"Ice takes up more room than water does. So the frozen pipe splits.")],source:pipes.label,passageIDs:[pipes.passageID!],keyIdea:"Ice takes up more room than water.")
        let next = spoken(try await more([pipes,lakes],60,after:[heard]).sections)
        check(!next.contains("more room than water"),"A fact explained in other words is recognized, even on another page",next)
        check(next.contains("Foam sleeves") && next.contains("Lakes freeze from the top down"),"The rest of the same pages is still used",next)

        let one = SourcePiece(label:"Shop · p. 1",text:"The blue bicycle had a starting price of 1200 dollars before the sale began.")
        let two = SourcePiece(label:"Shop · p. 2",text:"The blue bicycle had a starting price of 1950 dollars before the sale began. The owner raised every price again when a new shipment arrived in the spring.")
        let sale = SectionDraft(title:"The sale",lines:[SpokenLine(host:0,text:one.text)],source:one.label,passageIDs:[one.passageID!])
        let figures = spoken(try await more([one,two],60,after:[sale]).sections)
        check(figures.contains("1950") && !figures.contains("1200"),"A similar sentence with a different figure counts as new",figures)

        let list = SourcePiece(label:"Price list",text:one.text + " " + two.text)
        let price = SectionDraft(title:"The sale",lines:[SpokenLine(host:0,text:one.text)],source:list.label,passageIDs:[list.passageID!])
        let rest = spoken(try await more([list],60,after:[price]).sections)
        check(rest.contains("1950") && !rest.contains("1200"),"So does a second figure on the same page",rest)
        let aloud = SectionDraft(title:"The sale",lines:[SpokenLine(host:0,text:"The blue bicycle had a starting price of twelve hundred dollars before the sale began.")],
                                 source:one.label,passageIDs:[one.passageID!])
        let after = spoken(try await more([one,SourcePiece(label:"Repairs",text:"The owner fixed flat tires for free every Saturday morning. Families from three streets away began to bring their own tools and stay for lunch.")],60,after:[aloud]).sections)
        check(!after.contains("1200") && after.contains("flat tires"),"A price read aloud in words still counts as heard",after)
    }

    private static func runningOut() async throws {
        let page = SourcePiece(label:"Page 2",text:"Frozen water expands. This can crack a pipe when the weather turns cold. A dripping tap relieves the pressure.")
        let all = SectionDraft(title:"Ice",lines:[SpokenLine(host:0,text:page.text)],source:page.label,passageIDs:[page.passageID!])
        do {
            _ = try await more([page],300,after:[all])
            check(false,"With nothing new left, Folio says so instead of repeating itself","a repeated episode")
        } catch let error as FolioError {
            check(error.message.contains("already covers") && error.message.contains("Add"),"With nothing new left, Folio says so instead of repeating itself",error.message)
        }
        let pages = Array(WriterFixtures.material.prefix(4))
        let first = try await Writer.write(sources:pages,options:options(120),progress:{ _ in })
        let rest = try await more(pages,1200,after:first.sections)
        check(rest.notice.contains("without repetition"),"When less is left than requested, the notice says how much",rest.notice)
    }
}
