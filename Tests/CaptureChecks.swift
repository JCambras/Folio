import AppKit
import CoreText

/// Synthetic images only. No camera, accounts or user documents.
@main enum CaptureChecks {
    static func image(_ lines: [String], _ url: URL) throws {
        let bitmap = CGContext(data:nil,width:1400,height:860,bitsPerComponent:8,bytesPerRow:0,
                               space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        bitmap.setFillColor(CGColor(gray:1,alpha:1))
        bitmap.fill(CGRect(x:0,y:0,width:1400,height:860))
        for (i,text) in lines.enumerated() {
            let label = NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:48,weight:.semibold)])
            bitmap.textPosition = CGPoint(x:80,y:730-i*112)
            CTLineDraw(CTLineCreateWithAttributedString(label),bitmap)
        }
        try NSBitmapImageRep(cgImage:bitmap.makeImage()!).representation(using:.png,properties:[ : ])!.write(to:url)
    }
    static func main() async {
        do {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
            defer { try? FileManager.default.removeItem(at:root) }
            let photo = root.appendingPathComponent("shelf.png")
            try image(["The Time Machine", "The Great Gatsby", "Pride and Prejudice"], photo)
            let books = try await Importer.shelfCandidates(photo)
            guard ["time machine","gatsby","prejudice"].allSatisfy({ term in books.contains { $0.title.localizedCaseInsensitiveContains(term) } })
            else { throw FolioError("Expected three editable spine suggestions, got \(books.map(\.title))") }
            print("PASS shelf photo yields three separate title suggestions")
            let movie = root.appendingPathComponent("pages.mp4")
            let pages = [
                ["Why does soup cool?", "Heat moves to cooler air.", "Evaporation carries away energy.", "A wider bowl exposes more water."],
                [],
                ["Why does ice float?", "Frozen water has a lower density.", "An ice cube displaces water.", "The water pushes the cube upward."]
            ]
            for (i, page) in pages.enumerated() { try image(page,root.appendingPathComponent("page-\(i).png")) }
            let encode = Process()
            encode.executableURL = MediaTool.url
            encode.arguments = ["-nostdin","-loglevel","error","-framerate","1/2","-i",root.appendingPathComponent("page-%d.png").path,
                                "-vf","fps=12","-c:v","libx264","-pix_fmt","yuv420p","-an",movie.path]
            try encode.run()
            encode.waitUntilExit()
            guard encode.terminationStatus == 0 else { throw FolioError("Unable to make the test movie") }
            let pieces = try await Importer.read(movie) { _ in }
            guard pieces.count == 3, pieces[0].text.localizedCaseInsensitiveContains("soup"),
                  pieces[1].text.isEmpty, !pieces[1].warning.isEmpty, pieces[2].text.localizedCaseInsensitiveContains("ice")
            else { throw FolioError("A silent page turn must keep two distinct pages and an unreadable span. Received \(pieces.map(\.label))") }
            print("PASS silent video keeps two distinct pages in order with a replaceable gap")
        } catch {
            FileHandle.standardError.write(Data("FAIL \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
