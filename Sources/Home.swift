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
    var body:some View{
        Color.clear.aspectRatio(1,contentMode:.fit)
            .overlay{
                GeometryReader{g in
                    let w=g.size.width
                    ZStack(alignment:.bottomLeading){
                        Landscape(seed:seed)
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
                            }else{Text(subtitle).foregroundStyle(.white.opacity(0.85)).lineLimit(1)}
                        }.padding(w*0.071)
                    }
                }
            }.clipShape(RoundedRectangle(cornerRadius:19,style:.continuous))
            .shadow(color:.black.opacity(0.14),radius:15,y:10)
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
        HStack(spacing:22){
            Button(action:{vm.home()}){
                HStack(spacing:7){BookMark();Text("Folio").folioTitle(33)}
            }.buttonStyle(.plain).help("Back to the studio")
            Spacer()
            nav("Studio","plus",vm.page == .create){vm.home()}
            nav("Episodes","books.vertical",vm.page == .library){vm.openEpisodes()}
            Divider().frame(height:22)
            Button(action:{vm.openVoices()}){Label("Voices",systemImage:"waveform").padding(.horizontal,14).frame(height:35).background(.background.opacity(0.6),in:Capsule()).overlay(Capsule().stroke(Color.border))}
                .buttonStyle(.plain).help("Local voices or ElevenLabs")
        }.font(.system(size:14,weight:.medium)).padding(.horizontal,34).frame(height:73).disabled(vm.active)
    }
    func nav(_ label:String,_ image:String,_ selected:Bool,_ action:@escaping ()->Void)->some View{
        Button(action:action){Label(label,systemImage:image).foregroundStyle(selected ? Color.ink:Color.secondary).padding(.vertical,8)}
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
struct CreatePage:View{
    @ObservedObject var vm:Studio
    var dropping:Bool
    @FSState private var hovered=false
    @AppStorage("useEleven") var online=false
    @AppStorage("style") var mode="Conversation"
    @AppStorage("solo") var solo=false
    @AppStorage("voiceALabel") var a=""
    @AppStorage("voiceBLabel") var b=""
    var body:some View{
        GeometryReader{g in
            let compact=g.size.height<610 || g.size.width<935
            let gap:CGFloat=compact ? 38:72
            let w=min(510,(g.size.width-(compact ? 68:100)-gap)*0.5,g.size.height-55)
            HStack(spacing:gap){
                Cover(seed:"sample",name:"The trouble with averages",subtitle:"·  1:32",action:vm.sample).frame(width:w,height:w)
                VStack(alignment:.leading,spacing:compact ? 13:18){
                    Text("Make a podcast").folioTitle(compact ? 41:51).lineLimit(1).minimumScaleFactor(0.75)
                    dropZone(compact)
                    VStack(alignment:.leading,spacing:9){
                        Text("How much time do you have?").font(.system(size:15,weight:.semibold))
                        HStack(spacing:6){
                            ForEach([5,10,20,40],id:\.self){m in lengthButton("\(m) min",vm.seconds==m*60){vm.seconds=m*60}}
                            let other = ![300,600,1200,2400].contains(vm.seconds)
                            lengthButton(other ? stamp(Double(vm.seconds)):"Custom",other){vm.panel = .time}
                        }
                    }
                    VStack(spacing:6){
                        row("slider.horizontal.3",online ? (solo ? a:a+" & "+b)+" · "+mode : (solo ? "Solo":"Mac voices")+" · "+mode,highlight:false){vm.panel = .options}
                        row("person.2",vm.profile?.name ?? "Create personas",highlight:true){vm.shows()}
                    }
                    VStack(spacing:8){
                        Button{vm.create()}label:{Label("Create \(vm.titleTime) podcast",systemImage:"waveform").lineLimit(1).minimumScaleFactor(0.7)}
                            .buttonStyle(InkButton()).keyboardShortcut(.defaultAction)
                        if !vm.note.isEmpty{Text(vm.note).font(.caption).foregroundStyle(.secondary).lineLimit(2)}
                        else{Text(online ? "ElevenLabs · Your credit allowance applies":"On this Mac · No credits needed").font(.caption).foregroundStyle(.secondary)}
                    }
                }.frame(width:min(466,g.size.width-w-gap-(compact ? 68:100)))
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }
    }
    func row(_ symbol:String,_ text:String,highlight:Bool,action:@escaping ()->Void)->some View{
        Button(action:action){
            HStack{Image(systemName:symbol).foregroundStyle(highlight ? Color.ember:Color.secondary).frame(width:21)
                Text(text).lineLimit(1)
                Spacer()
                if highlight && vm.profile==nil{Text("From transcripts").foregroundStyle(.secondary).font(.caption)}
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal,10).frame(height:35).background(Color.secondary.opacity(highlight ? 0.085:0.001),in:RoundedRectangle(cornerRadius:10))
        }.buttonStyle(.plain).font(.system(size:14,weight:.medium))
    }
    func lengthButton(_ label:String,_ on:Bool,_ action:@escaping ()->Void)->some View{
        Button(action:action){
            Text(label).font(.system(size:13.5,weight:on ? .semibold:.regular)).lineLimit(1).minimumScaleFactor(0.83).frame(maxWidth:.infinity,minHeight:39)
                .background(Color.ember.opacity(on ? 0.11:0.001),in:RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).stroke(on ? Color.ember:Color.border,lineWidth:on ? 1.5:1))
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected:[])
    }
    func dropZone(_ compact:Bool)->some View{
        Button{if vm.items.isEmpty{vm.browse()}else{vm.panel = .files}}label:{
            VStack(spacing:6){
                if vm.items.isEmpty{
                    FileStack(expanded:hovered || dropping).padding(.bottom,8)
                    Text("Drop a video or book pages").font(.system(size:17,weight:.semibold))
                    Text("Choose files  ·  Paste with ⌘V").foregroundStyle(.secondary)
                }else{
                    Image(systemName:"waveform").font(.system(size:34)).foregroundStyle(Color.ember)
                    Text(vm.items.count==1 ? vm.items[0].label:"\(vm.items.count) files ready").font(.system(size:17,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                    Text("Review files or add more").foregroundStyle(.secondary)
                }
            }.padding(.horizontal,15).frame(maxWidth:.infinity,minHeight:compact ? 142:168)
                .background(.background.opacity(0.66),in:RoundedRectangle(cornerRadius:18))
                .overlay(RoundedRectangle(cornerRadius:18).stroke(hovered || dropping ? Color.ember : Color.secondary.opacity(0.52),style:StrokeStyle(lineWidth:1.2,dash:[5,4])))
        }.buttonStyle(.plain).onHover{hovered=$0}.help("Photos, PDFs, recordings, Word documents or text").background(Button(""){vm.paste()}.keyboardShortcut("v",modifiers:.command).opacity(0).accessibilityHidden(true).disabled(vm.panel != nil))
    }
}
struct WorkPage:View {
    @ObservedObject var vm:Studio
    var body:some View{
        VStack(spacing:22){
            Image(systemName:"waveform").font(.system(size:42)).foregroundStyle(Color.ember)
            Text(vm.loading).folioTitle(30).multilineTextAlignment(.center).lineLimit(3).frame(maxWidth:640)
            if let progress=vm.progress{ProgressView(value:progress).frame(width:300)}else{ProgressView().controlSize(.small)}
            Text("You can use other apps while Folio works.").foregroundStyle(.secondary)
            Button("Cancel",action:vm.stop).keyboardShortcut(.cancelAction).controlSize(.large)
        }.padding()
    }
}
struct LibraryPage:View {
    @ObservedObject var vm:Studio
    var body:some View{
        VStack(alignment:.leading,spacing:22){
            HStack{Text("Episodes").folioTitle();Spacer();Button("New episode",action:vm.home).buttonStyle(InkButton(small:true))}
            if vm.library.isEmpty{
                ContentUnavailableView{Label("Your first episode starts here",systemImage:"books.vertical")}description:{Text("New audio and unfinished scripts are saved on this Mac.")}actions:{Button("Play the sample",action:vm.sample)}
            }else{
                ScrollView{
                    LazyVGrid(columns:[GridItem(.adaptive(minimum:215,maximum:320),spacing:22,alignment:.top)],alignment:.leading,spacing:25){
                        ForEach(vm.library){ep in
                            VStack(alignment:.leading,spacing:9){
                                Button{vm.pick(ep)}label:{
                                    Landscape(seed:ep.key).aspectRatio(1.25,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:13))
                                        .overlay(alignment:.bottomLeading){Text(ep.finished ? stamp(ep.duration):"Draft").font(.callout.monospacedDigit()).foregroundStyle(.white).padding(13)}
                                }.buttonStyle(.plain).accessibilityLabel("Open "+ep.draft.title)
                                HStack(alignment:.top){
                                    Button(ep.draft.title){vm.pick(ep)}.buttonStyle(.plain).font(.system(size:17,weight:.semibold,design:.serif)).lineLimit(2)
                                    Spacer()
                                    Menu{
                                        Button("Open"){vm.pick(ep)}
                                        Button("Show in Finder"){NSWorkspace.shared.activateFileViewerSelecting([ep.file ?? ep.dir])}
                                        Button("Move to Trash",role:.destructive){
                                            if vm.check("Move this episode to the Trash?",ep.draft.title,"Move to Trash"){
                                                do{try FileManager.default.trashItem(at:ep.dir,resultingItemURL:nil);vm.library.removeAll{$0.id==ep.id}}
                                                catch{vm.problem=error.localizedDescription}
                                            }
                                        }
                                    }label:{Image(systemName:"ellipsis")}.menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Episode actions")
                                }
                                Text(ep.created,style:.date).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }.padding(.bottom,15)
                }
            }
        }.padding(32)
    }
}
