import SwiftUI

struct BookshelfPage: View {
    @ObservedObject var vm: Studio
    @FSState private var showingAdd = false
    @FSState private var title = ""
    @FSState private var author = ""
    @FSState private var selected: UUID?
    @FSState private var query = ""
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var matches: [ShelfBook] {
        (vm.shelf?.books ?? []).filter { query.isEmpty || ($0.title + " " + $0.author).localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        let books = matches
        let current = books.first(where: { $0.id == selected }) ?? books.first
        GeometryReader { geo in
            let compact = geo.size.width < 945
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: 9) {
                    Headline("Your bookshelf", size: compact ? 42 : 56, lines: 1, width: compact ? 96 : 104)
                    Spacer(minLength: 12)
                    if vm.shelf?.books.isEmpty == false {
                        TextField("", text: $query, prompt: Text("Search books").foregroundStyle(.hint)).sheetField()
                            .frame(width: compact ? 110 : 170).accessibilityLabel("Search books").padding(.trailing, 8)
                    }
                    Button("Add book") { showingAdd = true }.buttonStyle(InkButton(small: true, secondary: true))
                    Button("Scan shelf", action: vm.scanShelf).buttonStyle(InkButton(small: true))
                }.padding(.horizontal, 32).padding(.top, 6).padding(.bottom, 16)
                if books.isEmpty && !query.isEmpty {
                    ContentUnavailableView.search(text: query).frame(maxHeight: .infinity)
                } else {
                    GeometryReader { shelf in row(books, current: current, height: shelf.size.height, compact: compact) }
                }
                Rectangle().fill(.ink).frame(height: 6).accessibilityHidden(true)
                Text(books.isEmpty && query.isEmpty
                     ? "Scan a cover or a shelf, then check the titles. Add the material when you’re ready to listen."
                     : "Choose a book to see its episodes or make a new one.")
                    .padding(.horizontal, 32).padding(.top, 14).padding(.bottom, 18)
            }
        }
        .sheet(isPresented: $showingAdd) { adding.onSheet(.stone) }
    }

    private func row(_ books: [ShelfBook], current: ShelfBook?, height: CGFloat, compact: Bool) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(books) { book in
                    let hash = Fold.hash(book.title)
                    let open = book.id == current?.id
                    // Closed books vary in thickness and height, the way they do on a real shelf.
                    let wide: CGFloat = open ? (compact ? 196 : 236) : CGFloat(84 + hash % 30)
                    let tall: CGFloat = open ? height : height * (0.82 + CGFloat(hash % 14) / 100)
                    HStack(spacing: 0) {
                        Button {
                            withAnimation(reduced ? nil : .timingCurve(0.3, 0.7, 0.2, 1, duration: 0.3)) { selected = book.id }
                        } label: { BookCover(book: book, open: open, width: wide, height: tall) }
                        .buttonStyle(.plain).accessibilityLabel(book.title + " " + book.author)
                        .accessibilityAddTraits(open ? .isSelected : []).help(book.title)
                        if open { page(book).frame(width: compact ? 268 : 320, height: height).background { FoldedHalf() } }
                    }.onSheet(.of(book.title))
                }
                Button { showingAdd = true } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "plus").font(.system(size: 22, weight: .bold))
                        Text("Add book").font(.mona(14.5, 660))
                    }
                    .frame(width: 108, height: height * 0.8)
                    .overlay(Rectangle().strokeBorder(.line, style: StrokeStyle(lineWidth: 2, dash: [7, 5])))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).padding(.leading, books.isEmpty ? 0 : 9)
            }.padding(.horizontal, 32).frame(height: height, alignment: .bottom)
        }.scrollIndicators(.hidden)
    }

    /// The first page of an open book: who wrote it and what you've made from it.
    private func page(_ book: ShelfBook) -> some View {
        let editions = vm.library.filter { $0.bookID == book.id }
        return VStack(alignment: .leading, spacing: 11) {
            if !book.author.isEmpty { Text(book.author).subhead(25).lineLimit(3) }
            Text(editions.isEmpty ? "No episodes yet." : editions.count == 1 ? "One episode." : "\(editions.count) episodes.").font(.mona(18))
            Spacer(minLength: 0)
            Text("Bring pages, a recording or your own notes.").fixedSize(horizontal: false, vertical: true)
            Button("Make a podcast") { vm.plan(book: book) }.buttonStyle(InkButton(small: true))
            if editions.count > 1 {
                Menu {
                    ForEach(editions) { episode in
                        let time = episode.finished ? stamp(episode.duration) : stamp(Double(episode.options.seconds)) + " draft"
                        Button(time + ", " + episode.draft.title) { vm.pick(episode) }
                    }
                } label: { Text("Open an episode").modifier(InkFrame(small: true, secondary: true)) }.inkMenu()
            } else if let episode = editions.first {
                Button(episode.finished ? "Listen, " + stamp(episode.duration) : "Open draft") { vm.pick(episode) }
                    .buttonStyle(InkButton(small: true, secondary: true))
            }
        }
        .padding(.leading, 28).padding(.trailing, 20).padding(.vertical, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var adding: some View {
        VStack(alignment: .leading, spacing: 17) {
            Text("Add a book").subhead(28)
            TextField("", text: $title, prompt: Text("Book title").foregroundStyle(.hint)).sheetField().accessibilityLabel("Book title")
            TextField("", text: $author, prompt: Text("Author (optional)").foregroundStyle(.hint)).sheetField()
                .accessibilityLabel("Author, optional")
            HStack {
                Button("Cancel") { showingAdd = false }.keyboardShortcut(.cancelAction)
                    .buttonStyle(InkButton(small: true, secondary: true))
                Spacer()
                Button("Add to bookshelf") {
                    do { selected = try vm.confirmBook(title: title, author: author).id; query = ""; title = ""; author = "" }
                    catch { vm.problem = error.localizedDescription }
                    showingAdd = false
                }
                .keyboardShortcut(.defaultAction).buttonStyle(InkButton(small: true))
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.padding(.top, 6)
        }.padding(28).frame(width: 420).background(.ground)
    }
}

/// A closed book shows its spine. The open one shows its cover.
private struct BookCover: View {
    let book: ShelfBook
    let open: Bool
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .bottom) {
            if open {
                Rectangle().fill(.ground)
                SheetArt(seed: book.title, style: .ink).frame(width: width, height: height * 0.46)
                Headline(book.title, size: 38, fitting: width - 36, lines: 6, weight: 820, width: 84)
                    .padding(18).frame(width: width, height: height, alignment: .topLeading)
            } else {
                SpineShade()
                SheetArt(seed: book.title, style: .ink).frame(width: width, height: min(width, height * 0.24))
                let room = height - min(width, height * 0.24) - 34
                Text(book.title).font(.mona(30, 820, width: 80)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.45)
                    .frame(width: room, alignment: .leading)
                    .rotationEffect(.degrees(90)).frame(width: width, height: room)
                    .padding(.top, 20).frame(height: height, alignment: .top)
            }
        }.frame(width: width, height: height).clipped().contentShape(Rectangle())
    }
}

