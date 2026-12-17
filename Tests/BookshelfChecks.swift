import Foundation

@main enum BookshelfChecks {
    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let url = root.appendingPathComponent("shelf.json")
        var shelf = try Bookshelf(file:url)
        let first = try shelf.confirm(title:"The Time Machine",author:"H. G. Wells")
        let repeatScan = try shelf.confirm(title:" THE   TIME machine ",author:"H. G. Wells")
        let saved = try Bookshelf(file:url)
        precondition(first.id == repeatScan.id && saved.books == [first])
        print("PASS repeated scans keep one book across launches without creating an episode")
    }
}
