import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension View {
    func folioTitle(_ size:CGFloat=40)->some View{self.font(.system(size:size,weight:.medium,design:.serif)).tracking(-size*0.038)}
    func eyebrow()->some View{self.font(.system(size:10.5,weight:.bold)).tracking(1.5).textCase(.uppercase)}
    func insetCard(_ pad:CGFloat=16)->some View{self.padding(pad).background(Color.panelInk,in:RoundedRectangle(cornerRadius:15)).overlay(RoundedRectangle(cornerRadius:15).stroke(Color.border))}
}
struct BookMark:View {
    var body:some View{
        Canvas{ctx,size in
            let bars: [Color] = [.printInk(0xFB5038), .printInk(0xFF633D), .tangerine,
                                 .printInk(0xFFA526), .tangerine, .printInk(0xFF633D), .printInk(0xFB5038)]
            for (i, bar) in bars.enumerated() {
                let j = abs(i - 3)
                let x = (CGFloat(i) + 0.5) * size.width / 7
                let y = CGFloat([12, 8, 5, 8][j]) * size.height / 34
                let end = CGFloat([31, 28, 25, 23][j]) * size.height / 34
                var line = Path()
                line.move(to: CGPoint(x: x, y: y))
                line.addLine(to: CGPoint(x: x, y: end))
                ctx.stroke(line, with: .color(bar), style: .init(lineWidth: size.width * 0.092, lineCap: .round))
            }
        }.frame(width:39,height:34).accessibilityHidden(true)
    }
}
struct Cover:View{
    let seed:String
    let name:String
    let subtitle:String
    var action:(()->Void)?=nil
    var printArt: CGImage? = nil
    var returning = false
    var body:some View{
        Color.clear.aspectRatio(1,contentMode:.fit)
            .overlay{
                GeometryReader{g in
                    let w=g.size.width
                    ZStack(alignment:.bottomLeading){
                        if let printArt {
                            Image(decorative: printArt, scale: 1).resizable().interpolation(.high)
                        } else {
                            Landscape(seed: seed)
                        }
                        VStack(alignment:.leading,spacing:w*0.04){
                            Label(seed=="sample" ? "Folio Originals":"Folio Studio",systemImage:"waveform").eyebrow().foregroundStyle(Color.navy)
                            Spacer()
                            Group{
                                if seed=="sample" && name=="The trouble with averages" {Text("The trouble\nwith *averages*")}
                                else{Text(name)}
                            }.font(.system(size:w*0.109,weight:.medium,design:.serif)).tracking(-w*0.004).foregroundStyle(.white).lineLimit(3).minimumScaleFactor(0.5).frame(maxWidth:.infinity,alignment:.leading)
                            if let action {
                                Button(action:action){
                                    HStack(spacing:11) {
                                        Image(systemName: returning ? "arrow.up.left.and.arrow.down.right" : "play.fill").font(.system(size:15)).foregroundStyle(Color.navy).frame(width:42,height:42).background(Color.sun,in:Circle())
                                        Text(returning ? "Open player" : "Play sample").font(.system(size:15,weight:.semibold))
                                        Text(subtitle).foregroundStyle(.white.opacity(0.74)).font(.system(size:13))
                                    }
                                }.buttonStyle(.plain).foregroundStyle(.white)
                            }else{Text(subtitle).font(.system(size: max(12, w * 0.033), weight: .medium)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).truncationMode(.middle)}
                        }.padding(w*0.071)
                    }
                }
            }.clipShape(RoundedRectangle(cornerRadius: printArt == nil ? 19 : 0,style:.continuous))
            .shadow(color:.black.opacity(printArt == nil ? 0.14 : 0),radius:15,y:10)
    }
}
struct RootView:View{
    @ObservedObject var vm:Studio
    @FSState private var dropping=false
    var body:some View{
        VStack(spacing:0){
            header
            Divider()
            Group{
                if vm.active{WorkPage(vm:vm)}
                else{
                    switch vm.page{
                    case .create: CreatePage(vm:vm,dropping:dropping)
                    case .play: PlayerPage(vm:vm,deck:vm.deck)
                    case .script: ScriptPage(vm:vm,deck:vm.deck)
                    case .sources: SourcePage(vm:vm)
                    case .ask: AskFolioPage(vm:vm)
                    case .bookshelf: BookshelfPage(vm:vm)
                    case .library: LibraryPage(vm:vm)
                    }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            if vm.docked, let episode = vm.current, !vm.active {
                NowPlayingBar(deck: vm.deck, episode: episode, open: vm.expandPlayer, close: vm.closePlayer)
            }
        }.frame(minWidth:800,minHeight:628)
        .background(Color.paper.ignoresSafeArea()).foregroundStyle(Color.ink)
        .tint(Color.lapis)
        .overlay{if dropping{RoundedRectangle(cornerRadius:22).stroke(Color.lapis,lineWidth:3).padding(8).allowsHitTesting(false)}}
        .dropDestination(for:URL.self){urls,_ in guard !vm.active,vm.panel==nil,!urls.isEmpty else{return false};if vm.page == .bookshelf, urls.count == 1, let photo = urls.first,
                UTType(filenameExtension:photo.pathExtension)?.conforms(to:.image) == true {
                vm.scanShelf(at:photo)
            } else { vm.accept(urls) }
            return true
        }isTargeted:{dropping=$0}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)){_ in vm.shutdown()}
        .sheet(item:$vm.panel,onDismiss:{vm.closeAside()}){p in
            switch p{
            case .shelfReview: BookReview(vm:vm)
            case .voices:VoiceSettings()
            case .shows:PersonaStudio(selected:$vm.profile,initialFiles:vm.selections)
            default:OtherPanel(vm:vm,panel:p)
            }
        }
        .alert("Folio needs your attention",isPresented:Binding(get:{vm.problem != nil},set:{if !$0{vm.problem=nil}})){
            Button("OK"){vm.problem=nil}
        }message:{Text(vm.problem ?? "")}
    }
    var header:some View{
        HStack(spacing:10){
            Button(action:{vm.home()}){
                HStack(spacing:7){BookMark();Text("Folio").folioTitle(33)}
            }.buttonStyle(.plain).help("Back to the studio")
            Spacer()
            nav("Studio","plus",vm.page == .create || vm.page == .sources){vm.home()}
            nav("Bookshelf","books.vertical",vm.page == .bookshelf){vm.openBookshelf()}
            nav("Ask Folio","questionmark.bubble",vm.page == .ask){vm.openQuestion()}
            nav("Episodes","play.rectangle",vm.page == .library || vm.page == .play || vm.page == .script){vm.openEpisodes()}
            Divider().frame(height:22)
            Button(action:{vm.openVoices()}){Label("Voices",systemImage:"waveform").padding(.horizontal,14).frame(height:35).background(Color.panelInk,in:RoundedRectangle(cornerRadius:10)).overlay(RoundedRectangle(cornerRadius:10).strokeBorder(Color.border))}
                .buttonStyle(.plain).help("Local voices or ElevenLabs")
        }.font(.system(size:14,weight:.medium)).padding(.horizontal,34).frame(height:68).disabled(vm.active)
    }
    func nav(_ label:String,_ image:String,_ selected:Bool,_ action:@escaping ()->Void)->some View{
        Button(action:action){
            Label(label,systemImage:image)
                .foregroundStyle(selected ? Color.lapis : Color.captionInk)
                .fontWeight(selected ? .semibold : .medium)
                .padding(.vertical, 9).padding(.horizontal, 9)
                .background(selected ? Color.blueWash : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
            .buttonStyle(.plain)
    }
}
struct FileStack: View {
    var expanded: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var fan: CGFloat { expanded && !reduced ? 7 : 0 }

    var body: some View {
        let tile = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            // Carry the same sun and mountain silhouette into the small photo.
            ZStack(alignment: .topLeading) {
                Color.tangerine
                Circle().fill(Color.sun).frame(width: 19).offset(x: 6, y: 8)
                Path { path in
                    path.move(to: .init(x: 0, y: 37))
                    path.addLine(to: .init(x: 13, y: 26))
                    path.addLine(to: .init(x: 22, y: 34))
                    path.addLine(to: .init(x: 37, y: 17))
                    path.addLine(to: .init(x: 48, y: 28))
                    path.addLine(to: .init(x: 48, y: 56))
                    path.addLine(to: .init(x: 0, y: 56))
                    path.closeSubpath()
                }.fill(Color.navy)
            }
            .frame(width: 46, height: 54).clipShape(tile).overlay(tile.strokeBorder(.white, lineWidth: 2))
            .rotationEffect(.degrees(-17 - fan)).offset(x: -32 - fan, y: 3)
            Image(systemName: "play.fill").font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white).offset(x: 3).frame(width: 46, height: 54)
                .background(Color.cobalt, in: tile).overlay(tile.strokeBorder(.white, lineWidth: 2))
                .rotationEffect(.degrees(17 + fan)).offset(x: 32 + fan, y: 3)
            VStack(alignment: .leading, spacing: 4) {
                Rectangle().fill(Color.tangerine).frame(width: 17, height: 5).padding(.bottom, 2)
                ForEach(0..<4, id: \.self) { i in
                    Capsule().fill(Color.navy).frame(width: i == 3 ? 18 : 28, height: 2)
                }
            }
            .frame(width: 46, height: 55).background(.white, in: tile)
            .shadow(color: Color.navy.opacity(0.15), radius: 3, y: 1).offset(y: -3 - fan * 0.45)
        }
        .frame(width: 118, height: 56)
        .background {
            HStack(spacing: 132) {
                echo
                echo.scaleEffect(x: -1, y: 1)
            }.fixedSize().offset(y: 2)
        }
        .shadow(color: Color.navy.opacity(0.16), radius: 4, y: 3)
        .accessibilityHidden(true)
        .animation(reduced ? nil : .easeInOut(duration: 0.19), value: expanded)
    }
}
private extension FileStack {
    var echo: some View {
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { i in
                let heights: [CGFloat] = [4, 10, 19, 9, 26, 16, 6]
                Capsule().fill(Color.lapis.opacity(0.24 + 0.06 * Double(i)))
                    .frame(width: 3, height: heights[i] * (expanded && !reduced ? 1.36 : 1))
            }
        }
    }
}

