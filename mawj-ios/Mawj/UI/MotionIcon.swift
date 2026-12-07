import SwiftUI

/*
 * Gentleface animated icons (https://gentleface.com/animated-icons, MIT licence, © andaja) — the same
 * SVG files as the Android apps (files/motion). Each is a 16×16 SVG whose motion is SMIL animation;
 * SwiftUI cannot play SMIL, so this reads the SVG once and draws it at any moment of its timeline:
 * <animate>, <animateTransform>, <animateMotion> and clip paths. Rest pose is time 0; a play runs the
 * icon's [start, end] window once and returns to rest.
 */

enum MawjMotion {
    /// Play window start, end, and full length (seconds).
    static let frames: [String: (Double, Double, Double)] = [
        "home-write": (0.25, 2.25, 2.9), "clapperboard-clap": (0.3, 1.6, 2.4), "tv-channel": (0.25, 3.2, 3.6),
        "sparkles-spark": (0.3, 1.95, 2.8), "bookmarks-cycle": (0.2, 2.1, 3), "search-scan": (0.25, 2.6, 3),
        "book-open-turn": (0.25, 2.3, 3.2), "radio-tower-broadcast": (0.25, 2.3, 3.2), "film-advance": (0.25, 1.6, 2.6),
        "clock-spin": (0.25, 3.35, 3.6), "calendar-flip": (0.25, 2.2, 3), "popcorn-pop": (0.2, 2.2, 2.8),
        "monitor-share-flick": (0.25, 1.65, 2.6), "podium-rise": (0.3, 2.4, 3.2), "replay-rewind": (0.25, 2.4, 3),
        "monitor-play-video": (0.25, 3, 3.2), "dice-tumble": (0.2, 2.85, 3.2), "ship-wheel-spin": (0.25, 2.7, 3.2),
        "remote-control-fire": (0.25, 2.75, 3.2), "baby-rock": (0.25, 2, 2.6), "eye-hide": (0.25, 1.96, 4.2),
        "user-switch-swap": (0.25, 1.55, 2.6), "champagne-glasses-clink": (0.2, 2.3, 3), "brush-paint": (0.25, 2.7, 3.2),
        "puzzle-plug": (0.2, 2.75, 3), "play-circle-start": (0.3, 2, 2.8), "link-connect": (0.25, 1.8, 2.6),
        "bell-ring": (0.2, 1.5, 2.6), "sync-chase": (0.25, 2, 3), "sliders-move": (0.3, 2.4, 3),
        "download-absorb": (0.2, 2, 2.8), "info-drop": (0.2, 2.2, 3),
    ]

    @MainActor private static var cache: [String: MotionSvg] = [:]

    @MainActor static func load(_ name: String) -> MotionSvg? {
        if let hit = cache[name] { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg", subdirectory: "motion")
                ?? Bundle.main.url(forResource: name, withExtension: "svg"),
              let text = try? String(contentsOf: url, encoding: .utf8),
              let root = SvgNode.parse(text) else { return nil }
        let svg = MotionSvg(root: root)
        cache[name] = svg
        return svg
    }
}

/// An animated icon. It rests still and plays once each time `playKey` changes (not on first show
/// unless `playOnAppear`), or loops while `loop` is on. With «أيقونات متحركة» off it stays at rest.
struct MotionIcon: View {
    let name: String
    var tint: Color = .primary
    var size: CGFloat = 24
    var playKey: AnyHashable? = nil
    var playOnAppear: Bool = false
    var loop: Bool = false
    var active: Bool = true
    var delay: Double = 0
    var label: String? = nil

    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date? = nil
    @State private var window: (Double, Double) = (0, 0)
    @State private var shown = false

    var body: some View {
        let svg = MawjMotion.load(name)
        Group {
            if let svg {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: start == nil && !loop)) { ctx in
                    Canvas { g, sz in
                        let k = min(sz.width, sz.height) / 16
                        g.translateBy(x: (sz.width - 16 * k) / 2, y: (sz.height - 16 * k) / 2)
                        g.scaleBy(x: k, y: k)
                        svg.draw(in: g, t: time(at: ctx.date, svg: svg), tint: tint)
                    }
                }
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(label ?? "")
        .accessibilityHidden(label == nil)
        .onChange(of: playKey) { _, _ in play(svg) }
        .onAppear {
            if !shown {
                shown = true
                if playOnAppear { play(svg) }
            }
        }
    }

