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

// =====================================================================
// ADIM 1c: 33 yeni şekil. id sırası, BNShapeKind'e 22'den sonra eklenecek
// case'lerin sırasıyla AYNIDIR (id = rawValue - 22).
// Açık (sadece çizgi) olanlar: 9, 11, 12, 14, 15, 27, 28
// Sayı (count): çiçek/dişli/patlama için starPoints, spiral/zigzag/testere/basamak için waves
// =====================================================================

func bnPolyUnit(_ u: [(CGFloat, CGFloat)], _ r: CGRect, _ corner: CGFloat) -> Path {
    return bnPoly(bnUnitPts(u, r), corner)
}

enum BNPts {
    static let parallelogram: [(CGFloat, CGFloat)] = [(0.2, 0), (1, 0), (0.8, 1), (0, 1)]
    static let trapezoid: [(CGFloat, CGFloat)] = [(0.2, 0), (0.8, 0), (1, 1), (0, 1)]
    static let chevron: [(CGFloat, CGFloat)] = [(0, 0), (0.6, 0), (1, 0.5), (0.6, 1), (0, 1), (0.4, 0.5)]
    static let check: [(CGFloat, CGFloat)] = [(0.05, 0.55), (0.2, 0.4), (0.4, 0.6), (0.8, 0.1), (0.95, 0.25), (0.4, 0.9)]
    static let play: [(CGFloat, CGFloat)] = [(0.15, 0), (1, 0.5), (0.15, 1)]
    static let tag: [(CGFloat, CGFloat)] = [(0, 0), (0.72, 0), (1, 0.5), (0.72, 1), (0, 1)]
    static let ribbon: [(CGFloat, CGFloat)] = [(0, 0.1), (1, 0.1), (0.9, 0.5), (1, 0.9), (0, 0.9), (0.1, 0.5)]
    static let crown: [(CGFloat, CGFloat)] = [(0, 1), (0, 0.2), (0.25, 0.55), (0.5, 0), (0.75, 0.55), (1, 0.2), (1, 1)]
    static let slash: [(CGFloat, CGFloat)] = [(0.45, 0), (1, 0), (0.55, 1), (0, 1)]
}

struct BNNewShape: Shape {
    var id: Int
    var corner: CGFloat
    var count: Int
    var inner: CGFloat

    func path(in rect: CGRect) -> Path {
        switch id {
        case 0: return bnPolyUnit(BNPts.parallelogram, rect, corner)
        case 1: return bnPolyUnit(BNPts.trapezoid, rect, corner)
        case 2: return shieldPath(rect)
        case 3: return dropPath(rect)
        case 4: return crescentPath(rect)
        case 5: return bnPolyUnit(BNPts.chevron, rect, corner)
        case 6: return bnPolyUnit(BNPts.check, rect, corner)
        case 7: return bnPolyUnit(BNPts.play, rect, corner)
        case 8: return pinPath(rect)
        case 9: return infinityPath(rect)
        case 10: return bnPolyUnit(BNPts.tag, rect, corner)
        case 11: return eyePath(rect)
        case 12: return crosshairPath(rect)
        case 13: return doubleChevronPath(rect)
        case 14: return hudPath(rect, 0.3, false)
        case 15: return hudPath(rect, 0.2, true)
        case 16: return cyberPath(rect)
        case 17: return ticketPath(rect)
        case 18: return foldedPath(rect)
        case 19: return badgePath(rect)
        case 20: return bnPolyUnit(BNPts.ribbon, rect, corner)
        case 21: return flowerPath(rect)
        case 22: return leafPath(rect)
        case 23: return flamePath(rect)
        case 24: return bnPolyUnit(BNPts.crown, rect, corner)
        case 25: return gearPath(rect)
        case 26: return burstPath(rect)
        case 27: return spiralPath(rect)
        case 28: return zigzagPath(rect)
        case 29: return bnPolyUnit(BNPts.slash, rect, corner)
        case 30: return doubleSlashPath(rect)
        case 31: return sawtoothPath(rect)
        default: return stairsPath(rect)
        }
    }

