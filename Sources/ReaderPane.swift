import SwiftUI

struct ReaderPane: View {
    let episode: Episode
    let current: Int
    let deck: Deck
    @Binding var tab: ReaderTab
    @Binding var browsing: Int?
    @Binding var textSize: Double
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    private var chapter: Int { browsing ?? current }

    var coverageNotice: String? {
        switch tab {
        case .sources: return episode.coverageNote
        case .transcript, .guide:
            guard !(episode.gaps ?? []).isEmpty || !(episode.omissions ?? []).isEmpty ||
                    episode.draft.sections.contains(where: { $0.hasAmbiguousReference(in: episode.pieces) })
            else { return nil }
            return episode.coverageNote
        case .chapters: return nil
        }
    }

    private func coverageLabel(_ message: String) -> some View {
        Text(message).font(.mona(14)).foregroundStyle(.quiet)
            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            bar
            if let message = coverageNotice {
                // Keep the disclosure visible even while the transcript follows playback.
                ViewThatFits(in: .vertical) {
                    coverageLabel(message)
                    ScrollView { coverageLabel(message) }
                }
                .frame(maxHeight: 62, alignment: .top).padding(.bottom, 8)
            }
            switch tab {
            case .transcript, .sources:
                if episode.draft.sections.indices.contains(chapter) {
                    chapterHeader
                    let section = episode.draft.sections[chapter]
                    let start = episode.marks.indices.contains(chapter) ? episode.marks[chapter] : 0
                    let end = episode.marks.indices.contains(chapter + 1) ? episode.marks[chapter + 1] : episode.duration
                    if tab == .transcript {
                        ReaderTranscript(section: section, options: episode.options, start: start, end: end,
                                         deck: deck, size: textSize, browsing: $browsing,
                                         chapter: chapter, current: current)
                            .id(chapter)
                    } else {
                        ReaderSources(section: section, pieces: episode.pieces, size: textSize)
                            .id(chapter)
                            .onScrollPhaseChange { _, phase in
                                if phase == .interacting { browsing = chapter }
                            }
                    }
                }
            case .chapters:
                ChapterList(episode: episode, current: current, deck: deck) { id in
                    browsing = id == current ? nil : id
                    tab = .sources
                }
            case .guide:
                ReaderGuide(draft: episode.draft, size: textSize)
            }
        }
        .padding(.leading, 32).padding(.trailing, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var bar: some View {
        HStack(spacing: 12) {
            SheetTabs(title: "Reader", options: ReaderTab.allCases.map { (value: $0, name: $0.rawValue) },
                      selection: Binding(get: { tab }, set: { next in
                if next == .chapters || next == .guide { browsing = nil }
                tab = next
            }))
            Spacer(minLength: 0)
            if tab == .transcript || tab == .sources {
                Button(browsing == nil ? "Following" : "Follow audio") {
                    withAnimation(reducedMotion ? nil : .easeOut(duration: 0.17)) {
                        browsing = browsing == nil ? current : nil
                    }
                }
                .buttonStyle(WordButton(size: 14))
                .help(browsing == nil ? "Pause automatic scrolling" : "Return to the audio and follow along")
                .accessibilityAddTraits(browsing == nil ? .isSelected : [])
            }
            if tab != .chapters {
                HStack(spacing: 2) {
                    Button { textSize = max(14, textSize - 1) } label: {
                        Text("A").font(.mona(13, 700)).frame(width: 24, height: 28).contentShape(Rectangle())
                    }.accessibilityLabel("Smaller text").help("Smaller text").disabled(textSize <= 14)
                    Button { textSize = min(28, textSize + 1) } label: {
                        Text("A").font(.mona(20, 700)).frame(width: 26, height: 28).contentShape(Rectangle())
                    }.accessibilityLabel("Larger text").help("Larger text").disabled(textSize >= 28)
                }.buttonStyle(.plain)
            }
        }.lineLimit(1).padding(.top, 9).padding(.bottom, 9)
    }

    private var chapterHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(episode.draft.sections[chapter].title).font(.mona(15, 700)).lineLimit(1)
                .help("Chapter \(chapter + 1) of \(episode.draft.sections.count), " + episode.draft.sections[chapter].title)
            Spacer(minLength: 0)
            if episode.marks.indices.contains(chapter) {
                Button("Play from " + stamp(episode.marks[chapter])) {
                    let time = episode.marks[chapter]
                    browsing = nil
                    deck.seek(time)
                    deck.play()
                }
                .buttonStyle(WordButton(size: 14))
                .accessibilityLabel("Play this chapter from \(stamp(episode.marks[chapter]))")
                .help("Play from the start of this chapter")
            }
            if episode.draft.sections.count > 1 {
                HStack(spacing: 0) {
                    step(-1, "chevron.left", "Read previous chapter").disabled(chapter == 0)
                    step(1, "chevron.right", "Read next chapter").disabled(chapter + 1 >= episode.draft.sections.count)
                }
            }
        }.padding(.bottom, 6)
    }

    private func step(_ offset: Int, _ symbol: String, _ label: String) -> some View {
        Button { browsing = chapter + offset } label: {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).frame(width: 26, height: 24).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label).help(label)
    }
}

