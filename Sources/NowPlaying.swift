import SwiftUI

/// Keep listening while the rest of the window prepares the next episode. The
/// bar is a strip of the episode's own paper, turned over as far as you've heard.
struct NowPlayingBar: View {
    @ObservedObject var deck: Deck
    let episode: Episode
    let open: () -> Void
    let close: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: deck.toggle) {
                Image(systemName: deck.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 18, weight: .bold)).foregroundStyle(.ground)
                    .frame(width: 64, height: 64).background(.ink).contentShape(Rectangle())
            }.accessibilityLabel(deck.playing ? "Pause" : "Play").help(deck.playing ? "Pause" : "Play")
            skip(-15)
            skip(15)
            Button(action: open) {
                ZStack {
                    label.background(.ground)
                    label.background(.ground).turnedOver().clipShape(Wipe(fraction: heard)).accessibilityHidden(true)
                }.contentShape(Rectangle())
            }
            .accessibilityLabel("Open " + episode.draft.title)
            .accessibilityValue(stamp(deck.elapsed) + " of " + stamp(deck.duration))
            .help("Return to the full player")
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                    .frame(width: 64, height: 64).background(.shade).contentShape(Rectangle())
            }.accessibilityLabel("Stop and close player").help("Stop and close player")
        }
        .buttonStyle(.plain).frame(height: 64)
    }

    private var heard: CGFloat { deck.duration > 0 ? min(1, max(0, deck.elapsed / deck.duration)) : 0 }

    private func skip(_ seconds: Double) -> some View {
        Button { deck.skip(seconds) } label: {
            Text(seconds < 0 ? "−15" : "+15").font(.mona(14.5, 760))
                .frame(width: 46, height: 64).background(.shade).contentShape(Rectangle())
        }
        .accessibilityLabel(seconds < 0 ? "Back 15 seconds" : "Forward 15 seconds")
        .help(seconds < 0 ? "Back 15 seconds" : "Forward 15 seconds")
    }

    private var label: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(episode.draft.title).font(.mona(17, 740)).tracking(-0.2)
                Text(chapter).font(.mona(13.5, 520))
            }
            Spacer(minLength: 0)
            Text(stamp(deck.elapsed) + " of " + stamp(deck.duration)).font(.mona(16, 720)).fixedSize()
        }
        .lineLimit(1).padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var chapter: String {
        let sections = episode.draft.sections
        let i = ReaderIndex.chapter(at: deck.elapsed, marks: episode.marks, count: sections.count)
        return sections.indices.contains(i) ? sections[i].title : episode.voiceNote
    }
}
