// Sources/BannerModel.swift
import SwiftUI
import UIKit

enum BNKind { case text, shape, image }

enum BNShapeKind: Int, CaseIterable {
    case rect, circle, line
    case triangle, star, heart, arrow, doubleArrow
    case hexagon, octagon, polygon, diamond
    case plus, cross, ring, halfCircle, arc
    case cloud, lightning, bubble, wave, bracket
    // Adım 1c: yeni şekiller. SIRA DEĞİŞMEMELİ, yeniler hep sona eklenir.
    case parallelogram, trapezoid, shield, drop, crescent, chevron
    case check, play, pin, infinity, tag, eye, crosshair, doubleChevron
    case hudCorners, scanFrame, cyberFrame, ticket, folded, badge, ribbon
    case flower, leaf, flame, crown, gear, burst, spiral
    case zigzag, slash, doubleSlash, sawtooth, stairs
    // Adım 1d: 28 yeni şekil (id 33...60). SIRA DEĞİŞMEMELİ.
    case elegantHeart, doubleHeart, brokenHeart, heartArrow, heartBeat
    case sparkle, twinSparkle, sun, moonStar, snowflake, compassStar, gem
    case lock, power, terminal, wifi, signalBars, barcode
    case radar, target, honeycomb, cutFrame, circuit
    case refresh, curvedArrow, flag, home, envelope

    var name: String {
        switch self {
        case .rect: return "Dikdörtgen"
        case .circle: return "Elips"
        case .line: return "Çizgi"
        case .triangle: return "Üçgen"
        case .star: return "Yıldız"
        case .heart: return "Kalp"
        case .arrow: return "Ok"
        case .doubleArrow: return "Çift ok"
        case .hexagon: return "Altıgen"
        case .octagon: return "Sekizgen"
        case .polygon: return "Çokgen"
        case .diamond: return "Elmas"
        case .plus: return "Artı"
        case .cross: return "Çarpı"
        case .ring: return "Halka"
        case .halfCircle: return "Yarım daire"
        case .arc: return "Yay"
        case .cloud: return "Bulut"
        case .lightning: return "Şimşek"
        case .bubble: return "Konuşma balonu"
        case .wave: return "Dalga çizgisi"
        case .bracket: return "Parantez"
        case .parallelogram: return "Paralelkenar"
        case .trapezoid: return "Yamuk"
        case .shield: return "Kalkan"
        case .drop: return "Damla"
        case .crescent: return "Hilal"
        case .chevron: return "Chevron"
        case .check: return "Onay işareti"
        case .play: return "Oynat"
        case .pin: return "Konum iğnesi"
        case .infinity: return "Sonsuzluk"
        case .tag: return "Etiket"
        case .eye: return "Göz"
        case .crosshair: return "Nişangâh"
        case .doubleChevron: return "Çift chevron"
        case .hudCorners: return "HUD köşeleri"
        case .scanFrame: return "Tarayıcı çerçevesi"
        case .cyberFrame: return "Siber çerçeve"
        case .ticket: return "Bilet"
        case .folded: return "Katlanmış köşe"
        case .badge: return "Rozet"
        case .ribbon: return "Şerit"
        case .flower: return "Çiçek"
        case .leaf: return "Yaprak"
        case .flame: return "Alev"
        case .crown: return "Taç"
        case .gear: return "Dişli"
        case .burst: return "Patlama"
        case .spiral: return "Spiral"
        case .zigzag: return "Zikzak"
        case .slash: return "Eğik şerit"
        case .doubleSlash: return "Çift eğik şerit"
        case .sawtooth: return "Testere dişi"
        case .stairs: return "Basamak"
        case .elegantHeart: return "Kalp (zarif)"
        case .doubleHeart: return "Çift kalp"
        case .brokenHeart: return "Kırık kalp"
        case .heartArrow: return "Okla kalp"
        case .heartBeat: return "Kalp atışı"
        case .sparkle: return "Kıvılcım"
        case .twinSparkle: return "Çift kıvılcım"
        case .sun: return "Güneş"
        case .moonStar: return "Ay ve yıldız"
        case .snowflake: return "Kar tanesi"
        case .compassStar: return "Pusula yıldızı"
        case .gem: return "Mücevher"
        case .lock: return "Kilit"
        case .power: return "Güç düğmesi"
        case .terminal: return "Terminal"
        case .wifi: return "Sinyal (Wi-Fi)"
        case .signalBars: return "Sinyal çubukları"
        case .barcode: return "Barkod"
        case .radar: return "Radar"
        case .target: return "Hedef"
        case .honeycomb: return "Petek"
        case .cutFrame: return "Kesik köşe çerçeve"
        case .circuit: return "Devre hattı"
        case .refresh: return "Yenile oku"
        case .curvedArrow: return "Kıvrık ok"
        case .flag: return "Bayrak"
        case .home: return "Ev"
        case .envelope: return "Zarf"
        }
    }

