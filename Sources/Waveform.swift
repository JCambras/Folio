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

struct EpisodeWaveform: View {
    let episode: Episode
    @ObservedObject var deck: Deck
    @FSState private var hover: CGFloat?
    @FSState private var dragging: CGFloat?
    @Environment(\.colorScheme) private var scheme
    @FocusState private var focused: Bool

    private var accent: Color { scheme == .dark ? Color(red: 1, green: 0.51, blue: 0.33) : .ember }
    private var duration: Double { max(0.01, deck.duration) }

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let pointer = (dragging ?? hover).map { min(width, max(0, $0)) }
            let t = TimelineScale.time(at: pointer ?? 0, width: width, duration: duration)
            let position = dragging == nil ? min(1, max(0, deck.elapsed / duration)) : t / duration
            ZStack(alignment: .topLeading) {
                bars(at: position)
                if let x = pointer {
                    Rectangle().fill(Color.ink.opacity(0.6)).frame(width: 1).offset(x: x)
                    let i = TimelineScale.chapter(at: t, marks: episode.marks)
                    let name = episode.draft.sections.indices.contains(i) ? episode.draft.sections[i].title : ""
                    let bubbleWidth = min(width, 220)
                    HStack(spacing: 8) {
                        Text(stamp(t)).monospacedDigit().bold()
                        Text(name).lineLimit(1)
                    }
                    .font(.system(size: 11.5, weight: .medium))
                    .padding(.horizontal, 10).frame(height: 26)
                    .foregroundStyle(Color.paper).background(Color.ink, in: Capsule())
                    .frame(width: bubbleWidth)
                    .offset(x: max(0, min(width - bubbleWidth, x - bubbleWidth / 2)), y: -18)
                    .allowsHitTesting(false)
                }
            }
        }
        .focusable().focused($focused).focusEffectDisabled()
        .overlay { if focused { RoundedRectangle(cornerRadius: 7).stroke(accent, lineWidth: 1.5).padding(-4) } }
        .onKeyPress(.leftArrow) { deck.skip(-5); return .handled }
        .onKeyPress(.rightArrow) { deck.skip(5); return .handled }
        .accessibilityRepresentation {
            Slider(value: Binding(get: { deck.elapsed }, set: { deck.seek($0) }), in: 0...duration, step: 1)
                .accessibilityLabel("Playback position")
                .accessibilityValue(stamp(deck.elapsed) + " of " + stamp(duration))
        }
        .overlay {
            WaveformPointer { x in
                hover = x
            } preview: { x in
                dragging = x
            } commit: { x, width in
                dragging = nil
                deck.seek(TimelineScale.time(at: x, width: width, duration: duration))
                focused = true
            }
            .accessibilityHidden(true)
        }
    }

    private func bars(at fraction: CGFloat) -> some View {
        let peaks = deck.peaks
        let tint = accent
        let marks = episode.marks
        let span = duration
        return Canvas { ctx, size in
            let count = max(1, Int(size.width / 4.2))
            let step = size.width / CGFloat(count)
            let playhead = size.width * fraction
            var heard = Path(), remaining = Path()
            for n in 0..<count {
                let x = (CGFloat(n) + 0.5) * step
                let index = min(peaks.count - 1, n * peaks.count / count)
                let h = max(3, (size.height - 9) * (index < 0 ? 0.06 : peaks[index]))
                let rect = CGRect(x: x - 1.32, y: (size.height - h) * 0.5, width: 2.64, height: h)
                if x <= playhead { heard.addRoundedRect(in: rect, cornerSize: .init(width: 1.32, height: 1.32)) }
                else { remaining.addRoundedRect(in: rect, cornerSize: .init(width: 1.32, height: 1.32)) }
            }
            ctx.fill(heard, with: .color(tint))
            ctx.fill(remaining, with: .color(Color.ink.opacity(0.28)))
            for mark in marks.dropFirst() where mark > 0 && mark < span {
                let x = mark / span * size.width
                ctx.fill(Path(CGRect(x: x - 0.5, y: 6, width: 1, height: size.height - 12)), with: .color(Color.ink.opacity(0.56)))
                ctx.fill(Path(ellipseIn: CGRect(x: x - 2, y: 1, width: 4, height: 4)), with: .color(Color.ink.opacity(0.75)))
            }
            ctx.fill(Path(roundedRect: CGRect(x: max(0, playhead-1), y: 1, width: 2, height: size.height - 2), cornerRadius: 1), with: .color(tint))
        }
    }
}

/// AppKit owns the mouse sequence above the focusable SwiftUI accessibility
/// slider. A simple click and the end of a drag each commit exactly one seek.
private struct WaveformPointer: NSViewRepresentable {
    let hover: (CGFloat?) -> Void
    let preview: (CGFloat?) -> Void
    let commit: (CGFloat, CGFloat) -> Void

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
            input?.preview(x(event))
        }
        override func mouseDragged(with event: NSEvent) {
            if held { input?.preview(x(event)) }
        }
        override func mouseUp(with event: NSEvent) {
            guard held else { return }
            held = false
            input?.hover(nil)
            input?.commit(x(event), bounds.width)
        }
    }
}
