import Foundation


struct FolioError: LocalizedError, Sendable {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
struct SourcePiece: Codable, Hashable, Sendable {
    var label: String
    var text: String
    var warning: String = ""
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
