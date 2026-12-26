import SwiftUI

/// One plain shape, cut from the shaded side of an episode's own paper.
enum CutShape: Int, CaseIterable {
    case tide, sun, turn, steps, arch, map, ring, pane, week, bills

    /// The sample is about six bills. Every other episode keeps the shape its ID draws.
    static func of(_ seed: String) -> CutShape {
        if seed == "sample" { return .bills }
        return allCases[Fold.hash(seed + ".cut") % (allCases.count - 1)]
    }

    /// Drawn on a square 100 units wide, standing on its lower right corner.
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 100
        return outline.applying(CGAffineTransform(translationX: rect.maxX - 100 * scale, y: rect.maxY - 100 * scale)
            .scaledBy(x: scale, y: scale))
    }

    private func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        return path
    }

    private var outline: Path {
        var path = Path()
        switch self {
        case .tide:
            path.move(to: CGPoint(x: 0, y: 62))
            for (end, control) in [(25.0, CGPoint(x: 12.5, y: 40)), (50, CGPoint(x: 37.5, y: 84)),
                                   (75, CGPoint(x: 62.5, y: 40)), (100, CGPoint(x: 87.5, y: 84))] {
                path.addQuadCurve(to: CGPoint(x: end, y: 62), control: control)
            }
            path.addLine(to: CGPoint(x: 100, y: 100))
            path.addLine(to: CGPoint(x: 0, y: 100))
            path.closeSubpath()
        case .sun:
            path.addEllipse(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        case .turn:
            path.move(to: CGPoint(x: 100, y: 100))
            path.addArc(center: CGPoint(x: 100, y: 100), radius: 100, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            path.closeSubpath()
        case .steps:
            path = polygon([(0, 100), (0, 75), (25, 75), (25, 50), (50, 50), (50, 25), (75, 25), (75, 0), (100, 0), (100, 100)])
        case .arch:
            path.addRect(CGRect(x: 0, y: 30, width: 100, height: 70))
            path.move(to: CGPoint(x: 18, y: 100))
            path.addArc(center: CGPoint(x: 50, y: 100), radius: 32, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
            path.closeSubpath()
        case .map:
            path = polygon([(0, 34), (25, 12), (50, 34), (75, 12), (100, 34), (100, 100), (0, 100)])
        case .ring:
            path.addEllipse(in: CGRect(x: 0, y: 0, width: 100, height: 100))
            path.addEllipse(in: CGRect(x: 27, y: 27, width: 46, height: 46))
        case .pane:
            path = polygon([(0, 100), (100, 0), (100, 100)])
        case .week:
            path.addRect(CGRect(x: 0, y: 0, width: 46, height: 46))
            path.addRect(CGRect(x: 54, y: 54, width: 46, height: 46))
        case .bills:
            for index in 0..<6 {
                let tall: CGFloat = index == 5 ? 100 : 10
                path.addRect(CGRect(x: CGFloat(index) * 17, y: 100 - tall, width: 14, height: tall))
            }
        }
        return path
    }
}

struct SheetArt: View {
    let seed: String
    var style: SheetStyle = .shade
    var body: some View {
        GeometryReader { geo in
            CutShape.of(seed).path(in: CGRect(origin: .zero, size: geo.size)).fill(style, style: FillStyle(eoFill: true))
        }.accessibilityHidden(true)
    }
}

/// The square cover saved with an MP3 or as an image.
struct Cover: View {
    let seed: String
    let name: String
    let subtitle: String

    var body: some View {
        GeometryReader { geo in
            let w = min(geo.size.width, geo.size.height)
            ZStack(alignment: .topLeading) {
                Rectangle().fill(.ground)
                SheetArt(seed: seed).frame(width: w * 0.62, height: w * 0.56)
                    .frame(width: w, height: w, alignment: .bottomTrailing)
                VStack(alignment: .leading, spacing: 0) {
                    Headline(name, size: w * 0.15, fitting: w * 0.86, lines: 4, weight: 840, width: 96)
                    Spacer(minLength: 0)
                    HStack(alignment: .bottom) {
                        Text(subtitle).font(.mona(w * 0.036, 680)).lineLimit(1)
                        Spacer(minLength: w * 0.04)
                        FoldMark().scaleEffect(w / 480, anchor: .bottomTrailing)
                    }
                }.padding(w * 0.07).frame(width: w, height: w)
            }.frame(width: w, height: w)
        }.aspectRatio(1, contentMode: .fit).onSheet(.of(seed))
    }
}

/// Everything up to a point, measured from the left. The heard part of an episode is a sheet turned this far.
struct Wipe: Shape {
    var fraction: CGFloat
    var animatableData: CGFloat {
        get { fraction }
        set { fraction = newValue }
    }
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width * min(1, max(0, fraction)), height: rect.height))
    }
}