    private var moving: Bool { store.feature(.animatedIcons) && !reduceMotion }

    private func play(_ svg: MotionSvg?) {
        guard moving, active, let svg else { return }
        let f = MawjMotion.frames[name] ?? (0, svg.duration, svg.duration)
        window = (f.0, f.1)
        start = Date().addingTimeInterval(delay)
        let length = f.1 - f.0 + delay
        DispatchQueue.main.asyncAfter(deadline: .now() + length + 0.05) {
            if let s = start, Date().timeIntervalSince(s) >= window.1 - window.0 { start = nil }
        }
    }

    private func time(at date: Date, svg: MotionSvg) -> Double {
        if loop && moving {
            let full = MawjMotion.frames[name]?.2 ?? svg.duration
            return date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: full)
        }
        guard let start else { return 0 }
        let e = date.timeIntervalSince(start)
        if e < 0 { return 0 }
        let t = window.0 + e
        return t >= window.1 ? 0 : t
    }
}

// MARK: - SVG tree

final class SvgNode {
    let name: String
    let attrs: [String: String]
    var children: [SvgNode] = []
    lazy var anims: [SvgAnim] = children.filter { $0.name.hasPrefix("animate") }.map(SvgAnim.init)
    lazy var shapes: [SvgNode] = children.filter { !$0.name.hasPrefix("animate") }

    init(name: String, attrs: [String: String]) {
        self.name = name
        self.attrs = attrs
    }

    private static let attrRegex = try! NSRegularExpression(pattern: "([a-zA-Z:-]+)=\"([^\"]*)\"")

    static func parse(_ text: String) -> SvgNode? {
        let root = SvgNode(name: "#root", attrs: [:])
        var stack = [root]
        let s = text as NSString
        var i = 0
        while i < s.length {
            let lt = s.range(of: "<", options: [], range: NSRange(location: i, length: s.length - i))
            if lt.location == NSNotFound { break }
            let gtR = s.range(of: ">", options: [], range: NSRange(location: lt.location, length: s.length - lt.location))
            if gtR.location == NSNotFound { break }
            let body = s.substring(with: NSRange(location: lt.location + 1, length: gtR.location - lt.location - 1))
            i = gtR.location + 1
            if body.hasPrefix("/") { if stack.count > 1 { stack.removeLast() }; continue }
            if body.hasPrefix("!") || body.hasPrefix("?") { continue }
            let selfClose = body.hasSuffix("/")
            let b = selfClose ? String(body.dropLast()) : body
            let name = String(b.trimmingCharacters(in: .whitespaces).prefix { !$0.isWhitespace })
            var attrs: [String: String] = [:]
            let ns = b as NSString
            for m in attrRegex.matches(in: b, range: NSRange(location: 0, length: ns.length)) {
                attrs[ns.substring(with: m.range(at: 1))] = ns.substring(with: m.range(at: 2))
            }
            let node = SvgNode(name: name, attrs: attrs)
            stack.last!.children.append(node)
            if !selfClose { stack.append(node) }
        }
        return root.children.first { $0.name == "svg" }
    }
}

// MARK: - numbers

private let numRegex = try! NSRegularExpression(pattern: "-?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?")

func svgNumbers(_ s: String?) -> [Double] {
    guard let s else { return [] }
    let ns = s as NSString
    return numRegex.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { Double(ns.substring(with: $0.range)) ?? 0 }
}

/// A value string split into its numbers and the text around them, so two can be blended.
struct NumTemplate {
    let raw: String
    let parts: [String]
    let nums: [Double]

