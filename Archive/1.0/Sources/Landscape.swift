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

private actor FolioPrintShop {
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
    static func printCover(seed:String, icon:Bool = false) -> CGImage? {
        let width = 1200
        guard let c = bitmap(size:width) else { return nil }
        let isSample = seed == "sample" || seed == "" || icon
        var rng = Random(n:isSample ? 28477 : seed.utf8.reduce(UInt32(2166136261)){ ($0 ^ UInt32($1)) &* 16777619 })
        let ink = inks[isSample ? 0 : Int(rng.next() * Double(inks.count))]
        let sunX = icon ? 808.0 : (isSample ? 782 : 765+rng.jitter(126))
        let sunY = icon ? 222.0 : (isSample ? 345 : 335+rng.jitter(42))
        let radius = icon ? 136.0 : (isSample ? 162 : 154+rng.jitter(22))
        let terrainShift = isSample ? 0 : rng.jitter(28)
        let bend = isSample ? 0 : rng.jitter(45)
        let all = CGRect(x:0,y:0,width:1200,height:1200)
        gradient(c,0,560,ink.sky.map { color($0) })
        let center=CGPoint(x:sunX,y:sunY)
        if let glow=CGGradient(colorsSpace:space, colors:[color(ink.reflection,0.6),color(ink.reflection,0)] as CFArray,locations:nil){
            c.drawRadialGradient(glow,startCenter:center,startRadius:0,endCenter:center,endRadius:570,options:[])
        }
        c.saveGState()
        c.addEllipse(in:CGRect(x:sunX-radius,y:sunY-radius,width:2*radius,height:2*radius))
        c.clip()
        gradient(c,sunY-radius,sunY+radius,ink.sun.map{color($0)})
        c.restoreGState()
        for _ in 0..<190 {
            c.setFillColor(color(0xffedcf,rng.next()*0.16))
            c.fill(CGRect(x:rng.next()*1350-140,y:184+rng.next()*266,width:30+rng.next()*200,height:rng.next()*1.6))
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
        ridge(5,[405,475,515,549,577,602,613,655,678,638,549,510,488,420],17)
        ridge(6,[465,511,555,579,599,636,659,673,661,637,601,591,521,463],18)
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
        for (x,y,s) in flock.prefix(icon ? 0 : 3+Int(3*rng.next())) {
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
