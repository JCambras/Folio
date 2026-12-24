import Foundation
import CryptoKit
import NaturalLanguage

func stamp(_ seconds: Double) -> String {
    let n = max(0,Int(seconds.isFinite ? seconds.rounded() : 0))
    return String(format:"%d:%02d",n/60,n%60)
}
func requestedSeconds(_ raw: String) -> Int? {
    let t=raw.lowercased().trimmingCharacters(in:.whitespaces).replacingOccurrences(of:"minutes",with:"").replacingOccurrences(of:"min",with:"").replacingOccurrences(of:"m",with:"").trimmingCharacters(in:.whitespaces)
    let bits=t.components(separatedBy:":")
    guard bits.count<3,let m=Int(bits[0]),(0...600).contains(m),let s=bits.count==2 ? Int(bits[1]) : 0,(0...59).contains(s),m+s>0 else{return nil}
    return m*60+s
}
struct Episode:Identifiable,Codable,Sendable {
    var id=UUID()
    var created=Date()
    var pieces:[SourcePiece]
    var options:WriteOptions
    var draft:Draft
    var filename:String?
    var marks:[Double]=[]
    var duration:Double=0
    var position:Double=0
    var spent:Int=0
    // Store the plan's content hash, never script text or authentication data.
    // The hash includes the paid provider format, model, voices and delivery notes.
    struct Request: Codable, Sendable {
        let segment: String
        let credits: Int
    }
    var requests: [UUID:Request]?
    var outstanding: String?
    // Edition manifests can be overwritten by a stale window or moved to
    // Trash. Keep only billing metadata in a separate file per episode.
    struct Ledger: Codable {
        var attempts: [UUID:Request] = [:]
        var legacy = 0
        var uncertain = false
        var spent: Int { legacy + attempts.values.reduce(0) { $0 + $1.credits } }