    init(_ raw: String) {
        self.raw = raw
        let ns = raw as NSString
        var p: [String] = []
        var n: [Double] = []
        var last = 0
        for m in numRegex.matches(in: raw, range: NSRange(location: 0, length: ns.length)) {
            p.append(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
            n.append(Double(ns.substring(with: m.range)) ?? 0)
            last = m.range.location + m.range.length
        }
        p.append(ns.substring(from: last))
        parts = p
        nums = n
    }

    func blend(_ other: NumTemplate, _ f: Double) -> String {
        guard other.nums.count == nums.count else { return f < 1 ? raw : other.raw }
        var out = ""
        for i in nums.indices {
            out += parts[i]
            if i > 0, let c = out.last, c.isNumber { out += " " }
            out += fmt(nums[i] + (other.nums[i] - nums[i]) * f)
        }
        out += parts[nums.count]
        return out
    }
}

private func fmt(_ v: Double) -> String {
    if abs(v) < 0.0005 { return "0" }
    return String(format: "%.3f", v)
}

private func seconds(_ s: String?) -> Double {
    guard let s else { return 1 }
    if s.hasSuffix("ms") { return (Double(s.dropLast(2)) ?? 1000) / 1000 }
    if s.hasSuffix("s") { return Double(s.dropLast()) ?? 1 }
    return Double(s) ?? 1
}

/// CSS cubic-bezier easing (x → y), solved by bisection.
struct CubicEase {
    let x1, y1, x2, y2: Double

    func callAsFunction(_ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        var lo = 0.0, hi = 1.0, t = x
        for _ in 0..<24 {
            let cx = bez(t, x1, x2)
            if abs(cx - x) < 1e-5 { break }
            if cx < x { lo = t } else { hi = t }
            t = (lo + hi) / 2
        }
        return bez(t, y1, y2)
    }

    private func bez(_ t: Double, _ a: Double, _ b: Double) -> Double {
        let u = 1 - t
        return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t
    }
}

// MARK: - animation

final class SvgAnim {
    let kind: String
    let attribute: String
    let type: String
    let dur: Double
    let discrete: Bool
    let values: [NumTemplate]
    let keyPoints: [Double]?
    let keyTimes: [Double]
    let splines: [CubicEase]?
    let motionPath: SvgPath?
    let rotateAuto: Bool

    init(_ node: SvgNode) {
        kind = node.name
        attribute = node.attrs["attributeName"] ?? (kind == "animateMotion" ? "motion" : "")
        type = node.attrs["type"] ?? "translate"
        dur = max(0.001, seconds(node.attrs["dur"]))
        discrete = node.attrs["calcMode"] == "discrete" || attribute == "visibility"
        let rawValues = node.attrs["values"] ?? [node.attrs["from"], node.attrs["to"]].compactMap { $0 }.joined(separator: ";")
        values = rawValues.split(separator: ";", omittingEmptySubsequences: false).map { NumTemplate($0.trimmingCharacters(in: .whitespaces)) }
        keyPoints = node.attrs["keyPoints"].map { $0.split(separator: ";").map { Double($0.trimmingCharacters(in: .whitespaces)) ?? 0 } }
        let count = keyPoints?.count ?? values.count
        if let kt = node.attrs["keyTimes"] {
            keyTimes = kt.split(separator: ";").map { Double($0.trimmingCharacters(in: .whitespaces)) ?? 0 }
        } else {
            keyTimes = (0..<max(count, 1)).map { count <= 1 ? 0 : Double($0) / Double(count - 1) }
        }
        if node.attrs["calcMode"] == "spline", let ks = node.attrs["keySplines"] {
            splines = ks.split(separator: ";").map {
                let v = svgNumbers(String($0))
                return v.count == 4 ? CubicEase(x1: v[0], y1: v[1], x2: v[2], y2: v[3]) : CubicEase(x1: 0, y1: 0, x2: 1, y2: 1)
            }
        } else {
            splines = nil
        }
        motionPath = node.attrs["path"].map { SvgPath($0) }
        rotateAuto = node.attrs["rotate"] == "auto"
    }

    func at(_ t: Double) -> (Int, Double) {
        let p = ((t.truncatingRemainder(dividingBy: dur)) + dur).truncatingRemainder(dividingBy: dur) / dur
        let n = keyTimes.count
        if n <= 1 { return (0, 0) }
        if discrete {
            var d = 0
            while d < n - 1 && p >= keyTimes[d + 1] { d += 1 }
            return (d, 0)
        }
        var seg = 0
        while seg < n - 2 && p >= keyTimes[seg + 1] { seg += 1 }
        let span = keyTimes[seg + 1] - keyTimes[seg]
        let raw = span <= 0 ? 1 : min(1, max(0, (p - keyTimes[seg]) / span))
        if let sp = splines, seg < sp.count { return (seg, sp[seg](raw)) }
        return (seg, raw)
    }

