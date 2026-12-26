import AppKit
import AVFoundation
import SwiftUI
import ImageIO
import UniformTypeIdentifiers

/// A small, local preview. Only the first page, frame or image is decoded.
/// These previews are never written into an episode or sent to its voices.
struct SourcePreview: Sendable {
    let detail: String
    let image: CGImage?

    static func load(_ source: InputItem) async -> SourcePreview {
        if let text = source.body {
            let count = text.split(whereSeparator: { $0.isWhitespace }).count
            return SourcePreview(detail: "\(count.formatted()) " + (count == 1 ? "word" : "words"), image: nil)
        }
        guard let url = source.url, url.isFileURL else { return .init(detail: "Document", image: nil) }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension
        if ext.lowercased() == "pdf", let pdf = CGPDFDocument(url as CFURL) {
            let count = pdf.numberOfPages
            let label = "\(count) " + (count == 1 ? "page" : "pages")
            guard !pdf.isEncrypted || pdf.isUnlocked, let page = pdf.page(at: 1),
                  let bitmap = CGContext(data: nil, width: 120, height: 156, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            else { return .init(detail: "PDF", image: nil) }
            let box = CGRect(x: 0, y: 0, width: 120, height: 156)
            bitmap.setFillColor(CGColor(gray: 1, alpha: 1))
            bitmap.fill(box)
            bitmap.concatenate(page.getDrawingTransform(.cropBox, rect: box, rotate: 0, preserveAspectRatio: true))
            bitmap.drawPDFPage(page)
            return .init(detail: label, image: bitmap.makeImage())
        }
        // The player and file preview must agree, including when media metadata services are offline.
        if ["mp3","wav","m4a","aac","caf","aiff","flac"].contains(ext.lowercased()),
           let seconds = try? FolioAudio.duration(url) {
            return .init(detail:stamp(seconds), image:nil)
        }
        if let type = UTType(filenameExtension: ext) {
            if type.conforms(to: .image), let image = CGImageSourceCreateWithURL(url as CFURL, nil) {
                let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 240]
                return .init(detail: "Image", image: CGImageSourceCreateThumbnailAtIndex(image, 0, options as CFDictionary))
            }
            if type.conforms(to: .movie) || type.conforms(to: .audio) {
                let asset = AVURLAsset(url: url)
                let seconds = (try? await asset.load(.duration))?.seconds ?? 0
                let label = seconds.isFinite && seconds > 0 && seconds < 1e8 ? stamp(seconds) : ext.uppercased()
                if type.conforms(to: .movie), !Task.isCancelled {
                    let reader = AVAssetImageGenerator(asset: asset)
                    reader.appliesPreferredTrackTransform = true
                    reader.maximumSize = CGSize(width: 240, height: 240)
                    let frame = try? await reader.image(at: .zero)
                    return .init(detail: label, image: frame?.image)
                }
                return .init(detail: label, image: nil)
            }
        }
        return .init(detail: ext.isEmpty ? "Document" : String(ext.uppercased().prefix(8)), image: nil)
    }
}

/// The material for an episode, listed on the sheet it belongs to.
struct SourceWell: View {
    @ObservedObject var vm: Studio
    /// How many sources to list before pointing to the rest.
    let shown: Int
    let asksQuestion: Bool
    let focusing: FocusState<Bool>.Binding
    @FSState private var details = [UUID: String]()
    private var hidden: Int { vm.items.count > shown ? vm.items.count - max(0, shown - 1) : 0 }
    private var listed: [InputItem] { Array(vm.items.prefix(hidden > 0 ? max(0, shown - 1) : shown)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(listed) { item in
                row(item.body == nil ? item.label : Jacket.suggestion([item]), details[item.id] ?? "")
            }
            if hidden > 0 { row("\(hidden) \(listed.isEmpty ? "sources" : "more sources")", "Review") }
            SheetLine()
            HStack(spacing: 20) {
                Button("Add files", action: vm.browse).help("Add files (⌘O)")
                Button("Review") { vm.panel = .files }.help("Review, reorder or remove sources")
                Button("Clear") { vm.priorItems = vm.items; vm.items = [] }.help("Remove all sources")
            }.buttonStyle(WordButton()).padding(.vertical, 7)
            if asksQuestion {
                HStack(spacing: 10) {
                    TextField("", text: $vm.question, prompt: Text("What do you want to understand?").foregroundStyle(.hint))
                        .focused(focusing)
                        .accessibilityLabel("Optional episode focus").help("Optional focus for the script")
                        .onSubmit { focusing.wrappedValue = false }
                    if !vm.question.isEmpty {
                        Button { vm.question = "" } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)) }
                            .buttonStyle(.plain).accessibilityLabel("Clear focus")
                    }
                }.sheetField().padding(.top, 3)
            }
        }
        .task(id: listed.map(\.id)) {
            for item in listed where details[item.id] == nil {
                let preview = await SourcePreview.load(item)
                if Task.isCancelled { return }
                details[item.id] = preview.detail
            }
        }
    }

    private func row(_ name: String, _ detail: String) -> some View {
        VStack(spacing: 0) {
            SheetLine()
            Button { vm.panel = .files } label: {
                HStack(spacing: 14) {
                    Text(name).font(.mona(15, 660)).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text(detail).foregroundStyle(.quiet).fixedSize()
                }.lineLimit(1).padding(.vertical, 10).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help("Review, reorder or remove sources")
            .accessibilityLabel("Review sources, " + name)
        }
    }
}