    private func shieldPath(_ rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.5, y: 0))
        p.addLine(to: CGPoint(x: 1, y: 0.15))
        p.addLine(to: CGPoint(x: 1, y: 0.5))
        p.addQuadCurve(to: CGPoint(x: 0.5, y: 1), control: CGPoint(x: 0.95, y: 0.85))
        p.addQuadCurve(to: CGPoint(x: 0, y: 0.5), control: CGPoint(x: 0.05, y: 0.85))
        p.addLine(to: CGPoint(x: 0, y: 0.15))
        p.closeSubpath()
        return bnUnit(p, rect)
    }

    private func dropPath(_ rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.5, y: 0))
        p.addCurve(to: CGPoint(x: 1, y: 0.65), control1: CGPoint(x: 0.62, y: 0.22), control2: CGPoint(x: 1, y: 0.4))
        p.addCurve(to: CGPoint(x: 0.5, y: 1), control1: CGPoint(x: 1, y: 0.85), control2: CGPoint(x: 0.76, y: 1))
        p.addCurve(to: CGPoint(x: 0, y: 0.65), control1: CGPoint(x: 0.24, y: 1), control2: CGPoint(x: 0, y: 0.85))
        p.addCurve(to: CGPoint(x: 0.5, y: 0), control1: CGPoint(x: 0, y: 0.4), control2: CGPoint(x: 0.38, y: 0.22))
        p.closeSubpath()
        return bnUnit(p, rect)
    }

    private func crescentPath(_ rect: CGRect) -> Path {
        let rO = 0.5
        let rI = 0.42
        let d = 0.2
        let ix = (d * d + rO * rO - rI * rI) / (2 * d)
        let iy = sqrt(rO * rO - ix * ix)
        let a1 = atan2(-iy, ix)
        let a2 = -2 * Double.pi - a1
        let b1 = atan2(iy, ix - d)
        let b2 = atan2(-iy, ix - d) + 2 * Double.pi
        let sx = CGFloat(1.0 / (0.5 + ix))
        var p = Path()
        let steps = 60
        for i in 0...steps {
            let t = a1 + (a2 - a1) * Double(i) / Double(steps)
            let pt = CGPoint(x: CGFloat(0.5 + rO * cos(t)) * sx, y: CGFloat(0.5 + rO * sin(t)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        for i in 0...steps {
            let t = b1 + (b2 - b1) * Double(i) / Double(steps)
            p.addLine(to: CGPoint(x: CGFloat(0.5 + d + rI * cos(t)) * sx, y: CGFloat(0.5 + rI * sin(t))))
        }
        p.closeSubpath()
        return bnUnit(p, rect)
    }

    private func pinPath(_ rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.5, y: 1))
        p.addCurve(to: CGPoint(x: 0, y: 0.4), control1: CGPoint(x: 0.3, y: 0.78), control2: CGPoint(x: 0, y: 0.62))
        p.addCurve(to: CGPoint(x: 0.5, y: 0), control1: CGPoint(x: 0, y: 0.15), control2: CGPoint(x: 0.22, y: 0))
        p.addCurve(to: CGPoint(x: 1, y: 0.4), control1: CGPoint(x: 0.78, y: 0), control2: CGPoint(x: 1, y: 0.15))
        p.addCurve(to: CGPoint(x: 0.5, y: 1), control1: CGPoint(x: 1, y: 0.62), control2: CGPoint(x: 0.7, y: 0.78))
        p.closeSubpath()
        return bnUnit(p, rect)
    }

    private func infinityPath(_ rect: CGRect) -> Path {
        var p = Path()
        let steps = 120
        for i in 0...steps {
            let t = Double(i) * 2 * Double.pi / Double(steps)
            let s = sin(t)
            let den = 1 + s * s
            let x = 0.5 + 0.5 * cos(t) / den
            let y = 0.5 + 1.4 * s * cos(t) / den
            let pt = CGPoint(x: CGFloat(x), y: CGFloat(y))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return bnUnit(p, rect)
    }

    private func eyePath(_ rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0.5))
        p.addQuadCurve(to: CGPoint(x: 1, y: 0.5), control: CGPoint(x: 0.5, y: -0.4))
        p.addQuadCurve(to: CGPoint(x: 0, y: 0.5), control: CGPoint(x: 0.5, y: 1.4))
        p.closeSubpath()
        var q = bnUnit(p, rect)
        let d = min(rect.width, rect.height) * 0.45
        q.addEllipse(in: CGRect(x: rect.midX - d / 2, y: rect.midY - d / 2, width: d, height: d))
        return q
    }

    private func crosshairPath(_ rect: CGRect) -> Path {
        var p = Path()
        let d = min(rect.width, rect.height) * 0.7
        let r = d / 2
        p.addEllipse(in: CGRect(x: rect.midX - r, y: rect.midY - r, width: d, height: d))
        let g = r * 0.6
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.midX - g, y: rect.midY))
        p.move(to: CGPoint(x: rect.midX + g, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.midY - g))
        p.move(to: CGPoint(x: rect.midX, y: rect.midY + g))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return p
    }

    private func doubleChevronPath(_ rect: CGRect) -> Path {
        var p = Path()
        for x0 in [CGFloat(0), CGFloat(0.4)] {
            let a = x0 + 0.3
            let b = x0 + 0.6
            let u: [(CGFloat, CGFloat)] = [(x0, 0), (a, 0), (b, 0.5), (a, 1), (x0, 1), (a, 0.5)]
            p.addPath(bnPoly(bnUnitPts(u, rect), corner))
        }
        return p
    }

    private func hudPath(_ rect: CGRect, _ frac: CGFloat, _ scan: Bool) -> Path {
        var p = Path()
        let l = min(rect.width, rect.height) * frac
        let x0 = rect.minX
        let x1 = rect.maxX
        let y0 = rect.minY
        let y1 = rect.maxY
        p.move(to: CGPoint(x: x0, y: y0 + l))
        p.addLine(to: CGPoint(x: x0, y: y0))
        p.addLine(to: CGPoint(x: x0 + l, y: y0))
        p.move(to: CGPoint(x: x1 - l, y: y0))
        p.addLine(to: CGPoint(x: x1, y: y0))
        p.addLine(to: CGPoint(x: x1, y: y0 + l))
        p.move(to: CGPoint(x: x1, y: y1 - l))
        p.addLine(to: CGPoint(x: x1, y: y1))
        p.addLine(to: CGPoint(x: x1 - l, y: y1))
        p.move(to: CGPoint(x: x0 + l, y: y1))
        p.addLine(to: CGPoint(x: x0, y: y1))
        p.addLine(to: CGPoint(x: x0, y: y1 - l))
        if scan {
            p.move(to: CGPoint(x: x0, y: rect.midY))
            p.addLine(to: CGPoint(x: x1, y: rect.midY))
        }
        return p
    }

    private func cyberPath(_ rect: CGRect) -> Path {
        let c = min(rect.width, rect.height) * 0.28
        let x0 = rect.minX
        let x1 = rect.maxX
        let y0 = rect.minY
        let y1 = rect.maxY
        let pts: [CGPoint] = [
            CGPoint(x: x0 + c, y: y0), CGPoint(x: x1, y: y0), CGPoint(x: x1, y: y1 - c),
            CGPoint(x: x1 - c, y: y1), CGPoint(x: x0, y: y1), CGPoint(x: x0, y: y0 + c)
        ]
        return bnPoly(pts, corner)
    }

    private func ticketPath(_ rect: CGRect) -> Path {
        var p = Path()
        let r = min(rect.height * 0.18, rect.width * 0.1)
        let steps = 24
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        for i in 0...steps {
            let a = (-90.0 - 180.0 * Double(i) / Double(steps)) * Double.pi / 180
            p.addLine(to: CGPoint(x: rect.maxX + r * CGFloat(cos(a)), y: rect.midY + r * CGFloat(sin(a))))
        }
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        for i in 0...steps {
            let a = (90.0 - 180.0 * Double(i) / Double(steps)) * Double.pi / 180
            p.addLine(to: CGPoint(x: rect.minX + r * CGFloat(cos(a)), y: rect.midY + r * CGFloat(sin(a))))
        }
        p.closeSubpath()
        return p
    }

    private func foldedPath(_ rect: CGRect) -> Path {
        let f = min(rect.width, rect.height) * 0.3
        let main: [CGPoint] = [
            CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX - f, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY + f), CGPoint(x: rect.maxX, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.maxY)
        ]
        let fold: [CGPoint] = [
            CGPoint(x: rect.maxX - f, y: rect.minY), CGPoint(x: rect.maxX - f, y: rect.minY + f),
            CGPoint(x: rect.maxX, y: rect.minY + f)
        ]
        var p = bnPoly(main, corner)
        p.addPath(bnPoly(fold, 0))
        return p
    }

    private func badgePath(_ rect: CGRect) -> Path {
        var p = Path()
        let steps = 180
        for i in 0...steps {
            let t = Double(i) * 2 * Double.pi / Double(steps)
            let rr = 0.9 + 0.1 * cos(14 * t)
            let pt = CGPoint(x: rect.midX + rect.width / 2 * CGFloat(rr * cos(t)),
                             y: rect.midY + rect.height / 2 * CGFloat(rr * sin(t)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }

    private func flowerPath(_ rect: CGRect) -> Path {
        var p = Path()
        let n = Double(max(3, min(12, count)))
        let steps = 180
        for i in 0...steps {
            let t = Double(i) * 2 * Double.pi / Double(steps)
            let rr = 0.6 + 0.4 * cos(n * t)
            let a = t - Double.pi / 2
            let pt = CGPoint(x: rect.midX + rect.width / 2 * CGFloat(rr * cos(a)),
                             y: rect.midY + rect.height / 2 * CGFloat(rr * sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }

    private func leafPath(_ rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.05, y: 0.95))
        p.addCurve(to: CGPoint(x: 0.95, y: 0.05), control1: CGPoint(x: 0, y: 0.35), control2: CGPoint(x: 0.55, y: 0))
        p.addCurve(to: CGPoint(x: 0.05, y: 0.95), control1: CGPoint(x: 1, y: 0.65), control2: CGPoint(x: 0.45, y: 1))
        p.closeSubpath()
        return bnUnit(p, rect)
    }

    private func flamePath(_ rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.5, y: 1))
        p.addCurve(to: CGPoint(x: 0.1, y: 0.62), control1: CGPoint(x: 0.25, y: 1), control2: CGPoint(x: 0.1, y: 0.82))
        p.addCurve(to: CGPoint(x: 0.36, y: 0.3), control1: CGPoint(x: 0.1, y: 0.45), control2: CGPoint(x: 0.3, y: 0.42))
        p.addCurve(to: CGPoint(x: 0.55, y: 0), control1: CGPoint(x: 0.38, y: 0.18), control2: CGPoint(x: 0.5, y: 0.1))
        p.addCurve(to: CGPoint(x: 0.9, y: 0.62), control1: CGPoint(x: 0.62, y: 0.2), control2: CGPoint(x: 0.9, y: 0.38))
        p.addCurve(to: CGPoint(x: 0.5, y: 1), control1: CGPoint(x: 0.9, y: 0.82), control2: CGPoint(x: 0.75, y: 1))
        p.closeSubpath()
        return bnUnit(p, rect)
    }

    private func gearPath(_ rect: CGRect) -> Path {
        let n = max(5, min(16, count))
        let step = 2 * Double.pi / Double(n)
        let offs: [(Double, Double)] = [(-0.27, 0.8), (-0.17, 1.0), (0.17, 1.0), (0.27, 0.8)]
        var pts: [CGPoint] = []
        for i in 0..<n {
            let ac = -Double.pi / 2 + Double(i) * step
            for o in offs {
                let a = ac + o.0 * step
                pts.append(CGPoint(x: rect.midX + rect.width / 2 * CGFloat(o.1 * cos(a)),
                                   y: rect.midY + rect.height / 2 * CGFloat(o.1 * sin(a))))
            }
        }
        return bnPoly(pts, corner)
    }

    private func burstPath(_ rect: CGRect) -> Path {
        let n = max(5, min(24, count))
        let k = Double(max(0.2, min(0.9, inner)))
        var pts: [CGPoint] = []
        for i in 0..<(n * 2) {
            let a = -Double.pi / 2 + Double(i) * Double.pi / Double(n)
            var rr = k
            if i % 2 == 0 {
                rr = ((i / 2) % 2 == 0) ? 1.0 : 0.78
            }
            pts.append(CGPoint(x: rect.midX + rect.width / 2 * CGFloat(rr * cos(a)),
                               y: rect.midY + rect.height / 2 * CGFloat(rr * sin(a))))
        }
        return bnPoly(pts, corner)
    }

    private func spiralPath(_ rect: CGRect) -> Path {
        var p = Path()
        let turns = max(1, min(12, count))
        let steps = turns * 40
        for i in 0...steps {
            let f = Double(i) / Double(steps)
            let a = -Double.pi / 2 + f * Double(turns) * 2 * Double.pi
            let rr = 0.5 * f
            let pt = CGPoint(x: CGFloat(0.5 + rr * cos(a)), y: CGFloat(0.5 + rr * sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return bnUnit(p, rect)
    }

    private func zigzagPath(_ rect: CGRect) -> Path {
        var p = Path()
        let n = max(1, min(12, count))
        let total = n * 2
        for i in 0...total {
            let x = CGFloat(i) / CGFloat(total)
            let y: CGFloat = (i % 2 == 0) ? 1 : 0
            let pt = CGPoint(x: x, y: y)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return bnUnit(p, rect)
    }

    private func doubleSlashPath(_ rect: CGRect) -> Path {
        var p = Path()
        for x0 in [CGFloat(0), CGFloat(0.55)] {
            let a = x0 + 0.2
            let b = x0 + 0.45
            let c = x0 + 0.25
            let u: [(CGFloat, CGFloat)] = [(a, 0), (b, 0), (c, 1), (x0, 1)]
            p.addPath(bnPoly(bnUnitPts(u, rect), corner))
        }
        return p
    }

    private func sawtoothPath(_ rect: CGRect) -> Path {
        let n = max(2, min(12, count))
        var u: [(CGFloat, CGFloat)] = [(0, 1), (0, 0.35)]
        for i in 1...n {
            let x = CGFloat(i) / CGFloat(n)
            u.append((x, 0))
            if i < n { u.append((x, 0.35)) }
        }
        u.append((1, 1))
        return bnPoly(bnUnitPts(u, rect), 0)
    }

    private func stairsPath(_ rect: CGRect) -> Path {
        let n = max(2, min(10, count))
        var u: [(CGFloat, CGFloat)] = [(0, 1)]
        for i in 0..<n {
            let y = 1 - CGFloat(i + 1) / CGFloat(n)
            u.append((CGFloat(i) / CGFloat(n), y))
            u.append((CGFloat(i + 1) / CGFloat(n), y))
        }
        u.append((1, 1))
        return bnPoly(bnUnitPts(u, rect), corner)
    }
}