    func stringAt(_ t: Double) -> String {
        let (seg, f) = at(t)
        if discrete || seg + 1 >= values.count { return values[min(seg, values.count - 1)].raw }
        return values[seg].blend(values[seg + 1], f)
    }

    func numbersAt(_ t: Double) -> [Double] {
        let (seg, f) = at(t)
        let a = values[min(seg, values.count - 1)].nums
        if discrete || seg + 1 >= values.count { return a }
        let b = values[seg + 1].nums
        if a.count != b.count { return f < 1 ? a : b }
        return a.indices.map { a[$0] + (b[$0] - a[$0]) * f }
    }

    func keyPointAt(_ t: Double) -> Double {
        guard let kp = keyPoints, !kp.isEmpty else { return 0 }
        let (seg, f) = at(t)
        if discrete || seg + 1 >= kp.count { return kp[min(seg, kp.count - 1)] }
        return kp[seg] + (kp[seg + 1] - kp[seg]) * f
    }
}

// MARK: - drawing

private struct SvgStyle {
    var fill: String
    var stroke: String
    var strokeWidth: Double
    var visible: Bool
}

final class MotionSvg {
    private let root: SvgNode
    private var ids: [String: SvgNode] = [:]
    let duration: Double
    private var pathCache: [String: SvgPath] = [:]

    init(root: SvgNode) {
        self.root = root
        var map: [String: SvgNode] = [:]
        func walk(_ n: SvgNode) { if let id = n.attrs["id"] { map[id] = n }; n.children.forEach(walk) }
        walk(root)
        ids = map
        var d = 0.0
        func durs(_ n: SvgNode) { n.anims.forEach { d = max(d, $0.dur) }; n.shapes.forEach(durs) }
        durs(root)
        duration = d > 0 ? d : 1
    }

    private func path(_ d: String) -> SvgPath {
        if let p = pathCache[d] { return p }
        let p = SvgPath(d)
        if pathCache.count < 64 { pathCache[d] = p }
        return p
    }

    private func attr(_ n: SvgNode, _ key: String, _ t: Double) -> String? {
        n.anims.last { $0.kind == "animate" && $0.attribute == key }?.stringAt(t) ?? n.attrs[key]
    }

    private func num(_ n: SvgNode, _ key: String, _ t: Double, _ def: Double = 0) -> Double {
        attr(n, key, t).flatMap { svgNumbers($0).first } ?? def
    }

    func draw(in g: GraphicsContext, t: Double, tint: Color) {
        let base = SvgStyle(fill: root.attrs["fill"] ?? "black", stroke: root.attrs["stroke"] ?? "none",
                            strokeWidth: Double(root.attrs["stroke-width"] ?? "") ?? 1, visible: true)
        for s in root.shapes { drawNode(g, s, t, tint, base) }
    }

    private func style(_ n: SvgNode, _ t: Double, _ parent: SvgStyle) -> SvgStyle {
        var s = parent
        if let f = n.attrs["fill"] { s.fill = f }
        if let st = n.attrs["stroke"] { s.stroke = st }
        if let w = n.attrs["stroke-width"], let v = Double(w) { s.strokeWidth = v }
        switch attr(n, "visibility", t) {
        case "hidden", "collapse": s.visible = false
        case "visible": s.visible = true
        default: break
        }
        return s
    }

