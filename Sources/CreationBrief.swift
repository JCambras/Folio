import Foundation

/// One local creation in progress. Persist only the inputs needed to resume,
/// never the defaults domain, provider credentials or permission to dispatch.
struct CreationBrief: Codable {
    var id = UUID()
    var revision = UUID()
    var items: [InputItem]
    let options: WriteOptions
    let book: ShelfBook?
    let jacket: Jacket
    let review: Bool
    let voices: RenderSettings
    var imported = 0
    // Older checkpoints completed a prefix. Reordering can put a new file
    // before an imported one, including a capture with every passage skipped.
    var importedIDs: Set<UUID>?
    var completed: Set<UUID> {
        importedIDs ?? Set(items.prefix(max(0,imported)).map(\.id))
    }
    var reviewing = false
    var returnToReview: Bool? // Older checkpoints omit this flag.
    var pieces = [SourcePiece]()
    var removedGaps = [SourcePiece]()

    mutating func reviseInputs(_ next: [InputItem]) {
        let kept = completed.intersection(next.map(\.id))
        let oldOrder = items.map(\.id).filter(kept.contains)
        items = next
        revision = UUID()
        importedIDs = kept
        imported = kept.count
        pieces.removeAll { $0.captureID.map(kept.contains) != true }
        removedGaps.removeAll { $0.captureID.map(kept.contains) != true }
        if oldOrder != next.map(\.id).filter(kept.contains) { orderByCapture() }
        if reviewing && imported < items.count {
            reviewing = false
            returnToReview = true
        }
    }

    // Keep the reviewer's order within each capture. A skipped passage still
    // needs its position among the other passages if repaired after writing.
    mutating func orderByCapture() {
        let rank = Dictionary(items.enumerated().map { ($0.element.id, $0.offset) },
                              uniquingKeysWith: { first, _ in first })
        func position(_ piece: SourcePiece) -> Int { piece.captureID.flatMap { rank[$0] } ?? .max }
        pieces.sort { position($0) < position($1) }
        let all = pieces + removedGaps
        let ordered = all.indices.sorted {
            (position(all[$0]), all[$0].sourceOrder ?? Int.max) <
            (position(all[$1]), all[$1].sourceOrder ?? Int.max)
        }
        for (order, index) in ordered.enumerated() {
            if index < pieces.count { pieces[index].sourceOrder = order }
            else { removedGaps[index - pieces.count].sourceOrder = order }
        }
    }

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

    func requireCurrent() throws {
        guard case .pending(let saved)? = try Self.load(), saved.id == id, saved.revision == revision else {
            throw FolioError("The saved sources changed. Reopen the current review before editing or writing.")
        }
    }

    func save() throws {
        try Checkpoint.pending(self).save()
    }

    mutating func saveImportProgress() throws {
        try requireCurrent()
        revision = UUID()
        try save()
    }
}
