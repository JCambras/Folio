import AppKit
import SwiftUI
import UniformTypeIdentifiers
import AVFoundation
import MediaPlayer
import CryptoKit

typealias FSState<T> = SwiftUI.State<T>
struct EpisodeGroup: Identifiable {
    let id: UUID
    var editions: [Episode]
}

enum Page {case create, bookshelf, ask, library, sources, script, play}
enum Panel:String,Identifiable {case shelfReview, voices, shows, options, paste, time, transcript, explanation, prompt, files, source;var id:String{rawValue}}
struct InputItem: Identifiable, Sendable, Codable, Equatable {
    var id=UUID()
    var label:String
    var url:URL?
    var body:String?
    var clipboardPhoto: Data?
}
@MainActor
final class Deck:NSObject,ObservableObject,AVAudioPlayerDelegate {
    @Published var playing=false
    @Published var elapsed=0.0
    @Published var duration=0.0
    @Published var speed:Float=1
    @Published var title=""
    @Published var peaks=[CGFloat]()
    var readPeaks:Task<Void,Never>?
    var player:AVAudioPlayer?
    var clock:Timer?
    var onSave:((Double)->Void)?
    var lastSave=0
    var finished:(()->Void)?
    var showNow=false
    override init(){
        super.init()
        let keys=MPRemoteCommandCenter.shared()
        keys.playCommand.addTarget{[weak self] _ in Task{@MainActor in self?.play()};return .success}
        keys.pauseCommand.addTarget{[weak self] _ in Task{@MainActor in self?.pause()};return .success}
        keys.togglePlayPauseCommand.addTarget{[weak self] _ in Task{@MainActor in self?.toggle()};return .success}
        keys.skipForwardCommand.preferredIntervals=[15];keys.skipBackwardCommand.preferredIntervals=[15]
        keys.skipForwardCommand.addTarget{[weak self] _ in Task{@MainActor in self?.skip(15)};return .success}
        keys.skipBackwardCommand.addTarget{[weak self] _ in Task{@MainActor in self?.skip(-15)};return .success}
        keys.changePlaybackPositionCommand.addTarget{[weak self] event in
            guard let e=event as? MPChangePlaybackPositionCommandEvent else{return .commandFailed}
            let t=e.positionTime
            Task{@MainActor in self?.seek(t)};return .success
        }
    }
    func load(_ url:URL,title:String,position:Double=0,now:Bool=false)throws{
        stop()
        let p=try AVAudioPlayer(contentsOf:url)
        p.delegate=self;p.enableRate=true;p.rate=speed
        guard p.prepareToPlay() else{throw FolioError("Audio could not load. Try exporting the audio or mixing it again.")}
        player=p;self.title=title;duration=p.duration
        if now{
            let length = p.duration
            readPeaks = Task { [weak self] in
                let values = await FolioAudio.waveform(url, duration: length)
                if !Task.isCancelled { self?.peaks = values }
            }
        }
        showNow=now;seek(position>=p.duration-0.3 ? 0:position)
    }
    func startClock(){
        clock?.invalidate()
        clock=Timer.scheduledTimer(withTimeInterval:0.24,repeats:true){ [weak self] _ in
            Task{@MainActor in
                guard let self,let player=self.player,self.playing else{return}
                self.elapsed=player.currentTime
                if abs(self.lastSave-Int(self.elapsed))>=6{self.lastSave=Int(self.elapsed);self.onSave?(self.elapsed)}
            }
        }
    }
    func signal(){
        guard showNow else{return}
        MPNowPlayingInfoCenter.default().nowPlayingInfo=[MPMediaItemPropertyTitle:title,MPMediaItemPropertyArtist:"Folio",MPMediaItemPropertyPlaybackDuration:duration, MPNowPlayingInfoPropertyElapsedPlaybackTime:elapsed,MPNowPlayingInfoPropertyPlaybackRate:playing ? speed:0]
        MPNowPlayingInfoCenter.default().playbackState=playing ? .playing : .paused
    }
    func seek(_ t: Double) {
        elapsed = min(duration, max(0, t))
        player?.currentTime = elapsed
        if !playing { onSave?(elapsed) }
        signal()
    }
    func skip(_ t:Double){seek(elapsed+t)}
    func setSpeed(_ value:Float){speed=value;player?.rate=speed;signal()}
    func play() {
        guard player != nil else { return }
        if elapsed >= duration - 0.15 { seek(0) }
        resume()
    }
    func resume() {
        guard let player else { return }
        playing = player.play()
        if playing { startClock() }
        signal()
    }
    func toggle(){if playing{pause()}else{play()}}
    func pause(){player?.pause();clock?.invalidate();if let player,playing{elapsed=player.currentTime};playing=false;onSave?(elapsed);signal()}
    func stop(){pause();readPeaks?.cancel();peaks=[];player?.stop();player=nil;onSave=nil;finished=nil;elapsed=0;duration=0;if showNow{MPNowPlayingInfoCenter.default().nowPlayingInfo=nil};showNow=false}
    nonisolated func audioPlayerDidFinishPlaying(_ player:AVAudioPlayer,successfully flag:Bool){
        Task{@MainActor in guard player===self.player else{return};self.clock?.invalidate();self.elapsed=self.duration;self.playing=false;self.onSave?(0);self.signal();self.finished?()}
    }
}
@MainActor final class AsideReader: NSObject, AVSpeechSynthesizerDelegate {
    private let narration = AVSpeechSynthesizer()
    private var pending: (utterance: AVSpeechUtterance, complete: () -> Void)?

    func speak(_ text: String, complete: @escaping () -> Void) {
        stop()
        let utterance = AVSpeechUtterance(string:text)
        utterance.voice = AVSpeechSynthesisVoice(language:"en-US")
        utterance.rate = 0.49
        pending = (utterance, complete)
        narration.delegate = self
        narration.speak(utterance)
    }

    func stop() {
        pending = nil
        narration.stopSpeaking(at:.immediate)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard let pending = self.pending, pending.utterance === utterance else { return }
            self.pending = nil
            pending.complete()
        }
    }
}
@MainActor final class Studio:ObservableObject {
    @Published private(set) var showFirstEpisodeGuide = true

    var firstEpisodeHelp: String {
        Writer.available
            ? "Folio writes on your Mac. If writing is unavailable, you can still record a guided reading."
            : "Apple Intelligence is unavailable. You can still record a guided reading using passages from your material."
    }

    func skipFirstEpisodeGuide() {
        showFirstEpisodeGuide = false
        defaults.set(true, forKey:"firstEpisodeGuideComplete")
    }

