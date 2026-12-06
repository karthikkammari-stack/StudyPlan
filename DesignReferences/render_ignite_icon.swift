import Foundation
import CoreGraphics
import ImageIO
let root = URL(fileURLWithPath: CommandLine.arguments[1])
func petal(_ points: [(CGFloat,CGFloat)]) -> CGPath {
    let p = CGMutablePath();p.move(to: CGPoint(x:points[0].0,y:points[0].1))
    for i in stride(from:1,to:points.count,by:3) {p.addCurve(to:CGPoint(x:points[i+2].0,y:points[i+2].1),control1:CGPoint(x:points[i].0,y:points[i].1),control2:CGPoint(x:points[i+1].0,y:points[i+1].1))}
    p.closeSubpath();return p
}
let upperLeft: [(CGFloat,CGFloat)] = [(237,470),(237,444),(268,432),(322,410),(394,381),(418,334),(434,278),(445,242),(450,230),(463,230),(485,230),(498,267),(501,308),(510,388),(493,446),(447,478),(404,508),(331,510),(277,499),(252,494),(237,484),(237,470)]

func render(_ size: Int, opaque: Bool, to path: String) throws {
    let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
    guard let ctx=CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:size*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:alpha.rawValue) else {fatalError("Cannot create export")}
    ctx.clear(CGRect(x:0,y:0,width:size,height:size))
    if opaque {ctx.setFillColor(CGColor(red:18.0/255,green:20.0/255,blue:23.0/255,alpha:1));ctx.fill(CGRect(x:0,y:0,width:size,height:size))}
    ctx.setShouldAntialias(true);ctx.scaleBy(x:CGFloat(size)/1024,y:CGFloat(size)/1024);ctx.translateBy(x:0,y:1024);ctx.scaleBy(x:1,y:-1)
    let white=CGColor(red:243.0/255,green:244.0/255,blue:246.0/255,alpha:1)
    let mint=CGColor(red:56.0/255,green:225.0/255,blue:160.0/255,alpha:1)
    let base=petal(upperLeft)
    for (sx,sy,color) in [(CGFloat(1),CGFloat(1),white),(-1,1,mint),(1,-1,white),(-1,-1,white)] {
        ctx.saveGState();ctx.translateBy(x:sx < 0 ? 1024 : 0,y:sy < 0 ? 1024 : 0);ctx.scaleBy(x:sx,y:sy)
        ctx.setFillColor(color);ctx.addPath(base);ctx.fillPath();ctx.restoreGState()
    }
    ctx.setFillColor(CGColor(red:166.0/255,green:244.0/255,blue:207.0/255,alpha:1));ctx.fillEllipse(in:CGRect(x:672,y:230,width:109,height:109))
    let url=root.appendingPathComponent(path)
    guard let image=ctx.makeImage(),let destination=CGImageDestinationCreateWithURL(url as CFURL,"public.png" as CFString,1,nil) else {fatalError("Cannot encode export")}
    CGImageDestinationAddImage(destination,image,nil)
    guard CGImageDestinationFinalize(destination) else {fatalError("Cannot write export")}
    print("Exported \(size)px: \(path)")
}
try render(1024,opaque:false,to:"Ignite/IgniteMintIcon.icon/Assets/IgniteMintForeground.png")
try render(1024,opaque:true,to:"Ignite/Assets.xcassets/AppIcon.appiconset/Ignite-Mint.png")
try render(1024,opaque:true,to:"Ignite/Assets.xcassets/IgniteMintBrand.imageset/IgniteMintBrand.png")
for scale in 1...3 {try render(28*scale,opaque:true,to:"IgniteWidget/Assets.xcassets/IgniteMintBrand.imageset/IgniteMintBrand@\(scale)x.png")}