struct CreatePage: View {
    @ObservedObject var vm: Studio
    var dropping: Bool
    @FSState private var hovered = false
    @FSState private var editingCover = false
    @FocusState private var focusing: Bool
    @Namespace private var durations
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("useEleven") private var online = false
    @AppStorage("style") private var mode = "Conversation"
    @AppStorage("solo") private var solo = false
    @AppStorage("level") private var level = "Everyday"
    private var hasMaterial: Bool { !vm.items.isEmpty }
    private var hostA: String { vm.profile?.hostA ?? "Ellis" }
    private var hostB: String { vm.profile?.hostB ?? "June" }
    private var hosts: String { solo ? hostA : hostA + " & " + hostB }
    private var time: String { vm.seconds % 60 == 0 ? "\(vm.seconds / 60) min" : stamp(Double(vm.seconds)) }

    var body: some View {
        GeometryReader { g in
            let compact = g.size.height < 611 || g.size.width < 945
            let gap: CGFloat = compact ? 35 : 67
            let available = g.size.width - gap - (compact ? 62 : 98)
            let w = min(518, available * 0.508, g.size.height - (hasMaterial ? 88 : 50))
            HStack(spacing: gap) {
                Group {
                    if vm.creationMode == .producer {
                        producerPlan
                    } else {
                        jacket(size: w, compact: compact)
                    }
                }
                .frame(width: w)
                .animation(reduced ? nil : .smooth(duration: 0.32), value: hasMaterial)
                VStack(alignment: .leading, spacing: compact ? 10 : 16) {
                    VStack(alignment:.leading, spacing:3) {
                        Text("Make a podcast").folioTitle(compact ? 37 : 48)
                        Picker("Creation mode", selection: $vm.creationMode) {
                            Text("Quick Create").tag(CreationMode.quick)
                            Text("Producer Mode").tag(CreationMode.producer)
                        }.labelsHidden().pickerStyle(.segmented)
                    }
                        .lineLimit(1).minimumScaleFactor(0.76)
                    if let book = vm.selectedBook {
                        HStack {
                            Label(book.title, systemImage:"book.closed.fill").lineLimit(1).fontWeight(.semibold)
                            Spacer()
                            Button { vm.plan(book:nil) } label: { Image(systemName:"xmark.circle.fill") }
                                .buttonStyle(.plain).accessibilityLabel("Clear selected book")
                        }.foregroundStyle(Color.lagoon).font(.system(size:14))
                    }
                    material(compact)
                    if !hasMaterial && !vm.question.isEmpty {
                        Button { vm.openQuestion() } label: {
                            Label(vm.question,systemImage:"questionmark.bubble").lineLimit(1)
                        }.buttonStyle(.plain).foregroundStyle(Color.lapis).font(.callout)
                    }
                    duration
                    settings(compact)
                    VStack(spacing: 9) {
                        Button(action: vm.create) {
                            Label(vm.requiresScriptReview ? "Write \(vm.titleTime) script" : "Create \(vm.titleTime) podcast", systemImage: vm.requiresScriptReview ? "text.alignleft" : "waveform")
                                .lineLimit(1).minimumScaleFactor(0.73)
                        }.buttonStyle(InkButton()).keyboardShortcut(focusing ? nil : .defaultAction)
                        if !vm.note.isEmpty {
                            Text(vm.note).font(.callout).foregroundStyle(Color.captionInk).lineLimit(2)
                        } else {
                            Label(online ? "ElevenLabs · Your credit allowance applies" : "On this Mac · No credits needed", systemImage: online ? "waveform" : "lock")
                                .font(.system(size: 12)).foregroundStyle(Color.captionInk)
                        }
                    }
                }.frame(width: min(467, available - w))
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var producerPlan: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("Episode plan").folioTitle(27)
                Spacer()
                if hasMaterial {
                    Button("Edit cover") { editingCover = true }
                        .popover(isPresented: $editingCover) {
                            JacketEditor(jacket: $vm.jacket, suggestion: Jacket.suggestion(vm.items))
                        }
                }
            }
            Text("Your lines open and close the script. Leave fields blank for Folio to write from your sources.")
                .font(.callout).foregroundStyle(Color.captionInk).fixedSize(horizontal: false, vertical: true)
            planField("Central question", $vm.question)
            planField("Opening thesis", $vm.episodePlan.thesis)
            planField("Conclusion", $vm.episodePlan.conclusion)
            Label("Review the script before recording.", systemImage: "text.alignleft")
                .font(.callout).foregroundStyle(Color.lagoon)
        }.insetCard(20)
    }

