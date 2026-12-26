import SwiftUI
import AppKit

/// The chapter marks and the playhead use the same coordinate system as seeking.
enum TimelineScale {
    static func time(at x: CGFloat, width: CGFloat, duration: Double) -> Double {
        guard width.isFinite, width > 0, x.isFinite, duration.isFinite, duration > 0 else { return 0 }
        return min(1, max(0, x / width)) * duration
    }
    static func chapter(at t: Double, marks: [Double]) -> Int {
        marks.lastIndex(where: { $0 <= t }) ?? 0
    }
}

/// The whole episode as one long sheet. The part you have heard is turned over,
/// and the edge you see lifting is the playhead.
struct EpisodeWaveform: View {
    let episode: Episode
    @ObservedObject var deck: Deck
    /// With the reader closed the sheet fills the page.
    var large = false
    @FSState private var hover: CGFloat?
    @FSState private var dragging: CGFloat?
    @FocusState private var focused: Bool

    private var duration: Double { max(0.01, deck.duration) }
    /// Chapters keep their places while no recording is loaded.
    private var span: Double { deck.duration > 0 ? deck.duration : max(0.01, episode.duration) }

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width), height = proxy.size.height
            let pointer = (dragging ?? hover).map { min(width, max(0, $0)) }
            let t = TimelineScale.time(at: pointer ?? 0, width: width, duration: duration)
            let position = dragging == nil ? min(1, max(0, deck.elapsed / span)) : t / duration
            ZStack(alignment: .topLeading) {
                sheet(width: width, height: height).background(.shade)
                sheet(width: width, height: height).background(.ground).turnedOver()
                    .clipShape(Wipe(fraction: position))
                if position > 0 && position < 1 {
                    LiftedEdge().frame(height: height).offset(x: width * position)
                }
                if let x = pointer {
                    Rectangle().fill(.ink).opacity(0.5).frame(width: 1.5, height: height).offset(x: x)
                    let i = TimelineScale.chapter(at: t, marks: episode.marks)
                    let name = episode.draft.sections.indices.contains(i) ? episode.draft.sections[i].title : ""
                    let bubble = min(width, 250)
                    HStack(spacing: 8) {
                        Text(stamp(t)).font(.mona(13, 760))
                        Text(name).font(.mona(13, 560)).lineLimit(1)
                    }
                    .padding(.horizontal, 10).frame(height: 27)
                    .foregroundStyle(.ground).background(.ink, in: RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.ground, lineWidth: 1.5))
                    .frame(width: bubble)
                    .offset(x: max(0, min(width - bubble, x - bubble / 2)), y: height - 36)
                    .allowsHitTesting(false)
                }
            }
        }
        .clipped()
        .focusable().focused($focused).focusEffectDisabled()
        .overlay {
            // Two tones, so the outline shows on both sides of the sheet.
            if focused {
                Rectangle().strokeBorder(.ink, lineWidth: 2.5)
                Rectangle().strokeBorder(.ground, lineWidth: 2).padding(2.5)
            }
        }
        .onKeyPress(.leftArrow) { deck.skip(-5); return .handled }
        .onKeyPress(.rightArrow) { deck.skip(5); return .handled }
        .accessibilityRepresentation {
            Slider(value: Binding(get: { deck.elapsed }, set: { deck.seek($0) }), in: 0...duration, step: min(1, duration))
                .disabled(deck.duration <= 0)
                .accessibilityLabel("Playback position")
                .accessibilityValue(stamp(deck.elapsed) + " of " + stamp(duration))
        }
        .overlay {
            WaveformPointer { x in
                hover = x
            } preview: { x in
                dragging = x
            } commit: { point, size, clicked in
                dragging = nil
                focused = true
                let t = TimelineScale.time(at: point.x, width: size.width, duration: duration)
                // A click on a chapter's name plays it from the start. Anywhere else is the exact moment.
                let i = TimelineScale.chapter(at: t, marks: episode.marks)
                if clicked, point.y < size.height * Self.names, episode.marks.indices.contains(i) {
                    deck.seek(episode.marks[i])
                    deck.play()
                } else {
                    deck.seek(t)
                }
            }
            .accessibilityHidden(true)
        }
    }

    /// The share of the height given to chapter names.
    private static let names: CGFloat = 0.36

    private func sheet(width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Bars(peaks: deck.peaks)
                .frame(width: width, height: height * 0.52).offset(y: height * 0.42)
            ForEach(episode.draft.sections.indices, id: \.self) { i in
                if episode.marks.indices.contains(i), episode.marks[i] < span {
                    let start = episode.marks[i] / span * width
                    let next = episode.marks.indices.contains(i + 1) ? min(span, episode.marks[i + 1]) : span
                    let room = next / span * width - start
                    let lead: CGFloat = i == 0 ? 32 : 13
                    let size: CGFloat = large && room > 220 ? 34 : room > 190 ? 19 : room > 110 ? 15 : 13
                    if i > 0 { Rectangle().fill(.line).frame(width: 1.5, height: height).offset(x: start) }
                    if room - lead > 38 {
                        Text(episode.draft.sections[i].title)
                            .font(.mona(size, 760, width: room > 190 ? 100 : 86)).tracking(-size * 0.015)
                            .lineLimit(size > 19 ? 3 : 2).multilineTextAlignment(.leading)
                            .frame(width: room - lead - 8, alignment: .topLeading)
                            .offset(x: start + lead, y: height * 0.075)
                    }
                }
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
    }
}

