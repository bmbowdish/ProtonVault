import AppKit
import Foundation

// Standalone macOS-only utility. Run with: swift native/branding/IconRenderer.swift /path/icon_1024.png
// Output is a 1024px master used by iconutil for all standard @1x/@2x macOS sizes.
guard CommandLine.arguments.count == 2 else { fatalError("Pass output PNG path.") }
let dimension = 1024
let image = NSImage(size: NSSize(width: dimension, height: dimension))
image.lockFocus()
defer { image.unlockFocus() }
NSGraphicsContext.current?.imageInterpolation = .high
NSGraphicsContext.current?.shouldAntialias = true

let bounds = NSRect(x: 48, y: 48, width: 928, height: 928)
let bg = NSBezierPath(roundedRect: bounds, xRadius: 205, yRadius: 205)
NSGradient(starting: NSColor(srgbRed: 0.075, green: 0.13, blue: 0.25, alpha: 1), ending: NSColor(srgbRed: 0.025, green: 0.045, blue: 0.11, alpha: 1))!.draw(in: bg, angle: -72)
NSColor(srgbRed: 0.21, green: 0.48, blue: 0.95, alpha: 0.52).setStroke()
bg.lineWidth = 5
bg.stroke()

func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
    NSPoint(x: x * 0.735 + 163, y: (1000 - y) * 0.735 + 145)
}
let upper = NSBezierPath()
upper.move(to: p(410,20))
upper.line(to: p(10,220))
upper.line(to: p(190,320))
upper.line(to: p(445,205))
upper.curve(to: p(488,203), controlPoint1: p(466,196), controlPoint2: p(477,198))
upper.line(to: p(707,315))
upper.curve(to: p(744,381), controlPoint1: p(744,335), controlPoint2: p(744,357))
upper.line(to: p(744,418))
upper.curve(to: p(716,463), controlPoint1: p(744,446), controlPoint2: p(735,452))
upper.line(to: p(426,608))
upper.line(to: p(385,745))
upper.line(to: p(440,786))
upper.curve(to: p(482,781), controlPoint1: p(458,796), controlPoint2: p(468,788))
upper.line(to: p(850,598))
upper.curve(to: p(944,447), controlPoint1: p(923,561), controlPoint2: p(944,509))
upper.line(to: p(944,352))
upper.curve(to: p(845,190), controlPoint1: p(944,275), controlPoint2: p(916,229))
upper.line(to: p(548,28))
upper.curve(to: p(410,20), controlPoint1: p(478,-10), controlPoint2: p(446,-3))
upper.close()
let lower = NSBezierPath()
lower.move(to: p(620,390))
lower.line(to: p(465,310))
lower.curve(to: p(430,314), controlPoint1: p(451,302), controlPoint2: p(443,305))
lower.line(to: p(170,443))
lower.curve(to: p(120,520), controlPoint1: p(140,460), controlPoint2: p(132,480))
lower.line(to: p(-12,985))
lower.line(to: p(229,873))
lower.line(to: p(328,556))
lower.curve(to: p(360,523), controlPoint1: p(335,538), controlPoint2: p(345,532))
lower.line(to: p(620,398))
lower.close()
let blue = NSGradient(starting: NSColor(srgbRed: 0.035, green: 0.47, blue: 1, alpha: 1), ending: NSColor(srgbRed: 0.36, green: 0.80, blue: 1, alpha: 1))!
blue.draw(in: upper, angle: 12)
blue.draw(in: lower, angle: 12)

guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff), let png = bitmap.representation(using: .png, properties: [:]) else { fatalError("Unable to render icon.") }
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
print("Created 1024×1024 icon at \(CommandLine.arguments[1])")