    // Sadece çizgi olarak çizilen (dolgusu olmayan) şekiller
    var isOpen: Bool {
        switch self {
        case .arc, .wave, .bracket, .infinity, .eye, .crosshair,
             .hudCorners, .scanFrame, .spiral, .zigzag,
             .heartBeat, .snowflake, .power, .terminal, .wifi, .radar, .target,
             .cutFrame, .circuit, .refresh, .curvedArrow:
            return true
        default:
            return false
        }
    }

    // Köşe yuvarlama kaydırıcısı gösterilen şekiller
    var hasCorner: Bool {
        switch self {
        case .rect, .triangle, .star, .arrow, .doubleArrow, .hexagon, .octagon,
             .polygon, .diamond, .plus, .cross, .bubble,
             .parallelogram, .trapezoid, .chevron, .check, .play, .tag,
             .doubleChevron, .cyberFrame, .folded, .ribbon, .crown, .gear,
             .burst, .slash, .doubleSlash, .stairs,
             .lock, .signalBars, .home, .envelope:
            return true
        default:
            return false
        }
    }

    // Yeni şekillerin BNNewShape id'si (eski şekiller için -1)
    var extraId: Int {
        return rawValue >= 22 ? rawValue - 22 : -1
    }

    // Çiçek, dişli, patlama, güneş: "köşe sayısı" (starPoints) alanını kullanır
    var usesPoints: Bool {
        return self == .flower || self == .gear || self == .burst || self == .sun
    }

    // Spiral, zigzag, testere, basamak, sinyal çubukları: "dalga sayısı" (waves) alanını kullanır
    var usesWaveCount: Bool {
        return self == .spiral || self == .zigzag || self == .sawtooth || self == .stairs
            || self == .signalBars
    }

    var category: BNShapeCategory {
        switch self {
        case .rect, .circle, .triangle, .hexagon, .octagon, .polygon, .diamond,
             .ring, .halfCircle, .plus, .cross, .parallelogram, .trapezoid,
             .shield, .drop, .crescent:
            return .temel
        case .heart, .elegantHeart, .doubleHeart, .brokenHeart, .heartArrow, .heartBeat:
            return .ask
        case .arrow, .doubleArrow, .chevron, .doubleChevron, .refresh, .curvedArrow:
            return .oklar
        case .hudCorners, .scanFrame, .cyberFrame, .ticket, .folded, .badge, .ribbon,
             .radar, .target, .cutFrame, .circuit, .honeycomb:
            return .cerceve
        case .star, .cloud, .lightning, .flower, .leaf, .flame, .crown, .gear, .burst,
             .spiral, .sparkle, .twinSparkle, .sun, .moonStar, .snowflake,
             .compassStar, .gem:
            return .doga
        case .bubble, .check, .play, .pin, .infinity, .tag, .eye, .crosshair,
             .lock, .power, .terminal, .wifi, .signalBars, .barcode, .flag, .home,
             .envelope:
            return .sembol
        case .line, .wave, .bracket, .arc, .zigzag, .slash, .doubleSlash,
             .sawtooth, .stairs:
            return .cizgiler
        }
    }
}

// Şekil kategorileri
enum BNShapeCategory: Int, CaseIterable {
    case temel, ask, oklar, cerceve, doga, sembol, cizgiler