    @Published var page:Page = .create
    @Published var panel:Panel? {
        didSet {
            if oldValue == .explanation && panel != .explanation { endExplanation(resume:true) }
        }
    }
    @Published var problem:String?
    @Published var jacket = Jacket()
    @Published var items = [InputItem]() {
        didSet {
            if !active, let saved = brief, items != saved.items {
                do { try updateInputs(items, from:saved) }
                catch { problem = "Could not update your saved sources. " + error.localizedDescription }
            }
            if items.isEmpty && !oldValue.isEmpty { jacket = Jacket() }
        }
    }
    var jacketTitle: String { jacket.customTitle.isEmpty ? Jacket.suggestion(items) : jacket.customTitle }
    @Published var pieces=[SourcePiece]() { didSet { saveReview() } }
    @Published var profile:ShowProfile? {didSet{if let p=profile,let d=try? JSONEncoder().encode(p){defaults.set(d,forKey:"pair")}else{defaults.removeObject(forKey:"pair")}}}
    @Published var selections:[URL]=[]
    @Published var bookMatches = [BookMatch]()
    @Published private(set) var shelf: Bookshelf?
    @Published private(set) var selectedBook: ShelfBook?
    @Published var library:[Episode]=[]
    var episodeGroups: [EpisodeGroup] {
        // Preserve library order both between groups and within each group.
        var byID = Dictionary(grouping: library, by: \.episodeID)
        return library.compactMap { episode in
            guard let editions = byID.removeValue(forKey: episode.episodeID) else { return nil }
            return EpisodeGroup(id: episode.episodeID, editions: editions)
        }
    }
    @Published var current:Episode?
    @Published var script:Draft=Episode.demo.draft {
        didSet {
            guard page == .script, !loadingScript, let current else { return }
            do { try current.autosave(script) }
            catch { problem = "Could not save your script edits. " + error.localizedDescription }
        }
    }
    private var loadingScript = false