/// The words behind the chapter that's playing, next to its transcript.
struct SourceAside: View {
    let episode: Episode
    let chapter: Int
    let size: CGFloat
    let expand: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Source").subhead(16)
                Spacer(minLength: 8)
                Button("Read all", action: expand).buttonStyle(WordButton(size: 14))
                    .help("Open the Sources tab")
            }.padding(.top, 11)
            if episode.draft.sections.indices.contains(chapter) {
                ReaderSources(section: episode.draft.sections[chapter], pieces: episode.pieces, size: size).id(chapter)
            }
        }
        .padding(.leading, 26).padding(.trailing, 20)
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct ReaderTranscript: View {
    let section: SectionDraft
    let options: WriteOptions
    let start: Double
    let end: Double
    @ObservedObject var deck: Deck
    let size: CGFloat
    @Binding var browsing: Int?
    let chapter: Int
    let current: Int
    @FSState private var turns = [Double]()
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        let reading = chapter == current ? turns.lastIndex(where: { $0 <= deck.elapsed }) : nil
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    ForEach(section.lines.indices, id: \.self) { row in
                        turn(row, active: reading == row).id(row)
                    }
                }
                .padding(.trailing, 11).padding(.top, 3).padding(.bottom, 22)
            }
            .onAppear { turns = ReaderIndex.turnStarts(section.lines, from: start, to: end) }
            .onChange(of: browsing == nil ? reading : nil) { old, id in
                guard let id else { return }
                withAnimation(reducedMotion || old == nil ? nil : .easeInOut(duration: 0.27)) {
                    proxy.scrollTo(id, anchor: UnitPoint(x: 0.5, y: 0.3))
                }
            }
            .onScrollPhaseChange { _, phase in
                if phase == .interacting { browsing = chapter }
            }
        }
    }

    private func turn(_ row: Int, active: Bool) -> some View {
        let line = section.lines[row]
        let name = line.host == 1 ? options.hostB : options.hostA
        return HStack(alignment: .firstTextBaseline, spacing: 14) {
            Button {
                guard turns.indices.contains(row) else { return }
                browsing = nil
                deck.seek(turns[row])
                deck.play()
            } label: {
                Text(name).font(.mona(14.5, 760)).lineLimit(1)
                    .foregroundStyle(active ? SheetStyle.ground : .ink)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background { if active { RoundedRectangle(cornerRadius: 3).fill(.ink) } }
                    .frame(width: 66, alignment: .leading).padding(.leading, -6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Play near this turn by \(name). Speaker timing is estimated.")
            .accessibilityLabel("Play near this turn by \(name)")
            // Bolder type is set a little narrower, so a line keeps its breaks as it is spoken.
            Text(line.text).font(.mona(size, active ? 680 : 460, width: active ? 97 : 100)).tracking(-size * 0.008)
                .foregroundStyle(active ? SheetStyle.ink : .quiet)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: 760, alignment: .leading)
        }
    }
}

struct ChapterList: View {
    let episode: Episode
    let current: Int
    let deck: Deck
    let showSource: (Int) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(episode.draft.sections.indices, id: \.self) { i in
                        if episode.marks.indices.contains(i) {
                            SheetLine()
                            HStack(spacing: 18) {
                                Button {
                                    deck.seek(episode.marks[i])
                                    deck.play()
                                } label: {
                                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                                        Text(episode.draft.sections[i].title)
                                            .font(.mona(20, i == current ? 780 : 560)).tracking(-0.2)
                                            .multilineTextAlignment(.leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer(minLength: 0)
                                        Text(stamp(episode.marks[i])).font(.mona(17, i == current ? 760 : 480))
                                    }
                                    .padding(.vertical, 11).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(i == current ? .isSelected : [])
                                Button("Source") { showSource(i) }.buttonStyle(WordButton(size: 14))
                                    .help("Read the source for this chapter").accessibilityLabel("Read source")
                            }.id(i)
                        }
                    }
                    SheetLine()
                    Text([episode.voiceNote, episode.timeNote ?? ""].filter { !$0.isEmpty }.joined(separator: ". "))
                        .font(.mona(14)).foregroundStyle(.quiet).padding(.vertical, 12)
                }
                .padding(.trailing, 6)
            }
            .onChange(of: current, initial: true) { _, index in proxy.scrollTo(index) }
        }
    }
}

private struct ReaderSources: View {
    let section: SectionDraft
    let pieces: [SourcePiece]
    let size: CGFloat
    @FSState private var references: [SourcePiece]?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if references?.isEmpty == true {
                    Text("No exact match for this chapter. Showing all episode sources.").foregroundStyle(.quiet)
                }
                let selected = references?.isEmpty == true ? pieces : (references ?? [])
                ForEach(selected.indices, id: \.self) { i in
                    if i > 0 { SheetLine() }
                    Text(selected[i].label).font(.mona(14.5, 700)).textSelection(.enabled)
                    Text(selected[i].text).font(.mona(size, 500)).lineSpacing(size * 0.06)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .frame(maxWidth: 760, alignment: .leading)
                }
            }
            .padding(.trailing, 12).padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { references = ReaderIndex.references(for: section, in: pieces) }
    }
}

private struct ReaderGuide: View {
    let draft: Draft
    let size: CGFloat
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("What to remember").subhead(17)
                ForEach(draft.takeaways.indices, id: \.self) { i in
                    paragraph(draft.takeaways[i], 720)
                }
                if !draft.quiz.isEmpty {
                    SheetLine().padding(.top, 6)
                    Text("Check yourself").subhead(17)
                    ForEach(draft.quiz.indices, id: \.self) { i in
                        let q = ReaderIndex.question(draft.quiz[i])
                        VStack(alignment: .leading, spacing: 6) {
                            paragraph(q.prompt, 560)
                            if let answer = q.answer {
                                DisclosureGroup("Answer") {
                                    paragraph(answer, 480).padding(.top, 4).frame(maxWidth: .infinity, alignment: .leading)
                                }.font(.mona(14, 640))
                            }
                        }
                    }
                }
            }
            .padding(.trailing, 12).padding(.top, 2).padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func paragraph(_ text: String, _ weight: CGFloat) -> some View {
        Text(text).font(.mona(size, weight)).lineSpacing(size * 0.04)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled).frame(maxWidth: 760, alignment: .leading)
    }
}
