import SwiftUI

/// The bay from the Frivik app icons, drawn at any size. Every Frivik app shows the same
/// bay at its own time of day: Lift at sunrise with a weight plate as the sun, Sleep at night.
/// The same file is in both apps; keep them in step.
struct BayScene: View {
    enum Time { case sunrise, night }

    var time: Time
    /// How far the sun or moon has risen: 0 is just under the horizon, 1 is as in the app icon.
    var rise: Double = 1
    /// Extra twinkles in the sky, for a goal reached or a record.
    var sparkles = false

    var body: some View {
        Canvas { context, size in
            draw(&context, size)
        }
        .accessibilityHidden(true)
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        // Icon coordinates are 1024 across; heights scale with the view's height so wide
        // banners keep the bay's proportions, and the headlands stay at the edges.
        let s = h / 1024
        let r = min(max(rise, 0), 1)
        let horizon = 700 * s
        let mid = w / 2
        func x(_ iconX: CGFloat) -> CGFloat { mid + (iconX - 512) / 512 * max(w / 2 * 0.92, 512 * s) }

        let palette = time == .sunrise ? Palette.sunrise(r) : Palette.night
        ctx.fill(Path(CGRect(origin: .zero, size: size)),
                 with: .linearGradient(Gradient(colors: [palette.skyTop, palette.skyBottom]),
                                       startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))

        let lowY: CGFloat = time == .sunrise ? 760 : 780
        let highY: CGFloat = time == .sunrise ? 560 : 540
        let center = CGPoint(x: mid, y: (lowY + (highY - lowY) * r) * s)
        let glowRadius = 380 * s
        ctx.fill(Path(ellipseIn: CGRect(x: center.x - glowRadius, y: center.y - 40 * s - glowRadius, width: 2 * glowRadius, height: 2 * glowRadius)),
                 with: .radialGradient(Gradient(colors: [palette.glow.opacity(0.45 * (0.4 + 0.6 * r)), palette.glow.opacity(0)]),
                                       center: CGPoint(x: center.x, y: center.y - 40 * s), startRadius: 0, endRadius: glowRadius))

        switch time {
        case .sunrise:
            // A weight plate rising like the sun.
            ctx.fill(Path(ellipseIn: circle(center, 200 * s)), with: .color(hex(0xFFF1C9)))
            ctx.stroke(Path(ellipseIn: circle(center, 140 * s)), with: .color(hex(0xFF9B5A)), lineWidth: 26 * s)
            ctx.fill(Path(ellipseIn: circle(center, 44 * s)), with: .color(hex(0xFF9B5A)))
            if sparkles {
                for (p, size) in [(CGPoint(x: 230, y: 250), 30.0), (CGPoint(x: 800, y: 210), 38.0), (CGPoint(x: 690, y: 110), 20.0), (CGPoint(x: 330, y: 120), 16.0)] {
                    star(&ctx, CGPoint(x: x(p.x), y: p.y * s), size * s, hex(0xFFF6DE))
                }
            }
        case .night:
            ctx.fill(moon(center, 0.75 * s), with: .color(hex(0xFFE3A3)))
            var stars: [(CGPoint, CGFloat)] = [(CGPoint(x: 250, y: 230), 26), (CGPoint(x: 790, y: 300), 34), (CGPoint(x: 700, y: 140), 18), (CGPoint(x: 180, y: 470), 14)]
            if sparkles || w > h * 1.5 {
                stars += [(CGPoint(x: 90, y: 170), 16), (CGPoint(x: 930, y: 150), 20), (CGPoint(x: 420, y: 110), 12), (CGPoint(x: 600, y: 380), 10)]
            }
            for (p, size) in stars {
                let at = CGPoint(x: x(p.x), y: p.y * s)
                // In wide banners, keep the top middle clear for a title.
                if w > h * 1.5 && abs(at.x - mid) < w * 0.2 && p.y < 400 { continue }
                star(&ctx, at, size * s, hex(0xFFF4D6))
            }
        }

        // Water with the reflection, then the two headlands of the bay.
        ctx.fill(Path(CGRect(x: 0, y: horizon, width: w, height: h - horizon)), with: .color(palette.water))
        for (i, width) in [280.0, 200, 140, 90].enumerated() {
            let stripe = width * s * (0.35 + 0.65 * r)
            ctx.fill(Path(CGRect(x: mid - stripe / 2, y: horizon + (50 + CGFloat(i) * 55) * s, width: stripe, height: 18 * s)),
                     with: .color(palette.glow.opacity(0.55)))
        }
        var left = Path()
        left.move(to: CGPoint(x: 0, y: 520 * s))
        left.addCurve(to: CGPoint(x: 330 * s, y: 760 * s), control1: CGPoint(x: 160 * s, y: 540 * s), control2: CGPoint(x: 210 * s, y: 700 * s))
        left.addCurve(to: CGPoint(x: 0, y: 1024 * s), control1: CGPoint(x: 230 * s, y: 860 * s), control2: CGPoint(x: 120 * s, y: 980 * s))
        left.closeSubpath()
        var right = Path()
        right.move(to: CGPoint(x: w, y: 600 * s))
        right.addCurve(to: CGPoint(x: w - 324 * s, y: 820 * s), control1: CGPoint(x: w - 144 * s, y: 610 * s), control2: CGPoint(x: w - 244 * s, y: 760 * s))
        right.addCurve(to: CGPoint(x: w, y: 1024 * s), control1: CGPoint(x: w - 244 * s, y: 900 * s), control2: CGPoint(x: w - 124 * s, y: 1000 * s))
        right.closeSubpath()
        ctx.fill(left, with: .color(palette.land))
        ctx.fill(right, with: .color(palette.land))
    }

