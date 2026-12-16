import SwiftUI
import AppKit

extension Color {
    static func printInk(_ rgb: Int) -> Color {
        Color(nsColor: swatch(rgb))
    }

    private static func swatch(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }

    private static func pair(_ light: Int, _ dark: Int) -> Color {
        let a = swatch(light), b = swatch(dark)
        return Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? b : a
        })
    }

    // Solid colors for the artwork, waveform and primary actions.
    static let navy = printInk(0x10152D)
    static let cream = printInk(0xFFF9E9)
    static let tangerine = printInk(0xFF7847)
    static let sun = printInk(0xFFCF57)
    static let cobalt = printInk(0x3157EC)
    static let surf = printInk(0x40E1CC)
    // Text colors, tints and paper stocks adapt to the current appearance.
    static let paper = pair(0xF7F9FF, 0x101429)
    static let ink = pair(0x121837, 0xF9FAFF)
    static let captionInk = pair(0x525F7A, 0xB4BFDB)
    static let ember = pair(0xBA3611, 0xFF9565)
    static let lapis = pair(0x254ACD, 0x97B6FF)
    static let lagoon = pair(0x006F66, 0x52E5CE)
    static let panelInk = pair(0xFFFFFF, 0x191F39)
    static let blueWash = pair(0xE6EDFF, 0x1A2953)
    static let mintWash = pair(0xD7F7EF, 0x123638)
    static let border = pair(0xD1D9EB, 0x333E5B)
    static let played = pair(0xE84915, 0xFF794C)
}

extension Text {
    /// Interface headings are sans serif. The book face belongs to the work itself.
    func folioHeading(_ size: CGFloat) -> some View {
        font(.system(size: size, weight: .bold)).tracking(-size * 0.023)
    }
}

struct InkButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    var small = false
    var secondary = false
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: small || secondary ? 12 : 15, style: .continuous)
        let fill = secondary ? Color.blueWash : .tangerine
        let outline = secondary ? Color.lapis.opacity(0.22) : Color.white.opacity(0.14)
        configuration.label
            .font(.system(size: small ? 14 : secondary ? 15 : 17, weight: .bold))
            .foregroundStyle(secondary ? Color.lapis : Color.navy)
            .padding(.horizontal, small || secondary ? 17 : 22)
            .frame(maxWidth: small ? nil : .infinity, minHeight: small ? 41 : secondary ? 49 : 55)
            .background(fill, in: shape)
            .overlay(shape.fill(Color.navy.opacity(configuration.isPressed ? 0.10 : 0)))
            .overlay(shape.strokeBorder(outline))
            .opacity(enabled ? 1 : 0.46)
            .scaleEffect(!reduced && configuration.isPressed ? 0.988 : 1)
            .animation(reduced ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
