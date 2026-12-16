import Foundation

/// Session-independent navigation helpers, shared by the player and reading pane.
enum ReaderIndex {
    static func chapter(at seconds: Double, marks: [Double], count: Int) -> Int {
        marks.prefix(count).lastIndex(where: { $0 <= seconds }) ?? 0
    }

    /// Sources are chapter references. They do not imply a line-by-line citation.
    static func references(for chapter: SectionDraft, in pieces: [SourcePiece]) -> [SourcePiece] {
        let names = Set(chapter.source.components(separatedBy: " | "))
        return pieces.filter { names.contains($0.label) }
    }

    /// Chapter starts come from the mix. In between them, estimate speaker turns
    /// by word share, using the chapter boundary to reset any drift.
    static func turnStarts(_ lines: [SpokenLine], from start: Double, to end: Double) -> [Double] {
        let words = lines.map { max(1, $0.text.split(whereSeparator: \.isWhitespace).count) }
        let perWord = max(0, end - start) / Double(max(words.reduce(0, +), 1))
        var count = 0
        return words.map { length in
            defer { count += length }
            return start + Double(count) * perWord
        }
    }

    static func question(_ text: String) -> (prompt: String, answer: String?) {
        let separator = "\nAnswer — "
        if let range = text.range(of: separator) {
            return (String(text[..<range.lowerBound]), String(text[range.upperBound...]))
        }
        // The original sample uses one-line question/answer pairs.
        if let split = text.range(of: "? "), !text[split.upperBound...].isEmpty {
            return (String(text[...split.lowerBound]), String(text[split.upperBound...]))
        }
        return (text, nil)
    }
}