    private func transformed(_ g: GraphicsContext, _ n: SvgNode, _ t: Double) -> GraphicsContext {
        var g = g
        var ops: [(String, [Double])] = []
        if let motion = n.anims.last(where: { $0.kind == "animateMotion" }), let mp = motion.motionPath {
            let dist = min(1, max(0, motion.keyPointAt(t))) * mp.length
            let (pos, angle) = mp.point(at: dist)
            ops.append(("translate", [Double(pos.x), Double(pos.y)]))
            if motion.rotateAuto { ops.append(("rotate", [angle * 180 / .pi])) }
        }
        if let animated = n.anims.last(where: { $0.kind == "animateTransform" }) {
            ops.append((animated.type, animated.numbersAt(t)))
        } else if let tr = n.attrs["transform"] {
            let re = try! NSRegularExpression(pattern: "(translate|rotate|scale)\\(([^)]*)\\)")
            let ns = tr as NSString
            for m in re.matches(in: tr, range: NSRange(location: 0, length: ns.length)) {
                ops.append((ns.substring(with: m.range(at: 1)), svgNumbers(ns.substring(with: m.range(at: 2)))))
            }
        }
        for (kind, v) in ops {
            func at(_ i: Int, _ d: Double) -> Double { i < v.count ? v[i] : d }
            switch kind {
            case "translate": g.translateBy(x: at(0, 0), y: at(1, 0))
            case "rotate":
                let cx = at(1, 0), cy = at(2, 0)
                g.translateBy(x: cx, y: cy)
                g.rotate(by: .degrees(at(0, 0)))
                g.translateBy(x: -cx, y: -cy)
            case "scale":
                let sx = at(0, 1)
                g.scaleBy(x: sx, y: at(1, sx))
            default: break
            }
        }
        return g
    }

    private func refId(_ v: String?) -> String? {
        guard let v, let r = v.range(of: "url(#") else { return nil }
        let rest = v[r.upperBound...]
        return rest.firstIndex(of: ")").map { String(rest[..<$0]) }
    }

    private func drawNode(_ g: GraphicsContext, _ n: SvgNode, _ t: Double, _ tint: Color, _ parent: SvgStyle) {
        switch n.name {
        case "defs", "clipPath", "mask", "title", "desc": return
        default: break
        }
        let st = style(n, t, parent)
        var g = transformed(g, n, t)
        if let id = refId(n.attrs["clip-path"]), let clip = ids[id] {
            g.clip(to: clipShape(clip, t))
        }
        if n.name == "g" || n.name == "svg" {
            for s in n.shapes { drawNode(g, s, t, tint, st) }
            return
        }
        guard st.visible, let p = shapePath(n, t) else { return }
        let evenOdd = n.attrs["fill-rule"] == "evenodd"
        if st.fill != "none" {
            g.fill(p, with: .color(tint), style: FillStyle(eoFill: evenOdd))
        }
        if st.stroke != "none" && st.strokeWidth > 0, let stroke = strokeStyle(n, t, st, p) {
            g.stroke(p, with: .color(tint), style: stroke)
        }
    }

    private func strokeStyle(_ n: SvgNode, _ t: Double, _ st: SvgStyle, _ p: Path) -> StrokeStyle? {
        var style = StrokeStyle(lineWidth: st.strokeWidth, lineCap: .round, lineJoin: .round)
        if let dashRaw = attr(n, "stroke-dasharray", t), dashRaw != "none" {
            var dash = svgNumbers(dashRaw)
            if dash.count % 2 == 1 { dash += dash }
            var offset = num(n, "stroke-dashoffset", t)
            if let pl = Double(n.attrs["pathLength"] ?? ""), pl > 0 {
                let k = SvgPath.length(of: p) / pl
                dash = dash.map { $0 * k }
                offset *= k
            }
            if dash.isEmpty || stride(from: 0, to: dash.count, by: 2).allSatisfy({ dash[$0] <= 0.0005 }) { return nil }
            style.dash = dash.map { CGFloat(max(0.0005, $0)) }
            style.dashPhase = offset
        }
        return style
    }

    private func shapePath(_ n: SvgNode, _ t: Double) -> Path? {
        switch n.name {
        case "path":
            return attr(n, "d", t).map { path($0).path }
        case "circle":
            let r = num(n, "r", t), cx = num(n, "cx", t), cy = num(n, "cy", t)
            return r <= 0 ? nil : Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        case "ellipse":
            let rx = num(n, "rx", t), ry = num(n, "ry", t), cx = num(n, "cx", t), cy = num(n, "cy", t)
            return (rx <= 0 || ry <= 0) ? nil : Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
        case "rect":
            let x = num(n, "x", t), y = num(n, "y", t), w = num(n, "width", t), h = num(n, "height", t)
            var rx = attr(n, "rx", t).flatMap { svgNumbers($0).first }
            var ry = attr(n, "ry", t).flatMap { svgNumbers($0).first }
            if rx == nil { rx = ry }
            if ry == nil { ry = rx }
            guard w > 0, h > 0 else { return nil }
            return Path(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                        cornerSize: CGSize(width: rx ?? 0, height: ry ?? 0))
        default:
            return nil
        }
    }

