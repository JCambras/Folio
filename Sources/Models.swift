import Foundation


struct FolioError: LocalizedError, Sendable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
struct BookMatch: Identifiable, Sendable {
    let id = UUID()
    var title: String
    var author: String
    let confidence: Double
    var include = false
    var isLowConfidence: Bool { confidence < 0.85 }

    init(title: String, author: String = "", confidence: Double) {
        self.title = title
        self.author = author
        self.confidence = confidence
        include = !isLowConfidence
    }
}
struct SourcePiece: Codable, Hashable, Sendable {
    /// Frame timestamps identify the capture. They are never spoken evidence.
    var withoutFrameMarkers: String {
        text.replacingOccurrences(of: #"(?m)^\[(?:On screen|Visual interpretation) · [0-9:]+\]\s*"#, with: "", options: .regularExpression)
    }

    var label: String
    var text: String
    var warning: String = ""
    // One capture can supply many locations. An unreadable location keeps
    // its passage ID through correction. Legacy records may lack either ID.
    var passageID: UUID? = UUID()
    var captureID: UUID? = UUID()
    var sourceOrder: Int?
    struct PDFLocation: Codable, Hashable, Sendable {
        let page: Int
        let total: Int
    }
    var pdfLocation: PDFLocation?

    // Only count fully enumerated documents. A page may have separate
    // columns and a diagram, so a passage count is not a page count.
    static func coverage(_ items: [SourcePiece]) -> String {
        let unknown = "Coverage unknown."
        guard !items.isEmpty, items.allSatisfy({ $0.captureID != nil && $0.pdfLocation != nil }) else { return unknown }
        var total = 0, readable = 0
        for document in Dictionary(grouping: items, by: \.captureID).values {
            let pages = Dictionary(grouping: document, by: \.pdfLocation)
            guard document.allSatisfy({ item in
                guard let location = item.pdfLocation else { return false }
                return location.total == pages.count && (1...pages.count).contains(location.page)
            }) else { return unknown }
            total += pages.count
            for page in pages.values where !page.contains(where: \.isGap) {
                guard page.allSatisfy({ $0.warning.isEmpty }) else { return unknown }
                readable += 1
            }
        }
        return "\(readable) of \(total) PDF pages readable (\(readable * 100 / total)%)"
    }

    var isGap: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var reviewStatus: String { isGap ? "Missing" : (warning.isEmpty ? "Readable" : "Uncertain") }
    var scanNumber:Int? {
        guard label.contains(" · p. ") else{return nil}
        return Int(label.components(separatedBy:" · p. ").last ?? "")
    }
}
enum CreationMode: String, Codable, Sendable {
    case quick = "Quick Create"
    case producer = "Producer Mode"
}

struct EpisodePlan: Codable, Hashable, Sendable {
    var thesis = ""
    var conclusion = ""

    var isEmpty: Bool { thesis.isEmpty && conclusion.isEmpty }

    /// These lines are listener-authored script, never source passages.
    func apply(to draft: inout Draft, question: String, solo: Bool) {
        guard !draft.sections.isEmpty else { return }
        var opening = [SpokenLine]()
        if !question.isEmpty { opening.append(.init(host:solo ? 0 : 1, text:question, studyPrompt:question)) }
        if !thesis.isEmpty { opening.append(.init(host:0, text:thesis)) }
        draft.sections[0].lines.insert(contentsOf:opening, at:0)
        if !conclusion.isEmpty {
            let last = draft.sections.count - 1
            draft.sections[last].lines.append(.init(host:0, text:conclusion))
        }
    }
}

struct WriteOptions: Codable, Hashable, Sendable {
    var seconds: Int
    var focus: String
    var style: String
    var level: String
    var solo: Bool
    var hostA: String
    var hostB: String
    var persona: String
    var episodePlan: EpisodePlan? = nil
    var creationMode: CreationMode? = nil
    var flexible: Bool? = nil  // Older drafts default to Fit my time.
    var limit: Double { Double(seconds) + (flexible == true ? min(Double(seconds) / 5, 180) : 0) }
}
struct Draft: Codable, Hashable, Sendable {
    var title: String
    var sections: [SectionDraft]
    var takeaways: [String]
    var quiz: [String]
    var notice: String
}
struct SectionDraft: Codable, Hashable, Sendable {
    var title: String
    var lines: [SpokenLine]
    var source: String
    var passageIDs: [UUID]? = nil
    var keyIdea: String? = nil
    var recall: String? = nil

