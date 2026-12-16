import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension Color {
    static let ember=Color(red:0.80,green:0.275,blue:0.14)
    static let navy=Color(red:0.078,green:0.143,blue:0.208)
    static let cream=Color(red:0.977,green:0.967,blue:0.938)
    static let border=Color.secondary.opacity(0.22)
    static var paper:Color{Color(nsColor:NSColor(name:nil){ app in app.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? NSColor(srgbRed:0.092,green:0.105,blue:0.132,alpha:1): NSColor(srgbRed:0.977,green:0.967,blue:0.942,alpha:1)})}
    static var ink:Color{Color(nsColor:NSColor(name:nil){ app in app.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua ? NSColor(srgbRed:0.968,green:0.948,blue:0.91,alpha:1) : NSColor(srgbRed:0.085,green:0.145,blue:0.205,alpha:1)})}
}
extension View {
    func folioTitle(_ size:CGFloat=40)->some View{self.font(.system(size:size,weight:.medium,design:.serif)).tracking(-size*0.038)}
    func eyebrow()->some View{self.font(.system(size:10.5,weight:.bold)).tracking(1.5).textCase(.uppercase)}
    func insetCard(_ pad:CGFloat=16)->some View{self.padding(pad).background(.background.opacity(0.62),in:RoundedRectangle(cornerRadius:15)).overlay(RoundedRectangle(cornerRadius:15).stroke(Color.border))}
}
struct InkButton:ButtonStyle{
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    var small=false
    func makeBody(configuration:Configuration)->some View{
        configuration.label.font(.system(size:small ? 14:17,weight:.semibold)).foregroundStyle(scheme == .dark ? Color.navy:Color.white)
            .padding(.horizontal,small ? 17:22).frame(maxWidth:small ? nil:.infinity,minHeight:small ? 41:55)
            .background(scheme == .dark ? Color.cream : Color.navy,in:RoundedRectangle(cornerRadius:small ? 12:16))
            .opacity(enabled ? (configuration.isPressed ? 0.76:1):0.42)
    }
}
struct BookMark:View {
    var body:some View{
        Canvas{ctx,size in
            var path=Path()
            for i in 0...6{
                let j=abs(i-3)
                let x=CGFloat(i)*size.width/7+size.width/14
                let top=CGFloat([12,8,5,8][j])/34.0
                let end=CGFloat([31,28,25,23][j])/34.0
                path.move(to:.init(x:x,y:size.height*top));path.addLine(to:.init(x:x,y:size.height*end))
            }
            ctx.stroke(path,with:.color(.ember),style:.init(lineWidth:size.width*0.087,lineCap:.round))
        }.frame(width:39,height:34).accessibilityHidden(true)
    }
}
struct Cover:View{
    let seed:String
    let name:String
    let subtitle:String
    var action:(()->Void)?=nil
    var printArt: CGImage? = nil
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
                                        Image(systemName:"play.fill").font(.system(size:15)).foregroundStyle(Color.navy).frame(width:42,height:42).background(.white,in:Circle())
                                        Text("Play sample").font(.system(size:15,weight:.semibold))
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
    @Environment(\.colorScheme) var scheme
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
                    case .library: LibraryPage(vm:vm)
                    }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.frame(minWidth:800,minHeight:628)
        .background(Color.paper.ignoresSafeArea()).foregroundStyle(Color.ink)
        .tint(scheme == .dark ? .orange:.ember)
        .overlay{if dropping{RoundedRectangle(cornerRadius:22).stroke(Color.ember,lineWidth:3).padding(8).allowsHitTesting(false)}}
        .dropDestination(for:URL.self){urls,_ in guard !vm.active,vm.panel==nil,!urls.isEmpty else{return false};vm.accept(urls);return true}isTargeted:{dropping=$0}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)){_ in vm.shutdown()}
        .sheet(item:$vm.panel,onDismiss:{vm.closeAside()}){p in
            switch p{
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
            nav("Studio","plus",vm.page == .create){vm.home()}
            nav("Host Studio","person.2",vm.panel == .shows){vm.shows()}
            nav("Episodes","books.vertical",vm.page == .library || vm.page == .play || vm.page == .script){vm.openEpisodes()}
            Divider().frame(height:22)
            Button(action:{vm.openVoices()}){Label("Voices",systemImage:"waveform").padding(.horizontal,14).frame(height:35).background(.background.opacity(0.6),in:Capsule()).overlay(Capsule().strokeBorder(Color.border))}
                .buttonStyle(.plain).help("Local voices or ElevenLabs")
        }.font(.system(size:14,weight:.medium)).padding(.horizontal,34).frame(height:73).disabled(vm.active)
    }
    func nav(_ label:String,_ image:String,_ selected:Bool,_ action:@escaping ()->Void)->some View{
        Button(action:action){
            Label(label,systemImage:image)
                .foregroundStyle(selected ? Color.ink:Color.ink.opacity(0.72))
                .fontWeight(selected ? .semibold : .medium)
                .padding(.vertical, 9).padding(.horizontal, 12)
                .background(Color.ink.opacity(selected ? 0.075 : 0.001), in: Capsule())
        }
            .buttonStyle(.plain)
    }
}
struct FileStack:View{
    var expanded:Bool
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View{
        HStack(spacing:-20){
            tile(.init(red:1,green:0.81,blue:0.66),"photo.fill",.ember).rotationEffect(.degrees(expanded ? -23:-15)).offset(x:expanded ? -6:0,y:5)
            tile(.cream,"text.alignleft",.navy).zIndex(1).offset(y:-4)
            tile(.navy,"play.rectangle.fill",.white).rotationEffect(.degrees(expanded ? 23:15)).offset(x:expanded ? 6:0,y:5)
        }.accessibilityHidden(true).animation(reduced ? nil:.easeInOut(duration:0.19),value:expanded)
    }
    func tile(_ color:Color,_ glyph:String,_ ink:Color)->some View{
        Image(systemName:glyph).font(.system(size:22,weight:.medium)).foregroundStyle(ink).frame(width:46,height:56).background(color,in:RoundedRectangle(cornerRadius:7)).overlay(RoundedRectangle(cornerRadius:7).stroke(.white,lineWidth:2)).shadow(color:.black.opacity(0.17),radius:3,y:3)
    }
}
struct CreatePage: View {
    @ObservedObject var vm: Studio
    var dropping: Bool
    @FSState private var hovered = false
    @FSState private var editingCover = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @AppStorage("useEleven") private var online = false
    @AppStorage("style") private var mode = "Conversation"
    @AppStorage("solo") private var solo = false
    @AppStorage("review") private var review = false
    @AppStorage("level") private var level = "Everyday"
    private var hasMaterial: Bool { !vm.items.isEmpty }
    private var hostA: String { vm.profile?.hostA ?? "Ellis" }
    private var hostB: String { vm.profile?.hostB ?? "June" }
    private var hosts: String { solo ? hostA : hostA + " & " + hostB }
    private var accent: Color { scheme == .dark ? .init(red: 1, green: 0.55, blue: 0.37) : .ember }
    private var time: String { vm.seconds % 60 == 0 ? "\(vm.seconds / 60) min" : stamp(Double(vm.seconds)) }

