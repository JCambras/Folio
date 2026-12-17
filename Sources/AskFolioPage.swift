import SwiftUI

struct AskFolioPage: View {
    @ObservedObject var vm: Studio
    @FocusState private var writing: Bool
    private var clean: String { vm.question.trimmingCharacters(in:.whitespacesAndNewlines) }
    private var ideas: [String] {
        vm.selectedBook == nil
            ? ["What’s the big idea?", "What would surprise me?", "How can I use this?"]
            : ["What is the author arguing?", "Where does the argument break down?", "Why does it matter?"]
    }
    var body: some View {
        GeometryReader { g in
            let small = g.size.width < 960 || g.size.height < 560
            ZStack {
                Landscape(seed:"press/1/ask").scaledToFill()
                    .frame(width:g.size.width,height:g.size.height).clipped()
                LinearGradient(colors:[Color.navy.opacity(0.15),Color.navy.opacity(0.62),Color.navy.opacity(0.95)],startPoint:.top,endPoint:.bottom)
                VStack(spacing:small ? 16 : 23) {
                    Text(vm.selectedBook?.title ?? "Ask Folio").eyebrow().lineLimit(1)
                    Text("What do you want\nto *understand?*")
                        .folioTitle(small ? 49 : 68).multilineTextAlignment(.center)
                        .shadow(color:.navy.opacity(0.24),radius:4)
                    HStack(spacing:12) {
                        TextField("Why do some habits stick?",text:$vm.question)
                            .font(.system(size:17)).textFieldStyle(.plain)
                            .focused($writing).onSubmit { if !clean.isEmpty { vm.plan(question:clean) } }
                            .onChange(of:vm.question) { _,s in if s.count > 240 { vm.question = String(s.prefix(240)) } }
                        Button { vm.plan(question:clean) } label: { Label("Plan episode",systemImage:"arrow.right") }
                            .buttonStyle(InkButton(small:true)).disabled(clean.isEmpty)
                    }.padding(10).padding(.leading,9).foregroundStyle(Color.ink)
                    .background(Color.panelInk,in:RoundedRectangle(cornerRadius:16))
                    HStack(spacing:8) {
                        ForEach(ideas,id:\.self) { prompt in
                            Button(prompt) { vm.question = prompt; writing = true }
                                .buttonStyle(.plain).font(.system(size:13,weight:.medium))
                                .padding(.horizontal,12).padding(.vertical,9)
                                .background(Color.navy.opacity(0.38),in:Capsule())
                                .overlay(Capsule().stroke(Color.white.opacity(0.42)))
                        }
                    }
                    HStack(spacing:24) {
                        Button { vm.home(); vm.browse() } label: { Label("Add files",systemImage:"square.and.arrow.up") }
                        Button(action:vm.openBookshelf) { Label("Bookshelf",systemImage:"books.vertical") }
                        Button { vm.panel = .time } label: { Label(stamp(Double(vm.seconds)),systemImage:"clock") }
                    }.buttonStyle(.plain).font(.system(size:15,weight:.semibold))
                    Text(vm.items.isEmpty ? "Add your material in Studio. You’ll review the chapters before recording." : "Keep your material and hosts. Review the chapters before recording.")
                        .font(.callout).multilineTextAlignment(.center).foregroundStyle(Color.cream.opacity(0.9))
                }.foregroundStyle(Color.cream).frame(maxWidth:715).padding(.horizontal,28)
            }.frame(width:g.size.width,height:g.size.height)
            .clipShape(RoundedRectangle(cornerRadius:22))
        }.padding(26)
    }
}
