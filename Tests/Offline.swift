import Foundation

@main struct OfflineChecks {
    static func main() async throws {
        guard let destination = ProcessInfo.processInfo.environment["FOLIO_TEST_ROOT"],
              destination.hasPrefix("/"), destination.hasSuffix("/fixtures"),
              FolioPaths.root.path == destination,
              FileManager.default.fileExists(atPath: destination + "/.isolated"),
              ProcessInfo.processInfo.environment["FOLIO_READING_MODE"] == "1"
        else { throw FolioError("Use Tests/check.sh to provide an isolated scratch directory.") }
        try await ElevenFixtures.main()
        try await PersonaFixtures.main()
        try await WriterFixtures.main()
        try await AudioFixtures.main()
        print("All offline checks passed.")
    }
}
