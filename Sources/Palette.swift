import SwiftUI
import AppKit
import CoreText

private typealias SheetState<T> = SwiftUI.State<T>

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

    /// Uncolored paper, for a window that isn't showing an episode.
    static let paper = pair(Stock.stone.front.ground, Stock.stone.back.ground)
}

// MARK: Paper and ink

private struct StockKey: EnvironmentKey { static let defaultValue = Stock.stone }

extension EnvironmentValues {
    /// The sheet this part of the window is printed on.
    var stock: Stock {
        get { self[StockKey.self] }
        set { self[StockKey.self] = newValue }
    }
    /// The side of it that shows.
    var face: Stock.Face { colorScheme == .dark ? stock.back : stock.front }
}

/// Colors by the job they do. Each one comes from the sheet it is used on.
struct SheetStyle: ShapeStyle {
    enum Role: Sendable { case ground, shade, ink, quiet, hint, line, lift, tone1, tone2 }
    let role: Role

    func resolve(in environment: EnvironmentValues) -> Color {
        let face = environment.face
        switch role {
        case .ground: return .printInk(face.ground)
        case .shade: return .printInk(face.shade)
        case .ink: return .printInk(face.ink)
        case .quiet: return .printInk(face.quiet)
        case .hint: return .printInk(face.hint)
        case .line: return .printInk(face.line)
        case .lift: return .printInk(face.lift)
        case .tone1: return .printInk(face.tone1)
        case .tone2: return .printInk(face.tone2)
        }
    }
}

extension ShapeStyle where Self == SheetStyle {
    static var ground: SheetStyle { SheetStyle(role: .ground) }
    static var shade: SheetStyle { SheetStyle(role: .shade) }
    static var ink: SheetStyle { SheetStyle(role: .ink) }
    static var quiet: SheetStyle { SheetStyle(role: .quiet) }
    static var hint: SheetStyle { SheetStyle(role: .hint) }
    static var line: SheetStyle { SheetStyle(role: .line) }
    static var lift: SheetStyle { SheetStyle(role: .lift) }
    static var tone1: SheetStyle { SheetStyle(role: .tone1) }
    static var tone2: SheetStyle { SheetStyle(role: .tone2) }
}

private struct SheetInk: ViewModifier {
    @Environment(\.face) private var face
    func body(content: Content) -> some View {
        content.font(.mona(15)).foregroundStyle(.ink).tint(Color.printInk(face.ink))
    }
}

private struct TurnedOver: ViewModifier {
    let on: Bool
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.modifier(SheetInk()).environment(\.colorScheme, (scheme == .dark) == on ? .light : .dark)
    }
}

extension View {
    /// Print a view on a colored sheet. Text, controls and drawings inside take their ink from it.
    func onSheet(_ stock: Stock) -> some View {
        modifier(SheetInk()).environment(\.stock, stock)
    }

    /// Show the other side of the current sheet. Folio turns over what is finished or already heard.
    /// Passing `false` keeps the view, its focus and its place on the front.
    func turnedOver(_ on: Bool = true) -> some View { modifier(TurnedOver(on: on)) }
}

/// Half a sheet, starting at a fold. A change in tone marks the crease, so panels need no outline.
struct FoldedHalf: View {
    var shaded = true
    @Environment(\.face) private var face

    var body: some View {
        let ground = shaded ? face.shade : face.ground
        HStack(spacing: 0) {
            LinearGradient(colors: [.printInk(Pigment.mix(ground, face.ink, 0.9)), .printInk(ground)],
                           startPoint: .leading, endPoint: .trailing).frame(width: 26)
            Color.printInk(ground)
        }.accessibilityHidden(true)
    }
}

/// The mark is the time sheet itself: forty, twenty, ten and five minutes of one page.
struct FoldMark: View {
    @Environment(\.face) private var face
    var body: some View {
        Canvas { context, size in
            let ink = Color.printInk(face.ink)
            for (region, strength) in zip(TimeSheet.regions, [1, 0.74, 0.5, 0.26]) {
                let box = CGRect(x: region.minX * size.width, y: region.minY * size.height,
                                 width: region.width * size.width, height: region.height * size.height)
                context.fill(Path(box), with: .color(ink.opacity(strength)))
            }
        }.frame(width: 37, height: 26).accessibilityHidden(true)
    }
}

// MARK: Type

/// Mona Sans in every weight and width from one file. Its narrow letters suit
/// a small sheet and its wide ones a large sheet.
enum Mona {
    private struct Style: Hashable { let size: CGFloat, weight: CGFloat, width: CGFloat }
    private static let lock = NSLock()
    private static var fonts = [Style: CTFont]()

