import SwiftUI
import CoreGraphics
private typealias CoverState<T> = SwiftUI.State<T>

/// All covers use the same linocut composition. Printing a particular issue is
/// deterministic across launches, including the tiny bits of paper grain.
struct Landscape: View {
    var seed: String
    @CoverState private var cover: CGImage?
    var body: some View {
        ZStack {
            LinearGradient(colors: [
                Color(red:0.97, green:0.84, blue:0.70),
                Color(red:0.95, green:0.52, blue:0.32),
                Color(red:0.11, green:0.16, blue:0.22),
                Color(red:0.05, green:0.11, blue:0.18)
            ], startPoint:.top, endPoint:.bottom)
            if let cover {
                Image(decorative:cover, scale:1).resizable().interpolation(.high)
            }
        }
        .accessibilityHidden(true)
        .task(id:seed) {
            let key = seed
            let image = await FolioPrintShop.shared.cover(key)
            if !Task.isCancelled { cover = image }
        }
    }
}

actor FolioPrintShop {
    static let shared = FolioPrintShop()
    private let shelf: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString,CGImage>()
        cache.totalCostLimit = 56 * 1024 * 1024
        return cache
    }()
    func cover(_ seed: String) -> CGImage? {
        if let saved = shelf.object(forKey:seed as NSString) { return saved }
        guard !Task.isCancelled else { return nil }
        let art = autoreleasepool { FolioArtwork.printCover(seed:seed) }
        if let art { shelf.setObject(art, forKey:seed as NSString, cost:art.height * art.bytesPerRow) }
        return art
    }
}

