import SwiftUI
import AVFoundation
import AppKit

/// Check what Folio read before it writes anything.
struct SourcePage: View {
    @ObservedObject var vm: Studio
    @FSState private var index = 0

    var body: some View {
        GeometryReader { geo in
            let side: CGFloat = geo.size.width < 945 ? 236 : 292
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(alignment: .bottom, spacing: 9) {
                        Headline("Check your sources", size: geo.size.width < 945 ? 36 : 50, width: 98)
                        Spacer(minLength: 12)
                        let revision = vm.reviewRevision
                        Button("Write episode") { vm.write(revision: revision) }.buttonStyle(InkButton(small: true))
                            .disabled(!vm.pieces.contains { !$0.isGap })
                    }
                    Text(vm.sourceCoverage + "  Correct the text below, replace a source or skip it.")
                        .foregroundStyle(.quiet).fixedSize(horizontal: false, vertical: true)
                    if !vm.pieces.contains(where: { !$0.isGap }) {
                        Text("Add readable text or replace a source before writing.").font(.mona(15, 660))
                    }
                    HStack(spacing: 20) {
                        Button("Back to Studio", action: vm.home)
                        if vm.pieces.count > 1 && vm.pieces.allSatisfy({ $0.scanNumber != nil }) {
                            Button("Order by page") {
                                vm.rememberSources()
                                vm.pieces.sort { ($0.scanNumber ?? 0) < ($1.scanNumber ?? 0) }
                                index = 0
                            }
                        }
                        Button("Undo", action: vm.undoMove).disabled(vm.priorPieces == nil)
                    }.buttonStyle(WordButton())
                }.padding(.horizontal, 32).padding(.top, 8).padding(.bottom, 14)
                SheetLine()
                HStack(spacing: 0) {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(vm.pieces.indices, id: \.self) { i in row(i) }
                        }.padding(.vertical, 8)
                    }.frame(width: side).background(.shade)
                    editor.padding(.leading, 28).padding(.trailing, 32).padding(.vertical, 18)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .background { FoldedHalf(shaded: false) }
                }
            }
        }
    }

    private func row(_ i: Int) -> some View {
        let piece = vm.pieces[i]
        let chosen = i == index
        return Button { index = i } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(i + 1)").font(.mona(14, 660)).frame(width: 24, alignment: .trailing)
                VStack(alignment: .leading, spacing: 1) {
                    Text(piece.label).font(.mona(15, chosen ? 740 : 560)).lineLimit(2).truncationMode(.middle)
                        .multilineTextAlignment(.leading)
                    Text(piece.reviewStatus).font(.mona(13.5))
                }
                Spacer(minLength: 4)
                if !piece.warning.isEmpty || piece.isGap {
                    Image(systemName: "exclamationmark").font(.system(size: 13, weight: .heavy))
                        .accessibilityLabel("Needs a look")
                }
            }
            .foregroundStyle(chosen ? SheetStyle.ground : .ink)
            .padding(.leading, 20).padding(.trailing, 14).padding(.vertical, 9)
            .background { if chosen { Rectangle().fill(.ink) } }
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected : [])
    }

    @ViewBuilder private var editor: some View {
        if vm.pieces.indices.contains(index) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 18) {
                    Button("Move up") { move(-1) }.disabled(index < 1).help("Move earlier")
                    Button("Move down") { move(1) }.disabled(index + 1 >= vm.pieces.count).help("Move later")
                    Spacer(minLength: 0)
                    Button("Replace") { vm.replaceSource(index) }
                    Button("Skip") { vm.skipSource(index); index = max(0, min(index, vm.pieces.count - 1)) }
                        .disabled(vm.pieces.count == 1).help("List this item as skipped in the episode.")
                    if !vm.pieces[index].isGap {
                        Button("Remove", role: .destructive) { vm.removeSource(index); index = max(0, min(index, vm.pieces.count - 1)) }
                            .disabled(vm.pieces.count == 1).help("Remove a duplicate from the source list.")
                    }
                }.buttonStyle(WordButton()).lineLimit(1)
                if !vm.pieces[index].warning.isEmpty {
                    Text(vm.pieces[index].warning).font(.mona(15, 640)).textSelection(.enabled)
                }
                TextEditor(text: Binding(get: { vm.pieces.indices.contains(index) ? vm.pieces[index].text : "" },
                                         set: { vm.correctSource(index, text: $0) }))
                    .font(.mona(17)).lineSpacing(2).scrollContentBackground(.hidden).id(index)
                    .accessibilityLabel("Text of " + vm.pieces[index].label)
            }
        } else {
            ContentUnavailableView("Add a source in the studio", systemImage: "doc")
        }
    }

    private func move(_ offset: Int) { vm.rememberSources(); vm.pieces.swapAt(index, index + offset); index += offset }
}