    private static let file: CTFontDescriptor? = {
        let beside = Bundle.main.executableURL?.deletingLastPathComponent().appendingPathComponent("MonaSans.ttf")
        guard let url = Bundle.main.url(forResource: "MonaSans", withExtension: "ttf") ?? beside,
              let found = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] else { return nil }
        return found.first
    }()
    /// False when the typeface is missing and Folio falls back to the system font.
    static var isAvailable: Bool { file != nil }

    static func font(_ size: CGFloat, _ weight: CGFloat, _ width: CGFloat) -> CTFont {
        let style = Style(size: size, weight: weight, width: width)
        lock.lock()
        defer { lock.unlock() }
        if let known = fonts[style] { return known }
        let made: CTFont
        if let file {
            let axes: [NSNumber: NSNumber] = [
                0x77676874: NSNumber(value: Double(weight)), // wght
                0x77647468: NSNumber(value: Double(width)) // wdth
            ]
            let attributes = [kCTFontVariationAttribute: axes] as CFDictionary
            made = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(file, attributes), size, nil)
        } else {
            let system: NSFont.Weight = weight > 700 ? .bold : weight > 560 ? .semibold : .regular
            made = NSFont.systemFont(ofSize: size, weight: system) as CTFont
        }
        if fonts.count > 400 { fonts.removeAll() }
        fonts[style] = made
        return made
    }

    /// The width of a line of text at size 1.
    static func measure(_ text: String, _ weight: CGFloat, _ width: CGFloat) -> CGFloat {
        let key = NSAttributedString.Key(kCTFontAttributeName as String)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [key: font(100, weight, width)]))
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) / 100
    }
}

extension Font {
    static func mona(_ size: CGFloat, _ weight: CGFloat = 480, width: CGFloat = 100) -> Font {
        Font(Mona.font(size, weight, width))
    }
}

/// A title that is set as large as its sheet allows and never breaks a word.
struct Headline: View {
    let text: String
    let size: CGFloat
    var fitting: CGFloat = .infinity
    var lines = 2
    var weight: CGFloat = 840
    var width: CGFloat = 100

    init(_ text: String, size: CGFloat, fitting: CGFloat = .infinity, lines: Int = 2,
         weight: CGFloat = 840, width: CGFloat = 100) {
        self.text = text
        self.size = size
        self.fitting = fitting
        self.lines = lines
        self.weight = weight
        self.width = width
    }

    var body: some View {
        let fitted = fitting.isFinite
            ? Fold.size(text, fitting: fitting * 0.98, lines: lines, from: size, least: min(size, 13)) { Mona.measure($0, weight, width) }
            : size
        Text(text).font(.mona(fitted.rounded(.down), weight, width: width)).tracking(-fitted * 0.03)
            .lineHeight(.exact(points: fitted * 0.98))
            .lineLimit(lines).multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            // Capitals hang low in a tight line. Lift them so the space above and below a title looks the same.
            .padding(.top, -fitted * 0.16).padding(.bottom, fitted * 0.06)
    }
}

extension View {
    /// Section headings are the same type a little heavier. Nothing sits above them.
    func subhead(_ size: CGFloat = 20) -> some View { font(.mona(size, 760)).tracking(-size * 0.012) }
}

// MARK: Controls

/// A solid button is the one thing to do next. The outlined one is everything else.
struct InkButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    var small = false
    var secondary = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(InkFrame(small: small, secondary: secondary))
            .opacity(enabled ? 1 : 0.45)
            .scaleEffect(!reduced && configuration.isPressed ? 0.98 : 1)
            .animation(reduced ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The shape of a button, also worn by menus, which can't use a button style of their own.
struct InkFrame: ViewModifier {
    var small = false
    var secondary = false
    @SheetState private var hovering = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5)
        content
            .font(.mona(small ? 14 : secondary ? 16 : 19, secondary ? 660 : 740))
            .foregroundStyle(secondary ? SheetStyle.ink : .ground)
            .padding(.horizontal, small ? 15 : 20)
            .frame(maxWidth: small ? nil : .infinity, minHeight: small ? 38 : secondary ? 46 : 58)
            .background {
                if secondary { shape.strokeBorder(hovering ? SheetStyle.ink : .line, lineWidth: 1.5) }
                else { shape.fill(.ink) }
            }
            .contentShape(shape)
            .onHover { hovering = $0 }
    }
}

/// Underlined words for small actions that belong to the text around them.
struct WordButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var size: CGFloat = 14.5
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.mona(size, 640)).underline()
            .foregroundStyle(.ink)
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.6 : 1)
            .padding(.vertical, 4).contentShape(Rectangle())
    }
}

/// A short list of views or modes. The chosen one is heavier and underlined.
struct SheetTabs<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, name: String)]
    @Binding var selection: Value
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: size * 1.4) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let chosen = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.name).font(.mona(size, chosen ? 760 : 600)).lineLimit(1)
                        .foregroundStyle(chosen ? SheetStyle.ink : .quiet)
                        .padding(.vertical, 6)
                        .overlay(alignment: .bottom) {
                            if chosen { Rectangle().fill(.ink).frame(height: 3) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(title)
    }
}

/// A row in a list, ruled off along its top edge.
struct SheetLine: View {
    var body: some View { Rectangle().fill(.line).frame(height: 1.5).accessibilityHidden(true) }
}

extension View {
    /// Write on a line.
    func sheetField() -> some View {
        textFieldStyle(.plain).padding(.vertical, 6)
            .overlay(alignment: .bottom) { Rectangle().fill(.ink).frame(height: 1.5) }
    }

    /// A space for longer writing.
    func sheetWell(_ pad: CGFloat = 14) -> some View {
        padding(pad).background(.ground, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.line, lineWidth: 1.5))
    }

    /// Dress a menu as an outlined button.
    func inkMenu() -> some View {
        menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
    }
}
