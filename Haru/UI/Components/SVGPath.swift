import SwiftUI

/// Minimal SVG path-data parser (M L H V C S Q T A Z, absolute and relative)
/// so the design's icon paths can be used verbatim.
struct SVGPath: Shape {
    let data: String
    var viewBox: CGFloat = 24

    func path(in rect: CGRect) -> Path {
        let base = SVGPath.parse(data)
        let s = min(rect.width, rect.height) / viewBox
        let t = CGAffineTransform(translationX: rect.midX - viewBox * s / 2, y: rect.midY - viewBox * s / 2).scaledBy(x: s, y: s)
        return base.applying(t)
    }

    /// Guarded by `lock`.
    nonisolated(unsafe) private static var cache: [String: Path] = [:]
    private static let lock = NSLock()

    static func parse(_ d: String) -> Path {
        lock.lock(); defer { lock.unlock() }
        if let p = cache[d] { return p }
        let p = build(d)
        cache[d] = p
        return p
    }

    private enum Token { case cmd(Character), num(CGFloat) }

    private static func tokenize(_ s: String) -> [Token] {
        var out: [Token] = []
        let chars = Array(s)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isLetter && c != "e" && c != "E" {
                out.append(.cmd(c)); i += 1; continue
            }
            if c == "-" || c == "+" || c == "." || c.isNumber {
                var j = i
                var str = ""
                if chars[j] == "-" || chars[j] == "+" { str.append(chars[j]); j += 1 }
                var seenDot = false, seenExp = false
                while j < chars.count {
                    let ch = chars[j]
                    if ch.isNumber { str.append(ch); j += 1 }
                    else if ch == "." && !seenDot && !seenExp { seenDot = true; str.append(ch); j += 1 }
                    else if (ch == "e" || ch == "E") && !seenExp {
                        seenExp = true; str.append(ch); j += 1
                        if j < chars.count, chars[j] == "-" || chars[j] == "+" { str.append(chars[j]); j += 1 }
                    } else { break }
                }
                out.append(.num(CGFloat(Double(str) ?? 0)))
                i = j
                continue
            }
            i += 1
        }
        return out
    }

    private static func build(_ d: String) -> Path {
        let tokens = tokenize(d)
        var path = Path()
        var idx = 0
        var cmd: Character = "M"
        var cur = CGPoint.zero, start = CGPoint.zero
        var lastCtrl: CGPoint? = nil
        var lastQuad: CGPoint? = nil

        func hasNum() -> Bool { if idx < tokens.count, case .num = tokens[idx] { return true }; return false }
        func num() -> CGFloat { if idx < tokens.count, case .num(let v) = tokens[idx] { idx += 1; return v }; idx += 1; return 0 }

        while idx < tokens.count {
            if case .cmd(let c) = tokens[idx] { cmd = c; idx += 1 }
            else if !hasNum() { idx += 1; continue }
            let rel = cmd.isLowercase
            let up = Character(cmd.uppercased())
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { rel ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y) }
            switch up {
            case "M":
                let p = pt(num(), num()); path.move(to: p); cur = p; start = p
                cmd = rel ? "l" : "L"; lastCtrl = nil; lastQuad = nil
            case "L":
                let p = pt(num(), num()); path.addLine(to: p); cur = p; lastCtrl = nil; lastQuad = nil
            case "H":
                let x = num(); let p = CGPoint(x: rel ? cur.x + x : x, y: cur.y); path.addLine(to: p); cur = p; lastCtrl = nil; lastQuad = nil
            case "V":
                let y = num(); let p = CGPoint(x: cur.x, y: rel ? cur.y + y : y); path.addLine(to: p); cur = p; lastCtrl = nil; lastQuad = nil
            case "C":
                let c1 = pt(num(), num()), c2 = pt(num(), num()), p = pt(num(), num())
                path.addCurve(to: p, control1: c1, control2: c2); cur = p; lastCtrl = c2; lastQuad = nil
            case "S":
                let c1 = lastCtrl.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                let c2 = pt(num(), num()), p = pt(num(), num())
                path.addCurve(to: p, control1: c1, control2: c2); cur = p; lastCtrl = c2; lastQuad = nil
            case "Q":
                let c = pt(num(), num()), p = pt(num(), num())
                path.addQuadCurve(to: p, control: c); cur = p; lastQuad = c; lastCtrl = nil
            case "T":
                let c = lastQuad.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                let p = pt(num(), num()); path.addQuadCurve(to: p, control: c); cur = p; lastQuad = c; lastCtrl = nil
            case "A":
                let rx = num(), ry = num(), rot = num(), large = num() != 0, sweep = num() != 0
                let p = pt(num(), num())
                addArc(&path, from: cur, to: p, rx: rx, ry: ry, phi: rot, large: large, sweep: sweep)
                cur = p; lastCtrl = nil; lastQuad = nil
            case "Z":
                path.closeSubpath(); cur = start; lastCtrl = nil; lastQuad = nil
            default:
                idx += 1
            }
        }
        return path
    }

    /// SVG endpoint arc → cubic Béziers.
    private static func addArc(_ path: inout Path, from p0: CGPoint, to p1: CGPoint, rx rxIn: CGFloat, ry ryIn: CGFloat, phi phiDeg: CGFloat, large: Bool, sweep: Bool) {
        var rx = abs(rxIn), ry = abs(ryIn)
        if rx == 0 || ry == 0 || p0 == p1 { path.addLine(to: p1); return }
        let phi = phiDeg * .pi / 180, cosP = cos(phi), sinP = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1 = cosP * dx + sinP * dy, y1 = -sinP * dx + cosP * dy
        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 { rx *= sqrt(lambda); ry *= sqrt(lambda) }
        let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var co = sqrt(max(0, num / den))
        if large == sweep { co = -co }
        let cx1 = co * rx * y1 / ry, cy1 = -co * ry * x1 / rx
        let cx = cosP * cx1 - sinP * cy1 + (p0.x + p1.x) / 2
        let cy = sinP * cx1 + cosP * cy1 + (p0.y + p1.y) / 2
        func ang(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let a = atan2(ux * vy - uy * vx, ux * vx + uy * vy); return a
        }
        let th1 = ang(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
        var dth = ang((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)
        if !sweep && dth > 0 { dth -= 2 * .pi } else if sweep && dth < 0 { dth += 2 * .pi }
        let segs = Int(ceil(abs(dth) / (.pi / 2)))
        let delta = dth / CGFloat(segs)
        let k = 4 / 3 * tan(delta / 4)
        var t = th1
        for _ in 0..<segs {
            let c1 = cos(t), s1 = sin(t), c2 = cos(t + delta), s2 = sin(t + delta)
            func map(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: cx + rx * x * cosP - ry * y * sinP, y: cy + rx * x * sinP + ry * y * cosP)
            }
            let q1 = map(c1 - k * s1, s1 + k * c1)
            let q2 = map(c2 + k * s2, s2 - k * c2)
            let e = map(c2, s2)
            path.addCurve(to: e, control1: q1, control2: q2)
            t += delta
        }
    }
}

