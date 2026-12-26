import SwiftUI
import AVFoundation
import AppKit

struct SourcePage:View {
    @ObservedObject var vm:Studio
    @FSState private var index=0
    var body:some View{
        VStack(alignment:.leading,spacing:16){
            HStack{
                Text("Check your sources").folioHeading(34)
                Spacer()
                Button("Back",action:vm.home)
                if vm.pieces.count>1 && vm.pieces.allSatisfy({$0.scanNumber != nil}) {
                    Button("Order by page"){vm.rememberSources();vm.pieces.sort{($0.scanNumber ?? 0)<($1.scanNumber ?? 0)};index=0}
                }
                Button("Undo",action:vm.undoMove).disabled(vm.priorPieces==nil)
                let revision = vm.reviewRevision
                Button("Write episode") { vm.write(revision:revision) }.buttonStyle(InkButton(small:true)).disabled(!vm.pieces.contains { !$0.isGap })
            }
            Text(vm.sourceCoverage + "  Correct the text below, replace a source or skip it.").foregroundStyle(.secondary)
            if !vm.pieces.contains(where: { !$0.isGap }) {
                Text("Add readable text or replace a source before writing.").foregroundStyle(.secondary)
            }
            HStack(alignment:.top,spacing:22){
                ScrollView{
                    LazyVStack(spacing:5){
                        ForEach(vm.pieces.indices,id:\.self){i in
                            let p=vm.pieces[i]
                            Button{index=i}label:{
                                HStack{Text("\(i+1)").monospacedDigit().foregroundStyle(.secondary)
                                    VStack(alignment: .leading) {
                                        Text(p.label).lineLimit(2).truncationMode(.middle)
                                        Text(p.reviewStatus).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if !p.warning.isEmpty || p.isGap { Image(systemName:"exclamationmark.circle.fill").foregroundStyle(.orange) }
                                }.padding(10).contentShape(Rectangle()).background(i == index ? Color.blueWash : Color.clear,in:RoundedRectangle(cornerRadius:8))
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(width:235)
                if vm.pieces.indices.contains(index){
                    VStack(alignment:.leading,spacing:12){
                        HStack{
                            Button{move(-1)}label:{Image(systemName:"arrow.up")}.disabled(index<1).help("Move earlier")
                            Button{move(1)}label:{Image(systemName:"arrow.down")}.disabled(index+1>=vm.pieces.count).help("Move later")
                            Spacer()
                            Button("Replace"){vm.replaceSource(index)}
                            Button("Skip"){vm.skipSource(index);index=max(0,min(index,vm.pieces.count-1))}
                                .disabled(vm.pieces.count == 1).help("List this item as skipped in the episode.")
                            if !vm.pieces[index].isGap {
                                Button("Remove",role:.destructive){vm.removeSource(index);index=max(0,min(index,vm.pieces.count-1))}
                                    .disabled(vm.pieces.count == 1).help("Remove a duplicate from the source list.")
                            }
                        }
                        if !vm.pieces[index].warning.isEmpty{Text(vm.pieces[index].warning).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)}
                        TextEditor(text:Binding(get:{vm.pieces.indices.contains(index) ? vm.pieces[index].text:""},set:{vm.correctSource(index, text:$0)})).font(.system(size:15)).scrollContentBackground(.hidden).insetCard(12).id(index)
                    }
                }else{ContentUnavailableView("Add a source in the studio",systemImage:"doc")}
            }
        }.padding(30)
    }
    func move(_ offset:Int){vm.rememberSources();vm.pieces.swapAt(index,index+offset);index+=offset}
}
private struct RepairGap: View {
    @ObservedObject var vm: Studio
    let episode: Episode
    @FSState private var showing = false
    @FSState private var index = 0
    @FSState private var correction = ""

    var body: some View {
        let gaps = (episode.gaps ?? []).filter { $0.isGap && $0.passageID != nil }
        if !gaps.isEmpty {
            let edited = vm.page == .script && vm.script != episode.draft
            Button("Repair gap…") {
                vm.deck.pause()
                index = 0
                correction = ""
                showing = true
            }
            .disabled(edited || vm.active)
            .help(edited ? "Save your script before repairing a source." : "Write a separate draft with a skipped page.")
            .sheet(isPresented:$showing) {
                VStack(alignment:.leading, spacing:16) {
                    Text("Repair a skipped source").folioHeading(26)
                    Picker("Skipped source", selection:$index) {
                        ForEach(gaps.indices, id:\.self) { i in
                            Text("\(i + 1). \(gaps[i].label)").tag(i)
                        }
                    }.disabled(!correction.isEmpty)
                    Text("Type or paste the missing text. Folio will rewrite the script from the updated sources and keep the original. You can review the new draft before recording.")
                    TextEditor(text:$correction).font(.body).frame(height:185).insetCard(8)
                    HStack {
                        Spacer()
                        Button("Cancel") { showing = false }.keyboardShortcut(.cancelAction)
                        Button("Write new draft") {
                            guard vm.current?.id == episode.id, gaps.indices.contains(index),
                                  let id = gaps[index].passageID else { return }
                            showing = false
                            vm.repairGap(id, text:correction)
                        }.disabled(correction.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }
                }.padding(24).frame(width:460)
            }
        }
    }
}

private struct RecordingPreview: View {
    let episode: Episode
    let script: Draft
    let busy: Bool
    @FSState private var review: RecordingReview?
    @FSState private var showing = false

    private struct Input: Equatable {
        let id: UUID
        let script: Draft
        let settings: RenderSettings
        let busy: Bool
    }

    var body: some View {
        let settings = RenderSettings(sample:episode.sample, solo:episode.options.solo)
        HStack {
            if let review {
                Text(review.summary).monospacedDigit()
                Button("View parts") { showing = true }
                    .popover(isPresented:$showing) {
                        VStack(alignment:.leading,spacing:12) {
                            Text("Recording plan").font(.headline)
                            Text(settings.name + " · " + review.summary)
                            ScrollView {
                                LazyVStack(alignment:.leading,spacing:8) {
                                    ForEach(review.details.indices,id:\.self) { index in
                                        Divider()
                                        Text(review.details[index]).textSelection(.enabled)
                                    }
                                }
                            }
                        }.padding(20).frame(width:440,height:380)
                    }
            } else {
                Text("Checking saved audio…")
            }
        }.font(.callout)
        .task(id:Input(id:episode.id,script:script,settings:settings,busy:busy)) {
            review = nil
            guard !busy else { return }
            // Debounce typing and keep disk reads off the editor's main thread.
            do { try await Task.sleep(for:.milliseconds(200)) } catch { return }
            var candidate = episode
            candidate.draft = script
            let next = await Task.detached(priority:.userInitiated) { [candidate] in
                Producer.review(Producer.plan(candidate,settings))
            }.value
            if !Task.isCancelled { review = next }
        }
    }
}

struct ScriptPage:View{
    @ObservedObject var vm:Studio
    @ObservedObject var deck:Deck
    @AppStorage("useEleven") var eleven=false
    var body:some View{
        VStack(alignment:.leading,spacing:14){
            HStack{
                TextField("Episode title",text:$vm.script.title).textFieldStyle(.plain).folioTitle(30).lineLimit(1)
                Spacer()
                if let ep = vm.current { RepairGap(vm:vm, episode:ep).id(ep.id) }
                Button("Save draft"){do{_ = try vm.applyEdits();vm.note="Saved on this Mac."}catch{vm.problem=error.localizedDescription}}.keyboardShortcut("s")
                if let ep=vm.current,ep.finished{Button("Open last mix"){if vm.script==ep.draft || vm.check("Discard these unsaved edits?","The previous recording and its script will be restored.","Discard edits"){vm.script=ep.draft;vm.pick(ep)}}}
            }
            if !vm.script.notice.isEmpty{Text(vm.script.notice).font(.callout).foregroundStyle(.secondary).lineLimit(4).textSelection(.enabled)}
            Divider()
            HStack(alignment:.top,spacing:24){
                VStack(alignment:.leading,spacing:12){
                    Text("Chapters").eyebrow()
                    ScrollView{
                        VStack(alignment:.leading,spacing:5){
                            ForEach(vm.script.sections.indices,id:\.self){i in
                                Button{vm.section=i}label:{
                                    HStack(alignment:.firstTextBaseline){
                                        Text(String(format:"%02d",i+1)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                        Text(vm.script.sections[i].title).lineLimit(2).multilineTextAlignment(.leading)
                                        Spacer()
                                    }.padding(11).contentShape(Rectangle()).background(i == vm.section ? Color.blueWash : Color.clear,in:RoundedRectangle(cornerRadius:10))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    if vm.script.sections.count > 1 {
                        Button(action:vm.removeChapter) {
                            Label("Remove chapter",systemImage:"minus.circle")
                        }.buttonStyle(.plain).font(.callout).foregroundStyle(Color.captionInk)
                    }
                    if let ep=vm.current {
                        Text(ep.options.solo ? ep.options.hostA : ep.options.hostA+" & "+ep.options.hostB).font(.headline)
                        if let follows = ep.follows {
                            Text("Part \(follows.part). Skips what you heard in “\(follows.title)”.")
                                .font(.callout).fixedSize(horizontal:false,vertical:true)
                        }
                        Text(ep.options.style+" · "+stamp(Double(ep.options.seconds))+" target").font(.caption).foregroundStyle(.secondary)
                        let pace = RenderSettings(sample:ep.sample,solo:ep.options.solo).pace
                        Text("Around "+stamp(Double(vm.script.sections.flatMap(\.lines).reduce(0){$0+$1.text.split(separator:" ").count})*60/pace)+" at \(Int(pace.rounded())) words/min").font(.caption).foregroundStyle(.secondary)
                    }
                }.frame(width:211)
                if vm.script.sections.indices.contains(vm.section),let e=vm.current{
                    SceneForm(vm:vm,s:$vm.script.sections[vm.section],opt:e.options).id(vm.section)
                }
            }
            Divider()
            if !vm.note.isEmpty{Text(vm.note).font(.caption).foregroundStyle(.secondary)}
            if let episode = vm.current {
                RecordingPreview(episode:episode, script:vm.script, busy:vm.active || vm.panel != nil)
            }
            HStack(spacing:12){
                Button("Undo"){vm.undoScript()}.disabled(!vm.canUndoScript)
                Button("New take",action:vm.regenerate).help("Rewrite this chapter using its source")
                Button("Preview opening"){vm.render(preview:true)}
                if vm.isExcerpt{Button{deck.toggle()}label:{Image(systemName:deck.playing ? "pause.fill":"play.fill")}}
                Spacer()
                Button{vm.render()}label:{Label(eleven && vm.current?.sample==false ? "Record with ElevenLabs":"Record on Mac",systemImage:"waveform")}.buttonStyle(InkButton(small:true))
            }
        }.padding(28)
    }
}
private struct StatementEvidence: View {
    let claim: ClaimReview
    @Binding var line: SpokenLine

    private func sourceName(_ piece: SourcePiece) -> String {
        guard let id = piece.passageID else { return piece.label }
        return piece.label + " · " + String(id.uuidString.prefix(8))
    }

    private func confirm(_ decision: SpokenLine.Review) {
        line.reviews = (line.reviews ?? []).filter { $0.statement != decision.statement } + [decision]
    }

    var body: some View {
        DisclosureGroup {
            VStack(alignment:.leading,spacing:6) {
                if let piece = claim.support {
                    Text(sourceName(piece)).bold()
                    Text(claim.excerpt ?? claim.statement).textSelection(.enabled)
                    if claim.excerpt != nil {
                        Button("Withdraw confirmation") {
                            line.reviews?.removeAll { $0.statement == claim.statement }
                        }
                    }
                } else if claim.kind == .filler {
                    Text("Remove this stock response before recording.")
                } else if claim.kind == .unsupported {
                    Text("Edit or remove this statement before recording. Only confirm a passage if it supports the entire statement.")
                    ForEach(claim.candidates.indices,id:\.self) { index in
                        let match = claim.candidates[index]
                        Text(sourceName(match.piece)).bold()
                        Text(match.excerpt).textSelection(.enabled)
                        if match.isQuestion {
                            Button("Confirm question as commentary") { confirm(match.approval(.commentary)) }
                                .help("Only confirm if the passage supports the premise of the question.")
                        } else {
                            HStack {
                                Button("Confirm paraphrase") { confirm(match.approval(.paraphrase)) }
                                Button("Confirm interpretation") { confirm(match.approval(.interpretation)) }
                            }
                        }
                    }
                } else {
                    Text("Opening question or guided reading prompt")
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
        } label: {
            Text(claim.kind.rawValue + " · " + claim.statement)
                .lineLimit(1).foregroundColor(claim.blocksRecording ? .orange : .secondary)
        }.font(.caption)
    }
}

struct SceneForm:View{
    @ObservedObject var vm:Studio
    @Binding var s:SectionDraft
    let opt:WriteOptions
    var body:some View{
        let checks = ClaimReview.review(s, in:vm.current?.pieces ?? [])
        VStack(spacing:10){
            TextField("Chapter title",text:$s.title).textFieldStyle(.plain).font(.system(size:19,weight:.semibold,design:.serif))
            Button{vm.aboutSource(s)}label:{HStack{Image(systemName:"text.book.closed");Text(s.source).lineLimit(1).truncationMode(.middle);Spacer();Image(systemName:"arrow.up.right")}}.buttonStyle(.plain).foregroundStyle(.secondary)
            ScrollView{
                VStack(spacing:9){
                    ForEach(s.lines.indices,id:\.self){i in
                        HStack(alignment:.top,spacing:10){
                            if !opt.solo{
                                Picker("Host",selection:$s.lines[i].host){Text(opt.hostA).tag(0);Text(opt.hostB).tag(1)}.labelsHidden().frame(width:92).controlSize(.small)
                            }
                            VStack(alignment:.leading,spacing:6) {
                                if checks[i].contains(where: \.blocksRecording) {
                                    Text("Exchange \(i+1) needs review").font(.caption.bold()).foregroundStyle(.orange)
                                }
                                TextField("Spoken dialogue",text:$s.lines[i].text,axis:.vertical).textFieldStyle(.plain).font(.system(size:15)).lineLimit(1...).fixedSize(horizontal:false,vertical:true)
                                ForEach(checks[i].indices,id:\.self) { row in
                                    StatementEvidence(claim:checks[i][row],line:$s.lines[i])
                                }
                                if let revision = ClaimReview.revision(checks[i]) {
                                    if revision.isEmpty {
                                        Button("Remove filler") { s.lines.remove(at:i) }.disabled(s.lines.count == 1)
                                    } else {
                                        Text(revision).font(.callout).textSelection(.enabled)
                                        Button("Use revision") { s.lines[i].text = revision }
                                    }
                                }
                            }
                            Menu{
                                Button("Insert line below"){s.lines.insert(.init(host:opt.solo ? 0:1-s.lines[i].host,text:""),at:i+1)}
                                Button("Remove line",role:.destructive){s.lines.remove(at:i)}.disabled(s.lines.count==1)
                            }label:{Image(systemName:"ellipsis")}.fixedSize().menuStyle(.borderlessButton).accessibilityLabel("Line actions")
                        }.insetCard(11)
                    }
                    Button("Add line"){s.lines.append(.init(host:opt.solo ? 0:1-(s.lines.last?.host ?? 1),text:""))}
                }.padding(.horizontal,3)
            }
        }
    }
}

enum ReaderTab: String, CaseIterable {
    case transcript = "Transcript"
    case chapters = "Chapters"
    case sources = "Sources"
    case guide = "Guide"
}

struct PlayerPage: View {
    @ObservedObject var vm: Studio
    @ObservedObject var deck: Deck
    @AppStorage("readerOpen") private var expanded = true
    @AppStorage("readerTab") private var tab = ReaderTab.transcript
    @AppStorage("readerPlayerShare") private var share = 0.46
    @FSState private var dragging: CGFloat?
    @FSState private var hovering = false
    @FSState private var showTiming = false
    @FSState private var browsing: Int?
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        if let ep = vm.current {
            let current = ReaderIndex.chapter(at: deck.elapsed, marks: ep.marks, count: ep.draft.sections.count)
            GeometryReader { geo in
                if expanded {
                    let usable = geo.size.width - 18
                    let bounds: ClosedRange<CGFloat> = 350...max(350, usable - 368)
                    let width = min(bounds.upperBound, max(bounds.lowerBound, dragging ?? usable * share))
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            controls(ep, current: current, height: geo.size.height, width: width)
                        }
                        .frame(width: width, height: geo.size.height)
                        divider(usable, bounds: bounds, width: width)
                        ReaderPane(episode: ep, current: current, deck: deck, tab: $tab, browsing: $browsing,
                                   close: { toggleReader() })
                            .frame(width: usable - width)
                            .background(Color.panelInk)
                    }
                    .coordinateSpace(name: "folio.player")
                } else {
                    closed(ep, current: current, size: geo.size)
                }
            }
            .frame(maxWidth: 1450)
            .onChange(of: ep.id) { browsing = nil }
        }
    }

    private func toggleReader(_ target: ReaderTab? = nil) {
        browsing = nil
        if let target { tab = target }
        withAnimation(reducedMotion ? nil : .easeInOut(duration: 0.20)) { expanded.toggle() }
    }

    private func divider(_ usable: CGFloat, bounds: ClosedRange<CGFloat>, width: CGFloat) -> some View {
        let active = hovering || dragging != nil
        return ZStack {
            Rectangle().fill(Color.border).frame(width: 1)
            Capsule().fill(active ? Color.ember : Color.secondary.opacity(0.55))
                .frame(width: 4, height: 38)
        }
        .frame(width: 18)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .overlay {
            ReaderHandle(width: width, resize: { value, final in
                let adjusted = min(bounds.upperBound, max(bounds.lowerBound, value))
                if final {
                    share = adjusted / max(1, usable)
                    dragging = nil
                } else {
                    dragging = adjusted
                }
            }, reset: { share = 0.46; dragging = nil })
            .accessibilityHidden(true)
        }
        .help("Drag to resize the reader. Double-click to reset.")
        .accessibilityElement()
        .accessibilityLabel("Player width")
        .accessibilityValue(Double(width / usable).formatted(.percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { action in
            share = min(bounds.upperBound, max(bounds.lowerBound, width + (action == .increment ? 28 : -28))) / usable
        }
    }

    private func controls(_ ep: Episode, current: Int, height: CGFloat, width: CGFloat) -> some View {
        let compact = height < 610
        let gap: CGFloat = compact ? 9 : 13
        let margin: CGFloat = width < 420 ? 20 : 30
        let side = max(135, min(454, width - 2 * margin, height - (compact ? 268 : 302)))
        return VStack(spacing: gap) {
            actions(ep, current: current)
            cover(ep, side: side)
            timeline(ep, current: current)
            transport
            nextStep(ep)
        }
        .padding(.horizontal, margin)
        .frame(maxWidth: 610)
    }

    private func closed(_ ep: Episode, current: Int, size: CGSize) -> some View {
        let side = min(475, size.height - 90, (size.width - 105) * 0.455)
        return HStack(spacing: size.width < 950 ? 32 : 55) {
            cover(ep, side: side)
            VStack(spacing: 14) {
                actions(ep, current: current)
                timeline(ep, current: current)
                transport
                nextStep(ep)
                HStack {
                    Text("Chapters").eyebrow().foregroundStyle(.secondary)
                    Spacer()
                    Button { toggleReader(.transcript) } label: {
                        Label("Transcript", systemImage: "sidebar.right")
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 14, weight: .semibold))
                    .help("Show transcript, sources and guide")
                }.padding(.top, 6)
                ChapterList(episode: ep, current: current, deck: deck) { chapter in
                    toggleReader(.sources)
                    if chapter != current { browsing = chapter }
                }
                .frame(maxHeight: 250)
            }
            .frame(maxWidth: 530)
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cover(_ ep: Episode, side: CGFloat) -> some View {
        let hosts = ep.options.solo ? ep.options.hostA : ep.options.hostA + " & " + ep.options.hostB
        return Cover(seed: ep.key, name: ep.draft.title, subtitle: hosts)
            .frame(width: side, height: side)
            .help(ep.draft.title + "\n" + hosts + " · " + ep.voiceNote)
    }

    private func actions(_ ep: Episode, current: Int) -> some View {
        HStack(spacing: 12) {
            if let note = ep.timeNote {
                Button { showTiming.toggle() } label: {
                    ViewThatFits(in: .horizontal) {
                        Label("Timing", systemImage: "info.circle").font(.callout)
                        Image(systemName: "info.circle")
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Episode timing")
                .help(note)
                .popover(isPresented: $showTiming) {
                    Text(note).frame(width: 230).fixedSize(horizontal: false, vertical: true).padding(15)
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    Text("Now playing").eyebrow()
                    Image(systemName: "waveform")
                }
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button {
                vm.editScript(chapter:current)
            } label: { Image(systemName: "square.and.pencil").frame(width: 26, height: 28) }
            .buttonStyle(.plain)
            .font(.system(size: 16))
            .accessibilityLabel("Edit script")
            .help("Edit this chapter in the script")
            if !ep.sample {
                RepairGap(vm:vm, episode:ep).id(ep.id)
                Menu("New cut") {
                    Section("Go deeper") {
                        ForEach([5, 10, 15, 20], id: \.self) { n in
                            Button("\(n) more minutes") { vm.deepen(n) }
                        }
                    }
                    Section("Same material") {
                        Button("1 minute") { vm.recut(60) }
                        ForEach([5, 10, 20, 40], id: \.self) { n in
                            Button("\(n) minutes") { vm.recut(n * 60) }
                        }
                    }
                }.fixedSize()
            }
            Menu {
                Button("Save " + (ep.file?.pathExtension.uppercased() ?? "audio")) { vm.export("Audio") }
                Button("AirDrop audio") { vm.airDrop() }
                Divider()
                Button("Save cover image") { vm.export("Cover") }
                Button("Save transcript") { vm.export("Transcript") }
                Button("Save listening guide") { vm.export("Listening guide") }
                Divider()
                Button("Show in Finder") {
                    if let url = ep.file { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
            } label: { Label("Export", systemImage: "square.and.arrow.up") }
            .fixedSize()
        }
        .frame(height: 29)
    }

    private func timeline(_ ep: Episode, current: Int) -> some View {
        VStack(spacing: 5) {
            EpisodeWaveform(episode: ep, deck: deck).frame(height: 58)
            HStack {
                Text(stamp(deck.elapsed)).fixedSize()
                Spacer(minLength: 9)
                if ep.draft.sections.indices.contains(current) {
                    let name = ep.draft.sections[current].title
                    Menu {
                        ForEach(ep.draft.sections.indices, id: \.self) { i in
                            if ep.marks.indices.contains(i) {
                                Button {
                                    browsing = nil
                                    deck.seek(ep.marks[i])
                                    deck.play()
                                } label: {
                                    Text(stamp(ep.marks[i]) + "   " + ep.draft.sections[i].title)
                                }
                            }
                        }
                    } label: {
                        Text(name.count > 23 ? "Chapter \(current + 1) of \(ep.draft.sections.count)" : name)
                            .lineLimit(1)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(Color.ink)
                    .help(name + "\nJump to a chapter")
                }
                Spacer(minLength: 9)
                Text(stamp(deck.duration)).fixedSize()
            }
            .font(.system(size: 12).monospacedDigit())
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    private var transport: some View {
        HStack(spacing: 0) {
            Menu {
                ForEach([0.8, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0], id: \.self) { s in
                    Button("\(s.formatted())×") { deck.setSpeed(Float(s)) }
                }
            } label: { Text("\(deck.speed.formatted())×").font(.system(size: 14, weight: .semibold)) }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 52)
            .accessibilityLabel("Playback speed, \(deck.speed.formatted()) times")
            .help("Playback speed")
            Spacer(minLength: 2)
            Button { deck.skip(-15) } label: { Image(systemName: "gobackward.15").frame(width: 45, height: 43) }
                .accessibilityLabel("Back 15 seconds").help("Back 15 seconds")
            Button(action: deck.toggle) {
                Image(systemName: deck.playing ? "pause.fill" : "play.fill")
                    .offset(x: deck.playing ? 0 : 1)
                    .foregroundStyle(Color.navy)
                    .frame(width: 56, height: 56)
                    .background(Color.tangerine, in: Circle())
            }
            .padding(.horizontal, 14)
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(deck.playing ? "Pause" : "Play")
            .help(deck.playing ? "Pause (Space)" : "Play (Space)")
            Button { deck.skip(15) } label: { Image(systemName: "goforward.15").frame(width: 45, height: 43) }
                .accessibilityLabel("Forward 15 seconds").help("Forward 15 seconds")
            Spacer(minLength: 2)
            Button { toggleReader() } label: {
                Image(systemName: "sidebar.right")
                    .symbolVariant(expanded ? .fill : .none)
                    .font(.system(size: 17))
                    .frame(width: 52, height: 42)
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .accessibilityLabel(expanded ? "Hide reader" : "Show reader")
            .help(expanded ? "Hide reader (⇧⌘R)" : "Show reader (⇧⌘R)")
        }
        .buttonStyle(.plain)
        .font(.system(size: 22, weight: .medium))
    }

    /// At the end of an episode, the useful next step is more of it.
    @ViewBuilder private func nextStep(_ ep: Episode) -> some View {
        if !ep.sample, deck.duration > 0, deck.elapsed >= deck.duration - 1 {
            step("Go deeper for \(ep.minutesDeeper) more minutes", symbol: "arrow.down.forward.circle",
                 help: "Write the next part from material you haven’t heard") { vm.deepen(ep.minutesDeeper) }
        } else {
            step("Explain that differently", symbol: "arrow.triangle.2.circlepath",
                 help: "Hear a fresh example, then return here", action: vm.explain)
        }
    }

    private func step(_ title: String, symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 15, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 43)
                .foregroundStyle(Color.lapis)
                .background(Color.blueWash, in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(Color.lapis.opacity(0.2)))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

/// Track the drag in window coordinates, independent of the moving handle.
private struct ReaderHandle: NSViewRepresentable {
    var width: CGFloat
    var resize: (CGFloat, Bool) -> Void
    var reset: () -> Void

    func makeNSView(context: Context) -> Handle {
        let view = Handle()
        view.input = self
        return view
    }

    func updateNSView(_ view: Handle, context: Context) { view.input = self }

    final class Handle: NSView {
        var input: ReaderHandle?
        private var offset: CGFloat?
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .columnResize)
        }
        override func mouseDown(with event: NSEvent) {
            guard let input else { return }
            if event.clickCount == 2 { offset = nil; input.reset() }
            else { offset = input.width - event.locationInWindow.x }
        }
        override func mouseDragged(with event: NSEvent) {
            if let offset { input?.resize(event.locationInWindow.x + offset, false) }
        }
        override func mouseUp(with event: NSEvent) {
            if let offset { input?.resize(event.locationInWindow.x + offset, true) }
            offset = nil
        }
    }
}