private struct RepairGap: View {
    @ObservedObject var vm: Studio
    let episode: Episode
    var outlined = true
    @FSState private var showing = false
    @FSState private var index = 0
    @FSState private var correction = ""

    var body: some View {
        let gaps = (episode.gaps ?? []).filter { $0.isGap && $0.passageID != nil }
        if !gaps.isEmpty {
            let edited = vm.page == .script && vm.script != episode.draft
            Group {
                if outlined { opener.buttonStyle(InkButton(small: true, secondary: true)) }
                else { opener.buttonStyle(WordButton()) }
            }
            .disabled(edited || vm.active)
            .help(edited ? "Save your script before repairing a source." : "Write a separate draft with a skipped page.")
            .sheet(isPresented: $showing) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Repair a skipped source").subhead(26)
                    Picker("Skipped source", selection: $index) {
                        ForEach(gaps.indices, id: \.self) { i in
                            Text("\(i + 1). \(gaps[i].label)").tag(i)
                        }
                    }.disabled(!correction.isEmpty)
                    Text("Type or paste the missing text. Folio will rewrite the script from the updated sources and keep the original. You can review the new draft before recording.")
                        .fixedSize(horizontal: false, vertical: true)
                    TextEditor(text: $correction).font(.mona(15)).scrollContentBackground(.hidden).frame(height: 185).sheetWell(8)
                        .accessibilityLabel("Missing text")
                    HStack(spacing: 12) {
                        Spacer()
                        Button("Cancel") { showing = false }.keyboardShortcut(.cancelAction)
                            .buttonStyle(InkButton(small: true, secondary: true))
                        Button("Write new draft") {
                            guard vm.current?.id == episode.id, gaps.indices.contains(index),
                                  let id = gaps[index].passageID else { return }
                            showing = false
                            vm.repairGap(id, text: correction)
                        }
                        .buttonStyle(InkButton(small: true))
                        .disabled(correction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }.padding(26).frame(width: 480).background(.ground).onSheet(.of(episode.key))
            }
        }
    }

    private var opener: some View {
        Button("Repair gap…") {
            vm.deck.pause()
            index = 0
            correction = ""
            showing = true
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
                Text(review.summary).lineLimit(1)
                Button("View parts") { showing = true }.buttonStyle(WordButton(size: 13.5))
                    .popover(isPresented:$showing) {
                        VStack(alignment:.leading,spacing:12) {
                            Text("Recording plan").subhead(18)
                            Text(settings.name + ". " + review.summary)
                            ScrollView {
                                LazyVStack(alignment:.leading,spacing:8) {
                                    ForEach(review.details.indices,id:\.self) { index in
                                        SheetLine()
                                        Text(review.details[index]).textSelection(.enabled)
                                    }
                                }
                            }
                        }.padding(20).frame(width:440,height:380).background(.ground).onSheet(.of(episode.key))
                    }
            } else {
                Text("Checking saved audio…")
            }
        }.font(.mona(13.5))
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

struct ScriptPage: View {
    @ObservedObject var vm: Studio
    @ObservedObject var deck: Deck
    @AppStorage("useEleven") private var eleven = false
    @FSState private var chosen = 0

    private var checks: [[ClaimReview]] {
        guard vm.script.sections.indices.contains(vm.section) else { return [] }
        return ClaimReview.review(vm.script.sections[vm.section], in: vm.current?.pieces ?? [])
    }

    var body: some View {
        let checks = self.checks
        GeometryReader { geo in
            let compact = geo.size.width < 945
            VStack(spacing: 0) {
                SheetLine()
                HStack(spacing: 0) {
                    chapters.frame(width: compact ? 176 : 226).background(.shade)
                    editor(checks, compact: compact).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background { FoldedHalf(shaded: false) }
                    evidence(checks).frame(width: compact ? 232 : 304)
                        .background { FoldedHalf() }
                }
            }
        }
        .onChange(of: vm.section, initial: true) { chosen = firstQuestion(self.checks) }
        .onChange(of: vm.script.sections.count) { chosen = firstQuestion(self.checks) }
    }

