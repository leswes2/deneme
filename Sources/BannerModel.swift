import SwiftUI
import UIKit

enum BNKind { case text, shape, image }
enum BNShapeKind { case rect, circle, line }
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
        let r = doc.angle * Double.pi / 180
        return UnitPoint(x: 0.5 - cos(r) / 2, y: 0.5 - sin(r) / 2)
    }

    private var endPt: UnitPoint {
        let r = doc.angle * Double.pi / 180
        return UnitPoint(x: 0.5 + cos(r) / 2, y: 0.5 + sin(r) / 2)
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
                Image(uiImage: im)
                    .resizable()
                    .scaledToFit()
                    .frame(width: CGFloat(l.w))
                    .bnDropShadow(l.shadowOn, l.shadowColor, l.shadowBlur, l.shadowX, l.shadowY)
            }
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

    @ViewBuilder
    private func outline<S: Shape>(_ s: S) -> some View {
        if l.filled {
            s.fill(l.color)
        } else {
            s.stroke(l.color, lineWidth: CGFloat(l.lineWidth))
        }
    }

    @ViewBuilder
    private var shapeView: some View {
        switch l.shape {
        case .rect:
            fx(
                outline(RoundedRectangle(cornerRadius: 28))
                    .frame(width: CGFloat(l.w), height: CGFloat(l.h))
            )
        case .circle:
            fx(
                outline(Ellipse())
                    .frame(width: CGFloat(l.w), height: CGFloat(l.h))
            )
        case .line:
            fx(
                Capsule()
                    .fill(l.color)
                    .frame(width: CGFloat(l.w), height: CGFloat(l.lineWidth))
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