        mutating func include(_ edition: Episode) {
            let saved = edition.requests ?? [:]
            legacy = max(legacy, edition.spent - saved.values.reduce(0) { $0 + $1.credits })
            // Forks inherit requests. Count each attempt only once.
            attempts.merge(saved) { existing,_ in existing }
            if edition.outstanding != nil { uncertain = true }
        }
    }
    private var ledgerFile: URL {
        FolioPaths.root.appendingPathComponent("Credits").appendingPathComponent(episodeID.uuidString + ".json")
    }
    func billingHistory() throws -> Ledger {
        var ledger: Ledger
        do {
            ledger = try JSONDecoder().decode(Ledger.self,from:Data(contentsOf:ledgerFile))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            ledger = Ledger()
        }
        ledger.include(self)
        for edition in Episode.library() where edition.episodeID == episodeID {
            ledger.include(edition)
        }
        return ledger
    }
    func saveLedger(_ ledger: Ledger) throws {
        try FileManager.default.createDirectory(at:ledgerFile.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(ledger).write(to:ledgerFile,options:.atomic)
    }
    func trashEdition() throws {
        // Import pre-ledger charges from disk even when the shelf is stale.
        let saved = try JSONDecoder().decode(Episode.self,from:Data(contentsOf:dir.appendingPathComponent("Episode.json")))
        guard saved.id == id, saved.episodeID == episodeID else { throw FolioError("Reload the library before removing this edition.") }
        var history = try saved.billingHistory()
        history.include(self)
        if history.spent > 0 || history.uncertain { try saveLedger(history) }
        try FileManager.default.trashItem(at:dir,resultingItemURL:nil)
    }
    var answers:[String:String]=[:]
    var sample:Bool=false
    var voiceNote:String=""
    var recordedMixFingerprint: String?
    var dir:URL { FolioPaths.root.appendingPathComponent("Episodes").appendingPathComponent(id.uuidString) }
    var file:URL? { guard let n=filename,!n.contains("/"),!n.hasPrefix(".") else{return nil};return dir.appendingPathComponent(n) }
    var archive:URL {dir.appendingPathComponent("Previous.json")}
    private var manifest: URL { dir.appendingPathComponent("Episode.json") }
    private struct Edits: Codable {
        let base: Draft
        let script: Draft
    }
    private var recovery: URL { dir.appendingPathComponent("Working.json") }
    var workingDraft: Draft? {
        guard let data = try? Data(contentsOf:recovery),
              let edits = try? JSONDecoder().decode(Edits.self,from:data),
              edits.base == draft else { return nil }
        return edits.script
    }
    func autosave(_ script: Draft) throws {
        if script == draft {
            if FileManager.default.fileExists(atPath:recovery.path) {
                try FileManager.default.removeItem(at:recovery)
            }
        } else {
            try JSONEncoder().encode(Edits(base:draft,script:script)).write(to:recovery,options:.atomic)
        }
    }
    var revisedFrom: UUID?
    func previous()->Episode? {
        if let parent = revisedFrom {
            let manifest = dir.deletingLastPathComponent().appendingPathComponent(parent.uuidString).appendingPathComponent("Episode.json")
            guard let data = try? Data(contentsOf:manifest),
                  let prior = try? JSONDecoder().decode(Self.self,from:data),
                  prior.id == parent, prior.episodeID == episodeID, prior.finished else { return nil }
            return prior
        }
        // Earlier releases kept one undo snapshot inside the same edition.
        guard let data=try? Data(contentsOf:archive),let older=try? JSONDecoder().decode(Episode.self,from:data),older.id==id else{return nil}
        return older
    }
    func preserve()throws{try JSONEncoder().encode(self).write(to:archive,options:.atomic)}
    func revision(_ script: Draft) throws -> Episode {
        var copy = self
        copy.id = UUID()
        copy.created = Date()
        copy.originalID = episodeID
        copy.revisedFrom = id
        copy.jacketID = key
        copy.draft = script
        copy.filename = nil
        copy.marks = []
        copy.position = 0
        copy.duration = 0
        copy.voiceNote = ""
        copy.answers = [:]
        // Include pending request markers. A fork must never erase billing uncertainty.
        let fm = FileManager.default
        let source = dir.appendingPathComponent("Segments")
        let target = copy.dir.appendingPathComponent("Segments")
        try fm.createDirectory(at:copy.dir,withIntermediateDirectories:true)
        do {
            if fm.fileExists(atPath:source.path) {
                try fm.copyItem(at:source,to:target)
            } else {
                try fm.createDirectory(at:target,withIntermediateDirectories:false)
            }
        } catch {
            try? fm.removeItem(at:copy.dir)
            throw error
        }
        return copy
    }
    // id owns this edition's files and playback state. Legacy entries have
    // no known parent, so each starts its own group without a disk migration.
    var originalID: UUID?
    var episodeID: UUID { originalID ?? id }
    var bookID: UUID?
    var gaps: [SourcePiece]?
    var repairedPassageID: UUID?
    var omissions: [String]?
    var coverageNote: String? {
        let skipped = gaps?.map(\.label) ?? omissions ?? []
        var notes = [gaps == nil && !skipped.isEmpty ? "Coverage unknown." : SourcePiece.coverage(pieces + (gaps ?? []))]
        if !skipped.isEmpty {
            notes.append("Partial source. Skipped " + skipped.joined(separator: ", ") + ".")
        }
        // Earlier saves collapsed duplicate gap names, even when only one
        // label remains. Their original count cannot be reconstructed.
        if (!skipped.isEmpty && gaps == nil) || draft.sections.contains(where: { $0.hasAmbiguousReference(in: pieces) }) {
            notes.append("Ambiguous source labels in this older draft. Same-named items may be indistinguishable.")
        }
        return notes.joined(separator: " ")
    }
    var jacketID: String?
    var follows: Continuation?
    /// About three times what was just heard, in steps of five minutes.
    var minutesDeeper: Int { min(20,max(5,Int((duration*3/300).rounded())*5)) }
    var continuation: Continuation {
        Continuation(part:(follows?.part ?? 1)+1,title:draft.title,heard:(follows?.heard ?? [])+draft.sections)
    }
    var key:String {sample ? "sample" : (jacketID ?? id.uuidString)}
    var finished:Bool { if let file {return FileManager.default.fileExists(atPath:file.path)};return false }
    var words:Int{draft.sections.reduce(0){$0+$1.lines.reduce(0){$0+$1.text.split(whereSeparator:{$0.isWhitespace}).count}}}
    var timeNote:String? {
        guard !sample,duration>0,abs(duration-Double(options.seconds)) > min(Double(options.seconds)*0.05,30) else{return nil}
        return "Requested "+stamp(Double(options.seconds))+" · Finished "+stamp(duration)+". Adjust the script or make a new cut to change the length."
    }
    func transcript(_ guide:Bool=false)->String{
        var lines=["# "+draft.title,"",finished ? stamp(duration)+" · "+voiceNote : "Draft · "+String(words)+" words",""]
        if let follows { lines += ["Part \(follows.part). Follows “\(follows.title)”.", ""] }
        if let coverageNote { lines += [coverageNote, ""] }
        if guide{
            lines += ["## What to remember"]+draft.takeaways.map{"- "+$0}+["","## Check yourself"]+draft.quiz+["","## Listening map"]
        }
        for (i,section) in draft.sections.enumerated(){
            let t=marks.indices.contains(i) ? stamp(marks[i])+"   " : ""
            lines.append((guide ? "- ":"## ")+t+section.title)
            if !guide {for line in section.lines {lines.append("\n**"+(line.host==1 ? options.hostB : options.hostA)+"**  "+line.text)}}
            lines.append("Source — "+section.source+"\n")
        }
        return lines.joined(separator:"\n")
    }
    func save()throws{
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        try JSONEncoder().encode(self).write(to:manifest,options:.atomic)
    }
    func cacheExplanation(_ answer: String, for hash: String) throws -> (episode: Episode, answer: String) {
        var saved = try requireSavedPlan()
        guard saved.finished, saved.duration == duration, saved.marks == marks,
              saved.recordedMixFingerprint == recordedMixFingerprint else {
            throw FolioError("This edition changed. Reopen it from the library.")
        }
        if let cached = saved.answers[hash], !cached.isEmpty { return (saved, cached) }
        saved.answers[hash] = answer
        try JSONEncoder().encode(saved).write(to:manifest,options:.atomic)
        return (saved, answer)
    }
    // Position can change during playback. The plan and recorded result cannot.
    @discardableResult
    func requireSavedPlan() throws -> Episode {
        guard let data = try? Data(contentsOf:manifest),
              let saved = try? JSONDecoder().decode(Self.self,from:data),
              saved.id == id, saved.episodeID == episodeID, saved.draft == draft,
              saved.filename == filename, saved.options == options,
              saved.pieces == pieces, saved.gaps == gaps else {
            throw FolioError("This edition changed or was removed. Reopen it in the library before continuing.")
        }
        return saved
    }
    static func library()->[Episode]{
        let parent=FolioPaths.root.appendingPathComponent("Episodes")
        return ((try? FileManager.default.contentsOfDirectory(at:parent,includingPropertiesForKeys:nil)) ?? []).compactMap{url -> Episode? in
            guard let data=try? Data(contentsOf:url.appendingPathComponent("Episode.json")),let ep=try? JSONDecoder().decode(Self.self,from:data),url.lastPathComponent==ep.id.uuidString else{return nil}
            return ep
        }.sorted{$0.created>$1.created}
    }
    static var demo:Episode {
        let a=SectionDraft(title:"The lunch crowd",lines:[
            SpokenLine(host:0,text:"Five people are having lunch. A billionaire walks in. Suddenly the average customer is worth millions."),
            SpokenLine(host:1,text:"And I'm still splitting the fries. If you owned the place, would you raise the price of lunch?"),
            SpokenLine(host:0,text:"Let's look at the receipts. Five lunches at ten dollars each. Our sixth customer orders a hundred dollars’ worth of oysters."),
            SpokenLine(host:1,text:"That's a hundred and fifty dollars across six people. The mean bill is twenty-five dollars. Nobody actually paid twenty-five dollars.")],source:"Folio Originals · Six receipts")
        let b=SectionDraft(title:"The middle bill",lines:[
            SpokenLine(host:0,text:"Line up those six bills from smallest to largest. The two in the middle are both ten dollars. Their average is the median. Ten dollars."),
            SpokenLine(host:1,text:"And if the oyster fan orders another hundred dollars’ worth?"),
            SpokenLine(host:0,text:"The mean climbs. The two bills in the middle don't budge. The median only cares which values occupy those middle spots."),
            SpokenLine(host:1,text:"So the median is more useful for understanding what a typical diner spent here. But the owner still wants to pay the rent.")],source:"Folio Originals · Six receipts")
        let c=SectionDraft(title:"A different question",lines:[
            SpokenLine(host:0,text:"Exactly. Tomorrow a table of six orders the original six meals again. Can we predict sales by multiplying the median by six?"),
            SpokenLine(host:1,text:"That gives me sixty dollars. I'm missing ninety dollars, and probably a very happy oyster supplier."),
            SpokenLine(host:0,text:"Multiply the mean by six instead. Twenty-five times six is one hundred and fifty. You get the total back."),
            SpokenLine(host:1,text:"So before you ask for an average, ask which job you want it to do. Are we describing a diner, or balancing the till?")],source:"Folio Originals · Six receipts")
        let sections=[a,b,c]
        let draft=Draft(title:"The trouble with averages",sections:sections,takeaways:["The mean gives equal shares of the total.","The median is the middle of an ordered list.","Choose a measure that serves the question."],quiz:["What did the six customers spend in total? $150.","Which bill represents the middle? $10.","Which measure recovers total sales when multiplied by six? The mean."],notice:"")
        var ep=Episode(pieces:[SourcePiece(label:a.source,text:sections.flatMap{$0.lines.map(\.text)}.joined(separator:" "))],options:WriteOptions(seconds:92,focus:"",style:"Conversation",level:"Everyday",solo:false,hostA:"Ellis",hostB:"June",persona:""),draft:draft)
        ep.sample=true
        return ep
    }
}
struct RenderSettings:Sendable, Codable, Equatable {
    let paid:Bool, a:String,b:String,pronunciation:String,name:String,cap:Int
    init(sample:Bool=false,solo:Bool=false){
        let p=UserDefaults.standard
        paid = !sample && p.bool(forKey:"useEleven")
        a=paid ? p.string(forKey:"voiceA") ?? "" : ""
        b=paid && !solo ? p.string(forKey:"voiceB") ?? "" : ""
        pronunciation=sample ? "" : (p.string(forKey:"pronounce") ?? "")
        let al=p.string(forKey:"voiceALabel") ?? "Host one",bl=p.string(forKey:"voiceBLabel") ?? "Host two"
        name=paid ? "ElevenLabs · "+al+(solo ? "" : " & "+bl) : "Mac voices"
        cap=p.integer(forKey:"creditCap")
    }
    /// Names what sets the reading pace. Mac voices follow Folio’s own.
    var voices:String? { paid ? "\(Eleven.model)|\(a)|\(b)" : nil }
    var pace:Double { Pace.planned(voices) }
    func spoken(_ text:String)->String{
        // Match the original script once so a phonetic spelling can't trigger another rule.
        var rules = [String:String]()
        for line in pronunciation.split(separator:"\n"){
            let parts=line.components(separatedBy:"=").map{$0.trimmingCharacters(in:.whitespaces)}
            if parts.count==2,!parts[0].isEmpty,!parts[1].isEmpty { rules[parts[0].lowercased()] = parts[1] }
        }
        guard !rules.isEmpty else { return text }
        let terms = rules.keys.sorted { $0.count > $1.count }.map { NSRegularExpression.escapedPattern(for:$0) }
        let pattern = #"(?<!\w)(?:"# + terms.joined(separator:"|") + #")(?!\w)"#
        guard let expression = try? NSRegularExpression(pattern:pattern,options:.caseInsensitive) else { return text }
        let result = NSMutableString(string:text)
        for match in expression.matches(in:text,range:NSRange(text.startIndex...,in:text)).reversed() {
            if let replacement = rules[result.substring(with:match.range).lowercased()] {
                result.replaceCharacters(in:match.range,with:replacement)
            }
        }
        return result as String
    }
}
struct Block:Sendable {
    var section:Int
    var lines:[SpokenLine]  // As recorded. ElevenLabs lines carry delivery notes.
    var file:URL
    var estimate:Int
    var reviewPriorRequest = false
    var macVoices: MacVoices?
    var words:Int { lines.reduce(0){$0+Direction.spokenWords($1.text)} }
    var marker:URL {file.appendingPathExtension("pending")}
    func markPending() throws {
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try Data("Verify this request in ElevenLabs before retrying.".utf8).write(to:marker,options:.atomic)
    }
    var cachedSeconds:Double? { try? FolioAudio.checkedRecordingDuration(file) }
    // Keep the destination and billing marker private to this edition. Other
    // editions can supply audio for playback and mixing, never a write target.
    var otherRecordings: [URL] = []
    var cachedRecording: (url: URL, seconds: Double)? {
        if let seconds = cachedSeconds { return (file,seconds) }
        for url in otherRecordings {
            if let seconds = try? FolioAudio.checkedRecordingDuration(url) { return (url,seconds) }
        }
        return nil
    }
    var recording: URL { otherRecordings.isEmpty ? file : (cachedRecording?.url ?? file) }
    var cached:Bool { cachedRecording != nil }
    var uncertain:Bool { !cached && (reviewPriorRequest || FileManager.default.fileExists(atPath:marker.path) || FileManager.default.fileExists(atPath:file.path)) }
}
struct MixOverrun: LocalizedError {
    let seconds: Double
    let limit: Double
    var errorDescription: String? {
        "The complete mix runs " + stamp(ceil(seconds)) + " rounded up. Your limit is " + stamp(limit) + ". Your recorded parts are saved."
    }
}

struct RecordingReview: Sendable {
    var pending = [Block]()
    var savedSeconds = 0.0
    var reusable = 0
    var details = [String]()
    var credits: Int { pending.reduce(0) { $0 + $1.estimate } }
    var summary: String {
        "Record \(pending.count) · Reuse \(reusable) · \(stamp(savedSeconds)) of narration saved · Est. \(credits) credits"
    }
}

enum Producer {
    private struct MixInputs: Encodable {
        let draft: Draft
        let options: WriteOptions
        let segments: [String]
        let pronunciation: String
        let voiceNote: String
        let music: Bool
    }

