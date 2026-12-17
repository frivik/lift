// Draws the Frivik app icons: a bay at a different time of day for each app.
// Frivik Lift: sunrise, with a weight plate as the sun. Frivik Sleep: night, with a crescent moon.
// Run: swift Project/AppStore/Logo/make_icon.swift lift|sleep <output.png> [size] [light|dark|tinted]
// dark and tinted are the iOS home screen variants for Dark Mode and tinted icons.
// The other Frivik themes and example apps are in family_concepts.swift.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let variants = ["light", "dark", "tinted"]
guard args.count > 2, ["lift", "sleep"].contains(args[1]), args.count < 5 || variants.contains(args[4]) else {
    print("usage: swift make_icon.swift lift|sleep <output.png> [size] [light|dark|tinted]"); exit(1)
}
let isLift = args[1] == "lift"
let output = args[2]
let size = args.count > 3 ? Int(args[3]) ?? 1024 : 1024
let variant = args.count > 4 ? args[4] : "light"
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
func circle(_ c: CGPoint, _ r: CGFloat) -> CGRect { CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r) }

let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// Work in a 1024 canvas with y pointing down.
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: CGFloat(size) / 1024, y: -CGFloat(size) / 1024)

func fill(_ color: CGColor, _ path: CGPath) { ctx.addPath(path); ctx.setFillColor(color); ctx.fillPath() }
func star(_ color: CGColor, _ c: CGPoint, _ r: CGFloat) {
    let p = CGMutablePath()
    for i in 0..<8 {
        let a = CGFloat(i) * .pi / 4 - .pi / 2, rr = i % 2 == 0 ? r : r * 0.32
        let pt = CGPoint(x: c.x + rr * cos(a), y: c.y + rr * sin(a))
        i == 0 ? p.move(to: pt) : p.addLine(to: pt)
    }
    p.closeSubpath(); fill(color, p)
}
/// Circle (c, r) minus circle (b, rb), traced as one outline.
func crescentPath(_ c: CGPoint, _ r: CGFloat, bite b: CGPoint, _ rb: CGFloat) -> CGPath {
    func arc(_ center: CGPoint, _ radius: CGFloat, keep: (CGPoint) -> Bool) -> [CGPoint] {
        let n = 720
        let pts = (0..<n).map { i -> CGPoint in let t = CGFloat(i) / CGFloat(n) * 2 * .pi; return CGPoint(x: center.x + radius * cos(t), y: center.y + radius * sin(t)) }
        let k = pts.map(keep)
        guard let start = (0..<n).first(where: { k[$0] && !k[($0 + n - 1) % n] }) else { return pts }
        var out: [CGPoint] = [], i = start
        while k[i] { out.append(pts[i]); i = (i + 1) % n; if i == start { break } }
        return out
    }
    let d = { (p: CGPoint, q: CGPoint) in hypot(p.x - q.x, p.y - q.y) }
    let outer = arc(c, r) { d($0, b) > rb }
    var inner = arc(b, rb) { d($0, c) < r }
    if let last = outer.last, let first = inner.first, let end = inner.last, d(last, first) > d(last, end) { inner.reverse() }
    let p = CGMutablePath(); p.addLines(between: outer + inner); p.closeSubpath()
    return p
}

// Colours: sky top, sky bottom, land, water, glow, then the sun or moon: light, detail.
let (skyTop, skyBottom, land, water, glow, body, detail): (UInt32, UInt32, UInt32, UInt32, UInt32, UInt32, UInt32) =
    switch (isLift, variant) {
    case (true, "dark"): (0x2B1B3D, 0x7A2E4A, 0x1A0C1E, 0x4A1E3C, 0xFFD9A8, 0xFFE7C2, 0xFF8A4C)    // dusk
    case (false, "dark"): (0x05051A, 0x1A1845, 0x020208, 0x10103A, 0xFFE3A3, 0xFFE3A3, 0xFFF4D6)  // deeper night
    // Tinted: grey levels only; the system colours them by brightness.
    case (_, "tinted"): (0x000000, 0x262626, 0x0C0C0C, 0x1C1C1C, 0xFFFFFF, 0xFFFFFF, 0x8C8C8C)
    case (true, _): (0xFF7A45, 0xFFC56E, 0x5A1E3C, 0xC2475A, 0xFFF1C9, 0xFFF1C9, 0xFF9B5A)        // sunrise
    case (false, _): (0x121238, 0x34306F, 0x0A0A22, 0x23205A, 0xFFE3A3, 0xFFE3A3, 0xFFF4D6)       // night
    }
let horizon: CGFloat = 700

// Sky and the glow around the sun or moon.
let sky = CGGradient(colorsSpace: space, colors: [rgb(skyTop), rgb(skyBottom)] as CFArray, locations: nil)!
ctx.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: horizon), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
let c = CGPoint(x: 512, y: 520)
let halo = CGGradient(colorsSpace: space, colors: [rgb(glow, 0.45), rgb(glow, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(halo, startCenter: c, startRadius: 0, endCenter: c, endRadius: 380, options: [])

if isLift {
    // A weight plate rising like the sun.
    let p = CGPoint(x: 512, y: 560)
    ctx.setFillColor(rgb(body)); ctx.fillEllipse(in: circle(p, 200))
    ctx.setStrokeColor(rgb(detail)); ctx.setLineWidth(26); ctx.strokeEllipse(in: circle(p, 140))
    ctx.setFillColor(rgb(detail)); ctx.fillEllipse(in: circle(p, 44))
} else {
    let m = CGPoint(x: 512, y: 540), s: CGFloat = 0.75
    fill(rgb(body), crescentPath(CGPoint(x: m.x - 20 * s, y: m.y + 10 * s), 230 * s, bite: CGPoint(x: m.x + 95 * s, y: m.y - 75 * s), 200 * s))
    for (p, r) in [(CGPoint(x: 250, y: 230), 26.0), (CGPoint(x: 790, y: 300), 34.0), (CGPoint(x: 700, y: 140), 18.0), (CGPoint(x: 180, y: 470), 14.0)] {
        star(rgb(detail), p, CGFloat(r))
    }
}

// Water with the reflection, then the two headlands of the bay.
ctx.setFillColor(rgb(water)); ctx.fill(CGRect(x: 0, y: horizon, width: 1024, height: 324))
ctx.setFillColor(rgb(glow, variant == "tinted" ? 0.4 : 0.55))
for (i, w) in [280.0, 200, 140, 90].enumerated() {
    ctx.fill(CGRect(x: 512 - CGFloat(w) / 2, y: horizon + 50 + CGFloat(i) * 55, width: CGFloat(w), height: 18))
}
let left = CGMutablePath()
left.move(to: CGPoint(x: 0, y: 520)); left.addCurve(to: CGPoint(x: 330, y: 760), control1: CGPoint(x: 160, y: 540), control2: CGPoint(x: 210, y: 700))
left.addCurve(to: CGPoint(x: 0, y: 1024), control1: CGPoint(x: 230, y: 860), control2: CGPoint(x: 120, y: 980)); left.closeSubpath()
let right = CGMutablePath()
right.move(to: CGPoint(x: 1024, y: 600)); right.addCurve(to: CGPoint(x: 700, y: 820), control1: CGPoint(x: 880, y: 610), control2: CGPoint(x: 780, y: 760))
right.addCurve(to: CGPoint(x: 1024, y: 1024), control1: CGPoint(x: 780, y: 900), control2: CGPoint(x: 900, y: 1000)); right.closeSubpath()
fill(rgb(land), left); fill(rgb(land), right)

let url = URL(fileURLWithPath: output)
let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
print("wrote \(output)")