    /// Open on the first line that needs a decision.
    private func firstQuestion(_ checks: [[ClaimReview]]) -> Int {
        checks.firstIndex { $0.contains(where: \.blocksRecording) } ?? 0
    }

    private var chapters: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Chapters").subhead(16).padding(.bottom, 9)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(vm.script.sections.indices, id: \.self) { i in
                        SheetLine()
                        Button { vm.section = i } label: {
                            Text(vm.script.sections[i].title).font(.mona(15, i == vm.section ? 780 : 520))
                                .lineLimit(3).multilineTextAlignment(.leading)
                                .padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(i == vm.section ? .isSelected : [])
                    }
                    if vm.script.sections.count > 1 {
                        SheetLine()
                        Button("Remove chapter", action: vm.removeChapter).buttonStyle(WordButton(size: 14)).padding(.top, 6)
                            .help("Remove the selected chapter")
                    }
                }
            }
            if let ep = vm.current {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ep.options.solo ? ep.options.hostA : ep.options.hostA + " & " + ep.options.hostB).font(.mona(14, 700))
                    if let follows = ep.follows {
                        Text("Part \(follows.part). Skips what you heard in “\(follows.title)”.")
                    }
                    Text(ep.options.style + ", " + stamp(Double(ep.options.seconds)) + " target")
                    let pace = RenderSettings(sample: ep.sample, solo: ep.options.solo).pace
                    let words = vm.script.sections.flatMap(\.lines).reduce(0) { $0 + $1.text.split(separator: " ").count }
                    Text("Around " + stamp(Double(words) * 60 / pace) + " at \(Int(pace.rounded())) words a minute")
                }.font(.mona(13)).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            }
        }.padding(.leading, 28).padding(.trailing, 14).padding(.top, 18).padding(.bottom, 18)
    }

    private func editor(_ checks: [[ClaimReview]], compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Episode title", text: $vm.script.title, axis: .vertical).textFieldStyle(.plain)
                .font(.mona(compact ? 27 : 38, 840, width: 96)).tracking(compact ? -0.8 : -1.1).lineLimit(1...2)
                .accessibilityLabel("Episode title")
            HStack(spacing: compact ? 13 : 20) {
                Button("Save draft") {
                    do { _ = try vm.applyEdits(); vm.note = "Saved on this Mac." }
                    catch { vm.problem = error.localizedDescription }
                }.keyboardShortcut("s")
                Button("Undo") { vm.undoScript() }.disabled(!vm.canUndoScript)
                if let ep = vm.current, ep.finished {
                    Button("Open last mix") {
                        if vm.script == ep.draft || vm.check("Discard these unsaved edits?", "The previous recording and its script will be restored.", "Discard edits") {
                            vm.script = ep.draft
                            vm.pick(ep)
                        }
                    }
                }
                if let ep = vm.current { RepairGap(vm: vm, episode: ep, outlined: false).id(ep.id) }
            }.buttonStyle(WordButton(size: 14)).lineLimit(1)
            if !vm.script.notice.isEmpty {
                Text(vm.script.notice).font(.mona(14)).foregroundStyle(.quiet).lineLimit(4).textSelection(.enabled)
            }
            if vm.script.sections.indices.contains(vm.section), let ep = vm.current {
                SceneForm(s: $vm.script.sections[vm.section], opt: ep.options, checks: checks, chosen: $chosen).id(vm.section)
            } else { Spacer() }
            if !vm.note.isEmpty { Text(vm.note).font(.mona(14)).foregroundStyle(.quiet) }
            if let episode = vm.current {
                RecordingPreview(episode: episode, script: vm.script, busy: vm.active || vm.panel != nil)
            }
            HStack(spacing: 8) {
                Button("New take", action: vm.regenerate).help("Rewrite this chapter using its source")
                Button(compact ? "Preview" : "Preview opening") { vm.render(preview: true) }
                    .help("Record the opening and play it").accessibilityLabel("Preview opening")
                if vm.isExcerpt {
                    Button { deck.toggle() } label: { Image(systemName: deck.playing ? "pause.fill" : "play.fill") }
                        .accessibilityLabel(deck.playing ? "Pause" : "Play")
                }
                Spacer(minLength: 0)
                Button { vm.render() } label: {
                    let paid = eleven && vm.current?.sample == false
                    Text(compact && (paid || vm.isExcerpt) ? "Record" : paid ? "Record with ElevenLabs" : "Record on Mac")
                }.accessibilityLabel(eleven && vm.current?.sample == false ? "Record with ElevenLabs" : "Record on Mac").buttonStyle(InkButton(small: true))
            }.buttonStyle(InkButton(small: true, secondary: true)).lineLimit(1)
        }.padding(.horizontal, compact ? 18 : 26).padding(.vertical, 16)
    }

    private func evidence(_ checks: [[ClaimReview]]) -> some View {
        let waiting = checks.filter { $0.contains(where: \.blocksRecording) }.count
        return VStack(alignment: .leading, spacing: 14) {
            if vm.script.sections.indices.contains(vm.section),
               vm.script.sections[vm.section].lines.indices.contains(chosen), checks.indices.contains(chosen) {
                LineEvidence(claims: checks[chosen], pieces: vm.current?.pieces ?? [],
                             line: $vm.script.sections[vm.section].lines[chosen],
                             canRemove: vm.script.sections[vm.section].lines.count > 1, remove: removeChosen)
                    .id("\(vm.section)-\(chosen)")
            } else {
                Text("Choose a line to see what supports it.").font(.mona(16, 640))
                Spacer(minLength: 0)
            }
            SheetLine()
            Text(waiting == 0 ? "Every line in this chapter is ready to record."
                 : waiting == 1 ? "One line to check before recording." : "\(waiting) lines to check before recording.")
                .font(.mona(15, 660)).fixedSize(horizontal: false, vertical: true)
            if vm.script.sections.indices.contains(vm.section) {
                let section = vm.script.sections[vm.section]
                Button("Read the chapter’s source") { vm.aboutSource(section) }.buttonStyle(WordButton()).help(section.source)
            }
        }.padding(.leading, 24).padding(.trailing, 20).padding(.vertical, 18)
            .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    private func removeChosen() {
        guard vm.script.sections.indices.contains(vm.section),
              vm.script.sections[vm.section].lines.indices.contains(chosen) else { return }
        vm.script.sections[vm.section].lines.remove(at: chosen)
        chosen = firstQuestion(checks)
    }
}

