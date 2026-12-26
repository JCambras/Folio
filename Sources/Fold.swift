import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Folio is named after a sheet folded once. This file holds the parts of the
/// look that are arithmetic: paper and ink, how time folds, and how a library
/// of different lengths fits together. Nothing here draws.
enum Pigment {
    /// Mix two colors in OKLab, where equal steps look equal. `share` is how much of the first to keep.
    static func mix(_ first: Int, _ second: Int, _ share: Double) -> Int {
        let a = lab(first), b = lab(second)
        return rgb((0..<3).map { a[$0] * share + b[$0] * (1 - share) })
    }

    /// The WCAG contrast ratio between two opaque colors.
    static func contrast(_ first: Int, _ second: Int) -> Double {
        let levels = [luminance(first), luminance(second)].sorted()
        return (levels[1] + 0.05) / (levels[0] + 0.05)
    }

    private static func linear(_ color: Int) -> [Double] {
        [16, 8, 0].map { shift in
            let value = Double((color >> shift) & 255) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
    }

    private static func luminance(_ color: Int) -> Double {
        let c = linear(color)
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
    }

    private static func lab(_ color: Int) -> [Double] {
        let c = linear(color)
        let l = cbrt(0.4122214708 * c[0] + 0.5363325363 * c[1] + 0.0514459929 * c[2])
        let m = cbrt(0.2119034982 * c[0] + 0.6806995451 * c[1] + 0.1073969566 * c[2])
        let s = cbrt(0.0883024619 * c[0] + 0.2817188376 * c[1] + 0.6299787005 * c[2])
        return [0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s]
    }

    private static func rgb(_ lab: [Double]) -> Int {
        let l = pow(lab[0] + 0.3963377774 * lab[1] + 0.2158037573 * lab[2], 3)
        let m = pow(lab[0] - 0.1055613458 * lab[1] - 0.0638541728 * lab[2], 3)
        let s = pow(lab[0] - 0.0894841775 * lab[1] - 1.2914855480 * lab[2], 3)
        let channels = [4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s]
        return channels.reduce(0) { color, value in
            let encoded = value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
            return color << 8 | Int((min(1, max(0, encoded)) * 255).rounded())
        }
    }
}

/// A sheet of paper with a colored front and a dark back. Light mode shows the
/// front, dark mode the back. Turning a sheet over swaps one for the other.
struct Stock: Equatable, Sendable {
    struct Face: Equatable, Sendable {
        let ground: Int
        /// The half of the sheet that falls away from the light at a fold.
        let shade: Int
        let ink: Int
        let quiet: Int
        let hint: Int
        let line: Int
        let crease: Int
        /// The lifted edge of a sheet that is being turned.
        let lift: Int
        /// Neighboring parts of the turned side, set apart by a fold and no outline.
        let tone1: Int
        let tone2: Int

        init(ground: Int, shade: Int, ink: Int, lift: Int) {
            self.ground = ground
            self.shade = shade
            self.ink = ink
            self.lift = lift
            quiet = Pigment.mix(ink, ground, 0.90)
            hint = Pigment.mix(ink, ground, 0.86)
            line = Pigment.mix(ink, ground, 0.34)
            crease = Pigment.mix(shade, ink, 0.90)
            tone1 = Pigment.mix(ink, ground, 0.94)
            tone2 = Pigment.mix(ink, ground, 0.88)
        }
    }

    let name: String
    let front: Face
    let back: Face

    init(_ name: String, _ paper: Int, _ shade: Int, _ dark: Int, _ darkShade: Int) {
        self.name = name
        front = Face(ground: paper, shade: shade, ink: dark, lift: Pigment.mix(paper, 0xFFFFFF, 0.45))
        back = Face(ground: dark, shade: darkShade, ink: paper, lift: Pigment.mix(dark, paper, 0.48))
    }

    static let palette = [
        Stock("Canary", 0xFFD63F, 0xFBC91F, 0x3A1140, 0x4A1A51),
        Stock("Sky", 0xB4DAF3, 0x9ECDEB, 0x4A0E22, 0x5C1A2F),
        Stock("Rose", 0xFBB9CB, 0xF5A2B9, 0x0D3A30, 0x174A3E),
        Stock("Leaf", 0xC3E282, 0xB2D568, 0x23195C, 0x30266F),
        Stock("Tomato", 0xFF7A66, 0xF8654F, 0x2B0A1E, 0x3C142C),
        Stock("Lilac", 0xCFC0F8, 0xBFAEF1, 0x45190A, 0x572514),
        Stock("Mint", 0xA2E6CE, 0x8CDABF, 0x57102F, 0x691C3D)
    ]
    /// Uncolored paper for the library and bookshelf, where the episodes bring the color.
    static let stone = Stock("Stone", 0xEEF0EC, 0xE1E4DE, 0x17191A, 0x232627)
    static let canary = palette[0], rose = palette[2], tomato = palette[4], lilac = palette[5]

    /// Earlier versions drew five landscapes. These are the papers closest to each one.
    private static let landscapes = [4, 3, 5, 1, 0]

