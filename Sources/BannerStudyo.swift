import SwiftUI
import UIKit
import PhotosUI

func bnRow(_ title: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
    let shown = r.upperBound <= 1.5 ? "\(Int(v.wrappedValue * 100))%" : "\(Int(v.wrappedValue))"
    return VStack(alignment: .leading, spacing: 2) {
        Text("\(title): \(shown)").font(.caption)
        Slider(value: v, in: r)
    }
}

struct BNPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onPick: (UIImage) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var cfg = PHPickerConfiguration()
        cfg.filter = .images
        cfg.selectionLimit = 1
        let p = PHPickerViewController(configuration: cfg)
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coord { Coord(self) }

    final class Coord: NSObject, PHPickerViewControllerDelegate {
        let parent: BNPicker
        init(_ p: BNPicker) { parent = p }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.isPresented = false
            guard let prov = results.first?.itemProvider,
                  prov.canLoadObject(ofClass: UIImage.self) else { return }
            prov.loadObject(ofClass: UIImage.self) { obj, _ in
                if let img = obj as? UIImage {
                    DispatchQueue.main.async { self.parent.onPick(img) }
                }
            }
        }
    }
}

struct BNShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct BNLayerEditor: View {
    @ObservedObject var doc: BNDoc
    let layer: BNLayer

    private func b<T>(_ kp: WritableKeyPath<BNLayer, T>) -> Binding<T> {
        let fb = layer[keyPath: kp]
        let id = layer.id
        let key = id.uuidString + "-" + String(kp.hashValue)
        return Binding(
            get: {
                if let i = doc.layers.firstIndex(where: { $0.id == id }) {
                    return doc.layers[i][keyPath: kp]
                }
                return fb
            },
            set: { v in
                if let i = doc.layers.firstIndex(where: { $0.id == id }) {
                    doc.record(key: key)
                    doc.layers[i][keyPath: kp] = v
                }
            }
        )
    }

    // Int alanları kaydırıcıya Double olarak bağlar
    private func bi(_ kp: WritableKeyPath<BNLayer, Int>) -> Binding<Double> {
        let base = b(kp)
        return Binding(
            get: { Double(base.wrappedValue) },
            set: { base.wrappedValue = Int($0.rounded()) }
        )
    }