    private static func usesMusic(_ episode: Episode) -> Bool {
        !episode.sample && UserDefaults.standard.bool(forKey:"music")
    }

    private static func mixFingerprint(_ episode: Episode, blocks: [Block], config: RenderSettings, music: Bool) -> String? {
        let inputs = MixInputs(draft:episode.draft, options:episode.options,
                               segments:blocks.map { $0.file.lastPathComponent },
                               pronunciation:config.pronunciation, voiceNote:config.name, music:music)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(inputs) else { return nil }
        return SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
    }

    static func matchesSavedMix(_ episode: Episode, blocks: [Block], config: RenderSettings) -> Bool {
        guard let saved = episode.recordedMixFingerprint,
              saved == mixFingerprint(episode,blocks:blocks,config:config,music:usesMusic(episode)),
              let file = episode.file,
              let duration = try? FolioAudio.encodedDuration(file) else { return false }
        return abs(duration - episode.duration) < 0.1
    }

    /// Predict the work before forking an edition. Repeated passages only
    /// require one recording, even when that recording is missing.
    static func review(_ blocks: [Block]) -> RecordingReview {
        var result = RecordingReview()
        var first = [URL:Int]()
        for (index,block) in blocks.enumerated() {
            let action: String
            if let seconds = block.cachedRecording?.seconds {
                result.savedSeconds += seconds
                result.reusable += 1
                action = "Reuse · " + stamp(seconds)
            } else if let earlier = first[block.file] {
                action = "Repeat part \(earlier)"
            } else {
                first[block.file] = index + 1
                result.pending.append(block)
                action = "Record · \(block.estimate) credits"
            }
            let excerpt = block.lines.first?.text.prefix(65) ?? ""
            result.details.append("Part \(index + 1) · Chapter \(block.section + 1) · \(action)\n\(excerpt)")
        }
        return result
    }