/// What supports a line, and the decision it needs when nothing in the sources matches exactly.
private struct LineEvidence: View {
    let claims: [ClaimReview]
    let pieces: [SourcePiece]
    @Binding var line: SpokenLine
    let canRemove: Bool
    let remove: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(claims.indices, id: \.self) { index in
                    if index > 0 { SheetLine() }
                    claim(claims[index])
                }
                if claims.isEmpty { Text("This line makes no claim to check.").font(.mona(16, 640)) }
                if let revision = ClaimReview.revision(claims) {
                    SheetLine()
                    if revision.isEmpty {
                        Button("Remove filler", action: remove).buttonStyle(InkButton(small: true)).disabled(!canRemove)
                    } else {
                        Text("Suggested wording").subhead(16)
                        Text(revision).font(.mona(17, 600)).textSelection(.enabled)
                        Button("Use revision") { line.text = revision }.buttonStyle(InkButton(small: true, secondary: true))
                    }
                }
            }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func heading(_ claim: ClaimReview) -> String {
        switch claim.kind {
        case .quotation: return "From your source"
        case .commentary: return claim.excerpt == nil ? "Question or prompt" : "Commentary confirmed"
        case .unsupported: return "Needs your check"
        case .filler: return "Stock phrase"
        case .paraphrase: return "Paraphrase confirmed"
        case .interpretation: return "Interpretation confirmed"
        }
    }

    /// Two photos can share a file name. Only then does a passage need its ID.
    private func sourceName(_ piece: SourcePiece) -> String {
        guard let id = piece.passageID, pieces.filter({ $0.label == piece.label }).count > 1 else { return piece.label }
        return piece.label + ", passage " + String(id.uuidString.prefix(8))
    }

    private func confirm(_ decision: SpokenLine.Review) {
        line.reviews = (line.reviews ?? []).filter { $0.statement != decision.statement } + [decision]
    }

    @ViewBuilder private func claim(_ claim: ClaimReview) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(heading(claim)).subhead(16)
            // A quotation is the passage itself, so there is no need to read it twice.
            if claim.support == nil || (claim.excerpt ?? claim.statement) != claim.statement {
                Text(claim.statement).font(.mona(14)).foregroundStyle(.quiet).textSelection(.enabled)
            }
            if let piece = claim.support {
                passage(claim.excerpt ?? claim.statement, from: piece)
                if claim.excerpt != nil {
                    Button("Withdraw confirmation") {
                        line.reviews?.removeAll { $0.statement == claim.statement }
                    }.buttonStyle(WordButton())
                }
            } else if claim.kind == .filler {
                Text("Remove this stock response before recording.")
            } else if claim.kind == .unsupported {
                Text("Edit or remove this statement before recording. Only confirm a passage if it supports the entire statement.")
                    .font(.mona(14))
                ForEach(claim.candidates.indices, id: \.self) { index in
                    let match = claim.candidates[index]
                    passage(match.excerpt, from: match.piece).padding(.top, 4)
                    if match.isQuestion {
                        Button("Confirm question as commentary") { confirm(match.approval(.commentary)) }
                            .buttonStyle(InkButton(small: true))
                            .help("Only confirm if the passage supports the premise of the question.")
                    } else {
                        Button("Confirm paraphrase") { confirm(match.approval(.paraphrase)) }
                            .buttonStyle(InkButton(small: true))
                        Button("Confirm interpretation") { confirm(match.approval(.interpretation)) }
                            .buttonStyle(InkButton(small: true, secondary: true))
                    }
                }
            } else {
                Text("It makes no claim, so there’s nothing to check.")
            }
        }
    }

    private func passage(_ text: String, from piece: SourcePiece) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(text).font(.mona(18, 640)).tracking(-0.15).textSelection(.enabled)
            Text(sourceName(piece)).font(.mona(13.5)).foregroundStyle(.quiet)
        }
    }
}

