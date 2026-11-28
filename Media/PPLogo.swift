import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let context = CGContext(data:nil,width:1024,height:1024,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ r: CGFloat,_ g: CGFloat,_ b: CGFloat) -> CGColor { CGColor(srgbRed:r/255,green:g/255,blue:b/255,alpha:1) }
func polygon(_ points: [CGPoint]) -> CGPath {
    let p=CGMutablePath();p.addLines(between:points);p.closeSubpath();return p
}
context.setShouldAntialias(true)
let space=CGColorSpace(name:CGColorSpace.sRGB)!
let background=CGGradient(colorsSpace:space,colors:[color(35,38,43),color(9,10,12)] as CFArray,locations:[0,1])!
context.drawLinearGradient(background,start:CGPoint(x:0,y:1024),end:CGPoint(x:1024,y:0),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
// Subtle architectural diagonals under a faceted sports badge.
context.setStrokeColor(color(43,45,49));context.setLineWidth(2)
for offset: CGFloat in [-300,-100,100,300,500,700,900] {
    context.move(to:CGPoint(x:offset,y:0));context.addLine(to:CGPoint(x:offset+420,y:1024));context.strokePath()
}
let frame=polygon([CGPoint(x:150,y:266),CGPoint(x:266,y:150),CGPoint(x:758,y:150),CGPoint(x:874,y:266),CGPoint(x:874,y:758),CGPoint(x:758,y:874),CGPoint(x:266,y:874),CGPoint(x:150,y:758)])
context.addPath(frame);context.setFillColor(color(17,19,22));context.fillPath()
context.addPath(frame);context.setStrokeColor(color(62,64,69));context.setLineWidth(7);context.strokePath()
context.setLineCap(.round);context.setLineJoin(.round);context.setLineWidth(15);context.setStrokeColor(color(255,117,24))
context.move(to:CGPoint(x:150,y:600));context.addLine(to:CGPoint(x:150,y:758));context.addLine(to:CGPoint(x:266,y:874));context.addLine(to:CGPoint(x:430,y:874));context.strokePath()
context.move(to:CGPoint(x:594,y:150));context.addLine(to:CGPoint(x:758,y:150));context.addLine(to:CGPoint(x:874,y:266));context.addLine(to:CGPoint(x:874,y:424));context.strokePath()
// Small speed marks, kept subordinate to the PP letterforms.
context.setLineWidth(11)
for x: CGFloat in [288,328,368] {context.move(to:CGPoint(x:x,y:215));context.addLine(to:CGPoint(x:x+17,y:240));context.strokePath()}
context.saveGState()
context.concatenate(CGAffineTransform(a:0.82,b:0,c:0.0984,d:0.82,tx:41.7792,ty:92.16))
let ink=CGGradient(colorsSpace:space,colors:[color(255,171,69),color(255,117,24),color(232,70,8)] as CFArray,locations:[0,0.5,1])!
for x: CGFloat in [190,514] {
    let p = CGMutablePath()
    p.move(to:CGPoint(x:x,y:244))
    p.addLine(to:CGPoint(x:x,y:780))
    p.addLine(to:CGPoint(x:x+172,y:780))
    p.addCurve(to:CGPoint(x:x+280,y:672),control1:CGPoint(x:x+238,y:780),control2:CGPoint(x:x+280,y:738))
    p.addLine(to:CGPoint(x:x+280,y:610))
    p.addCurve(to:CGPoint(x:x+172,y:502),control1:CGPoint(x:x+280,y:544),control2:CGPoint(x:x+238,y:502))
    p.addLine(to:CGPoint(x:x+90,y:502))
    p.addLine(to:CGPoint(x:x+90,y:244));p.closeSubpath()
    p.move(to:CGPoint(x:x+90,y:692))
    p.addLine(to:CGPoint(x:x+169,y:692))
    p.addCurve(to:CGPoint(x:x+192,y:669),control1:CGPoint(x:x+184,y:692),control2:CGPoint(x:x+192,y:684))
    p.addLine(to:CGPoint(x:x+192,y:613))
    p.addCurve(to:CGPoint(x:x+169,y:590),control1:CGPoint(x:x+192,y:598),control2:CGPoint(x:x+184,y:590))
    p.addLine(to:CGPoint(x:x+90,y:590));p.closeSubpath()
    context.saveGState()
    context.setShadow(offset:CGSize(width:0,height:-7),blur:10,color:color(0,0,0))
    context.addPath(p);context.setFillColor(color(255,117,24));context.drawPath(using:.eoFill)
    context.restoreGState()
    context.saveGState();context.addPath(p);context.clip(using:.evenOdd)
    context.drawLinearGradient(ink,start:CGPoint(x:0,y:780),end:CGPoint(x:0,y:244),options:[])
    context.addPath(p);context.setStrokeColor(color(255,182,88));context.setLineWidth(2);context.strokePath()
    let cut=polygon([CGPoint(x:180,y:357),CGPoint(x:810,y:421),CGPoint(x:810,y:441),CGPoint(x:180,y:377)])
    context.addPath(cut);context.setFillColor(color(17,19,22));context.fillPath()
    context.restoreGState()
}
context.restoreGState()
let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath:CommandLine.arguments[1]) as CFURL,UTType.png.identifier as CFString,1,nil)!
CGImageDestinationAddImage(destination,context.makeImage()!,nil)
assert(CGImageDestinationFinalize(destination))