    func hasAmbiguousReference(in pieces: [SourcePiece]) -> Bool {
        guard passageIDs == nil else { return false }
        let labels = Set(source.components(separatedBy: " | "))
        var seen = Set<String>()
        for piece in pieces where labels.contains(piece.label) || source == piece.label {
            if !seen.insert(piece.label).inserted { return true }
        }
        return false
    }

    func references(in pieces: [SourcePiece]) -> [SourcePiece] {
        if let passageIDs {
            let ids = Set(passageIDs)
            return pieces.filter { $0.passageID.map(ids.contains) == true }
        }
        guard !hasAmbiguousReference(in: pieces) else { return [] }
        let labels = Set(source.components(separatedBy:" | "))
        return pieces.filter { labels.contains($0.label) || source == $0.label }
    }
}
struct SpokenLine: Codable, Hashable, Sendable {
    var host: Int
    var text: String
    var studyPrompt: String? = nil
    struct Review: Codable, Hashable, Sendable {
        enum Reading: String, Codable, Sendable { case paraphrase, interpretation, commentary }
        let statement: String
        let passageID: UUID
        let excerpt: String
        let reading: Reading
    }
    var reviews: [Review]? = nil
}
/// Everything heard in the earlier parts, so the next one can move on.
/// Kept with the episode in case the listener deletes the earlier parts.
struct Continuation: Codable, Hashable, Sendable {
    var part: Int
    var title: String
    var heard: [SectionDraft]
}
struct ShowProfile: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var hostA: String
    var hostB: String
    var instructions: String
}
enum FolioPaths {
    static let root: URL = {
        if let test = ProcessInfo.processInfo.environment["FOLIO_TEST_ROOT"] { return URL(fileURLWithPath:test,isDirectory:true) }
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Folio", isDirectory:true)
        try? FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        return root
    }()
}
extension SourcePiece {
    /// Whether a later frame shows the same page again. Recognition varies between frames, so most
    /// words must match. Figures, equations and negations must all match, because changing
    /// one of them can state a different fact.
    static func sameReading(_ earlier: String, _ later: String) -> Bool {
        guard decisive(earlier) == decisive(later) else { return false }
        let words = Set(later.lowercased().split(separator: " "))
        let before = Set(earlier.lowercased().split(separator: " "))
        let common = words.intersection(before).count
        return common >= 4 && common * 5 >= min(words.count, before.count) * 4
    }
    private static func decisive(_ text: String) -> [String] {
        // Drop the punctuation around a word, but keep a leading decimal point. A dose of .5 mg is not 5 mg.
        text.lowercased().split(whereSeparator:\.isWhitespace).map { word in
                String(word.drop { "(\"“;:".contains($0) }.reversed().drop { ".,;:)\"”".contains($0) }.reversed())
            }
            .filter { word in
                word == "-" || word.contains { $0.isNumber || "+−=<>≤≥×÷±".contains($0) }
                    || ["no","not","never","nor","without","cannot"].contains(word) || word.hasSuffix("n't") || word.hasSuffix("n’t")
            }
    }
}
enum MediaTool {
    static let url: URL? = {
        let candidates = [Bundle.main.url(forResource:"ffmpeg",withExtension:nil), Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("ffmpeg"), URL(fileURLWithPath:"/opt/homebrew/bin/ffmpeg"),URL(fileURLWithPath:"/usr/local/bin/ffmpeg")]
        return candidates.compactMap{$0}.first { FileManager.default.isExecutableFile(atPath:$0.path) }
    }()
}
