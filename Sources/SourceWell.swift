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

struct SourceWell: View {
    @ObservedObject var vm: Studio
    let first: InputItem
    let compact: Bool
    let focusing: FocusState<Bool>.Binding
    @FSState private var preview: SourcePreview?
    private var multiple: Bool { vm.items.count > 1 }
    private var title: String {
        if multiple { return "\(vm.items.count) sources" }
        if first.body != nil { return Jacket.suggestion([first]) }
        return first.label
    }
    private var detail: String {
        if multiple { return vm.items.prefix(3).map(\.label).joined(separator: "  ·  ") }
        return [preview?.detail, "Review"].compactMap { $0 }.joined(separator: "  ·  ")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Button { vm.panel = .files } label: {
                    HStack(spacing: 14) {
                        thumbnail
                        VStack(alignment: .leading, spacing: 5) {
                            Text(title).font(.system(size: 16, weight: .semibold)).truncationMode(.middle)
                            HStack(spacing: 6) {
                                Text(detail).font(.system(size: 13, weight: .medium))
                                Image(systemName: "chevron.right").font(.caption.bold())
                            }.foregroundStyle(Color.lagoon)
                        }.lineLimit(1)
                        Spacer(minLength: 0)
                    }.contentShape(Rectangle())
                }
                .help("Review, reorder or remove sources")
                .accessibilityLabel("Review sources, " + title)
                Button(action: vm.browse) {
                    Image(systemName: "plus").font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.lagoon).frame(width: 34, height: 34)
                        .background(Color.panelInk, in: Circle())
                }.help("Add files (⌘O)").accessibilityLabel("Add files")
            }
            .padding(.horizontal, 17).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.mintWash)
            HStack(spacing: 10) {
                Image(systemName: "scope").foregroundStyle(Color.lapis)
                TextField("What do you want to understand?", text: $vm.question)
                    .font(.system(size: 14)).textFieldStyle(.plain).focused(focusing)
                    .accessibilityLabel("Optional episode focus").help("Optional focus for the script")
                    .onSubmit { focusing.wrappedValue = false }
                if !vm.question.isEmpty {
                    Button { vm.question = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.captionInk)
                    }.accessibilityLabel("Clear focus")
                }
            }
            .padding(.horizontal, 16).frame(height: compact ? 42 : 49)
            .background(Color.panelInk)
        }
        .buttonStyle(.plain)
        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous)
            .strokeBorder(focusing.wrappedValue ? Color.lapis : Color.lagoon.opacity(0.32)))
        .task(id: first.id) {
            preview = nil
            let result = await SourcePreview.load(first)
            if !Task.isCancelled { preview = result }
        }
    }

    private var thumbnail: some View {
        let w: CGFloat = compact ? 37 : 45
        let shape = RoundedRectangle(cornerRadius: 4, style: .continuous)
        return ZStack {
            if multiple {
                shape.fill(Color.tangerine).rotationEffect(.degrees(-13)).offset(x: -5)
                shape.fill(Color.cobalt).rotationEffect(.degrees(11)).offset(x: 4)
            }
            ZStack {
                Color.white
                if let image = preview?.image {
                    Image(decorative: image, scale: 2).resizable().scaledToFill()
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        Rectangle().fill(Color.tangerine).frame(width: w * 0.43, height: 4)
                        ForEach(0..<5, id: \.self) { line in
                            Capsule().fill(Color.navy.opacity(0.75)).frame(width: w * (line == 4 ? 0.4 : 0.65), height: 1.4)
                        }
                    }
                }
            }.frame(width: w, height: w * 1.29).clipShape(shape)
             .overlay(shape.strokeBorder(.white, lineWidth: 2))
             .shadow(color: Color.navy.opacity(0.16), radius: 3, y: 2)
             .overlay(alignment: .bottomTrailing) {
                 Image(systemName: "checkmark.circle.fill").font(.system(size: 17, weight: .bold))
                     .foregroundStyle(Color.lagoon).background(Color.panelInk, in: Circle()).offset(x: 5, y: 3)
             }
        }.frame(width: w, height: w * 1.29).rotationEffect(.degrees(-4)).accessibilityHidden(true)
    }
}