    var body: some View {
        GeometryReader { g in
            let compact = g.size.height < 611 || g.size.width < 945
            let gap: CGFloat = compact ? 35 : 67
            let available = g.size.width - gap - (compact ? 62 : 98)
            let w = min(518, available * 0.508, g.size.height - 64)
            HStack(spacing: gap) {
                ZStack {
                    if hasMaterial {
                        Button { editingCover = true } label: {
                            Cover(seed: vm.jacket.key, name: vm.jacketTitle, subtitle: hosts + "   ·   " + time)
                                .overlay(alignment: .topTrailing) {
                                    Label("Edit cover", systemImage: "pencil")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Color.navy)
                                        .padding(.horizontal, 12).padding(.vertical, 8)
                                        .background(Color.cream.opacity(0.84), in: Capsule())
                                        .padding(w * 0.053)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Edit cover and episode title, " + vm.jacketTitle)
                        .popover(isPresented: $editingCover, arrowEdge: .trailing) {
                            JacketEditor(jacket: $vm.jacket, suggestion: Jacket.suggestion(vm.items))
                        }
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else {
                        Cover(seed: "sample", name: "The trouble with averages", subtitle: "·  1:32", action: vm.sample)
                            .transition(.opacity)
                    }
                }
                .frame(width: w, height: w)
                .animation(reduced ? nil : .smooth(duration: 0.43), value: hasMaterial)
                VStack(alignment: .leading, spacing: compact ? 13 : 19) {
                    Text("Make a podcast").folioTitle(compact ? 40 : 49)
                        .lineLimit(1).minimumScaleFactor(0.76)
                    dropZone(compact)
                    duration
                    settings(compact)
                    VStack(spacing: 9) {
                        Button(action: vm.create) {
                            Label(review ? "Write \(vm.titleTime) script" : "Create \(vm.titleTime) podcast", systemImage: review ? "text.alignleft" : "waveform")
                                .lineLimit(1).minimumScaleFactor(0.73)
                        }.buttonStyle(InkButton()).keyboardShortcut(.defaultAction)
                        if !vm.note.isEmpty {
                            Text(vm.note).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                        } else {
                            Label(online ? "ElevenLabs · Your credit allowance applies" : "On this Mac · No credits needed", systemImage: online ? "waveform" : "lock")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                    }
                }.frame(width: min(467, available - w))
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var duration: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How much time do you have?").font(.system(size: 15, weight: .semibold))
            HStack(spacing: 6) {
                ForEach([5, 10, 20, 40], id: \.self) { m in
                    lengthButton("\(m) min", vm.seconds == m * 60) { vm.seconds = m * 60 }
                }
                let other = ![300, 600, 1200, 2400].contains(vm.seconds)
                lengthButton(other ? stamp(Double(vm.seconds)) : "Custom", other) { vm.panel = .time }
            }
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
                            .font(.system(size: 12.5)).foregroundStyle(.secondary)
                    }.lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                }.padding(.horizontal, 13).frame(height: compact ? 53 : 62).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Open Host Studio to build a show from up to ten transcripts")
            Divider().padding(.horizontal, 14)
            Button { vm.panel = .options } label: {
                HStack(spacing: 10) {
                    Image(systemName: "slider.horizontal.3").foregroundStyle(accent).frame(width: 20)
                    Text(mode).fontWeight(.medium).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(level).foregroundStyle(.secondary).lineLimit(1)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                }.padding(.horizontal, 13).frame(height: compact ? 37 : 42).contentShape(Rectangle())
            }.buttonStyle(.plain).font(.system(size: 13.5)).help("Format, focus, listening level and script review")
        }
        .background(Color.ink.opacity(0.035), in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.border.opacity(0.66)))
    }

    private func lengthButton(_ label: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label).font(.system(size: 13.5, weight: on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.83)
                .frame(maxWidth: .infinity, minHeight: 39)
                .foregroundStyle(on ? accent : Color.ink)
                .background(Color.ember.opacity(on ? 0.12 : 0.001), in: RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(on ? accent : Color.border, lineWidth: on ? 1.5 : 1))
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func dropZone(_ compact: Bool) -> some View {
        Button {
            if hasMaterial { vm.panel = .files } else { vm.browse() }
        } label: {
            VStack(spacing: 6) {
                if hasMaterial {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 26, weight: .medium))
                        .foregroundStyle(Color(red: 0.25, green: 0.61, blue: 0.53)).padding(.bottom, 4)
                    Text(vm.items.count == 1 ? vm.items[0].label : "\(vm.items.count) sources added")
                        .font(.system(size: 16, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text("Review, reorder or add more").foregroundStyle(.secondary)
                } else {
                    FileStack(expanded: hovered || dropping).scaleEffect(compact ? 0.84 : 0.96).padding(.bottom, compact ? 0 : 7)
                    Text("Drop a video or book pages").font(.system(size: compact ? 16 : 17, weight: .semibold))
                    Text("Choose files  ·  Paste with ⌘V").foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 13)).padding(.horizontal, 15).frame(maxWidth: .infinity, minHeight: compact ? 127 : 156)
            .background(.background.opacity(0.55), in: RoundedRectangle(cornerRadius: 18))
            .background(accent.opacity(dropping ? 0.18 : 0), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(hovered || dropping ? accent : Color.secondary.opacity(0.5),
                style: StrokeStyle(lineWidth: 1.2, dash: hasMaterial ? [] : [5, 4])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovered = $0 }
        .help("Photos, PDFs, recordings, Word documents or text")
        .background(Button("") { vm.paste() }.keyboardShortcut("v", modifiers: .command)
            .opacity(0).accessibilityHidden(true).disabled(vm.panel != nil || editingCover))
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
            Text(vm.loading).folioTitle(30).multilineTextAlignment(.center)
                .lineLimit(3).minimumScaleFactor(0.77).frame(maxWidth: 650)
                .contentTransition(reduced ? .identity : .opacity)
            if let progress = vm.progress {
                ProgressView(value: progress).frame(width: 298).animation(reduced ? nil : .smooth, value: progress)
            } else {
                ProgressView().controlSize(.small)
            }
            Text("You can use other apps while Folio works.").foregroundStyle(.secondary)
            Button("Cancel", action: vm.stop).keyboardShortcut(.cancelAction).controlSize(.large)
        }.padding()
    }
}
