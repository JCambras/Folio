import Foundation

/// The look rests on a few rules that can be checked without drawing a window:
/// which paper an episode gets, how a length folds, and where its sheet lands.
@main
enum FoldChecks {
    static func main() {
        papers()
        legibility()
        lengths()
        shelf()
        words()
        print("PASS paper colors, legible ink in both modes, folded lengths and episode sheets")
    }

    static func papers() {
        precondition(Stock.palette.count == 7 && Set(Stock.palette.map(\.name)).count == 7)
        let id = "2EFD90E4-AE21-4062-972C-0BEC2513D0B1"
        // A color chosen in the studio is the color of the finished episode.
        for (index, stock) in Stock.palette.enumerated() {
            precondition(Stock.of("sheet/\(index)/" + id) == stock)
        }
        precondition(Stock.of("sample").name == "Rose")
        // Older episodes stored a landscape. Give each one the paper nearest to it.
        let earlier = ["Tomato", "Leaf", "Lilac", "Sky", "Canary"]
        for prefix in ["press", "color", "print"] {
            precondition((0..<5).map { Stock.of("\(prefix)/\($0)/" + id).name } == earlier)
        }
        // An unknown index or a bare ID always settles on the same real paper.
        for seed in ["sheet/12/" + id, "sheet/x/" + id, "press/9/" + id, id, ""] {
            let once = Stock.of(seed)
            precondition(Stock.palette.contains(once) && Stock.of(seed) == once)
        }
        let spread = Set((0..<60).map { Stock.of("book-\($0)").name })
        precondition(spread.count == 7, "Colors should vary across a library")
    }

    static func legibility() {
        for stock in Stock.palette + [.stone] {
            for (side, face) in [("front", stock.front), ("back", stock.back)] {
                for (role, text) in [("ink", face.ink), ("quiet", face.quiet), ("hint", face.hint)] {
                    for (place, ground) in [("ground", face.ground), ("shade", face.shade)] {
                        let ratio = Pigment.contrast(text, ground)
                        precondition(ratio >= 4.5, "\(stock.name) \(side) \(role) on \(place) is \(ratio)")
                    }
                }
                // Text on a sheet that has been turned over.
                for tone in [face.ink, face.tone1, face.tone2] {
                    let ratio = Pigment.contrast(face.ground, tone)
                    precondition(ratio >= 4.5, "\(stock.name) \(side) turned is \(ratio)")
                }
            }
        }
        precondition(abs(Pigment.contrast(0x000000, 0xFFFFFF) - 21) < 0.01)
        precondition(Pigment.mix(0x123456, 0xABCDEF, 1) == 0x123456)
        precondition(Pigment.mix(0x123456, 0xABCDEF, 0) == 0xABCDEF)
        // The middle gray in OKLab is lighter than half the sRGB value.
        precondition(Pigment.mix(0x000000, 0xFFFFFF, 0.5) == 0x636363)
    }

    static func lengths() {
        precondition(TimeSheet.stops == [5, 10, 20, 40])
        func covered(_ seconds: Int) -> Double {
            zip(TimeSheet.regions, TimeSheet.fills(seconds)).reduce(0) { $0 + $1.0.width * $1.0.height * $1.1 }
        }
        // Time is area. Forty minutes covers the sheet and each half is half the time.
        for minutes in [1, 3, 5, 8, 10, 15, 20, 33, 40] {
            precondition(abs(covered(minutes * 60) - Double(minutes) / 40) < 1e-9)
        }
        precondition(covered(3 * 3600) == 1 && covered(0) == 0)
        precondition(TimeSheet.fills(1200) == [1, 1, 1, 0])
        precondition(TimeSheet.fills(900) == [1, 1, 0.5, 0])
        // The four regions tile the sheet without a gap or an overlap.
        for row in 0..<8 {
            for column in 0..<8 {
                let x = (Double(column) + 0.5) / 8, y = (Double(row) + 0.5) / 8
                precondition(TimeSheet.regions.filter { $0.contains(CGPoint(x: x, y: y)) }.count == 1)
            }
        }
        precondition(TimeSheet.label(1200) == "20" && TimeSheet.unit(1200) == "min")
        precondition(TimeSheet.label(1110) == "18:30" && TimeSheet.unit(1110) == "minutes")
        // A sheet that grows opens from the inside out. One that shrinks closes from the outside in.
        precondition((0..<4).map { TimeSheet.wait(flap: $0, opening: true) } == [0, 0, 0.1, 0.2])
        precondition((0..<4).map { TimeSheet.wait(flap: $0, opening: false) } == [0.3, 0.2, 0.1, 0])
        // The number fits inside the smallest area it describes.
        for seconds in [60, 300, 330, 600, 750, 1200, 1199, 2400, 5400, 35999] {
            let size = TimeSheet.numeral(seconds)
            let room = seconds <= 300 ? 0.22 : seconds <= 1200 ? 0.46 : 0.94
            precondition(size > 0.04 && size * 0.62 * Double(TimeSheet.label(seconds).count) <= room + 1e-9)
        }
    }

