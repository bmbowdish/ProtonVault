import AppKit
import CoreGraphics

// Finder draws the actual draggable icons above this background.
let width = 652, height = 384
let designWidth: CGFloat = 640
let bottomBleed: CGFloat = 24
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: width * 2, height: height * 2,
                    bitsPerComponent: 8, bytesPerRow: width * 8,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.scaleBy(x: 2, y: 2)
let colors = [
    CGColor(srgbRed: 32/255.0, green: 60/255.0, blue: 96/255.0, alpha: 1),
    CGColor(srgbRed: 19/255.0, green: 36/255.0, blue: 60/255.0, alpha: 1),
    CGColor(srgbRed: 8/255.0, green: 15/255.0, blue: 29/255.0, alpha: 1)
]
let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 0.48, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height), end: CGPoint(x: width, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
func centered(_ text: String, y: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
    let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color]
    let s = NSAttributedString(string: text, attributes: a)
    s.draw(at: CGPoint(x: (designWidth - s.size().width)/2, y: y + bottomBleed))
}
centered("ProtonVault", y: 290, size: 31, weight: .semibold, color: NSColor(srgbRed: 0.95, green: 0.97, blue: 0.99, alpha: 1))
centered("Drag ProtonVault into Applications", y: 42, size: 15, weight: .regular, color: NSColor(srgbRed: 0.72, green: 0.79, blue: 0.88, alpha: 1))
NSGraphicsContext.restoreGraphicsState()
ctx.translateBy(x: 0, y: bottomBleed)
ctx.setStrokeColor(CGColor(srgbRed: 0.48, green: 0.60, blue: 0.74, alpha: 1))
ctx.setLineWidth(2.5)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.move(to: CGPoint(x: 287, y: 186))
ctx.addLine(to: CGPoint(x: 353, y: 186))
ctx.move(to: CGPoint(x: 341, y: 198))
ctx.addLine(to: CGPoint(x: 353, y: 186))
ctx.addLine(to: CGPoint(x: 341, y: 174))
ctx.strokePath()
let bitmap = NSBitmapImageRep(cgImage: ctx.makeImage()!)
bitmap.size = NSSize(width: width, height: height)
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