    private func center(x: Bool, y: Bool) {
        if let i = doc.layers.firstIndex(where: { $0.id == layer.id }) {
            doc.record()
            if x { doc.layers[i].x = 0 }
            if y { doc.layers[i].y = 0 }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Katman adı (isteğe bağlı)", text: b(\.name))
                .textFieldStyle(.roundedBorder)
            Toggle("Gizli (görünmez)", isOn: b(\.hidden))
            Toggle("Kilitli (sürüklenmez, değişmez)", isOn: b(\.locked))
            controls
                .disabled(layer.locked)
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(role: .destructive) { doc.delete(layer.id) } label: { Text("Sil") }
                    .buttonStyle(.bordered)
                Button { doc.duplicate(layer.id) } label: { Text("Çoğalt") }
                    .buttonStyle(.bordered)
                Button { doc.toFront(layer.id) } label: { Text("Öne") }
                    .buttonStyle(.bordered)
                Button { doc.toBack(layer.id) } label: { Text("Arkaya") }
                    .buttonStyle(.bordered)
            }
            HStack {
                Button { doc.moveToTop(layer.id) } label: { Text("En üst") }
                    .buttonStyle(.bordered)
                Button { doc.moveToBottom(layer.id) } label: { Text("En alt") }
                    .buttonStyle(.bordered)
                Button { center(x: true, y: true) } label: { Text("Ortala") }
                    .buttonStyle(.bordered)
            }
            HStack {
                Button { center(x: true, y: false) } label: { Text("Yatay ortala") }
                    .buttonStyle(.bordered)
                Button { center(x: false, y: true) } label: { Text("Dikey ortala") }
                    .buttonStyle(.bordered)
            }

            kindControls

            Toggle("Gölge", isOn: b(\.shadowOn))
            if layer.shadowOn {
                ColorPicker("Gölge rengi", selection: b(\.shadowColor))
                bnRow("Gölge bulanıklık", b(\.shadowBlur), 0...80)
                bnRow("Gölge yatay", b(\.shadowX), -80...80)
                bnRow("Gölge dikey", b(\.shadowY), -80...80)
            }

            Picker("Karışım modu", selection: b(\.blend)) {
                ForEach(BNBlend.allCases, id: \.self) { m in
                    Text(m.name).tag(m)
                }
            }
            .pickerStyle(.menu)

            bnRow("Saydamlık", b(\.opacity), 0.05...1)
            bnRow("Döndür", b(\.rotation), -180...180)
        }
    }

    @ViewBuilder
    private var kindControls: some View {
        switch layer.kind {
        case .text:
            textControls
        case .shape:
            shapeControls
        case .image:
            bnRow("Genişlik", b(\.w), 50...2000)
        }
    }

    private var textControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextEditor(text: b(\.text))
                .frame(height: 70)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.5)))
            Picker("Font", selection: b(\.fontIdx)) {
                ForEach(0..<BNFonts.names.count, id: \.self) { i in
                    Text(BNFonts.names[i]).tag(i)
                }
            }
            .pickerStyle(.menu)
            bnRow("Boyut", b(\.fontSize), 20...700)
            bnRow("Harf aralığı", b(\.tracking), -10...60)
            Toggle("İtalik", isOn: b(\.italic))
            ColorPicker("Yazı rengi", selection: b(\.color))
            Toggle("Gradyan yazı rengi", isOn: b(\.gradOn))
            if layer.gradOn {
                ColorPicker("Yazı rengi 2 (alt)", selection: b(\.color2))
            }
            bnRow("Dış çizgi", b(\.outlineWidth), 0...30)
            if layer.outlineWidth > 0 {
                ColorPicker("Çizgi rengi", selection: b(\.outlineColor))
            }
            ColorPicker("Parlama rengi", selection: b(\.glowColor))
            bnRow("Parlama", b(\.glow), 0...120)
        }
    }

    // Çizgi (kontur) ayarları görünsün mü?
    private var strokeShown: Bool {
        return layer.shape == .line
            || layer.shape.isOpen
            || layer.fillKind == .none
            || layer.strokeOn
    }

    private var strokeLabel: String {
        return layer.fillKind == .none ? "Renk" : "Çizgi rengi"
    }

    private var showLineWidth: Bool {
        if layer.shape == .ring && layer.fillKind == .none { return false }
        return strokeShown
    }

    private var shapeControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Şekil")
                Spacer()
                Picker("Şekil", selection: b(\.shape)) {
                    ForEach(BNShapeKind.allCases, id: \.self) { k in
                        Text(k.name).tag(k)
                    }
                }
                .pickerStyle(.menu)
            }
            bnRow("Genişlik", b(\.w), 20...1800)
            if layer.shape != .line {
                bnRow("Yükseklik", b(\.h), 20...1800)
            }
            shapeFill
            shapeExtras
            if showLineWidth {
                bnRow("Çizgi kalınlığı", b(\.lineWidth), 2...60)
            }
            if strokeShown {
                ColorPicker(strokeLabel, selection: b(\.color))
            }
            ColorPicker("Parlama rengi", selection: b(\.glowColor))
            bnRow("Parlama", b(\.glow), 0...120)
        }
    }

    private var threeColors: Binding<Bool> {
        let base = b(\.fillStops)
        return Binding(
            get: { base.wrappedValue >= 3 },
            set: { base.wrappedValue = $0 ? 3 : 2 }
        )
    }

    @ViewBuilder
    private var shapeFill: some View {
        if layer.shape != .line && !layer.shape.isOpen {
            fillControls
        }
        if layer.shape != .line {
            Toggle("Yatay çevir", isOn: b(\.flipH))
            Toggle("Dikey çevir", isOn: b(\.flipV))
        }
    }

    private var fillControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Dolgu").font(.caption)
            Picker("Dolgu", selection: b(\.fillKind)) {
                ForEach(BNFillKind.allCases, id: \.self) { k in
                    Text(k.name).tag(k)
                }
            }
            .pickerStyle(.segmented)
            if layer.fillKind != .none {
                fillColors
                Toggle("Çizgi de çiz", isOn: b(\.strokeOn))
            }
        }
    }

    @ViewBuilder
    private var fillColors: some View {
        ColorPicker("Dolgu rengi", selection: b(\.fillColor))
        if layer.fillKind == .linear || layer.fillKind == .radial {
            ColorPicker("Dolgu rengi 2", selection: b(\.fillColor2))
            Toggle("3 renk", isOn: threeColors)
            if layer.fillStops >= 3 {
                ColorPicker("Dolgu rengi 3", selection: b(\.fillColor3))
            }
        }
        if layer.fillKind == .linear {
            bnRow("Dolgu açısı", b(\.fillAngle), 0...360)
        }
    }

    @ViewBuilder
    private var shapeExtras: some View {
        if layer.shape.hasCorner {
            bnRow("Köşe yuvarlama", b(\.corner), 0...300)
        }
        if layer.shape == .star {
            bnRow("Köşe sayısı", bi(\.starPoints), 3...12)
            bnRow("İç yarıçap", b(\.starInner), 0.1...0.95)
        }
        if layer.shape == .polygon {
            bnRow("Kenar sayısı", bi(\.polySides), 3...12)
        }
        if layer.shape == .ring {
            bnRow("Halka kalınlığı", b(\.ringThick), 0.05...0.9)
        }
        if layer.shape == .arc {
            bnRow("Yay açısı", b(\.arcSweep), 30...330)
        }
        if layer.shape == .wave {
            bnRow("Dalga sayısı", bi(\.waves), 1...12)
        }
        if layer.shape == .plus || layer.shape == .cross {
            bnRow("Kol kalınlığı", b(\.plusThick), 0.1...0.9)
        }
    }
}

