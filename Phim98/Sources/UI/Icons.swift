import SwiftUI

// Icon ve tu duong SVG giong het ban Android / web (khung 24x24).

/// Doc chuoi duong SVG (M L H V C S Q T A Z, ca chu hoa va chu thuong) thanh Path.
enum SVGPath {
    private static var cache: [String: Path] = [:]

    static func path(_ d: String) -> Path {
        if let p = cache[d] { return p }
        let p = parse(d)
        cache[d] = p
        return p
    }

    private static func parse(_ d: String) -> Path {
        var p = Path()
        let chars = Array(d)
        var i = 0
        var cmd: Character = "M"
        var cur = CGPoint.zero, start = CGPoint.zero
        var lastCtrl: CGPoint? = nil
        var lastCmd: Character = "M"

        func skip() { while i < chars.count, chars[i] == " " || chars[i] == "," || chars[i] == "\n" || chars[i] == "\t" { i += 1 } }
        func num() -> CGFloat? {
            skip()
            guard i < chars.count else { return nil }
            var s = ""
            var seenDot = false, seenE = false
            if chars[i] == "-" || chars[i] == "+" { s.append(chars[i]); i += 1 }
            while i < chars.count {
                let c = chars[i]
                if c.isNumber { s.append(c); i += 1 }
                else if c == "." && !seenDot && !seenE { seenDot = true; s.append(c); i += 1 }
                else if (c == "e" || c == "E") && !seenE { seenE = true; s.append(c); i += 1; if i < chars.count, chars[i] == "-" || chars[i] == "+" { s.append(chars[i]); i += 1 } }
                else { break }
            }
            return Double(s).map { CGFloat($0) }
        }
        func flag() -> Bool {
            skip()
            guard i < chars.count else { return false }
            let c = chars[i]; i += 1
            return c == "1"
        }
        func hasNum() -> Bool {
            skip()
            guard i < chars.count else { return false }
            let c = chars[i]
            return c.isNumber || c == "-" || c == "+" || c == "."
        }

        while i < chars.count {
            skip()
            guard i < chars.count else { break }
            if chars[i].isLetter { cmd = chars[i]; i += 1 }
            let rel = cmd.isLowercase
            let up = Character(cmd.uppercased())
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { rel ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y) }
            switch up {
            case "M":
                guard let x = num(), let y = num() else { i += 1; continue }
                cur = pt(x, y); start = cur; p.move(to: cur)
                cmd = rel ? "l" : "L"
                lastCtrl = nil
            case "L":
                guard let x = num(), let y = num() else { i += 1; continue }
                cur = pt(x, y); p.addLine(to: cur); lastCtrl = nil
            case "H":
                guard let x = num() else { i += 1; continue }
                cur = CGPoint(x: rel ? cur.x + x : x, y: cur.y); p.addLine(to: cur); lastCtrl = nil
            case "V":
                guard let y = num() else { i += 1; continue }
                cur = CGPoint(x: cur.x, y: rel ? cur.y + y : y); p.addLine(to: cur); lastCtrl = nil
            case "C":
                guard let x1 = num(), let y1 = num(), let x2 = num(), let y2 = num(), let x = num(), let y = num() else { i += 1; continue }
                let c1 = pt(x1, y1), c2 = pt(x2, y2), e = pt(x, y)
                p.addCurve(to: e, control1: c1, control2: c2); cur = e; lastCtrl = c2
            case "S":
                guard let x2 = num(), let y2 = num(), let x = num(), let y = num() else { i += 1; continue }
                let c1: CGPoint
                if let lc = lastCtrl, "CS".contains(Character(lastCmd.uppercased())) { c1 = CGPoint(x: 2 * cur.x - lc.x, y: 2 * cur.y - lc.y) } else { c1 = cur }
                let c2 = pt(x2, y2), e = pt(x, y)
                p.addCurve(to: e, control1: c1, control2: c2); cur = e; lastCtrl = c2
            case "Q":
                guard let x1 = num(), let y1 = num(), let x = num(), let y = num() else { i += 1; continue }
                let c = pt(x1, y1), e = pt(x, y)
                p.addQuadCurve(to: e, control: c); cur = e; lastCtrl = c
            case "T":
                guard let x = num(), let y = num() else { i += 1; continue }
                let c: CGPoint
                if let lc = lastCtrl, "QT".contains(Character(lastCmd.uppercased())) { c = CGPoint(x: 2 * cur.x - lc.x, y: 2 * cur.y - lc.y) } else { c = cur }
                let e = pt(x, y)
                p.addQuadCurve(to: e, control: c); cur = e; lastCtrl = c
            case "A":
                guard let rx = num(), let ry = num(), let rot = num() else { i += 1; continue }
                let large = flag(), sweep = flag()
                guard let x = num(), let y = num() else { i += 1; continue }
                let e = pt(x, y)
                arc(&p, from: cur, to: e, rx: rx, ry: ry, rot: rot, large: large, sweep: sweep)
                cur = e; lastCtrl = nil
            case "Z":
                p.closeSubpath(); cur = start; lastCtrl = nil
                if hasNum() { cmd = rel ? "l" : "L" }
            default:
                i += 1
            }
            lastCmd = cmd
        }
        return p
    }

    /// Cung elip SVG -> cac doan Bezier bac 3.
    private static func arc(_ p: inout Path, from p0: CGPoint, to p1: CGPoint, rx rx0: CGFloat, ry ry0: CGFloat, rot: CGFloat, large: Bool, sweep: Bool) {
        var rx = abs(rx0), ry = abs(ry0)
        if rx == 0 || ry == 0 || p0 == p1 { p.addLine(to: p1); return }
        let phi = rot * .pi / 180
        let cosP = cos(phi), sinP = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1 = cosP * dx + sinP * dy
        let y1 = -sinP * dx + cosP * dy
        let lam = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lam > 1 { let s = sqrt(lam); rx *= s; ry *= s }
        let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var co = sqrt(max(0, num / den))
        if large == sweep { co = -co }
        let cxp = co * rx * y1 / ry
        let cyp = -co * ry * x1 / rx
        let cx = cosP * cxp - sinP * cyp + (p0.x + p1.x) / 2
        let cy = sinP * cxp + cosP * cyp + (p0.y + p1.y) / 2
        func ang(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let dot = ux * vx + uy * vy
            let len = sqrt(ux * ux + uy * uy) * sqrt(vx * vx + vy * vy)
            var a = acos(max(-1, min(1, dot / len)))
            if ux * vy - uy * vx < 0 { a = -a }
            return a
        }
        let t1 = ang(1, 0, (x1 - cxp) / rx, (y1 - cyp) / ry)
        var dt = ang((x1 - cxp) / rx, (y1 - cyp) / ry, (-x1 - cxp) / rx, (-y1 - cyp) / ry)
        if !sweep && dt > 0 { dt -= 2 * .pi } else if sweep && dt < 0 { dt += 2 * .pi }
        let segs = max(1, Int(ceil(abs(dt) / (.pi / 2))))
        let delta = dt / CGFloat(segs)
        let k = 4.0 / 3.0 * tan(delta / 4)
        var t = t1
        for _ in 0..<segs {
            let c1 = cos(t), s1 = sin(t), c2 = cos(t + delta), s2 = sin(t + delta)
            func map(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: cx + rx * x * cosP - ry * y * sinP, y: cy + rx * x * sinP + ry * y * cosP) }
            let e = map(c2, s2)
            p.addCurve(to: e, control1: map(c1 - k * s1, s1 + k * c1), control2: map(c2 + k * s2, s2 - k * c2))
            t += delta
        }
    }
}