/// A spine curves away from the light at both edges.
private struct SpineShade: View {
    @Environment(\.face) private var face
    var body: some View {
        let ground = Color.printInk(face.ground), shade = Color.printInk(face.shade)
        LinearGradient(stops: [.init(color: shade, location: 0), .init(color: ground, location: 0.34),
                               .init(color: ground, location: 0.66), .init(color: shade, location: 1)],
                       startPoint: .leading, endPoint: .trailing)
    }
}

struct BookReview: View {
    @ObservedObject var vm: Studio
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Check the titles").subhead(30)
            Text("These are lines read from your photo. Correct the titles and authors. Leave any uncertain or unrelated lines unchecked.")
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach($vm.bookMatches) { $candidate in
                        SheetLine()
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Toggle("Keep", isOn: $candidate.include).labelsHidden().toggleStyle(.checkbox)
                                .accessibilityLabel("Save " + candidate.title)
                            VStack(alignment: .leading, spacing: 2) {
                                TextField("Title", text: $candidate.title).font(.mona(18, 700))
                                TextField("Author (optional)", text: $candidate.author)
                            }.textFieldStyle(.plain)
                            if candidate.isLowConfidence { Text("Check the spelling").font(.mona(13.5, 660)) }
                        }.padding(.vertical, 10)
                    }
                }.padding(.trailing, 8)
            }
            HStack {
                Button("Cancel") { vm.bookMatches = []; vm.panel = nil }.keyboardShortcut(.cancelAction)
                    .buttonStyle(InkButton(small: true, secondary: true))
                Spacer()
                Button("Save selected books") { vm.saveMatches() }
                    .buttonStyle(InkButton(small: true))
                    .disabled(!vm.bookMatches.contains(where: { $0.include }) ||
                              vm.bookMatches.contains(where: { $0.include && $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }))
            }
        }.padding(28).frame(width: 540, height: 520).background(.ground)
    }
}
