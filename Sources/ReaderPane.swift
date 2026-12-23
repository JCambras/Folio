import SwiftUI

struct ReaderPane: View {
    let episode: Episode
    let current: Int
    let deck: Deck
    @Binding var tab: ReaderTab
    @Binding var browsing: Int?
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @AppStorage("readerSize") private var textSize = 17.0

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
        Label(message, systemImage:"doc.badge.ellipsis")
            .font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal:false, vertical:true).textSelection(.enabled)
            .frame(maxWidth:.infinity, alignment:.leading)
    }

    var body: some View {
        GeometryReader { geo in
            let narrow = geo.size.width < 470
            VStack(alignment: .leading, spacing: 0) {
                tabs(narrow)
                if let message = coverageNotice {
                    // Keep the disclosure visible even while the transcript follows playback.
                    ViewThatFits(in: .vertical) {
                        coverageLabel(message)
                        ScrollView { coverageLabel(message) }
                    }
                    .frame(maxHeight:72, alignment:.top)
                    .padding(.top, 8)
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
                                             chapter: chapter, current: current,
                                             showSource: { tab = .sources })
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
                    Text("Chapters").folioTitle(31).padding(.vertical, 20)
                    ChapterList(episode: episode, current: current, deck: deck) { id in
                        browsing = id == current ? nil : id
                        tab = .sources
                    }
                case .guide:
                    ReaderGuide(draft: episode.draft, size: textSize)
                }
                footer
            }
            .frame(maxWidth: 700)
            .padding(.horizontal, narrow ? 17 : 30)
            .padding(.top, geo.size.height < 605 ? 12 : 20)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func tabs(_ narrow: Bool) -> some View {
        HStack(spacing: narrow ? 12 : 21) {
            ForEach(ReaderTab.allCases, id: \.self) { item in
                Button {
                    if item == .chapters || item == .guide { browsing = nil }
                    tab = item
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: narrow ? 13 : 14, weight: .semibold))
                        .foregroundStyle(item == tab ? Color.lapis : Color.captionInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(height: 40)
                        .contentShape(Rectangle())
                        .overlay(alignment: .bottom) {
                            if item == tab { Capsule().fill(Color.lapis).frame(height: 2) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item == tab ? .isSelected : [])
            }
            Spacer(minLength: 0)
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 25, height: 25)
                    .background(Color.ink.opacity(0.075), in: Circle())
            }
            .buttonStyle(.plain)
            .help("Hide reader")
            .accessibilityLabel("Hide reader")
        }
        .background(alignment: .bottom) { Divider() }
    }

    private var chapterHeader: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Text("Chapter \(chapter + 1) of \(episode.draft.sections.count)").eyebrow()
                    .foregroundStyle(Color.lapis)
                Spacer()
                if episode.marks.indices.contains(chapter) {
                    Button {
                        let time = episode.marks[chapter]
                        browsing = nil
                        deck.seek(time)
                        deck.play()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "play.fill").font(.system(size: 9))
                            Text(stamp(episode.marks[chapter])).monospacedDigit()
                        }.padding(.horizontal, 9).frame(height: 24)
                            .background(Color.ink.opacity(0.065), in: Capsule())
                    }
                    .accessibilityLabel("Play this chapter from \(stamp(episode.marks[chapter]))")
                    .help("Play from the start of this chapter")
                }
                if episode.draft.sections.count > 1 {
                    Button { browsing = chapter - 1 } label: { Image(systemName: "chevron.left").frame(width: 21, height: 25) }
                        .disabled(chapter == 0)
                        .accessibilityLabel("Read previous chapter")
                        .help("Read previous chapter")
                    Button { browsing = chapter + 1 } label: { Image(systemName: "chevron.right").frame(width: 21, height: 25) }
                        .disabled(chapter + 1 >= episode.draft.sections.count)
                        .accessibilityLabel("Read next chapter")
                        .help("Read next chapter")
                }
            }
            .font(.system(size: 12, weight: .medium))
            .buttonStyle(.plain)
            Text(episode.draft.sections[chapter].title)
                .folioTitle(31).lineLimit(3).minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(episode.draft.sections[chapter].title)
        }
        .padding(.vertical, 17)
    }

    private var footer: some View {
        HStack(spacing: 9) {
            if tab == .transcript || tab == .sources {
                Button {
                    withAnimation(reducedMotion ? nil : .easeOut(duration: 0.17)) {
                        browsing = browsing == nil ? current : nil
                    }
                } label: {
                    Label(browsing == nil ? "Following audio" : "Follow audio",
                          systemImage: browsing == nil ? "waveform" : "arrow.uturn.backward")
                        .foregroundStyle(browsing == nil ? Color.ink.opacity(0.74) : Color.lapis)
                }
                .help(browsing == nil ? "Pause automatic scrolling" : "Return to the audio and follow along")
                .accessibilityAddTraits(browsing == nil ? .isSelected : [])
            } else if tab == .chapters {
                Text(episode.voiceNote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if tab != .chapters {
                Button { textSize = max(14, textSize - 1) } label: {
                    Image(systemName: "textformat.size.smaller").frame(width: 25, height: 24)
                }.accessibilityLabel("Smaller text").help("Smaller text").disabled(textSize <= 14)
                Button { textSize = min(25, textSize + 1) } label: {
                    Image(systemName: "textformat.size.larger").frame(width: 25, height: 24)
                }.accessibilityLabel("Larger text").help("Larger text").disabled(textSize >= 25)
            }
        }
        .buttonStyle(.plain)
        .font(.system(size: 13, weight: .medium))
        .padding(.top, 10)
        .overlay(alignment: .top) { Divider() }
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
    let showSource: () -> Void
    @FSState private var turns = [Double]()
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        let reading = chapter == current ? turns.lastIndex(where: { $0 <= deck.elapsed }) : nil
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    ForEach(section.lines.indices, id: \.self) { row in
                        turn(row, active: reading == row).id(row)
                    }
                    Button(action: showSource) {
                        Label("Read the source", systemImage: "text.book.closed")
                            .font(.system(size: 14, weight: .medium))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.trailing, 11)
                .padding(.vertical, 6)
                .padding(.bottom, 12)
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
        let color = line.host == 1 ? Color.lagoon : Color.ember
        return HStack(alignment: .top, spacing: 13) {
            Button {
                guard turns.indices.contains(row) else { return }
                browsing = nil
                deck.seek(turns[row])
                deck.play()
            } label: {
                ZStack {
                    if active {
                        Circle().fill(color)
                        Image(systemName: "waveform").font(.system(size: 15, weight: .medium)).foregroundStyle(Color.paper)
                    } else {
                        HostEmblem(name: name, first: line.host != 1)
                    }
                }.frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .help("Play near this turn by \(name). Speaker timing is estimated.")
            .accessibilityLabel("Play near this turn by \(name)")
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.system(size: 14, weight: .semibold)).foregroundStyle(color)
                Text(line.text).font(.system(size: size, design: .serif)).lineSpacing(size * 0.27)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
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
                VStack(spacing: 5) {
                    ForEach(episode.draft.sections.indices, id: \.self) { i in
                        if episode.marks.indices.contains(i) {
                            HStack(spacing: 8) {
                                Button {
                                    deck.seek(episode.marks[i])
                                    deck.play()
                                } label: {
                                    HStack(spacing: 12) {
                                        Text(stamp(episode.marks[i])).font(.system(size: 12).monospacedDigit())
                                            .foregroundStyle(.secondary).frame(width: 49, alignment: .leading)
                                        Text(episode.draft.sections[i].title)
                                            .font(.system(size: 15, weight: i == current ? .semibold : .regular))
                                            .multilineTextAlignment(.leading)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer()
                                        if current == i {
                                            Image(systemName: "waveform").foregroundStyle(Color.lapis)
                                        }
                                    }
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .accessibilityAddTraits(i == current ? .isSelected : [])
                                Button { showSource(i) } label: {
                                    Image(systemName: "text.book.closed").foregroundStyle(.secondary).frame(width: 28, height: 32)
                                }.help("Read the source for this chapter").accessibilityLabel("Read source")
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal, 11)
                            .background(i == current ? Color.blueWash : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                            .id(i)
                        }
                    }
                    if let note = episode.timeNote {
                        Text(note).font(.callout).foregroundStyle(.secondary).padding(.vertical, 13)
                    }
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
            LazyVStack(alignment: .leading, spacing: 16) {
                if references?.isEmpty == true {
                    Text("No exact match for this chapter. Showing all episode sources.").foregroundStyle(.secondary)
                }
                let selected = references?.isEmpty == true ? pieces : (references ?? [])
                ForEach(selected.indices, id: \.self) { i in
                    if i > 0 { Divider() }
                    Label(selected[i].label, systemImage: "text.book.closed")
                        .font(.system(size: 14, weight: .semibold))
                        .textSelection(.enabled)
                    Text(selected[i].text)
                        .font(.system(size: size, design: .serif)).lineSpacing(size * 0.32)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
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
            VStack(alignment: .leading, spacing: 19) {
                Text("What to remember").folioTitle(29)
                ForEach(draft.takeaways.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(String(format: "%02d", i + 1)).font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                        paragraph(draft.takeaways[i])
                    }
                }
                if !draft.quiz.isEmpty {
                    Divider()
                    Text("Check yourself").folioTitle(29)
                    ForEach(draft.quiz.indices, id: \.self) { i in
                        let q = ReaderIndex.question(draft.quiz[i])
                        VStack(alignment: .leading, spacing: 8) {
                            paragraph(q.prompt)
                            if let answer = q.answer {
                                DisclosureGroup("Answer") {
                                    paragraph(answer).padding(.top, 6).frame(maxWidth: .infinity, alignment: .leading)
                                }.font(.system(size: 13, weight: .medium))
                            }
                        }
                    }
                }
            }
            .padding(.trailing, 12)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).font(.system(size: size, design: .serif)).lineSpacing(size * 0.27)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}