    static func shelf() {
        precondition([60, 300, 449, 450, 899, 900, 1799, 1800, 2400, 7200].map { Mosaic.stop(for: $0) }
                     == [5, 5, 5, 10, 10, 20, 20, 40, 40, 40])
        for columns in 4...12 {
            let stops = [40, 20, 10, 10, 10, 5, 5, 10, 5, 5, 40, 5, 20]
            let layout = Mosaic(stops: stops, columns: columns)
            precondition(layout.tiles.count == stops.count)
            var used = Set<Int>()
            for (tile, stop) in zip(layout.tiles, stops) {
                precondition(tile.columns * tile.rows * 5 == stop, "Length must stay proportional to area")
                precondition(tile.column >= 0 && tile.column + tile.columns <= columns)
                precondition(tile.row >= 0 && tile.row + tile.rows <= layout.rows)
                for y in tile.row..<tile.row + tile.rows {
                    for x in tile.column..<tile.column + tile.columns {
                        precondition(used.insert(y * columns + x).inserted, "Sheets must not overlap")
                    }
                }
            }
        }
        // The first episode always leads. Later ones may fill a gap above them.
        let mixed = Mosaic(stops: [40, 5, 20], columns: 4)
        precondition(mixed.tiles[0].row == 0 && mixed.tiles[0].column == 0)
        precondition(Mosaic(stops: [], columns: 8).rows == 0)
        precondition([800, 1110, 1450].map { Mosaic.columns(for: $0) } == [6, 8, 11])
    }

    static func words() {
        // Chapters turn over in order as recording moves through the script.
        precondition(Fold.turned(weights: [100, 100, 200], progress: 0) == [false, false, false])
        precondition(Fold.turned(weights: [100, 100, 200], progress: 0.25) == [true, false, false])
        precondition(Fold.turned(weights: [100, 100, 200], progress: 0.6) == [true, true, false])
        precondition(Fold.turned(weights: [100, 100, 200], progress: 1) == [true, true, true])
        precondition(Fold.turned(weights: [], progress: 0.5) == [])
        precondition(Fold.turned(weights: [0, 0], progress: 0.5) == [false, false])
        // The longest word decides how large a title can be set.
        let half: (String) -> CGFloat = { CGFloat($0.count) * 0.5 }
        precondition(Fold.size("The tides", fitting: 100, from: 40, measure: half) == 40)
        precondition(Fold.size("Extraordinary", fitting: 100, from: 40, measure: half) < 16)
        precondition(Fold.size("Extraordinary", fitting: 100, from: 40, least: 15, measure: half) >= 15)
        precondition(Fold.size("", fitting: 100, from: 40, measure: half) == 40)
        // A long title shrinks until it wraps into the lines it is given.
        let long = "A pocket guide to the tides"
        precondition(Fold.lines(long, fitting: 200, at: 40, measure: half) == 3)
        let fitted = Fold.size(long, fitting: 200, lines: 2, from: 40, measure: half)
        precondition(fitted < 40 && fitted > 20 && Fold.lines(long, fitting: 200, at: fitted, measure: half) == 2)
        precondition(Fold.size(long, fitting: 200, lines: 1, from: 40, least: 18, measure: half) == 18)
    }
}
