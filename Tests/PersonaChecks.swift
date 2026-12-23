// Appended to Personas.swift in scratch so private analysis methods stay private.

struct PersonaFixtures {
    static func main() async throws {
        let names = ["Eleanor","Marcus","Sophie","James","Maya","Jack","Olivia","Theo","Grace","Finn"]
        precondition(OriginalHost.allCases.map(\.rawValue) == names)
        var samples = Set<[String]>()
        var briefs = Set<String>()
        for a in OriginalHost.allCases {
            for b in OriginalHost.allCases where a != b {
                var pair = PRecipe()
                pair.choose(a, first:true)
                pair.choose(b, first:false)
                precondition(pair.profile.hostA == a.rawValue && pair.profile.hostB == b.rawValue)
                precondition(samples.insert(pair.audition).inserted)
                precondition(briefs.insert(pair.profile.instructions).inserted)
            }
        }
        let passage = SourcePiece(label:"Orchard",text:"Bees transfer pollen between flowers when they gather nectar. The grains stick to hairs on their bodies. Some grains brush off on a different flower when the bee visits it for food. This transfer helps many fruit trees produce their crop.")
        func checkPrompts(_ draft: Draft, source: SourcePiece) {
            for section in draft.sections {
                let reviews = ClaimReview.review(section, in:[source])
                precondition(!reviews.joined().contains(where: \.blocksRecording))
                for (line, claims) in zip(section.lines, reviews) where line.text.hasSuffix("?") {
                    precondition(line.studyPrompt == line.text)
                    precondition(claims.count == 1 && claims.first?.kind == .commentary)
                }
            }
        }
        var openings = Set<String>()
        for host in OriginalHost.allCases {
            var pair = PRecipe()
            pair.choose(host,first:true)
            let options = Episode.demo.options.withHosts(pair.profile)
            let draft = try await Writer.write(sources:[passage],options:options){_ in}
            let lines = draft.sections.flatMap(\.lines)
            precondition(Set(lines.map(\.host)) == [0,1])
            precondition(!lines[0].text.contains(".") && lines[0].text.hasSuffix("?"))
            checkPrompts(draft, source:passage)
            precondition(openings.insert(lines[0].text).inserted)
            precondition(draft.sections[0].references(in:[passage]) == [passage])
        }
        let calculations = [
            "A bicycle had a starting price of 100 dollars in the store.",
            "The manager reduced that price by 20 percent for a promotion.",
            "The discount on this particular bicycle was therefore 20 dollars.",
            "The customer paid the reduced price of 80 dollars at the register."
        ]
        let example = SourcePiece(label:"Sale",text:calculations.joined(separator:" "))
        for speaker in 0...1 {
            var questions = Set<String>()
            for host in OriginalHost.allCases {
                var options = Episode.demo.options
                options.cast = HostCast(first:speaker == 0 ? host : .maya,
                                        second:speaker == 1 ? host : .jack)
                let draft = try await Writer.write(sources:[example],options:options){_ in}
                let lines = draft.sections.flatMap(\.lines)
                let prompts = lines.filter { $0.text.hasSuffix("?") }
                precondition(prompts.count == 2)
                checkPrompts(draft, source:example)
                let question = prompts.first { $0.host == speaker }!
                precondition(questions.insert(question.text).inserted)
                precondition(lines.filter { !$0.text.hasSuffix("?") }.map(\.text).joined(separator:" ") == example.text)
            }
        }
        // At 145 wpm, 18 seconds targets 44 words (49 with the scene margin).
        // The final observation fits alone but cannot fit with even one prompt.
        let tight = SourcePiece(label:"Sale",text:example.text.replacingOccurrences(of:"the register.",with:"the main checkout register."))
        for solo in [false,true] {
            var options = Episode.demo.options
            options.seconds = 18
            options.solo = solo
            options.cast = HostCast(first:.grace,second:.marcus)
            let draft = try await Writer.write(sources:[tight],options:options){_ in}
            checkPrompts(draft, source:tight)
            let lines = draft.sections.flatMap(\.lines)
            let questions = lines.filter { $0.text.hasSuffix("?") }
            precondition(questions.map(\.host) == (solo ? [0] : [1,0]))
            precondition(lines.allSatisfy { !$0.text.contains("? ") })
            precondition(lines.filter { !$0.text.hasSuffix("?") }.map(\.text).joined(separator:" ") == calculations.prefix(3).joined(separator:" "))
            precondition(lines.map(\.text).joined(separator:" ").split(separator:" ").count <= 49)
        }
        let refs=try (0..<10).map{try PAnalysis.demo($0)}
        var test=PRecipe()
        let explanation=PAnalysis.summarize(refs,into:&test)
        precondition(!explanation.isEmpty)
        precondition(Set(refs.map(\.id)).count==10)
        precondition(refs.allSatisfy(\.paired))
        precondition(test.opening == .question)
        precondition(test.evidence.contains("7 of 10"))
        var tailored=refs
        tailored[9].focus = .opening
        var custom=PRecipe()
        _=PAnalysis.summarize(tailored,into:&custom)
        precondition(custom.opening == .scene)
        precondition(custom.audition != test.audition)
        // Every pair auditions the same facts. Style controls must actually
        // change the exchange and the direction supplied to the episode writer.
        var auditions=Set<[String]>()
        for first in PRole.allCases {
            for second in PRole.allCases {
                for opening in POpening.allCases {
                    for rhythm in PFlow.allCases {
                        for humor in PWit.allCases {
                            var pair=test
                            pair.r1=first;pair.r2=second;pair.opening=opening
                            pair.rhythm=rhythm;pair.humor=humor
                            let sample=pair.audition
                            precondition(sample.count==(rhythm == .quick ? 6:5))
                            precondition(sample.joined(separator:" ").contains("ninety-six"))
                            precondition(sample.joined(separator:" ").contains("twenty-four"))
                            precondition(pair.sample(alternate:true).first != sample.first)
                            precondition(pair.profile.instructions.contains(humor.rawValue))
                            precondition(pair.profile.instructions.contains(rhythm.rawValue))
                            precondition(auditions.insert(sample).inserted)
                        }
                    }
                }
            }
        }
        precondition(auditions.count==972)
        var directed=PRecipe()
        directed.a="A"
        directed.r2 = .teacher
        directed.direction="Ask harder questions. Shorter answers. No jokes."
        var expected=directed
        expected.direction=""
        expected.r2 = .skeptic;expected.humor = .plain;expected.rhythm = .quick
        precondition(directed.audition==expected.audition)
        directed.a="Mira"
        directed.direction="Mira should ask harder questions."
        expected.r1 = .skeptic;expected.r2 = .teacher;expected.humor = .dry;expected.rhythm = .balanced
        precondition(directed.audition==expected.audition)
        var ignored=refs[0]
        for index in ignored.speakers.indices {ignored.speakers[index].assigned = .ignore}
        precondition(!ignored.hasIncludedTurns)
        precondition(ignored.included.isEmpty)
        print("PASS 972 distinct host auditions, alternate takes, direction cues and ignored speakers")
        var single=[PReference]()
        for i in 0..<10 {
            let text="""
            [00:00:00] Daisy: Welcome back to this classic radio hour for children of all ages.
            [00:00:05] Guest \(i): What caused the storm in forest \(i)?
            [00:00:09] Daisy: The mysterious test fact was banana secret \(i).
            Sponsor: This episode is brought to you by your favorite television service.
            [00:00:11] Guest \(i): How do we know that is true?
            [00:00:14] Daisy: Because the results can be checked. Start with an example and look again.
            """
            let dup=try PReference.parse(text,file:"renamed")
            let src=try PReference.parse(text,file:"Daisy \(i)")
            precondition(dup.id==src.id)
            precondition(src.removed==1)
            precondition(src.paired)
            precondition(src.turns(.a).allSatisfy(\.question))
            single.append(src)
        }
        var same=PRecipe()
        let findings=PAnalysis.summarize(single,into:&same)
        precondition(!findings.isEmpty)
        precondition(findings.contains("Repeated openings"))
        precondition(!same.profile.instructions.contains("Daisy"))
        precondition(!same.profile.instructions.contains("banana"))
        precondition(!same.profile.instructions.contains("radio"))
        let saved=PRecord(recipe:same,retained:[PRecord.Input(name:"secret",text:"banana",assignments:[:],focus:.blend,note:"")])
        let serialized=try JSONEncoder().encode(saved.portable)
        precondition(!String(data:serialized,encoding:.utf8)!.contains("banana"))
        let reloaded=try JSONDecoder().decode(PRecord.self,from:serialized)
        precondition(reloaded.recipe.profile==same.profile)
        let unpaired=try PReference.parse("I was around four years old when we took a family vacation and bought an orange car.",file:"solo")
        precondition(!unpaired.paired)
        var one=PRecipe()
        precondition(PAnalysis.summarize([unpaired],into:&one).contains("without two consistent"))
        let outlier=try PReference.parse("Alice: This is a test of a much longer answer.\nBob: "+String(repeating:"An elaborate response that goes on and on. ",count:10000)+"\nAlice: More?\nBob: A very long essay.",file:"test")
        single[0]=outlier
        var out=PRecipe()
        let hints=PAnalysis.summarize(single,into:&out)
        precondition(hints.contains("outliers"))
        precondition(out.rhythm == same.rhythm)
        let vtt="""
        WEBVTT

        00:00:00.000 --> 00:00:02.000
        <v A>What does that little number mean?</v>
        00:00:02.000 --> 00:00:04.000
        <v B>It's a way to measure distance.</v>
        00:00:04.000 --> 00:00:06.000
        <v A>And what do I do with it?</v>
        00:00:06.000 --> 00:00:08.000
        <v B>Let’s have a look at some examples.</v>
        """
        let subtitles=try PReference.parse(vtt,file:"movie.vtt")
        precondition(subtitles.paired)
        let testFile=FolioPaths.root.appendingPathComponent("episode.vtt")
        try vtt.write(to:testFile,atomically:true,encoding:.utf8)
        let fromDisk=try await PStore.transcript(testFile)
        precondition(fromDisk.id==subtitles.id)
        precondition(PNuance.decode("5,4,1,2,3,4")==[5,4,1,2,3,4])
        precondition(PNuance.decode("1 2 3 4 5 6")==nil)
        var vote=PRecipe()
        _=PNuance.apply([PNuance.Vote(focus:.blend,picks:[4,2,2,2,4,1],hasA:true,hasB:true)],to:&vote)
        precondition(vote.r1 == .storyteller && vote.r2 == .skeptic && vote.humor == .playful)
        if let sandbox=ProcessInfo.processInfo.environment["FOLIO_TEST_ROOT"],sandbox == FolioPaths.root.path {
            try FileManager.default.createDirectory(at:FolioPaths.root,withIntermediateDirectories:true)
            // A pre-catalogue custom record has no host or voice identifiers.
            let legacy = """
            [{"recipe":{"id":"45C65E2B-B667-4EA5-87B3-EC41258256E9","title":"Local pair","a":"Maya","b":"Jules","r1":"Teacher","r2":"Skeptic","opening":"A question","rhythm":"Balanced turns","humor":"Dry wit","teaching":"Explain","ending":"Ask","direction":"","notes":"","evidence":""},"retained":[]}]
            """
            try Data(legacy.utf8).write(to:PStore.file)
            var pair = try PStore.load()[0].recipe
            precondition(pair.a == "Maya" && pair.b == "Jules" && pair.profile.cast == nil)
            precondition(pair.r1 == .teacher && pair.r2 == .skeptic)
            pair.choose(.maya, first:true)
            pair.choose(.marcus, first:false)
            var handoffs = Set<String>()
            for relationship in PRelationship.allCases {
                pair.relationship = relationship
                precondition(handoffs.insert(pair.profile.instructions).inserted)
            }
            pair.relationship = .custom
            pair.customHandoff = "Trade questions after each example."
            pair.voiceA = "voice-one"
            pair.voiceB = "voice-two"
            let before = pair.profile
            swap(&pair.voiceA, &pair.voiceB)
            try PStore.save([PRecord(recipe:pair)])
            let restored = try PStore.load()[0].recipe
            precondition(restored.profile.instructions == before.instructions)
            precondition(restored.profile.instructions.contains("Trade questions"))
            precondition(restored.profile.cast?.first == .maya && restored.profile.cast?.second == .marcus)
            let settings = RenderSettings(sample:true)
            var episode = Episode.demo
            episode.options = episode.options.withHosts(before)
            let original = Producer.plan(episode,settings)[0]
            episode.options = episode.options.withHosts(restored.profile)
            let swapped = Producer.plan(episode,settings)[0]
            precondition(swapped.file != original.file && swapped.lines == original.lines)
            precondition(swapped.macVoices?.a == "voice-two" && swapped.macVoices?.b == "voice-one")
            try PStore.save([saved.portable])
            let reopened=try PStore.load()
            precondition(reopened[0].recipe.profile==same.profile)
            precondition(reopened[0].retained.isEmpty)
            try PStore.save([saved])
            let remembered=try PStore.load()
            precondition(remembered[0].retained.first?.text=="banana")
        }
        print("PASS 10 examples, 10 guest interviews, speaker assignments, outliers, style isolation, VTT and profile persistence")
    }
}