private func f(_ x: CGFloat) -> String { x == x.rounded() ? String(Int(x)) : String(describing: Double(x)) }
private func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> String {
    "M\(f(cx + r)) \(f(cy))a\(f(r)) \(f(r)) 0 1 1-\(f(2 * r)) 0a\(f(r)) \(f(r)) 0 1 1 \(f(2 * r)) 0z"
}
private func rrect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> String {
    "M\(f(x + r)) \(f(y))h\(f(w - 2 * r))a\(f(r)) \(f(r)) 0 0 1 \(f(r)) \(f(r))v\(f(h - 2 * r))a\(f(r)) \(f(r)) 0 0 1-\(f(r)) \(f(r))" +
    "h-\(f(w - 2 * r))a\(f(r)) \(f(r)) 0 0 1-\(f(r))-\(f(r))v-\(f(h - 2 * r))a\(f(r)) \(f(r)) 0 0 1 \(f(r))-\(f(r))z"
}

/// Mot icon: cac duong + kieu (net hay to) + do day net.
struct IconDef: Hashable {
    let paths: [String]
    var fill = false
    var stroke: CGFloat = 1.9
}

enum Ic {
    static let HOME = "M4 10.5 12 4l8 6.5V19a1 1 0 0 1-1 1h-4.5v-5.5h-5V20H5a1 1 0 0 1-1-1z"
    static let SPARK2 = "M12 2.8l2.3 6.4 6.4 2.3-6.4 2.3L12 20.2l-2.3-6.4-6.4-2.3 6.4-2.3z"
    static let BOOKMARK = "M6 3.5h12v17l-6-4.2-6 4.2z"
    static let USER_C = circle(12, 8.5, 3.8)
    static let USER_B = "M4.5 20c.8-3.6 3.8-5.5 7.5-5.5s6.7 1.9 7.5 5.5"

