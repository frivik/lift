// Draws icon concepts for the Frivik app family: 12 styles, each for Lift, Sleep and five example future apps.
// Run: swift Project/AppStore/Logo/family_concepts.swift <output-folder>
// Writes one 1024 px PNG per icon and three comparison sheets (Frivik-family-1.png … -3.png).
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
/// Blend two colours: t = 0 gives a, t = 1 gives b.
func mix(_ a: UInt32, _ b: UInt32, _ t: CGFloat) -> UInt32 {
    var out: UInt32 = 0
    for shift in [16, 8, 0] as [UInt32] {
        let x = CGFloat((a >> shift) & 0xFF), y = CGFloat((b >> shift) & 0xFF)
        out |= UInt32((x + (y - x) * t).rounded()) << shift
    }
    return out
}

// MARK: - The apps

enum App: String, CaseIterable {
    case lift = "Lift", sleep = "Sleep", budget = "Budget", habits = "Habits", notes = "Notes", cook = "Cook", read = "Read"
    var isExample: Bool { self != .lift && self != .sleep }
    /// The app's bright colour.
    var main: UInt32 {
        switch self {
        case .lift: 0xFF7A45; case .sleep: 0x8C7BFF; case .budget: 0xF2B630; case .habits: 0x4CC2FF
        case .notes: 0xFF5D8F; case .cook: 0x8BC34A; case .read: 0x2EC4B6
        }
    }
    /// The app's deep background colour.
    var dark: UInt32 {
        switch self {
        case .lift: 0x2B1B3D; case .sleep: 0x1A1A45; case .budget: 0x2E2614; case .habits: 0x10283D
        case .notes: 0x3A1028; case .cook: 0x1F3314; case .read: 0x0F3532
        }
    }
}

// MARK: - Helpers (1024 canvas, y pointing down)

func linear(_ ctx: CGContext, _ colors: [CGColor], _ from: CGPoint, _ to: CGPoint) {
    let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
func radial(_ ctx: CGContext, _ color: CGColor, at c: CGPoint, radius: CGFloat) {
    let g = CGGradient(colorsSpace: space, colors: [color, color.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
}
func circle(_ c: CGPoint, _ r: CGFloat) -> CGRect { CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r) }
func fill(_ ctx: CGContext, _ color: CGColor, _ path: CGPath) { ctx.addPath(path); ctx.setFillColor(color); ctx.fillPath() }
func roundRect(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }
func background(_ ctx: CGContext, _ hex: UInt32) { ctx.setFillColor(rgb(hex)); ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024)) }
func star(_ ctx: CGContext, _ color: CGColor, _ c: CGPoint, _ r: CGFloat) {
    let p = CGMutablePath()
    for i in 0..<8 {
        let a = CGFloat(i) * .pi / 4 - .pi / 2, rr = i % 2 == 0 ? r : r * 0.32
        let pt = CGPoint(x: c.x + rr * cos(a), y: c.y + rr * sin(a))
        i == 0 ? p.move(to: pt) : p.addLine(to: pt)
    }
    p.closeSubpath(); fill(ctx, color, p)
}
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
func moonPath(_ c: CGPoint, _ s: CGFloat) -> CGPath {
    crescentPath(CGPoint(x: c.x - 20 * s, y: c.y + 10 * s), 230 * s, bite: CGPoint(x: c.x + 95 * s, y: c.y - 75 * s), 200 * s)
}
/// Text centred on a point in the flipped icon canvas.
func label(_ ctx: CGContext, _ string: String, at p: CGPoint, size: CGFloat, color: CGColor, font name: String = "AvenirNext-Bold", kern: CGFloat = 0) {
    let font = CTFontCreateWithName(name as CFString, size, nil)
    let attr = NSAttributedString(string: string, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font,
                                                                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                                                                NSAttributedString.Key(kCTKernAttributeName as String): kern])
    let line = CTLineCreateWithAttributedString(attr)
    let w = CTLineGetTypographicBounds(line, nil, nil, nil)
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y); ctx.scaleBy(x: 1, y: -1)
    ctx.textPosition = CGPoint(x: -CGFloat(w) / 2, y: -size * 0.35)
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

// MARK: - Symbols: one per app, about 600 px wide at scale 1

/// `shapes` are filled areas, `strokes` are centre lines with a thickness, `holes` are cut out in the background colour.
/// Line styles (neon, constellation) stroke all of them instead.
struct Symbol { var shapes: [CGPath] = []; var strokes: [(CGPath, CGFloat)] = []; var holes: [CGPath] = [] }

