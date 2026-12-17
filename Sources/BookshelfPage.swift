import SwiftUI

struct BookshelfPage: View {
    @ObservedObject var vm: Studio
    @FSState private var showingAdd = false
    @FSState private var title = ""
    @FSState private var author = ""
    @FSState private var selected: UUID?
    @FSState private var query = ""
    private var matches: [ShelfBook] {
        (vm.shelf?.books ?? []).filter { query.isEmpty || ($0.title + " " + $0.author).localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        GeometryReader { g in
            let compact = g.size.width < 960 || g.size.height < 585
            let width: CGFloat = compact ? 127 : 163
            let books = matches
            let current = books.first(where: { $0.id == selected }) ?? books.first
            VStack(alignment:.leading, spacing:compact ? 12 : 18) {
                HStack(spacing:12) {
                    Text("Your bookshelf").folioTitle(compact ? 36 : 46)
                    Spacer()
                    if vm.shelf?.books.isEmpty == false {
                        TextField("Search books",text:$query).textFieldStyle(.roundedBorder).frame(maxWidth:compact ? 120 : 180)
                    }
                    Button { showingAdd = true } label: { Label("Add book",systemImage:"plus") }
                        .buttonStyle(InkButton(small:true,secondary:true))
                    Button(action:vm.scanShelf) { Label("Scan shelf",systemImage:"viewfinder") }
                        .buttonStyle(InkButton(small:true))
                }
                if books.isEmpty && !query.isEmpty {
                    ContentUnavailableView.search(text:query)
                } else {
                    Text(books.isEmpty ? "Give your next episode a place to start." : "Choose a book to see your episodes or make a new one.")
                        .foregroundStyle(Color.captionInk)
                    ScrollView(.horizontal) {
                        HStack(alignment:.bottom,spacing:compact ? 22 : 32) {
                            ForEach(books) { book in
                                let chosen = book.id == current?.id
                                Button { selected = book.id } label: {
                                    BookJacket(book:book,width:width)
                                        .offset(y:chosen ? -12 : 0)
                                }.buttonStyle(.plain).accessibilityLabel(book.title + " " + book.author)
                                    .accessibilityAddTraits(chosen ? .isSelected : [])
                            }
                            Button { showingAdd = true } label: {
                                VStack(spacing:12) {
                                    Image(systemName:"plus").font(.title)
                                    Text("Add book").fontWeight(.medium)
                                }.foregroundStyle(Color.lagoon).frame(width:width,height:width*1.45)
                                .background(Color.mintWash).overlay(RoundedRectangle(cornerRadius:6).strokeBorder(Color.lagoon.opacity(0.55),style:StrokeStyle(lineWidth:1.5,dash:[5,4])))
                            }.buttonStyle(.plain)
                        }.padding(.horizontal,22).padding(.top,25).padding(.bottom,2)
                    }.scrollIndicators(.hidden).frame(height:width*1.45+27)
                    .overlay(alignment:.bottom) {
                        LinearGradient(colors:[.printInk(0xFFF6DE),.printInk(0xD8BF9C)],startPoint:.top,endPoint:.bottom)
                            .frame(height:12).offset(y:10).shadow(color:.black.opacity(0.18),radius:7,y:7)
                    }
                    if let book = current {
                        HStack {
                            VStack(alignment:.leading,spacing:5) {
                                if !book.author.isEmpty { Text(book.author).eyebrow().foregroundStyle(Color.ember) }
                                Text(book.title).folioTitle(compact ? 30 : 37).lineLimit(1)
                                Text("Bring pages, a recording or your own notes.").foregroundStyle(Color.captionInk)
                            }
                            Spacer()
                            let editions = vm.library.filter { $0.bookID == book.id }
                            if editions.count > 1 {
                                Menu {
                                    ForEach(editions) { episode in
                                        let time = episode.finished ? stamp(episode.duration) : stamp(Double(episode.options.seconds)) + " draft"
                                        Button(time + " · " + episode.draft.title) { vm.pick(episode) }
                                    }
                                } label: {
                                    Label(String(editions.count) + " editions",systemImage:"rectangle.stack")
                                }.fixedSize()
                            } else if let episode = editions.first {
                                Button { vm.pick(episode) } label: {
                                    Label(episode.finished ? "Listen · " + stamp(episode.duration) : "Open draft",systemImage:episode.finished ? "play.fill" : "pencil")
                                }.buttonStyle(InkButton(small:true,secondary:true))
                            }
                            Button { vm.plan(book:book) } label: { Label("Make a podcast",systemImage:"waveform") }
                                .buttonStyle(InkButton(small:true))
                        }.padding(.top,16)
                    } else {
                        Text("Scan a cover or a shelf, then check the titles. Add the material when you’re ready to listen.")
                            .font(.title3).padding(.top,16)
                    }
                    Spacer(minLength:0)
                }
            }.padding(.horizontal,compact ? 30 : 52).padding(.vertical,compact ? 19 : 30)
            .sheet(isPresented:$showingAdd) {
                VStack(alignment:.leading,spacing:17) {
                    Text("Add a book").folioTitle(32)
                    TextField("Book title",text:$title)
                    TextField("Author (optional)",text:$author)
                    HStack {
                        Button("Cancel") { showingAdd = false }.keyboardShortcut(.cancelAction)
                        Spacer()
                        Button("Add to bookshelf") {
                            do { selected = try vm.confirmBook(title:title,author:author).id; query = ""; title = ""; author = "" }
                            catch { vm.problem = error.localizedDescription }
                            showingAdd = false
                        }.keyboardShortcut(.defaultAction).disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }
                }.textFieldStyle(.roundedBorder).padding(28).frame(width:420)
            }
        }
    }
}

private struct BookJacket: View {
    let book: ShelfBook
    let width: CGFloat
    var body: some View {
        let seed = book.title.utf8.reduce(0) { ($0 * 31 + Int($1)) % 997 }
        let index = seed % 5
        let base = [0xFFC964,0x142D40,0xD9EDB7,0x502354,0xE95739][index]
        let ink = Color.printInk([0x491C17,0xFFE7AB,0x133D32,0xFFE1A6,0x221B36][index])
        VStack(spacing:0) {
            Text(book.title).font(.system(size:width*0.157,weight:.semibold,design:.serif))
                .tracking(-0.65).lineLimit(4).minimumScaleFactor(0.56).multilineTextAlignment(.center)
            Spacer(minLength:3)
            Canvas { ctx,size in
                ctx.translateBy(x:size.width/2, y:size.height/2)
                for i in 0..<38 {
                    ctx.rotate(by:.degrees(Double(2+index)))
                    let radius = min(size.width*0.46, size.height*0.52) * (1 - Double(i)*0.015)
                    let shape = CGRect(x:-radius,y:-radius*0.47,width:2*radius,height:radius*0.94)
                    ctx.stroke(Path(ellipseIn:shape),with:.color(ink.opacity(0.78)),lineWidth:0.75)
                }
            }.frame(maxHeight:width*0.63).accessibilityHidden(true)
            Spacer(minLength:3)
            Text(book.author).font(.system(size:width*0.074,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }.foregroundStyle(ink).padding(.horizontal,width*0.085).padding(.top,width*0.14).padding(.bottom,width*0.10)
        .frame(width:width,height:width*1.45).background(Color.printInk(base))
        .overlay(alignment:.leading) {
            LinearGradient(colors:[.black.opacity(0.32),.white.opacity(0.34),.black.opacity(0.15),.clear],startPoint:.leading,endPoint:.trailing).frame(width:width*0.085)
        }.clipShape(RoundedRectangle(cornerRadius:4)).shadow(color:.black.opacity(0.24),radius:4,x:4,y:3)
    }
}

struct BookReview: View {
    @ObservedObject var vm: Studio
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("Check the titles").folioTitle(34)
            Text("These are lines read from your photo. Correct the titles and authors. Leave any uncertain or unrelated lines unchecked.")
                .foregroundStyle(Color.captionInk)
            ScrollView {
                VStack(spacing:12) {
                    ForEach($vm.bookMatches) { $candidate in
                        HStack {
                            Toggle("Keep",isOn:$candidate.include).labelsHidden().toggleStyle(.checkbox)
                                .accessibilityLabel("Save " + candidate.title)
                            VStack(alignment:.leading,spacing:5) {
                                TextField("Title",text:$candidate.title)
                                TextField("Author (optional)",text:$candidate.author)
                            }
                            if candidate.confidence < 0.85 {
                                Image(systemName:"exclamationmark.circle").foregroundStyle(Color.ember)
                                    .help("Check the spelling")
                            }
                        }.textFieldStyle(.roundedBorder).insetCard(10)
                    }
                }
            }
            HStack {
                Button("Cancel") { vm.bookMatches = []; vm.panel = nil }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save selected books") { vm.saveMatches() }
                    .buttonStyle(InkButton(small:true))
                    .disabled(!vm.bookMatches.contains(where:{ $0.include }) ||
                              vm.bookMatches.contains(where:{ $0.include && $0.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }))
            }
        }.padding(28).frame(width:540,height:520).background(Color.paper)
    }
}