    private func clipShape(_ clip: SvgNode, _ t: Double) -> Path {
        var out = Path()
        func add(_ n: SvgNode) {
            if n.name == "g" { n.shapes.forEach(add); return }
            guard var p = shapePath(n, t) else { return }
            if let tr = n.attrs["transform"], let r = tr.range(of: "translate(") {
                let inside = tr[r.upperBound...].prefix { $0 != ")" }
                let v = svgNumbers(String(inside))
                if let x = v.first { p = p.offsetBy(dx: x, dy: v.count > 1 ? v[1] : 0) }
            }
            out.addPath(p)
        }
        clip.shapes.forEach(add)
        return out
    }
}

// MARK: - SVG path data

/// An SVG path ("d") as a SwiftUI Path, plus a flattened copy for lengths and points along it.
struct SvgPath {
    let path: Path
    private let points: [CGPoint]
    private let cumulative: [Double]
    var length: Double { cumulative.last ?? 0 }

    init(_ d: String) {
        path = SvgPath.parse(d)
        var pts: [CGPoint] = []
        SvgPath.flatten(path) { pts.append($0) }
        points = pts
        var c: [Double] = [0]
        if pts.count > 1 {
            for i in 1..<pts.count {
                let dx = Double(pts[i].x - pts[i - 1].x), dy = Double(pts[i].y - pts[i - 1].y)
                c.append(c[i - 1] + (dx * dx + dy * dy).squareRoot())
            }
        }
        cumulative = c
    }

    /// Point and tangent angle (radians) at a distance along the path.
    func point(at dist: Double) -> (CGPoint, Double) {
        guard points.count > 1 else { return (points.first ?? .zero, 0) }
        var i = 1
        while i < cumulative.count - 1 && cumulative[i] < dist { i += 1 }
        let a = points[i - 1], b = points[i]
        let seg = cumulative[i] - cumulative[i - 1]
        let f = seg <= 0 ? 0 : (dist - cumulative[i - 1]) / seg
        let ax = Double(a.x), ay = Double(a.y), bx = Double(b.x), by = Double(b.y)
        return (CGPoint(x: ax + (bx - ax) * f, y: ay + (by - ay) * f), atan2(by - ay, bx - ax))
    }

    static func length(of p: Path) -> Double {
        var last: CGPoint? = nil
        var total = 0.0
        flatten(p) { pt in
            if let l = last {
                let dx = Double(pt.x - l.x), dy = Double(pt.y - l.y)
                total += (dx * dx + dy * dy).squareRoot()
            }
            last = pt
        }
        return total
    }

    private static func flatten(_ p: Path, _ emit: (CGPoint) -> Void) {
        var current = CGPoint.zero
        var start = CGPoint.zero
        let steps = 16
        p.forEach { el in
            switch el {
            case .move(let to):
                current = to; start = to; emit(to)
            case .line(let to):
                current = to; emit(to)
            case .quadCurve(let to, let c):
                let (x0, y0) = (Double(current.x), Double(current.y))
                let (cx, cy) = (Double(c.x), Double(c.y))
                let (x1, y1) = (Double(to.x), Double(to.y))
                for s in 1...steps {
                    let t = Double(s) / Double(steps)
                    let u = 1 - t
                    let a = u * u, b = 2 * u * t, d = t * t
                    emit(CGPoint(x: a * x0 + b * cx + d * x1, y: a * y0 + b * cy + d * y1))
                }
                current = to
            case .curve(let to, let c1, let c2):
                let (x0, y0) = (Double(current.x), Double(current.y))
                let (ax, ay) = (Double(c1.x), Double(c1.y))
                let (bx, by) = (Double(c2.x), Double(c2.y))
                let (x1, y1) = (Double(to.x), Double(to.y))
                for s in 1...steps {
                    let t = Double(s) / Double(steps)
                    let u = 1 - t
                    let k0 = u * u * u, k1 = 3 * u * u * t, k2 = 3 * u * t * t, k3 = t * t * t
                    let x = k0 * x0 + k1 * ax + k2 * bx + k3 * x1
                    let y = k0 * y0 + k1 * ay + k2 * by + k3 * y1
                    emit(CGPoint(x: x, y: y))
                }
                current = to
            case .closeSubpath:
                emit(start); current = start
            }
        }
    }

