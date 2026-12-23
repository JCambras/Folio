import Foundation
struct WriterFixtures {
    static let material = (1...50).map { id -> SourcePiece in
        let x = 10+id
        let txt = """
        Bicycle \(id) had a starting price of \(x*100) dollars. During a promotion its store manager cut its original price by ten percent.
        The discount on this particular model was \(x*10) dollars. The reduced price on the replacement sticker was \(x*90) dollars.
        Sales staff expected this experiment to be short. A few days later, a new order arrived and the owner restored the previous price of \(x*100) dollars.
        A customer guessed that the new price could be reversed by adding ten percent of \(x*90) dollars.
        If that customer were right, the two transactions would cancel. Instead, the second transaction would only add \(x*9) dollars.
        The restored total using this approach would be \(x*99) dollars. One tenth of the original discount would be missing, in this case \(x) dollars.
        That is why the starting price matters when comparing discounts and increases. A larger starting value means each percentage point is worth more actual cash.
        Another option is to record the original discount as a dollar value of \(x*10). To reverse the promotion the manager could choose this figure without calculating a new percentage.
        """
        return SourcePiece(label:"Sample · p. \(id)", text:txt)
    }
    static func main() async throws {
        let a = WriteOptions(seconds:300,focus:"",style:"Conversation",level:"Everyday",solo:false,hostA:"Sara",hostB:"Kelly",persona:"")
        var b=a
        b.seconds=1200
        var c=a
        c.persona="A: Storyteller, B: Skeptic. Open with a story. Quick exchanges. Dry wit."
        var d=c
        d.solo=true
        d.seconds=40
        let cls = [a,b,c,d]
        precondition(!Writer.available)
        let cause = SourcePiece(label:"River", text:"The delta grows because sediment settles where the river meets the sea. The river carries fine grains of sand downstream during the spring floods that follow the winter thaw in nearby mountains.")
        for style in ["Conversation", "Story"] {
            var options = a
            options.style = style
            let guided = try await Writer.write(sources:[cause],options:options) { _ in }
            var section = guided.sections[0]
            let claims = ClaimReview.review(section,in:[cause]).flatMap { $0 }
            precondition(claims.first?.kind == .commentary && claims.dropFirst().allSatisfy { $0.kind == .quotation })
            section.lines[0].text = "The delta stopped growing. What explains that?"
            precondition(ClaimReview.review(section,in:[cause])[0][0].kind == .unsupported)
        }
        print("PASS guided questions allow narration while edited claims still require evidence")
        var dialogue = a
        dialogue.seconds = 18
        let claim = "Exactly 12.5 liters escaped through the seal."
        let quote = "The inspector said, “Absolutely. The tank was closed.”"
        let answer = "Pressure fell because the damaged seal let water escape."
        let question = "Why did the pressure fall in a closed tank?"
        let page = SourcePiece(label:"Tank report",text:"The tank was closed during the entire pressure test. \(quote) \(claim) \(answer)")
        let exchange = """
        TITLE: The closed tank
        KEY: \(answer)
        ASK: \(question)
        A: Great question!
        B: Absolutely.
        A: \(question)
        B: Exactly. \(quote)
        A: So how much water was lost?
        B: \(claim)
        A: I agree!
        B: \(answer)
        A: Thanks for listening!
        """
        let edited = try await Writer.draft(sources:[page],options:dialogue,after:[],model:{ _,_,_,_ in exchange }) { _ in }
        let chapter = edited.sections[0]
        precondition(chapter.lines.map(\.text) == [question,quote,"So how much water was lost?",claim,answer])
        precondition(chapter.lines.map(\.host) == [0,1,0,1,1])
        precondition(chapter.keyIdea == answer && chapter.references(in:[page]).first?.passageID == page.passageID)
        precondition(!edited.notice.contains("Guided reading"))
        // Check the same statements the recorder sees, including the follow-up
        // that shares only “water” with the report.
        var checked = chapter
        let dialogueChecks = ClaimReview.review(chapter, in:[page])
        for index in [0, 2] {
            let pending = dialogueChecks[index][0]
            precondition(pending.kind == .unsupported)
            guard let match = pending.candidates.first(where: { $0.excerpt == answer }) else {
                throw FolioError("The question needs a source to review before recording.")
            }
            checked.lines[index].reviews = [match.approval(.commentary)]
        }
        let restored = try JSONDecoder().decode(SectionDraft.self, from:JSONEncoder().encode(checked))
        let approved = ClaimReview.review(restored, in:[page])
        precondition(approved.joined().allSatisfy { $0.kind == .quotation || $0.kind == .commentary })
        precondition(approved[2][0].kind == .commentary && approved[2][0].support?.passageID == page.passageID)
        var changed = page
        changed.text = changed.text.replacingOccurrences(of:answer,with:"Water stayed in the tank.")
        precondition(ClaimReview.review(restored, in:[changed])[2][0].kind == .unsupported)
        for text in ["So how much helium was lost?", "How much water was lost in 1994?",
                     "Why was twice as much water lost?", "Water was lost?", "Water was lost."] {
            checked.lines[2].text = text
            let result = ClaimReview.review(checked, in:[page])[2][0]
            precondition(result.kind == .unsupported && result.candidates.isEmpty)
        }
        print("PASS dialogue drops filler while preserving the question, speakers, quotation, measurement and conclusion")
        let unresolved = exchange + "\nA: What happened next?"
        let fallback = try await Writer.draft(sources:[page],options:dialogue,after:[],model:{ _,_,_,_ in unresolved }) { _ in }
        precondition(fallback.notice.contains("Guided reading"))
        precondition(!fallback.sections.flatMap(\.lines).contains { $0.text.contains("What happened next?") })
        var sourceMap=[String]()
        for (i,o) in cls.enumerated() {
            let draft=try await Writer.write(sources:material,options:o){_ in }
            let words=draft.sections.flatMap(\.lines).map{$0.text.split(separator:" ").count}.reduce(0,+)
            let delta=abs(Double(words)*60/145-Double(o.seconds))
            print("Reading mode · \(o.seconds)s · \(words) words · chapters \(draft.sections.count)")
            if i==0 { sourceMap=draft.sections.map(\.source) }
            if i==2 { precondition(sourceMap==draft.sections.map(\.source)) }
            if o.solo {precondition(draft.sections.flatMap(\.lines).allSatisfy{$0.host==0})}
            precondition(draft.quiz.count==3)
            if o.seconds>=300 { precondition(delta < min(30, Double(o.seconds)/20)) }
            let alt=try await Writer.alternative(section:draft.sections[0],sources:material,options:o)
            precondition(!alt.isEmpty)
        }
        let arithmetic="A bicycle costs one hundred dollars. The shop raises its price by twenty percent and later cuts the new price by twenty percent. The bike now costs ninety-six dollars. Why? The first percentage applies to the original hundred dollars, so the price rises to a hundred and twenty dollars. The second applies to the larger amount. One fifth of a hundred and twenty is twenty-four. Subtract twenty-four dollars and the new price is ninety-six dollars. An equal percentage increase and decrease do not cancel, because the second calculation uses a different starting number. To get back to the original price, subtract the original increase in dollars."
        var brief=a
        brief.seconds=45
        let calc=try await Writer.write(sources:[SourcePiece(label:"Arithmetic · p. 56",text:arithmetic)],options:brief){_ in}
        let turns=calc.sections.flatMap(\.lines)
        precondition(calc.notice.contains("Guided reading"), "Worked examples read the source aloud")
        precondition(turns.map(\.text).joined(separator:" ").contains("One fifth of a hundred and twenty is twenty-four."))
        precondition(turns.contains{$0.text.contains("subtract the original increase in dollars")})
        precondition(calc.takeaways.first?.contains("different starting number")==true)
        precondition(Set(turns.map(\.host)).count==2)
        let rates = SourcePiece(label:"Accounts", text:"""
        The first shop sold 25 bicycles from the old warehouse in June.
        The second shop sold another 25 bicycles from the new warehouse in July.
        Together those two shops sold a total of 50 bicycles over the summer.
        The owner calculated that the first shop accounted for 50 percent of sales.
        """)
        let worked = try await Writer.write(sources:[rates], options:a) { _ in }
        let workedChecks = ClaimReview.review(worked.sections[0],in:[rates])
        precondition(workedChecks.first?.first?.kind == .commentary)
        precondition(workedChecks.joined().allSatisfy { $0.kind != .unsupported })
        precondition(SourcePiece(label:"test.png · p. 56",text:"").scanNumber==56)
        print("PASS quantitative lesson preserves steps, values, units, both speakers and the original reason")
        let video=SourcePiece(label:"Test.mov · 00:00",text:"[On screen · 00:00] SIX LUNCH BILLS Table seven ordered oysters. Five bills of ten dollars and one of a hundred dollars. Five people are having lunch. A billionaire walks in. Suddenly, the average customer is worth millions. Five lunches at $10 each. Our 6th customer orders $100 worth of oysters. That's $150 across 6 people. The mean bill is $25. Nobody actually paid $25.")
        let movie=try await Writer.write(sources:[video],options:brief){_ in}
        let script=movie.sections.flatMap(\.lines).map(\.text).joined(separator:" ")
        precondition(!script.contains("00:00") && !script.contains("On screen") && script.contains("Table seven ordered oysters") && script.contains("mean bill is $25"))
        precondition(movie.sections[0].source.contains("00:00"))
        print("PASS visual and spoken evidence combined, timestamps kept out of speech")
        let frame = SourcePiece(label:"Delta.mov", text:"[On screen · 00:12] The river moved 18 tons of sediment.")
        let clip = try await Writer.write(sources:[frame],options:brief) { _ in }
        var reading = clip.sections[0]
        precondition(ClaimReview.review(reading,in:[frame])[0][0].kind == .quotation)
        reading.lines[0].text = "The river moved 12 tons of sediment."
        precondition(ClaimReview.review(reading,in:[frame])[0][0].kind == .unsupported)
        for text in ["DO NOT Apply heat to the tank.", "12:30 is the last train home.", "DO NOT Use this valve when the tank is full."] {
            let warning = SourcePiece(label:"Notice", text:text)
            let guided = try await Writer.write(sources:[warning],options:brief) { _ in }
            var chapter = guided.sections[0]
            let original = ClaimReview.review(chapter,in:[warning])[0][0]
            precondition(original.kind == .quotation && original.statement == text)
            chapter.lines[0].text = text.replacingOccurrences(of:"DO NOT ",with:"").replacingOccurrences(of:"12:30 ",with:"")
            precondition(ClaimReview.review(chapter,in:[warning])[0][0].kind == .unsupported)
        }
        let report = SourcePiece(label:"Weather",text:"The forecast for\n2026\nwas updated.\n- 15 degrees was recorded at dawn.")
        let weather = Writer.evidenceSentences(report).joined(separator:" ")
        precondition(weather.contains("2026") && weather.contains("- 15 degrees"))
        for text in ["[00:12] The river moved 18 tons of sediment.",
                     "• The river moved 18 tons of sediment.",
                     "The river moved 18 tons of sedi-\nment."] {
            let source = SourcePiece(label:"Notes", text:text)
            let draft = try await Writer.write(sources:[source],options:brief) { _ in }
            let claim = ClaimReview.review(draft.sections[0],in:[source])[0][0]
            precondition(claim.kind == .quotation && claim.statement == "The river moved 18 tons of sediment.")
        }
        let notes = [SourcePiece(label:"Launch",text:"launch depends on legal review"),
                     SourcePiece(label:"Finance",text:"finance approved the budget")]
        let meeting = try await Writer.write(sources:notes,options:brief) { _ in }
        let statements = meeting.sections.flatMap { ClaimReview.review($0,in:notes).flatMap { $0 } }
        precondition(statements.count == notes.count)
        for note in notes {
            precondition(statements.contains {
                $0.kind == .quotation && $0.statement == note.text && $0.support?.passageID == note.passageID
            })
        }
        let prefix = Array(repeating:"sediment",count:78).joined(separator:" ")
        let tail = "the river moved 18 tons."
        let long = SourcePiece(label:"Transcript",text:prefix + " " + tail)
        let split = SectionDraft(title:"River",lines:[prefix,tail,"the river moved 19 tons."].map {
            SpokenLine(host:0,text:$0)
        },source:long.label,passageIDs:[long.passageID!])
        let checks = ClaimReview.review(split,in:[long])
        precondition(checks[0][0].kind == .quotation && checks[1][0].kind == .quotation)
        precondition(checks[2][0].kind == .unsupported)
        let single = try await Writer.write(sources:[SourcePiece(label:"Page 2",text:"Frozen water expands. This can crack a pipe when the weather turns cold.")],options:a) {_ in }
        precondition(!single.notice.isEmpty)
        do { _ = try await Writer.write(sources:[],options:a){_ in}; fatalError() } catch is FolioError {}
        let task = Task { try await Writer.write(sources:material, options:a) {_ in } }
        task.cancel()
        do { _=try await task.value;fatalError() } catch is CancellationError {}
        print("PASS 5- and 20-minute script budgets, solo mode, source selection, low evidence, quiz, alternative and cancellation")
    }
}
