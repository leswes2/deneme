// Sources/LeswesBannerKayit.swift
import SwiftUI
import UIKit

struct BNColorC: Codable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    init(_ c: Color) {
        var rr: CGFloat = 0
        var gg: CGFloat = 0
        var bb: CGFloat = 0
        var aa: CGFloat = 0
        UIColor(c).getRed(&rr, green: &gg, blue: &bb, alpha: &aa)
        r = Double(rr)
        g = Double(gg)
        b = Double(bb)
        a = Double(aa)
    }

    var color: Color {
        Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

// Foto ayarları ve filtreler (hepsi BNLayerC içinde opsiyonel, eski kayıtlar açılır)
struct BNPhotoC: Codable {
    var brightness: Double
    var contrast: Double
    var saturation: Double
    var sharpness: Double
    var exposure: Double
    var warmth: Double
    var shadows: Double
    var highlights: Double
    var filter: Int
    var filterAmount: Double
    var cropL: Double
    var cropR: Double
    var cropT: Double
    var cropB: Double
    var rot90: Int
    var flipH: Bool
    var flipV: Bool
    var corner: Double
    var frameW: Double
    var frameColor: BNColorC

    init(_ a: BNPhotoAdj) {
        brightness = a.brightness
        contrast = a.contrast
        saturation = a.saturation
        sharpness = a.sharpness
        exposure = a.exposure
        warmth = a.warmth
        shadows = a.shadows
        highlights = a.highlights
        filter = a.filter.rawValue
        filterAmount = a.filterAmount
        cropL = a.cropL
        cropR = a.cropR
        cropT = a.cropT
        cropB = a.cropB
        rot90 = a.rot90
        flipH = a.flipH
        flipV = a.flipV
        corner = a.corner
        frameW = a.frameW
        frameColor = BNColorC(a.frameColor)
    }

    func make() -> BNPhotoAdj {
        var a = BNPhotoAdj()
        a.brightness = brightness
        a.contrast = contrast
        a.saturation = saturation
        a.sharpness = sharpness
        a.exposure = exposure
        a.warmth = warmth
        a.shadows = shadows
        a.highlights = highlights
        a.filter = BNFilter(rawValue: filter) ?? .none
        a.filterAmount = filterAmount
        a.cropL = cropL
        a.cropR = cropR
        a.cropT = cropT
        a.cropB = cropB
        a.rot90 = rot90
        a.flipH = flipH
        a.flipV = flipV
        a.corner = corner
        a.frameW = frameW
        a.frameColor = frameColor.color
        return a
    }
}

struct BNLayerC: Codable {
    var kind: Int
    var text: String
    var fontIdx: Int
    var fontSize: Double
    var italic: Bool
    var tracking: Double
    var color: BNColorC
    var glowColor: BNColorC
    var glow: Double
    var opacity: Double
    var x: Double
    var y: Double
    var rotation: Double
    var shape: Int
    var w: Double
    var h: Double
    var lineWidth: Double
    var filled: Bool
    var image: Data?
    var locked: Bool
    var outlineWidth: Double
    var outlineColor: BNColorC
    var shadowOn: Bool
    var shadowColor: BNColorC
    var shadowBlur: Double
    var shadowX: Double
    var shadowY: Double
    var blend: Int
    var name: String?
    var hidden: Bool?
    var gradOn: Bool?
    var color2: BNColorC?
    // Adım 1a (hepsi opsiyonel, eski kayıtlar açılır)
    var corner: Double?
    var starPoints: Int?
    var starInner: Double?
    var polySides: Int?
    var ringThick: Double?
    var arcSweep: Double?
    var waves: Int?
    var plusThick: Double?
    // Adım 1b-1 (hepsi opsiyonel)
    var fillKind: Int?
    var fillColor: BNColorC?
    var fillColor2: BNColorC?
    var fillColor3: BNColorC?
    var fillStops: Int?
    var fillAngle: Double?
    var strokeOn: Bool?
    var flipH: Bool?
    var flipV: Bool?
    // Foto ayarları (opsiyonel)
    var photoJ: BNPhotoC?

    init(_ l: BNLayer) {
        switch l.kind {
        case .text: kind = 0
        case .shape: kind = 1
        case .image: kind = 2
        }
        text = l.text
        fontIdx = l.fontIdx
        fontSize = l.fontSize
        italic = l.italic
        tracking = l.tracking
        color = BNColorC(l.color)
        glowColor = BNColorC(l.glowColor)
        glow = l.glow
        opacity = l.opacity
        x = l.x
        y = l.y
        rotation = l.rotation
        shape = l.shape.rawValue
        w = l.w
        h = l.h
        lineWidth = l.lineWidth
        filled = l.filled
        image = l.image?.pngData()
        locked = l.locked
        outlineWidth = l.outlineWidth
        outlineColor = BNColorC(l.outlineColor)
        shadowOn = l.shadowOn
        shadowColor = BNColorC(l.shadowColor)
        shadowBlur = l.shadowBlur
        shadowX = l.shadowX
        shadowY = l.shadowY
        blend = l.blend.rawValue
        name = l.name
        hidden = l.hidden
        gradOn = l.gradOn
        color2 = BNColorC(l.color2)
        corner = l.corner
        starPoints = l.starPoints
        starInner = l.starInner
        polySides = l.polySides
        ringThick = l.ringThick
        arcSweep = l.arcSweep
        waves = l.waves
        plusThick = l.plusThick
        fillKind = l.fillKind.rawValue
        fillColor = BNColorC(l.fillColor)
        fillColor2 = BNColorC(l.fillColor2)
        fillColor3 = BNColorC(l.fillColor3)
        fillStops = l.fillStops
        fillAngle = l.fillAngle
        strokeOn = l.strokeOn
        flipH = l.flipH
        flipV = l.flipV
        photoJ = BNPhotoC(l.photo)
    }

    // Dolgu alanlarını yükler; eski kayıtlarda filled == true ise düz dolguya çevirir
    private func loadFill(into l: inout BNLayer) {
        if let fk = fillKind {
            l.fillKind = BNFillKind(rawValue: fk) ?? .none
            l.fillColor = fillColor?.color ?? color.color
            l.strokeOn = strokeOn ?? true
        } else if filled {
            l.fillKind = .solid
            l.fillColor = color.color
            l.strokeOn = false
        } else {
            l.fillKind = .none
            l.fillColor = color.color
            l.strokeOn = true
        }
        if let c2 = fillColor2 {
            l.fillColor2 = c2.color
        }
        if let c3 = fillColor3 {
            l.fillColor3 = c3.color
        }
        l.fillStops = fillStops ?? 2
        l.fillAngle = fillAngle ?? 90
        l.flipH = flipH ?? false
        l.flipV = flipV ?? false
    }

    func make() -> BNLayer {
        let k: BNKind = kind == 1 ? .shape : (kind == 2 ? .image : .text)
        var l = BNLayer(kind: k)
        l.text = text
        l.fontIdx = fontIdx
        l.fontSize = fontSize
        l.italic = italic
        l.tracking = tracking
        l.color = color.color
        l.glowColor = glowColor.color
        l.glow = glow
        l.opacity = opacity
        l.x = x
        l.y = y
        l.rotation = rotation
        l.shape = BNShapeKind(rawValue: shape) ?? .rect
        l.w = w
        l.h = h
        l.lineWidth = lineWidth
        l.filled = filled
        if let d = image {
            l.image = UIImage(data: d)
        }
        l.locked = locked
        l.outlineWidth = outlineWidth
        l.outlineColor = outlineColor.color
        l.shadowOn = shadowOn
        l.shadowColor = shadowColor.color
        l.shadowBlur = shadowBlur
        l.shadowX = shadowX
        l.shadowY = shadowY
        l.blend = BNBlend(rawValue: blend) ?? .normal
        l.name = name ?? ""
        l.hidden = hidden ?? false
        l.gradOn = gradOn ?? false
        if let c2 = color2 {
            l.color2 = c2.color
        }
        l.corner = corner ?? 28
        l.starPoints = starPoints ?? 5
        l.starInner = starInner ?? 0.45
        l.polySides = polySides ?? 6
        l.ringThick = ringThick ?? 0.25
        l.arcSweep = arcSweep ?? 240
        l.waves = waves ?? 3
        l.plusThick = plusThick ?? 0.3
        loadFill(into: &l)
        if let pj = photoJ {
            l.photo = pj.make()
        }
        return l
    }
}

struct BNProjectC: Codable {
    var w: Double
    var h: Double
    var bgKind: Int
    var bg1: BNColorC
    var bg2: BNColorC
    var angle: Double
    var bgImage: Data?
    var bgBlur: Double
    var bgDim: Double
    var grid: Bool
    var transparent: Bool
    var vignette: Double
    var scan: Double
    var layers: [BNLayerC]

    init(doc: BNDoc) {
        w = Double(doc.size.width)
        h = Double(doc.size.height)
        switch doc.bgKind {
        case .solid: bgKind = 0
        case .gradient: bgKind = 1
        case .photo: bgKind = 2
        }
        bg1 = BNColorC(doc.bg1)
        bg2 = BNColorC(doc.bg2)
        angle = doc.angle
        bgImage = doc.bgImage?.jpegData(compressionQuality: 0.9)
        bgBlur = doc.bgBlur
        bgDim = doc.bgDim
        grid = doc.grid
        transparent = doc.transparent
        vignette = doc.vignette
        scan = doc.scan
        layers = doc.layers.map { BNLayerC($0) }
    }
}

extension BNDoc {
    func loadProject(_ p: BNProjectC) {
        record()
        size = CGSize(width: p.w, height: p.h)
        bgKind = p.bgKind == 0 ? .solid : (p.bgKind == 1 ? .gradient : .photo)
        bg1 = p.bg1.color
        bg2 = p.bg2.color
        angle = p.angle
        if let d = p.bgImage {
            bgImage = UIImage(data: d)
        } else {
            bgImage = nil
        }
        bgBlur = p.bgBlur
        bgDim = p.bgDim
        grid = p.grid
        transparent = p.transparent
        vignette = p.vignette
        scan = p.scan
        layers = p.layers.map { $0.make() }
        selected = layers.last?.id
    }
}

struct BNProjectInfo: Identifiable {
    var id: String { url.path }
    let url: URL
    let name: String
    let date: Date

    var dateText: String {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f.string(from: date)
    }
}

enum BNStore {
    static var dir: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("BannerProjeleri", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func cleanName(_ s: String) -> String {
        var n = s.trimmingCharacters(in: .whitespacesAndNewlines)
        for ch in ["/", "\\", ":", "?", "*", "\"", "<", ">", "|"] {
            n = n.replacingOccurrences(of: ch, with: "-")
        }
        if n.isEmpty {
            n = "Proje-\(Int(Date().timeIntervalSince1970))"
        }
        return n
    }

    static func save(doc: BNDoc, name: String) -> Bool {
        let url = dir.appendingPathComponent(cleanName(name) + ".json")
        do {
            let data = try JSONEncoder().encode(BNProjectC(doc: doc))
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func list() -> [BNProjectInfo] {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return [] }
        var out: [BNProjectInfo] = []
        for u in files where u.pathExtension == "json" {
            let d = (try? u.resourceValues(forKeys: Set(keys)))?.contentModificationDate ?? Date.distantPast
            out.append(BNProjectInfo(url: u, name: u.deletingPathExtension().lastPathComponent, date: d))
        }
        return out.sorted { $0.date > $1.date }
    }

    static func load(_ url: URL) -> BNProjectC? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(BNProjectC.self, from: data)
    }

    static func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
    }
}

struct BNProjectsSheet: View {
    @ObservedObject var doc: BNDoc
    @Environment(\.presentationMode) private var pm
    @State private var name = ""
    @State private var items: [BNProjectInfo] = []
    @State private var msg = ""

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Şu anki tasarımı kaydet")) {
                    TextField("Proje adı", text: $name)
                    Button("Kaydet") {
                        if BNStore.save(doc: doc, name: name) {
                            msg = "Kaydedildi."
                            name = ""
                        } else {
                            msg = "Kaydedilemedi."
                        }
                        items = BNStore.list()
                    }
                    if !msg.isEmpty {
                        Text(msg).font(.caption).foregroundColor(.secondary)
                    }
                }
                Section(header: Text("Kayıtlı projeler")) {
                    if items.isEmpty {
                        Text("Kayıtlı proje yok.").foregroundColor(.secondary)
                    }
                    ForEach(items) { it in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(it.name)
                                Text(it.dateText).font(.caption2).foregroundColor(.secondary)
                            }
                            Spacer()
                            Button("Aç") {
                                if let p = BNStore.load(it.url) {
                                    doc.loadProject(p)
                                    pm.wrappedValue.dismiss()
                                } else {
                                    msg = "Açılamadı."
                                }
                            }
                            .buttonStyle(.borderless)
                            Button("Sil") {
                                BNStore.delete(it.url)
                                items = BNStore.list()
                            }
                            .buttonStyle(.borderless)
                            .foregroundColor(.red)
                        }
                    }
                }
            }
            .navigationTitle("Projeler")
            .navigationBarItems(trailing: Button("Kapat") { pm.wrappedValue.dismiss() })
        }
        .onAppear { items = BNStore.list() }
    }
}
