import SwiftUI

/// The drawn scene of a world (the same drawings as the tablet), moving slowly on a 36-second loop.
/// With `moving` off it stays still on one calm frame.
struct MawjWorldScene: View {
    let world: MawjWorld
    var moving: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if moving && !reduceMotion {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                canvas(t: Self.phase(context.date))
            }
        } else {
            canvas(t: 0.3)
        }
    }

    static func phase(_ date: Date) -> Double {
        date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 36) / 36
    }

    private func canvas(t: Double) -> some View {
        Canvas(rendersAsynchronously: true) { ctx, size in
            var s = SceneDraw(ctx: ctx, size: size, t: t)
            switch world {
            case .sea: s.sea()
            case .dawn: s.dawn()
            case .dunes: s.dunes()
            case .aurora: s.aurora()
            case .reef: s.reef()
            case .galaxy: s.galaxy()
            case .sadu: s.sadu()
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

private let tau = Double.pi * 2

/// Drawing helpers. The scenes were drawn on a 1800 × 1200 board.
private struct SceneDraw {
    var ctx: GraphicsContext
    let size: CGSize
    let t: Double

    func ux(_ v: Double) -> CGFloat { size.width * v / 1800 }
    func uy(_ v: Double) -> CGFloat { size.height * v / 1200 }
    func ur(_ v: Double) -> CGFloat { max(0.6, min(size.width / 1800, size.height / 1200) * v * 1.6) }
    var full: CGRect { CGRect(origin: .zero, size: size) }

    func sky(_ stops: [(Double, UInt32)]) {
        ctx.fill(Path(full), with: .linearGradient(
            Gradient(stops: stops.map { .init(color: Color(hex: $0.1), location: $0.0) }),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }

    func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    func waveBand(baseY: CGFloat, amp: CGFloat, waves: Double, phase: Double) -> (body: Path, crest: Path) {
        var crest = Path()
        let steps = 80
        for s in 0...steps {
            let f = Double(s) / Double(steps)
            let x = size.width * f
            let y = baseY + amp * sin(f * waves * tau + phase) + amp * 0.3 * sin(f * waves * 2.2 * tau - phase * 1.6)
            if s == 0 { crest.move(to: CGPoint(x: x, y: y)) } else { crest.addLine(to: CGPoint(x: x, y: y)) }
        }
        var body = crest
        body.addLine(to: CGPoint(x: size.width, y: size.height))
        body.addLine(to: CGPoint(x: 0, y: size.height))
        body.closeSubpath()
        return (body, crest)
    }

    func stars(_ count: Int, maxY: Int, color: UInt32, seedX: Int = 397, seedY: Int = 151) {
        for i in 0..<count {
            let x = ux(Double((i * seedX) % 1800))
            let y = uy(Double((i * seedY) % maxY))
            let r = ur(1 + Double(i % 3) * 0.6)
            let base = 0.3 + Double(i % 5) * 0.12
            let speed = Double(2 + i % 5)
            let tw = 0.55 + 0.45 * sin(t * tau * speed + Double(i) * 1.7)
            ctx.fill(circle(CGPoint(x: x, y: y), r), with: .color(Color(hex: color, alpha: min(1, max(0, base * tw)))))
        }
    }

    func layers(_ list: [(Double, UInt32, Double)], ampBase: Double, ampStep: Double, wavesBase: Double, wavesStep: Double,
                crestIndex: Int, crestColor: UInt32, crestAlpha: Double, speedUp: Bool = true) {
        for (i, layer) in list.enumerated() {
            let dir: Double = i % 2 == 0 ? 1 : -1
            let speed = speedUp ? Double(1 + i) : 1
            let band = waveBand(baseY: uy(layer.0), amp: uy(ampBase - Double(i) * ampStep),
                                waves: wavesBase + Double(i) * wavesStep, phase: t * tau * dir * speed)
            ctx.fill(band.body, with: .color(Color(hex: layer.1, alpha: layer.2)))
            if i == crestIndex {
                ctx.stroke(band.crest, with: .color(Color(hex: crestColor, alpha: crestAlpha)), lineWidth: uy(2))
            }
        }
    }

    // ───────────── the worlds ─────────────

    mutating func sea() {
        sky([(0, 0x0A1724), (1, 0x05090F)])
        let moon = CGPoint(x: ux(1010), y: uy(110))
        ctx.fill(circle(moon, ur(110)), with: .color(Color(hex: 0xF1DDA6, alpha: 0.05)))
        ctx.fill(circle(moon, ur(40)), with: .color(Color(hex: 0xF1DDA6, alpha: 0.8)))
        layers([(700, 0x12263A, 0.8), (860, 0x0F2031, 0.9), (1010, 0x0B1826, 1)],
               ampBase: 28, ampStep: 4, wavesBase: 2.2, wavesStep: -0.4, crestIndex: 0, crestColor: 0xD6B36A, crestAlpha: 0.3)
    }

    mutating func dawn() {
        sky([(0, 0xF6EFE3), (0.6, 0xEFE2CD), (1, 0xE6D3B5)])
        let sun = CGPoint(x: ux(1010), y: uy(120))
        let breathe = 1 + 0.06 * sin(t * tau * 2)
        ctx.fill(circle(sun, ur(150) * breathe), with: .color(Color(hex: 0xE9B96A, alpha: 0.10)))
        ctx.fill(circle(sun, ur(50)), with: .color(Color(hex: 0xE9B96A, alpha: 0.5)))
        layers([(760, 0xC9D6DD, 0.55), (900, 0xA9BDC8, 0.45), (1040, 0x8FA6B3, 0.4)],
               ampBase: 22, ampStep: 3, wavesBase: 2.2, wavesStep: -0.4, crestIndex: 0, crestColor: 0x9A7429, crestAlpha: 0.35)
    }

    mutating func dunes() {
        sky([(0, 0x0F0B14), (0.55, 0x2A1A1C), (1, 0x3D2416)])
        stars(70, maxY: 520, color: 0xF4E3C4)
        let c = CGPoint(x: ux(1010), y: uy(115))
        let r = ur(45)
        ctx.fill(circle(c, r * 2.6), with: .color(Color(hex: 0xF2D39A, alpha: 0.06)))
        // The crescent: a disc with a second disc cut out of it.
        var crescent = ctx
        crescent.clip(to: circle(CGPoint(x: c.x + r * 0.45, y: c.y - r * 0.25), r * 0.85), options: .inverse)
        crescent.fill(circle(c, r), with: .color(Color(hex: 0xF2D39A)))
        layers([(760, 0x5A3420, 0.85), (900, 0x7A4626, 1), (1050, 0x9A5C30, 1)],
               ampBase: 55, ampStep: 10, wavesBase: 1.1, wavesStep: 0.15, crestIndex: 1, crestColor: 0xE0A060, crestAlpha: 0.35,
               speedUp: false)
    }

    mutating func aurora() {
        sky([(0, 0x03121A), (1, 0x061F26)])
        stars(40, maxY: 700, color: 0xDFFCF2, seedY: 263)
        let ribbon = Gradient(stops: [
            .init(color: Color(hex: 0x2BE3A8, alpha: 0), location: 0),
            .init(color: Color(hex: 0x2BE3A8), location: 0.4),
            .init(color: Color(hex: 0x7B6CF0), location: 0.7),
            .init(color: Color(hex: 0x7B6CF0, alpha: 0), location: 1),
        ])
        for (i, item) in [(330.0, 1.0), (520.0, 0.7)].enumerated() {
            var path = Path()
            let steps = 70
            let sway = sin(t * tau * Double(1 + i) + Double(i)) * uy(30)
            for s in 0...steps {
                let f = Double(s) / Double(steps)
                let x = size.width * f
                let yy = uy(item.0) + sway + uy(90) * sin(f * 1.6 * tau + t * tau * (i == 0 ? 1 : -1)) * (0.6 + 0.4 * f)
                if s == 0 { path.move(to: CGPoint(x: x, y: yy)) } else { path.addLine(to: CGPoint(x: x, y: yy)) }
            }
            for (w, al) in [(uy(150), 0.10), (uy(90), 0.16), (uy(40), 0.24), (uy(14), 0.30)] {
                var layer = ctx
                layer.opacity = al * item.1
                layer.stroke(path, with: .linearGradient(ribbon, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)),
                             style: StrokeStyle(lineWidth: w, lineCap: .round))
            }
        }
        var m = Path()
        let pts: [(Double, Double)] = [(-50, 930), (120, 860), (260, 940), (420, 820), (600, 920), (760, 850), (930, 940),
                                       (1120, 830), (1300, 920), (1480, 860), (1650, 940), (1850, 880)]
        m.move(to: CGPoint(x: ux(-50), y: size.height))
        pts.forEach { m.addLine(to: CGPoint(x: ux($0.0), y: uy($0.1))) }
        m.addLine(to: CGPoint(x: ux(1850), y: size.height))
        m.closeSubpath()
        ctx.fill(m, with: .color(Color(hex: 0x020B10)))
    }

    mutating func reef() {
        sky([(0, 0x0B4552), (0.5, 0x062C37), (1, 0x03161D)])
        let ray = Gradient(colors: [Color(hex: 0xBFF3FF, alpha: 0.22), Color(hex: 0xBFF3FF, alpha: 0)])
        for (i, x) in [200.0, 520, 880, 1250, 1560].enumerated() {
            let shift = sin(t * tau * Double(1 + i % 2) + Double(i)) * ux(60)
            var p = Path()
            p.move(to: CGPoint(x: ux(x), y: 0))
            p.addLine(to: CGPoint(x: ux(x + 70), y: 0))
            p.addLine(to: CGPoint(x: ux(x + 260) + shift, y: uy(900)))
            p.addLine(to: CGPoint(x: ux(x + 120) + shift, y: uy(900)))
            p.closeSubpath()
            ctx.fill(p, with: .linearGradient(ray, startPoint: .zero, endPoint: CGPoint(x: 0, y: uy(900))))
        }
        let bubbles: [(Double, Double, Double)] = [(300, 8, 0), (330, 5, 0.4), (1460, 9, 0.2), (1490, 5, 0.7),
                                                   (1000, 6, 0.5), (760, 4, 0.85), (1200, 5, 0.3), (560, 7, 0.65)]
        for (i, b) in bubbles.enumerated() {
            var f = (b.2 - t * Double(1 + i % 3)).truncatingRemainder(dividingBy: 1)
            if f < 0 { f += 1 }
            let y = uy(1150) - f * uy(1000)
            let wob = sin(f * tau * 3 + Double(i)) * ux(12)
            let a = 0.45 * min(1, f * 6) * min(1, (1 - f) * 3)
            ctx.stroke(circle(CGPoint(x: ux(b.0) + wob, y: y), ur(b.1)), with: .color(Color(hex: 0xBFF3FF, alpha: a)), lineWidth: ur(1.2))
        }
        let sw = sin(t * tau * 2) * ux(10)
        for bx in [120.0, 1500] {
            var p = Path()
            p.move(to: CGPoint(x: ux(bx), y: size.height))
            p.addQuadCurve(to: CGPoint(x: ux(bx - 20) + sw, y: uy(1020)), control: CGPoint(x: ux(bx + 20), y: uy(1080)))
            p.addQuadCurve(to: CGPoint(x: ux(bx + 50) + sw, y: uy(980)), control: CGPoint(x: ux(bx + 40), y: uy(1050)))
            p.addQuadCurve(to: CGPoint(x: ux(bx + 110) + sw, y: uy(1040)), control: CGPoint(x: ux(bx + 70), y: uy(1070)))
            p.addQuadCurve(to: CGPoint(x: ux(bx + 120), y: size.height), control: CGPoint(x: ux(bx + 80), y: uy(1120)))
            p.closeSubpath()
            ctx.fill(p, with: .color(Color(hex: 0xFF8A73, alpha: 0.35)))
        }
        var bed = Path()
        bed.move(to: CGPoint(x: 0, y: uy(1150)))
        bed.addCurve(to: CGPoint(x: ux(900), y: uy(1130)), control1: CGPoint(x: ux(300), y: uy(1120)), control2: CGPoint(x: ux(600), y: uy(1160)))
        bed.addCurve(to: CGPoint(x: size.width, y: uy(1150)), control1: CGPoint(x: ux(1200), y: uy(1110)), control2: CGPoint(x: ux(1500), y: uy(1110)))
        bed.addLine(to: CGPoint(x: size.width, y: size.height))
        bed.addLine(to: CGPoint(x: 0, y: size.height))
        bed.closeSubpath()
        ctx.fill(bed, with: .color(Color(hex: 0x02121A)))
    }

    mutating func galaxy() {
        ctx.fill(Path(full), with: .linearGradient(Gradient(colors: [Color(hex: 0x0B0820), Color(hex: 0x05040F)]),
                                                   startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        let pivot = CGPoint(x: ux(900), y: uy(560))
        var turned = ctx
        turned.translateBy(x: pivot.x, y: pivot.y)
        turned.rotate(by: .degrees(10 * sin(t * tau)))
        turned.translateBy(x: -pivot.x, y: -pivot.y)
        nebula(&turned, CGPoint(x: ux(900), y: uy(560)), ux(820), uy(300), 0xB06CFF, 0.5)
        nebula(&turned, CGPoint(x: ux(1180), y: uy(420)), ux(420), uy(220), 0xFF7AC8, 0.38)
        nebula(&turned, CGPoint(x: ux(560), y: uy(700)), ux(380), uy(180), 0xFF7AC8, 0.26)
        stars(140, maxY: 1200, color: 0xF3EAFF, seedY: 263)
        let f = (t - 0.62) / 0.07
        if (0...1).contains(f) {
            let start = CGPoint(x: ux(1500), y: uy(120))
            let head = CGPoint(x: start.x - ux(700) * f, y: start.y + uy(300) * f)
            let tail = CGPoint(x: head.x + ux(260), y: head.y - uy(110))
            let fade = sin(f * .pi)
            var line = Path()
            line.move(to: tail)
            line.addLine(to: head)
            ctx.stroke(line, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.9 * fade)]), startPoint: tail, endPoint: head),
                       style: StrokeStyle(lineWidth: ur(2), lineCap: .round))
        }
    }

    func nebula(_ g: inout GraphicsContext, _ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ color: UInt32, _ a: Double) {
        let rect = CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)
        var layer = g
        layer.translateBy(x: c.x, y: c.y)
        layer.scaleBy(x: 1, y: ry / rx)
        layer.translateBy(x: -c.x, y: -c.y)
        _ = rect
        layer.fill(circle(c, rx), with: .radialGradient(
            Gradient(stops: [.init(color: Color(hex: color, alpha: a), location: 0),
                             .init(color: Color(hex: color, alpha: a * 0.4), location: 0.5),
                             .init(color: Color(hex: color, alpha: 0), location: 1)]),
            center: c, startRadius: 0, endRadius: rx))
    }

    mutating func sadu() {
        sky([(0, 0x1C0A0D), (1, 0x2C0F13)])
        var i = 0
        var x = 80.0
        while x < 1800 {
            for y in [120.0, 420, 720] {
                let g = pow(max(0, sin(t * tau * 2 - Double(i) * 0.55)), 6)
                let c = CGPoint(x: ux(x), y: uy(y) + uy(32))
                var p = Path()
                p.move(to: CGPoint(x: c.x, y: c.y - uy(32)))
                p.addLine(to: CGPoint(x: c.x + ux(40), y: c.y))
                p.addLine(to: CGPoint(x: c.x, y: c.y + uy(32)))
                p.addLine(to: CGPoint(x: c.x - ux(40), y: c.y))
                p.closeSubpath()
                ctx.fill(p, with: .color(Color(hex: 0xE3B04B, alpha: 0.05 + 0.22 * g)))
                i += 1
            }
            x += 220
        }
        let top = uy(1020)
        let triH = uy(60)
        let tile = ux(60)
        let shift = (t * 6).truncatingRemainder(dividingBy: 1) * tile
        ctx.fill(Path(CGRect(x: 0, y: top, width: size.width, height: triH)), with: .color(Color(hex: 0x7A1A22)))
        var tx = -tile + shift
        while tx < size.width + tile {
            var big = Path()
            big.move(to: CGPoint(x: tx, y: top + triH))
            big.addLine(to: CGPoint(x: tx + tile / 2, y: top + triH * 0.3))
            big.addLine(to: CGPoint(x: tx + tile, y: top + triH))
            big.closeSubpath()
            ctx.fill(big, with: .color(Color(hex: 0x1A0B0C)))
            var small = Path()
            small.move(to: CGPoint(x: tx + tile / 4, y: top + triH))
            small.addLine(to: CGPoint(x: tx + tile / 2, y: top + triH * 0.65))
            small.addLine(to: CGPoint(x: tx + tile * 3 / 4, y: top + triH))
            small.closeSubpath()
            ctx.fill(small, with: .color(Color(hex: 0xE3B04B)))
            tx += tile
        }
        let dTop = top + triH
        let dH = uy(40)
        let dTile = ux(48)
        ctx.fill(Path(CGRect(x: 0, y: dTop, width: size.width, height: dH)), with: .color(Color(hex: 0xF1E6D0)))
        var dx = -dTile - (shift * 0.8).truncatingRemainder(dividingBy: dTile)
        while dx < size.width + dTile {
            let cx = dx + dTile / 2
            let cy = dTop + dH / 2
            var outer = Path()
            outer.move(to: CGPoint(x: cx, y: dTop + dH * 0.1))
            outer.addLine(to: CGPoint(x: cx + dTile * 0.42, y: cy))
            outer.addLine(to: CGPoint(x: cx, y: dTop + dH * 0.9))
            outer.addLine(to: CGPoint(x: cx - dTile * 0.42, y: cy))
            outer.closeSubpath()
            ctx.fill(outer, with: .color(Color(hex: 0x1A0B0C)))
            var inner = Path()
            inner.move(to: CGPoint(x: cx, y: dTop + dH * 0.32))
            inner.addLine(to: CGPoint(x: cx + dTile * 0.2, y: cy))
            inner.addLine(to: CGPoint(x: cx, y: dTop + dH * 0.68))
            inner.addLine(to: CGPoint(x: cx - dTile * 0.2, y: cy))
            inner.closeSubpath()
            ctx.fill(inner, with: .color(Color(hex: 0xB8282F)))
            dx += dTile
        }
        let foot = dTop + dH
        ctx.fill(Path(CGRect(x: 0, y: foot, width: size.width, height: max(0, size.height - foot))), with: .color(Color(hex: 0x7A1A22)))
        ctx.fill(Path(CGRect(x: 0, y: foot + uy(4), width: size.width, height: uy(6))), with: .color(Color(hex: 0xE3B04B)))
        ctx.fill(Path(CGRect(x: 0, y: top, width: size.width, height: size.height - top)), with: .color(Color(hex: 0x1C0A0D, alpha: 0.25)))
    }
}
