import AppKit
import SwiftUI

struct OtherPanel: View {
    @ObservedObject var vm: Studio
    let panel: Panel
    @FSState private var input = ""
    @FSState private var alternate = false
    @AppStorage("solo") private var solo = false
    @AppStorage("style") private var style = "Conversation"
    @AppStorage("level") private var level = "Everyday"
    @AppStorage("review") private var review = false
    @AppStorage("music") private var music = false
    @AppStorage("pronounce") private var pronounce = ""

    init(vm: Studio, panel: Panel) {
        self.vm = vm
        self.panel = panel
    }

    private var heading: String {
        switch panel {
        case .paste: return "Add text"
        case .time: return "Your listening time"
        case .options: return "Make it yours"
        case .files: return "Episode material"
        case .transcript: return alternate ? "Listening guide" : "Transcript"
        case .explanation: return "Another way to see it"
        case .source: return "Behind this chapter"
        default: return "Folio"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text(heading).font(.mona(30, 820)).tracking(-0.8)
                Spacer()
                Button { vm.panel = nil } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("Close")
            }
            switch panel {
            case .options: options
            case .files: files
            case .time: time
            case .paste:
                Text("Paste book text, notes or a transcript to teach from.")
                TextEditor(text: $input).scrollContentBackground(.hidden).font(.mona(15)).frame(height: 250).sheetWell()
                    .accessibilityLabel("Text to add")
                Button("Add to episode") { vm.addText(input) }.buttonStyle(InkButton())
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            case .source:
                ScrollView {
                    Text(vm.originalSource).font(.mona(16)).lineSpacing(1).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 380)
                Button("Done") { vm.panel = nil }.buttonStyle(InkButton())
            case .transcript:
                SheetTabs(title: "View", options: [(false, "Transcript"), (true, "Guide and quiz")], selection: $alternate)
                if let e = vm.current {
                    ScrollView {
                        Text(e.transcript(alternate).replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "## ", with: "").replacingOccurrences(of: "# ", with: ""))
                            .font(.mona(15)).lineSpacing(2).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 350)
                    Button("Save " + (alternate ? "listening guide" : "transcript")) { vm.export(alternate ? "Listening guide" : "Transcript") }
                        .buttonStyle(InkButton())
                }
            case .explanation:
                if let position = vm.explanationPosition {
                    Text("Your place is saved at " + stamp(position) + ". You’re hearing an on-device voice.")
                        .foregroundStyle(.quiet)
                }
                if vm.explanation.isEmpty {
                    ProgressView("Finding a fresh example…").frame(maxWidth: .infinity).frame(height: 150)
                } else {
                    ScrollView {
                        Text(vm.explanation).font(.mona(21, 560)).tracking(-0.15).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(maxHeight: 270)
                }
                HStack {
                    Button("Replay") { vm.speakExplanation() }.disabled(vm.explanation.isEmpty)
                        .buttonStyle(InkButton(small: true, secondary: true))
                    Spacer()
                    Button("Return to the episode") { vm.panel = nil }.buttonStyle(InkButton(small: true)).keyboardShortcut(.defaultAction)
                }
            default: EmptyView()
            }
        }.padding(28).frame(width: panel == .time ? 430 : 575).background(.ground)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 15) {
            SheetTabs(title: "Presentation", options: [(false, "Two hosts"), (true, "One narrator")], selection: $solo, size: 17)
            choice("Approach", $style, ["Conversation", "Explain it simply", "Deep dive", "Close reading", "Executive briefing", "Challenge my understanding"])
            choice("Listening level", $level, ["Everyday", "Curious 14-year-old", "Professional", "Advanced"])
            TextField("", text: $vm.question, prompt: Text("Optional focus, e.g. Why does the chart on page 54 matter?").foregroundStyle(.hint), axis: .vertical)
                .lineLimit(1...3).sheetField().accessibilityLabel("Optional focus")
            DisclosureGroup("Pronunciation guide") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("One correction per line, such as Euler = OY-ler. Only the audio changes.").font(.mona(13.5))
                    TextEditor(text: $pronounce).scrollContentBackground(.hidden).font(.mona(15)).frame(height: 65).sheetWell(9)
                        .accessibilityLabel("Pronunciation corrections")
                }.padding(.top, 6)
            }
            Toggle("Add a quiet musical ending", isOn: $music).toggleStyle(.switch)
            Toggle("Let me review every script before recording", isOn: $review).toggleStyle(.switch)
            SheetLine()
            Text(Writer.available ? "Apple Intelligence is available for local writing." : "Apple Intelligence isn’t ready. Folio can still create a guided reading.")
                .font(.mona(14, 660))
            Text("Use Voices to connect ElevenLabs. Only the script you record goes to that service. Imported documents and reference transcripts stay on this Mac.")
                .font(.mona(14)).foregroundStyle(.quiet).fixedSize(horizontal: false, vertical: true)
            Button("Done") { vm.panel = nil }.buttonStyle(InkButton()).keyboardShortcut(.defaultAction)
        }
    }

    private func choice(_ title: String, _ value: Binding<String>, _ all: [String]) -> some View {
        VStack(spacing: 0) {
            SheetLine()
            HStack {
                Text(title).font(.mona(15, 660))
                Spacer()
                Picker(title, selection: value) { ForEach(all, id: \.self) { Text($0) } }.labelsHidden().fixedSize()
            }.padding(.top, 10)
        }
    }

    private var files: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(vm.items.enumerated()), id: \.element.id) { idx, item in
                        SheetLine()
                        HStack(spacing: 6) {
                            Text(String(idx + 1)).font(.mona(15, 660)).frame(width: 26, alignment: .leading)
                            Text(item.label).font(.mona(15, 600)).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            tool("arrow.up", "Move earlier") { vm.priorItems = vm.items; vm.items.swapAt(idx, idx - 1) }.disabled(idx == 0)
                            tool("arrow.down", "Move later") { vm.priorItems = vm.items; vm.items.swapAt(idx, idx + 1) }.disabled(idx + 1 >= vm.items.count)
                            tool("xmark", "Remove source") { vm.priorItems = vm.items; vm.items.remove(at: idx) }
                        }.padding(.vertical, 8)
                    }
                }.padding(.trailing, 6)
            }.frame(height: 250)
            HStack(spacing: 18) {
                Group {
                    Button("Add files") { vm.browse() }
                    Button("Paste text") { vm.panel = .paste }
                    Button("Undo") { vm.undoMove() }.disabled(vm.priorItems == nil)
                    Button("Clear") { vm.priorItems = vm.items; vm.items = [] }
                }.buttonStyle(WordButton())
                Spacer()
                Button("Done") { vm.panel = nil }.buttonStyle(InkButton(small: true)).keyboardShortcut(.defaultAction)
            }
        }
    }

    private func tool(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .bold)).frame(width: 28, height: 26).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(label).help(label)
    }

    private var time: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enter minutes or minutes and seconds.")
            TextField("", text: $input, prompt: Text("18:30").foregroundStyle(.hint)).font(.mona(64, 840)).tracking(-2.4)
                .textFieldStyle(.plain).overlay(alignment: .bottom) { Rectangle().fill(.ink).frame(height: 3) }
                .accessibilityLabel("Listening time").onAppear { input = stamp(Double(vm.seconds)) }
            Text("For example, 18, 18m or 18:30.").font(.mona(14)).foregroundStyle(.quiet)
            Button("Set duration") { if let number = requestedSeconds(input) { vm.changeDuration(number); vm.panel = nil } }
                .buttonStyle(InkButton()).disabled(requestedSeconds(input) == nil).keyboardShortcut(.defaultAction)
        }
    }
}