func symbol(_ app: App, _ c: CGPoint, _ s: CGFloat) -> Symbol {
    var t = CGAffineTransform(translationX: c.x, y: c.y).scaledBy(x: s, y: s)
    func rr(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: &t)
    }
    func poly(_ pts: [(CGFloat, CGFloat)], closed: Bool = true) -> CGPath {
        let p = CGMutablePath(); p.addLines(between: pts.map { CGPoint(x: $0.0, y: $0.1) }, transform: t)
        if closed { p.closeSubpath() }
        return p
    }
    var sym = Symbol()
    switch app {
    case .lift:
        sym.strokes = [(poly([(-300, 0), (300, 0)], closed: false), 36)]
        sym.shapes = [(-255.0, 62.0, 250.0), (-185, 50, 185), (185, 50, 185), (255, 62, 250)].map { rr($0.0 - $0.1 / 2, -$0.2 / 2, $0.1, $0.2, 16) }
    case .sleep:
        sym.shapes = [moonPath(c, s)]
    case .budget:   // a pie chart with one slice pulled out
        let body = CGMutablePath()
        body.move(to: .zero, transform: t); body.addArc(center: .zero, radius: 230, startAngle: 0, endAngle: 1.5 * .pi, clockwise: false, transform: t); body.closeSubpath()
        let o = CGPoint(x: 34, y: -34)
        let slice = CGMutablePath()
        slice.move(to: o, transform: t); slice.addArc(center: o, radius: 230, startAngle: 1.5 * .pi, endAngle: 2 * .pi, clockwise: false, transform: t); slice.closeSubpath()
        sym.shapes = [body, slice]
    case .habits:   // a check mark
        sym.strokes = [(poly([(-200, 10), (-60, 150), (215, -150)], closed: false), 96)]
    case .notes:    // a page with a folded corner and three lines
        sym.shapes = [poly([(-180, -240), (70, -240), (180, -130), (180, 240), (-180, 240)])]
        sym.holes = [rr(-115, -80, 230, 36, 18), rr(-115, 12, 230, 36, 18), rr(-115, 104, 150, 36, 18)]
    case .cook:     // a pot with a lid
        var k = t
        sym.shapes = [rr(-210, -40, 420, 250, 80), rr(-250, -112, 500, 46, 23), CGPath(ellipseIn: CGRect(x: -36, y: -186, width: 72, height: 72), transform: &k),
                      rr(-305, 0, 120, 46, 23), rr(185, 0, 120, 46, 23)]
    case .read:     // an open book
        func page(_ side: CGFloat) -> CGPath {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: side * 22, y: -140), transform: t)
            p.addQuadCurve(to: CGPoint(x: side * 295, y: -165), control: CGPoint(x: side * 150, y: -215), transform: t)
            p.addLine(to: CGPoint(x: side * 295, y: 175), transform: t)
            p.addQuadCurve(to: CGPoint(x: side * 22, y: 205), control: CGPoint(x: side * 150, y: 130), transform: t)
            p.closeSubpath(); return p
        }
        sym.shapes = [page(-1), page(1)]
    }
    return sym
}
func drawFill(_ ctx: CGContext, _ app: App, _ c: CGPoint, _ s: CGFloat, _ color: CGColor, hole: CGColor) {
    let sym = symbol(app, c, s)
    ctx.setFillColor(color); for p in sym.shapes { ctx.addPath(p); ctx.fillPath() }
    ctx.setStrokeColor(color); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    for (p, w) in sym.strokes { ctx.setLineWidth(w * s); ctx.addPath(p); ctx.strokePath() }
    ctx.setFillColor(hole); for p in sym.holes { ctx.addPath(p); ctx.fillPath() }
}
func drawLine(_ ctx: CGContext, _ app: App, _ c: CGPoint, _ s: CGFloat, _ color: CGColor, _ w: CGFloat) {
    let sym = symbol(app, c, s)
    ctx.setStrokeColor(color); ctx.setLineWidth(w); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    for p in sym.shapes + sym.holes + sym.strokes.map(\.0) { ctx.addPath(p) }
    ctx.strokePath()
}
/// The symbol's outlines as point lists (curves flattened), for constellations.
func outlines(_ app: App, _ c: CGPoint, _ s: CGFloat) -> [(points: [CGPoint], closed: Bool)] {
    let sym = symbol(app, c, s)
    var result: [(points: [CGPoint], closed: Bool)] = []
    for path in sym.shapes + sym.strokes.map(\.0) {
        var current: [CGPoint] = [], closed = false
        path.applyWithBlock { e in
            let el = e.pointee
            let last = current.last ?? .zero
            switch el.type {
            case .moveToPoint:
                if current.count > 1 { result.append((current, closed)) }
                current = [el.points[0]]; closed = false
            case .addLineToPoint: current.append(el.points[0])
            case .addQuadCurveToPoint:
                for i in 1...8 { let u = CGFloat(i) / 8, a = el.points[0], b = el.points[1]
                    current.append(CGPoint(x: (1 - u) * (1 - u) * last.x + 2 * (1 - u) * u * a.x + u * u * b.x, y: (1 - u) * (1 - u) * last.y + 2 * (1 - u) * u * a.y + u * u * b.y)) }
            case .addCurveToPoint:
                for i in 1...8 { let u = CGFloat(i) / 8, a = el.points[0], b = el.points[1], d = el.points[2]
                    let m = 1 - u
                    current.append(CGPoint(x: m * m * m * last.x + 3 * m * m * u * a.x + 3 * m * u * u * b.x + u * u * u * d.x,
                                           y: m * m * m * last.y + 3 * m * m * u * a.y + 3 * m * u * u * b.y + u * u * u * d.y)) }
            case .closeSubpath: closed = true
            @unknown default: break
            }
        }
        if current.count > 1 { result.append((current, closed)) }
    }
    return result
}

// MARK: - 1. The bay: the same bay at a different time of day for each app