    var name: String {
        switch self {
        case .temel: return "Temel"
        case .ask: return "Kalp ve aşk"
        case .oklar: return "Oklar"
        case .cerceve: return "Çerçeve / HUD"
        case .doga: return "Doğa ve parıltı"
        case .sembol: return "Teknoloji ve semboller"
        case .cizgiler: return "Çizgiler"
        }
    }

    var shapes: [BNShapeKind] {
        return BNShapeKind.allCases.filter { $0.category == self }
    }
}

// Şekil dolgu türü (Adım 1b-1)
enum BNFillKind: Int, CaseIterable {
    case none, solid, linear, radial

    var name: String {
        switch self {
        case .none: return "Yok"
        case .solid: return "Düz"
        case .linear: return "Gradyan"
        case .radial: return "Radyal"
        }
    }
}

enum BNBgKind { case solid, gradient, photo }

enum BNBlend: Int, CaseIterable {
    case normal, overlay, screen, multiply, plusLighter

    var name: String {
        switch self {
        case .normal: return "Normal"
        case .overlay: return "Overlay"
        case .screen: return "Screen"
        case .multiply: return "Multiply"
        case .plusLighter: return "Parlat"
        }
    }

    var mode: BlendMode {
        switch self {
        case .normal: return .normal
        case .overlay: return .overlay
        case .screen: return .screen
        case .multiply: return .multiply
        case .plusLighter: return .plusLighter
        }
    }
}

enum BNFonts {
    static let names = ["Sistem Kalın", "Avenir Heavy", "Futura Dar", "Impact", "Georgia Kalın", "Courier Kalın", "Marker Felt", "Copperplate"]
    static let ps = ["", "AvenirNext-Heavy", "Futura-CondensedExtraBold", "Impact", "Georgia-Bold", "Courier-Bold", "MarkerFelt-Wide", "Copperplate-Bold"]
}

func bnFont(_ idx: Int, _ size: Double) -> Font {
    if idx <= 0 || idx >= BNFonts.ps.count {
        return .system(size: CGFloat(size), weight: .black)
    }
    return .custom(BNFonts.ps[idx], size: CGFloat(size))
}

// Açıdan (derece) gradyan başlangıç/bitiş noktaları
func bnAnglePts(_ angle: Double) -> (UnitPoint, UnitPoint) {
    let r = angle * Double.pi / 180
    let s = UnitPoint(x: 0.5 - cos(r) / 2, y: 0.5 - sin(r) / 2)
    let e = UnitPoint(x: 0.5 + cos(r) / 2, y: 0.5 + sin(r) / 2)
    return (s, e)
}

extension View {
    func bnGlow(_ c: Color, _ g: Double) -> some View {
        self
            .shadow(color: c, radius: CGFloat(g * 0.35))
            .shadow(color: c, radius: CGFloat(g * 0.7))
            .shadow(color: c, radius: CGFloat(g))
    }

    @ViewBuilder
    func bnDropShadow(_ on: Bool, _ c: Color, _ blur: Double, _ x: Double, _ y: Double) -> some View {
        if on {
            self.shadow(color: c, radius: CGFloat(blur), x: CGFloat(x), y: CGFloat(y))
        } else {
            self
        }
    }
}

