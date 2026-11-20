// Sources/BannerSekil.swift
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
// ADIM 1c + 1d: 61 yeni şekil. id sırası, BNShapeKind'e 22'den sonra eklenen
// case'lerin sırasıyla AYNIDIR (id = rawValue - 22).
// Açık (sadece çizgi) olanlar: 9, 11, 12, 14, 15, 27, 28, 37, 42, 46, 47, 48,
// 51, 52, 54, 55, 56, 57
// Sayı (count): çiçek/dişli/patlama/güneş için starPoints,
// spiral/zigzag/testere/basamak/sinyal çubukları için waves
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
        case 32: return stairsPath(rect)
        case 33: return elegantHeartPath(rect)
        case 34: return doubleHeartPath(rect)
        case 35: return brokenHeartPath(rect)
        case 36: return heartArrowPath(rect)
        case 37: return heartBeatPath(rect)
        case 38: return bnUnit(sparkleUnit(0.5, 0.5, 1), rect)
        case 39: return twinSparklePath(rect)
        case 40: return sunPath(rect)
        case 41: return moonStarPath(rect)
        case 42: return snowflakePath(rect)
        case 43: return compassPath(rect)
        case 44: return gemPath(rect)
        case 45: return lockPath(rect)
        case 46: return powerPath(rect)
        case 47: return terminalPath(rect)
        case 48: return wifiPath(rect)
        case 49: return barsPath(rect)
        case 50: return barcodePath(rect)
        case 51: return radarPath(rect)
        case 52: return targetPath(rect)
        case 53: return honeycombPath(rect)
        case 54: return cutFramePath(rect)
        case 55: return circuitPath(rect)
        case 56: return refreshPath(rect)
        case 57: return curvedArrowPath(rect)
        case 58: return flagPath(rect)
        case 59: return homePath(rect)
        default: return envelopePath(rect)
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

    // ---------------------------------------------------------------
    // ADIM 1d: 28 yeni şekil (id 33...60)
    // ---------------------------------------------------------------

    // Noktaları saat yönüne çevirir (üst üste binen parçalar birleşsin diye)
    private func cwPts(_ pts: [CGPoint]) -> [CGPoint] {
        var a: CGFloat = 0
        for i in 0..<pts.count {
            let p = pts[i]
            let q = pts[(i + 1) % pts.count]
            a += p.x * q.y - q.x * p.y
        }
        return a < 0 ? Array(pts.reversed()) : pts
    }

    // Birim koordinatlı kapalı çokgen (rect'e çevirmez)
    private func polyUnitPath(_ pts: [CGPoint]) -> Path {
        var p = Path()
        guard let f = pts.first else { return p }
        p.move(to: f)
        for q in pts.dropFirst() { p.addLine(to: q) }
        p.closeSubpath()
        return p
    }

    // Birim koordinatlı açık çizgiler
    private func openPaths(_ segs: [[(CGFloat, CGFloat)]], _ rect: CGRect) -> Path {
        var p = Path()
        for s in segs {
            let q = bnUnitPts(s, rect)
            guard let f = q.first else { continue }
            p.move(to: f)
            for pt in q.dropFirst() { p.addLine(to: pt) }
        }
        return p
    }

    private func circleRect(_ cx: Double, _ cy: Double, _ r: Double) -> CGRect {
        return CGRect(x: CGFloat(cx - r), y: CGFloat(cy - r), width: CGFloat(r * 2), height: CGFloat(r * 2))
    }

    // Ok ucu: tip noktasından geriye iki çizgi
    private func addHead(_ p: inout Path, _ tip: CGPoint, _ from: CGPoint, _ size: CGFloat) {
        let dx = tip.x - from.x
        let dy = tip.y - from.y
        let len = max(0.0001, hypot(dx, dy))
        let vx = -dx / len
        let vy = -dy / len
        for s in [CGFloat(1), CGFloat(-1)] {
            let ang = Double(s) * Double.pi / 6
            let c = CGFloat(cos(ang))
            let sn = CGFloat(sin(ang))
            let rx = vx * c - vy * sn
            let ry = vx * sn + vy * c
            p.move(to: tip)
            p.addLine(to: CGPoint(x: tip.x + rx * size, y: tip.y + ry * size))
        }
    }

    // Klasik kalp eğrisi (birim koordinat)
    private func heartPts(_ cx: CGFloat, _ cy: CGFloat, _ s: CGFloat) -> [CGPoint] {
        var out: [CGPoint] = []
        let steps = 120
        for i in 0..<steps {
            let t = Double(i) * 2 * Double.pi / Double(steps)
            let x = 16 * pow(sin(t), 3)
            let y1 = 13 * cos(t) - 5 * cos(2 * t)
            let y2 = 2 * cos(3 * t) + cos(4 * t)
            let y = y1 - y2
            out.append(CGPoint(x: cx + CGFloat(x / 32) * s,
                               y: cy + CGFloat((12 - y) / 29 - 0.5) * s))
        }
        return cwPts(out)
    }

    private func elegantHeartPath(_ rect: CGRect) -> Path {
        return bnUnit(polyUnitPath(heartPts(0.5, 0.5, 1)), rect)
    }

    private func doubleHeartPath(_ rect: CGRect) -> Path {
        var p = polyUnitPath(heartPts(0.42, 0.56, 0.84))
        p.addPath(polyUnitPath(heartPts(0.75, 0.29, 0.46)))
        return bnUnit(p, rect)
    }

    private func brokenHeartPath(_ rect: CGRect) -> Path {
        func hp(_ t: Double, _ dx: CGFloat) -> CGPoint {
            let x = 16 * pow(sin(t), 3)
            let y1 = 13 * cos(t) - 5 * cos(2 * t)
            let y2 = 2 * cos(3 * t) + cos(4 * t)
            let y = y1 - y2
            return CGPoint(x: 0.5 + CGFloat(x / 32) * 0.9 + dx, y: CGFloat((12 - y) / 29))
        }
        let zig: [CGPoint] = [CGPoint(x: 0.58, y: 0.42), CGPoint(x: 0.44, y: 0.56), CGPoint(x: 0.57, y: 0.74)]
        var p = Path()
        // sağ yarım
        p.move(to: hp(0, 0.03))
        for i in 1...60 { p.addLine(to: hp(Double(i) * Double.pi / 60, 0.03)) }
        for z in zig.reversed() { p.addLine(to: CGPoint(x: z.x + 0.03, y: z.y)) }
        p.closeSubpath()
        // sol yarım
        p.move(to: hp(Double.pi, -0.03))
        for i in 1...60 { p.addLine(to: hp(Double.pi + Double(i) * Double.pi / 60, -0.03)) }
        for z in zig { p.addLine(to: CGPoint(x: z.x - 0.03, y: z.y)) }
        p.closeSubpath()
        return bnUnit(p, rect)
    }

    private func heartArrowPath(_ rect: CGRect) -> Path {
        var p = polyUnitPath(heartPts(0.5, 0.54, 0.88))
        let d = CGPoint(x: 0.7071, y: -0.7071)
        let n = CGPoint(x: 0.7071, y: 0.7071)
        let a = CGPoint(x: 0.1, y: 0.88)
        func q(_ l: CGFloat, _ w: CGFloat) -> CGPoint {
            return CGPoint(x: a.x + d.x * l + n.x * w, y: a.y + d.y * l + n.y * w)
        }
        let parts: [[CGPoint]] = [
            [q(0, -0.018), q(1.05, -0.018), q(1.05, 0.018), q(0, 0.018)],
            [q(1.22, 0), q(1.04, 0.085), q(1.04, -0.085)],
            [q(0, 0.018), q(0.18, 0.018), q(0.08, 0.1), q(-0.1, 0.1)],
            [q(0, -0.018), q(0.18, -0.018), q(0.08, -0.1), q(-0.1, -0.1)]
        ]
        for pts in parts {
            p.addPath(polyUnitPath(cwPts(pts)))
        }
        return bnUnit(p, rect)
    }

    private func heartBeatPath(_ rect: CGRect) -> Path {
        let segs: [[(CGFloat, CGFloat)]] = [
            [(0, 0.5), (0.22, 0.5), (0.3, 0.36), (0.38, 0.5), (0.44, 0.5), (0.5, 0.04),
             (0.58, 0.96), (0.65, 0.5), (0.7, 0.5), (0.78, 0.4), (0.86, 0.5), (1, 0.5)]
        ]
        return openPaths(segs, rect)
    }

    // 4 köşeli içbükey parıltı (birim koordinat)
    private func sparkleUnit(_ cx: CGFloat, _ cy: CGFloat, _ s: CGFloat) -> Path {
        let h = s / 2
        let k = s * 0.09
        var p = Path()
        p.move(to: CGPoint(x: cx, y: cy - h))
        p.addQuadCurve(to: CGPoint(x: cx + h, y: cy), control: CGPoint(x: cx + k, y: cy - k))
        p.addQuadCurve(to: CGPoint(x: cx, y: cy + h), control: CGPoint(x: cx + k, y: cy + k))
        p.addQuadCurve(to: CGPoint(x: cx - h, y: cy), control: CGPoint(x: cx - k, y: cy + k))
        p.addQuadCurve(to: CGPoint(x: cx, y: cy - h), control: CGPoint(x: cx - k, y: cy - k))
        p.closeSubpath()
        return p
    }

    private func twinSparklePath(_ rect: CGRect) -> Path {
        var p = sparkleUnit(0.36, 0.62, 0.7)
        p.addPath(sparkleUnit(0.8, 0.22, 0.36))
        return bnUnit(p, rect)
    }

    private func sunPath(_ rect: CGRect) -> Path {
        var p = Path()
        p.addEllipse(in: circleRect(0.5, 0.5, 0.23))
        let n = max(8, min(24, count * 2))
        for i in 0..<n {
            let a = -Double.pi / 2 + Double(i) * 2 * Double.pi / Double(n)
            let w = Double.pi / Double(n) * 0.55
            let r2 = (i % 2 == 0) ? 0.5 : 0.42
            p.move(to: CGPoint(x: CGFloat(0.5 + 0.34 * cos(a - w)), y: CGFloat(0.5 + 0.34 * sin(a - w))))
            p.addLine(to: CGPoint(x: CGFloat(0.5 + r2 * cos(a)), y: CGFloat(0.5 + r2 * sin(a))))
            p.addLine(to: CGPoint(x: CGFloat(0.5 + 0.34 * cos(a + w)), y: CGFloat(0.5 + 0.34 * sin(a + w))))
            p.closeSubpath()
        }
        return bnUnit(p, rect)
    }

    private func moonStarPath(_ rect: CGRect) -> Path {
        let moonRect = CGRect(x: rect.minX, y: rect.minY + rect.height * 0.04,
                              width: rect.width * 0.8, height: rect.height * 0.92)
        var p = crescentPath(moonRect)
        var u: [(CGFloat, CGFloat)] = []
        for i in 0..<10 {
            let a = -Double.pi / 2 + Double(i) * Double.pi / 5
            let rr = (i % 2 == 0) ? 0.15 : 0.07
            u.append((CGFloat(0.85 + rr * cos(a)), CGFloat(0.27 + rr * sin(a))))
        }
        p.addPath(bnPolyUnit(u, rect, 0))
        return p
    }

    private func snowflakePath(_ rect: CGRect) -> Path {
        var p = Path()
        let branches: [(Double, Double)] = [(0.32, 0.15), (0.18, 0.09)]
        for k in 0..<6 {
            let a = Double(k) * Double.pi / 3 - Double.pi / 2
            let dx = cos(a)
            let dy = sin(a)
            p.move(to: CGPoint(x: 0.5, y: 0.5))
            p.addLine(to: CGPoint(x: CGFloat(0.5 + 0.48 * dx), y: CGFloat(0.5 + 0.48 * dy)))
            for br in branches {
                let bx = 0.5 + br.0 * dx
                let by = 0.5 + br.0 * dy
                for s in [-1.0, 1.0] {
                    let ba = a + s * Double.pi / 3
                    p.move(to: CGPoint(x: CGFloat(bx), y: CGFloat(by)))
                    p.addLine(to: CGPoint(x: CGFloat(bx + br.1 * cos(ba)), y: CGFloat(by + br.1 * sin(ba))))
                }
            }
        }
        return bnUnit(p, rect)
    }

    private func compassPath(_ rect: CGRect) -> Path {
        var pts: [CGPoint] = []
        for i in 0..<16 {
            let a = -Double.pi / 2 + Double(i) * Double.pi / 8
            var rr = 0.22
            if i % 2 == 0 {
                rr = ((i / 2) % 2 == 0) ? 1.0 : 0.62
            }
            pts.append(CGPoint(x: rect.midX + rect.width / 2 * CGFloat(rr * cos(a)),
                               y: rect.midY + rect.height / 2 * CGFloat(rr * sin(a))))
        }
        return bnPoly(pts, 0)
    }

    private func gemPath(_ rect: CGRect) -> Path {
        let outline: [(CGFloat, CGFloat)] = [(0.2, 0), (0.8, 0), (1, 0.32), (0.5, 1), (0, 0.32)]
        var p = bnPolyUnit(outline, rect, 0)
        let segs: [[(CGFloat, CGFloat)]] = [
            [(0, 0.32), (1, 0.32)],
            [(0.2, 0), (0.35, 0.32)],
            [(0.8, 0), (0.65, 0.32)],
            [(0.35, 0.32), (0.5, 1)],
            [(0.65, 0.32), (0.5, 1)],
            [(0.5, 0), (0.35, 0.32)],
            [(0.5, 0), (0.65, 0.32)]
        ]
        p.addPath(openPaths(segs, rect))
        return p
    }

    private func lockPath(_ rect: CGRect) -> Path {
        var p = Path()
        let body = CGRect(x: rect.minX + rect.width * 0.12, y: rect.minY + rect.height * 0.43,
                          width: rect.width * 0.76, height: rect.height * 0.57)
        let r = max(0, min(corner, min(body.width, body.height) / 2))
        p.addRoundedRect(in: body, cornerSize: CGSize(width: r, height: r))
        var u: [CGPoint] = [CGPoint(x: 0.26, y: 0.43), CGPoint(x: 0.26, y: 0.3)]
        for i in 1...24 {
            let a = Double.pi + Double(i) * Double.pi / 24
            u.append(CGPoint(x: CGFloat(0.5 + 0.24 * cos(a)), y: CGFloat(0.3 + 0.24 * sin(a))))
        }
        u.append(CGPoint(x: 0.74, y: 0.43))
        u.append(CGPoint(x: 0.64, y: 0.43))
        for i in 0...24 {
            let a = 2 * Double.pi - Double(i) * Double.pi / 24
            u.append(CGPoint(x: CGFloat(0.5 + 0.14 * cos(a)), y: CGFloat(0.3 + 0.14 * sin(a))))
        }
        u.append(CGPoint(x: 0.36, y: 0.43))
        p.addPath(bnUnit(polyUnitPath(u), rect))
        return p
    }

    private func powerPath(_ rect: CGRect) -> Path {
        var p = Path()
        let steps = 60
        for i in 0...steps {
            let deg = -50.0 + 280.0 * Double(i) / Double(steps)
            let a = deg * Double.pi / 180
            let pt = CGPoint(x: CGFloat(0.5 + 0.42 * cos(a)), y: CGFloat(0.56 + 0.42 * sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.move(to: CGPoint(x: 0.5, y: 0.04))
        p.addLine(to: CGPoint(x: 0.5, y: 0.5))
        return bnUnit(p, rect)
    }

    private func terminalPath(_ rect: CGRect) -> Path {
        let segs: [[(CGFloat, CGFloat)]] = [
            [(0, 0.1), (1, 0.1), (1, 0.9), (0, 0.9), (0, 0.1)],
            [(0, 0.3), (1, 0.3)],
            [(0.12, 0.45), (0.27, 0.6), (0.12, 0.75)],
            [(0.34, 0.75), (0.56, 0.75)]
        ]
        return openPaths(segs, rect)
    }

    private func wifiPath(_ rect: CGRect) -> Path {
        var p = Path()
        let radii: [Double] = [0.22, 0.5, 0.78]
        for r in radii {
            for i in 0...40 {
                let deg = -130.0 + 80.0 * Double(i) / 40.0
                let a = deg * Double.pi / 180
                let pt = CGPoint(x: CGFloat(0.5 + r * cos(a)), y: CGFloat(0.92 + r * sin(a)))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
        }
        p.addEllipse(in: circleRect(0.5, 0.92, 0.035))
        return bnUnit(p, rect)
    }

    private func barsPath(_ rect: CGRect) -> Path {
        var p = Path()
        let n = max(2, min(8, count + 1))
        let gap = 0.4
        let bw = 1.0 / (Double(n) + Double(n - 1) * gap)
        for i in 0..<n {
            let x = Double(i) * bw * (1 + gap)
            let hf = Double(i + 1) / Double(n)
            let r = CGRect(x: rect.minX + rect.width * CGFloat(x),
                           y: rect.minY + rect.height * CGFloat(1 - hf),
                           width: rect.width * CGFloat(bw),
                           height: rect.height * CGFloat(hf))
            let rad = max(0, min(corner, min(r.width, r.height) / 2))
            p.addRoundedRect(in: r, cornerSize: CGSize(width: rad, height: rad))
        }
        return p
    }

    private func barcodePath(_ rect: CGRect) -> Path {
        let bars: [Double] = [2, 1, 3, 1, 2, 1, 1, 3, 1, 2, 3, 1, 1, 2, 1, 3, 2]
        let gap = 1.2
        var total = 0.0
        for b in bars { total += b }
        total += gap * Double(bars.count - 1)
        var p = Path()
        var x = 0.0
        for b in bars {
            p.addRect(CGRect(x: rect.minX + rect.width * CGFloat(x / total), y: rect.minY,
                             width: rect.width * CGFloat(b / total), height: rect.height))
            x += b + gap
        }
        return p
    }

    private func radarPath(_ rect: CGRect) -> Path {
        var p = Path()
        let radii: [Double] = [0.5, 0.33, 0.16]
        for r in radii {
            p.addEllipse(in: circleRect(0.5, 0.5, r))
        }
        p.move(to: CGPoint(x: 0.5, y: 0))
        p.addLine(to: CGPoint(x: 0.5, y: 1))
        p.move(to: CGPoint(x: 0, y: 0.5))
        p.addLine(to: CGPoint(x: 1, y: 0.5))
        p.move(to: CGPoint(x: 0.5, y: 0.5))
        p.addLine(to: CGPoint(x: 0.85, y: 0.15))
        return bnUnit(p, rect)
    }

    private func targetPath(_ rect: CGRect) -> Path {
        var p = Path()
        let radii: [Double] = [0.5, 0.37, 0.24, 0.11]
        for r in radii {
            p.addEllipse(in: circleRect(0.5, 0.5, r))
        }
        return bnUnit(p, rect)
    }

    private func honeycombPath(_ rect: CGRect) -> Path {
        var p = Path()
        let r = 0.19
        let d = sqrt(3.0) * r
        var centers: [(Double, Double)] = [(0.5, 0.5)]
        for k in 0..<6 {
            let a = Double(k) * Double.pi / 3
            centers.append((0.5 + d * cos(a), 0.5 + d * sin(a)))
        }
        let cr = r * 0.9
        for c in centers {
            var pts: [(CGFloat, CGFloat)] = []
            for i in 0..<6 {
                let a = -Double.pi / 2 + Double(i) * Double.pi / 3
                pts.append((CGFloat(c.0 + cr * cos(a)), CGFloat(c.1 + cr * sin(a))))
            }
            p.addPath(bnPolyUnit(pts, rect, 0))
        }
        return p
    }

    private func cutFramePath(_ rect: CGRect) -> Path {
        let segs: [[(CGFloat, CGFloat)]] = [
            [(0.08, 0), (1, 0), (1, 0.92), (0.92, 1), (0, 1), (0, 0.08), (0.08, 0)],
            [(0.14, 0.12), (0.45, 0.12)],
            [(0.55, 0.88), (0.86, 0.88)]
        ]
        return openPaths(segs, rect)
    }

    private func circuitPath(_ rect: CGRect) -> Path {
        let lines: [[(CGFloat, CGFloat)]] = [
            [(0.05, 0.15), (0.35, 0.15), (0.5, 0.3), (0.5, 0.55), (0.72, 0.8), (0.95, 0.8)],
            [(0.05, 0.55), (0.2, 0.55), (0.3, 0.65), (0.3, 0.92)],
            [(0.68, 0.05), (0.68, 0.2), (0.82, 0.34), (0.95, 0.34)]
        ]
        var p = openPaths(lines, rect)
        var nodes = Path()
        let pts: [(Double, Double)] = [(0.05, 0.15), (0.95, 0.8), (0.05, 0.55),
                                       (0.3, 0.92), (0.68, 0.05), (0.95, 0.34)]
        for c in pts {
            nodes.addEllipse(in: circleRect(c.0, c.1, 0.035))
        }
        p.addPath(bnUnit(nodes, rect))
        return p
    }

    private func refreshPath(_ rect: CGRect) -> Path {
        var p = Path()
        var last = CGPoint.zero
        var prev = CGPoint.zero
        let steps = 70
        for i in 0...steps {
            let deg = -40.0 + 290.0 * Double(i) / Double(steps)
            let a = deg * Double.pi / 180
            let pt = CGPoint(x: CGFloat(0.5 + 0.4 * cos(a)), y: CGFloat(0.5 + 0.4 * sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            prev = last
            last = pt
        }
        addHead(&p, last, prev, 0.2)
        return bnUnit(p, rect)
    }

    private func curvedArrowPath(_ rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0.05, y: 0.88))
        p.addQuadCurve(to: CGPoint(x: 0.88, y: 0.2), control: CGPoint(x: 0.12, y: 0.15))
        addHead(&p, CGPoint(x: 0.88, y: 0.2), CGPoint(x: 0.72, y: 0.19), 0.2)
        return bnUnit(p, rect)
    }

    private func flagPath(_ rect: CGRect) -> Path {
        var p = Path()
        p.addRect(CGRect(x: 0.04, y: 0, width: 0.08, height: 1))
        p.move(to: CGPoint(x: 0.12, y: 0.06))
        p.addCurve(to: CGPoint(x: 0.96, y: 0.12), control1: CGPoint(x: 0.38, y: -0.02), control2: CGPoint(x: 0.62, y: 0.26))
        p.addLine(to: CGPoint(x: 0.96, y: 0.64))
        p.addCurve(to: CGPoint(x: 0.12, y: 0.58), control1: CGPoint(x: 0.62, y: 0.78), control2: CGPoint(x: 0.38, y: 0.4))
        p.closeSubpath()
        return bnUnit(p, rect)
    }

    // Ev: kapı, dolguda boşluk olarak görünür
    private func homePath(_ rect: CGRect) -> Path {
        let house: [(CGFloat, CGFloat)] = [(0.5, 0), (1, 0.46), (0.86, 0.46), (0.86, 1),
                                           (0.14, 1), (0.14, 0.46), (0, 0.46)]
        var p = bnPolyUnit(house, rect, corner)
        let door: [(CGFloat, CGFloat)] = [(0.4, 1), (0.6, 1), (0.6, 0.64), (0.4, 0.64)]
        p.addPath(bnPolyUnit(door, rect, 0))
        return p
    }

    private func envelopePath(_ rect: CGRect) -> Path {
        let body = CGRect(x: rect.minX, y: rect.minY + rect.height * 0.12,
                          width: rect.width, height: rect.height * 0.76)
        let r = max(0, min(corner, min(body.width, body.height) / 2))
        var p = Path()
        p.addRoundedRect(in: body, cornerSize: CGSize(width: r, height: r))
        let flap: [[(CGFloat, CGFloat)]] = [[(0.04, 0.17), (0.5, 0.54), (0.96, 0.17)]]
        p.addPath(openPaths(flap, rect))
        return p
    }
}
