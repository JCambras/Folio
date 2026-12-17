import Foundation

/// A book may be saved before any pages, episodes or recordings exist.
struct ShelfBook: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    var author: String

    private func normalized(_ value: String) -> String {
        value.folding(options:[.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
                      locale:Locale(identifier:"en_US_POSIX"))
            .components(separatedBy:CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator:" ")
    }

    func matches(_ other: ShelfBook) -> Bool {
        normalized(title) == normalized(other.title) && normalized(author) == normalized(other.author)
    }
}

struct Bookshelf {
    private let file: URL
    private(set) var books: [ShelfBook]

    init(file: URL = FolioPaths.root.appendingPathComponent("Bookshelf.json")) throws {
        self.file = file
        books = FileManager.default.fileExists(atPath:file.path)
            ? try JSONDecoder().decode([ShelfBook].self,from:Data(contentsOf:file)) : []
    }

    @discardableResult
    mutating func confirm(title: String, author: String) throws -> ShelfBook {
        let book = ShelfBook(title:title.trimmingCharacters(in:.whitespacesAndNewlines),
                             author:author.trimmingCharacters(in:.whitespacesAndNewlines))
        guard book.title.contains(where: { $0.isLetter || $0.isNumber }) else {
            throw FolioError("Check the book title before saving it.")
        }
        if let prior = books.first(where: { $0.matches(book) }) { return prior }
        let next = books + [book]
        try JSONEncoder().encode(next).write(to:file,options:.atomic)
        books = next
        return book
    }
}