struct BNLayer: Identifiable {
    var id = UUID()
    var kind: BNKind
    var text = "Leswes"
    var fontIdx = 1
    var fontSize: Double = 220
    var italic = false
    var tracking: Double = 0
    var color: Color = .white
    var glowColor: Color = Color(red: 1, green: 0.1, blue: 0.2)
    var glow: Double = 40
    var opacity: Double = 1
    var x: Double = 0
    var y: Double = 0
    var rotation: Double = 0
    var shape: BNShapeKind = .rect
    var w: Double = 500
    var h: Double = 200
    var lineWidth: Double = 8
    var filled = false
    var image: UIImage? = nil
    var locked = false
    var outlineWidth: Double = 0
    var outlineColor: Color = .black
    var shadowOn = false
    var shadowColor: Color = .black
    var shadowBlur: Double = 20
    var shadowX: Double = 10
    var shadowY: Double = 10
    var blend: BNBlend = .normal
    var name = ""
    var hidden = false
    var gradOn = false
    var color2: Color = Color(red: 0.3, green: 0.6, blue: 1)
    // Şekil ek alanları (Adım 1a)
    var corner: Double = 28
    var starPoints: Int = 5
    var starInner: Double = 0.45
    var polySides: Int = 6
    var ringThick: Double = 0.25
    var arcSweep: Double = 240
    var waves: Int = 3
    var plusThick: Double = 0.3
    // Dolgu, çizgi, çevirme (Adım 1b-1)
    var fillKind: BNFillKind = .none
    var fillColor: Color = .white
    var fillColor2: Color = Color(red: 0.3, green: 0.6, blue: 1)
    var fillColor3: Color = Color(red: 1, green: 0.2, blue: 0.5)
    var fillStops: Int = 2
    var fillAngle: Double = 90
    var strokeOn = true
    var flipH = false
    var flipV = false
    // Foto ayarları ve filtreler (BannerFoto.swift)
    var photo = BNPhotoAdj()
}

struct BNPreset: Identifiable {
    var id: String { name }
    let name: String
    let bg1: Color
    let bg2: Color
    let text: Color
    let glow: Color

    static let all: [BNPreset] = [
        BNPreset(name: "Siyah-Kırmızı", bg1: Color(red: 0.02, green: 0.02, blue: 0.03), bg2: Color(red: 0.28, green: 0, blue: 0.04), text: .white, glow: Color(red: 1, green: 0.1, blue: 0.2)),
        BNPreset(name: "Siyah-Mavi", bg1: Color(red: 0.02, green: 0.02, blue: 0.03), bg2: Color(red: 0, green: 0.06, blue: 0.32), text: Color(red: 0.8, green: 0.95, blue: 1), glow: Color(red: 0, green: 0.5, blue: 1)),
        BNPreset(name: "Kırmızı-Mavi", bg1: Color(red: 0.3, green: 0, blue: 0.05), bg2: Color(red: 0, green: 0.05, blue: 0.35), text: .white, glow: Color(red: 1, green: 0.1, blue: 0.3)),
        BNPreset(name: "Mor-Pembe", bg1: Color(red: 0.08, green: 0, blue: 0.2), bg2: Color(red: 0.35, green: 0, blue: 0.35), text: .white, glow: Color(red: 1, green: 0.2, blue: 0.8)),
        BNPreset(name: "Turkuaz", bg1: Color(red: 0, green: 0.08, blue: 0.1), bg2: Color(red: 0, green: 0.02, blue: 0.05), text: .white, glow: Color(red: 0, green: 1, blue: 0.9)),
        BNPreset(name: "Yeşil Neon", bg1: Color(red: 0.01, green: 0.02, blue: 0.01), bg2: Color(red: 0, green: 0.12, blue: 0.03), text: Color(red: 0.8, green: 1, blue: 0.8), glow: Color(red: 0.1, green: 1, blue: 0.3)),
        BNPreset(name: "Altın", bg1: Color(red: 0.02, green: 0.02, blue: 0.02), bg2: Color(red: 0.2, green: 0.12, blue: 0), text: Color(red: 1, green: 0.95, blue: 0.7), glow: Color(red: 1, green: 0.7, blue: 0.1))
    ]
}

struct BNSnap {
    var layers: [BNLayer]
    var selected: UUID?
}

final class BNDoc: ObservableObject {
    @Published var size = CGSize(width: 1280, height: 720)
    @Published var bgKind: BNBgKind = .gradient
    @Published var bg1 = Color(red: 0.02, green: 0.02, blue: 0.03)
    @Published var bg2 = Color(red: 0.28, green: 0, blue: 0.04)
    @Published var angle: Double = 135
    @Published var bgImage: UIImage? = nil
    @Published var bgBlur: Double = 0
    @Published var bgDim: Double = 0.35
    @Published var grid = false
    @Published var transparent = false
    @Published var vignette: Double = 0
    @Published var scan: Double = 0
    @Published var layers: [BNLayer] = []
    @Published var selected: UUID? = nil
    @Published var canUndo = false
    @Published var canRedo = false