    static let user = IconDef(paths: [USER_C, USER_B])
    static let bookmark = IconDef(paths: [BOOKMARK])
    static let bookmarkFill = IconDef(paths: [BOOKMARK], fill: true)
    static let search = IconDef(paths: [circle(11, 11, 6.5), "m20 20-4.2-4.2"], stroke: 2)
    static let gift = IconDef(paths: [rrect(3.5, 9, 17, 11.5, 1.5), "M2.5 6.5h19V9h-19zM12 6.5v14M12 6.5C10.6 2.8 6.6 3 6.8 5.2 7 6.6 9.6 6.5 12 6.5zm0 0c1.4-3.7 5.4-3.5 5.2-1.3-.2 1.4-2.8 1.3-5.2 1.3z"])
    static let play = IconDef(paths: ["M8 5.5v13l10.5-6.5z"], fill: true)
    static let tv = IconDef(paths: [rrect(3, 5.5, 18, 12.5, 2.5), "M8.5 21h7M10.3 9.2v5l4.2-2.5z"])
    static let chev = IconDef(paths: ["m9 6 6 6-6 6"])
    static let eye = IconDef(paths: ["M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z", circle(12, 12, 3)])
    static let fire = IconDef(paths: ["M12 2c1 3.5 5 5.6 5 10.5A5 5 0 0 1 7 13c0-2 .9-3.4 2-4.5.1 1.6.9 2.7 2 3.1C11 8.6 11 5 12 2z"], fill: true)
    static let spark = IconDef(paths: ["M12 2.5l2.2 6.3 6.3 2.2-6.3 2.2L12 19.5l-2.2-6.3L3.5 11l6.3-2.2z"], fill: true)
    static let crown = IconDef(paths: ["M3 8l4.5 3.5L12 5l4.5 6.5L21 8l-2 10.5H5z"], fill: true)
    static let check = IconDef(paths: ["m5 12.5 4.5 4.5L19 7.5"])
    static let check3 = IconDef(paths: ["m5 12.5 4.5 4.5L19 7.5"], stroke: 3)
    static let globe = IconDef(paths: [circle(12, 12, 9), "M3 12h18M12 3c2.5 2.6 3.7 5.6 3.7 9S14.5 18.4 12 21c-2.5-2.6-3.7-5.6-3.7-9S9.5 5.6 12 3z"])
    static let gear = IconDef(paths: [circle(12, 12, 3), "M19.4 13.5a7.6 7.6 0 0 0 0-3l2-1.5-2-3.5-2.4 1a7.5 7.5 0 0 0-2.6-1.5L14 2.5h-4l-.4 2.5A7.5 7.5 0 0 0 7 6.5l-2.4-1-2 3.5 2 1.5a7.6 7.6 0 0 0 0 3l-2 1.5 2 3.5 2.4-1a7.5 7.5 0 0 0 2.6 1.5l.4 2.5h4l.4-2.5a7.5 7.5 0 0 0 2.6-1.5l2.4 1 2-3.5z"])
    static let help = IconDef(paths: [circle(12, 12, 9), "M9.5 9.3a2.6 2.6 0 0 1 5 .9c0 1.8-2.5 2.2-2.5 3.9M12 17.2v.1"])
    static let shield = IconDef(paths: ["M12 3 4.5 6v5.5c0 4.6 3.2 8.2 7.5 9.5 4.3-1.3 7.5-4.9 7.5-9.5V6z"])
    static let wallet = IconDef(paths: [rrect(3, 6, 18, 13.5, 2.5), "M16 12.5h2.5M3 9.5h18M6 6l9-2.5 1 2.5"])
    static let out = IconDef(paths: ["M14.5 4.5h4a1.5 1.5 0 0 1 1.5 1.5v12a1.5 1.5 0 0 1-1.5 1.5h-4M10 16.5 5.5 12 10 7.5M5.5 12H15"])
    static let down = IconDef(paths: ["M12 3.5v12m-5-5 5 5 5-5M4.5 20h15"])
    static let cal = IconDef(paths: [rrect(3.5, 5, 17, 15.5, 2.5), "M3.5 10h17M8 3v4M16 3v4"])
    static let trash = IconDef(paths: ["M4.5 6.5h15M9.5 6.5V4h5v2.5M6.5 6.5l1 14h9l1-14"])
    static let lock = IconDef(paths: ["M7 10V7.5a5 5 0 0 1 10 0V10h.5A1.5 1.5 0 0 1 19 11.5v8a1.5 1.5 0 0 1-1.5 1.5h-11A1.5 1.5 0 0 1 5 19.5v-8A1.5 1.5 0 0 1 6.5 10zm2 0h6V7.5a3 3 0 0 0-6 0z"], fill: true)
    static let link = IconDef(paths: ["M10 14a4.5 4.5 0 0 0 6.4 0l3-3a4.5 4.5 0 0 0-6.4-6.4l-1 1M14 10a4.5 4.5 0 0 0-6.4 0l-3 3a4.5 4.5 0 0 0 6.4 6.4l1-1"])
    static let mail = IconDef(paths: [rrect(3, 5.5, 18, 13, 2), "m4 7 8 6 8-6"])
    static let cc = IconDef(paths: [rrect(3, 5.5, 18, 13, 2.5), "M10.5 10.2a2.2 2.2 0 1 0 0 3.6M17 10.2a2.2 2.2 0 1 0 0 3.6"])
    static let list = IconDef(paths: [rrect(4, 7, 16, 13, 2), "M7 4h10"])
    static let speed = IconDef(paths: ["M4.5 17a8.5 8.5 0 1 1 15 0", "m12 13 4-4"])
    static let sun = IconDef(paths: [circle(12, 12, 4), "M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M5.3 18.7l1.4-1.4M17.3 6.7l1.4-1.4"])
    static let fs = IconDef(paths: ["M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"])
    static let fsExit = IconDef(paths: ["M9 4v5H4M15 4v5h5M9 20v-5H4M15 20v-5h5"])
    static let pause = IconDef(paths: ["M7 5h3.5v14H7zM13.5 5H17v14h-3.5z"], fill: true)
    static let prev = IconDef(paths: ["M6 5.5v13", "M18 5.5v13L8.5 12z"])
    static let next = IconDef(paths: ["M18 5.5v13", "M6 5.5v13L15.5 12z"])
    static let vol = IconDef(paths: ["M4 9.5h3.5L12 5.5v13l-4.5-4H4z", "M15.5 9a4 4 0 0 1 0 6M18 6.5a7.5 7.5 0 0 1 0 11"])
    static let volOff = IconDef(paths: ["M4 9.5h3.5L12 5.5v13l-4.5-4H4z", "m16 9.5 5 5M21 9.5l-5 5"])
    static let heart = IconDef(paths: ["M12 20.5S3 15 3 8.8A4.6 4.6 0 0 1 12 6.6a4.6 4.6 0 0 1 9 2.2C21 15 12 20.5 12 20.5z"], fill: true)
    static let heartO = IconDef(paths: ["M12 20.5S3 15 3 8.8A4.6 4.6 0 0 1 12 6.6a4.6 4.6 0 0 1 9 2.2C21 15 12 20.5 12 20.5z"])
    static let back = IconDef(paths: ["m15 5-7 7 7 7"], stroke: 2.4)
    static let close = IconDef(paths: ["M6 6l12 12M18 6 6 18"], stroke: 2.2)
}