    static func chunks(_ lines:[SpokenLine],limit:Int=1640)->[[SpokenLine]]{
        var groups=[[SpokenLine]](),group=[SpokenLine](),count=0
        func flush(){if !group.isEmpty{groups.append(group);group=[];count=0}}
        for line in lines {
            var text=line.text.trimmingCharacters(in:.whitespacesAndNewlines)
            while !text.isEmpty {
                var clipped=String(text.prefix(limit))
                if text.count>limit,let end=clipped.lastIndex(where:{$0.isWhitespace}){clipped=String(clipped[..<end])}
                if count+clipped.count>limit || group.count>=20{flush()}
                group.append(SpokenLine(host:line.host,text:clipped))
                count+=clipped.count
                text=String(text.dropFirst(clipped.count)).trimmingCharacters(in:.whitespacesAndNewlines)
            }
        }
        flush()
        return groups
    }
    /// The expected length, when a paid episode is on course to miss its limit.
    /// Uses finished parts first, then the pace of these voices. Returns nil if there is nothing to go on.
    static func overrun(_ ep:Episode,_ blocks:[Block],_ config:RenderSettings)->Double? {
        guard config.paid, !ep.sample else { return nil }
        var seconds = 0.0, spoken = 0
        for block in blocks {
            guard let recording = block.cachedRecording else { continue }
            seconds += recording.seconds
            spoken += block.words
        }
        let measured = spoken < 30 || seconds <= 0 ? nil : Double(spoken)*60/seconds
        guard let pace = Pace.learned(config.voices) ?? measured else { return nil }
        let left = blocks.reduce(0){$0+$1.words}-spoken
        let expected = seconds+Double(left)*60/pace
        return expected > ep.options.limit ? expected : nil
    }
    static func lengthWarning(_ expected:Double,_ ep:Episode,_ blocks:[Block])->(title:String,detail:String) {
        let done = blocks.filter(\.cached).count
        let basis = done == 0 ? "That’s how quickly these voices have read before. Nothing has been sent to ElevenLabs." :
            done < blocks.count ? "That’s based on the parts already recorded, which are saved. The rest hasn’t been sent to ElevenLabs." :
            "Every part is already recorded, so finishing it uses no more credits."
        return ("This episode may run "+stamp(expected),
                "Your limit is "+stamp(ep.options.limit)+". "+basis)
    }