func bay(_ ctx: CGContext, _ app: App) {
    let (skyTop, skyBottom, land, water, glow): (UInt32, UInt32, UInt32, UInt32, UInt32) = switch app {
    case .lift: (0xFF7A45, 0xFFC56E, 0x5A1E3C, 0xC2475A, 0xFFF1C9)     // sunrise
    case .sleep: (0x121238, 0x34306F, 0x0A0A22, 0x23205A, 0xFFE3A3)    // night
    case .budget: (0xE9952E, 0xFFE09A, 0x4A3412, 0xC98A2E, 0xFFF6D8)   // golden hour
    case .habits: (0x7FC8FF, 0xFFD6E0, 0x2C4A6E, 0x5C8FD0, 0xFFFFFF)   // early morning
    case .notes: (0x7D8AA3, 0xC9D1DD, 0x3A4152, 0x6E7C94, 0xFFFFFF)    // a rainy day
    case .cook: (0x6A3D9A, 0xFF8F6B, 0x2A1838, 0x8E4D86, 0xFFE0C2)     // dinner time
    case .read: (0x0B2E38, 0x1F6E6A, 0x061A1E, 0x14504F, 0xB8FFF0)     // northern lights
    }
    linear(ctx, [rgb(skyTop), rgb(skyBottom)], CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 700))
    let horizon: CGFloat = 700
    let c = CGPoint(x: 512, y: 520)
    if app == .read {   // aurora ribbons
        for (i, col) in [0x3DF0B5, 0x8C7BFF, 0x3DD6A3].enumerated() {
            ctx.saveGState(); ctx.setShadow(offset: .zero, blur: 50, color: rgb(UInt32(col), 0.9))
            ctx.setStrokeColor(rgb(UInt32(col), 0.35)); ctx.setLineWidth(40); ctx.setLineCap(.round)
            let y = 170 + CGFloat(i) * 60
            ctx.move(to: CGPoint(x: -40, y: y + 80)); ctx.addCurve(to: CGPoint(x: 1064, y: y), control1: CGPoint(x: 300, y: y - 120), control2: CGPoint(x: 650, y: y + 160))
            ctx.strokePath(); ctx.restoreGState()
        }
    }
    radial(ctx, rgb(glow, 0.45), at: c, radius: 380)
    switch app {
    case .lift:   // a weight plate rising like the sun
        let p = CGPoint(x: 512, y: 560)
        ctx.setFillColor(rgb(0xFFF1C9)); ctx.fillEllipse(in: circle(p, 200))
        ctx.setStrokeColor(rgb(0xFF9B5A)); ctx.setLineWidth(26); ctx.strokeEllipse(in: circle(p, 140))
        ctx.setFillColor(rgb(0xFF9B5A)); ctx.fillEllipse(in: circle(p, 44))
    case .sleep:
        fill(ctx, rgb(0xFFE3A3), moonPath(CGPoint(x: 512, y: 540), 0.75))
        for (p, r) in [(CGPoint(x: 250, y: 230), 26.0), (CGPoint(x: 790, y: 300), 34.0), (CGPoint(x: 700, y: 140), 18.0), (CGPoint(x: 180, y: 470), 14.0)] {
            star(ctx, rgb(0xFFF4D6), p, CGFloat(r))
        }
    default:
        drawFill(ctx, app, c, 0.62, rgb(glow), hole: rgb(mix(skyTop, skyBottom, 0.6)))
    }
    if app == .notes {   // rain
        ctx.setStrokeColor(rgb(0xFFFFFF, 0.5)); ctx.setLineWidth(10); ctx.setLineCap(.round)
        for (x, y) in [(150.0, 120.0), (300, 60), (760, 110), (880, 260), (130, 380), (860, 470), (420, 90), (620, 60)] {
            ctx.move(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x - 24, y: y + 70))
        }
        ctx.strokePath()
    }
    ctx.setFillColor(rgb(water)); ctx.fill(CGRect(x: 0, y: horizon, width: 1024, height: 324))
    ctx.setFillColor(rgb(glow, 0.55))
    for (i, w) in [280.0, 200, 140, 90].enumerated() {
        ctx.fill(CGRect(x: 512 - CGFloat(w) / 2, y: horizon + 50 + CGFloat(i) * 55, width: CGFloat(w), height: 18))
    }
    let left = CGMutablePath()
    left.move(to: CGPoint(x: 0, y: 520)); left.addCurve(to: CGPoint(x: 330, y: 760), control1: CGPoint(x: 160, y: 540), control2: CGPoint(x: 210, y: 700))
    left.addCurve(to: CGPoint(x: 0, y: 1024), control1: CGPoint(x: 230, y: 860), control2: CGPoint(x: 120, y: 980)); left.closeSubpath()
    let right = CGMutablePath()
    right.move(to: CGPoint(x: 1024, y: 600)); right.addCurve(to: CGPoint(x: 700, y: 820), control1: CGPoint(x: 880, y: 610), control2: CGPoint(x: 780, y: 760))
    right.addCurve(to: CGPoint(x: 1024, y: 1024), control1: CGPoint(x: 780, y: 900), control2: CGPoint(x: 900, y: 1000)); right.closeSubpath()
    fill(ctx, rgb(land), left); fill(ctx, rgb(land), right)
}

// MARK: - 2. Knit: Nordic sweater stitches, shared zigzag bands, one motif per app

/// The app's symbol as a coarse grid of stitches ("#" = stitch).
func motif(_ app: App) -> [String] {
    switch app {
    case .lift: return [".##.......##.", "###.......###", "#############", "###.......###", ".##.......##."]
    case .sleep: return ["..####.....", ".##........", "##.......#.", "##......###", "##.......#.", ".##........", "..####....."]
    case .budget: return ["...####.##.", ".######.###", ".######.###", "#######....", "###########", "###########", ".#########.", "..#######..", "....###...."]
    case .notes: return ["######...", "######.#.", "######.##", "#########", "#.......#", "#########", "#.......#", "#########", "#.....###", "#########"]
    case .cook: return ["......#......", "....#####....", ".###########.", "..#########..", "#############", "..#########..", "..#########..", "...#######..."]
    case .read: return [".###...###.", "#####.#####", "#####.#####", "#####.#####", "#####.#####", "#####.#####", ".####.####.", "...##.##..."]
    default:
        let n = 11, px = 12, size = n * px
        var data = [UInt8](repeating: 0, count: size * size)
        let gray = CGColorSpaceCreateDeviceGray()
        let ctx = CGContext(data: &data, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size, space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(size)); ctx.scaleBy(x: 1, y: -1)
        drawFill(ctx, app, CGPoint(x: CGFloat(size) / 2, y: CGFloat(size) / 2), CGFloat(size) / 620, CGColor(gray: 1, alpha: 1), hole: CGColor(gray: 0, alpha: 1))
        return (0..<n).map { r in
            String((0..<n).map { c -> Character in
                var sum = 0
                for y in 0..<px { for x in 0..<px { sum += Int(data[(r * px + y) * size + c * px + x]) } }
                return Double(sum) / Double(px * px * 255) > 0.42 ? "#" : "."
            })
        }
    }
}

