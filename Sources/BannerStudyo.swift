import SwiftUI
import UIKit
import PhotosUI

func bnRow(_ title: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        Text("\(title): \(Int(v.wrappedValue))").font(.caption)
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
        return Binding(
            get: {
                if let i = doc.layers.firstIndex(where: { $0.id == id }) {
                    return doc.layers[i][keyPath: kp]
                }
                return fb
            },
            set: { v in
                if let i = doc.layers.firstIndex(where: { $0.id == id }) {
                    doc.layers[i][keyPath: kp] = v
                }
            }
        )
    }

    var body: some View {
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

            switch layer.kind {
            case .text:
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
                ColorPicker("Parlama rengi", selection: b(\.glowColor))
                bnRow("Parlama", b(\.glow), 0...120)
            case .shape:
                Picker("Şekil", selection: b(\.shape)) {
                    Text("Dikdörtgen").tag(BNShapeKind.rect)
                    Text("Elips").tag(BNShapeKind.circle)
                    Text("Çizgi").tag(BNShapeKind.line)
                }
                .pickerStyle(.segmented)
                bnRow("Genişlik", b(\.w), 20...1800)
                if layer.shape != .line {
                    bnRow("Yükseklik", b(\.h), 20...1800)
                    Toggle("Dolgulu", isOn: b(\.filled))
                }
                bnRow("Çizgi kalınlığı", b(\.lineWidth), 2...60)
                ColorPicker("Renk", selection: b(\.color))
                ColorPicker("Parlama rengi", selection: b(\.glowColor))
                bnRow("Parlama", b(\.glow), 0...120)
            case .image:
                bnRow("Genişlik", b(\.w), 50...2000)
            }

            bnRow("Saydamlık %", b(\.opacity), 0.05...1)
            bnRow("Döndür", b(\.rotation), -180...180)
            Button {
                if let i = doc.layers.firstIndex(where: { $0.id == layer.id }) {
                    doc.layers[i].x = 0
                    doc.layers[i].y = 0
                }
            } label: { Text("Ortala") }
                .buttonStyle(.bordered)
        }
    }
}

struct BannerStudyoView: View {
    @StateObject private var doc = BNDoc()
    @State private var tab = 0
    @State private var showPicker = false
    @State private var pickBg = false
    @State private var showShare = false
    @State private var shareImage: UIImage? = nil
    @State private var dragStart: CGPoint? = nil

    private let sizes: [(String, CGSize)] = [
        ("Yatay 16:9 (YouTube) 1280x720", CGSize(width: 1280, height: 720)),
        ("Full HD 1920x1080", CGSize(width: 1920, height: 1080)),
        ("Geniş 3:1 (kapak) 1500x500", CGSize(width: 1500, height: 500)),
        ("Kare 1:1 1080x1080", CGSize(width: 1080, height: 1080)),
        ("Dikey 4:5 1080x1350", CGSize(width: 1080, height: 1350)),
        ("Story 9:16 1080x1920", CGSize(width: 1080, height: 1920))
    ]

    var body: some View {
        VStack(spacing: 8) {
            header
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
                if let im = shareImage {
                    BNShareSheet(items: [im])
                }
            }
        )
    }

    private var header: some View {
        HStack {
            Text("Banner Stüdyosu").font(.headline)
            Spacer()
            Button {
                if let im = BNExport.image(doc: doc) {
                    shareImage = im
                    showShare = true
                }
            } label: {
                Label("Kaydet / Paylaş", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.bordered)
        }
        .padding(.horizontal)
        .padding(.top, 8)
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
                        guard let i = doc.index(doc.selected) else { return }
                        if dragStart == nil {
                            dragStart = CGPoint(x: CGFloat(doc.layers[i].x), y: CGFloat(doc.layers[i].y))
                        }
                        if let st = dragStart {
                            doc.layers[i].x = Double(st.x + v.translation.width / s)
                            doc.layers[i].y = Double(st.y + v.translation.height / s)
                        }
                    }
                    .onEnded { _ in dragStart = nil }
            )
        }
        .frame(height: 260)
        .background(Color.gray.opacity(0.25))
    }

    private func chipName(_ l: BNLayer) -> String {
        switch l.kind {
        case .text: return "Aa " + String(l.text.prefix(8))
        case .shape: return "Şekil"
        case .image: return "Foto"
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
                Text("Seçili katmanı önizlemede parmakla sürükleyebilirsin.")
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