    private var undoStack: [BNSnap] = []
    private var redoStack: [BNSnap] = []
    private var lastKey: String? = nil
    private var lastTime = Date.distantPast

    init() {
        let t = BNLayer(kind: .text)
        layers = [t]
        selected = t.id
    }

    private func refreshFlags() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    func record(key: String? = nil) {
        let now = Date()
        if let k = key, k == lastKey, now.timeIntervalSince(lastTime) < 1.0 {
            lastTime = now
            return
        }
        lastKey = key
        lastTime = now
        undoStack.append(BNSnap(layers: layers, selected: selected))
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
        refreshFlags()
    }

    func undo() {
        guard let s = undoStack.popLast() else { return }
        redoStack.append(BNSnap(layers: layers, selected: selected))
        layers = s.layers
        selected = s.selected
        lastKey = nil
        refreshFlags()
    }

    func redo() {
        guard let s = redoStack.popLast() else { return }
        undoStack.append(BNSnap(layers: layers, selected: selected))
        layers = s.layers
        selected = s.selected
        lastKey = nil
        refreshFlags()
    }

    func index(_ id: UUID?) -> Int? {
        guard let id = id else { return nil }
        return layers.firstIndex { $0.id == id }
    }

    func addText() {
        record()
        var t = BNLayer(kind: .text)
        t.text = "Yazı"
        t.fontSize = 150
        if let f = layers.first(where: { $0.kind != .image }) {
            t.color = f.color
            t.glowColor = f.glowColor
        }
        layers.append(t)
        selected = t.id
    }

    func addShape() {
        record()
        var s = BNLayer(kind: .shape)
        s.w = 600
        s.h = 200
        if let f = layers.first(where: { $0.kind != .image }) {
            s.color = f.color
            s.fillColor = f.color
            s.glowColor = f.glowColor
        }
        layers.append(s)
        selected = s.id
    }

    func addImage(_ img: UIImage) {
        record()
        var l = BNLayer(kind: .image)
        l.image = img
        l.w = Double(min(size.width * 0.6, 900))
        l.glow = 0
        layers.append(l)
        selected = l.id
    }

    func delete(_ id: UUID) {
        record()
        layers.removeAll { $0.id == id }
        selected = layers.last?.id
    }

    func duplicate(_ id: UUID) {
        guard let i = index(id) else { return }
        record()
        var c = layers[i]
        c.id = UUID()
        c.locked = false
        c.x += 40
        c.y += 40
        layers.append(c)
        selected = c.id
    }

    func toFront(_ id: UUID) {
        guard let i = index(id), i < layers.count - 1 else { return }
        record()
        layers.swapAt(i, i + 1)
    }

    func toBack(_ id: UUID) {
        guard let i = index(id), i > 0 else { return }
        record()
        layers.swapAt(i, i - 1)
    }

    func moveToTop(_ id: UUID) {
        guard let i = index(id), i < layers.count - 1 else { return }
        record()
        let l = layers.remove(at: i)
        layers.append(l)
    }

    func moveToBottom(_ id: UUID) {
        guard let i = index(id), i > 0 else { return }
        record()
        let l = layers.remove(at: i)
        layers.insert(l, at: 0)
    }

    func apply(_ p: BNPreset) {
        record()
        bgKind = .gradient
        bg1 = p.bg1
        bg2 = p.bg2
        for i in layers.indices where layers[i].kind != .image {
            layers[i].color = p.text
            layers[i].glowColor = p.glow
        }
    }
}

struct BNGridShape: Shape {
    var step: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        var x: CGFloat = 0
        while x <= rect.width {
            p.move(to: CGPoint(x: x, y: 0))
            p.addLine(to: CGPoint(x: x, y: rect.height))
            x += step
        }
        var y: CGFloat = 0
        while y <= rect.height {
            p.move(to: CGPoint(x: 0, y: y))
            p.addLine(to: CGPoint(x: rect.width, y: y))
            y += step
        }
        return p
    }
}

struct BNScanShape: Shape {
    var step: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        var y: CGFloat = 0
        while y <= rect.height {
            p.move(to: CGPoint(x: 0, y: y))
            p.addLine(to: CGPoint(x: rect.width, y: y))
            y += step
        }
        return p
    }
}