func knit(_ ctx: CGContext, _ app: App) {
    let bg = app == .lift ? 0xC8402F : mix(app.main, app.dark, 0.3)
    let yarn = rgb(0xFFF4E6)
    let band = rgb(app == .lift ? 0x2B1B3D : app == .sleep ? app.main : mix(app.main, 0xFFFFFF, 0.45))
    let n = 19, cell = 1024 / CGFloat(n)
    var grid = Array(repeating: Array(repeating: 0, count: n), count: n)
    for row in [2, 3, 15, 16] {
        for col in 0..<n where (row == 2 || row == 15) ? col % 4 == 1 : col % 2 == 0 { grid[row][col] = 2 }
    }
    let used = motif(app).filter { $0.contains("#") }   // drop empty rows so the motif sits in the middle
    let top = (n - used.count) / 2, left = (n - used[0].count) / 2
    for (r, line) in used.enumerated() { for (c, ch) in line.enumerated() where ch == "#" { grid[top + r][left + c] = 1 } }
    background(ctx, bg)
    for r in 0..<n {
        for c in 0..<n {
            let color: CGColor = switch grid[r][c] { case 1: yarn; case 2: band; default: rgb(0x000000, 0.10) }
            let cx = (CGFloat(c) + 0.5) * cell, cy = (CGFloat(r) + 0.5) * cell
            for side in [-1.0, 1.0] {
                ctx.saveGState()
                ctx.translateBy(x: cx + CGFloat(side) * cell * 0.2, y: cy)
                ctx.rotate(by: CGFloat(side) * 0.5)
                ctx.setFillColor(color)
                ctx.fillEllipse(in: CGRect(x: -cell * 0.2, y: -cell * 0.44, width: cell * 0.4, height: cell * 0.88))
                ctx.restoreGState()
            }
        }
    }
}

// MARK: - 3. The f: Lift and Sleep turn part of the f into their object; later apps put theirs beside it

func letterF(_ ctx: CGContext, _ app: App) {
    let ink = rgb(0xFFF4E6), accent = rgb(app.main)
    background(ctx, 0x1E1B3A)
    radial(ctx, rgb(app.main, 0.28), at: CGPoint(x: 512, y: 512), radius: 520)
    ctx.setLineCap(.round); ctx.setLineJoin(.round)
    let stemX: CGFloat = app.isExample ? 380 : 470
    ctx.setStrokeColor(ink); ctx.setLineWidth(120)
    ctx.move(to: CGPoint(x: stemX, y: 830)); ctx.addLine(to: CGPoint(x: stemX, y: 400)); ctx.strokePath()
    if app == .sleep {
        fill(ctx, accent, crescentPath(CGPoint(x: 590, y: 330), 180, bite: CGPoint(x: 680, y: 270), 165))
        star(ctx, ink, CGPoint(x: 760, y: 470), 40)
    } else {
        ctx.setStrokeColor(ink); ctx.setLineWidth(120)
        ctx.move(to: CGPoint(x: stemX, y: 420))
        ctx.addCurve(to: CGPoint(x: stemX + 230, y: 250), control1: CGPoint(x: stemX, y: 260), control2: CGPoint(x: stemX + 130, y: 210))
        ctx.strokePath()
    }
    if app == .lift {
        ctx.setStrokeColor(ink); ctx.setLineWidth(46)
        ctx.move(to: CGPoint(x: 200, y: 540)); ctx.addLine(to: CGPoint(x: 824, y: 540)); ctx.strokePath()
        for (x, w, h) in [(250.0, 64.0, 250.0), (318, 52, 190), (706, 52, 190), (774, 64, 250)] {
            fill(ctx, accent, roundRect(CGRect(x: CGFloat(x) - CGFloat(w) / 2, y: 540 - CGFloat(h) / 2, width: CGFloat(w), height: CGFloat(h)), 18))
        }
    } else {
        ctx.setStrokeColor(ink); ctx.setLineWidth(100)
        ctx.move(to: CGPoint(x: stemX - 140, y: 540)); ctx.addLine(to: CGPoint(x: stemX + 170, y: 540)); ctx.strokePath()
        if app.isExample { drawFill(ctx, app, CGPoint(x: 740, y: 640), 0.4, accent, hole: rgb(0x1E1B3A)) }
    }
}

// MARK: - 4. Blob family: the one-eyed blob in each app's colour with the app's object

func blob(_ ctx: CGContext, _ app: App) {
    background(ctx, app.dark)
    let ink = rgb(0x15123A)
    let center = CGPoint(x: 512, y: 640)
    let shape = CGMutablePath()
    for i in 0...240 {
        let t = CGFloat(i) / 240 * 2 * .pi
        let x = center.x + 250 * cos(t), y = center.y + 230 * sin(t) + (sin(t) > 0 ? 30 * sin(t) : -20 * sin(t) * sin(t))
        i == 0 ? shape.move(to: CGPoint(x: x, y: y)) : shape.addLine(to: CGPoint(x: x, y: y))
    }
    shape.closeSubpath()
    fill(ctx, rgb(app.main), shape)
    let prop = rgb(app == .sleep ? 0xFFE3A3 : 0xF2EEF8)
    if app == .sleep {
        fill(ctx, prop, moonPath(CGPoint(x: 512, y: 250), 0.5))
        ctx.setStrokeColor(ink); ctx.setLineCap(.round); ctx.setLineWidth(30)
        ctx.addArc(center: CGPoint(x: 512, y: 590), radius: 95, startAngle: .pi * 0.2, endAngle: .pi * 0.8, clockwise: false)
        ctx.strokePath()
    } else {
        if app == .lift { drawFill(ctx, app, CGPoint(x: 512, y: 300), 1.05, prop, hole: rgb(app.dark)) }
        else { drawFill(ctx, app, CGPoint(x: 512, y: 250), 0.4, prop, hole: rgb(app.dark)) }
        ctx.setFillColor(rgb(0xFFFFFF)); ctx.fillEllipse(in: circle(CGPoint(x: 512, y: 610), 105))
        ctx.setFillColor(ink); ctx.fillEllipse(in: circle(CGPoint(x: 512, y: 575), 52))
    }
}

