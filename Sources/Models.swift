import Foundation


struct FolioError: LocalizedError, Sendable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
struct BookMatch: Identifiable, Sendable {
    let id = UUID()
    var title: String
    var author = ""
    var confidence: Double
    var include = false
}
struct SourcePiece: Codable, Hashable, Sendable {
    var label: String
    var text: String
    var warning: String = ""
    var passageID: UUID? = UUID()
    var scanNumber:Int? {
        guard label.contains(" · p. ") else{return nil}
        return Int(label.components(separatedBy:" · p. ").last ?? "")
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
    var flexible: Bool? = nil  // Older drafts default to Fit my time.
    var limit: Double { Double(seconds) + (flexible == true ? min(Double(seconds) / 5, 180) : 0) }
}
struct Draft: Codable, Hashable, Sendable {
    var title: String
    var sections: [SectionDraft]
    var takeaways: [String]
    var quiz: [String]
    var notice: String

    mutating func removeChapter(at index: Int) {
        guard sections.count > 1, sections.indices.contains(index) else { return }
        let originalCount = sections.count
        sections.remove(at:index)
        let picks = sections.count <= 3 ? Array(sections.indices) : [0, sections.count / 2, sections.count - 1]
        // Older drafts only saved episode-level guides. Keep those items when
        // they map one-to-one, otherwise rebuild from the remaining chapters.
        if takeaways.count == originalCount && sections.allSatisfy({ $0.keyIdea == nil }) {
            takeaways.remove(at:index)
        } else {
            takeaways = picks.map { sections[$0].keyIdea ?? sections[$0].title }
        }
        if quiz.count == originalCount && sections.allSatisfy({ $0.recall == nil }) {
            quiz.remove(at:index)
        } else {
            quiz = picks.map { sections[$0].recall ?? "How would you explain “" + sections[$0].title + "” in your own words?" }
        }
    }
}
struct SectionDraft: Codable, Hashable, Sendable {
    var title: String
    var lines: [SpokenLine]
    var source: String
    var passageIDs: [UUID]? = nil
    var keyIdea: String? = nil
    var recall: String? = nil

    func references(in pieces: [SourcePiece]) -> [SourcePiece] {
        if let passageIDs {
            let ids = Set(passageIDs)
            return pieces.filter { $0.passageID.map(ids.contains) == true }
        }
        let labels = Set(source.components(separatedBy:" | "))
        return pieces.filter { labels.contains($0.label) || source == $0.label }
    }
}
struct SpokenLine: Codable, Hashable, Sendable {
    var host: Int
    var text: String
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
enum MediaTool {
    static let url: URL? = {
        let candidates = [Bundle.main.url(forResource:"ffmpeg",withExtension:nil), Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("ffmpeg"), URL(fileURLWithPath:"/opt/homebrew/bin/ffmpeg"),URL(fileURLWithPath:"/usr/local/bin/ffmpeg")]
        return candidates.compactMap{$0}.first { FileManager.default.isExecutableFile(atPath:$0.path) }
    }()
}