    private struct Palette {
        var skyTop: Color, skyBottom: Color, land: Color, water: Color, glow: Color

        /// Before dawn at 0, the icon's sunrise at 1.
        static func sunrise(_ t: Double) -> Palette {
            Palette(skyTop: hex(mix(0x3A1E4A, 0xFF7A45, t)), skyBottom: hex(mix(0xB8475A, 0xFFC56E, t)),
                    land: hex(mix(0x2E1430, 0x5A1E3C, t)), water: hex(mix(0x6E2A4E, 0xC2475A, t)), glow: hex(0xFFF1C9))
        }
        static let night = Palette(skyTop: hex(0x121238), skyBottom: hex(0x34306F), land: hex(0x0A0A22),
                                   water: hex(0x23205A), glow: hex(0xFFE3A3))
    }
}

/// The bay as a small rounded tile, like the app icon.
struct BayTile: View {
    var time: BayScene.Time
    var rise: Double = 1
    var sparkles = false
    var size: CGFloat

    var body: some View {
        BayScene(time: time, rise: rise, sparkles: sparkles)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
    }
}

private func hex(_ value: UInt32) -> Color {
    Color(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
}

/// Blend two colours: t = 0 gives a, t = 1 gives b.
private func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
    var out: UInt32 = 0
    for shift in [16, 8, 0] as [UInt32] {
        let x = Double((a >> shift) & 0xFF), y = Double((b >> shift) & 0xFF)
        out |= UInt32((x + (y - x) * t).rounded()) << shift
    }
    return out
}

private func circle(_ c: CGPoint, _ r: CGFloat) -> CGRect { CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r) }

private func star(_ ctx: inout GraphicsContext, _ c: CGPoint, _ r: CGFloat, _ color: Color) {
    var p = Path()
    for i in 0..<8 {
        let a = CGFloat(i) * .pi / 4 - .pi / 2, rr = i % 2 == 0 ? r : r * 0.32
        let pt = CGPoint(x: c.x + rr * cos(a), y: c.y + rr * sin(a))
        i == 0 ? p.move(to: pt) : p.addLine(to: pt)
    }
    p.closeSubpath()
    ctx.fill(p, with: .color(color))
}

/// The icon's crescent: a disc with a bite taken out of its upper right, scaled by `s` around `c`.
private func moon(_ c: CGPoint, _ s: CGFloat) -> Path {
    let disc = CGPoint(x: c.x - 20 * s, y: c.y + 10 * s), r = 230 * s
    let bite = CGPoint(x: c.x + 95 * s, y: c.y - 75 * s), rb = 200 * s
    func arc(_ center: CGPoint, _ radius: CGFloat, keep: (CGPoint) -> Bool) -> [CGPoint] {
        let n = 240
        let pts = (0..<n).map { i -> CGPoint in
            let t = CGFloat(i) / CGFloat(n) * 2 * .pi
            return CGPoint(x: center.x + radius * cos(t), y: center.y + radius * sin(t))
        }
        let k = pts.map(keep)
        guard let start = (0..<n).first(where: { k[$0] && !k[($0 + n - 1) % n] }) else { return pts }
        var out: [CGPoint] = [], i = start
        while k[i] { out.append(pts[i]); i = (i + 1) % n; if i == start { break } }
        return out
    }
    let d = { (p: CGPoint, q: CGPoint) in hypot(p.x - q.x, p.y - q.y) }
    let outer = arc(disc, r) { d($0, bite) > rb }
    var inner = arc(bite, rb) { d($0, disc) < r }
    if let last = outer.last, let first = inner.first, let end = inner.last, d(last, first) > d(last, end) { inner.reverse() }
    var p = Path()
    p.addLines(outer + inner)
    p.closeSubpath()
    return p
}
