import Foundation

/// Two promises about evidence: keep every distinct reading of a slide, and never hold up a
/// recording over a study question that Folio wrote itself.
struct EvidenceFixtures {
    private static var misses = 0
    private static func check(_ passed: Bool, _ behavior: String, _ detail: @autoclosure () -> String = "") {
        if !passed { misses += 1 }
        let note = passed || detail().isEmpty ? "" : "\n     got: " + detail().prefix(600)
        FileHandle.standardError.write(Data(((passed ? "PASS " : "FAIL ") + behavior + note + "\n").utf8))
    }

    static func main() async throws {
        slides()
        try await questions()
        guard misses == 0 else { throw FolioError("\(misses) evidence checks failed.") }
    }

    private static func slides() {
        let log = "Reactor log The temperature is 20 degrees Pressure holds steady for the whole run 41"
        func same(_ later: String) -> Bool { SourcePiece.sameReading(log,later) }
        check(same(log),"The same slide read twice counts once")
        check(same("Reactor log The temperatune is 20 degrees Pressure holds steady for the whole run 41"),"So does a slightly misread repeat")
        check(!same(log.replacingOccurrences(of:"20",with:"30")),"A changed measurement is new evidence")
        check(!same(log.replacingOccurrences(of:"holds",with:"never holds")),"So is a statement turned into its opposite")
        check(!SourcePiece.sameReading("Rule for the first case x + y gives the total distance","Rule for the first case x - y gives the total distance"),
              "So is a changed equation")
        let dose = "The usual starting dose for this patient is 5 mg taken with food 12"
        check(!SourcePiece.sameReading(dose,dose.replacingOccurrences(of:"5 mg",with:".5 mg")) && !SourcePiece.sameReading(dose,dose.replacingOccurrences(of:"5 mg",with:"-5 mg")),
              "A decimal point or a minus sign changes the figure")
        check(SourcePiece.sameReading(dose,dose.replacingOccurrences(of:"5 mg",with:"5, mg")),"Punctuation after a figure does not")
        check(!same("Reactor log Nobody was near the building when the alarm began 41"),"Different prose on the same page number is kept")
    }

    /// Every line of a guided reading is either quoted from the pages or a question Folio wrote.
    private static func questions() async throws {
        var options = Episode.demo.options
        options.seconds = 300
        let arithmetic = SourcePiece(label:"Arithmetic",text:"A bicycle costs one hundred dollars. The shop raises its price by twenty percent and later cuts the new price by twenty percent. The bike now costs ninety-six dollars. Why? The first percentage applies to the original price. The second applies to the raised price.")
        let ice = SourcePiece(label:"Ice",text:"A frozen pipe can split because ice takes up more room than water. Foam sleeves slow the loss of heat on cold nights. Lakes freeze from the top down, so fish survive the winter in the water below. The floating ice shields that water from the freezing air. A tap left dripping relieves pressure between the ice and the closed valve. Homeowners who drain an outdoor tap each autumn rarely face a flood in spring.")
        for (name,pages) in [("shop",WriterFixtures.material),("arithmetic",[arithmetic]),("ice",[ice])] {
            var held = [String]()
            for (persona,style) in [("","Conversation"),("A: Storyteller. Open with a story or a scene.","Conversation"),
                                    ("A: Teacher, B: Skeptic.","Conversation"),("","Executive briefing"),("","Close reading")] {
                for solo in [false,true] {
                    options.persona = persona
                    options.style = style
                    options.solo = solo
                    var sections = try await Writer.write(sources:pages,options:options,progress:{ _ in }).sections
                    if name == "shop" {
                        sections += try await Writer.draft(sources:pages,options:options,after:sections,progress:{ _ in }).sections
                    }
                    held += sections.flatMap { ClaimReview.review($0,in:pages).flatMap { $0 } }
                        .filter { $0.kind == .unsupported }.map(\.statement)
                }
            }
            check(!held.contains { $0.hasSuffix("?") },"No study question holds up a recording about the \(name)",held.filter { $0.hasSuffix("?") }.joined(separator:" | "))
            check(held.isEmpty,"Word-for-word quotes about the \(name) count, even from more than one page","\(held.count) held, such as \(held.first ?? "")")
        }
    }
}