    /// Suggest one named cut for review. Keep the opening and ending intact.
    static func shorterDraft(_ original: Draft, protecting authored: [String] = []) -> (draft: Draft, removal: String)? {
        var draft = original
        let protected = authored.map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }.filter { !$0.isEmpty }
        func reserved(_ line: SpokenLine) -> Bool {
            protected.contains { line.text.localizedCaseInsensitiveContains($0) }
        }
        for index in draft.sections.indices.dropFirst().dropLast().reversed() {
            let chapter = draft.sections[index]
            guard !chapter.lines.contains(where:reserved) else { continue }
            draft.removeChapter(at:index)
            return (draft, "chapter “" + chapter.title + "”")
        }
        // Keep chapter boundaries, the key sentence and question/answer pairs.
        // A short first chapter may leave the only secondary turn in the second.
        for index in draft.sections.indices {
            let chapter = draft.sections[index]
            for turn in chapter.lines.indices.dropFirst().dropLast() {
                let line = chapter.lines[turn]
                guard !reserved(line), !line.text.contains("?"),
                      !chapter.lines[turn-1].text.hasSuffix("?") else { continue }
                if let key = chapter.keyIdea, !key.isEmpty, line.text.localizedCaseInsensitiveContains(key) { continue }
                draft.sections[index].lines.remove(at:turn)
                draft.sections[index].recall = nil
                (draft.takeaways,draft.quiz) = Writer.guide(for:draft.sections)
                return (draft, "the line “" + line.text + "”")
            }
        }
        return nil
    }
    static func plan(_ ep:Episode,_ config:RenderSettings)->[Block]{
        let folder=ep.dir.appendingPathComponent("Segments")
        var result=[Block]()
        let voices = config.paid ? nil : ep.options.cast?.voices
        for (i,section) in ep.draft.sections.enumerated(){
            let mood=Direction.mood(of:section.lines,style:ep.options.style)
            var lines=section.lines.map{SpokenLine(host:ep.options.solo ? 0:$0.host,text:config.spoken($0.text))}
            // A short opening can be auditioned separately, then reused verbatim.
            if i==0 && !ep.sample {
                var prefix=[SpokenLine](),wc=0
                while let l=lines.first,wc<55 {
                    let words=l.text.split(whereSeparator:{$0.isWhitespace})
                    if wc>0 && wc+words.count>90{break}
                    if words.count>90 {
                        let split=words[72].startIndex
                        prefix.append(SpokenLine(host:l.host,text:String(l.text[..<split])))
                        lines[0].text=String(l.text[split...]);break
                    }
                    prefix.append(lines.removeFirst());wc+=words.count
                }
                result += make(prefix,i,folder,ep.options.solo,config,mood,voices,opening:true)
            }
            result += make(lines,i,folder,ep.options.solo,config,mood,voices)
        }
        if config.paid && !ep.sample {
            let others = Episode.library().filter {
                !$0.sample && $0.id != ep.id && $0.episodeID == ep.episodeID
            }.map { $0.dir.appendingPathComponent("Segments") }
            // Even a changed script or voice must surface unresolved requests.
            let uncertain = ([folder] + others).contains { needsBillingReview(in:$0) }
            for i in result.indices {
                let name = result[i].file.lastPathComponent
                result[i].otherRecordings = others.map { $0.appendingPathComponent(name) }
                    .filter { FileManager.default.fileExists(atPath:$0.path) }
                result[i].reviewPriorRequest = uncertain || !result[i].otherRecordings.isEmpty
            }
        }
        return result
    }
    private static func needsBillingReview(in folder:URL) -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath:folder.path) else { return false }
        guard let files = try? fm.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil) else { return true }
        return files.contains { url in
            guard url.lastPathComponent.hasSuffix(".mp3.pending") else { return false }
            let prior = Block(section:0, lines:[], file:url.deletingPathExtension(), estimate:0)
            return !prior.cached
        }
    }
    private static func make(_ lines:[SpokenLine],_ index:Int,_ folder:URL,_ solo:Bool,_ config:RenderSettings,_ mood:Direction.Mood,_ voices:MacVoices?,opening:Bool=false)->[Block]{
        chunks(lines).enumerated().map{ part,script in
            let group=config.paid ? Direction.perform(script,mood:mood,opensEpisode:opening && part==0,solo:solo) : script
            let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
            // Preserve old cache keys for automatic voices and paid recordings.
            var data=Data(((config.paid ? "folio3|\(Eleven.model)|" : "folio2|false|")+"\(config.a)|\(config.b)|\(solo)|").utf8)
            if let voices { data.append((try? encoder.encode(voices)) ?? Data()) }
            data.append((try? encoder.encode(group)) ?? Data())
            let hash=SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
            return Block(section:index,lines:group,file:folder.appendingPathComponent(hash+(config.paid ? ".mp3":".wav")),estimate:config.paid ? Eleven.estimatedCredits(group,solo:solo):0,macVoices:voices)
        }
    }
    static func render(_ b:Block,_ config:RenderSettings,solo:Bool)async throws{
        try Task.checkCancellation()
        if b.cached{return}
        try FileManager.default.createDirectory(at:b.file.deletingLastPathComponent(),withIntermediateDirectories:true)
        let temp=b.file.deletingLastPathComponent().appendingPathComponent(UUID().uuidString+"."+b.file.pathExtension)
        defer {try? FileManager.default.removeItem(at:temp)}
        if config.paid {
            if !FileManager.default.fileExists(atPath:b.marker.path) { try b.markPending() }
            try await Eleven.render(b.lines,voiceA:config.a,voiceB:config.b,solo:solo,to:temp)
        }else{
            try await FolioAudio.speak(b.lines,to:temp,rate:1,voices:b.macVoices)
        }
        let seconds = try FolioAudio.publishRecording(temp,to:b.file,paid:config.paid)
        try? FileManager.default.removeItem(at:b.marker)
        if config.paid { Pace.hear(words:b.words,seconds:seconds,voices:config.voices) }
    }
    static func master(_ ep:Episode,blocks:[Block],config:RenderSettings)async throws->Episode {
        var out=ep
        let urls=blocks.map(\.recording)
        let ext=config.paid ? "mp3" : FolioAudio.preferredExtension
        let audio=ep.dir.appendingPathComponent(UUID().uuidString+"."+ext)
        var accepted = false
        defer { if !accepted { try? FileManager.default.removeItem(at: audio) } }
        let music = usesMusic(ep)
        let lengths=try await FolioAudio.mix(urls,to:audio,speed:1,music:music)
        guard lengths.count==blocks.count else{throw FolioError("Audio chapters didn’t align. Please try mixing again.")}
        let seconds=try FolioAudio.encodedDuration(audio)
        guard seconds>0 else{throw FolioError("The mixed episode was empty. Your sections are saved.")}
        if !ep.sample && seconds > ep.options.limit {
            throw MixOverrun(seconds:seconds,limit:ep.options.limit)
        }
        let scale=seconds/max(lengths.reduce(0,+),0.1)
        var marks=[Double](),pos=0.0
        for (b,l) in zip(blocks,lengths){
            while marks.count<=b.section{marks.append(pos)}
            pos += l*scale
        }
        out.marks=marks;out.duration=seconds;out.filename=audio.lastPathComponent;out.position=0;out.voiceNote=config.name
        out.recordedMixFingerprint = mixFingerprint(ep,blocks:blocks,config:config,music:music)
        try Task.checkCancellation()
        accepted = true
        return out
    }
}


