import Foundation
import CoreGraphics

enum MascotPose: CaseIterable {
    case curl, breathe, cheer, medal

    /// A complete cycle ends in the same stance, also used with Reduce Motion.
    func draw(in c: CGContext, size: CGFloat, phase: CGFloat) {
        c.saveGState()
        defer { c.restoreGState() }
        c.scaleBy(x: size / 200, y: size / 200)
        c.setLineCap(.round)
        let t = phase * 2 * CGFloat.pi
        let lift = (1 - cos(t)) / 2
        let happy = self == .cheer || self == .medal
        let jump = happy ? 19 * pow(max(0, sin(t)), 2) : 0
        let breath = self == .breathe ? 9 * lift : 0
        let x: CGFloat = self == .curl ? 118 : 100

        func color(_ v: Int) -> CGColor {
            CGColor(srgbRed: CGFloat(v >> 16) / 255, green: CGFloat((v >> 8) & 255) / 255,
                    blue: CGFloat(v & 255) / 255, alpha: 1)
        }
        let ink = color(0x291238), orange = color(0xFF9235), cream = color(0xFFF6DE)
        func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ fill: CGColor) {
            c.setFillColor(fill)
            c.fillEllipse(in: CGRect(x: x-rx, y: y-ry, width: 2*rx, height: 2*ry))
        }
        func line(_ a: CGPoint, _ b: CGPoint, _ control: CGPoint, _ width: CGFloat, _ fill: CGColor) {
            c.setLineWidth(width)
            c.setStrokeColor(fill)
            c.move(to: a)
            c.addQuadCurve(to: b, control: control)
            c.strokePath()
        }
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ fill: CGColor) {
            c.setFillColor(fill)
            c.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                             cornerWidth: r, cornerHeight: r, transform: nil))
            c.fillPath()
        }
        oval(x, 183, 60 - jump, 7, ink.copy(alpha: 0.13)!)
        c.translateBy(x: x, y: -jump)
        for side: CGFloat in [-1, 1] {
            oval(side*32, 173 + side*jump*0.18, 19, 11, color(0xE94A26))
        }
        c.translateBy(x: 0, y: 170)
        c.scaleBy(x: 1 - breath/250, y: 1 + breath/170)
        c.translateBy(x: 0, y: -170)
        for s: CGFloat in [-1, 1] {
            // Blobi has two arms. The curling arm is drawn in front of the body.
            if self == .curl && s < 0 { continue }
            let hand = happy ? p(s*(80 - 6*lift), 82 - lift*23) : p(s*58, 145)
            let elbow = happy ? p(s*79, 114) : p(s*86, 126)
            line(p(s*45, 114), hand, elbow, 17, orange)
            oval(hand.x, hand.y, 10, 10, color(0xFFA242))
        }
        let body = CGMutablePath()
        body.move(to: p(0, 51))
        body.addCurve(to: p(58, 130), control1: p(39, 51), control2: p(54, 91))
        body.addCurve(to: p(0, 174), control1: p(62, 157), control2: p(30, 174))
        body.addCurve(to: p(-58, 130), control1: p(-30, 174), control2: p(-62, 157))
        body.addCurve(to: p(0, 51), control1: p(-54, 91), control2: p(-39, 51))
        c.saveGState()
        c.addPath(body)
        c.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [color(0xFFBB47), color(0xFF562C)] as CFArray, locations: nil)!
        c.drawLinearGradient(gradient, start: p(-11, 51), end: p(12, 174), options: [.drawsAfterEndLocation])
        c.restoreGState()

        // The pupil follows the dumbbell. Blink by closing the eyelids.
        let blink = max(0, 1 - abs(phase - 0.78) * 18)
        c.saveGState()
        c.translateBy(x: self == .curl ? -4 : 0, y: 108)
        c.scaleBy(x: 1, y: 1 - 0.95 * blink)
        oval(0, 0, 24, 24, color(0xFFFFFF))
        let gaze: CGFloat = self == .curl ? -8 : 0
        let eyeY = self == .curl ? 5 - 10*lift : -4
        oval(gaze, eyeY, 14, 15, ink)
        oval(gaze + 5, eyeY - 5, 4.5, 4.5, cream)
        if self == .curl {
            line(p(-24, -19), p(23, -25), p(0, -10), 6, ink)
        }
        c.restoreGState()
        if happy {
            line(p(-11, 138), p(11, 138), p(0, 154), 6, ink)
        } else {
            oval(0, 144, 6, self == .breathe ? 4 + 3*lift : 4, ink)
        }

        // Curved striped sweatband.
        c.saveGState()
        c.translateBy(x: 0, y: 75)
        c.rotate(by: -0.12 + 0.025*sin(t))
        line(p(-44, 9), p(44, 9), p(0, -12), 21, cream)
        line(p(-44, 9), p(44, 9), p(0, -12), 6, color(0xEBAA68))
        c.restoreGState()

        if self == .curl {
            let angle = 0.18 + 1.6*lift
            let wrist = p(-71 - 7*cos(angle), 135 - 42*sin(angle))
            line(p(-47, 130), wrist, p(-84, 157), 19, orange)
            c.saveGState()
            c.translateBy(x: wrist.x, y: wrist.y)
            c.rotate(by: 0.14 - 0.44*lift)
            rounded(-30,-4,60,8,4,ink)
            for s: CGFloat in [-1, 1] {
                rounded(28*s-6,-15,12,30,6,ink)
                rounded(20*s-7,-21,14,42,7,color(0x57245F))
                rounded(19*s-4,-17,8,18,4,color(0x93468E))
            }
            oval(0, 3, 10, 10, orange)
            c.restoreGState()
        }
        if !happy {
            let drop = CGMutablePath()
            let y = 67 + 14*lift
            drop.move(to: p(66, y-13))
            drop.addCurve(to: p(66,y+10), control1: p(64,y-9), control2: p(48,y+9))
            drop.addCurve(to: p(66,y-13), control1: p(84,y+9), control2: p(68,y-9))
            c.setFillColor(color(0x52CCFF))
            c.addPath(drop)
            c.fillPath()
        } else {
            for s: CGFloat in [-1, 1] {
                let a = 47*s
                let y = 44 + s*7*sin(t)
                let r = 6 + 6*lift
                line(p(a-r,y), p(a+r,y), p(a,y), 4, color(0xFFB32A))
                line(p(a,y-r), p(a,y+r), p(a,y), 4, color(0xFFB32A))
            }
            if self == .medal {
                c.translateBy(x: 0, y: 153)
                c.rotate(by: 0.18*sin(t))
                line(p(-22,0), p(22,0), p(0,42), 8, color(0x69368B))
                oval(0,20,16,16,ink)
                oval(0,20,13,13,color(0xFFCC32))
                line(p(-6,20), p(-1,25), p(-4,22), 4, ink)
                line(p(-1,25), p(6,15), p(3,19), 4, ink)
            }
        }
    }
}