// MARK: - 5. Runes: gold strokes carved around one vertical stave

func runes(_ ctx: CGContext, _ app: App) {
    background(ctx, mix(app.dark, app.main, 0.18))
    radial(ctx, rgb(0xFFFFFF, 0.10), at: CGPoint(x: 430, y: 380), radius: 700)
    ctx.setStrokeColor(rgb(0xE9C46A)); ctx.setLineWidth(54); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.move(to: CGPoint(x: 512, y: 190)); ctx.addLine(to: CGPoint(x: 512, y: 834)); ctx.strokePath()
    func line(_ pts: [(CGFloat, CGFloat)]) {
        ctx.move(to: CGPoint(x: pts[0].0, y: pts[0].1)); for p in pts.dropFirst() { ctx.addLine(to: CGPoint(x: p.0, y: p.1)) }
    }
    switch app {
    case .lift:
        line([(250, 512), (774, 512)])
        for x in [250.0, 330, 694, 774] { let h: CGFloat = (x == 250 || x == 774) ? 130 : 90; line([(CGFloat(x), 512 - h), (CGFloat(x), 512 + h)]) }
    case .sleep:
        line([(512, 270), (340, 400), (340, 600), (512, 730)])
        line([(720, 300), (720, 400)]); line([(670, 350), (770, 350)])
    case .budget: line([(512, 420), (710, 250)]); line([(512, 580), (710, 410)])   // ᚠ, fehu: the rune for wealth
    case .habits: line([(320, 520), (440, 640), (720, 350)])
    case .notes: line([(512, 360), (720, 360)]); line([(512, 480), (720, 480)]); line([(512, 600), (650, 600)])
    case .cook: line([(310, 490), (370, 690), (654, 690), (714, 490)])
    case .read: line([(300, 700), (300, 430), (512, 330), (724, 430), (724, 700)])
    }
    ctx.strokePath()
}

// MARK: - 6. Paper layers: stacked paper cut-outs with soft shadows

func paper(_ ctx: CGContext, _ app: App) {
    let tones = [mix(app.main, app.dark, 0.3), app.main, mix(app.main, 0xFFFFFF, 0.25), mix(app.main, 0xFFFFFF, 0.5), mix(app.main, 0xFFFFFF, 0.8)]
    background(ctx, tones[0])
    let c = CGPoint(x: 512, y: 512)
    func layer(_ draw: () -> Void) {
        ctx.saveGState(); ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: rgb(0x000000, 0.35))
        ctx.beginTransparencyLayer(auxiliaryInfo: nil); draw(); ctx.endTransparencyLayer(); ctx.restoreGState()
    }
    switch app {
    case .lift:
        for (i, tone) in tones.dropFirst().enumerated() { layer { ctx.setFillColor(rgb(tone)); ctx.fillEllipse(in: circle(c, 420 - CGFloat(i) * 85)) } }
        ctx.saveGState(); ctx.setShadow(offset: CGSize(width: 0, height: 8), blur: 16, color: rgb(0x000000, 0.4))
        ctx.setFillColor(rgb(tones[0])); ctx.fillEllipse(in: circle(c, 70)); ctx.restoreGState()
    case .sleep:
        for (i, tone) in tones.dropFirst().enumerated() {
            let k = CGFloat(i)
            layer { fill(ctx, rgb(tone), moonPath(CGPoint(x: 500 + k * 12, y: 520 - k * 8), 1.6 - k * 0.3)) }
        }
    default:
        for (i, tone) in tones.dropFirst().prefix(3).enumerated() { layer { ctx.setFillColor(rgb(tone)); ctx.fillEllipse(in: circle(c, 430 - CGFloat(i) * 80)) } }
        layer { drawFill(ctx, app, c, 0.62, rgb(0xFFFDF8), hole: rgb(tones[3])) }
    }
}

// MARK: - 7. Open door: a painted Nordic door left ajar; the app sits in its round window

func door(_ ctx: CGContext, _ app: App) {
    let wall = mix(app.main, 0xFFFFFF, 0.82), paint = mix(app.main, app.dark, 0.35)
    background(ctx, wall)
    let spill = CGMutablePath()
    spill.move(to: CGPoint(x: 300, y: 880)); spill.addLine(to: CGPoint(x: 740, y: 880)); spill.addLine(to: CGPoint(x: 1024, y: 1024)); spill.addLine(to: CGPoint(x: 140, y: 1024)); spill.closeSubpath()
    fill(ctx, rgb(0xFFD36E, 0.55), spill)
    fill(ctx, rgb(0x2A2230), roundRect(CGRect(x: 270, y: 150, width: 484, height: 750), 30))
    ctx.saveGState(); ctx.addPath(roundRect(CGRect(x: 300, y: 180, width: 424, height: 700), 18)); ctx.clip()
    linear(ctx, [rgb(0xFFF3C4), rgb(0xFFC14D)], CGPoint(x: 700, y: 200), CGPoint(x: 400, y: 880))
    ctx.restoreGState()
    let leaf = CGMutablePath()
    leaf.move(to: CGPoint(x: 300, y: 180)); leaf.addLine(to: CGPoint(x: 600, y: 225)); leaf.addLine(to: CGPoint(x: 600, y: 840)); leaf.addLine(to: CGPoint(x: 300, y: 880)); leaf.closeSubpath()
    fill(ctx, rgb(paint), leaf)
    let window = CGPoint(x: 455, y: 400)
    ctx.setFillColor(rgb(0xFFF3C4)); ctx.fillEllipse(in: CGRect(x: window.x - 100, y: window.y - 110, width: 200, height: 220))
    drawFill(ctx, app, window, 0.27, rgb(paint), hole: rgb(0xFFF3C4))
    ctx.setFillColor(rgb(0xE9C46A)); ctx.fillEllipse(in: circle(CGPoint(x: 560, y: 560), 22))
    ctx.setStrokeColor(rgb(0x000000, 0.18)); ctx.setLineWidth(10)
    ctx.addPath(roundRect(CGRect(x: 345, y: 600, width: 210, height: 210), 10)); ctx.strokePath()
}