/// The edge of the sheet as it lifts at the playhead.
struct LiftedEdge: View {
    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            LinearGradient(colors: [.black.opacity(0.26), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: 13, height: h * 0.9).offset(x: 17, y: h * 0.05)
            Path { path in
                path.addLines([.zero, CGPoint(x: 17, y: h * 0.05), CGPoint(x: 17, y: h * 0.95), CGPoint(x: 0, y: h)])
                path.closeSubpath()
            }.fill(.lift)
        }.frame(width: 30).allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: Listening time

/// Swing a flap out from its hinge. It is hidden while it lies folded underneath.
struct Unfold: ViewModifier, Animatable {
    var open: Double
    let sideways: Bool
    var animatableData: Double {
        get { open }
        set { open = newValue }
    }
    func body(content: Content) -> some View {
        let axis: (x: CGFloat, y: CGFloat, z: CGFloat) = sideways ? (0, 1, 0) : (1, 0, 0)
        return content
            .rotation3DEffect(.degrees((sideways ? 180 : -180) * (1 - open)), axis: axis,
                              anchor: sideways ? .leading : .top, perspective: 0.35)
            .opacity(open > 0.004 ? 1 : 0)
    }
}

/// The number grows with the sheet. Setting it at every size on the way keeps its edges sharp.
private struct Numeral: View, Animatable {
    let text: String
    let unit: String
    let sheet: CGFloat
    var size: CGFloat
    var animatableData: CGFloat {
        get { size }
        set { size = newValue }
    }
    var body: some View {
        // Place the digits by their own height. The line box around them is taller.
        let digits = size.rounded()
        let top = sheet * 0.034
        let small = max(13, sheet * 0.04)
        ZStack(alignment: .topLeading) {
            Text(text).font(.mona(digits, 860)).tracking(-digits * 0.05).fixedSize()
                .offset(x: sheet * 0.032 - digits * 0.045, y: top - digits * 0.36)
            Text(unit).font(.mona(small, 720)).fixedSize()
                .offset(x: sheet * 0.032, y: top + digits * 0.73 + sheet * 0.004)
        }
        .foregroundStyle(.ground).frame(width: 0, height: 0, alignment: .topLeading)
    }
}

/// Listening time is a sheet of paper. Forty minutes is the whole page, and
/// each fold halves it. Choosing a longer time opens the flaps in turn.
struct TimeSheetPicker: View {
    let seconds: Int
    let select: ((Int) -> Void)?
    @FSState private var shown: Int
    @FSState private var opening = true
    @FSState private var hover: Int?
    @Environment(\.accessibilityReduceMotion) private var reduced

    /// Leave out `select` to show a time without offering a choice.
    init(seconds: Int, select: ((Int) -> Void)? = nil) {
        self.seconds = seconds
        self.select = select
        _shown = FSState(initialValue: seconds)
    }

    static let turn = Animation.timingCurve(0.3, 0.7, 0.2, 1, duration: 0.36)

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let fills = TimeSheet.fills(shown)
            ZStack(alignment: .topLeading) {
                ForEach(0..<4, id: \.self) { index in
                    flap(index, fill: fills[index], w: w, h: h).zIndex(Double(4 - index))
                }
                ForEach(0..<4, id: \.self) { index in
                    region(index, covered: fills[index] == 1, w: w, h: h).zIndex(6)
                }
                Numeral(text: TimeSheet.label(shown), unit: TimeSheet.unit(shown), sheet: w, size: TimeSheet.numeral(shown) * w)
                    .animation(reduced ? nil : Self.turn, value: shown)
                    .zIndex(7).allowsHitTesting(false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(TimeSheet.label(shown) + (TimeSheet.unit(shown) == "min" ? " minutes" : ""))
            }
        }
        .aspectRatio(Fold.ratio, contentMode: .fit)
        .onChange(of: seconds) { old, new in
            opening = new >= old
            shown = new
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Listening time")
    }

    private func flap(_ index: Int, fill: Double, w: CGFloat, h: CGFloat) -> some View {
        let box = TimeSheet.regions[index]
        let sideways = index == 1 || index == 3
        // A folded flap keeps its full size, so it closes as a whole sheet.
        let part = fill > 0 ? fill : 1
        let tone: SheetStyle = index == 0 ? .ink : index == 2 ? .tone2 : .tone1
        return Rectangle().fill(tone)
            .frame(width: box.width * w * (sideways ? part : 1), height: box.height * h * (sideways ? 1 : part))
            .modifier(Unfold(open: fill > 0 ? 1 : 0, sideways: sideways))
            .animation(reduced ? nil : Self.turn.delay(TimeSheet.wait(flap: index, opening: opening)), value: shown)
            .offset(x: box.minX * w, y: box.minY * h)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    @ViewBuilder
    private func region(_ index: Int, covered: Bool, w: CGFloat, h: CGFloat) -> some View {
        let box = TimeSheet.regions[index]
        let minutes = TimeSheet.stops[index]
        let face = ZStack(alignment: .bottomTrailing) {
            Rectangle().fill(.ink).opacity(hover == index && !covered ? 0.10 : 0)
            if !covered {
                Rectangle().strokeBorder(.line, lineWidth: 1)
                if select != nil {
                    Text(String(minutes)).font(.mona(w < 460 ? 19 : 24, 780)).foregroundStyle(.ink)
                        .padding(.horizontal, w < 460 ? 10 : 14).padding(.bottom, 6)
                }
            }
        }
        .frame(width: box.width * w, height: box.height * h).contentShape(Rectangle())
        if let select {
            Button { select(minutes * 60) } label: { face }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { hover = index } else if hover == index { hover = nil }
                }
                .accessibilityLabel("\(minutes) minutes")
                .accessibilityAddTraits(shown == minutes * 60 ? .isSelected : [])
                .offset(x: box.minX * w, y: box.minY * h)
        } else {
            face.offset(x: box.minX * w, y: box.minY * h).accessibilityHidden(true)
        }
    }
}