    // A small tokenizer: commands and numbers (with arc flags that may run together).
    private static func parse(_ d: String) -> Path {
        var path = Path()
        let chars = Array(d.unicodeScalars)
        var i = 0
        var cmd: Character = "M"
        var cur = CGPoint.zero, start = CGPoint.zero
        var lastCtrl: CGPoint? = nil
        var lastCmd: Character = "M"

        func skipSep() {
            while i < chars.count, chars[i] == " " || chars[i] == "," || chars[i] == "\n" || chars[i] == "\t" || chars[i] == "\r" { i += 1 }
        }
        func hasNumber() -> Bool {
            skipSep()
            guard i < chars.count else { return false }
            let c = chars[i]
            return c == "-" || c == "+" || c == "." || CharacterSet.decimalDigits.contains(c)
        }
        func number() -> Double {
            skipSep()
            var s = ""
            var seenDot = false, seenExp = false
            if i < chars.count, chars[i] == "-" || chars[i] == "+" { s.unicodeScalars.append(chars[i]); i += 1 }
            while i < chars.count {
                let c = chars[i]
                if CharacterSet.decimalDigits.contains(c) { s.unicodeScalars.append(c); i += 1 }
                else if c == "." && !seenDot && !seenExp { seenDot = true; s.unicodeScalars.append(c); i += 1 }
                else if (c == "e" || c == "E") && !seenExp {
                    seenExp = true; s.unicodeScalars.append(c); i += 1
                    if i < chars.count, chars[i] == "-" || chars[i] == "+" { s.unicodeScalars.append(chars[i]); i += 1 }
                } else { break }
            }
            return Double(s) ?? 0
        }
        func flag() -> Bool {
            skipSep()
            guard i < chars.count else { return false }
            let c = chars[i]; i += 1
            return c == "1"
        }

        while i < chars.count {
            skipSep()
            guard i < chars.count else { break }
            let c = chars[i]
            if CharacterSet.letters.contains(c) {
                cmd = Character(c); i += 1
            } else if !hasNumber() {
                i += 1; continue
            }
            let rel = cmd.isLowercase
            let base = rel ? cur : .zero
            switch cmd.uppercased() {
            case "M":
                let p = CGPoint(x: base.x + number(), y: base.y + number())
                path.move(to: p); cur = p; start = p
                cmd = rel ? "l" : "L"
                lastCtrl = nil
                while hasNumber() {
                    let b = rel ? cur : .zero
                    let q = CGPoint(x: b.x + number(), y: b.y + number())
                    path.addLine(to: q); cur = q
                }
            case "L":
                repeat {
                    let b = rel ? cur : .zero
                    let p = CGPoint(x: b.x + number(), y: b.y + number())
                    path.addLine(to: p); cur = p
                } while hasNumber()
                lastCtrl = nil
            case "H":
                repeat { let x = (rel ? cur.x : 0) + number(); cur = CGPoint(x: x, y: cur.y); path.addLine(to: cur) } while hasNumber()
                lastCtrl = nil
            case "V":
                repeat { let y = (rel ? cur.y : 0) + number(); cur = CGPoint(x: cur.x, y: y); path.addLine(to: cur) } while hasNumber()
                lastCtrl = nil
            case "C":
                repeat {
                    let b = rel ? cur : .zero
                    let c1 = CGPoint(x: b.x + number(), y: b.y + number())
                    let c2 = CGPoint(x: b.x + number(), y: b.y + number())
                    let p = CGPoint(x: b.x + number(), y: b.y + number())
                    path.addCurve(to: p, control1: c1, control2: c2); cur = p; lastCtrl = c2
                } while hasNumber()
            case "S":
                repeat {
                    let b = rel ? cur : .zero
                    let c1 = (["C", "S"].contains(lastCmd.uppercased()) && lastCtrl != nil)
                        ? CGPoint(x: 2 * cur.x - lastCtrl!.x, y: 2 * cur.y - lastCtrl!.y) : cur
                    let c2 = CGPoint(x: b.x + number(), y: b.y + number())
                    let p = CGPoint(x: b.x + number(), y: b.y + number())
                    path.addCurve(to: p, control1: c1, control2: c2); cur = p; lastCtrl = c2
                    lastCmd = "S"
                } while hasNumber()
            case "Q":
                repeat {
                    let b = rel ? cur : .zero
                    let c1 = CGPoint(x: b.x + number(), y: b.y + number())
                    let p = CGPoint(x: b.x + number(), y: b.y + number())
                    path.addQuadCurve(to: p, control: c1); cur = p; lastCtrl = c1
                } while hasNumber()
            case "T":
                repeat {
                    let b = rel ? cur : .zero
                    let c1 = (["Q", "T"].contains(lastCmd.uppercased()) && lastCtrl != nil)
                        ? CGPoint(x: 2 * cur.x - lastCtrl!.x, y: 2 * cur.y - lastCtrl!.y) : cur
                    let p = CGPoint(x: b.x + number(), y: b.y + number())
                    path.addQuadCurve(to: p, control: c1); cur = p; lastCtrl = c1
                    lastCmd = "T"
                } while hasNumber()
            case "A":
                repeat {
                    let rx = abs(number()), ry = abs(number()), rot = number()
                    let large = flag(), sweep = flag()
                    let b = rel ? cur : .zero
                    let p = CGPoint(x: b.x + number(), y: b.y + number())
                    SvgPath.arc(&path, from: cur, to: p, rx: rx, ry: ry, rotation: rot, large: large, sweep: sweep)
                    cur = p
                } while hasNumber()
                lastCtrl = nil
            case "Z":
                path.closeSubpath(); cur = start; lastCtrl = nil
            default:
                i += 1
            }
            if cmd.uppercased() != "S" && cmd.uppercased() != "T" { lastCmd = cmd }
        }
        return path
    }