// MARK: - 8. Three shapes: circle, half-circle and bar in Bauhaus colours, arranged for each app

func shapes(_ ctx: CGContext, _ app: App) {
    let cream = rgb(0xF3EBDD), red = rgb(0xE2432F), blue = rgb(0x2B4BA6), yellow = rgb(0xF2B630), black = rgb(0x1C1A1F)
    background(ctx, 0xF3EBDD)
    func half(_ c: CGPoint, _ r: CGFloat, facing angle: CGFloat, _ color: CGColor) {
        let p = CGMutablePath(); p.addArc(center: c, radius: r, startAngle: angle - .pi / 2, endAngle: angle + .pi / 2, clockwise: false); p.closeSubpath()
        fill(ctx, color, p)
    }
    func disc(_ c: CGPoint, _ r: CGFloat, _ color: CGColor) { ctx.setFillColor(color); ctx.fillEllipse(in: circle(c, r)) }
    func bar(_ r: CGRect, _ color: CGColor) { ctx.setFillColor(color); ctx.fill(r) }
    switch app {
    case .lift:
        bar(CGRect(x: 0, y: 700, width: 1024, height: 324), blue)
        bar(CGRect(x: 170, y: 490, width: 684, height: 44), black)
        half(CGPoint(x: 330, y: 512), 190, facing: .pi, red); half(CGPoint(x: 694, y: 512), 190, facing: 0, yellow)
    case .sleep:
        disc(CGPoint(x: 470, y: 470), 250, blue); disc(CGPoint(x: 580, y: 390), 220, cream); disc(CGPoint(x: 770, y: 250), 50, yellow)
        half(CGPoint(x: 512, y: 1024), 230, facing: -.pi / 2, red)
        bar(CGRect(x: 120, y: 840, width: 784, height: 30), black)
    case .budget:   // a coin dropping into a bowl
        half(CGPoint(x: 1024, y: 0), 240, facing: .pi * 0.75, red)
        disc(CGPoint(x: 512, y: 430), 150, yellow)
        half(CGPoint(x: 512, y: 690), 270, facing: .pi / 2, blue)
        bar(CGRect(x: 180, y: 676, width: 664, height: 30), black)
    case .habits:   // a check over a blue circle
        disc(CGPoint(x: 512, y: 540), 270, blue)
        half(CGPoint(x: 0, y: 0), 230, facing: .pi / 4, red)
        disc(CGPoint(x: 820, y: 830), 70, yellow)
        ctx.setStrokeColor(black); ctx.setLineWidth(70); ctx.setLineCap(.butt); ctx.setLineJoin(.miter)
        ctx.move(to: CGPoint(x: 330, y: 540)); ctx.addLine(to: CGPoint(x: 460, y: 670)); ctx.addLine(to: CGPoint(x: 740, y: 360)); ctx.strokePath()
    case .notes:    // a page of lines and a red dot
        half(CGPoint(x: 0, y: 1024), 280, facing: -.pi / 4, yellow)
        bar(CGRect(x: 320, y: 170, width: 384, height: 660), blue)
        for (y, w) in [(330.0, 250.0), (430, 250), (530, 170)] { bar(CGRect(x: 387, y: CGFloat(y), width: CGFloat(w), height: 34), cream) }
        disc(CGPoint(x: 760, y: 780), 80, red)
    case .cook:     // a bowl with an egg yolk and a spoon
        half(CGPoint(x: 512, y: 1024), 210, facing: -.pi / 2, blue)
        half(CGPoint(x: 512, y: 560), 290, facing: .pi / 2, red)
        disc(CGPoint(x: 430, y: 470), 110, yellow)
        ctx.setStrokeColor(black); ctx.setLineWidth(36); ctx.setLineCap(.butt)
        ctx.move(to: CGPoint(x: 590, y: 200)); ctx.addLine(to: CGPoint(x: 720, y: 520)); ctx.strokePath()
    case .read:     // an open book under a rising sun
        disc(CGPoint(x: 512, y: 300), 95, yellow)
        half(CGPoint(x: 340, y: 660), 172, facing: -.pi / 2, blue); half(CGPoint(x: 684, y: 660), 172, facing: -.pi / 2, red)
        bar(CGRect(x: 150, y: 656, width: 724, height: 32), black)
        bar(CGRect(x: 497, y: 470, width: 30, height: 200), black)
    }
}

// MARK: - 9. Badge: "FRIVIK · <APP> · FREE FOREVER" around a round badge

func badge(_ ctx: CGContext, _ app: App) {
    background(ctx, app.main)
    let c = CGPoint(x: 512, y: 512), bg = rgb(app.main)
    ctx.setFillColor(rgb(app.dark)); ctx.fillEllipse(in: circle(c, 420))
    ctx.setStrokeColor(bg); ctx.setLineWidth(8); ctx.strokeEllipse(in: circle(c, 290))
    drawFill(ctx, app, c, 0.62, bg, hole: rgb(app.dark))
    let text = Array("FRIVIK · \(app.rawValue.uppercased()) · FREE FOREVER · ")
    let font = CTFontCreateWithName("AvenirNext-Bold" as CFString, 54, nil)
    let widths = text.map { ch -> CGFloat in
        let l = CTLineCreateWithAttributedString(NSAttributedString(string: String(ch), attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
        return CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)) + 6
    }
    let radius: CGFloat = 345
    let scale = (2 * .pi * radius) / widths.reduce(0, +)
    var angle = -CGFloat.pi / 2
    for (ch, w) in zip(text, widths) {
        let mid = angle + w * scale / 2 / radius
        ctx.saveGState()
        ctx.translateBy(x: c.x + radius * cos(mid), y: c.y + radius * sin(mid)); ctx.rotate(by: mid + .pi / 2)
        label(ctx, String(ch), at: .zero, size: 54, color: bg)
        ctx.restoreGState()
        angle += w * scale / radius
    }
}

