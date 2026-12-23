// Run from Folio with: swiftc -O -swift-version 5 Sources/Landscape.swift Tools/RenderIcon.swift -o /tmp/folio-render
// /tmp/folio-render /tmp/Folio.iconset Assets/Folio.icns
import Foundation
import CoreGraphics
import ImageIO

@main
enum RenderIcon {
    enum Failure: Error { case encoding, missing }
    static func main() throws {
        guard CommandLine.arguments.count>1 else { throw Failure.missing }
        let folder=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        guard let printImage=FolioArtwork.printCover(seed:"sample", icon:true) else {throw Failure.missing}
        if CommandLine.arguments.contains("--covers") {
            for seed in ["sample","coast","timber","May","lunch","Press","fall","coral"] {
                guard let cover=FolioArtwork.printCover(seed:seed) else {throw Failure.missing}
                try save(cover,folder.deletingLastPathComponent().appendingPathComponent(seed+".png"))
            }
        }
        let sizes = [16,32,128,256,512]
        let types = ["icp4","ic11","icp5","ic12","ic07","ic13","ic08","ic14","ic09","ic10"]
        var pieces = Data()
        var index = 0
        func header(_ code:String, _ size:Int) -> Data {
            var length = UInt32(size + 8).bigEndian
            return Data(code.utf8) + withUnsafeBytes(of:&length) { Data($0) }
        }
        for points in sizes {
            for multiplier in 1...2 {
                let pixels=points*multiplier
                let target=folder.appendingPathComponent("icon_\(points)x\(points)"+(multiplier==2 ? "@2x" : "")+".png")
                guard let image=render(pixels, printImage) else {throw Failure.missing}
                try save(image,target)
                let bytes=try Data(contentsOf:target)
                pieces += header(types[index],bytes.count)
                pieces += bytes
                index += 1
            }
        }
        if CommandLine.arguments.count>2 && !CommandLine.arguments[2].hasPrefix("--") {
            let url=URL(fileURLWithPath:CommandLine.arguments[2])
            let icns=header("icns",pieces.count)+pieces
            try icns.write(to:url,options:.atomic)
        }
    }

    static func save(_ image:CGImage, _ url:URL) throws {
        guard let out=CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString,1,nil) else {throw Failure.encoding}
        CGImageDestinationAddImage(out,image,nil)
        if !CGImageDestinationFinalize(out){throw Failure.encoding}
    }

    // Continuous corners maintain the silhouette of a physical record sleeve.
    static func shell(_ x:Double, _ y:Double, _ side:Double) -> CGPath {
        let corner=side*0.338
        let s=CGMutablePath()
        s.move(to:CGPoint(x:x+corner,y:y))
        for j in 0...3 {
            func pt(_ a:Double,_ b:Double)->CGPoint {
                var u=side-a*corner, v=b*corner
                for _ in 0..<j { (u,v)=(side-v,u) }
                return CGPoint(x:x+u,y:y+v)
            }
            s.addLine(to:pt(1,0))
            s.addCurve(to:pt(0.166,0.166),control1:pt(0.56,0),control2:pt(0.329,0))
            s.addCurve(to:pt(0,1),control1:pt(0,0.329),control2:pt(0,0.56))
        }
        s.closeSubpath()
        return s
    }
    static func render(_ size:Int,_ art: CGImage) -> CGImage? {
        let factor = size>=256 ? 1 : (size<=64 ? 8 : 2)
        guard let c=FolioArtwork.bitmap(size:size*factor) else{return nil}
        let margin = size<=32 ? 88.0 : 119.0
        let side = 1200-2*margin, box=CGRect(x:margin,y:margin,width:side,height:side)
        let mask=shell(margin,margin,side)
        c.saveGState()
        c.addPath(mask)
        c.setShadow(offset:CGSize(width:0,height:-13),blur:25,color:FolioArtwork.color(0x080b1d,0.34))
        c.setFillColor(FolioArtwork.color(0x17253b))
        c.fillPath()
        c.restoreGState()
        c.saveGState()
        c.addPath(mask)
        c.clip()
        c.saveGState()
        c.translateBy(x:0,y:1200)
        c.scaleBy(x:1,y:-1)
        c.interpolationQuality = .high
        c.draw(art,in:box)
        c.restoreGState()
        c.addPath(mask)
        c.setStrokeColor(FolioArtwork.color(0xfff8da,0.32))
        c.setLineWidth(4.5)
        c.strokePath()
        c.restoreGState()

        let ink=FolioArtwork.color(0xfff7df)
        // A real waveform at small sizes. Five visible cuts keep the spine clear.
        let a:[(Double, Double)] = size<48 ? [(531,793),(444,820),(578,907),(444,820),(531,793)] : [(514,792),(454,796),(509,831),(592,893),(509,831),(454,796),(514,792)]
        let stroke=size<48 ? 83.0 : 55.0
        let spacing=size<48 ? 145.0 : 91.0
        c.setLineCap(.round)
        c.setLineWidth(stroke)
        c.beginPath()
        for (j,v) in a.enumerated() {
            let x=600+Double(j-(a.count-1)/2)*spacing
            c.move(to:CGPoint(x:x,y:v.0))
            c.addLine(to:CGPoint(x:x,y:v.1))
        }
        c.setShadow(offset:CGSize(width:0,height:-8),blur:16,color:FolioArtwork.color(0x110912,0.42))
        c.setStrokeColor(ink)
        c.strokePath()
        if factor==1 {return c.makeImage()}
        guard let image=c.makeImage(),let down=FolioArtwork.bitmap(size:size) else{return nil}
        down.translateBy(x:0,y:1200)
        down.scaleBy(x:1,y:-1)
        down.interpolationQuality = .high
        down.draw(image,in:CGRect(x:0,y:0,width:1200,height:1200))
        return down.makeImage()
    }
}
