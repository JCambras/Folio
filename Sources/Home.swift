import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct RootView: View {
    @ObservedObject var vm: Studio
    @FSState private var dropping = false
    /// Where the studio's sheet is folded: what the episode is about on the left, how long it is on the right.
    static let fold: CGFloat = 0.41

    /// The window takes the paper of whatever it shows. An episode keeps its color everywhere.
    private var stock: Stock {
        switch vm.page {
        case .create, .sources: return vm.items.isEmpty ? .canary : .of(vm.jacket.key)
        case .play, .script: return .of(vm.current?.key ?? vm.jacket.key)
        case .ask: return .tomato
        case .bookshelf, .library: return .stone
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Group {
                if vm.active { WorkPage(vm: vm) }
                else {
                    switch vm.page {
                    case .create: CreatePage(vm: vm, dropping: dropping)
                    case .play: PlayerPage(vm: vm, deck: vm.deck)
                    case .script: ScriptPage(vm: vm, deck: vm.deck)
                    case .sources: SourcePage(vm: vm)
                    case .ask: AskFolioPage(vm: vm)
                    case .bookshelf: BookshelfPage(vm: vm)
                    case .library: LibraryPage(vm: vm)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            if vm.docked, let episode = vm.current, !vm.active {
                NowPlayingBar(deck: vm.deck, episode: episode, open: vm.expandPlayer, close: vm.closePlayer)
                    .onSheet(.of(episode.key))
            }
        }
        .frame(minWidth: 800, minHeight: 628)
        .background {
            GeometryReader { geo in
                if vm.active || vm.page == .create {
                    HStack(spacing: 0) {
                        Rectangle().fill(.ground).frame(width: (geo.size.width * Self.fold).rounded())
                        FoldedHalf()
                    }
                } else {
                    Rectangle().fill(.ground)
                }
            }.ignoresSafeArea()
        }
        .overlay {
            if dropping { Rectangle().strokeBorder(.ink, lineWidth: 5).ignoresSafeArea().allowsHitTesting(false) }
        }
        .onSheet(stock)
        .dropDestination(for: URL.self) { urls, _ in
            guard !vm.active, vm.panel == nil, !urls.isEmpty else { return false }
            if vm.page == .bookshelf, urls.count == 1, let photo = urls.first,
               UTType(filenameExtension: photo.pathExtension)?.conforms(to: .image) == true {
                vm.scanShelf(at: photo)
            } else { vm.accept(urls) }
            return true
        } isTargeted: { dropping = $0 }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in vm.shutdown() }
        .sheet(item: $vm.panel) { panel in
            switch panel {
            case .shelfReview: BookReview(vm: vm).onSheet(.stone)
            case .voices: VoiceSettings()
            case .shows: PersonaStudio(selected: $vm.profile, initialFiles: vm.selections)
            default: OtherPanel(vm: vm, panel: panel).onSheet(stock)
            }
        }
        .alert("Folio needs your attention", isPresented: Binding(get: { vm.problem != nil }, set: { if !$0 { vm.problem = nil } })) {
            Button("OK") { vm.problem = nil }
        } message: { Text(vm.problem ?? "") }
    }

    private var header: some View {
        HStack(spacing: 3) {
            Button { vm.home() } label: {
                HStack(spacing: 10) {
                    FoldMark()
                    Text("Folio").font(.mona(25, 800, width: 116)).tracking(-0.5)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help("Back to the studio").accessibilityLabel("Folio, back to the studio")
            Spacer(minLength: 12)
            nav("Studio", vm.page == .create || vm.page == .sources) { vm.home() }
            nav("Bookshelf", vm.page == .bookshelf) { vm.openBookshelf() }
            nav("Ask Folio", vm.page == .ask) { vm.openQuestion() }
            nav("Episodes", vm.page == .library || vm.page == .play || vm.page == .script) { vm.openEpisodes() }
            nav("Hosts", false) { vm.shows() }.help("Shape your hosts with podcast transcripts")
            nav("Voices", false) { vm.openVoices() }.help("Local voices or ElevenLabs")
        }
        .padding(.leading, 32).padding(.trailing, 22).frame(height: 64)
        .opacity(vm.active ? 0.5 : 1).disabled(vm.active)
    }

    private func nav(_ label: String, _ selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.mona(14.5, 640)).lineLimit(1)
                .foregroundStyle(selected ? SheetStyle.ground : .ink)
                .padding(.vertical, 7).padding(.horizontal, 12)
                .background { if selected { RoundedRectangle(cornerRadius: 5).fill(.ink) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).fixedSize()
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct CreatePage: View {
    @ObservedObject var vm: Studio
    var dropping: Bool
    @FSState private var hovered = false
    @FSState private var editingCover = false
    @FocusState private var focusing: Bool
    @AppStorage("useEleven") private var online = false
    @AppStorage("style") private var mode = "Conversation"
    @AppStorage("solo") private var solo = false
    @AppStorage("level") private var level = "Everyday"
    private var hasMaterial: Bool { !vm.items.isEmpty }
    private var producing: Bool { vm.creationMode == .producer }
    private var hostA: String { vm.profile?.hostA ?? "Ellis" }
    private var hostB: String { vm.profile?.hostB ?? "June" }
    private var hosts: String { solo ? hostA : hostA + " & " + hostB }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 590 || geo.size.width < 945
            let left = (geo.size.width * RootView.fold).rounded()
            let margin: CGFloat = compact ? 24 : 30
            HStack(spacing: 0) {
                // Everything fits at the usual sizes. A long plan or a short window can scroll.
                ScrollView {
                    subject(width: left - 32 - margin, compact: compact)
                        .padding(.leading, 32).padding(.trailing, margin)
                        .padding(.top, compact ? 10 : 20).padding(.bottom, compact ? 16 : 24)
                        .frame(minHeight: geo.size.height, alignment: .top)
                }
                .scrollBounceBehavior(.basedOnSize).frame(width: left)
                length(compact: compact)
                    .padding(.horizontal, compact ? 26 : 36)
                    .padding(.top, compact ? 12 : 22).padding(.bottom, compact ? 14 : 20)
                    .frame(width: geo.size.width - left, height: geo.size.height, alignment: .top)
            }
        }
        .background {
            if !focusing && !editingCover && vm.panel == nil {
                Button("") { vm.paste() }.keyboardShortcut("v", modifiers: .command)
                    .opacity(0).accessibilityHidden(true)
            }
        }
        .onChange(of: hasMaterial) { _, added in
            hovered = false
            if !added { focusing = false }
        }
    }

    // MARK: What the episode is about

    private func subject(width: CGFloat, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 13 : 18) {
            if hasMaterial {
                Headline(vm.jacketTitle, size: compact ? 36 : 50, fitting: width, lines: compact ? 2 : 3, width: 96)
                    .help(vm.jacketTitle)
            } else {
                Headline("Make a podcast", size: compact ? 48 : 68, fitting: width, width: 104)
            }
            SheetTabs(title: "Creation mode", options: [(.quick, "Quick Create"), (.producer, "Producer Mode")],
                      selection: $vm.creationMode)
            if let book = vm.selectedBook {
                HStack {
                    Text(book.title).font(.mona(15, 660)).lineLimit(1)
                    Spacer()
                    Button("Remove") { vm.plan(book: nil) }.buttonStyle(WordButton())
                        .accessibilityLabel("Clear selected book")
                }
            }
            if hasMaterial {
                SourceWell(vm: vm, shown: compact ? 1 : 2, asksQuestion: !producing, focusing: $focusing)
                cover(compact)
            } else {
                well(compact)
                if !producing && !vm.question.isEmpty {
                    Button { vm.openQuestion() } label: { Text(vm.question).lineLimit(2).multilineTextAlignment(.leading) }
                        .buttonStyle(WordButton()).help("Change your question")
                }
            }
            if producing { producerPlan }
            else if !hasMaterial {
                if vm.showFirstEpisodeGuide { firstEpisodeGuide }
                else if !vm.docked { sample }
            }
            if hasMaterial || producing { Spacer(minLength: 0) }
            settings(compact)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func well(_ compact: Bool) -> some View {
        let lit = hovered || dropping
        return VStack(alignment: .leading, spacing: compact ? 8 : 11) {
            if vm.priorItems != nil {
                Button("Undo", action: vm.undoMove).buttonStyle(WordButton()).help("Bring back the material you cleared")
            }
            Spacer(minLength: 0)
            Text(dropping ? "Release to add your material" : vm.selectedBook == nil ? "Drop a video or book pages" : "Add pages, video or notes to teach from")
                .font(.mona(compact ? 17 : 20, 740)).tracking(-0.2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: compact ? 13 : 20) {
                Button("Choose files", action: vm.browse).help("Add photos, PDFs, recordings, Word documents or text")
                Button("Paste", action: vm.paste).help("Paste text or a picture (⌘V)")
                Button("Scan shelf", action: vm.scanShelf).help("Read titles from a photo of your bookshelf")
            }.buttonStyle(WordButton(size: compact ? 13.5 : 14.5)).lineLimit(1)
        }
        .padding(compact ? 15 : 21)
        .frame(maxWidth: .infinity, minHeight: 104, maxHeight: vm.showFirstEpisodeGuide && !producing ? 126 : .infinity,
               alignment: .bottomLeading)
        .background { RoundedRectangle(cornerRadius: 5).fill(.ink).opacity(lit ? 0.08 : 0) }
        .overlay {
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(lit ? SheetStyle.ink : .line, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle()).onTapGesture(perform: vm.browse)
        .onHover { hovered = $0 }
    }

    private var sample: some View {
        Button(action: vm.sample) {
            HStack(spacing: 13) {
                Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(.ground).offset(x: 1)
                    .frame(width: 40, height: 40).background(.ink, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("Play the sample").font(.mona(15, 680))
                    Text("The trouble with averages, 1:32").font(.mona(14)).foregroundStyle(.quiet)
                }.lineLimit(1)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var firstEpisodeGuide: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your first episode").subhead(17)
                Spacer()
                Button("Skip", action: vm.skipFirstEpisodeGuide).buttonStyle(WordButton())
                    .accessibilityLabel("Skip first episode guide")
            }
            Text("Choose a PDF or paste your notes. If a page is unreadable, replace it or type the missing text in Sources.")
            Text("Pick a listening time. Fit my time keeps the ending inside it.")
            Text(online ? "To record for free, switch to Mac voices in Voices before you create."
                 : "Create with Mac voices. You don’t need an account. If a script opens, review it and choose Record on Mac.")
            Text(vm.firstEpisodeHelp).foregroundStyle(.quiet)
            Button("Play the sample first", action: vm.sample).buttonStyle(WordButton())
        }
        .font(.mona(14)).fixedSize(horizontal: false, vertical: true)
    }

    private var producerPlan: some View {
        VStack(alignment: .leading, spacing: 13) {
            planField("Central question", $vm.question)
            planField("Opening thesis", $vm.episodePlan.thesis)
            planField("Conclusion", $vm.episodePlan.conclusion)
            Text("Your lines open and close the script. Folio writes any you leave blank from your sources. You’ll review the script before recording.")
                .font(.mona(13.5)).foregroundStyle(.quiet).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func planField(_ title: String, _ value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.mona(13.5, 660))
            TextField("", text: value, axis: .vertical).lineLimit(1...3)
                .sheetField().focused($focusing).accessibilityLabel(title)
        }
    }

    private func cover(_ compact: Bool) -> some View {
        HStack(spacing: 14) {
            CoverStrip(jacket: $vm.jacket, compact: compact)
            Spacer(minLength: 0)
            Button("Rename") { editingCover = true }.buttonStyle(WordButton())
                .help("Edit the episode title and cover color")
                .accessibilityLabel("Edit cover and episode title, " + vm.jacketTitle)
                .popover(isPresented: $editingCover, arrowEdge: .trailing) {
                    JacketEditor(jacket: $vm.jacket, suggestion: Jacket.suggestion(vm.items))
                }
        }
    }

    private func settings(_ compact: Bool) -> some View {
        VStack(spacing: 0) {
            SheetLine()
            Button { vm.shows() } label: {
                HStack(spacing: 13) {
                    HostPair(hostA: hostA, hostB: hostB, solo: solo, size: compact ? 26 : 31)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(hosts).font(.mona(15, 680))
                        Text(vm.profile?.name ?? (compact ? "Shape your hosts" : "Shape your hosts with transcripts"))
                            .font(.mona(14)).foregroundStyle(.quiet)
                    }.lineLimit(1)
                    Spacer(minLength: 4)
                    more
                }.padding(.vertical, compact ? 9 : 12).contentShape(Rectangle())
            }.help("Open Host Studio to build a show from up to ten transcripts")
            SheetLine()
            Button { vm.panel = .options } label: {
                HStack(spacing: 10) {
                    Text(mode).font(.mona(15, 680))
                    Spacer(minLength: 2)
                    Text(level).foregroundStyle(.quiet)
                    more
                }.lineLimit(1).padding(.top, compact ? 10 : 13).padding(.bottom, 2).contentShape(Rectangle())
            }.help("Format, focus, listening level and script review")
        }.buttonStyle(.plain)
    }

    private var more: some View {
        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).accessibilityHidden(true)
    }

    // MARK: How long it is

    private func length(compact: Bool) -> some View {
        let custom = ![300, 600, 1200, 2400].contains(vm.seconds)
        return VStack(alignment: .leading, spacing: compact ? 12 : 17) {
            HStack(alignment: .firstTextBaseline, spacing: 20) {
                Text("Listening time").subhead(compact ? 18 : 20)
                Spacer(minLength: 0)
                Button(custom ? "Change " + stamp(Double(vm.seconds)) : "Custom") { vm.panel = .time }
                    .buttonStyle(WordButton()).help("Type any length, such as 18:30")
                Menu {
                    Button("Fit my time") { vm.flexible = false }
                    Button("Take your time") { vm.offerExtraTime() }
                } label: {
                    Text(vm.flexible ? "Up to " + stamp(vm.target.limit) : "Fit my time")
                        .font(.mona(14.5, 640)).underline().foregroundStyle(.ink).padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .inkMenu().help("Take your time allows 20% extra, up to three more minutes.")
            }.lineLimit(1)
            TimeSheetPicker(seconds: vm.seconds) { vm.changeDuration($0) }
            Button(action: vm.create) {
                Text(vm.requiresScriptReview ? "Write \(vm.titleTime) script" : "Create \(vm.titleTime) podcast")
                    .lineLimit(1).minimumScaleFactor(0.73)
            }.buttonStyle(InkButton()).keyboardShortcut(focusing ? nil : .defaultAction)
            Text(!vm.note.isEmpty ? vm.note : online ? "Recorded with ElevenLabs. Your credit allowance applies." : "Made on this Mac. No credits needed.")
                .font(.mona(14)).foregroundStyle(.quiet).multilineTextAlignment(.center).lineLimit(2)
                .frame(maxWidth: .infinity)
        }
    }
}

struct WorkPage: View {
    @ObservedObject var vm: Studio
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var importing: Bool { vm.page == .create || vm.page == .sources }
    private var title: String { importing ? vm.jacketTitle : (vm.current?.draft.title ?? "Your episode") }
    private var seconds: Int { importing ? vm.seconds : vm.current?.options.seconds ?? vm.seconds }
    private var sections: [SectionDraft] { importing ? [] : vm.script.sections }
    /// The last step checks the finished mix, when every chapter is already recorded.
    private var mixing: Bool { vm.loading.hasPrefix("Checking the final mix") }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 590 || geo.size.width < 945
            let left = (geo.size.width * RootView.fold).rounded()
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 18) {
                    Headline(vm.loading.replacingOccurrences(of: " · ", with: ", "), size: compact ? 40 : 58, fitting: left - 60, lines: 5)
                        .contentTransition(reduced ? .identity : .opacity)
                        .accessibilityAddTraits(.updatesFrequently)
                    if let progress = vm.progress {
                        ProgressView(value: progress).animation(reduced ? nil : .smooth, value: progress)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Spacer(minLength: 0)
                    Text("You can use other apps while Folio works.").foregroundStyle(.quiet)
                    Button("Cancel", action: vm.stop).keyboardShortcut(.cancelAction)
                        .buttonStyle(InkButton(small: true, secondary: true))
                }
                .padding(.leading, 32).padding(.trailing, 28).padding(.top, compact ? 10 : 20).padding(.bottom, 26)
                .frame(width: left, height: geo.size.height, alignment: .topLeading)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline, spacing: 20) {
                        Text(title).subhead(20).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 0)
                        Text(TimeSheet.label(seconds) + " " + TimeSheet.unit(seconds)).font(.mona(15, 640)).fixedSize()
                    }
                    if sections.isEmpty { TimeSheetPicker(seconds: seconds) }
                    else { chapters(compact) }
                }
                .padding(.horizontal, compact ? 26 : 36).padding(.top, compact ? 12 : 22).padding(.bottom, 26)
                .frame(width: geo.size.width - left, height: geo.size.height, alignment: .top)
            }
        }
    }

    /// Each chapter is a strip of the sheet that turns over once its audio is done.
    private func chapters(_ compact: Bool) -> some View {
        let weights = sections.map { section in section.lines.reduce(0) { $0 + $1.text.split(separator: " ").count } }
        let turned = mixing ? sections.map { _ in true } : Fold.turned(weights: weights, progress: vm.progress ?? 0)
        return VStack(spacing: 0) {
            ForEach(sections.indices, id: \.self) { index in
                ZStack {
                    strip(index, compact).background { Rectangle().strokeBorder(.line, lineWidth: 0.75) }
                    strip(index, compact).background(.ground).turnedOver()
                        .modifier(Unfold(open: turned[index] ? 1 : 0, sideways: false))
                        .animation(reduced ? nil : TimeSheetPicker.turn, value: turned[index])
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(sections[index].title).accessibilityValue(turned[index] ? "Recorded" : "Waiting")
            }
        }
    }

    private func strip(_ index: Int, _ compact: Bool) -> some View {
        Text(sections[index].title).font(.mona(compact || sections.count > 6 ? 18 : 26, 780, width: 96)).tracking(-0.4)
            .lineLimit(2).minimumScaleFactor(0.7)
            .padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