// MARK: - 10. Neon: a shared pink neon frame; the symbol glows in the app's colour

func neon(_ ctx: CGContext, _ app: App) {
    linear(ctx, [rgb(0x1A1326), rgb(0x0B0812)], CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 1024))
    func glow(_ color: UInt32, _ draw: (CGFloat, CGColor) -> Void) {
        for (blur, alpha, width) in [(60.0, 0.9, 30.0), (24, 1, 22)] {
            ctx.saveGState(); ctx.setShadow(offset: .zero, blur: CGFloat(blur), color: rgb(color, CGFloat(alpha)))
            draw(CGFloat(width), rgb(color)); ctx.restoreGState()
        }
        draw(8, rgb(0xFFFFFF, 0.85))
    }
    glow(0xFF4FA3) { w, col in ctx.setStrokeColor(col); ctx.setLineWidth(w * 0.7); ctx.addPath(roundRect(CGRect(x: 130, y: 130, width: 764, height: 764), 160)); ctx.strokePath() }
    glow(mix(app.main, 0xFFFFFF, 0.1)) { w, col in drawLine(ctx, app, CGPoint(x: 512, y: 512), 0.9, col, w) }
}

// MARK: - 11. Constellation: the symbol traced as stars joined by faint lines

func constellation(_ ctx: CGContext, _ app: App) {
    linear(ctx, [rgb(mix(app.dark, app.main, 0.22)), rgb(mix(app.dark, 0x000000, 0.5))], CGPoint(x: 0, y: 0), CGPoint(x: 1024, y: 1024))
    var seed: UInt64 = 42
    func rnd() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(seed >> 33) / CGFloat(1 << 31) }
    for _ in 0..<70 { ctx.setFillColor(rgb(0xFFFFFF, 0.25 + 0.4 * rnd())); ctx.fillEllipse(in: circle(CGPoint(x: rnd() * 1024, y: rnd() * 1024), 2 + 3 * rnd())) }
    var paths = outlines(app, CGPoint(x: 512, y: 512), app == .sleep ? 1.2 : 1.05)
    if app == .lift {   // hand-placed: plates as pairs of stars, joined by the bar
        let p = { (x: CGFloat, y: CGFloat) in CGPoint(x: x, y: y) }
        paths = [([p(220, 380), p(220, 644)], false), ([p(310, 430), p(310, 594)], false), ([p(714, 430), p(714, 594)], false),
                 ([p(804, 380), p(804, 644)], false), ([p(310, 512), p(512, 500), p(714, 512)], false)]
    }
    func length(_ p: [CGPoint], _ closed: Bool) -> CGFloat {
        let pts = closed ? p + [p[0]] : p
        return zip(pts, pts.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }
    let total = paths.reduce(0) { $0 + length($1.points, $1.closed) }
    var stars: [CGPoint] = []
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.45)); ctx.setLineWidth(6); ctx.setLineCap(.round)
    for (pts, closed) in paths {
        // Stars spaced evenly along each outline.
        let len = length(pts, closed)
        if app == .lift {
            ctx.move(to: pts[0]); for q in pts.dropFirst() { ctx.addLine(to: q) }
            stars += pts; continue
        }
        let count = max(closed ? 3 : 2, Int((len / total * 14).rounded()))
        let loop = closed ? pts + [pts[0]] : pts
        var chosen: [CGPoint] = []
        for k in 0..<count {
            let target = closed ? len * CGFloat(k) / CGFloat(count) : len * CGFloat(k) / CGFloat(count - 1)
            var walked: CGFloat = 0
            for (a, b) in zip(loop, loop.dropFirst()) {
                let d = hypot(b.x - a.x, b.y - a.y)
                if walked + d >= target - 0.01 { let u = d == 0 ? 0 : (target - walked) / d; chosen.append(CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)); break }
                walked += d
            }
        }
        if chosen.isEmpty { continue }
        ctx.move(to: chosen[0]); for p in chosen.dropFirst() { ctx.addLine(to: p) }
        if closed { ctx.closePath() }
        stars += chosen
    }
    ctx.strokePath()
    for (i, p) in stars.enumerated() {
        let r: CGFloat = i % 3 == 0 ? 28 : 19
        radial(ctx, rgb(0xFFF1C9, 0.7), at: p, radius: r * 2.6)
        star(ctx, rgb(0xFFFFFF), p, r)
    }
}

// MARK: - 12. Stamp: a postage stamp worth 0 kr, because every Frivik app is free

func stamp(_ ctx: CGContext, _ app: App) {
    background(ctx, app.dark)
    ctx.saveGState()
    ctx.translateBy(x: 512, y: 520); ctx.rotate(by: -0.07)
    let paperRect = CGRect(x: -330, y: -390, width: 660, height: 780)
    let edge = CGMutablePath(); edge.addRect(paperRect)
    let r: CGFloat = 22, stepX = paperRect.width / 12, stepY = paperRect.height / 14
    for i in 0...12 { let x = paperRect.minX + CGFloat(i) * stepX; edge.addEllipse(in: circle(CGPoint(x: x, y: paperRect.minY), r)); edge.addEllipse(in: circle(CGPoint(x: x, y: paperRect.maxY), r)) }
    for i in 1..<14 { let y = paperRect.minY + CGFloat(i) * stepY; edge.addEllipse(in: circle(CGPoint(x: paperRect.minX, y: y), r)); edge.addEllipse(in: circle(CGPoint(x: paperRect.maxX, y: y), r)) }
    ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 30, color: rgb(0x000000, 0.45))
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.addRect(paperRect); ctx.clip()
    ctx.addPath(edge); ctx.setFillColor(rgb(0xFBF6EC)); ctx.fillPath(using: .evenOdd)
    ctx.endTransparencyLayer()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    let picture = paperRect.insetBy(dx: 60, dy: 60)
    ctx.setFillColor(rgb(app.main)); ctx.fill(picture)
    drawFill(ctx, app, CGPoint(x: 0, y: -40), app.isExample ? 0.68 : 0.75, rgb(0xFBF6EC), hole: rgb(app.main))
    label(ctx, "FRIVIK", at: CGPoint(x: 0, y: picture.minY + 70), size: 56, color: rgb(0xFBF6EC), kern: 12)
    label(ctx, "0 kr", at: CGPoint(x: 0, y: picture.maxY - 80), size: 92, color: rgb(0xFBF6EC))
    ctx.restoreGState()
}