enum FolioArtwork {
    private struct Random {
        var n: UInt32
        mutating func next() -> Double {
            n = 1664525 &* n &+ 1013904223
            return Double(n) / 4294967296.0
        }
        mutating func jitter(_ amplitude:Double) -> Double {
            (2 * next() - 1) * amplitude
        }
    }
    private struct Ink {
        let sky:[Int], sun:[Int], terrain:[Int], water:[Int], reflection:Int, contour:Int
    }
    private static let inks = [
        Ink(sky:[0xf2dec0,0xf7d5ab,0xffb473,0xfc8353], sun:[0xff6a37,0xed3b1f,0xe93923],
            terrain:[0xe38358,0xc66350,0x924653,0x624054,0x39364a,0x2a2b40,0x19293a,0x101f32],
            water:[0xffb268,0xd6735a,0x5a4055], reflection:0xffde89, contour:0xffcea1),
        Ink(sky:[0xf2e9cc,0xf5d9a6,0xebbe89,0xaea790], sun:[0xff8739,0xeb5627,0xdb4028],
            terrain:[0xb5a886,0x879688,0x648785,0x3e676c,0x284f5a,0x1c404c,0x102c35,0x0c222d],
            water:[0xf0bf86,0x7a948b,0x2b545d],reflection:0xffdb8c,contour:0xbce3cc),
        Ink(sky:[0xe5e3dc,0xede1ce,0xffcbab,0xd79495], sun:[0xff875d,0xee4941,0xe9413a],
            terrain:[0xd09a9d,0xb88290,0x956781,0x6b5677,0x543c5d,0x3d304f,0x312543,0x211e37],
            water:[0xffbe96,0xc77587,0x654d78],reflection:0xffdaac,contour:0xffbecd),
        Ink(sky:[0xbed2da,0xc8e0dc,0xe5e4d4,0xe0d5bc], sun:[0xffefbd,0xffce72,0xff9654],
            terrain:[0x9bb2b4,0x7895a5,0x507698,0x355574,0x2a425e,0x1f354e,0x15293e,0x0d1d33],
            water:[0xffe4bf,0x9aafbe,0x355575],reflection:0xfff0cd,contour:0xb4d8fa),
        Ink(sky:[0xffeacd,0xffd492,0xffb65a,0xfd934f], sun:[0xffefac,0xffdb83,0xffb160],
            terrain:[0xe7824c,0xd26037,0xb24437,0x883244,0x612d44,0x442638,0x302239,0x211e2d],
            water:[0xffc66d,0xe38553,0x88394b],reflection:0xffeb9f,contour:0xffb583)
    ]
    // The prefix is part of the saved episode. Keep the original plates above
    // for existing covers and use the brighter series for new episodes.
    private static let colorInks = [
        Ink(sky:[0xffdf8b,0xffc36a,0xff9261,0xff6358], sun:[0xff5428,0xff311e,0xf51e3c],
            terrain:[0xff7955,0xe9514d,0xb53160,0x67359b,0x363094,0x222271,0x172161,0x10193e],
            water:[0xffb955,0xff7063,0x493188],reflection:0xffed99,contour:0xdcacff),
        Ink(sky:[0xa3f0ef,0xffed96,0xffbe60,0xfa8755], sun:[0xff752b,0xff4828,0xff2534],
            terrain:[0xffab64,0x54cec1,0x0ba9a1,0x087782,0x005877,0x093e61,0x072c51,0x081d37],
            water:[0xffdb68,0x19d4bb,0x046385],reflection:0xfff69f,contour:0x8ef8dd),
        Ink(sky:[0xcdbeff,0xa58aea,0xff80b5,0xff9858], sun:[0xff875d,0xee4941,0xe9413a],
            terrain:[0xff7b90,0xdb5698,0xac46ac,0x7036bd,0x552694,0x381b75,0x251956,0x171444],
            water:[0xffbb70,0xf2569c,0x5132bb],reflection:0xffdbaf,contour:0xffb5f1),
        Ink(sky:[0x8dd1ff,0x65cbff,0x7fe5fa,0xffebac], sun:[0xfffa8b,0xffca32,0xff721b],
            terrain:[0x60ccff,0x2ea7ff,0x326bf7,0x2b4bcc,0x2233a6,0x142e82,0x141e59,0x0a1540],
            water:[0xffe38b,0x38d4ff,0x394de4],reflection:0xfff7ca,contour:0x85eaff),
        Ink(sky:[0xffef9f,0xffd034,0xff9b33,0xff6541], sun:[0xfffee4,0xffef8a,0xffc951],
            terrain:[0xff853c,0xfa5726,0xea3740,0xba214f,0x81204f,0x501b50,0x311846,0x211338],
            water:[0xffff8a,0xff7934,0x9e2653],reflection:0xffffad,contour:0xffb783)
    ]
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    static func color(_ rgb: Int, _ alpha: Double = 1) -> CGColor {
        CGColor(srgbRed: Double(rgb>>16&255)/255, green: Double(rgb>>8&255)/255,
                blue: Double(rgb&255)/255, alpha: alpha)
    }
    static func bitmap(size: Int) -> CGContext? {
        guard let context = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:size*4,
                                      space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
        else {return nil}
        context.translateBy(x:0,y:CGFloat(size))
        context.scaleBy(x:CGFloat(size)/1200,y:-CGFloat(size)/1200)
        return context
    }
    static func gradient(_ c:CGContext, _ from:Double,_ to:Double, _ colors:[CGColor]) {
        guard let ramp = CGGradient(colorsSpace:space, colors:colors as CFArray, locations:nil) else {return}
        c.drawLinearGradient(ramp,start:CGPoint(x:0,y:from),end:CGPoint(x:0,y:to),
            options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    /// Additional plates are registered to the horizon and actual ridge heights.
    /// They draw from a separate random stream so the older prints stay stable.
    private static func evergreens(_ c: CGContext, heights: [Double], tone: Int, near: Bool, rng: inout Random) {
        c.setFillColor(color(tone))
        for side in [false, true] {
            var x = 0.0
            let extent = near ? (side ? 270.0 : 405.0) : 465
            while x < extent {
                let start = side ? 1200 - x : x
                let y = heights[Int(start)]
                let scale = 1 - x / (extent * 1.2)
                let spacing = near ? 90.0 : 45.0
                let grove = 0.86 + 0.24 * cos(2 * .pi * x / spacing)
                let ht = (near ? 47 + rng.next() * 167 : 20 + rng.next() * 48) * scale * grove
                let reach = ht * (0.177 + rng.jitter(0.037))
                let lean = rng.jitter(0.025) * ht
                c.fill(CGRect(x: start - ht * 0.009, y: y - ht * 0.7, width: ht * 0.018, height: ht * 0.72))
                for direction in [-1.0, 1.0] {
                    c.move(to: CGPoint(x: start + lean, y: y - ht))
                    for i in 1...9 {
                        let u = Double(i) / 10
                        let axis = start + lean * (1-u)
                        let branch = reach * direction * (u + rng.jitter(0.11))
                        let tip = y - (1 - u + rng.jitter(0.027)) * ht
                        c.addLine(to: CGPoint(x: axis + branch, y: tip))
                        c.addLine(to: CGPoint(x: axis + branch * 0.40, y: tip - ht * 0.041))
                    }
                    c.addLine(to: CGPoint(x: start - direction * 0.01 * ht, y: y - ht * 0.20))
                    c.fillPath()
                }
                x += max(3, reach * (near ? 1.22 : 0.81))
            }
        }
    }

    private static func sailboat(_ c: CGContext, x: Double, tone: Int) {
        c.saveGState()
        c.translateBy(x: x, y: 585)
        c.setFillColor(color(tone))
        c.fill(CGRect(x: -1.2, y: -96, width: 2.4, height: 98))
        c.move(to: CGPoint(x: -38, y: -2))
        c.addQuadCurve(to: CGPoint(x: 41, y: -5), control: CGPoint(x: 0, y: 2))
        c.addLine(to: CGPoint(x: 30, y: 7))
        c.addLine(to: CGPoint(x: -30, y: 7))
        c.fillPath()
        c.setFillColor(color(0xfff2cc))
        c.move(to: CGPoint(x: -4, y: -91))
        c.addQuadCurve(to: CGPoint(x: -34, y: -10), control: CGPoint(x: -32, y: -55))
        c.addLine(to: CGPoint(x: -4, y: -6))
        c.fillPath()
        c.setFillColor(color(0xffcc85))
        c.move(to: CGPoint(x: 4, y: -78))
        c.addQuadCurve(to: CGPoint(x: 35, y: -10), control: CGPoint(x: 12, y: -40))
        c.addLine(to: CGPoint(x: 4, y: -6))
        c.fillPath()
        for i in 0..<5 {
            let w = 74.0 - Double(i) * 10
            c.setFillColor(color(tone, 0.45 - Double(i) * 0.08))
            c.fill(CGRect(x: -w/2 + sin(Double(i)*4)*7, y: 9 + Double(i)*5, width: w, height: 2.8))
        }
        c.restoreGState()
    }

    private static func balloon(_ c: CGContext, x: Double, y: Double, scale: Double, ink: Ink) {
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.scaleBy(x: scale, y: scale)
        c.setFillColor(color(ink.terrain[5]))
        c.fill(CGRect(x: -6, y: 72, width: 12, height: 8))
        c.setStrokeColor(color(ink.terrain[4]))
        c.setLineWidth(1.4)
        c.addLines(between: [CGPoint(x: -10, y: 57), CGPoint(x: -5, y: 73), CGPoint(x: 5, y: 73), CGPoint(x: 10, y: 57)])
        c.strokePath()
        for width in [1.0, 0.68, 0.33] {
            c.move(to: CGPoint(x: 0, y: -55))
            for sign in [1.0, -1.0] {
                let w = width * sign
                c.addCurve(to: CGPoint(x: w * 50, y: -9), control1: CGPoint(x: w * 31, y: -55), control2: CGPoint(x: w * 50, y: -34))
                c.addCurve(to: CGPoint(x: w * 11, y: 59), control1: CGPoint(x: w * 50, y: 17), control2: CGPoint(x: w * 18, y: 40))
                c.addLine(to: CGPoint(x: 0, y: 59))
                c.closePath()
                c.move(to: CGPoint(x: 0, y: -55))
            }
            let paint = width == 0.68 ? ink.reflection : ink.terrain[3]
            c.setFillColor(color(paint))
            c.fillPath()
        }
        c.restoreGState()
    }

    private static func moonrise(_ c: CGContext, x: Double, rng: inout Random) {
        let y = 243 + rng.jitter(10)
        for _ in 0..<115 {
            let star = CGPoint(x: rng.next() * 1200, y: 142 + rng.next() * 239)
            if hypot(star.x - x, star.y - y) < 115 { continue }
            let r = 0.7 + pow(rng.next(), 4) * 3
            c.setFillColor(color(0xfff8db, 0.8))
            c.fillEllipse(in: CGRect(x: star.x-r, y: star.y-r, width: 2*r, height: 2*r))
            if r > 3 {
                c.fill(CGRect(x: star.x - 0.9, y: star.y - 10, width: 1.8, height: 20))
                c.fill(CGRect(x: star.x - 7, y: star.y - 0.9, width: 14, height: 1.8))
            }
        }
        c.saveGState()
        c.addEllipse(in: CGRect(x: x - 104, y: y - 104, width: 208, height: 208))
        c.clip()
        c.addRect(CGRect(x: x - 106, y: y - 106, width: 212, height: 212))
        c.addEllipse(in: CGRect(x: x - 44, y: y - 150, width: 194, height: 194))
        c.clip(using: .evenOdd)
        gradient(c, y - 100, y + 100, [color(0xfff9db), color(0xffdcad)])
        c.restoreGState()
    }

    /// A line of lit windows above a stone viaduct. Paint this before
    /// the nearest shores so the ends vanish behind the hills.
    private static func nightTrain(_ c: CGContext, tone: Int, center: Double) {
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: 0, y: 494)
        c.setFillColor(color(tone))
        c.fill(CGRect(x: 0, y: 0, width: 1200, height: 12))
        for index in 0..<10 {
            let x = Double(index * 120)
            c.move(to: CGPoint(x: x, y: 9))
            c.addLine(to: CGPoint(x: x + 120, y: 9))
            c.addLine(to: CGPoint(x: x + 120, y: 161))
            c.addLine(to: CGPoint(x: x + 111, y: 161))
            c.addLine(to: CGPoint(x: x + 111, y: 86))
            c.addCurve(to: CGPoint(x: x + 9, y: 86),
                       control1: CGPoint(x: x + 111, y: 2), control2: CGPoint(x: x + 9, y: 2))
            c.addLine(to: CGPoint(x: x + 9, y: 161))
            c.addLine(to: CGPoint(x: x, y: 161))
            c.closePath()
            c.fillPath()
        }
        c.setFillColor(color(0xffc980, 0.8))
        c.fill(CGRect(x: 0, y: 2, width: 1200, height: 2))
        c.translateBy(x: center - 292, y: -34)
        for i in 0..<4 {
            c.setFillColor(color(tone))
            c.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 98, height: 30),
                             cornerWidth: 6, cornerHeight: 6, transform: nil))
            c.fillPath()
            c.fill(CGRect(x: 3, y: 26, width: 92, height: 9))
            c.setFillColor(color(0xff785d))
            c.fill(CGRect(x: 2, y: 19, width: 94, height: 4))
            for j in 0..<7 {
                c.setFillColor(color(0xffeb9b, (i + j) % 5 == 0 ? 0.45 : 1))
                c.fill(CGRect(x: 7 + 13 * j, y: 7, width: 8, height: 8))
            }
            c.translateBy(x: 101, y: 0)
        }
        c.move(to: CGPoint(x: -6, y: 19))
        c.addLine(to: CGPoint(x: 128, y: 0))
        c.addLine(to: CGPoint(x: 128, y: 32))
        c.setFillColor(color(0xffee93, 0.27))
        c.fillPath()
    }

    private static func beacon(_ c: CGContext, floor: Double, tone: Int) {
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: 254, y: floor + 12)
        c.saveGState()
        c.move(to: CGPoint(x: -38, y: 0))
        c.addLine(to: CGPoint(x: -20, y: -186))
        c.addLine(to: CGPoint(x: 20, y: -186))
        c.addLine(to: CGPoint(x: 38, y: 0))
        c.closePath()
        c.clip()
        c.setFillColor(color(0xfff7d9))
        c.fill(CGRect(x: -40, y: -186, width: 80, height: 190))
        for i in 0..<2 {
            c.setFillColor(color(0xff4c28))
            c.fill(CGRect(x: -40, y: -161 + 75 * i, width: 80, height: 35))
            c.setFillColor(color(tone))
            c.fill(CGRect(x: -1, y: -119 + 75 * i, width: 9, height: 15))
        }
        c.setFillColor(color(tone, 0.22))
        c.fill(CGRect(x: -38, y: -186, width: 27, height: 190))
        c.restoreGState()
        c.setFillColor(color(tone))
        c.fill(CGRect(x: -34, y: -195, width: 68, height: 11))
        c.fill(CGRect(x: -19, y: -228, width: 38, height: 35))
        c.move(to: CGPoint(x: -30, y: -224))
        c.addLine(to: CGPoint(x: 0, y: -248))
        c.addLine(to: CGPoint(x: 30, y: -224))
        c.fillPath()
        c.fill(CGRect(x: -2, y: -265, width: 4, height: 29))
        c.setFillColor(color(0xffdf54))
        c.fill(CGRect(x: -13, y: -220, width: 26, height: 21))
        c.setFillColor(color(0xfffcdb, 0.4))
        c.move(to: CGPoint(x: 5, y: -211))
        c.addLine(to: CGPoint(x: 470, y: -296))
        c.addLine(to: CGPoint(x: 470, y: -192))
        c.fillPath()
    }

    static func printCover(seed:String, icon:Bool = false) -> CGImage? {
        let width = 1200
        guard let c = bitmap(size:width) else { return nil }
        let isSample = seed == "sample" || seed == "" || icon
        var rng = Random(n:isSample ? 28477 : seed.utf8.reduce(UInt32(2166136261)){ ($0 ^ UInt32($1)) &* 16777619 })
        let illustrated = seed.hasPrefix("press/")
        let colorful = !icon && (seed == "sample" || illustrated || seed.hasPrefix("color/"))
        let series = colorful ? colorInks : inks
        let choice = (illustrated || seed.hasPrefix("print/") || seed.hasPrefix("color/")) ? Int(seed.split(separator: "/").dropFirst().first ?? "") : nil
        var detail = rng
        let base = isSample ? 0 : Int(rng.next() * Double(series.count))
        let ink = series[choice.flatMap { series.indices.contains($0) ? $0 : nil } ?? base]
        let sunX = icon ? 808.0 : (isSample ? 782 : 765+rng.jitter(126))
        let sunY = icon ? 222.0 : (isSample ? 345 : 335+rng.jitter(42))
        let radius = icon ? 136.0 : (isSample ? 162 : 154+rng.jitter(22))
        let terrainShift = isSample ? 0 : rng.jitter(28)
        let bend = isSample ? 0 : rng.jitter(45)
        let all = CGRect(x:0,y:0,width:1200,height:1200)
        let sky = choice == 2 && !colorful ? [0xddd4de, 0xa194bb, 0xc88aa3, 0xffb885] : ink.sky
        gradient(c,0,560,sky.map { color($0) })
        let center=CGPoint(x:sunX,y:sunY)
        if let glow=CGGradient(colorsSpace:space, colors:[color(ink.reflection,choice == 2 ? 0.25 : 0.6),color(ink.reflection,0)] as CFArray,locations:nil){
            c.drawRadialGradient(glow,startCenter:center,startRadius:0,endCenter:center,endRadius:570,options:[])
        }
        if choice == 2 {
            moonrise(c, x: sunX, rng: &detail)
        } else {
            c.saveGState()
            c.addEllipse(in:CGRect(x:sunX-radius,y:sunY-radius,width:2*radius,height:2*radius))
            c.clip()
            gradient(c,sunY-radius,sunY+radius,ink.sun.map{color($0)})
            c.restoreGState()
        }
        for _ in 0..<190 {
            c.setFillColor(color(0xffedcf,rng.next()*0.16))
            c.fill(CGRect(x:rng.next()*1350-140,y:184+rng.next()*266,width:30+rng.next()*200,height:rng.next()*1.6))
        }
        if choice == 4 {
            balloon(c, x: 320 + detail.jitter(36), y: 205 + detail.jitter(8), scale: 1, ink: ink)
            balloon(c, x: 474 + detail.jitter(23), y: 252 + detail.jitter(8), scale: 0.54, ink: ink)
        }
        // The same contour, printed successively off-register, gives the
        // foreground hills a faint suggestion of a sound wave.
        var ridges: [[Double]]=[]
        func ridge(_ n:Int, _ profile:[Double], _ depth:Double) {
            var heights = [Double](repeating:0,count:width+1)
            let phase = rng.next()*100
            var span = 158.0
            while span>0.99 {
                var left = rng.jitter(1),right=rng.jitter(1)
                let scale = depth * pow(span/158,0.67)
                var next = span
                for x in 0...width {
                    if Double(x)>=next {
                        next += span
                        left=right
                        right=rng.jitter(1)
                    }
                    heights[x]+=scale*(right+(left-right)*((next-Double(x))/span))
                }
                span *= 0.44
            }
            for x in 0...width {
                let u=Double(x)/1200
                let key = u*Double(profile.count-1)
                let j = min(profile.count-2,Int(key))
                let value = profile[j]+(profile[j+1]-profile[j])*(key-Double(j))
                var y = value+heights[x]+sin(Double(x)*0.032+phase)*3.1
                if n<5 {
                    y += (terrainShift+(u-0.5)*bend)*Double(5-n)/5
                } else if n==5 {
                    // A gap between the shores, always beneath the sun.
                    y = 646-abs(Double(x)-sunX)*0.29+heights[x]+sin(Double(x)*0.019+phase)*9
                    y -= 25*cos(u*4.5+0.6)
                }
                if n>0 && n != 5 { y=max(y,ridges[n-1][x]+4.0) }
                heights[x]=y
            }
            ridges.append(heights)
            c.beginPath()
            c.move(to:CGPoint(x:0,y:1200))
            for x in 0...width {c.addLine(to:CGPoint(x:Double(x),y:heights[x]))}
            c.addLine(to:CGPoint(x:1200,y:1200))
            c.closePath()
            c.saveGState()
            c.clip()
            let base=ink.terrain[n]
            c.setFillColor(color(base))
            c.fill(all)
            if n<6 {
                gradient(c,heights.min() ?? 0,(heights.max() ?? 640)+75,[color(ink.sun[0],0),color(ink.water[0],n<4 ? 0.38 : 0.12)])
            }
            let passes = n<3 ? 3 : (icon ? 6 : 23)
            c.setLineWidth(0.86)
            for j in 1...passes {
                let t=Double(j)*4.8
                var curve = [CGPoint]()
                curve.reserveCapacity(402)
                for x in stride(from:0, through:width, by:3) {
                    let y=heights[x]+t+sin(Double(x)*0.011+Double(j)*0.083+phase)*min(t*0.45,18)
                    curve.append(CGPoint(x:Double(x),y:y))
                }
                c.addLines(between:curve)
                c.setStrokeColor(color(ink.contour,0.17*exp(-Double(j)/13)))
                c.strokePath()
            }
            c.restoreGState()
        }
        ridge(0,[275,314,361,375,347,377,403,372,412,389,413,370,341,290],34)
        ridge(1,[315,320,393,412,442,461,410,442,463,449,451,408,370,387,323,307],33)
        ridge(2,[342,352,411,435,475,493,489,501,515,490,512,473,413,437,371,335],25)
        ridge(3,[362,396,420,488,511,500,531,518,541,515,519,439,430,395,375],19)
        ridge(4,[399,435,469,500,544,538,567,545,571,558,501,477,437,421],19)
        let lake=554.0
        c.saveGState()
        c.clip(to:CGRect(x:0,y:lake,width:1200,height:240))
        gradient(c,lake,724,ink.water.map{color($0)})
        for j in 0..<880 {
            let d=rng.next()*145
            c.setFillColor(rng.next()>0.69 ? color(ink.sun[0],0.36) : color(ink.terrain[4],0.2))
            c.fill(CGRect(x:rng.next()*1200,y:lake+d,width:3+rng.next()*66,height:rng.next()*2.5))
            if j%3==0 {
                c.setFillColor(color(ink.reflection,0.94*(1-d/148)))
                c.fill(CGRect(x:sunX-26+rng.jitter(42+d*0.51),y:lake+d,width:4+rng.next()*63,height:rng.next()*2.9))
            }
        }
        c.restoreGState()
        if illustrated && choice == 2 { nightTrain(c, tone: ink.terrain[6], center: sunX) }
        if choice == 3 { sailboat(c, x: sunX - 62, tone: ink.terrain[6]) }
        ridge(5,[405,475,515,549,577,602,613,655,678,638,549,510,488,420],17)
        if illustrated && choice == 3 {
            beacon(c, floor: ridges[5][254], tone: ink.terrain[7])
        }
        if choice == 1 { evergreens(c, heights: ridges[5], tone: ink.terrain[5], near: false, rng: &detail) }
        ridge(6,[465,511,555,579,599,636,659,673,661,637,601,591,521,463],18)
        if choice == 1 { evergreens(c, heights: ridges[6], tone: ink.terrain[6], near: true, rng: &detail) }
        ridge(7,[519,571,584,623,644,668,690,709,664,680,641,613,542],11)
        gradient(c,icon ? 315 : 578,icon ? 601 : 661,[color(ink.terrain[7],0),color(ink.terrain[7],icon ? 0.57 : 0.43)])
        gradient(c,693,1180,[color(ink.terrain[7],0),color(ink.terrain[7],0.62),color(ink.terrain[7],0.98)])
        c.setLineWidth(icon ? 2.1 : 1.0)
        for j in 0..<(icon ? 23 : 51) {
            let k = Double(j)*(icon ? 2.1 : 1)
            c.move(to:CGPoint(x:670,y:1210))
            c.addCurve(to:CGPoint(x:1240,y:715+k*7),control1:CGPoint(x:930,y:1025+k*6),control2:CGPoint(x:972,y:757+k*5))
            c.setStrokeColor(color(ink.contour,0.24-k*0.0033))
            c.strokePath()
        }
        let flock:[(Double,Double,Double)] = [(258,212,1.13),(329,251,0.91),(381,212,0.68),(456,245,0.47),(313,177,0.52)]
        for (x,y,s) in flock.prefix(icon || (illustrated && choice == 3) || choice == 2 || choice == 4 ? 0 : 3+Int(3*rng.next())) {
            c.saveGState()
            c.translateBy(x:x+rng.jitter(19),y:y+rng.jitter(16))
            c.scaleBy(x:s,y:s)
            c.rotate(by:-0.16+rng.jitter(0.12))
            c.move(to:CGPoint(x:-21,y:-9))
            c.addQuadCurve(to:.zero,control:CGPoint(x:-7,y:-8))
            c.addQuadCurve(to:CGPoint(x:26,y:-5),control:CGPoint(x:12,y:-9))
            c.addQuadCurve(to:CGPoint(x:0,y:5),control:CGPoint(x:12,y:-6))
            c.addQuadCurve(to:CGPoint(x:-21,y:-9),control:CGPoint(x:-7,y:-5))
            c.setFillColor(color(ink.terrain[7],0.91))
            c.fillPath()
            c.restoreGState()
        }
        if let ptr=c.data?.assumingMemoryBound(to:UInt8.self) {
            // Give highlights more tooth than the ink under the title.
            var n=rng.n
            for i in stride(from:0,to:c.bytesPerRow*width,by:4) {
                n = 1664525 &* n &+ 1013904223
                let v = Int(n>>24)+Int((n>>16)&255)-255
                let grain = v/(ptr[i]>80 ? 10 : 20)
                for j in 0..<3 {ptr[i+j]=UInt8(clamping:Int(ptr[i+j])+grain)}
            }
        }
        return c.makeImage()
    }
}
