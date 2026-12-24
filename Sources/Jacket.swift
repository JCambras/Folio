import AppKit
import Foundation
import SwiftUI

/// Draft cover metadata contains a random print ID, never the path to a source.
struct Jacket: Codable, Equatable {
    var printID = UUID()
    var title = ""
    var palette = Int.random(in: 1...4)

    static let labels = ["Canyon", "Fir", "Night train", "Harbor", "Ochre"]
    func key(for index: Int) -> String { "press/\(index)/\(printID.uuidString)" }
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
    var size: CGFloat = 33
    var body: some View {
        HStack(spacing: -size * 0.22) {
            medallion(hostA, true)
            if !solo { medallion(hostB, false) }
        }.accessibilityHidden(true)
    }
    private func medallion(_ name: String, _ first: Bool) -> some View {
        HostEmblem(name: name, first: first)
            .frame(width: size, height: size)
            .overlay(Circle().stroke(Color.cream, lineWidth: 1.35))
    }
}

struct JacketEditor: View {
    @Binding var jacket: Jacket
    let suggestion: String
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool
    private let labels = Jacket.labels
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Your cover").folioHeading(26)
            TextField(suggestion, text: $jacket.title)
                .textFieldStyle(.roundedBorder).controlSize(.large).focused($editing)
                .accessibilityLabel("Episode title")
                .onChange(of: jacket.title) { _, title in
                    if title.count > 100 { jacket.title = String(title.prefix(100)) }
                }
            Text("Leave the title blank to let Folio name the episode after reading your material.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                ForEach(labels.indices, id: \.self) { i in
                    Button {
                        jacket.palette = i
                    } label: {
                        VStack(spacing: 6) {
                            Landscape(seed: jacket.key(for: i))
                                .frame(width: 54, height: 53)
                                .clipShape(RoundedRectangle(cornerRadius: 9))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 11).stroke(jacket.palette == i ? Color.lapis : .clear, lineWidth: 2).padding(-3)
                                }
                            Text(labels[i]).font(.caption).foregroundStyle(jacket.palette == i ? Color.ink : .secondary)
                        }
                    }.buttonStyle(.plain).accessibilityAddTraits(jacket.palette == i ? .isSelected : [])
                }
            }
            HStack {
                Button("Use automatic title") { jacket.title = "" }.disabled(jacket.customTitle.isEmpty)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(InkButton(small: true))
            }
        }.padding(23).frame(width: 368).foregroundStyle(Color.ink).background(Color.paper)
          .onAppear { editing = true }
    }
}

/// Share the same SwiftUI typography, landscape and host byline as the player.
enum CoverExport {
    @MainActor static func write(_ episode: Episode, audio: Bool, to destination: URL) async throws {
        let hosts = episode.options.solo ? episode.options.hostA : episode.options.hostA + " & " + episode.options.hostB
        guard let art = await FolioPrintShop.shared.cover(episode.key) else {
            throw FolioError("Folio couldn’t load the artwork.")
        }
        try Task.checkCancellation()
        let cover = Cover(seed: episode.key, name: episode.draft.title, subtitle: hosts, printArt: art)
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

/// Try a print directly on the full cover. The same seed is used on export.
struct CoverStrip: View {
    @Binding var jacket: Jacket
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        HStack(spacing: compact ? 9 : 12) {
            Text("Artwork").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.captionInk)
            Spacer(minLength: 0)
            ForEach(Jacket.labels.indices, id: \.self) { index in
                let selected = index == jacket.palette
                let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
                Button {
                    withAnimation(reduced ? nil : .easeOut(duration: 0.16)) { jacket.palette = index }
                } label: {
                    Landscape(seed: jacket.key(for: index)).aspectRatio(1, contentMode: .fill)
                        .frame(width: compact ? 40 : 53, height: compact ? 29 : 38)
                        .clipShape(shape)
                        .overlay {
                            if selected {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Color.lapis, lineWidth: 2).padding(-3)
                                Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white).frame(width: 18, height: 18)
                                    .background(Color.navy.opacity(0.84), in: Circle())
                            }
                        }
                }
                .buttonStyle(.plain)
                .help(Jacket.labels[index])
                .accessibilityLabel(Jacket.labels[index] + " cover")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(.horizontal, 4)
    }
}