struct BannerStudyoView: View {
    @StateObject private var doc = BNDoc()
    @State private var tab = 0
    @State private var showPicker = false
    @State private var pickBg = false
    @State private var showShare = false
    @State private var showProjects = false
    @State private var saveMsg = ""
    @State private var shareItems: [Any] = []
    @State private var dragStart: CGPoint? = nil
    @State private var pinchA: Double? = nil
    @State private var pinchB: Double? = nil
    @State private var rotBase: Double? = nil

    private let sizes: [(String, CGSize)] = [
        ("Yatay 16:9 (YouTube) 1280x720", CGSize(width: 1280, height: 720)),
        ("Full HD 1920x1080", CGSize(width: 1920, height: 1080)),
        ("Geniş 3:1 (X başlık, kapak) 1500x500", CGSize(width: 1500, height: 500)),
        ("Kare 1:1 1080x1080", CGSize(width: 1080, height: 1080)),
        ("Dikey 4:5 1080x1350", CGSize(width: 1080, height: 1350)),
        ("Story 9:16 1080x1920", CGSize(width: 1080, height: 1920)),
        ("YouTube kanal kapağı 2560x1440", CGSize(width: 2560, height: 1440)),
        ("X gönderi 16:9 1600x900", CGSize(width: 1600, height: 900)),
        ("Discord sunucu afişi 960x540", CGSize(width: 960, height: 540)),
        ("Discord profil afişi 680x240", CGSize(width: 680, height: 240))
    ]

