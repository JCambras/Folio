import AppKit
import CoreText

/// Synthetic images only. No camera, accounts or user documents.
@main enum CaptureChecks {
    static func image(_ lines: [String], _ url: URL, inverted: Bool = false, ink: CGFloat = 0, facing: [String] = []) throws {
        let bitmap = CGContext(data:nil,width:1400,height:860,bitsPerComponent:8,bytesPerRow:0,
                               space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        bitmap.setFillColor(CGColor(gray:1,alpha:1))
        bitmap.fill(CGRect(x:0,y:0,width:1400,height:860))
        if inverted {
            bitmap.translateBy(x:1400,y:860)
            bitmap.rotate(by:.pi)
        }
        for (i,text) in lines.enumerated() {
            let label = NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:48,weight:.semibold),
                .foregroundColor:NSColor(white:ink,alpha:1)])
            bitmap.textPosition = CGPoint(x:80,y:730-i*112)
            CTLineDraw(CTLineCreateWithAttributedString(label),bitmap)
        }
        for (i,text) in facing.enumerated() {
            let label = NSAttributedString(string:text,attributes:[.font:NSFont.systemFont(ofSize:48,weight:.semibold),
                .foregroundColor:NSColor.black])
            bitmap.textPosition = CGPoint(x:820,y:730-i*112)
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
            let repeated = ["The same words appear on both pages.", "Only the printed number changes."]
            let pages = [
                ["Why does soup cool?", "Heat moves to cooler air.", "Evaporation carries away energy.", "A wider bowl exposes more water."],
                [],
                ["Why does ice float?", "Frozen water has a lower density.", "An ice cube displaces water.", "The water pushes the cube upward."],
                repeated + ["41"], repeated + ["41"], repeated + ["42"],
                ["Plants turn sunlight into energy.", "Leaves collect light for the plant.", "43"]
            ]
            for (i, page) in pages.enumerated() {
                try image(page,root.appendingPathComponent("page-\(i).png"),inverted:i == 6,ink:i == 6 ? 0.82 : (i == 3 ? 0.52 : 0))
            }
            try image(["Water flows", "from hills", "to streams", "and rivers", "44"],
                      root.appendingPathComponent("page-7.png"),
                      facing:["Wild birds", "fly south", "in late fall", "for warmth", "45"])
            for (i, degrees) in [20, 30].enumerated() {
                try image(["The reactor log for today.", "Temperature is \(degrees) degrees.", "Pressure holds steady.", "The pump keeps running.", "51"],
                          root.appendingPathComponent("page-\(8+i).png"))
            }
            let encode = Process()
            encode.executableURL = MediaTool.url
            encode.arguments = ["-nostdin","-loglevel","error","-framerate","1/2","-i",root.appendingPathComponent("page-%d.png").path,
                                "-vf","fps=12","-c:v","libx264","-pix_fmt","yuv420p","-an",movie.path]
            try encode.run()
            encode.waitUntilExit()
            guard encode.terminationStatus == 0 else { throw FolioError("Unable to make the test movie") }
            let pieces = try await Importer.read(movie) { _ in }
            guard pieces.count == 10, pieces[0].text.localizedCaseInsensitiveContains("soup"),
                  pieces[1].text.isEmpty, !pieces[1].warning.isEmpty, pieces[2].text.localizedCaseInsensitiveContains("ice")
            else { throw FolioError("A silent page turn must keep two distinct pages and an unreadable span. Received \(pieces.map(\.label))") }
            guard pieces[3].text.contains("41"), pieces[4].text.contains("42"),
                  pieces[3...4].allSatisfy({ $0.text.localizedCaseInsensitiveContains("same words") })
            else { throw FolioError("Keep consecutive numbered pages with identical prose, counting repeated views only once.") }
            guard pieces[3].label.hasSuffix("00:08") || pieces[3].label.hasSuffix("00:09")
            else { throw FolioError("Cite the clearer repeat at 8–9 seconds. Received \(pieces[3].label)") }
            guard pieces[5].text.localizedCaseInsensitiveContains("sunlight"),
                  pieces[5].text.localizedCaseInsensitiveContains("leaves")
            else { throw FolioError("Recover upside-down, low-contrast text before review.") }
            guard pieces[6].label.hasSuffix(" · left"), pieces[7].label.hasSuffix(" · right"),
                  pieces[6].text.localizedCaseInsensitiveContains("streams"),
                  !pieces[6].text.localizedCaseInsensitiveContains("birds"),
                  pieces[7].text.localizedCaseInsensitiveContains("birds"),
                  !pieces[7].text.localizedCaseInsensitiveContains("streams") else {
                throw FolioError("Facing pages must remain separate, in left-to-right reading order")
            }
            guard pieces[8].text.contains("20 degrees"), pieces[9].text.contains("30 degrees") else {
                throw FolioError("Keep both readings when a numbered slide changes one measurement. Received \(pieces.suffix(2).map(\.text))")
            }
            print("PASS silent video keeps numbered pages in order and one replaceable gap")
        } catch {
            FileHandle.standardError.write(Data("FAIL \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