/// Match whole statements. A label, a shared number or a chapter citation
/// alone cannot establish that someone said a particular thing.
struct ClaimReview {
    enum Kind: String {
        case quotation = "Quotation"
        case commentary = "Commentary"
        case unsupported = "Unsupported"
        case filler = "Remove filler"
        case paraphrase = "Paraphrase"
        case interpretation = "Interpretation"
    }
    var blocksRecording: Bool { kind == .unsupported || kind == .filler }
    let statement: String
    let kind: Kind
    let support: SourcePiece?
    var excerpt: String? = nil
    var candidates: [Candidate] = []

    private(set) var suggestion: String? = nil

    // Return an editable proposal only. The revised exchange goes through
    // the same claim and dialogue checks as any other edit.
    static func revision(_ checks: [ClaimReview]) -> String? {
        guard checks.contains(where: \.blocksRecording) else { return nil }
        var result = [String]()
        for claim in checks {
            if claim.blocksRecording {
                guard let suggestion = claim.suggestion else { return nil }
                if !suggestion.isEmpty { result.append(suggestion) }
            } else {
                result.append(claim.statement)
            }
        }
        return result.joined(separator:" ")
    }

    struct Candidate {
        let piece: SourcePiece
        let id: UUID
        let excerpt: String
        let statement: String
        let isQuestion: Bool
        func approval(_ reading: SpokenLine.Review.Reading) -> SpokenLine.Review {
            .init(statement:statement, passageID:id, excerpt:excerpt, reading:reading)
        }
    }