    var body: some View {
        VStack(spacing: 8) {
            header
            if !saveMsg.isEmpty {
                Text(saveMsg).font(.caption).foregroundColor(.green)
            }
            preview
            Picker("", selection: $tab) {
                Text("Katmanlar").tag(0)
                Text("Arka plan").tag(1)
                Text("Boyut").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if tab == 0 {
                        layersTab
                    } else if tab == 1 {
                        bgTab
                    } else {
                        sizeTab
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
        }
        .sheet(isPresented: $showPicker) {
            BNPicker(isPresented: $showPicker) { img in
                let small = bnScaled(img, maxSide: 2200)
                if pickBg {
                    doc.bgImage = small
                    doc.bgKind = .photo
                } else {
                    doc.addImage(small)
                }
            }
        }
        .background(
            Color.clear.sheet(isPresented: $showShare) {
                if !shareItems.isEmpty {
                    BNShareSheet(items: shareItems)
                }
            }
        )
        .background(
            Color.clear.sheet(isPresented: $showProjects) {
                BNProjectsSheet(doc: doc)
            }
        )
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text("Banner Stüdyosu")
                .font(.headline)
                .lineLimit(1)
            Spacer()
            Button { showProjects = true } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(.bordered)
            Button { doc.undo() } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .buttonStyle(.bordered)
            .disabled(!doc.canUndo)
            Button { doc.redo() } label: {
                Image(systemName: "arrow.uturn.forward")
            }
            .buttonStyle(.bordered)
            .disabled(!doc.canRedo)
            Button {
                if let im = BNExport.image(doc: doc) {
                    UIImageWriteToSavedPhotosAlbum(im, nil, nil, nil)
                    saveMsg = "Fotoğraflara kaydedildi"
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { saveMsg = "" }
                }
            } label: {
                Image(systemName: "square.and.arrow.down")
            }
            .buttonStyle(.bordered)
            Button {
                if let im = BNExport.image(doc: doc) {
                    if doc.transparent, let u = BNExport.pngURL(im) {
                        shareItems = [u]
                    } else {
                        shareItems = [im]
                    }
                    showShare = true
                }
            } label: {
                Image(systemName: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private func clampD(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        return min(hi, max(lo, v))
    }

    private func normAngle(_ v: Double) -> Double {
        var r = (v + 180).truncatingRemainder(dividingBy: 360)
        if r < 0 { r += 360 }
        return r - 180
    }

    private func applyPinch(_ m: Double) {
        guard let i = doc.index(doc.selected), !doc.layers[i].locked else { return }
        if pinchA == nil {
            doc.record()
            switch doc.layers[i].kind {
            case .text:
                pinchA = doc.layers[i].fontSize
            case .shape:
                pinchA = doc.layers[i].w
                pinchB = doc.layers[i].h
            case .image:
                pinchA = doc.layers[i].w
            }
        }
        guard let a = pinchA else { return }
        switch doc.layers[i].kind {
        case .text:
            doc.layers[i].fontSize = clampD(a * m, 20, 700)
        case .shape:
            doc.layers[i].w = clampD(a * m, 20, 1800)
            if doc.layers[i].shape != .line, let bb = pinchB {
                doc.layers[i].h = clampD(bb * m, 20, 1800)
            }
        case .image:
            doc.layers[i].w = clampD(a * m, 50, 2000)
        }
    }

    private func applyRotate(_ deg: Double) {
        guard let i = doc.index(doc.selected), !doc.layers[i].locked else { return }
        if rotBase == nil {
            doc.record()
            rotBase = doc.layers[i].rotation
        }
        if let base = rotBase {
            doc.layers[i].rotation = normAngle(base + deg)
        }
    }

    private var preview: some View {
        GeometryReader { g in
            let s = min(g.size.width / doc.size.width, g.size.height / doc.size.height)
            ZStack {
                BNCanvasContent(doc: doc)
                    .scaleEffect(s)
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { v in
                        guard let i = doc.index(doc.selected), !doc.layers[i].locked else { return }
                        if dragStart == nil {
                            doc.record()
                            dragStart = CGPoint(x: CGFloat(doc.layers[i].x), y: CGFloat(doc.layers[i].y))
                        }
                        if let st = dragStart {
                            doc.layers[i].x = Double(st.x + v.translation.width / s)
                            doc.layers[i].y = Double(st.y + v.translation.height / s)
                        }
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .simultaneousGesture(
                MagnificationGesture()
                    .onChanged { m in applyPinch(Double(m)) }
                    .onEnded { _ in
                        pinchA = nil
                        pinchB = nil
                    }
            )
            .simultaneousGesture(
                RotationGesture()
                    .onChanged { a in applyRotate(a.degrees) }
                    .onEnded { _ in rotBase = nil }
            )
        }
        .frame(height: 260)
        .background(Color.gray.opacity(0.25))
    }

    private func chipName(_ l: BNLayer) -> String {
        let lock = l.locked ? "🔒 " : ""
        let eye = l.hidden ? "🚫 " : ""
        if !l.name.isEmpty {
            return lock + eye + String(l.name.prefix(12))
        }
        switch l.kind {
        case .text: return lock + eye + "Aa " + String(l.text.prefix(8))
        case .shape: return lock + eye + String(l.shape.name.prefix(12))
        case .image: return lock + eye + "Foto"
        }
    }

    private var layersTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { doc.addText() } label: { Text("+ Yazı") }
                    .buttonStyle(.bordered)
                Button { doc.addShape() } label: { Text("+ Şekil") }
                    .buttonStyle(.bordered)
                Button {
                    pickBg = false
                    showPicker = true
                } label: { Text("+ Foto") }
                    .buttonStyle(.bordered)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(doc.layers) { l in
                        Button { doc.selected = l.id } label: {
                            Text(chipName(l))
                                .font(.caption)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(doc.selected == l.id ? Color.accentColor : Color.gray.opacity(0.3))
                                .foregroundColor(doc.selected == l.id ? Color.white : Color.primary)
                                .cornerRadius(8)
                        }
                    }
                }
            }
            if let sel = doc.layers.first(where: { $0.id == doc.selected }) {
                Text("Önizlemede: tek parmak taşır, iki parmak büyütür/küçültür ve döndürür.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                BNLayerEditor(doc: doc, layer: sel)
            } else {
                Text("Bir katman seç veya ekle.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var bgTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Şeffaf zemin (PNG)", isOn: $doc.transparent)
            Text("Hazır neon renkler").font(.caption)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(BNPreset.all) { p in
                        Button { doc.apply(p) } label: {
                            Text(p.name)
                                .font(.caption)
                                .padding(8)
                                .background(LinearGradient(colors: [p.bg1, p.bg2], startPoint: .leading, endPoint: .trailing))
                                .foregroundColor(p.glow)
                                .cornerRadius(8)
                        }
                    }
                }
            }
            Picker("Tür", selection: $doc.bgKind) {
                Text("Düz").tag(BNBgKind.solid)
                Text("Gradyan").tag(BNBgKind.gradient)
                Text("Foto").tag(BNBgKind.photo)
            }
            .pickerStyle(.segmented)
            ColorPicker("Renk 1", selection: $doc.bg1)
            if doc.bgKind == .gradient {
                ColorPicker("Renk 2", selection: $doc.bg2)
                bnRow("Açı", $doc.angle, 0...360)
            }
            if doc.bgKind == .photo {
                Button {
                    pickBg = true
                    showPicker = true
                } label: { Text("Arka plan fotosu seç") }
                    .buttonStyle(.bordered)
                bnRow("Bulanıklık", $doc.bgBlur, 0...40)
                bnRow("Karartma", $doc.bgDim, 0...0.9)
            }
            Toggle("Izgara deseni", isOn: $doc.grid)
            bnRow("Vinyet", $doc.vignette, 0...0.9)
            bnRow("Tarama çizgisi", $doc.scan, 0...0.5)
        }
    }

    private var sizeTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Çıktı: \(Int(doc.size.width)) x \(Int(doc.size.height)) px")
                .font(.caption)
            ForEach(0..<sizes.count, id: \.self) { i in
                Button { doc.size = sizes[i].1 } label: {
                    HStack {
                        Text(sizes[i].0)
                        Spacer()
                        if doc.size == sizes[i].1 { Text("✓") }
                    }
                }
                .buttonStyle(.bordered)
            }
        }
    }
}