/// A stroked 24×24 line icon drawn from SVG path data.
struct Icon: View {
    let d: String
    var size: CGFloat = 24
    var color: Color = Theme.muted
    var width: CGFloat = 1.65

    var body: some View {
        SVGPath(data: d)
            .stroke(color, style: StrokeStyle(lineWidth: width * size / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }
}

enum Glyph {
    static let chevronDown = "m6 9 6 6 6-6"
    static let back = "m14.5 6-6 6 6 6"
    static let sliders = "M5 8h8M17 8h2M5 16h2M11 16h8M15 6v4M9 14v4"
    static let plus = "M12 5v14M5 12h14"
    static let plusSmall = "M12 6v12M6 12h12"
    static let minus = "M6 12h12"
    static let close = "m7 7 10 10M17 7 7 17"
    static let check = "m6 12 4 4 8-8"
    static let checkBold = "m6.5 12.2 3.6 3.6 7.4-7.6"
    static let clock = "M12 3.5a8.5 8.5 0 1 0 0 17 8.5 8.5 0 0 0 0-17ZM12 7v5l3.5 2"
    static let sync = "M4.5 12a7.5 7.5 0 0 1 13-5.1L19.5 9M19.5 4.5V9H15M19.5 12a7.5 7.5 0 0 1-13 5.1L4.5 15M4.5 19.5V15H9"
    static let bell = "M5.5 15.5c1.2-1.4 1.4-3 1.4-5.3a5.1 5.1 0 0 1 10.2 0c0 2.3.2 3.9 1.4 5.3.7.8.1 2-1 2h-11c-1.1 0-1.7-1.2-1-2ZM10 20h4"
    static let trash = "M5.5 7.5h13M9.5 7.5V5.5h5v2M7.5 7.5l.8 11h7.4l.8-11"
    static let globe = "M12 3.5a8.5 8.5 0 1 0 0 17 8.5 8.5 0 0 0 0-17ZM3.5 12h17M12 3.5c2.2 2.3 3.3 5.1 3.3 8.5s-1.1 6.2-3.3 8.5c-2.2-2.3-3.3-5.1-3.3-8.5s1.1-6.2 3.3-8.5Z"
    static let heart = "M12 19c-4.6-3-7.5-5.7-7.5-9a3.9 3.9 0 0 1 7.5-1.6A3.9 3.9 0 0 1 19.5 10c0 3.3-2.9 6-7.5 9Z"
    static let haptics = "M9.5 4.5h5a1.5 1.5 0 0 1 1.5 1.5v12a1.5 1.5 0 0 1-1.5 1.5h-5A1.5 1.5 0 0 1 8 18V6a1.5 1.5 0 0 1 1.5-1.5ZM4.5 9.5v5M19.5 9.5v5"
    static let export = "M12 14.5V4M8.5 7.5 12 4l3.5 3.5M7 11H5.5v8.5h13V11H17"
    static let compass = "M12 3.5a8.5 8.5 0 1 0 0 17 8.5 8.5 0 0 0 0-17ZM15.5 8.5l-2 5-5 2 2-5Z"
    static let star = "m12 4.5 2.3 4.7 5.2.75-3.75 3.65.9 5.15L12 16.3l-4.65 2.45.9-5.15L4.5 9.95l5.2-.75Z"
    static let mail = "M5.5 6.5h13a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-13a1 1 0 0 1-1-1v-9a1 1 0 0 1 1-1ZM5 7.5l7 5.5 7-5.5"
    static let lock = "M7.5 10.5h9a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1ZM9 10.5V8a3 3 0 0 1 6 0v2.5"
}