    static func of(_ seed: String) -> Stock {
        if seed == "sample" { return rose }
        let parts = seed.split(separator: "/")
        if parts.count > 1, let index = Int(parts[1]) {
            if parts[0] == "sheet", palette.indices.contains(index) { return palette[index] }
            if ["press", "color", "print"].contains(parts[0]), landscapes.indices.contains(index) {
                return palette[landscapes[index]]
            }
        }
        return palette[Fold.hash(seed) % palette.count]
    }
}

/// The listening-time control. Forty minutes is the open sheet. Fold it in
/// half for twenty, again for ten and once more for five.
enum TimeSheet {
    static let stops = [5, 10, 20, 40]
    /// Regions in unit coordinates. Each one adds as much area as all before it.
    static let regions = [
        CGRect(x: 0, y: 0, width: 0.25, height: 0.5),
        CGRect(x: 0.25, y: 0, width: 0.25, height: 0.5),
        CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5),
        CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
    ]

    /// How much of each region a length covers.
    static func fills(_ seconds: Int) -> [Double] {
        let minutes = Double(seconds) / 60
        return [(0.0, 5.0), (5, 10), (10, 20), (20, 40)].map { from, to in
            min(1, max(0, (minutes - from) / (to - from)))
        }
    }

    static func label(_ seconds: Int) -> String {
        seconds % 60 == 0 ? String(seconds / 60) : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
    static func unit(_ seconds: Int) -> String { seconds % 60 == 0 ? "min" : "minutes" }

    /// Flaps open one after another and close in reverse.
    static func wait(flap: Int, opening: Bool) -> Double {
        opening ? Double(max(0, flap - 1)) / 10 : Double(3 - flap) / 10
    }

    /// The size of the number, as a share of the sheet's width.
    static func numeral(_ seconds: Int) -> Double {
        let largest = seconds <= 300 ? 0.17 : seconds <= 600 ? 0.27 : seconds <= 1200 ? 0.32 : 0.5
        let room = seconds <= 300 ? 0.22 : seconds <= 1200 ? 0.46 : 0.94
        return min(largest, room / (Double(label(seconds).count) * 0.62))
    }
}

/// An edge-to-edge arrangement in which a longer episode takes up more paper.
struct Mosaic {
    struct Tile: Equatable {
        let column: Int, row: Int, columns: Int, rows: Int
    }
    let tiles: [Tile]
    let rows: Int

    static func stop(for seconds: Double) -> Int {
        seconds < 450 ? 5 : seconds < 900 ? 10 : seconds < 1800 ? 20 : 40
    }

    /// One cell holds five minutes and stays wide enough for a title.
    static func columns(for width: CGFloat) -> Int { min(16, max(4, Int((width - 64) / 122))) }

    /// Every sheet keeps its order and takes the first gap that it fits.
    init(stops: [Int], columns: Int) {
        var filled = [[Bool]]()
        var placed = [Tile]()
        for stop in stops {
            let wide = stop == 40 ? 4 : stop == 5 ? 1 : 2, tall = stop >= 20 ? 2 : 1
            var row = 0, column = 0
            func free() -> Bool {
                guard column + wide <= columns else { return false }
                for y in row..<row + tall where y < filled.count {
                    if filled[y][column..<column + wide].contains(true) { return false }
                }
                return true
            }
            while !free() {
                column += 1
                if column + wide > columns { column = 0; row += 1 }
            }
            while filled.count < row + tall { filled.append(Array(repeating: false, count: columns)) }
            for y in row..<row + tall { for x in column..<column + wide { filled[y][x] = true } }
            placed.append(Tile(column: column, row: row, columns: wide, rows: tall))
        }
        tiles = placed
        rows = filled.count
    }
}

enum Fold {
    /// The proportion of a sheet that keeps its shape when it is folded in half.
    static let ratio: CGFloat = 1.41421356

    /// The same text gives the same number on every launch, which Hasher does not.
    static func hash(_ text: String) -> Int {
        Int(text.utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 } % 10007)
    }

    /// Which chapters are finished when recording has covered part of the script.
    static func turned(weights: [Int], progress: Double) -> [Bool] {
        let total = weights.reduce(0, +)
        guard total > 0 else { return weights.map { _ in false } }
        var end = 0
        return weights.map { weight in
            end += weight
            return progress > 0 && Double(end) / Double(total) <= progress + 1e-9
        }
    }

    /// How many lines a title takes at a size. `measure` gives a word's width at size 1.
    static func lines(_ title: String, fitting width: CGFloat, at size: CGFloat, measure: (String) -> CGFloat) -> Int {
        let space = measure(" ") * size
        var count = 0
        var used = CGFloat.infinity
        for word in title.split(whereSeparator: \.isWhitespace) {
            let next = measure(String(word)) * size
            if used + space + next <= width { used += space + next }
            else { count += 1; used = next }
        }
        return count
    }

    /// Set a title as large as its longest word and its line limit allow, so a word never breaks.
    static func size(_ title: String, fitting width: CGFloat, lines limit: Int = .max, from largest: CGFloat,
                     least: CGFloat = 11, measure: (String) -> CGFloat) -> CGFloat {
        let widest = title.split(whereSeparator: \.isWhitespace).map { measure(String($0)) }.max() ?? 0
        guard widest > 0 else { return largest }
        let floor = min(least, largest)
        var size = max(floor, min(largest, width / widest))
        while size > floor, lines(title, fitting: width, at: size, measure: measure) > limit {
            size = max(floor, size * 0.95)
        }
        return size
    }
}
