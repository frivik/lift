// Draws the Frivik Lift app icon: a one-eyed blob lifting a small barbell.
// Run: swift AppStore/Logo/make_icon.swift <output.png> [size]
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let output = args.count > 1 ? args[1] : "AppIcon.png"
let size = args.count > 2 ? Int(args[2]) ?? 1024 : 1024
let s = CGFloat(size) / 1024

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// Work in a 1024 canvas with y pointing down.
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: s, y: -s)

func linear(_ colors: [CGColor], from: CGPoint, to: CGPoint) {
    let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

// Background: deep plum.
linear([rgb(0x3B1D5E), rgb(0x1C0F30)], from: CGPoint(x: 0, y: 0), to: CGPoint(x: 1024, y: 1024))

// Soft glow behind the creature.
let glow = CGGradient(colorsSpace: space, colors: [rgb(0xFF7A45, 0.35), rgb(0xFF7A45, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 600), startRadius: 0, endCenter: CGPoint(x: 512, y: 600), endRadius: 430, options: [])

let blobTop = rgb(0xFFB04A), blobBottom = rgb(0xFF5A36)
let ink = rgb(0x1C0F30)

// Barbell overhead.
func roundedRect(_ r: CGRect, _ radius: CGFloat, _ color: CGColor) {
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.setFillColor(color); ctx.fillPath()
}
let barY: CGFloat = 250
let steel = rgb(0xF4ECFF)
roundedRect(CGRect(x: 250, y: barY - 14, width: 524, height: 28), 14, steel)
for x in [CGFloat(214), 762] { roundedRect(CGRect(x: x, y: barY - 92, width: 48, height: 184), 22, steel) }
for x in [CGFloat(180), 814] { roundedRect(CGRect(x: x, y: barY - 58, width: 30, height: 116), 14, steel) }

// Arms (stubby, reaching up to the bar).
ctx.setLineCap(.round)
ctx.setLineWidth(58)
ctx.setStrokeColor(rgb(0xFF9A42))
ctx.move(to: CGPoint(x: 392, y: 520)); ctx.addQuadCurve(to: CGPoint(x: 352, y: barY + 6), control: CGPoint(x: 340, y: 400))
ctx.move(to: CGPoint(x: 632, y: 520)); ctx.addQuadCurve(to: CGPoint(x: 672, y: barY + 6), control: CGPoint(x: 684, y: 400))
ctx.strokePath()
// Little hands gripping the bar.
ctx.setFillColor(rgb(0xFFA446))
for x in [CGFloat(352), 672] { ctx.fillEllipse(in: CGRect(x: x - 34, y: barY - 30, width: 68, height: 64)) }

// Feet.
ctx.setFillColor(rgb(0xE8492E))
for x in [CGFloat(420), 604] { ctx.fillEllipse(in: CGRect(x: x - 62, y: 806, width: 124, height: 70)) }

// Body: a wobbly blob.
let center = CGPoint(x: 512, y: 640)
let body = CGMutablePath()
let steps = 240
for i in 0...steps {
    let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
    let wobble = 1 + 0.035 * sin(3 * t + 0.6) + 0.02 * sin(5 * t)
    let x = center.x + 232 * wobble * cos(t)
    let y = center.y + 205 * wobble * sin(t) + (sin(t) > 0 ? 18 * sin(t) : 0) // a heavier bottom
    if i == 0 { body.move(to: CGPoint(x: x, y: y)) } else { body.addLine(to: CGPoint(x: x, y: y)) }
}
body.closeSubpath()
ctx.saveGState()
ctx.addPath(body); ctx.clip()
linear([blobTop, blobBottom], from: CGPoint(x: 512, y: 420), to: CGPoint(x: 512, y: 880))
// Belly shine.
ctx.setFillColor(rgb(0xFFFFFF, 0.16))
ctx.fillEllipse(in: CGRect(x: 360, y: 470, width: 170, height: 90))
ctx.restoreGState()

// One big eye, looking up at the bar.
ctx.setFillColor(rgb(0xFFFFFF))
ctx.fillEllipse(in: CGRect(x: 512 - 92, y: 600 - 92, width: 184, height: 184))
ctx.setFillColor(ink)
ctx.fillEllipse(in: CGRect(x: 528 - 46, y: 562 - 46, width: 92, height: 92))
ctx.setFillColor(rgb(0xFFFFFF))
ctx.fillEllipse(in: CGRect(x: 546 - 14, y: 540 - 14, width: 28, height: 28))

// Effort mouth.
ctx.setFillColor(ink)
ctx.fillEllipse(in: CGRect(x: 512 - 26, y: 742 - 15, width: 52, height: 30))

// Sweat drop.
let drop = CGMutablePath()
drop.move(to: CGPoint(x: 760, y: 470))
drop.addCurve(to: CGPoint(x: 760, y: 548), control1: CGPoint(x: 728, y: 512), control2: CGPoint(x: 730, y: 548))
drop.addCurve(to: CGPoint(x: 760, y: 470), control1: CGPoint(x: 790, y: 548), control2: CGPoint(x: 792, y: 512))
ctx.addPath(drop); ctx.setFillColor(rgb(0x8FD8FF)); ctx.fillPath()

let image = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
print("wrote \(output) (\(size)×\(size))")
