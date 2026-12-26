import SwiftUI

struct AskFolioPage: View {
    @ObservedObject var vm: Studio
    @FocusState private var writing: Bool
    private var clean: String { vm.question.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var ideas: [String] {
        vm.selectedBook == nil
            ? ["What’s the big idea?", "What would surprise me?", "How can I use this?"]
            : ["What is the author arguing?", "Where does the argument break down?", "Why does it matter?"]
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 945 || geo.size.height < 590
            // The question fills the page and still leaves room for an answer below it.
            let size = min(128, geo.size.width * 0.114, (geo.size.height - 250) / 2.85)
            VStack(alignment: .leading, spacing: compact ? 16 : 24) {
                Headline("What do you want to understand?", size: size, fitting: geo.size.width - 64, lines: 3, weight: 860)
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 20) {
                    TextField("", text: $vm.question, prompt: Text("Why do some habits stick?").foregroundStyle(.hint))
                        .font(.mona(compact ? 26 : 34, 640)).tracking(-0.5).textFieldStyle(.plain)
                        .padding(.bottom, 8)
                        .overlay(alignment: .bottom) { Rectangle().fill(.ink).frame(height: 3) }
                        .focused($writing).accessibilityLabel("Your question")
                        .onSubmit { if !clean.isEmpty { vm.plan(question: clean) } }
                        .onChange(of: vm.question) { _, text in if text.count > 240 { vm.question = String(text.prefix(240)) } }
                    Button("Plan episode") { vm.plan(question: clean) }
                        .buttonStyle(InkButton()).fixedSize().disabled(clean.isEmpty)
                }
                HStack(spacing: 8) {
                    ForEach(ideas, id: \.self) { prompt in
                        Button(prompt) { vm.question = prompt; writing = true }
                            .buttonStyle(InkButton(small: true, secondary: true))
                    }
                }.lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 22) {
                    Group {
                        Button("Add files") { vm.home(); vm.browse() }
                        Button(vm.selectedBook?.title ?? "Bookshelf", action: vm.openBookshelf).help("Choose a book")
                        Button(TimeSheet.label(vm.seconds) + " " + TimeSheet.unit(vm.seconds)) { vm.panel = .time }
                            .help("Change the listening time")
                    }.buttonStyle(WordButton()).lineLimit(1)
                    Text(vm.items.isEmpty ? "You’ll review the chapters before recording."
                         : "Folio keeps your material and hosts. You’ll review the chapters before recording.")
                        .font(.mona(14.5)).foregroundStyle(.quiet).lineLimit(2)
                }
            }
            .padding(.horizontal, 32).padding(.top, compact ? 8 : 16).padding(.bottom, compact ? 20 : 28)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }
}