struct BNBackground: View {
    @ObservedObject var doc: BNDoc

    var body: some View {
        Group {
            if doc.transparent {
                Color.clear
            } else {
                ZStack {
                    bgLayer
                    if doc.grid {
                        BNGridShape(step: 80)
                            .stroke(Color.white.opacity(0.12), lineWidth: 2)
                    }
                    if doc.vignette > 0 {
                        RadialGradient(
                            gradient: Gradient(colors: [Color.clear, Color.black.opacity(doc.vignette)]),
                            center: .center,
                            startRadius: min(doc.size.width, doc.size.height) * 0.25,
                            endRadius: max(doc.size.width, doc.size.height) * 0.75
                        )
                    }
                    if doc.scan > 0 {
                        BNScanShape(step: 6)
                            .stroke(Color.black.opacity(doc.scan), lineWidth: 2)
                    }
                }
            }
        }
        .frame(width: doc.size.width, height: doc.size.height)
        .clipped()
    }

    @ViewBuilder
    private var bgLayer: some View {
        switch doc.bgKind {
        case .solid:
            doc.bg1
        case .gradient:
            LinearGradient(colors: [doc.bg1, doc.bg2], startPoint: startPt, endPoint: endPt)
        case .photo:
            if let im = doc.bgImage {
                Image(uiImage: im)
                    .resizable()
                    .scaledToFill()
                    .frame(width: doc.size.width, height: doc.size.height)
                    .blur(radius: CGFloat(doc.bgBlur))
                    .clipped()
                    .overlay(Color.black.opacity(doc.bgDim))
            } else {
                doc.bg1
            }
        }
    }

    private var startPt: UnitPoint {
        return bnAnglePts(doc.angle).0
    }

    private var endPt: UnitPoint {
        return bnAnglePts(doc.angle).1
    }
}

struct BNLayerView: View {
    let l: BNLayer

    var body: some View {
        content
            .opacity(l.opacity)
            .rotationEffect(.degrees(l.rotation))
            .blendMode(l.blend.mode)
    }

    @ViewBuilder
    private var content: some View {
        switch l.kind {
        case .text:
            textView
        case .shape:
            shapeView
        case .image:
            if let im = l.image {
                photoView(im)
            }
        }
    }

    // Foto katmanı: ayarlar/filtre (BNPhotoFX), köşe yuvarlama, çerçeve, gölge
    @ViewBuilder
    private func photoView(_ im: UIImage) -> some View {
        let p = l.photo
        Image(uiImage: BNPhotoFX.render(im, p))
            .resizable()
            .scaledToFit()
            .frame(width: CGFloat(l.w))
            .clipShape(RoundedRectangle(cornerRadius: CGFloat(p.corner)))
            .overlay(photoFrame(p))
            .bnDropShadow(l.shadowOn, l.shadowColor, l.shadowBlur, l.shadowX, l.shadowY)
    }

    @ViewBuilder
    private func photoFrame(_ p: BNPhotoAdj) -> some View {
        if p.frameW > 0 {
            RoundedRectangle(cornerRadius: CGFloat(p.corner))
                .stroke(p.frameColor, lineWidth: CGFloat(p.frameW))
        } else {
            EmptyView()
        }
    }

    private func fx<V: View>(_ v: V) -> some View {
        v
            .bnGlow(l.glowColor, l.glow)
            .bnDropShadow(l.shadowOn, l.shadowColor, l.shadowBlur, l.shadowX, l.shadowY)
    }

    private var styledText: Text {
        let base = Text(l.text)
            .font(bnFont(l.fontIdx, l.fontSize))
            .kerning(CGFloat(l.tracking))
        return l.italic ? base.italic() : base
    }

    private func textCopy(_ c: Color) -> some View {
        styledText
            .foregroundColor(c)
            .multilineTextAlignment(.center)
            .fixedSize()
    }

    private var gradientText: some View {
        textCopy(.clear)
            .overlay(
                LinearGradient(colors: [l.color, l.color2], startPoint: .top, endPoint: .bottom)
                    .mask(textCopy(.black))
            )
    }