/// The measured loudness of the recording, not a decoration.
private struct Bars: View {
    let peaks: [CGFloat]
    @Environment(\.face) private var face

    var body: some View {
        let ink = Color.printInk(face.ink)
        Canvas { context, size in
            let count = max(1, Int(size.width / 6))
            let step = size.width / CGFloat(count)
            var bars = Path()
            for n in 0..<count {
                let index = min(peaks.count - 1, n * peaks.count / count)
                let h = max(3, size.height * (index < 0 ? 0.05 : peaks[index]))
                bars.addRect(CGRect(x: (CGFloat(n) + 0.5) * step - 1.5, y: (size.height - h) / 2, width: 3, height: h))
            }
            context.fill(bars, with: .color(ink))
        }
    }
}

/// AppKit owns the mouse sequence above the focusable SwiftUI accessibility
/// slider. A simple click and the end of a drag each commit exactly one seek.
private struct WaveformPointer: NSViewRepresentable {
    let hover: (CGFloat?) -> Void
    let preview: (CGFloat?) -> Void
    let commit: (CGPoint, CGSize, Bool) -> Void

    func makeNSView(context: Context) -> Scrubber {
        let scrubber = Scrubber()
        scrubber.input = self
        return scrubber
    }

    func updateNSView(_ view: Scrubber, context: Context) { view.input = self }

    final class Scrubber: NSView {
        var input: WaveformPointer?
        private var tracker: NSTrackingArea?
        private var held = false
        private var moved = false
        override var isFlipped: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let tracker { removeTrackingArea(tracker) }
            let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved,
                .activeInKeyWindow, .inVisibleRect], owner: self)
            addTrackingArea(area)
            tracker = area
        }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
        private func x(_ event: NSEvent) -> CGFloat {
            convert(event.locationInWindow, from: nil).x
        }
        override func mouseEntered(with event: NSEvent) { input?.hover(x(event)) }
        override func mouseMoved(with event: NSEvent) { input?.hover(x(event)) }
        override func mouseExited(with event: NSEvent) { input?.hover(nil) }
        override func mouseDown(with event: NSEvent) {
            held = true
            moved = false
            input?.preview(x(event))
        }
        override func mouseDragged(with event: NSEvent) {
            moved = true
            if held { input?.preview(x(event)) }
        }
        override func mouseUp(with event: NSEvent) {
            guard held else { return }
            held = false
            input?.hover(nil)
            input?.commit(convert(event.locationInWindow, from: nil), bounds.size, !moved)
        }
    }
}