    private func planField(_ title: String, _ value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).fontWeight(.medium)
            TextField(title, text: value, axis: .vertical)
                .textFieldStyle(.roundedBorder).lineLimit(2...3).focused($focusing)
        }
    }

    @ViewBuilder
    private func jacket(size: CGFloat, compact: Bool) -> some View {
        if hasMaterial {
            VStack(spacing: compact ? 16 : 21) {
                Button { editingCover = true } label: {
                    Cover(seed: vm.jacket.key, name: vm.jacketTitle, subtitle: hosts + "   ·   " + time)
                        .frame(width: size, height: size)
                        .overlay(alignment: .topTrailing) {
                            Label("Edit cover", systemImage: "pencil")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.navy)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Color.cream.opacity(0.91), in: Capsule())
                                .padding(size * 0.053)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit cover and episode title, " + vm.jacketTitle)
                .popover(isPresented: $editingCover, arrowEdge: .trailing) {
                    JacketEditor(jacket: $vm.jacket, suggestion: Jacket.suggestion(vm.items))
                }
                CoverStrip(jacket: $vm.jacket, compact: compact)
            }.transition(.opacity)
        } else if vm.docked, let episode = vm.current {
            Cover(seed: episode.key, name: episode.draft.title, subtitle: "·  " + stamp(episode.duration),
                  action: vm.expandPlayer, returning: true).frame(width: size, height: size)
        } else if vm.showFirstEpisodeGuide {
            firstEpisodeGuide
        } else {
            Cover(seed: "sample", name: "The trouble with averages", subtitle: "·  1:32", action: vm.sample)
                .frame(width: size, height: size).transition(.opacity)
        }
    }

    private var firstEpisodeGuide: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Your first episode").folioTitle(27)
                Spacer()
                Button("Skip", action: vm.skipFirstEpisodeGuide)
                    .accessibilityLabel("Skip first episode guide")
            }
            Label("Choose a PDF or paste your meeting notes. If a page is unreadable, replace it or type the missing text in Sources.", systemImage: "doc.text")
            Label("Choose your listening time. Fit my time keeps the ending inside that window.", systemImage: "clock")
            Label(online
                  ? "For free local recording, switch to Mac voices in Voices before creating."
                  : "Create with Mac voices, no account needed. If a script opens, review it and choose Record on Mac. Playback starts when ready.",
                  systemImage: "headphones")
            Text(vm.firstEpisodeHelp).font(.callout).foregroundStyle(Color.captionInk)
            Divider()
            Button(action: vm.sample) {
                Label("Play demo · The trouble with averages", systemImage: "play.circle.fill")
            }.buttonStyle(.link)
        }
        .font(.system(size: 14))
        .fixedSize(horizontal: false, vertical: true)
        .insetCard(20)
    }

    private var duration: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Listening time").font(.system(size: 15, weight: .semibold))
                Spacer()
                Menu {
                    Button("Fit my time") { vm.flexible = false }
                    Button("Take your time") { vm.offerExtraTime() }
                } label: {
                    Text(vm.flexible ? "Up to " + stamp(vm.target.limit) : "Fit my time")
                        .font(.system(size:13, weight:.semibold)).foregroundStyle(Color.lagoon)
                }.menuStyle(.borderlessButton).fixedSize()
                .help("Take your time allows 20% extra, up to three more minutes.")
            }
            HStack(spacing: 2) {
                ForEach([5, 10, 20, 40], id: \.self) { m in
                    lengthButton("\(m) min", vm.seconds == m * 60) { vm.changeDuration(m * 60) }
                }
                let other = ![300, 600, 1200, 2400].contains(vm.seconds)
                lengthButton(other ? stamp(Double(vm.seconds)) : "Custom", other) { vm.panel = .time }
            }
            .padding(4)
            .background(Color.panelInk, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.border))
            .animation(reduced ? nil : .snappy(duration: 0.23), value: vm.seconds)
        }
    }

    private func settings(_ compact: Bool) -> some View {
        VStack(spacing: 0) {
            Button { vm.shows() } label: {
                HStack(spacing: 11) {
                    HostPair(hostA: hostA, hostB: hostB, solo: solo, size: compact ? 29 : 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(hosts).font(.system(size: 15, weight: .semibold))
                        Text(vm.profile?.name ?? (compact ? "Customize hosts" : "Shape your hosts with transcripts"))
                            .font(.system(size: 12.5)).foregroundStyle(Color.captionInk)
                    }.lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Color.captionInk)
                }.padding(.horizontal, 13).frame(height: compact ? 53 : 62).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Open Host Studio to build a show from up to ten transcripts")
            Divider().padding(.horizontal, 14)
            Button { vm.panel = .options } label: {
                HStack(spacing: 10) {
                    Image(systemName: "slider.horizontal.3").foregroundStyle(Color.lapis).frame(width: 20)
                    Text(mode).fontWeight(.medium).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(level).foregroundStyle(Color.captionInk).lineLimit(1)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Color.captionInk)
                }.padding(.horizontal, 13).frame(height: compact ? 37 : 42).contentShape(Rectangle())
            }.buttonStyle(.plain).font(.system(size: 13.5)).help("Format, focus, listening level and script review")
        }
        .background(Color.panelInk, in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.border))
    }

    private func lengthButton(_ label: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.system(size: 13.5, weight: on ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.83)
                .frame(maxWidth: .infinity, minHeight: 35)
                .foregroundStyle(on ? Color.white : Color.ink)
                .background {
                    if on {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.cobalt)
                            .matchedGeometryEffect(id: "time", in: durations)
                    }
                }
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func material(_ compact: Bool) -> some View {
        Group {
            if let first = vm.items.first {
                SourceWell(vm: vm, first: first, compact: compact, focusing: $focusing)
            } else {
                VStack(spacing: 6) {
                    Button(action: vm.browse) {
                        VStack(spacing: compact ? 7 : 13) {
                            FileStack(expanded: hovered || dropping)
                                .scaleEffect(compact ? 0.79 : 0.96)
                            Text(dropping ? "Release to add your material" : vm.selectedBook == nil ? "Drop a video or book pages" : "Add pages, video or notes to teach from")
                                .font(.system(size: compact ? 16 : 17, weight: .semibold))
                        }.frame(maxWidth: .infinity).contentShape(Rectangle())
                    }.help("Add photos, PDFs, recordings, Word documents or text")
                    HStack(spacing: 9) {
                        Button("Choose files", action: vm.browse)
                        Text("·").foregroundStyle(Color.captionInk)
                        Button("Paste ⌘V", action: vm.paste)
                        Text("·").foregroundStyle(Color.captionInk)
                        Button("Scan shelf", action: vm.scanShelf)
                    }
                    .foregroundStyle(Color.lapis)
                    .font(.system(size: 13, weight: .semibold))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    RoundedRectangle(cornerRadius: 18).fill(Color.blueWash)
                        .onTapGesture(perform: vm.browse)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 18)
                        .strokeBorder(Color.lapis.opacity(hovered || dropping ? 0.95 : 0.55),
                                      style: StrokeStyle(lineWidth: hovered || dropping ? 1.7 : 1.15, dash: [6, 4]))
                        .allowsHitTesting(false)
                }
                .onHover { hovered = $0 }
            }
        }
        .frame(height: compact ? 122 : 154)
        .onChange(of: hasMaterial) { _, added in
            hovered = false
            if !added { focusing = false }
        }
        .overlay {
            if dropping {
                RoundedRectangle(cornerRadius: 18).fill(Color.lapis.opacity(0.12)).allowsHitTesting(false)
            }
        }
        .background {
            if !focusing && !editingCover && vm.panel == nil {
                Button("") { vm.paste() }.keyboardShortcut("v", modifiers: .command)
                    .opacity(0).accessibilityHidden(true)
            }
        }
    }
}