    // Similarity suggests passages for a human to check. It never clears a
    // claim automatically. A figure must occur in the same sentence.
    private static func terms(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter }.filter { $0.count >= 4 }.map(String.init))
    }
    private static func figures(_ text: String) -> [String] {
        let pattern = #/[+−-]?\d+(?:[.,]\d+)*%?/#
        return text.matches(of: pattern).map { String($0.output) }
    }

    // Keep words, signs and units fixed. An earlier approval can restore a
    // single changed figure only while the exact evidence remains selected.
    private static func figureRevision(_ statement: String, numbers: [String], reviews: [SpokenLine.Review],
                                       passages: [String:[SourcePiece]]) -> String? {
        let digits = #/\d+(?:[.,]\d+)*/#
        let wording = statement.split(separator:digits,omittingEmptySubsequences:false)
        let approved = Set(reviews.compactMap { review -> String? in
            guard review.statement.split(separator:digits,omittingEmptySubsequences:false) == wording,
                  passages[review.excerpt]?.contains(where:{ $0.passageID == review.passageID }) == true,
                  terms(review.statement).intersection(terms(review.excerpt)).count >= 2 else { return nil }
            let confirmed = figures(review.statement)
            guard confirmed == figures(review.excerpt), confirmed.count == numbers.count,
                  zip(confirmed,numbers).filter({ $0.0 != $0.1 }).count == 1 else { return nil }
            return review.statement
        })
        if approved.count == 1 { return approved.first }
        guard approved.isEmpty, numbers.count == 1 else { return nil }
        let alternatives = passages.keys.filter {
            $0.split(separator:digits,omittingEmptySubsequences:false) == wording
        }
        guard let alternative = alternatives.first, alternatives.count == 1,
              passages[alternative]?.count == 1 else { return nil }
        return alternative
    }

    // A follow-up can share just one topic with its answer. Only suggest a
    // passage for explicit review. Never infer support from punctuation alone.
    private static func questionTopics(_ statement: String) -> Set<String> {
        guard statement.hasSuffix("?"), !statement.contains(where: \.isNumber) else { return [] }
        let words = statement.lowercased().split { !$0.isLetter }
        guard let first = words.drop(while: { $0 == "so" || $0 == "and" }).first,
              ["how", "why", "what", "when", "where", "which", "who"].contains(String(first)) else { return [] }
        let quantities: Set<Substring> = ["zero","one","two","three","four","five","six","seven","eight","nine",
            "ten","eleven","twelve","thirteen","fourteen","fifteen","sixteen","seventeen","eighteen","nineteen",
            "twenty","thirty","forty","fifty","sixty","seventy","eighty","ninety","hundred","thousand","million","billion",
            "trillion","half","third","quarter","double","twice","dozen"]
        guard quantities.isDisjoint(with:words) else { return [] }
        return terms(statement).subtracting(["what","when","where","which","much","many","does","that","this",
            "from","with","were","will","would","should","could","have","been","about","after","before","there","they"])
    }

    private static func sentences(_ text: String) -> [String] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).map {
            text[$0].split(whereSeparator: \.isWhitespace).joined(separator:" ")
        }.filter { !$0.isEmpty }
    }

    static func review(_ section: SectionDraft, in pieces: [SourcePiece]) -> [[ClaimReview]] {
        // A legacy import may have renamed the only source. Still require
        // a full text match. Never guess when a passage ID has gone missing.
        let evidence = section.passageIDs == nil && pieces.count == 1
            ? pieces : section.references(in: pieces)
        var passages = [String:[SourcePiece]]()
        for piece in evidence where !piece.isGap {
            var excerpts = Set(Writer.evidenceSentences(piece))
            for sentence in Array(excerpts) {
                let blocks = Writer.evidenceBlocks(sentence)
                if blocks.count > 1 { excerpts.formUnion(blocks.map { $0.joined(separator:" ") }) }
            }
            for sentence in excerpts {
                passages[sentence, default: []].append(piece)
            }
        }
        return section.lines.map { line in
            let questions = Set(sentences(line.studyPrompt ?? "").filter {
                $0.hasSuffix("?") && figures($0).isEmpty
            })
            return sentences(line.text).map { statement in
                if Writer.dialogueText(statement).isEmpty {
                    return ClaimReview(statement:statement, kind:.filler, support:nil, suggestion:"")
                }
                if let remainder = Writer.remainderAfterRepeatedPraise(statement) {
                    let capitalized = remainder.prefix(1).uppercased() + String(remainder.dropFirst())
                    let wording = [remainder,capitalized]
                    var suggestion = wording.first { passages[$0]?.count == 1 }
                    let numbers = figures(remainder)
                    if suggestion == nil, !numbers.isEmpty {
                        let alternatives = Set(wording.compactMap {
                            figureRevision($0,numbers:numbers,reviews:line.reviews ?? [],passages:passages)
                        })
                        if alternatives.count == 1 { suggestion = alternatives.first }
                    }
                    return ClaimReview(statement:statement, kind:.filler, support:nil, suggestion:suggestion)
                }
                if let matches = passages[statement], matches.count == 1 {
                    return ClaimReview(statement:statement, kind:.quotation, support:matches[0])
                }
                if questions.contains(statement) {
                    return ClaimReview(statement:statement, kind:.commentary, support:nil)
                }
                let words = terms(statement)
                let numbers = figures(statement)
                let topics = questionTopics(statement)
                var pending = ClaimReview(statement:statement, kind:.unsupported, support:nil)
                for excerpt in passages.keys.sorted() {
                    let sourceTerms = terms(excerpt)
                    let question = !topics.isDisjoint(with:sourceTerms)
                    let factual = words.intersection(sourceTerms).count >= 2 &&
                        (numbers.isEmpty || numbers == figures(excerpt))
                    guard question || factual else { continue }
                    for piece in passages[excerpt] ?? [] {
                        guard let id = piece.passageID else { continue }
                        let candidate = Candidate(piece:piece,id:id,excerpt:excerpt,statement:statement,isQuestion:question)
                        for review in line.reviews ?? [] where review == candidate.approval(review.reading) {
                            let kind: Kind
                            switch review.reading {
                            case .commentary where question: kind = .commentary
                            case .paraphrase where factual: kind = .paraphrase
                            case .interpretation where factual: kind = .interpretation
                            default: continue
                            }
                            return ClaimReview(statement:statement, kind:kind, support:piece, excerpt:excerpt)
                        }
                        pending.candidates.append(candidate)
                    }
                }
                if !numbers.isEmpty {
                    pending.suggestion = figureRevision(statement,numbers:numbers,reviews:line.reviews ?? [],passages:passages)
                }
                return pending
            }
        }
    }
}
