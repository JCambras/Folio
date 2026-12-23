// Appended to Personas.swift in scratch so private analysis methods stay private.

struct PersonaFixtures {
    static func main() async throws {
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
