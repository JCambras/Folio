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
    var cast: HostCast?
    func withHosts(_ profile: ShowProfile?) -> Self {
        guard let profile else { return self }
        var options = self
        options.hostA = profile.hostA
        options.hostB = profile.hostB
        options.persona = profile.instructions
        options.cast = profile.cast
        return options
    }
    var seconds: Int {
        didSet { if seconds != oldValue && flexible == true { flexible = false } }
    }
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
    var flexibleLimit: Int { seconds + min(seconds / 5, 180) }
    var limit: Double { Double(flexible == true ? flexibleLimit : seconds) }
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
enum OriginalHost: String, CaseIterable, Codable, Sendable {
    case eleanor = "Eleanor", marcus = "Marcus", sophie = "Sophie", james = "James", maya = "Maya"
    case jack = "Jack", olivia = "Olivia", theo = "Theo", grace = "Grace", finn = "Finn"
}

struct MacVoices: Codable, Hashable, Sendable {
    var a: String?
    var b: String?
    func identifier(_ host: Int) -> String? { host == 0 ? a : b }
}

struct HostCast: Codable, Hashable, Sendable {
    var first: OriginalHost?
    var second: OriginalHost?
    var voices: MacVoices?
    func speaker(_ index: Int) -> OriginalHost? { index == 0 ? first : second }
}

struct ShowProfile: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var hostA: String
    var hostB: String
    var instructions: String
    var cast: HostCast?
}
enum FolioPaths {
    static let root: URL = {
        if let test = ProcessInfo.processInfo.environment["FOLIO_TEST_ROOT"] { return URL(fileURLWithPath:test,isDirectory:true) }
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Folio", isDirectory:true)
        try? FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        return root
    }()
}
enum MediaTool {
    static let url: URL? = {
        let candidates = [Bundle.main.url(forResource:"ffmpeg",withExtension:nil), Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("ffmpeg"), URL(fileURLWithPath:"/opt/homebrew/bin/ffmpeg"),URL(fileURLWithPath:"/usr/local/bin/ffmpeg")]
        return candidates.compactMap{$0}.first { FileManager.default.isExecutableFile(atPath:$0.path) }
    }()
}
