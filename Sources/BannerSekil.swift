import SwiftUI

// Birim kareden (0...1) verilen rect'e dönüştürür
func bnUnit(_ p: Path, _ r: CGRect) -> Path {
    let t = CGAffineTransform(scaleX: r.width, y: r.height)
        .concatenating(CGAffineTransform(translationX: r.minX, y: r.minY))
    return p.applying(t)
}

func bnUnitPts(_ u: [(CGFloat, CGFloat)], _ r: CGRect) -> [CGPoint] {
    return u.map { CGPoint(x: r.minX + $0.0 * r.width, y: r.minY + $0.1 * r.height) }
}

// Köşeleri yuvarlanmış çokgen
func bnPoly(_ pts: [CGPoint], _ radius: CGFloat) -> Path {
    var p = Path()
    let n = pts.count
    guard n >= 3 else { return p }
    if radius <= 0.5 {
        p.move(to: pts[0])
        for i in 1..<n { p.addLine(to: pts[i]) }
        p.closeSubpath()
        return p
    }
    var r = radius
    var maxR = CGFloat.greatestFiniteMagnitude
    for i in 0..<n {
        let cur = pts[i]
        let pr = pts[(i + n - 1) % n]
        let nx = pts[(i + 1) % n]
        let a = CGPoint(x: pr.x - cur.x, y: pr.y - cur.y)
        let b = CGPoint(x: nx.x - cur.x, y: nx.y - cur.y)
        let la = hypot(a.x, a.y)
        let lb = hypot(b.x, b.y)
        if la < 0.001 || lb < 0.001 { continue }
        let cosv = max(-1, min(1, (a.x * b.x + a.y * b.y) / (la * lb)))
        let th = acos(cosv)
        let lim = min(la, lb) / 2 * tan(th / 2)
        maxR = min(maxR, lim)
    }
    r = min(r, maxR)
    func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }
    p.move(to: mid(pts[0], pts[1]))
    for i in 1...n {
        let cur = pts[i % n]
        let next = pts[(i + 1) % n]
        p.addArc(tangent1End: cur, tangent2End: mid(cur, next), radius: r)
    }
    p.closeSubpath()
    return p
}

// Üçgen(3), elmas(4), beşgen, altıgen(6), sekizgen(8) ve diğer düzgün çokgenler
struct BNPolyShape: Shape {
    var sides: Int
    var corner: CGFloat

    func path(in rect: CGRect) -> Path {
        let n = max(3, min(12, sides))
        var pts: [CGPoint] = []
        for i in 0..<n {
            let a = -Double.pi / 2 + Double(i) * 2 * Double.pi / Double(n)
            pts.append(CGPoint(x: rect.midX + rect.width / 2 * CGFloat(cos(a)),
                               y: rect.midY + rect.height / 2 * CGFloat(sin(a))))
        }
        return bnPoly(pts, corner)
    }
}

// Yıldız: köşe sayısı ve iç yarıçap oranı ayarlı
struct BNStarShape: Shape {
    var points: Int
    var inner: CGFloat
    var corner: CGFloat

    func path(in rect: CGRect) -> Path {
        let n = max(3, min(12, points))
        let k = max(0.1, min(0.95, inner))
        var pts: [CGPoint] = []
        for i in 0..<(n * 2) {
            let a = -Double.pi / 2 + Double(i) * Double.pi / Double(n)
            let rr: CGFloat = (i % 2 == 0) ? 1 : k
            pts.append(CGPoint(x: rect.midX + rect.width / 2 * rr * CGFloat(cos(a)),
                               y: rect.midY + rect.height / 2 * rr * CGFloat(sin(a))))
        }
        return bnPoly(pts, corner)
    }
}

// Ok: tek yön veya çift yön
struct BNArrowShape: Shape {
    var double: Bool
    var corner: CGFloat

    func path(in rect: CGRect) -> Path {
        let u: [(CGFloat, CGFloat)]
        if double {
            u = [(0, 0.5), (0.25, 0), (0.25, 0.3), (0.75, 0.3), (0.75, 0), (1, 0.5),
                 (0.75, 1), (0.75, 0.7), (0.25, 0.7), (0.25, 1)]
        } else {
            u = [(0, 0.3), (0.6, 0.3), (0.6, 0), (1, 0.5), (0.6, 1), (0.6, 0.7), (0, 0.7)]
        }
        return bnPoly(bnUnitPts(u, rect), corner)
    }
}

// Artı veya çarpı
struct BNPlusShape: Shape {
    var cross: Bool
    var thick: CGFloat
    var corner: CGFloat

    func path(in rect: CGRect) -> Path {
        let t = max(0.1, min(0.9, thick))
        let lo = (1 - t) / 2
        let hi = lo + t
        var u: [(CGFloat, CGFloat)] = [(lo, 0), (hi, 0), (hi, lo), (1, lo), (1, hi), (hi, hi),
                                       (hi, 1), (lo, 1), (lo, hi), (0, hi), (0, lo), (lo, lo)]
        if cross {
            u = u.map { pt in
                let dx = pt.0 - 0.5
                let dy = pt.1 - 0.5
                let rx = (dx - dy) * 0.7071 * 0.75
                let ry = (dx + dy) * 0.7071 * 0.75
                return (rx + 0.5, ry + 0.5)
            }
        }
        return bnPoly(bnUnitPts(u, rect), corner)
    }
}