    @ViewBuilder
    private var fillText: some View {
        if l.gradOn {
            gradientText
        } else {
            textCopy(l.color)
        }
    }

    @ViewBuilder
    private var outlineCopies: some View {
        if l.outlineWidth > 0 {
            ForEach(0..<12, id: \.self) { i in
                textCopy(l.outlineColor)
                    .offset(x: CGFloat(l.outlineWidth) * CGFloat(cos(Double(i) * Double.pi / 6)),
                            y: CGFloat(l.outlineWidth) * CGFloat(sin(Double(i) * Double.pi / 6)))
            }
        }
    }

    private var textView: some View {
        fx(
            ZStack {
                outlineCopies
                fillText
            }
        )
    }

    private var strokeStyle: StrokeStyle {
        return StrokeStyle(lineWidth: CGFloat(l.lineWidth), lineCap: .round, lineJoin: .round)
    }

    // Dolgu gradyanı (2 veya 3 renk)
    private var fillGradient: Gradient {
        if l.fillStops >= 3 {
            return Gradient(colors: [l.fillColor, l.fillColor2, l.fillColor3])
        }
        return Gradient(colors: [l.fillColor, l.fillColor2])
    }

    private var linearFill: LinearGradient {
        let p = bnAnglePts(l.fillAngle)
        return LinearGradient(gradient: fillGradient, startPoint: p.0, endPoint: p.1)
    }

    private var radialFill: RadialGradient {
        return RadialGradient(
            gradient: fillGradient,
            center: .center,
            startRadius: 0,
            endRadius: CGFloat(max(l.w, l.h) / 2)
        )
    }

    @ViewBuilder
    private func fillView<S: Shape>(_ s: S, eo: Bool) -> some View {
        switch l.fillKind {
        case .none:
            EmptyView()
        case .solid:
            s.fill(l.fillColor, style: FillStyle(eoFill: eo))
        case .linear:
            s.fill(linearFill, style: FillStyle(eoFill: eo))
        case .radial:
            s.fill(radialFill, style: FillStyle(eoFill: eo))
        }
    }

    // Dolgu + çizgi aynı anda; dolgu yoksa çizgi her zaman çizilir
    @ViewBuilder
    private func shapeDraw<S: Shape>(_ s: S) -> some View {
        ZStack {
            fillView(s, eo: false)
            if l.fillKind == .none || l.strokeOn {
                s.stroke(l.color, style: strokeStyle)
            }
        }
    }

    @ViewBuilder
    private var ringView: some View {
        if l.fillKind == .none {
            BNRingShape(thick: CGFloat(l.ringThick))
                .fill(l.color, style: FillStyle(eoFill: true))
        } else {
            ZStack {
                fillView(BNRingShape(thick: CGFloat(l.ringThick)), eo: true)
                if l.strokeOn {
                    BNRingShape(thick: CGFloat(l.ringThick))
                        .stroke(l.color, style: strokeStyle)
                }
            }
        }
    }

    private func openLine<S: Shape>(_ s: S) -> some View {
        s.stroke(l.color, style: strokeStyle)
    }

    // Adım 1c/1d: yeni şekiller (BNNewShape). Açık olanlar sadece çizgi.
    private var extraCount: Int {
        return l.shape.usesWaveCount ? l.waves : l.starPoints
    }

    private var extraShapeValue: BNNewShape {
        return BNNewShape(id: l.shape.extraId, corner: CGFloat(l.corner),
                          count: extraCount, inner: CGFloat(l.starInner))
    }

    @ViewBuilder
    private var extraView: some View {
        if l.shape.isOpen {
            openLine(extraShapeValue)
        } else {
            shapeDraw(extraShapeValue)
        }
    }