    /// SVG elliptical arc → cubic Béziers (endpoint to centre parameterisation, SVG spec F.6).
    private static func arc(_ path: inout Path, from p0: CGPoint, to p1: CGPoint, rx rxIn: Double, ry ryIn: Double,
                            rotation: Double, large: Bool, sweep: Bool) {
        if p0 == p1 { return }
        var rx = rxIn, ry = ryIn
        if rx == 0 || ry == 0 { path.addLine(to: p1); return }
        let phi = rotation * .pi / 180
        let cosP = cos(phi), sinP = sin(phi)
        let p0x = Double(p0.x), p0y = Double(p0.y), p1x = Double(p1.x), p1y = Double(p1.y)
        let dx = (p0x - p1x) / 2, dy = (p0y - p1y) / 2
        let x1p = cosP * dx + sinP * dy
        let y1p = -sinP * dx + cosP * dy
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 { let s = sqrt(lambda); rx *= s; ry *= s }
        let num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
        let den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        var coef = den == 0 ? 0 : sqrt(max(0, num / den))
        if large == sweep { coef = -coef }
        let cxp = coef * rx * y1p / ry
        let cyp = -coef * ry * x1p / rx
        let cx = cosP * cxp - sinP * cyp + (p0x + p1x) / 2
        let cy = sinP * cxp + cosP * cyp + (p0y + p1y) / 2
        func angle(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            let a = atan2(ux * vy - uy * vx, ux * vx + uy * vy)
            return a
        }
        let theta1 = angle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
        var delta = angle((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
        if !sweep && delta > 0 { delta -= 2 * .pi }
        if sweep && delta < 0 { delta += 2 * .pi }
        let segments = max(1, Int(ceil(abs(delta) / (.pi / 2))))
        let step = delta / Double(segments)
        let k = 4.0 / 3.0 * tan(step / 4)
        var th = theta1
        for _ in 0..<segments {
            let c1 = cos(th), s1 = sin(th)
            let th2 = th + step
            let c2 = cos(th2), s2 = sin(th2)
            func map(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: cx + rx * x * cosP - ry * y * sinP, y: cy + rx * x * sinP + ry * y * cosP)
            }
            let cp1 = map(c1 - k * s1, s1 + k * c1)
            let cp2 = map(c2 + k * s2, s2 - k * c2)
            let end = map(c2, s2)
            path.addCurve(to: end, control1: cp1, control2: cp2)
            th = th2
        }
    }
}
