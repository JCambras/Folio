import AppKit
import Foundation
import SwiftUI

/// Draft cover metadata contains a random print ID, never the path to a source.
struct Jacket: Codable, Equatable {
    var printID = UUID()
    var title = ""
    var palette = Int.random(in: Stock.palette.indices)

    static let labels = Stock.palette.map(\.name)
    func key(for index: Int) -> String { "sheet/\(index)/\(printID.uuidString)" }
    var key: String { key(for: palette) }
    var customTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func suggestion(_ items: [InputItem]) -> String {
        guard let first = items.first else { return "Untitled episode" }
        let name: String
        if let notes = first.body {
            let lead = String(notes.prefix(180))
                .split(whereSeparator: { $0.isNewline || $0 == "." || $0 == "!" }).first ?? ""
            name = String(lead).trimmingCharacters(in: CharacterSet(charactersIn: "#*•> \t"))
        } else {
            name = (first.label as NSString).deletingPathExtension
                .replacingOccurrences(of: #"[_\-]+"#, with: " ", options: .regularExpression)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty || clean.range(of: #"(?i)^(img |dsc|pxl |screenshot |screen recording |pasted photo |scan \d|image \d|[\d ]+$)"#,options:.regularExpression) != nil {
            return items.count > 1 ? "A story in \(items.count) parts" : "Untitled episode"
        }
        let title = clean.count > 60 ? clean.prefix(57).split(separator:" ").dropLast().joined(separator:" ") : clean
        let result = title.isEmpty ? String(clean.prefix(45)) : title
        return result.prefix(1).uppercased() + result.dropFirst()
    }
}

struct HostPair: View {
    let hostA: String
    let hostB: String
    let solo: Bool
    /// The width of each half-sheet.
    var size: CGFloat = 31
    var body: some View {
        HStack(spacing: 0) {
            HostEmblem(name: hostA, first: true).frame(width: size, height: size * Fold.ratio)
            if !solo { HostEmblem(name: hostB, first: false).frame(width: size, height: size * Fold.ratio) }
        }.accessibilityHidden(true)
    }
}

struct JacketEditor: View {
    @Binding var jacket: Jacket
    let suggestion: String
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Episode title").font(.mona(14, 660))
                TextField("", text: $jacket.title, prompt: Text(suggestion).foregroundStyle(.hint), axis: .vertical)
                    .font(.mona(24, 780, width: 96)).lineLimit(1...3).sheetField().focused($editing)
                    .accessibilityLabel("Episode title")
                    .onChange(of: jacket.title) { _, title in
                        if title.count > 100 { jacket.title = String(title.prefix(100)) }
                    }
            }
            Text("Leave the title blank to let Folio name the episode after reading your material.")
                .font(.mona(14)).foregroundStyle(.quiet).fixedSize(horizontal: false, vertical: true)
            CoverStrip(jacket: $jacket, compact: false)
            HStack {
                Button("Use automatic title") { jacket.title = "" }.buttonStyle(WordButton()).disabled(jacket.customTitle.isEmpty)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(InkButton(small: true))
            }
        }
        .padding(24).frame(width: 368).background(.ground).onSheet(.of(jacket.key))
        .onAppear { editing = true }
    }
}

/// Choose the paper for an episode. The window behind it changes at once, and the same color is used on export.
struct CoverStrip: View {
    @Binding var jacket: Jacket
    let compact: Bool

    var body: some View {
        HStack(spacing: 12) {
            if !compact { Text("Color").font(.mona(15, 660)).fixedSize() }
            HStack(spacing: 0) {
                ForEach(Stock.palette.indices, id: \.self) { index in
                    let chosen = index == jacket.palette
                    Button { jacket.palette = index } label: {
                        // Both sides of the paper: the front for light mode, the back for dark.
                        HStack(spacing: 0) {
                            Color.printInk(Stock.palette[index].front.ground)
                            Color.printInk(Stock.palette[index].back.ground)
                        }
                        .frame(width: compact ? 25 : 30, height: compact ? 35 : 42)
                        .overlay { if chosen { Rectangle().strokeBorder(.ink, lineWidth: 3).padding(-3) } }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).zIndex(chosen ? 1 : 0)
                    .help(Stock.palette[index].name)
                    .accessibilityLabel(Stock.palette[index].name + " cover")
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }.accessibilityElement(children: .contain).accessibilityLabel("Cover color")
    }
}

/// Export the same paper, shape and type that the library shows.
enum CoverExport {
    @MainActor static func write(_ episode: Episode, audio: Bool, to destination: URL) async throws {
        let hosts = episode.options.solo ? episode.options.hostA : episode.options.hostA + " & " + episode.options.hostB
        let cover = Cover(seed: episode.key, name: episode.draft.title, subtitle: hosts)
            .frame(width: 480, height: 480).environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: cover)
        renderer.scale = 2.5
        renderer.isOpaque = true
        guard let cg = renderer.cgImage else { throw FolioError("Couldn’t print this cover.") }
        let rep = NSBitmapImageRep(cgImage: cg)
        if audio {
            guard let master = episode.file,
                  let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.93])
            else { throw FolioError("The episode or cover couldn’t be opened.") }
            try await FolioAudio.exportMP3(master, title: episode.draft.title, hosts: hosts, cover: jpeg, to: destination)
        } else {
            guard let png = rep.representation(using: .png, properties: [:]) else {
                throw FolioError("Couldn’t save the cover image.")
            }
            try Task.checkCancellation()
            try png.write(to: destination, options: .atomic)
        }
    }
}