struct WorkPage: View {
    @ObservedObject var vm: Studio
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var importing: Bool { vm.page == .create || vm.page == .sources }
    private var art: String { importing ? vm.jacket.key : (vm.current?.key ?? vm.jacket.key) }
    private var title: String { importing ? vm.jacketTitle : (vm.current?.draft.title ?? "Your episode") }

    var body: some View {
        VStack(spacing: 22) {
            Landscape(seed: art)
                .frame(width: 209, height: 209)
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    Text(title).font(.system(size: 22, weight: .medium, design: .serif))
                        .lineLimit(3).minimumScaleFactor(0.63).foregroundStyle(.white)
                        .padding(15).frame(width: 209, alignment: .leading)
                }
                .shadow(color: Color.black.opacity(0.16), radius: 11, y: 7)
            Text(vm.loading).folioHeading(30).multilineTextAlignment(.center)
                .lineLimit(3).minimumScaleFactor(0.77).frame(maxWidth: 650)
                .contentTransition(reduced ? .identity : .opacity)
            if let progress = vm.progress {
                ProgressView(value: progress).frame(width: 298).animation(reduced ? nil : .smooth, value: progress)
            } else {
                ProgressView().controlSize(.small)
            }
            Text("You can use other apps while Folio works.").foregroundStyle(Color.captionInk)
            Button("Cancel", action: vm.stop).keyboardShortcut(.cancelAction).controlSize(.large)
        }.padding()
    }
}
