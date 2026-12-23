import Foundation

/// One local creation in progress. Persist only the inputs needed to resume,
/// never the defaults domain, provider credentials or permission to dispatch.
struct CreationBrief: Codable {
    var id = UUID()
    var revision = UUID()
    let items: [InputItem]
    let options: WriteOptions
    let book: ShelfBook?
    let jacket: Jacket
    let review: Bool
    let voices: RenderSettings
    var imported = 0
    var reviewing = false
    var returnToReview: Bool? // Older checkpoints omit this flag.
    var pieces = [SourcePiece]()
    var removedGaps = [SourcePiece]()

    static let file = FolioPaths.root.appendingPathComponent("ActiveBrief.json")

    enum Checkpoint: Codable {
        case pending(CreationBrief)
        case script(UUID)

        func save() throws {
            try JSONEncoder().encode(self).write(to:CreationBrief.file,options:.atomic)
        }
    }

    static func load() throws -> Checkpoint? {
        guard FileManager.default.fileExists(atPath:file.path) else { return nil }
        return try JSONDecoder().decode(Checkpoint.self,from:Data(contentsOf:file))
    }

    func save() throws {
        try Checkpoint.pending(self).save()
    }
}
