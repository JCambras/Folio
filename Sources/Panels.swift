import AppKit
import SwiftUI

struct OtherPanel:View {
    @ObservedObject var vm:Studio
    let panel:Panel
    @FSState var input=""
    @FSState var alternate=false
    @AppStorage("solo") var solo=false
    @AppStorage("style") var style="Conversation"
    @AppStorage("level") var level="Everyday"
    @AppStorage("review") var review=false
    @AppStorage("music") var music=false
    @AppStorage("pronounce") var pronounce=""
    var heading:String{
        switch panel{
        case .paste:return "Add text"
        case .time:return "Your listening time"
        case .options:return "Make it yours"
        case .files:return "Episode material"
        case .transcript:return alternate ? "Listening guide":"Transcript"
        case .explanation:return "Another way to see it"
        case .source:return "Behind this chapter"
        default:return "Folio"
        }
    }
    var body:some View{
        VStack(alignment:.leading,spacing:19){
            HStack{
                Text(heading).folioHeading(30)
                Spacer()
                Button{vm.panel=nil}label:{Image(systemName:"xmark.circle.fill").font(.title2).foregroundStyle(.secondary)}.buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("Close")
            }
            switch panel{
            case .options:options
            case .files:files
            case .time:time
            case .paste:
                Text("Paste book text, notes or a transcript to teach from.").foregroundStyle(.secondary)
                TextEditor(text:$input).scrollContentBackground(.hidden).font(.system(size:15)).frame(height:250).insetCard()
                Button("Add to episode"){vm.addText(input)}.buttonStyle(InkButton()).disabled(input.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            case .source:
                ScrollView{Text(vm.originalSource).textSelection(.enabled).font(.system(size:15)).frame(maxWidth:.infinity,alignment:.leading)}.frame(height:380)
                Button("Done"){vm.panel=nil}.buttonStyle(InkButton())
            case .transcript:
                Picker("View",selection:$alternate){Text("Transcript").tag(false);Text("Guide & quiz").tag(true)}.labelsHidden().pickerStyle(.segmented)
                if let e=vm.current{
                    ScrollView{Text(e.transcript(alternate).replacingOccurrences(of:"**",with:"").replacingOccurrences(of:"## ",with:"").replacingOccurrences(of:"# ",with:"")).font(.system(size:15)).lineSpacing(3).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(height:350)
                    Button("Save "+(alternate ? "listening guide":"transcript")){vm.export(alternate ? "Listening guide":"Transcript")}.buttonStyle(InkButton())
                }
            case .explanation:
                if let position = vm.explanationPosition {
                    Text("Your place is saved at "+stamp(position)+" · On-device voice").font(.callout).foregroundStyle(.secondary)
                }
                if vm.explanation.isEmpty{ProgressView("Finding a fresh example…").frame(height:150)}
                else{ScrollView{Text(vm.explanation).font(.system(size:20,design:.serif)).lineSpacing(4).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)}.frame(maxHeight:270)}
                HStack{
                    Button("Replay"){vm.speakExplanation()}.disabled(vm.explanation.isEmpty)
                    Spacer()
                    Button("Return to the episode"){vm.panel=nil}.buttonStyle(InkButton(small:true)).keyboardShortcut(.defaultAction)
                }
            default:EmptyView()
            }
        }.padding(28).frame(width:panel == .time ? 410:575).background(Color.paper).foregroundStyle(Color.ink)
    }
    var options:some View{
        VStack(alignment:.leading,spacing:16){
            Picker("Presentation",selection:$solo){Text("Two hosts").tag(false);Text("One narrator").tag(true)}.labelsHidden().pickerStyle(.segmented).controlSize(.large)
            Picker("Approach",selection:$style){
                ForEach(["Conversation","Explain it simply","Deep dive","Close reading","Executive briefing","Challenge my understanding"],id:\.self){Text($0)}
            }
            Picker("Listening level",selection:$level){ForEach(["Everyday","Curious 14-year-old","Professional","Advanced"],id:\.self){Text($0)}}
            TextField("Optional focus, e.g. Why does the chart on page 54 matter?",text:$vm.question,axis:.vertical).lineLimit(1...3).textFieldStyle(.roundedBorder)
            DisclosureGroup("Pronunciation guide"){
                Text("One correction per line, such as Euler = OY-ler. Only the audio changes.").foregroundStyle(.secondary).font(.caption).frame(maxWidth:.infinity,alignment:.leading)
                TextEditor(text:$pronounce).scrollContentBackground(.hidden).frame(height:65).insetCard(9)
            }
            Toggle("Add a quiet musical ending",isOn:$music).toggleStyle(.switch)
            Toggle("Let me review every script before recording",isOn:$review).toggleStyle(.switch)
            Divider()
            Label(Writer.available ? "Apple Intelligence is available for local writing.":"Apple Intelligence isn’t ready. Folio can still create a guided reading.",systemImage:"desktopcomputer").font(.callout)
            Text("Use Voices to connect ElevenLabs. Only the script you record goes to that service. Imported documents and reference transcripts stay on this Mac.").foregroundStyle(.secondary).font(.callout).fixedSize(horizontal:false,vertical:true)
            Button("Done"){vm.panel=nil}.buttonStyle(InkButton()).keyboardShortcut(.defaultAction)
        }
    }
    var files:some View{
        VStack(spacing:13){
            ScrollView{
                VStack(spacing:10){
                    ForEach(Array(vm.items.enumerated()),id:\.element.id){idx,item in
                        HStack(spacing:11){
                            Text(String(idx+1)).monospacedDigit().foregroundStyle(.secondary)
                            Text(item.label).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button{vm.priorItems=vm.items;vm.items.swapAt(idx,idx-1)}label:{Image(systemName:"arrow.up")}.disabled(idx==0).accessibilityLabel("Move earlier")
                            Button{vm.priorItems=vm.items;vm.items.swapAt(idx,idx+1)}label:{Image(systemName:"arrow.down")}.disabled(idx+1>=vm.items.count).accessibilityLabel("Move later")
                            Button{vm.priorItems=vm.items;vm.items.remove(at:idx)}label:{Image(systemName:"xmark")}.accessibilityLabel("Remove source")
                        }.insetCard(10)
                    }
                }
            }.frame(height:250)
            HStack{
                Button("Add files"){vm.browse()}
                Button("Paste text"){vm.panel = .paste}
                Button("Undo"){vm.undoMove()}.disabled(vm.priorItems==nil)
                Button("Clear"){vm.priorItems=vm.items;vm.items=[]}
                Spacer()
                Button("Done"){vm.panel=nil}.buttonStyle(InkButton(small:true)).keyboardShortcut(.defaultAction)
            }
        }
    }
    var time:some View{
        VStack(alignment:.leading,spacing:14){
            Text("Enter minutes or minutes and seconds.").foregroundStyle(.secondary)
            TextField("18:30",text:$input).textFieldStyle(.roundedBorder).font(.system(size:28,weight:.medium,design:.rounded)).onAppear{input=stamp(Double(vm.seconds))}
            Text("For example, 18, 18m or 18:30.").font(.callout).foregroundStyle(.secondary)
            Button("Set duration"){if let number=requestedSeconds(input){vm.changeDuration(number);vm.panel=nil}}.buttonStyle(InkButton()).disabled(requestedSeconds(input)==nil).keyboardShortcut(.defaultAction)
        }
    }
}