/// The spoken lines of one chapter. A line that can't be recorded yet is turned over.
struct SceneForm: View {
    @Binding var s: SectionDraft
    let opt: WriteOptions
    let checks: [[ClaimReview]]
    @Binding var chosen: Int
    @FocusState private var editing: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Chapter title", text: $s.title).textFieldStyle(.plain).font(.mona(19, 740)).tracking(-0.2)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(s.lines.indices, id: \.self) { i in row(i) }
                    Button("Add line") { s.lines.append(.init(host: opt.solo ? 0 : 1 - (s.lines.last?.host ?? 1), text: "")) }
                        .buttonStyle(WordButton()).padding(.leading, 12).padding(.top, 6)
                }.padding(.bottom, 10)
            }
        }
        .onChange(of: editing) { _, line in if let line { chosen = line } }
    }

    private func row(_ i: Int) -> some View {
        let flagged = checks.indices.contains(i) && checks[i].contains(where: \.blocksRecording)
        return line(i, flagged: flagged)
            .background { Rectangle().fill(flagged ? SheetStyle.ground : .shade).opacity(flagged || chosen == i ? 1 : 0) }
            .turnedOver(flagged)
            .overlay {
                Rectangle().strokeBorder(.ink, lineWidth: 2).padding(-3).opacity(flagged && chosen == i ? 1 : 0)
                    .allowsHitTesting(false)
            }
    }

    private func line(_ i: Int, flagged: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if !opt.solo {
                let name = s.lines[i].host == 1 ? opt.hostB : opt.hostA
                Button { s.lines[i].host = 1 - s.lines[i].host } label: {
                    Text(name).font(.mona(14, 760)).lineLimit(1).frame(width: 52, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("Give this line to the other host")
                .accessibilityLabel("Speaker, \(name)").accessibilityHint("Gives the line to the other host")
            }
            TextField("Spoken dialogue", text: $s.lines[i].text, axis: .vertical).textFieldStyle(.plain)
                .font(.mona(17, 540)).lineLimit(1...).fixedSize(horizontal: false, vertical: true)
                .focused($editing, equals: i)
                .accessibilityLabel(flagged ? "Spoken dialogue, needs review" : "Spoken dialogue")
            Menu {
                Button("Insert line below") { s.lines.insert(.init(host: opt.solo ? 0 : 1 - s.lines[i].host, text: ""), at: i + 1) }
                Button("Remove line", role: .destructive) { s.lines.remove(at: i) }.disabled(s.lines.count == 1)
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .bold)).foregroundStyle(.ink)
                    .frame(width: 24, height: 20).contentShape(Rectangle())
            }.inkMenu().accessibilityLabel("Line actions")
        }
        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 8)
        .contentShape(Rectangle()).onTapGesture { chosen = i }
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
    /// How much of the lower half belongs to the transcript. The rest shows its source.
    @AppStorage("readerTextShare") private var share = 0.64
    @AppStorage("readerSize") private var textSize = 20.0
    @FSState private var dragging: CGFloat?
    @FSState private var hovering = false
    @FSState private var showTiming = false
    @FSState private var browsing: Int?
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        if let ep = vm.current {
            let current = ReaderIndex.chapter(at: deck.elapsed, marks: ep.marks, count: ep.draft.sections.count)
            GeometryReader { geo in
                let compact = geo.size.height < 590 || geo.size.width < 945
                VStack(spacing: 0) {
                    heading(ep, current: current, width: geo.size.width, compact: compact)
                    EpisodeWaveform(episode: ep, deck: deck, large: !expanded)
                        .frame(height: expanded ? (compact ? 118 : 176) : nil)
                        .frame(maxHeight: expanded ? nil : .infinity)
                    transport(ep, compact: compact)
                    if expanded {
                        SheetLine()
                        reader(ep, current: current, width: geo.size.width)
                    }
                }
            }
            .onChange(of: ep.id) { browsing = nil }
        }
    }

    private func toggleReader() {
        browsing = nil
        withAnimation(reducedMotion ? nil : .timingCurve(0.3, 0.7, 0.2, 1, duration: 0.3)) { expanded.toggle() }
    }

    private func heading(_ ep: Episode, current: Int, width: CGFloat, compact: Bool) -> some View {
        // Leave room for the buttons beside the title. A recording with a gap has one more.
        let repairs = !ep.sample && (ep.gaps ?? []).contains { $0.isGap && $0.passageID != nil }
        return HStack(alignment: .bottom, spacing: 20) {
            Headline(ep.draft.title, size: compact ? 36 : 54, fitting: width - 64 - 300 - (repairs ? 126 : 0), width: 96)
                .help(ep.draft.title + "\n" + ep.voiceNote)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                if !ep.sample {
                RepairGap(vm: vm, episode: ep).id(ep.id)
                Menu {
                    Section("Go deeper") {
                        ForEach([5, 10, 15, 20], id: \.self) { n in
                            Button("\(n) more minutes") { vm.deepen(n) }
                        }
                    }
                    Section("Same material") {
                        ForEach([5, 10, 20, 40], id: \.self) { n in
                            Button("\(n) minutes") { vm.recut(n * 60) }
                        }
                    }
                } label: { Text("New cut").modifier(InkFrame(small: true, secondary: true)) }.inkMenu()
                }
                Button("Edit script") { vm.editScript(chapter: current) }
                    .buttonStyle(InkButton(small: true, secondary: true)).help("Edit this chapter in the script")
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
                } label: { Text("Export").modifier(InkFrame(small: true, secondary: true)) }.inkMenu()
            }.lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 32).padding(.top, compact ? 4 : 10).padding(.bottom, compact ? 12 : 18)
    }

    private func transport(_ ep: Episode, compact: Bool) -> some View {
        HStack(spacing: compact ? 6 : 12) {
            Button { deck.skip(-15) } label: { jump("−15") }
                .accessibilityLabel("Back 15 seconds").help("Back 15 seconds")
            Button(action: deck.toggle) {
                Image(systemName: deck.playing ? "pause.fill" : "play.fill").font(.system(size: 21, weight: .bold))
                    .offset(x: deck.playing ? 0 : 1).foregroundStyle(.ground)
                    .frame(width: 58, height: 58).background(.ink, in: Circle())
            }
            .keyboardShortcut(.space, modifiers: [])
            .accessibilityLabel(deck.playing ? "Pause" : "Play")
            .help(deck.playing ? "Pause (Space)" : "Play (Space)")
            Button { deck.skip(15) } label: { jump("+15") }
                .accessibilityLabel("Forward 15 seconds").help("Forward 15 seconds")
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(stamp(deck.elapsed)).font(.mona(compact ? 22 : 26, 760)).tracking(-0.4)
                Text("of " + stamp(deck.duration)).font(.mona(compact ? 18 : 22)).foregroundStyle(.quiet)
            }.fixedSize().frame(minWidth: compact ? 122 : 160, alignment: .leading).padding(.leading, 4)
            if let note = ep.timeNote {
                Button("Timing") { showTiming.toggle() }.buttonStyle(WordButton())
                    .accessibilityLabel("Episode timing").help(note)
                    .popover(isPresented: $showTiming) {
                        Text(note).frame(width: 230).fixedSize(horizontal: false, vertical: true).padding(16)
                            .background(.ground).onSheet(.of(ep.key))
                    }
            }
            Spacer(minLength: 0)
            Menu {
                ForEach([0.8, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0], id: \.self) { s in
                    Button("\(s.formatted())×") { deck.setSpeed(Float(s)) }
                }
            } label: { Text("\(deck.speed.formatted())×").modifier(InkFrame(small: true, secondary: true)) }
            .inkMenu()
            .accessibilityLabel("Playback speed, \(deck.speed.formatted()) times")
            .help("Playback speed")
            nextStep(ep, compact: compact)
            Button { toggleReader() } label: { Text(expanded ? "Hide reader" : "Show reader") }
                .buttonStyle(InkButton(small: true, secondary: true))
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .help(expanded ? "Hide reader (⇧⌘R)" : "Show reader (⇧⌘R)")
        }
        .buttonStyle(.plain).lineLimit(1)
        .padding(.horizontal, 32).padding(.vertical, compact ? 8 : 13)
    }

    private func jump(_ label: String) -> some View {
        Text(label).font(.mona(15.5, 760)).frame(width: 42, height: 44).contentShape(Rectangle())
    }

    /// At the end of an episode, the useful next step is more of it.
    @ViewBuilder private func nextStep(_ ep: Episode, compact: Bool) -> some View {
        if !ep.sample, deck.duration > 0, deck.elapsed >= deck.duration - 1 {
            Button(compact ? "Go deeper" : "Go deeper for \(ep.minutesDeeper) more minutes") { vm.deepen(ep.minutesDeeper) }
                .buttonStyle(InkButton(small: true))
                .help("Write the next \(ep.minutesDeeper) minutes from material you haven’t heard")
        } else {
            Button("Explain that differently", action: vm.explain)
                .buttonStyle(InkButton(small: true, secondary: true)).help("Hear a fresh example, then return here")
        }
    }

    private func reader(_ ep: Episode, current: Int, width: CGFloat) -> some View {
        // The source sits beside the words it supports. The Sources tab gives it the full width.
        let beside = width >= 900 && tab != .sources
        let bounds: ClosedRange<CGFloat> = 460...max(460, width - 270)
        let main = beside ? min(bounds.upperBound, max(bounds.lowerBound, dragging ?? width * share)) : width
        return HStack(spacing: 0) {
            ReaderPane(episode: ep, current: current, deck: deck, tab: $tab, browsing: $browsing, textSize: $textSize)
                .frame(width: main)
            if beside {
                SourceAside(episode: ep, chapter: browsing ?? current, size: max(14, textSize - 3)) { tab = .sources }
                    .frame(width: width - main)
                    .background { FoldedHalf() }
                    .overlay(alignment: .leading) { crease(width, bounds: bounds, at: main).offset(x: -7) }
            }
        }.frame(maxHeight: .infinity)
    }

    /// Drag the fold between the transcript and its source.
    private func crease(_ width: CGFloat, bounds: ClosedRange<CGFloat>, at main: CGFloat) -> some View {
        Rectangle().fill(.ink).opacity(hovering || dragging != nil ? 1 : 0.001).frame(width: 3)
            .frame(width: 14).contentShape(Rectangle())
            .onHover { hovering = $0 }
            .overlay {
                ReaderHandle(width: main, resize: { value, final in
                    let adjusted = min(bounds.upperBound, max(bounds.lowerBound, value))
                    if final {
                        share = adjusted / max(1, width)
                        dragging = nil
                    } else {
                        dragging = adjusted
                    }
                }, reset: { share = 0.64; dragging = nil })
                .accessibilityHidden(true)
            }
            .help("Drag to resize the reader. Double-click to reset.")
            .accessibilityElement()
            .accessibilityLabel("Transcript width")
            .accessibilityValue(Double(main / width).formatted(.percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { action in
                share = min(bounds.upperBound, max(bounds.lowerBound, main + (action == .increment ? 28 : -28))) / width
            }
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