/// Ve 1 icon voi mau va kich thuoc (giong Ico() ben Android).
struct Ico: View {
    let def: IconDef
    var size: CGFloat = 18
    var tint: Color = C.text
    init(_ def: IconDef, _ size: CGFloat = 18, _ tint: Color = C.text) { self.def = def; self.size = size; self.tint = tint }
    var body: some View {
        Canvas { ctx, sz in
            let k = sz.width / 24
            for d in def.paths {
                let p = SVGPath.path(d).applying(CGAffineTransform(scaleX: k, y: k))
                if def.fill { ctx.fill(p, with: .color(tint)) }
                else { ctx.stroke(p, with: .color(tint), style: StrokeStyle(lineWidth: def.stroke * k, lineCap: .round, lineJoin: .round)) }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Icon tab duoi: tab dang chon co net mau nhan + to nen nhat (nhu web).
struct TabIcon: View {
    let paths: [String]
    let on: Bool
    var body: some View {
        Canvas { ctx, sz in
            let k = sz.width / 24
            for (i, d) in paths.enumerated() {
                let p = SVGPath.path(d).applying(CGAffineTransform(scaleX: k, y: k))
                if on && i == 0 { ctx.fill(p, with: .color(C.accent.opacity(0.18))) }
                ctx.stroke(p, with: .color(on ? C.accent : C.muted), style: StrokeStyle(lineWidth: 1.9 * k, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: 23, height: 23)
    }
}
