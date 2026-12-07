import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draws the Bridge app icon: a blue corridor bridging over a red one. Designed on a
// 120-unit square with y running down, rendered at 1024 pixels with no transparency.
let size = 1024
let unit = CGFloat(size) / 120
let context = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!
context.translateBy(x: 0, y: CGFloat(size))
context.scaleBy(x: unit, y: -unit)

func color(_ hex: UInt32) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: 1
    )
}
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

context.setFillColor(color(0xFFFFFF))
context.fill(CGRect(x: 0, y: 0, width: 120, height: 120))

// The red corridor, running top to bottom underneath.
context.setFillColor(color(0xF0504A))
context.fill(CGRect(x: 44, y: 0, width: 32, height: 120))

// The blue corridor's deck, waisted where it bridges the red one.
let deck = CGMutablePath()
deck.move(to: point(0, 44))
deck.addLine(to: point(44, 44))
deck.addQuadCurve(to: point(76, 44), control: point(60, 54))
deck.addLine(to: point(120, 44))
deck.addLine(to: point(120, 76))
deck.addLine(to: point(76, 76))
deck.addQuadCurve(to: point(44, 76), control: point(60, 66))
deck.addLine(to: point(0, 76))
deck.closeSubpath()
context.addPath(deck)
context.setFillColor(color(0x2F8BEF))
context.fillPath()

let walls = CGMutablePath()
for x in [CGFloat(44), 76] {
    walls.move(to: point(x, 0)); walls.addLine(to: point(x, 44))
    walls.move(to: point(x, 76)); walls.addLine(to: point(x, 120))
}
walls.move(to: point(0, 44)); walls.addLine(to: point(44, 44))
walls.addQuadCurve(to: point(76, 44), control: point(60, 54)); walls.addLine(to: point(120, 44))
walls.move(to: point(0, 76)); walls.addLine(to: point(44, 76))
walls.addQuadCurve(to: point(76, 76), control: point(60, 66)); walls.addLine(to: point(120, 76))
context.addPath(walls)
context.setStrokeColor(color(0x1B1B1F))
context.setLineWidth(6)
context.setLineCap(.round)
context.setLineJoin(.round)
context.strokePath()

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Couldn't write \(url.path)") }
