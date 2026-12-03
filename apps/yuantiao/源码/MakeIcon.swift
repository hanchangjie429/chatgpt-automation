import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 2 else { fatalError("Usage: MakeIcon path/to/AppIcon.iconset") }
let output = URL(fileURLWithPath: args[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255)/255, green: CGFloat((hex >> 8) & 255)/255,
            blue: CGFloat(hex & 255)/255, alpha: alpha)
}
func smoothSquare() -> CGPath {
    let p = CGMutablePath()
    p.move(to: .init(x:340,y:77))
    p.addLine(to: .init(x:684,y:77))
    p.addCurve(to: .init(x:947,y:340), control1: .init(x:879,y:77), control2: .init(x:947,y:145))
    p.addLine(to: .init(x:947,y:684))
    p.addCurve(to: .init(x:684,y:947), control1: .init(x:947,y:879), control2: .init(x:879,y:947))
    p.addLine(to: .init(x:340,y:947))
    p.addCurve(to: .init(x:77,y:684), control1: .init(x:145,y:947), control2: .init(x:77,y:879))
    p.addLine(to: .init(x:77,y:340))
    p.addCurve(to: .init(x:340,y:77), control1: .init(x:77,y:145), control2: .init(x:145,y:77))
    p.closeSubpath()
    return p
}
func mountain(_ points: [(CGFloat,CGFloat)], in c: CGContext, fill: UInt32) {
    let p = CGMutablePath()
    p.move(to: CGPoint(x:points[0].0,y:points[0].1))
    for (x,y) in points.dropFirst() { p.addLine(to: CGPoint(x:x,y:y)) }
    p.closeSubpath()
    c.addPath(p); c.setFillColor(color(fill)); c.fillPath()
}
func draw(_ size: Int) -> CGImage {
    let c = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,
                      space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.setAllowsAntialiasing(true); c.setShouldAntialias(true)
    let scale = CGFloat(size)/1024
    c.scaleBy(x:scale,y:scale)
    let shape = smoothSquare()
    c.saveGState()
    c.setShadow(offset: .init(width:0,height:-15*scale), blur:26*scale, color:color(0x102B25,0.40))
    c.addPath(shape); c.setFillColor(color(0x132E2A)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(shape); c.clip()
    let gradient = CGGradient(colorsSpace:rgb,colors:[color(0x102C27),color(0x27554A)] as CFArray,locations:[0,1])!
    c.drawLinearGradient(gradient,start:.init(x:330,y:130),end:.init(x:670,y:946),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    c.setFillColor(color(0xFFC77B,0.11))
    c.fillEllipse(in:.init(x:628,y:594,width:212,height:212))
    c.setFillColor(color(0xFFD589))
    c.fillEllipse(in:.init(x:663,y:629,width:142,height:142))
    mountain([(172,347),(360,431),(565,653),(812,393),(859,344)],in:c,fill:0x599584)
    mountain([(162,338),(383,586),(564,409),(641,476),(861,338)],in:c,fill:0xAFE2BE)
    c.setFillColor(color(0xC5E7D1,0.56))
    c.addPath(CGPath(roundedRect:.init(x:182,y:254,width:662,height:23),cornerWidth:11.5,cornerHeight:11.5,transform:nil))
    c.fillPath()
    c.addPath(shape); c.setStrokeColor(color(0xC5E7D1,0.20)); c.setLineWidth(9); c.strokePath()
    c.restoreGState()
    return c.makeImage()!
}
for nominal in [16,32,128,256,512] {
    for density in [1,2] {
        let name = "icon_\(nominal)x\(nominal)\(density == 2 ? "@2x" : "").png"
        let url = output.appendingPathComponent(name)
        let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, draw(nominal*density), nil)
        precondition(CGImageDestinationFinalize(destination))
    }
}