    func editScript(chapter: Int) {
        guard let current else { return }
        deck.pause()
        loadingScript = true
        defer { loadingScript = false }
        script = current.workingDraft ?? current.draft
        section = script.sections.indices.contains(chapter) ? chapter : 0
        page = .script
        if script != current.draft { note = "Recovered your last edits." }
    }
    @Published var prior:Episode?
    // A new take changes one chapter in the editor. Keep saved episode history separate.
    private var previousTake: (index: Int, chapter: SectionDraft)?
    var canUndoScript: Bool { previousTake != nil || prior != nil || current?.draft != script }
    @Published var section=0
    @Published var loading=""
    @Published var note=""
    @Published var explanation=""
    @Published var originalSource=""
    @Published var question = "" {
        didSet {
            // Ask can lead through Add files, a drop, or Bookshelf without calling plan(question:).
            if question.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                reviewPlan = false
            } else if page == .ask {
                reviewPlan = true
            }
        }
    }
    @Published var creationMode = CreationMode.quick
    @Published var episodePlan = EpisodePlan()
    var requiresScriptReview: Bool {
        creationMode == .producer || !episodePlan.isEmpty || reviewPlan || defaults.bool(forKey:"review")
    }
    @Published private(set) var reviewPlan = false
    @Published var flexible = false {
        didSet {
            if flexible { defaults.set(seconds, forKey:"approvedFlexibleSeconds") }
            else { defaults.removeObject(forKey:"approvedFlexibleSeconds") }
        }
    }
    @Published var seconds: Int = 600 {
        didSet {
            guard seconds != oldValue else { return }
            if flexible { flexible = false }
            defaults.set(seconds, forKey:"seconds")
        }
    }

    func offerExtraTime(confirm: ((Int) -> Bool)? = nil) {
        let requested = seconds
        let maximum = target.flexibleLimit
        let ceiling = stamp(Double(maximum))
        let accepted = confirm?(maximum) ?? check(
            "Allow up to " + ceiling + "?",
            "Your requested time is " + stamp(Double(requested)) + ". Take your time allows 20% extra, up to three more minutes.",
            "Allow " + ceiling)
        if accepted && seconds == requested { flexible = true }
    }

    func changeDuration(_ requested: Int, confirm: ((Int) -> Bool)? = nil) {
        guard requested != seconds else { return }
        let recheck = flexible
        seconds = requested
        if recheck { offerExtraTime(confirm: confirm) }
    }

    @Published var isExcerpt=false
    @Published private(set) var docked = false
    @Published var progress:Double?
    @Published var importing=false
    var task:Task<Void,Never>?
    var runner:UUID?
    var priorJacket: Jacket?
    private var priorBrief: CreationBrief?
    var priorItems:[InputItem]? {
        willSet {
            priorJacket = newValue == nil ? nil : jacket
            priorBrief = newValue == nil ? nil : brief
        }
    }
    // Update both lists before the pieces observer writes their single checkpoint.
    private var removedGaps = [SourcePiece]()
    private var brief: CreationBrief?
    var reviewRevision: UUID? { brief?.revision }
    private(set) var priorPieces: (pieces: [SourcePiece], removedGaps: [SourcePiece])?

    var sourceCoverage: String { SourcePiece.coverage(pieces + removedGaps) }

    func rememberSources() {
        priorPieces = (pieces, removedGaps)
    }

    func correctSource(_ index: Int, text: String) {
        guard pieces.indices.contains(index) else { return }
        var corrected = pieces[index]
        corrected.text = text
        corrected.warning = ""
        pieces[index] = corrected
    }

    func skipSource(_ index: Int) {
        rememberSources()
        var skipped = pieces[index]
        skipped.text = ""
        removedGaps.append(skipped)
        pieces.remove(at: index)
    }

    func removeSource(_ index: Int) {
        rememberSources()
        if pieces[index].isGap { removedGaps.append(pieces[index]) }
        pieces.remove(at: index)
    }
    private var aside: (id: UUID, edition: UUID, player: AVAudioPlayer, position: Double, playing: Bool)?
    var explanationPosition: Double? { aside?.position }
    var asideTask:Task<Void,Never>?
    var selectedInfo=0
    var fromStudio=true
    var wasPlaying=false
    private var defaultsAtResume: WriteOptions?
    var writeDraft = Writer.write
    var hasVoiceKey = { Eleven.hasKey }
    var confirmTransmission: (([Eleven.SpeechPreview]) -> Bool)?
    var acceptLength:((Double)->Bool)?
    var confirmCredits: ((Int) -> Bool)?
    var recordBlock: @MainActor (Block, RenderSettings, Bool) async throws -> Void = Producer.render
    let defaults=UserDefaults.standard
    let deck=Deck()
    private let asideReader = AsideReader()
    lazy var readExplanation: (String, @escaping () -> Void) -> Void = asideReader.speak
    var writeExplanation: @MainActor (SectionDraft, [SourcePiece], WriteOptions) async throws -> String = Writer.alternative
    var active:Bool{!loading.isEmpty}
    var titleTime:String{seconds%60==0 ? "\(seconds/60)-minute" : stamp(Double(seconds))}
    var target:WriteOptions{
        var result = currentOptions
        // Keep the brief's direction unless the user edits that setting after reopening.
        guard let initial = defaultsAtResume, let saved = brief else { return result }
        if result.style == initial.style { result.style = saved.options.style }
        if result.level == initial.level { result.level = saved.options.level }
        if result.solo == initial.solo { result.solo = saved.options.solo }
        if result.hostA == initial.hostA && result.hostB == initial.hostB &&
            result.persona == initial.persona && result.cast == initial.cast {
            result.hostA = saved.options.hostA
            result.hostB = saved.options.hostB
            result.persona = saved.options.persona
            result.cast = saved.options.cast
        }
        return result
    }
    private var currentOptions:WriteOptions{
        let solo=defaults.bool(forKey:"solo")
        return WriteOptions(seconds: seconds, focus: question.trimmingCharacters(in: .whitespacesAndNewlines),
                            style: defaults.string(forKey: "style") ?? "Conversation",
                            level: defaults.string(forKey: "level") ?? "Everyday", solo: solo,
                            hostA: "Ellis", hostB: "June", persona: "",
                            episodePlan: creationMode == .producer || !episodePlan.isEmpty ? episodePlan : nil,
                            creationMode: creationMode, flexible: flexible)
            .withHosts(profile)
    }
    init(){
        if let d=defaults.data(forKey:"pair"){profile=try? JSONDecoder().decode(ShowProfile.self,from:d)}
        if defaults.integer(forKey:"seconds")>0{seconds=defaults.integer(forKey:"seconds")}
        flexible = defaults.integer(forKey:"approvedFlexibleSeconds") == seconds
        library=Episode.library()
        showFirstEpisodeGuide = !defaults.bool(forKey:"firstEpisodeGuideComplete")
            && !library.contains { !$0.sample && $0.finished }
        do { shelf = try Bookshelf() }
        catch { problem = "The bookshelf could not be opened. Your saved file is unchanged. " + error.localizedDescription }
        for i in library.indices {
            let key = "pos." + library[i].id.uuidString
            if let saved = defaults.object(forKey: key) as? Double {
                library[i].position = min(library[i].duration, max(0, saved))
            }
        }
        do {
            if let checkpoint = try CreationBrief.load() {
                switch checkpoint {
                case .script(let id):
                    if let episode = library.first(where: { $0.id == id && !$0.finished }) { pick(episode) }
                    else { try FileManager.default.removeItem(at:CreationBrief.file) }
                case .pending(let saved):
                    // A crash between the episode and checkpoint writes must not replay narration.
                    if let episode = library.first(where: { $0.id == saved.id }) {
                        try CreationBrief.Checkpoint.script(saved.id).save()
                        pick(episode)
                        break
                    }
                    items = saved.items
                    jacket = saved.jacket
                    selectedBook = saved.book
                    question = saved.options.focus
                    seconds = saved.options.seconds
                    flexible = saved.options.flexible == true
                    episodePlan = saved.options.episodePlan ?? EpisodePlan()
                    creationMode = saved.options.creationMode ?? .quick
                    reviewPlan = saved.review
                    pieces = saved.pieces
                    removedGaps = saved.removedGaps
                    page = saved.reviewing ? .sources : .create
                    note = saved.reviewing ? "Continue reviewing your sources." : "Your import was interrupted. Create to continue."
                    brief = saved
                    defaultsAtResume = currentOptions
                }
            }
        } catch { problem = "Could not reopen the active brief. " + error.localizedDescription }
    }
    func check(_ title:String,_ detail:String,_ positive:String="Continue",negative:String="Cancel")->Bool{
        let alert=NSAlert();alert.messageText=title;alert.informativeText=detail
        let go=alert.addButton(withTitle:positive);let stop=alert.addButton(withTitle:negative)
        go.keyEquivalent="";stop.keyEquivalent="\r"
        return alert.runModal() == .alertFirstButtonReturn
    }
    private func inspectTransmission(_ previews:[Eleven.SpeechPreview], review:RecordingReview) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Allow this script to go to ElevenLabs?"
        alert.informativeText = review.summary + "\nReview the destinations, text, delivery notes and voice IDs below. Your spending allowance still applies. Cancel to keep the script on this Mac."
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x:0,y:0,width:500,height:270)
        guard let text = scroll.documentView as? NSTextView else { return false }
        text.isEditable = false
        text.font = .monospacedSystemFont(ofSize:12,weight:.regular)
        text.string = previews.map(\.display).joined(separator:"\n\n")
        text.scrollRangeToVisible(NSRange(location:0,length:0))
        alert.accessoryView = scroll
        alert.addButton(withTitle:"Allow ElevenLabs").keyEquivalent = ""
        alert.addButton(withTitle:"Cancel").keyEquivalent = "\r"
        return alert.runModal() == .alertFirstButtonReturn
    }
    func openVoices(){deck.pause();panel = .voices}
    func shows(_ batch:[URL]=[]){selections=batch;deck.pause();panel = .shows}
    func browse(){
        let op=NSOpenPanel();op.canChooseDirectories=false;op.allowsMultipleSelection=true;op.prompt="Add to episode"
        if op.runModal() == .OK{accept(op.urls,explicit:true)}
    }
    func accept(_ files:[URL],explicit:Bool=false){
        guard !active else{return}
        let sorted=files.sorted{$0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending}
        let transcripts=sorted.filter{["txt","vtt","srt","md","docx","rtf"].contains($0.pathExtension.lowercased())}
        var ordinary=sorted
        if !explicit && !transcripts.isEmpty {
            let alert=NSAlert();alert.messageText="How should Folio use the text?";alert.informativeText="Use it as material for the episode or as a reference for how your hosts talk. Style references stay out of the lesson."
            alert.addButton(withTitle:"Teach this material");alert.addButton(withTitle:"Design my hosts");alert.addButton(withTitle:"Cancel")
            let decision=alert.runModal()
            if decision == .alertThirdButtonReturn{return}
            if decision == .alertSecondButtonReturn {ordinary=sorted.filter{!transcripts.contains($0)};shows(transcripts)}
        }
        guard !ordinary.isEmpty else{return}
        priorItems=items
        var repeats=0
        var next=items
        for url in ordinary where url.isFileURL{
            if next.contains(where:{$0.url==url}){repeats+=1;continue}
            next.append(InputItem(label:url.lastPathComponent,url:url))
        }
        items = next
        if repeats>0{note="Skipped \(repeats) repeated file(s)."}else{note=""}
        if page != .create{home()}
    }
    func paste(){
        guard !active,panel==nil else{return}
        let pb=NSPasteboard.general
        if let urls=pb.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL],!urls.isEmpty{accept(urls);return}
        if let image=NSImage(pasteboard:pb),let bytes=image.tiffRepresentation{
            addPhoto(bytes)
            return
        }
        if let text=pb.string(forType:.string),!text.isEmpty{addText(text)}else{panel = .paste}
    }
    func addPhoto(_ bytes: Data) {
        priorItems = items
        items.append(InputItem(label:"Pasted photo \(items.count+1)", clipboardPhoto:bytes))
    }
    func addText(_ text:String){
        guard !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return}
        priorItems=items;items.append(InputItem(label:"Pasted notes \(items.count+1)",body:text));panel=nil
    }
    func undoMove(){
        if page == .sources, let old = priorPieces {
            rememberSources()
            removedGaps = old.removedGaps
            pieces = old.pieces
        }
        else if let old = priorItems {
            let previous = priorJacket
            let previousBrief = priorBrief
            priorItems = items
            if let previousBrief {
                do { try updateInputs(old, from:previousBrief) }
                catch { problem = error.localizedDescription; return }
            }
            items = old
            if let previous { jacket = previous }
        }
        objectWillChange.send()
    }
    func shutdown(){if page == .script && current?.draft != script{_ = try? applyEdits()};endExplanation(resume:false);deck.pause();task?.cancel()}
    func keepDraft()->Bool{
        if page == .script && current?.draft != script{
            do{_ = try applyEdits()}catch{problem=error.localizedDescription;return false}
        }
        return true
    }
    // Only finished episodes can travel between screens. Script auditions
    // must stop when the editor closes or the source of the audio changes.
    private func navigate(to destination: Page) {
        guard !active, keepDraft() else { return }
        if page == .script, brief == nil, case .script(let id)? = try? CreationBrief.load(), id == current?.id {
            do { try FileManager.default.removeItem(at:CreationBrief.file) }
            catch { problem = error.localizedDescription; return }
        }
        let canDock = (page == .play || docked) && !isExcerpt && deck.showNow &&
            deck.player != nil && current?.finished == true
        if canDock { docked = true } else { closePlayer() }
        endExplanation(resume:false)
        page = destination
        note = ""
    }
    func openQuestion() {
        navigate(to:.ask)
        // A prefilled Studio focus can leave Ask Folio without another text edit.
        if page == .ask && !target.focus.isEmpty { reviewPlan = true }
    }
    func plan(question: String) {
        home()
        guard page == .create, !active else { return }
        self.question = String(question.trimmingCharacters(in:.whitespacesAndNewlines).prefix(240))
        reviewPlan = !self.question.isEmpty
    }
    func scanShelf() {
        let photo = NSOpenPanel()
        photo.allowedContentTypes = [.image]
        photo.prompt = "Read titles"
        photo.message = "Choose a bookshelf or cover photo. Check the suggested titles before saving."
        guard photo.runModal() == .OK, let url = photo.url else { return }
        scanShelf(at:url)
    }
    func scanShelf(at url: URL) {
        guard !active, keepDraft() else { return }
        start("Reading book titles on this Mac…") { [self] in
            let found = try await Importer.shelfCandidates(url)
            try Task.checkCancellation()
            bookMatches = found
            panel = .shelfReview
        }
    }
    func saveMatches() {
        do {
            for match in bookMatches where match.include {
                try confirmBook(title:match.title,author:match.author)
            }
            panel = nil
            bookMatches = []
            openBookshelf()
        } catch {
            panel = nil
            problem = error.localizedDescription
        }
    }
    func openBookshelf() { navigate(to: .bookshelf) }
    @discardableResult
    func confirmBook(title: String, author: String) throws -> ShelfBook {
        guard var collection = shelf else { throw FolioError("The bookshelf could not be opened.") }
        let book = try collection.confirm(title:title,author:author)
        shelf = collection
        return book
    }
    func plan(book: ShelfBook?) {
        home()
        guard page == .create, !active else { return }
        selectedBook = book
    }
    func openEpisodes() { navigate(to: .library) }
    func home() { navigate(to: .create) }
    func expandPlayer() {
        guard docked, current != nil, !active else { return }
        docked = false
        page = .play
    }
    func closePlayer() {
        endExplanation(resume:false)
        deck.stop()
        docked = false
        isExcerpt = false
    }
    func retain(_ ep:Episode)throws{
        try ep.save()
        updateEdition(ep)
    }
    private func updateEdition(_ ep: Episode) {
        if let i=library.firstIndex(where:{$0.id==ep.id}){library[i]=ep}else{library.insert(ep,at:0)}
        current=ep
    }
    func pick(_ ep:Episode,auto:Bool=false){
        if docked, ep.id == current?.id, !auto {
            expandPlayer()
            return
        }
        closePlayer()
        previousTake = nil
        loadingScript = true
        prior=ep.previous();current=ep;script=ep.draft;section=0;note=""
        loadingScript = false
        guard ep.finished,let file=ep.file else{editScript(chapter:0);return}
        do {
            try deck.load(file,title:ep.draft.title,position:auto && ep.sample ? 0:ep.position,now:true)
            deck.onSave={ [weak self] t in
                guard let self,var active=self.current,active.id==ep.id,!self.isExcerpt else{return}
                active.position = t >= self.deck.duration - 0.3 ? 0 : t
                if active.position > 0 { self.defaults.set(active.id.uuidString, forKey: "lastPlayed") }
                self.defaults.set(active.position,forKey:"pos."+active.id.uuidString)
                self.current=active
                if let idx=self.library.firstIndex(where:{$0.id==ep.id}){self.library[idx].position=active.position}
            }
            if defaults.object(forKey:"pos."+ep.id.uuidString) != nil && !auto {let t=defaults.double(forKey:"pos."+ep.id.uuidString);deck.seek(t>=deck.duration-0.3 ? 0:t)}
            page = .play
            if !ep.sample && showFirstEpisodeGuide { skipFirstEpisodeGuide() }
            if auto {deck.play()}
        }catch{page = .script;problem="The master couldn’t open. Your script and audio export are still available. "+error.localizedDescription}
    }
    func start(_ label:String,operation:@escaping @MainActor ()async throws->Void){
        guard !active else{return}
        let token=UUID();runner=token;loading=label;progress=nil;note=""
        task=Task{
            defer{if runner==token{loading="";progress=nil;task=nil;runner=nil}}
            do{try await operation()}catch is CancellationError{note="Stopped. Completed sections are saved."}
            catch{if !Task.isCancelled{problem=error.localizedDescription}}
        }
    }
    func stop(){task?.cancel();loading="Stopping after the current step…"}
    func reports()->@Sendable(String)->Void{
        let token=runner
        return { [weak self] text in Task{@MainActor in if let self,self.runner==token,self.task?.isCancelled != true{self.loading=text}}}
    }
    private func saveReview() {
        guard var saved = brief, saved.reviewing else { return }
        do { try saved.requireCurrent() }
        catch { problem = error.localizedDescription; return }
        saved.pieces = pieces
        saved.removedGaps = removedGaps
        saved.revision = UUID()
        brief = saved
        do { try saved.save() }
        catch { problem = "Could not save your source edits. " + error.localizedDescription }
    }

    private func updateInputs(_ next: [InputItem], from prior: CreationBrief) throws {
        if let brief { try brief.requireCurrent() }
        else if try CreationBrief.load() != nil {
            throw FolioError("The saved project changed. Reopen it before restoring your sources.")
        }
        var saved = prior
        if next.isEmpty {
            try FileManager.default.removeItem(at:CreationBrief.file)
        } else {
            // Undo changes the file list. Keep subsequent review work on
            // surviving captures, including a capture with no passages left.
            if let current = brief, current.id == prior.id, current.revision != prior.revision,
               current.reviewing {
                saved = current
                let restoring = prior.completed.subtracting(current.completed)
                saved.importedIDs = current.completed.union(restoring)
                saved.pieces += prior.pieces.filter { $0.captureID.map(restoring.contains) == true }
                saved.removedGaps += prior.removedGaps.filter { $0.captureID.map(restoring.contains) == true }
            }
            saved.reviseInputs(next)
            try saved.save()
        }
        // Publish both lists from the same checkpoint without another autosave.
        brief = nil
        priorPieces = nil
        removedGaps = next.isEmpty ? [] : saved.removedGaps
        pieces = next.isEmpty ? [] : saved.pieces
        if !next.isEmpty { brief = saved }
    }

    private func beginImport() throws {
        // Returning from Sources can change direction without changing evidence.
        // Keep the original voice snapshot so a provider change still forces review.
        if let prior = brief, prior.items != items { try updateInputs(items, from:prior) }
        let prior = brief
        var saved = CreationBrief(items:items, options:target, book:selectedBook, jacket:jacket,
                                  review:requiresScriptReview || prior?.review == true,
                                  voices:prior?.voices ?? RenderSettings(solo:target.solo))
        if let prior {
            try prior.requireCurrent()
            saved.id = prior.id
            saved.imported = prior.imported
            saved.importedIDs = prior.importedIDs
            saved.reviewing = prior.reviewing
            saved.returnToReview = prior.returnToReview
            saved.pieces = prior.pieces
            saved.removedGaps = prior.removedGaps
        }
        try saved.save()
        brief = saved
        if prior != nil {
            if !saved.reviewing { priorPieces = nil }
            return
        }
        pieces = []
        removedGaps = []
        priorPieces = nil
    }

    func create(){
        guard !active else { return }
        if items.isEmpty{browse();return}
        closePlayer()
        do { try beginImport() }
        catch { problem = error.localizedDescription; return }
        guard var saved = brief else { return }
        if saved.reviewing { page = .sources; return }
        let batch = saved.items
        start("Reading your material…"){[self] in
            pieces = saved.pieces
            var seen = Set(pieces.map(\.text))
            var nextOrder = ((pieces + removedGaps).compactMap(\.sourceOrder).max() ?? -1) + 1
            var completed = saved.completed
            let inserted = batch.prefix(completed.count).contains { !completed.contains($0.id) }
            for item in batch where !completed.contains(item.id) {
                try Task.checkCancellation();progress=Double(completed.count)/Double(batch.count)
                let found:[SourcePiece]
                if let bytes = item.clipboardPhoto {
                    do { found = try await Importer.readClipboardPhoto(bytes, label:item.label) }
                    catch is CancellationError { throw CancellationError() }
                    catch { found = [SourcePiece(label:item.label,text:"",warning:error.localizedDescription)] }
                }else if let url=item.url{
                    do{found=try await Importer.read(url,progress:reports())}
                    catch is CancellationError{throw CancellationError()}
                    catch{found=[SourcePiece(label:item.label,text:"",warning:error.localizedDescription)]}
                }else{found=[SourcePiece(label:item.label,text:item.body ?? "")]}
                try Task.checkCancellation()
                for var part in found{
                    part.captureID = item.id
                    part.sourceOrder = nextOrder
                    nextOrder += 1
                    if !part.text.isEmpty && !seen.insert(part.text).inserted{part.warning="This text matches another passage. Review or remove the duplicate."}
                    pieces.append(part)
                }
                saved.pieces = pieces
                completed.insert(item.id)
                saved.importedIDs = completed
                saved.imported = completed.count
                if inserted {
                    saved.orderByCapture()
                    pieces = saved.pieces
                    removedGaps = saved.removedGaps
                }
                try saved.saveImportProgress()
                brief = saved
            }
            try Task.checkCancellation()
            distinguishSourceLabels()
            if pieces.count>1 {
                var previousScan:Int?
                for i in pieces.indices {
                    guard let page=pieces[i].scanNumber else {continue}
                    if let last=previousScan, page<=last {
                        pieces[i].warning += " Page "+String(page)+" follows page "+String(last)+". Check the order before writing."
                    }
                    previousScan=page
                }
            }
            saved.reviewing = true
            saved.pieces = pieces
            saved.removedGaps = removedGaps
            try saved.saveImportProgress()
            brief = saved
            progress=nil;page = .sources
            if saved.returnToReview != true && !pieces.isEmpty && !pieces.contains(where:{!$0.warning.isEmpty || $0.isGap}){try await makeScript()}
        }
    }
    // Qualify collisions before review so the same names reach the writer,
    // approval prompt and exports. Prefixes preserve printed page suffixes.
    private func distinguishSourceLabels() {
        var all = pieces + removedGaps
        let groups = Dictionary(grouping:all.indices, by:{ all[$0].label })
        var used = Set(groups.keys)
        for index in all.indices where (groups[all[index].label]?.count ?? 0) > 1 {
            var number = (all[index].sourceOrder ?? index) + 1
            var label = "Item \(number) · " + all[index].label
            while !used.insert(label).inserted {
                number += 1
                label = "Item \(number) · " + all[index].label
            }
            all[index].label = label
        }
        removedGaps = Array(all.dropFirst(pieces.count))
        pieces = Array(all.prefix(pieces.count))
    }

    func replaceSource(_ index:Int){
        let open=NSOpenPanel()
        guard open.runModal() == .OK,let url=open.url else{return}
        replaceSource(index, with: url)
    }

    func replaceSource(_ index: Int, with url: URL) {
        start("Reading replacement…"){[self] in
            var new = try await Importer.read(url, progress: reports())
            guard !new.isEmpty else { throw FolioError("No replacement material found.") }
            rememberSources()
            let original = pieces[index]
            for i in new.indices {
                new[i].captureID = original.captureID
                new[i].pdfLocation = new.count == 1 ? original.pdfLocation : nil
            }
            new[0].passageID = original.passageID
            new[0].sourceOrder = original.sourceOrder
            new[0].label = original.label
            pieces.replaceSubrange(index...index, with: new)
            distinguishSourceLabels()
        }
    }
    func write(revision: UUID?) {
        guard page == .sources, let revision, revision == reviewRevision else { return }
        start("Planning the lesson…") { [self] in
            guard revision == reviewRevision else { return }
            try await makeScript()
        }
    }
    func makeScript(confirmOmission: (([String]) -> Bool)? = nil) async throws {
        let revision = reviewRevision
        func verifyReview() throws {
            guard let revision else { return }
            guard revision == reviewRevision, case .pending(let saved)? = try CreationBrief.load(),
                  saved.revision == revision else { throw FolioError("The sources changed. Review them again.") }
        }
        try verifyReview()
        let valid = pieces.filter { !$0.isGap }
        guard !valid.isEmpty else{throw FolioError("No readable source yet. Replace a page or paste text.")}
        var seen = Set(valid.compactMap(\.passageID))
        let gaps = (removedGaps + pieces.filter(\.isGap)).filter { piece in
            guard let id = piece.passageID else { return true }
            return seen.insert(id).inserted
        }.sorted { ($0.sourceOrder ?? Int.max) < ($1.sourceOrder ?? Int.max) }
        let missing = gaps.map(\.label)
        if !missing.isEmpty {
            let proceed = confirmOmission?(missing) ?? check(
                "Skip \(missing.count) source item(s)?",
                missing.joined(separator: "\n") + "\n\nSkipped items will appear in Sources, the transcript and the listening guide.",
                "Use readable material", negative:"Review")
            guard proceed else { return }
        }
        try verifyReview()
        // Source review preserves imported evidence. Writing uses the
        // listener's latest preferences, including changes made at review.
        let options = target
        loading="Planning the lesson…"
        var draft=try await writeDraft(valid,options,reports())
        try Task.checkCancellation()
        try verifyReview()
        options.episodePlan?.apply(to:&draft, question:options.focus, solo:options.solo)
        if !jacket.customTitle.isEmpty { draft.title = jacket.customTitle }
        var ep = Episode(pieces: valid, options: options, draft: draft)
        if let brief { ep.id = brief.id }
        ep.bookID = selectedBook?.id
        ep.gaps = gaps.isEmpty ? nil : gaps
        ep.omissions = missing.isEmpty ? nil : missing
        ep.jacketID = jacket.key
        try retain(ep)
        if brief != nil { try CreationBrief.Checkpoint.script(ep.id).save() }
        let shouldReview = brief?.review == true || requiresScriptReview ||
            (brief.map { $0.voices != RenderSettings(solo:options.solo) } ?? false)
        brief = nil
        defaultsAtResume = nil
        selectedBook = nil
        episodePlan = EpisodePlan()
        question = ""
        flexible = false
        previousTake = nil
        items=[];priorItems=nil;removedGaps=[];priorPieces=nil;prior=nil;script=draft;section=0;page = .script
        if !shouldReview && draft.notice.isEmpty{try await produce(ep,preview:false)}
    }
    func sample(){
        guard keepDraft() else{return}
        if let e=library.first(where:{$0.sample && $0.finished}){pick(e,auto:true);return}
        closePlayer()
        let ep=library.first(where:{$0.sample}) ?? Episode.demo
        previousTake = nil
        current=ep;script=ep.draft;page = .script;prior=nil;section=0
        start("Preparing the free sample…"){[self] in
            try retain(ep)
            let urls=(0..<3).compactMap{Bundle.main.url(forResource:"demo-\($0)",withExtension:"mp3")}
            if urls.count==3{
                let blocks=urls.enumerated().map{Block(section:$0.offset,lines:[],file:$0.element,estimate:0)}
                var sample=try await Producer.master(ep,blocks:blocks,config:RenderSettings(sample:true));sample.voiceNote="Folio Originals"
                try retain(sample);pick(sample,auto:true)
            }else{try await produce(ep,preview:false)}
        }
    }
    private func saveRevision(of episode: Episode, draft: Draft) throws -> Episode {
        let revision = try episode.revision(draft)
        do {
            try retain(revision)
        } catch {
            try? FileManager.default.removeItem(at:revision.dir)
            throw error
        }
        prior = episode
        return revision
    }
    private func requireIdleEdition(_ ep: Episode) throws {
        guard !Self.recording.contains(ep.episodeID) else {
            throw FolioError("This episode is already recording. Wait for it to finish.")
        }
    }
    // Write from the latest manifest so a preview in another window cannot
    // lose its billing history when the script and recording are unchanged.
    private func editableEdition(_ ep: Episode) throws -> Episode {
        try requireIdleEdition(ep)
        var saved = try ep.requireSavedPlan()
        saved.position = ep.position
        return saved
    }
    func applyEdits()throws->Episode{
        guard let selected = current else{throw FolioError("Open a script first.")}
        var ep = try editableEdition(selected)
        guard !script.sections.isEmpty,script.sections.allSatisfy({$0.lines.contains{!$0.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}})else{throw FolioError("Add text to each chapter first.")}
        let base = ep
        if ep.finished && ep.draft != script {
            ep = try saveRevision(of:ep,draft:script)
        } else if ep.draft != script {
            if prior?.finished != true {
                try ep.preserve()
                prior = ep
            }
            ep.draft = script
            try retain(ep)
        } else if !ep.finished {
            try retain(ep)
        }
        // Remove recovery information only after the new manifest is committed.
        try base.autosave(base.draft)
        previousTake = nil
        return ep
    }
    func render(preview:Bool=false){
        deck.stop();isExcerpt=false
        start("Preparing your script…"){[self] in
            let ep=try applyEdits()
            try await produce(ep,preview:preview)
        }
    }
    // Hold through the last await, including calls from another Studio window.
    private static var recording = Set<UUID>()
    func produce(_ source:Episode,preview:Bool)async throws{
        var ep = source
        guard Self.recording.insert(ep.episodeID).inserted else {
            throw FolioError("This episode is already recording. Wait for it to finish.")
        }
        defer { Self.recording.remove(source.episodeID) }
        for (index, chapter) in ep.draft.sections.enumerated() {
            let lines = ClaimReview.review(chapter, in:ep.pieces)
            for (exchange, checks) in lines.enumerated() {
                guard let claim = checks.first(where: \.blocksRecording) else { continue }
                section = index
                let action = claim.kind == .filler ? "Remove filler" : "Check or remove the unsupported claim"
                throw FolioError("Chapter \(index+1) · Exchange \(exchange+1). “\(claim.statement.prefix(180))” \(action) before recording.")
            }
        }
        let cfg=RenderSettings(sample:ep.sample,solo:ep.options.solo)
        var blocks=Producer.plan(ep,cfg)
        guard !blocks.isEmpty else{throw FolioError("Your script has no spoken lines.")}
        if !preview && Producer.matchesSavedMix(ep,blocks:blocks,config:cfg) {
            try Task.checkCancellation()
            pick(ep)
            return
        }
        if preview{blocks=Array(blocks.prefix(1))}
        func offerCut(_ duration:Double,_ title:String,_ detail:String) throws {
            page = .script
            note = detail + " Edit the script before recording again."
            guard let cut = Producer.shorterDraft(ep.draft, protecting:[ep.options.focus]) else { throw FolioError(note) }
            let proposal = detail + " Remove " + cut.removal + " and keep the ending at the same pace? Review the draft before recording again."
            guard acceptLength?(duration) ?? check(title,proposal,"Save shorter draft",negative:"Keep script") else { return }
            // A cut ends this recording attempt. Save it through the normal
            // edit path without releasing the lock across an await.
            Self.recording.remove(ep.episodeID)
            script = cut.draft
            section = 0
            _ = try applyEdits()
            note = "Shorter draft saved. Review it, then record to check the complete mix."
        }
        func settled() throws -> Bool {
            guard !preview,blocks.contains(where:{ !$0.cached }),
                  let expected=Producer.overrun(ep,blocks,cfg) else{return true}
            let warning=Producer.lengthWarning(expected,ep,blocks)
            try offerCut(expected,warning.title,warning.detail)
            return false
        }
        guard try settled() else{return}
        let review = Producer.review(blocks)
        let pending = review.pending
        // Segment filenames identify the approved voice, model and text across editions.
        var approved = Set(pending.map { $0.file.lastPathComponent })
        let total = review.credits
        var updated = ep
        var ledger = Episode.Ledger()
        if cfg.paid && total>0 {
            ledger = try ep.billingHistory()
            updated.spent = ledger.spent
            updated.requests = ledger.attempts
            let previous = Set(ledger.attempts.values.map(\.segment))
            let uncertain = ledger.uncertain || pending.contains { $0.uncertain || previous.contains($0.file.lastPathComponent) }
            guard hasVoiceKey(),!cfg.a.isEmpty,ep.options.solo || (!cfg.b.isEmpty && cfg.b != cfg.a) else{throw FolioError("Open Voices, connect your key and choose a different voice for each host.")}
            guard cfg.cap <= 0 || (updated.spent >= 0 && updated.spent <= cfg.cap - total) else {
                throw FolioError("This recording needs about \(total) more credits. The episode has already requested about \(updated.spent) of \(cfg.cap). Change the allowance in Voice settings or choose Mac voices.")
            }
            let previews = try pending.map {
                try Eleven.speechPreview($0.lines,voiceA:cfg.a,voiceB:cfg.b,solo:ep.options.solo)
            }
            guard confirmTransmission?(previews) ?? inspectTransmission(previews,review:review) else { return }
            if ep.repairedPassageID != nil || uncertain || updated.spent > 0 || cfg.cap<=0 || !ep.draft.notice.isEmpty {
                let context=uncertain ? "A previous request may have been billed. Check your ElevenLabs history before retrying. A retry could charge you twice.\n\n" : ""
                let text=context+"Approve recording with \(cfg.name)? This step is estimated at \(total) credits. This project has already requested about \(updated.spent) credits. Your account determines the final cost. A key quota at ElevenLabs sets a firm limit."
                guard confirmCredits?(total) ?? check(uncertain ? "Review a previous request" : "About \(total) credits",text,uncertain ? "I checked · Retry":"Generate audio",negative:"Keep script")else{return}
            }
        }
        let room=(try? ep.dir.resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity) ?? Int.max
        let desired=min(8_000_000_000,max(35_000_000,(preview ? 60 : max(ep.options.seconds,ep.words/2))*210_000))
        if room<desired{throw FolioError("Folio needs about \(desired/1_000_000) MB free to mix this cut safely. Your script is saved.")}
        // A matching mix or a declined recording must leave the listener on the saved edition.
        if !preview && ep.finished {
            try Task.checkCancellation()
            try ep.requireSavedPlan()
            ep = try saveRevision(of:updated,draft:ep.draft)
            updated = ep
            blocks = Producer.plan(ep,cfg)
        }
        for (idx,block) in blocks.enumerated(){
            try Task.checkCancellation()
            loading="Recording part \(idx+1) of \(blocks.count)";progress=Double(idx)/Double(blocks.count+1)
            if !block.cached{
                if cfg.paid{
                    guard try settled() else{return}
                    try Task.checkCancellation()
                    guard current?.id == ep.id, current?.draft == ep.draft, script == ep.draft,
                          cfg == RenderSettings(sample:ep.sample,solo:ep.options.solo), hasVoiceKey() else {
                        throw FolioError("Your script or voice settings changed. Review the new estimate before recording.")
                    }
                    guard approved.remove(block.file.lastPathComponent) != nil else{throw FolioError("A previously cached part changed. Review the refreshed estimate before resuming.")}
                    try ep.requireSavedPlan()
                    // Persist before crossing the provider boundary, including a
                    // cancellation or crash before the first response is saved.
                    try block.markPending()
                    let segment = block.file.lastPathComponent
                    ledger.attempts[UUID()] = Episode.Request(segment:segment,credits:block.estimate)
                    ledger.uncertain = true
                    updated.requests = ledger.attempts
                    updated.outstanding = segment
                    updated.spent = ledger.spent
                    try retain(updated)
                    try ep.saveLedger(ledger)
                }
                try await recordBlock(block,cfg,ep.options.solo)
                if cfg.paid && block.cached {
                    try ep.requireSavedPlan()
                    updated.outstanding = nil
                    try retain(updated)
                    ledger.uncertain = false
                    try ep.saveLedger(ledger)
                }
            }
        }
        try Task.checkCancellation()
        if preview{
            try deck.load(blocks[0].recording,title:"Opening preview");isExcerpt=true;deck.play();note="Opening cached for the final episode.";return
        }
        loading="Checking the final mix…";progress=nil
        do {
            updated=try await Producer.master(updated,blocks:blocks,config:cfg)
        } catch let overrun as MixOverrun {
            try Task.checkCancellation()
            try offerCut(overrun.seconds,"This mix exceeds your limit",overrun.localizedDescription)
            return
        }
        do {
            try Task.checkCancellation()
            try ep.requireSavedPlan()
        } catch {
            if let candidate = updated.file, candidate != ep.file { try? FileManager.default.removeItem(at:candidate) }
            throw error
        }
        try retain(updated)
        defaults.removeObject(forKey:"pos."+ep.id.uuidString)
        let before=prior;pick(updated,auto:true);prior=before
    }
    func removeChapter() {
        guard !active, script.sections.count > 1, script.sections.indices.contains(section) else { return }
        if isExcerpt { closePlayer() }
        previousTake = nil
        var next = script
        next.removeChapter(at:section)
        section = min(section, next.sections.count - 1)
        script = next
        note = "Chapter removed. Undo restores the saved script."
    }
    func undoScript(){
        if let take = previousTake, script.sections.indices.contains(take.index) {
            previousTake = nil
            script.sections[take.index] = take.chapter
            section = take.index
            note = ""
            return
        }
        if let current, script != current.draft {
            script = current.draft
            section = 0
            note = ""
            return
        }
        guard let old=prior else{if let ep=current{script=ep.draft};return}
        if old.id != current?.id {
            guard let saved = library.first(where: { $0.id == old.id }) else { return }
            closePlayer()
            loadingScript = true
            current = saved
            script = saved.draft
            loadingScript = false
            prior = saved.previous()
            section = 0
            return
        }
        guard let selected = current else { return }
        do {
            let other = try editableEdition(selected)
            var prev = old
            prev.spent = max(old.spent, other.spent)
            prev.requests = other.requests ?? prev.requests
            prev.outstanding = other.outstanding
            try other.preserve()
            try retain(prev)
            script = prev.draft
            section = 0
            prior = other
        } catch { problem = error.localizedDescription }
    }
    func regenerate(){
        guard let e=current,script.sections.indices.contains(section)else{return}
        let index = section
        let s=script.sections[index]
        start("Writing a new take…"){[self] in
            var opt=e.options
            let chosen=s.references(in:e.pieces)
            opt.seconds=max(15,Int(Double(s.lines.reduce(0){$0+$1.text.split(separator:" ").count})*60/RenderSettings(solo:opt.solo).pace))
            opt.focus=opt.focus+" Revisit this idea with a fresh example: "+s.title
            let d=try await Writer.draft(sources:chosen.isEmpty ? e.pieces:chosen,options:opt,after:e.follows?.heard ?? [],progress:reports())
            try Task.checkCancellation()
            guard let first = d.sections.first, current?.id == e.id,
                  script.sections.indices.contains(index), script.sections[index] == s else { return }
            let take = SectionDraft(title:first.title,lines:d.sections.flatMap(\.lines),source:s.source,passageIDs:s.passageIDs)
            guard take != s else { note = "This take matches the current chapter."; return }
            previousTake = (index, s)
            script.sections[index] = take
            note="New take ready. Use Undo to compare with the previous version."
        }
    }
    func repairGap(_ passageID: UUID, text: String) {
        let correction = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !active, !correction.isEmpty, let e = current,
              page != .script || e.draft == script,
              var gaps = e.gaps, let index = gaps.firstIndex(where: { $0.passageID == passageID }),
              gaps[index].isGap, !e.pieces.contains(where: { $0.passageID == passageID }) else { return }
        var repaired = gaps.remove(at:index)
        repaired.text = correction
        repaired.warning = ""
        // Insert the recovered page without re-sorting the listener's other sources.
        var sources = e.pieces
        let order = repaired.sourceOrder ?? Int.max
        let insertion = sources.firstIndex { ($0.sourceOrder ?? Int.max) > order } ?? sources.endIndex
        sources.insert(repaired, at:insertion)
        deck.pause()
        start("Writing with the repaired source…") { [self] in
            var draft = try await Writer.draft(sources:sources, options:e.options,
                                               after:e.follows?.heard ?? [], progress:reports())
            try Task.checkCancellation()
            guard current?.id == e.id else { return }
            e.options.episodePlan?.apply(to:&draft, question:e.options.focus, solo:e.options.solo)
            var copy = Episode(pieces:sources, options:e.options, draft:draft)
            copy.originalID = e.episodeID
            copy.bookID = e.bookID
            copy.jacketID = e.key
            copy.follows = e.follows
            copy.gaps = gaps.isEmpty ? nil : gaps
            copy.omissions = copy.gaps?.map(\.label)
            copy.repairedPassageID = passageID
            try retain(copy)
            pick(copy)
            note = "Saved a new draft with \(repaired.label). Review before recording."
        }
    }

    func recut(_ seconds:Int){
        guard let e=current else{return};deck.pause()
        start("Creating another cut…"){[self] in
            var o=e.options;o.seconds=seconds
            o.flexible = false // A new edition needs its own approval, even at the same length.
            var data=try await Writer.draft(sources:e.pieces,options:o,after:e.follows?.heard ?? [],progress:reports())
            o.episodePlan?.apply(to:&data, question:o.focus, solo:o.solo)
            var copy=Episode(pieces:e.pieces,options:o,draft:data)
            copy.originalID = e.episodeID
            copy.bookID = e.bookID
            copy.repairedPassageID = e.repairedPassageID
            copy.gaps = e.gaps
            copy.omissions = e.omissions
            copy.jacketID = e.jacketID
            copy.follows = e.follows
            try retain(copy);pick(copy)
        }
    }
    /// Write the next part from material the listener hasn’t heard. Recording waits for a review.
    func deepen(_ minutes:Int){
        guard let e=current,e.finished,!e.sample else{return};deck.pause()
        start("Finding what you haven’t heard…"){[self] in
            var o=e.options;o.seconds=minutes*60
            o.flexible = false // A new edition needs its own approval, even at the same length.
            let next=e.continuation
            let data=try await Writer.draft(sources:e.pieces,options:o,after:next.heard,progress:reports())
            var copy=Episode(pieces:e.pieces,options:o,draft:data)
            copy.bookID = e.bookID
            copy.repairedPassageID = e.repairedPassageID
            copy.gaps = e.gaps
            copy.omissions = e.omissions
            copy.jacketID = e.key
            copy.follows = next
            try retain(copy);pick(copy)
        }
    }
    func aboutSource(_ s:SectionDraft){
        guard let e=current else{return}
        let hits=s.references(in:e.pieces)
        originalSource=(hits.isEmpty ? e.pieces:hits).map{$0.label+"\n\n"+$0.text}.joined(separator:"\n\n————\n\n")
        if s.hasAmbiguousReference(in: e.pieces) {
            originalSource = "Ambiguous source label in this older draft. Showing all episode sources.\n\n" + originalSource
        }
        panel = .source
    }
    func explain(){
        guard aside == nil, let ep = current, let player = deck.player else { return }
        let i=ep.marks.lastIndex(where:{$0<=deck.elapsed}) ?? 0
        guard ep.draft.sections.indices.contains(i) else{return}
        var chapter=ep.draft.sections[i]
        if !ep.sample, ep.marks.indices.contains(i), chapter.lines.count>3 {
            // Estimate the last exchange from the measured chapter and spoken word counts.
            let start=ep.marks[i]
            let end=i+1<ep.marks.count ? ep.marks[i+1]:deck.duration
            let fraction=max(0,min(1,(deck.elapsed-start)/max(1,end-start)))
            let lengths=chapter.lines.map{max(1,$0.text.split(whereSeparator:{$0.isWhitespace}).count)}
            let heard=Int(fraction*Double(lengths.reduce(0,+)))
            var cursor=0,turn=0
            for (n,size) in lengths.enumerated() {turn=n;cursor+=size;if cursor>heard{break}}
            let range=max(0,turn-2)...min(lengths.count-1,max(1,turn))
            chapter.lines=Array(chapter.lines[range])
        }
        let idea=chapter
        let hash=SHA256.hash(data:Data(chapter.lines.map(\.text).joined(separator:"\n").utf8)).map{String(format:"%02x",$0)}.joined()
        let playing = deck.playing
        deck.pause()
        let id = UUID()
        aside = (id, ep.id, player, deck.elapsed, playing)
        panel = .explanation
        explanation = ""
        asideTask=Task{[weak self] in
            guard let self else{return}
            var answer=ep.answers[hash] ?? ""
            if answer.isEmpty{
                if ep.sample && ep.draft==Episode.demo.draft {answer=["Imagine five backpacks. Four weigh one pound each and one weighs twenty-one pounds. Redistribute the twenty-five pounds equally and each person carries five. That’s the mean. But it hardly describes what most people carried.","Imagine five runners finishing in ten, eleven, twelve, thirteen and sixty minutes. The middle runner finishes in twelve. Let the last runner take an extra hour. The runner in third place still finished in twelve. That is why a single extreme time need not move the median.","A delivery van carries four one-pound packages and a twenty-one-pound parcel. The median package weighs a pound. But you would underestimate the load by twenty pounds if you used that to plan the trip. The mean is five, which gives you the full twenty-five pounds when multiplied by five."][min(2,i)]}
                else {
                    do {
                        answer = try await self.writeExplanation(idea, ep.pieces, ep.options)
                    } catch {
                        guard !Task.isCancelled, self.aside?.id == id else { return }
                        self.panel = nil
                        self.problem = "This explanation couldn’t be prepared. " + error.localizedDescription
                        return
                    }
                }
            }
            guard !Task.isCancelled, self.aside?.id == id else { return }
            guard let selected = self.current, selected.id == ep.id, self.deck.player === player,
                  selected.draft == ep.draft, selected.filename == ep.filename else {
                self.panel = nil
                return
            }
            do {
                // Another window may have updated credits, playback or cached answers while writing.
                try self.requireIdleEdition(ep)
                let cached = try ep.cacheExplanation(answer, for:hash)
                var saved = cached.episode
                saved.position = selected.position
                self.updateEdition(saved)
                self.explanation = cached.answer
            } catch {
                self.panel = nil
                self.problem = "This explanation couldn’t be saved. " + error.localizedDescription
                return
            }
            self.speakExplanation()
        }
    }
    func speakExplanation() {
        guard let id = aside?.id else { return }
        readExplanation(explanation) { [weak self] in
            guard let self, self.aside?.id == id else { return }
            self.panel = nil
        }
    }

    private func endExplanation(resume: Bool) {
        guard let saved = aside else { return }
        aside = nil
        asideTask?.cancel()
        asideTask = nil
        asideReader.stop()
        if panel == .explanation { panel = nil }
        guard current?.id == saved.edition, deck.player === saved.player else { return }
        if deck.playing { deck.pause() }
        if deck.elapsed != saved.position { deck.seek(saved.position) }
        if resume && saved.playing { deck.resume() }
    }
    func export(_ type:String){
        guard let ep=current else{return}
        let panel = NSSavePanel()
        let ext = type == "Audio" ? (ep.file?.pathExtension ?? "mp3") : (type == "Cover" ? "png" : "md")
        let safe=String(ep.draft.title.replacingOccurrences(of:"/",with:"-").replacingOccurrences(of:":",with:"-").prefix(100))
        panel.nameFieldStringValue=safe+(type=="Audio" ? "":" - "+type)+"."+ext
        panel.allowedContentTypes=[UTType(filenameExtension:ext) ?? .data]
        guard panel.runModal() == .OK,let dest=panel.url else{return}
        if type == "Cover" || (type == "Audio" && ext.lowercased() == "mp3") {
            start(type == "Cover" ? "Printing your cover…" : "Saving your episode with cover art…") {
                try await CoverExport.write(ep, audio: type == "Audio", to: dest)
            }
            return
        }
        do{
            if type=="Audio",let file=ep.file{try Data(contentsOf:file,options:.mappedIfSafe).write(to:dest,options:.atomic)}
            else{try ep.transcript(type=="Listening guide").write(to:dest,atomically:true,encoding:.utf8)}
        }catch{problem=error.localizedDescription}
    }
    func airDrop(){guard let url=current?.file else{return}
        if let service=NSSharingService(named:.sendViaAirDrop),service.canPerform(withItems:[url]){service.perform(withItems:[url])}else{NSWorkspace.shared.activateFileViewerSelecting([url])}
    }
}