// MARK: - Rendering

let concepts: [(String, String, (CGContext, App) -> Void)] = [
    ("The bay", "Frivik means “free bay”. Every app is the same bay at its own time of day: sunrise, night, golden hour, morning, rain, dinner time, northern lights.", bay),
    ("Knit", "Nordic sweater stitches. Every app shares the zigzag bands; the motif in the middle changes.", knit),
    ("The f", "One bold lowercase f. Lift and Sleep turn part of it into their object; later apps put theirs beside it.", letterF),
    ("Blob family", "The mascot grown up: one eye, the app’s colour and its object.", blob),
    ("Runes", "Gold strokes carved around one vertical stave, like a rune stone. Budget gets ᚠ, the real rune for wealth.", runes),
    ("Paper layers", "Stacked paper cut-outs with soft shadows; the app’s symbol is the top sheet.", paper),
    ("Open door", "A painted Nordic door left ajar, light spilling out: free to walk in. Each app has its own door colour and its object in the window.", door),
    ("Three shapes", "Circle, half-circle and bar in Bauhaus red, blue and yellow, rearranged for each app.", shapes),
    ("Badge", "A round badge that says it outright: “Frivik · Lift · Free forever”. The ring text is the family; the centre is the app.", badge),
    ("Neon", "The same pink neon frame on every app; the symbol glows in the app’s own colour.", neon),
    ("Constellation", "The symbol traced as stars joined by faint lines in the app’s night sky.", constellation),
    ("Stamp", "A postage stamp worth 0 kr, because every Frivik app is free. A different stamp in the same series for each app.", stamp),
]

func iconImage(_ draw: (CGContext, App) -> Void, _ app: App, size: Int = 1024) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let s = CGFloat(size) / 1024
    ctx.translateBy(x: 0, y: CGFloat(size)); ctx.scaleBy(x: s, y: -s)
    draw(ctx, app)
    return ctx.makeImage()!
}
func write(_ image: CGImage, _ name: String) {
    let url = URL(fileURLWithPath: folder).appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil); CGImageDestinationFinalize(dest)
}

/// A comparison sheet (y up, for text) for concepts in `range` (1-based numbers).
func makeSheet(_ range: ClosedRange<Int>, title: String, file: String) {
    let tile: CGFloat = 190, gap: CGFloat = 28, labelW: CGFloat = 340, rowH: CGFloat = 250, header: CGFloat = 150
    let width = Int(labelW + CGFloat(App.allCases.count) * (tile + gap) + gap)
    let height = Int(header + CGFloat(range.count) * rowH + 10)
    let sheet = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    sheet.setFillColor(rgb(0xF6F4F1)); sheet.fill(CGRect(x: 0, y: 0, width: width, height: height))
    func text(_ string: String, x: CGFloat, top: CGFloat, width w: CGFloat, size: CGFloat, bold: Bool = false, color: UInt32 = 0x1E1B3A) {
        let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
        let attr = NSAttributedString(string: string, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font,
                                                                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): rgb(color)])
        let setter = CTFramesetterCreateWithAttributedString(attr)
        let rect = CGRect(x: x, y: CGFloat(height) - top - 400, width: w, height: 400)
        CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), CGPath(rect: rect, transform: nil), nil), sheet)
    }
    text(title, x: gap, top: 40, width: 1600, size: 44, bold: true)
    for (i, app) in App.allCases.enumerated() {
        let x = labelW + CGFloat(i) * (tile + gap)
        text(app.rawValue, x: x, top: 100, width: tile, size: 24, bold: true, color: app.isExample ? 0x8A8698 : 0x1E1B3A)
        text(app.isExample ? "example" : "existing", x: x, top: 128, width: tile, size: 15, color: 0x8A8698)
    }
    for (row, number) in range.enumerated() {
        let (name, about, draw) = concepts[number - 1]
        let top = header + CGFloat(row) * rowH
        text("\(number). \(name)", x: gap, top: top + 14, width: labelW - 2 * gap, size: 28, bold: true)
        text(about, x: gap, top: top + 58, width: labelW - 2 * gap, size: 16, color: 0x4A4660)
        for (i, app) in App.allCases.enumerated() {
            let image = iconImage(draw, app)
            write(image, "\(number)-\(name.replacingOccurrences(of: " ", with: ""))-\(app.rawValue).png")
            let rect = CGRect(x: labelW + CGFloat(i) * (tile + gap), y: CGFloat(height) - top - tile - 14, width: tile, height: tile)
            sheet.saveGState(); sheet.addPath(roundRect(rect, tile * 0.225)); sheet.clip()
            sheet.draw(image, in: rect); sheet.restoreGState()
        }
    }
    write(sheet.makeImage()!, file)
}

makeSheet(1...4, title: "Frivik icon families (1–4)", file: "Frivik-family-1.png")
makeSheet(5...8, title: "Frivik icon families (5–8)", file: "Frivik-family-2.png")
makeSheet(9...12, title: "Frivik icon families (9–12)", file: "Frivik-family-3.png")
print("done")
