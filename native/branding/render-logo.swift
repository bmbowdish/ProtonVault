import AppKit
import CoreGraphics
import Foundation

// Render the original vector geometry onto a truly transparent canvas.
let n = 1024
let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.translateBy(x: 0, y: CGFloat(n))
ctx.scaleBy(x: 1, y: -1)
let appIcon = CommandLine.arguments.contains("--app-icon")
if appIcon {
    // Match the sidebar, with a slightly darker base. Keep the outer corners transparent.
    ctx.saveGState()
    let tile = CGPath(roundedRect: CGRect(x: 64, y: 64, width: 896, height: 896), cornerWidth: 200, cornerHeight: 200, transform: nil)
    ctx.addPath(tile)
    ctx.clip()
    ctx.setFillColor(red: 9.0/255, green: 19.0/255, blue: 34.0/255, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: n, height: n))
    ctx.restoreGState()
    ctx.translateBy(x: 512, y: 512)
    ctx.scaleBy(x: 0.66, y: 0.66)
    ctx.translateBy(x: -512, y: -512)
}
ctx.translateBy(x: 44, y: 44)
ctx.scaleBy(x: 0.936, y: 0.936)
ctx.translateBy(x: 20, y: 0)
let p = CGMutablePath()
func m(_ x: CGFloat,_ y: CGFloat) { p.move(to: CGPoint(x:x,y:y)) }
func l(_ x: CGFloat,_ y: CGFloat) { p.addLine(to: CGPoint(x:x,y:y)) }
func q(_ x: CGFloat,_ y: CGFloat,_ a: CGFloat,_ b: CGFloat) { p.addQuadCurve(to: CGPoint(x:a,y:b), control: CGPoint(x:x,y:y)) }
m(410,20);l(10,220);l(190,320);l(445,205);q(466,196,488,203);l(707,315);q(744,335,744,381);l(744,418);q(744,446,716,463);l(426,608);l(385,745);l(440,786);q(458,796,482,781);l(850,598);q(944,546,944,447);l(944,352);q(944,275,845,190);l(548,28);q(478,-10,410,20);p.closeSubpath()
m(620,390);l(465,310);q(451,302,430,314);l(170,443);q(140,460,120,520);l(-12,985);l(229,873);l(328,556);q(335,538,360,523);l(620,398);p.closeSubpath()
ctx.addPath(p);ctx.clip()
let colors = [CGColor(red:0.33,green:0.75,blue:1,alpha:1),CGColor(red:0.03,green:0.39,blue:0.95,alpha:1)] as CFArray
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0,1])!
ctx.drawLinearGradient(gradient,start:CGPoint(x:100,y:0),end:CGPoint(x:850,y:1000),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
let png = NSBitmapImageRep(cgImage:ctx.makeImage()!).representation(using:.png,properties:[:])!
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