    @ViewBuilder
    private var shapeCore: some View {
        switch l.shape {
        case .rect:
            shapeDraw(RoundedRectangle(cornerRadius: CGFloat(l.corner)))
        case .circle:
            shapeDraw(Ellipse())
        case .line:
            shapeDraw(Rectangle())
        case .triangle:
            shapeDraw(BNPolyShape(sides: 3, corner: CGFloat(l.corner)))
        case .star:
            shapeDraw(BNStarShape(points: l.starPoints, inner: CGFloat(l.starInner), corner: CGFloat(l.corner)))
        case .heart:
            shapeDraw(BNHeartShape())
        case .arrow:
            shapeDraw(BNArrowShape(double: false, corner: CGFloat(l.corner)))
        case .doubleArrow:
            shapeDraw(BNArrowShape(double: true, corner: CGFloat(l.corner)))
        case .hexagon:
            shapeDraw(BNPolyShape(sides: 6, corner: CGFloat(l.corner)))
        case .octagon:
            shapeDraw(BNPolyShape(sides: 8, corner: CGFloat(l.corner)))
        case .polygon:
            shapeDraw(BNPolyShape(sides: l.polySides, corner: CGFloat(l.corner)))
        case .diamond:
            shapeDraw(BNPolyShape(sides: 4, corner: CGFloat(l.corner)))
        case .plus:
            shapeDraw(BNPlusShape(cross: false, thick: CGFloat(l.plusThick), corner: CGFloat(l.corner)))
        case .cross:
            shapeDraw(BNPlusShape(cross: true, thick: CGFloat(l.plusThick), corner: CGFloat(l.corner)))
        case .ring:
            ringView
        case .halfCircle:
            shapeDraw(BNHalfCircleShape())
        case .arc:
            openLine(BNArcShape(sweep: l.arcSweep))
        case .cloud:
            shapeDraw(BNCloudShape())
        case .lightning:
            shapeDraw(BNLightningShape())
        case .bubble:
            shapeDraw(BNBubbleShape(corner: CGFloat(l.corner)))
        case .wave:
            openLine(BNWaveShape(waves: l.waves))
        case .bracket:
            openLine(BNBracketShape())
        default:
            extraView
        }
    }

    @ViewBuilder
    private var shapeView: some View {
        if l.shape == .line {
            fx(
                Capsule()
                    .fill(l.color)
                    .frame(width: CGFloat(l.w), height: CGFloat(l.lineWidth))
            )
        } else {
            fx(
                shapeCore
                    .frame(width: CGFloat(l.w), height: CGFloat(l.h))
                    .scaleEffect(x: l.flipH ? -1 : 1, y: l.flipV ? -1 : 1)
            )
        }
    }
}

struct BNCanvasContent: View {
    @ObservedObject var doc: BNDoc

    var body: some View {
        ZStack {
            BNBackground(doc: doc)
            ForEach(doc.layers) { l in
                if !l.hidden {
                    BNLayerView(l: l)
                        .position(x: doc.size.width / 2 + CGFloat(l.x),
                                  y: doc.size.height / 2 + CGFloat(l.y))
                }
            }
        }
        .frame(width: doc.size.width, height: doc.size.height)
        .clipped()
    }
}

func bnScaled(_ img: UIImage, maxSide: CGFloat) -> UIImage {
    let m = max(img.size.width, img.size.height)
    guard m > 0 else { return img }
    let sc = min(1, maxSide / m)
    let ns = CGSize(width: img.size.width * sc, height: img.size.height * sc)
    let f = UIGraphicsImageRendererFormat()
    f.scale = 1
    return UIGraphicsImageRenderer(size: ns, format: f).image { _ in
        img.draw(in: CGRect(origin: .zero, size: ns))
    }
}

enum BNExport {
    static func image(doc: BNDoc) -> UIImage? {
        let size = doc.size
        let host = UIHostingController(rootView: BNCanvasContent(doc: doc).ignoresSafeArea())
        host.view.frame = CGRect(x: -size.width - 200, y: 0, width: size.width, height: size.height)
        host.view.backgroundColor = .clear
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
        window?.addSubview(host.view)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = !doc.transparent
        let img = UIGraphicsImageRenderer(size: size, format: f).image { _ in
            host.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
        }
        host.view.removeFromSuperview()
        return img
    }

    static func pngURL(_ img: UIImage) -> URL? {
        guard let data = img.pngData() else { return nil }
        let name = "banner-\(Int(Date().timeIntervalSince1970)).png"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }
}