// Halka: thick = kalınlık oranı (0.05 ... 0.9). Doldurma "even-odd" ile yapılmalı.
struct BNRingShape: Shape {
    var thick: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addEllipse(in: rect)
        let t = max(0.05, min(0.9, thick))
        let dx = rect.width / 2 * t
        let dy = rect.height / 2 * t
        p.addEllipse(in: rect.insetBy(dx: dx, dy: dy))
        return p
    }
}

// Yarım daire (kubbe)
struct BNHalfCircleShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let steps = 64
        for i in 0...steps {
            let t = Double.pi + Double(i) * Double.pi / Double(steps)
            let pt = CGPoint(x: rect.minX + rect.width * CGFloat(0.5 + 0.5 * cos(t)),
                             y: rect.minY + rect.height * CGFloat(1 + sin(t)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

// Yay (açık, sadece çizgi). sweep = derece (30 ... 330)
struct BNArcShape: Shape {
    var sweep: Double

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let sw = max(10, min(350, sweep))
        let start = -90 - sw / 2
        let steps = 90
        for i in 0...steps {
            let deg = start + sw * Double(i) / Double(steps)
            let a = deg * Double.pi / 180
            let pt = CGPoint(x: rect.midX + rect.width / 2 * CGFloat(cos(a)),
                             y: rect.midY + rect.height / 2 * CGFloat(sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

struct BNHeartShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.5, y: 1.0))
        p.addCurve(to: CGPoint(x: 0.0, y: 0.32), control1: CGPoint(x: 0.25, y: 0.82), control2: CGPoint(x: 0.0, y: 0.58))
        p.addCurve(to: CGPoint(x: 0.5, y: 0.22), control1: CGPoint(x: 0.0, y: 0.05), control2: CGPoint(x: 0.42, y: 0.0))
        p.addCurve(to: CGPoint(x: 1.0, y: 0.32), control1: CGPoint(x: 0.58, y: 0.0), control2: CGPoint(x: 1.0, y: 0.05))
        p.addCurve(to: CGPoint(x: 0.5, y: 1.0), control1: CGPoint(x: 1.0, y: 0.58), control2: CGPoint(x: 0.75, y: 0.82))
        p.closeSubpath()
        return bnUnit(p, rect)
    }
}

struct BNCloudShape: Shape {
    func path(in rect: CGRect) -> Path {
        let v: [(CGFloat, CGFloat)] = [(0.22, 0.86), (0.04, 0.60), (0.20, 0.34), (0.46, 0.12),
                                       (0.76, 0.24), (0.96, 0.52), (0.80, 0.86)]
        let cx: CGFloat = 0.5
        let cy: CGFloat = 0.55
        var p = Path()
        p.move(to: CGPoint(x: v[0].0, y: v[0].1))
        for i in 1..<v.count {
            let mx = (v[i - 1].0 + v[i].0) / 2
            let my = (v[i - 1].1 + v[i].1) / 2
            let ctrl = CGPoint(x: cx + (mx - cx) * 1.3, y: cy + (my - cy) * 1.3)
            p.addQuadCurve(to: CGPoint(x: v[i].0, y: v[i].1), control: ctrl)
        }
        p.closeSubpath()
        return bnUnit(p, rect)
    }
}

struct BNLightningShape: Shape {
    func path(in rect: CGRect) -> Path {
        let u: [(CGFloat, CGFloat)] = [(0.60, 0), (0.15, 0.55), (0.45, 0.55), (0.32, 1.0),
                                       (0.88, 0.38), (0.56, 0.38), (0.78, 0)]
        return bnPoly(bnUnitPts(u, rect), 0)
    }
}

// Konuşma balonu
struct BNBubbleShape: Shape {
    var corner: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let body = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.8)
        let r = max(0, min(corner, min(body.width, body.height) / 2))
        p.addRoundedRect(in: body, cornerSize: CGSize(width: r, height: r))
        var t = Path()
        t.move(to: CGPoint(x: rect.minX + rect.width * 0.18, y: rect.minY + rect.height * 0.75))
        t.addLine(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.maxY))
        t.addLine(to: CGPoint(x: rect.minX + rect.width * 0.42, y: rect.minY + rect.height * 0.75))
        t.closeSubpath()
        p.addPath(t)
        return p
    }
}

// Dalga çizgisi (sadece çizgi). waves = dalga sayısı
struct BNWaveShape: Shape {
    var waves: Int

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let n = Double(max(1, min(12, waves)))
        let steps = 120
        for i in 0...steps {
            let f = Double(i) / Double(steps)
            let pt = CGPoint(x: rect.minX + rect.width * CGFloat(f),
                             y: rect.midY + rect.height / 2 * CGFloat(sin(f * n * 2 * Double.pi)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

// Parantez "(" (sadece çizgi)
struct BNBracketShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.8, y: 0))
        p.addCurve(to: CGPoint(x: 0.8, y: 1), control1: CGPoint(x: 0.0, y: 0.25), control2: CGPoint(x: 0.0, y: 0.75))
        return bnUnit(p, rect)
    }
}
