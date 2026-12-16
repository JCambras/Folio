import SwiftUI

/// Keep the transport and its measured waveform alive while the rest of the
/// window is used to prepare the next episode. Only the bar tracks the clock.
struct NowPlayingBar: View {
    @ObservedObject var deck: Deck
    let episode: Episode
    let open: () -> Void
    let close: () -> Void

    var body: some View {
        GeometryReader { geo in
            let narrow = geo.size.width < 930
            HStack(spacing: narrow ? 12 : 19) {
                Button(action: open) {
                    HStack(spacing: 11) {
                        Landscape(seed: episode.key)
                            .frame(width: 43, height: 43)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(episode.draft.title)
                                .font(.system(size: 14, weight: .semibold))
                            Text(chapter)
                                .font(.system(size: 12)).foregroundStyle(Color.captionInk)
                        }
                        .lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 0)
                    }.frame(width: min(295, geo.size.width * 0.265))
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Open " + episode.draft.title).help("Return to the full player")
                HStack(spacing: 9) {
                    Button { deck.skip(-15) } label: {
                        Image(systemName: "gobackward.15").frame(width: 28, height: 38)
                    }.accessibilityLabel("Back 15 seconds")
                    Button(action: deck.toggle) {
                        Image(systemName: deck.playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 16, weight: .bold)).offset(x: deck.playing ? 0 : 1)
                            .frame(width: 39, height: 39).foregroundStyle(Color.navy)
                            .background(Color.tangerine, in: Circle())
                    }.accessibilityLabel(deck.playing ? "Pause" : "Play")
                    Button { deck.skip(15) } label: {
                        Image(systemName: "goforward.15").frame(width: 28, height: 38)
                    }.accessibilityLabel("Forward 15 seconds")
                }.font(.system(size: 18, weight: .medium))
                HStack(spacing: 10) {
                    Text(stamp(deck.elapsed)).fixedSize()
                    EpisodeWaveform(episode: episode, deck: deck).frame(height: 36)
                    Text(stamp(deck.duration)).fixedSize()
                }
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundStyle(Color.captionInk)
                Button(action: open) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .frame(width: 28, height: 34)
                }.accessibilityLabel("Expand player").help("Expand player")
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
                        .frame(width: 27, height: 27).background(Color.paper, in: Circle())
                }.accessibilityLabel("Stop and close player").help("Stop and close player")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, narrow ? 22 : 34)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(height: 66)
        .background(Color.panelInk)
        .overlay(alignment: .top) { Rectangle().fill(Color.border).frame(height: 1) }
    }

    private var chapter: String {
        let sections = episode.draft.sections
        let i = ReaderIndex.chapter(at: deck.elapsed, marks: episode.marks, count: sections.count)
        return sections.indices.contains(i) ? sections[i].title : episode.voiceNote
    }
}
