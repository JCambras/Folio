import SwiftUI
import AVFoundation
import AppKit

struct SourcePage:View {
    @ObservedObject var vm:Studio
    @FSState private var index=0
    var body:some View{
        VStack(alignment:.leading,spacing:16){
            HStack{
                Text("Check your sources").folioTitle(34)
                Spacer()
                Button("Back",action:vm.home)
                if vm.pieces.count>1 && vm.pieces.allSatisfy({$0.scanNumber != nil}) {
                    Button("Order by page"){vm.priorPieces=vm.pieces;vm.pieces.sort{($0.scanNumber ?? 0)<($1.scanNumber ?? 0)};index=0}
                }
                Button("Undo",action:vm.undoMove).disabled(vm.priorPieces==nil)
                Button("Write episode",action:vm.write).buttonStyle(InkButton(small:true)).disabled(vm.pieces.isEmpty)
            }
            Text("Correct uncertain text or replace a page. Only the text below will be used.").foregroundStyle(.secondary)
            HStack(alignment:.top,spacing:22){
                ScrollView{
                    LazyVStack(spacing:5){
                        ForEach(vm.pieces.indices,id:\.self){i in
                            let p=vm.pieces[i]
                            Button{index=i}label:{
                                HStack{Text("\(i+1)").monospacedDigit().foregroundStyle(.secondary)
                                    Text(p.label).lineLimit(2).truncationMode(.middle)
                                    Spacer()
                                    if !p.warning.isEmpty || p.text.isEmpty{Image(systemName:"exclamationmark.circle.fill").foregroundStyle(.orange)}
                                }.padding(10).contentShape(Rectangle()).background(Color.ember.opacity(i==index ? 0.13:0),in:RoundedRectangle(cornerRadius:8))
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
                            Button("Remove",role:.destructive){vm.priorPieces=vm.pieces;vm.pieces.remove(at:index);index=max(0,min(index,vm.pieces.count-1))}
                        }
                        if !vm.pieces[index].warning.isEmpty{Text(vm.pieces[index].warning).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)}
                        TextEditor(text:Binding(get:{vm.pieces.indices.contains(index) ? vm.pieces[index].text:""},set:{if vm.pieces.indices.contains(index){vm.pieces[index].text=$0}})).font(.system(size:15)).scrollContentBackground(.hidden).insetCard(12).id(index)
                    }
                }else{ContentUnavailableView("Add a source in the studio",systemImage:"doc")}
            }
        }.padding(30)
    }
    func move(_ offset:Int){vm.priorPieces=vm.pieces;vm.pieces.swapAt(index,index+offset);index+=offset}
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
                Button("Save draft"){do{_ = try vm.applyEdits();vm.note="Saved on this Mac."}catch{vm.problem=error.localizedDescription}}.keyboardShortcut("s")
                if let ep=vm.current,ep.finished{Button("Open last mix"){if vm.script==ep.draft || vm.check("Discard these unsaved edits?","The previous recording and its script will be restored.","Discard edits"){vm.pick(ep)}}}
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
                                    }.padding(11).contentShape(Rectangle()).background(Color.ember.opacity(i==vm.section ? 0.12:0.001),in:RoundedRectangle(cornerRadius:10))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    if let ep=vm.current {
                        Text(ep.options.solo ? ep.options.hostA : ep.options.hostA+" & "+ep.options.hostB).font(.headline)
                        Text(ep.options.style+" · "+stamp(Double(ep.options.seconds))+" target").font(.caption).foregroundStyle(.secondary)
                        Text("Around "+stamp(Double(vm.script.sections.flatMap(\.lines).reduce(0){$0+$1.text.split(separator:" ").count})*60/145)+" at 145 words/min").font(.caption).foregroundStyle(.secondary)
                    }
                }.frame(width:211)
                if vm.script.sections.indices.contains(vm.section),let e=vm.current{
                    SceneForm(vm:vm,s:$vm.script.sections[vm.section],opt:e.options).id(vm.section)
                }
            }
            Divider()
            if !vm.note.isEmpty{Text(vm.note).font(.caption).foregroundStyle(.secondary)}
            HStack(spacing:12){
                Button("Undo"){vm.undoScript()}.disabled(vm.prior==nil && vm.current?.draft==vm.script)
                Button("New take",action:vm.regenerate).help("Rewrite this chapter using its source")
                Button("Preview opening"){vm.render(preview:true)}
                if vm.isExcerpt{Button{deck.toggle()}label:{Image(systemName:deck.playing ? "pause.fill":"play.fill")}}
                Spacer()
                Button{vm.render()}label:{Label(eleven && vm.current?.sample==false ? "Record with ElevenLabs":"Record on Mac",systemImage:"waveform")}.buttonStyle(InkButton(small:true))
            }
        }.padding(28)
    }
}
struct SceneForm:View{
    @ObservedObject var vm:Studio
    @Binding var s:SectionDraft
    let opt:WriteOptions
    var body:some View{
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
                            TextField("Spoken dialogue",text:$s.lines[i].text,axis:.vertical).textFieldStyle(.plain).font(.system(size:15)).lineLimit(1...).fixedSize(horizontal:false,vertical:true)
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
struct PlayerPage:View{
    @ObservedObject var vm:Studio
    @ObservedObject var deck:Deck
    var body:some View{
        if let e=vm.current{
            GeometryReader{g in
                let w=min(430,g.size.height-84,(g.size.width-125)*0.46)
                HStack(alignment:.center,spacing:46){
                    VStack(spacing:18){
                        Cover(seed:e.key,name:e.draft.title,subtitle:e.voiceNote).frame(width:w,height:w)
                        HStack(spacing:14){
                            Button("Transcript"){vm.panel = .transcript}
                            Button("Edit script"){deck.pause();vm.script=e.draft;vm.section=0;vm.page = .script}
                            if !e.sample{
                                Menu("New cut"){
                                    ForEach([5,10,20,40],id:\.self){n in Button("\(n) minutes"){vm.recut(n*60)}}
                                }.fixedSize()
                            }
                        }.controlSize(.regular)
                    }
                    VStack(alignment:.leading,spacing:15){
                        HStack{Text("Now playing").eyebrow().foregroundStyle(.secondary);Spacer();exports(e)}
                        timeline(e)
                        HStack{
                            Menu{ForEach([0.8,1.0,1.1,1.25,1.5,1.75,2.0],id:\.self){s in Button("\(s.formatted())×"){deck.setSpeed(Float(s))}}}label:{Text("\(deck.speed.formatted())×")}.fixedSize()
                            Spacer()
                            Button{deck.skip(-15)}label:{Image(systemName:"gobackward.15")}.accessibilityLabel("Back 15 seconds")
                            Button(action:deck.toggle){Image(systemName:deck.playing ? "pause.fill":"play.fill").foregroundStyle(Color.paper).frame(width:59,height:59).background(Color.ink,in:Circle())}.keyboardShortcut(.space,modifiers:[]).accessibilityLabel(deck.playing ? "Pause":"Play").padding(.horizontal,12)
                            Button{deck.skip(15)}label:{Image(systemName:"goforward.15")}.accessibilityLabel("Forward 15 seconds")
                            Spacer()
                            Button{vm.airDrop()}label:{Image(systemName:"airplayaudio")}.help("Send via AirDrop").accessibilityLabel("AirDrop")
                        }.buttonStyle(.plain).font(.title2)
                        Button(action:vm.explain){Label("Explain that differently",systemImage:"arrow.triangle.2.circlepath").font(.system(size:15,weight:.medium)).frame(maxWidth:.infinity,minHeight:43).background(Color.ember.opacity(0.09),in:RoundedRectangle(cornerRadius:13)).overlay(RoundedRectangle(cornerRadius:13).stroke(Color.ember.opacity(0.28)))}.buttonStyle(.plain)
                        if let miss=e.timeNote{Text(miss).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
                        Text("Chapters").eyebrow().foregroundStyle(.secondary)
                        ScrollView{
                            VStack(spacing:4){
                                ForEach(e.draft.sections.indices,id:\.self){i in
                                    if e.marks.indices.contains(i){
                                        let active=e.marks.lastIndex(where:{$0<=deck.elapsed})==i
                                        HStack(spacing:6){
                                            Button{deck.seek(e.marks[i]);deck.play()}label:{
                                                HStack(spacing:12){
                                                    Text(stamp(e.marks[i])).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width:47,alignment:.leading)
                                                    Text(e.draft.sections[i].title).lineLimit(2).multilineTextAlignment(.leading)
                                                    Spacer()
                                                    if active{Image(systemName:"waveform").foregroundStyle(Color.ember)}
                                                }.contentShape(Rectangle())
                                            }
                                            Button{vm.aboutSource(e.draft.sections[i])}label:{Image(systemName:"text.book.closed").foregroundStyle(.secondary).padding(5)}.help("Show the source")
                                        }.padding(8).background(Color.secondary.opacity(active ? 0.095:0.001),in:RoundedRectangle(cornerRadius:9)).buttonStyle(.plain)
                                    }
                                }
                            }
                        }.frame(minHeight:75,maxHeight:180)
                    }.frame(maxWidth:515)
                }.padding(.horizontal,35).padding(.vertical,20).frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }
    }
    func exports(_ e:Episode)->some View{
        Menu{
            Button("Save "+(e.file?.pathExtension.uppercased() ?? "audio")){vm.export("Audio")}
            Button("AirDrop audio"){vm.airDrop()}
            Button("Save transcript"){vm.export("Transcript")}
            Button("Save listening guide"){vm.export("Listening guide")}
            Button("Show in Finder"){if let url=e.file{NSWorkspace.shared.activateFileViewerSelecting([url])}}
        }label:{Label("Export",systemImage:"square.and.arrow.up")}.fixedSize().controlSize(.large)
    }
    func timeline(_ e:Episode)->some View{
        VStack(spacing:5){
            let d=max(0.1,deck.duration)
            Canvas{ctx,size in
                let n=Int(size.width/4)
                for i in 0..<n {
                    let x=CGFloat(i)*4.0+1.5
                    let fraction=Double(i)/Double(max(1,n))
                    let a:CGFloat=deck.peaks.isEmpty ? 0.05:deck.peaks[min(deck.peaks.count-1,Int(fraction*Double(deck.peaks.count)))]
                    let h=size.height*a
                    let bar=Path(roundedRect:CGRect(x:x,y:(size.height-h)/2,width:2.5,height:h),cornerRadius:1.2)
                    ctx.fill(bar,with:.color(fraction<=deck.elapsed/d ? Color.ember:Color.secondary.opacity(0.34)))
                }
                for mark in e.marks.dropFirst(){
                    let x=CGFloat(mark/d)*size.width
                    ctx.fill(Path(CGRect(x:x,y:0,width:1,height:size.height)),with:.color(.ink))
                }
            }.frame(height:50)
            Slider(value:Binding(get:{deck.elapsed},set:{deck.seek($0)}),in:0...d).accessibilityLabel("Playback position")
            HStack{Text(stamp(deck.elapsed));Spacer();Text(stamp(d))}.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
    }
}
