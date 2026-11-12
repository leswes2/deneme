import SwiftUI
import AVFoundation
import CoreImage.CIFilterBuiltins
import PhotosUI

// MARK: - Üretici / çözücü

enum QRMaker {
    /// Hata düzeltme seviyesi H (en güçlü, ~%30 hasara dayanır). Sessiz bölge (beyaz kenar) eklenir.
    static func image(from text: String, size: CGFloat = 1024) -> UIImage? {
        guard !text.isEmpty, let data = text.data(using: .utf8) else { return nil }
        let f = CIFilter.qrCodeGenerator()
        f.message = data
        f.correctionLevel = "H"
        guard let out = f.outputImage else { return nil }

        let scale = max(1, floor(size / out.extent.width))
        let scaled = out.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let ctx = CIContext()
        guard let cg = ctx.createCGImage(scaled, from: scaled.extent) else { return nil }

        let pad = 4 * scale
        let w = scaled.extent.width, h = scaled.extent.height
        let total = CGSize(width: w + 2 * pad, height: h + 2 * pad)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        return UIGraphicsImageRenderer(size: total, format: fmt).image { c in
            UIColor.white.setFill()
            c.fill(CGRect(origin: .zero, size: total))
            c.cgContext.interpolationQuality = .none
            UIImage(cgImage: cg).draw(in: CGRect(x: pad, y: pad, width: w, height: h))
        }
    }

    static func decode(_ image: UIImage) -> [String] {
        guard let ci = CIImage(image: image) else { return [] }
        let det = CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                             options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        let feats = det?.features(in: ci) as? [CIQRCodeFeature] ?? []
        return feats.compactMap { $0.messageString }
    }
}

// MARK: - İçerik çözümleme

struct QRPayload {
    let kind: String
    let fields: [(String, String)]
}

enum QRParser {
    static func parse(_ s: String) -> QRPayload {
        let low = s.lowercased()
        if low.hasPrefix("http://") || low.hasPrefix("https://") {
            return QRPayload(kind: "Web bağlantısı", fields: [("URL", s)])
        }
        if s.uppercased().hasPrefix("WIFI:") {
            var f: [(String, String)] = []
            for part in splitEscaped(String(s.dropFirst(5))) {
                guard let idx = part.firstIndex(of: ":") else { continue }
                let k = String(part[..<idx]).uppercased()
                let v = String(part[part.index(after: idx)...])
                switch k {
                case "S": f.append(("Ağ adı (SSID)", v))
                case "T": f.append(("Şifreleme", v))
                case "P": f.append(("Parola", v))
                case "H": f.append(("Gizli ağ", v))
                default: break
                }
            }
            return QRPayload(kind: "Wi-Fi ağı", fields: f)
        }
        if low.hasPrefix("mailto:") { return QRPayload(kind: "E-posta", fields: [("Adres", String(s.dropFirst(7)))]) }
        if low.hasPrefix("tel:") { return QRPayload(kind: "Telefon", fields: [("Numara", String(s.dropFirst(4)))]) }
        if low.hasPrefix("sms:") || low.hasPrefix("smsto:") { return QRPayload(kind: "SMS", fields: []) }
        if low.hasPrefix("geo:") { return QRPayload(kind: "Konum", fields: [("Koordinat", String(s.dropFirst(4)))]) }
        if low.hasPrefix("otpauth://") { return QRPayload(kind: "2FA / OTP anahtarı (gizli tut!)", fields: []) }
        if s.uppercased().hasPrefix("BEGIN:VCARD") { return QRPayload(kind: "Kişi kartı (vCard)", fields: []) }
        return QRPayload(kind: "Metin", fields: [])
    }

    private static func splitEscaped(_ s: String) -> [String] {
        var parts: [String] = []
        var cur = ""
        var esc = false
        for ch in s {
            if esc { cur.append(ch); esc = false }
            else if ch == "\\" { esc = true }
            else if ch == ";" { parts.append(cur); cur = "" }
            else { cur.append(ch) }
        }
        if !cur.isEmpty { parts.append(cur) }
        return parts
    }
}

// MARK: - Kamera tarayıcı

struct QRScannerView: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerVC {
        let vc = ScannerVC()
        vc.onCode = onCode
        return vc
    }

    func updateUIViewController(_ uiViewController: ScannerVC, context: Context) {}
}

final class ScannerVC: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: ((String) -> Void)?
    private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?
    private var configured = false
    private var lastValue: String?
    private var lastTime = Date.distantPast

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setup()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { if ok { self.setup() } }
            }
        default:
            let l = UILabel()
            l.text = "Kamera izni verilmedi.\nAyarlar > Gizlilik > Kamera"
            l.textColor = .white
            l.numberOfLines = 0
            l.textAlignment = .center
            l.frame = view.bounds
            l.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(l)
        }
    }

    private func setup() {
        guard !configured,
              let dev = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: dev),
              session.canAddInput(input) else { return }
        session.addInput(input)
        let out = AVCaptureMetadataOutput()
        guard session.canAddOutput(out) else { return }
        session.addOutput(out)
        out.setMetadataObjectsDelegate(self, queue: .main)
        out.metadataObjectTypes = [.qr]

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        preview = layer
        configured = true
        start()
    }

    private func start() {
        let s = session
        DispatchQueue.global(qos: .userInitiated).async {
            if !s.isRunning { s.startRunning() }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if configured { start() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        let s = session
        DispatchQueue.global(qos: .userInitiated).async {
            if s.isRunning { s.stopRunning() }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let s = obj.stringValue else { return }
        if s == lastValue && Date().timeIntervalSince(lastTime) < 2 { return }
        lastValue = s
        lastTime = Date()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onCode?(s)
    }
}

// MARK: - Galeri seçici (iOS 14+)

struct KQPhotoPicker: UIViewControllerRepresentable {
    var onImage: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var cfg = PHPickerConfiguration()
        cfg.filter = .images
        cfg.selectionLimit = 1
        let p = PHPickerViewController(configuration: cfg)
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}
    func makeCoordinator() -> Coord { Coord(onImage) }

    final class Coord: NSObject, PHPickerViewControllerDelegate {
        let onImage: (UIImage?) -> Void
        init(_ o: @escaping (UIImage?) -> Void) { onImage = o }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let p = results.first?.itemProvider, p.canLoadObject(ofClass: UIImage.self) else {
                onImage(nil); return
            }
            p.loadObject(ofClass: UIImage.self) { obj, _ in
                DispatchQueue.main.async { self.onImage(obj as? UIImage) }
            }
        }
    }
}

struct KQShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private enum KQSheet: Identifiable {
    case picker, share
    var id: Int { self == .picker ? 0 : 1 }
}

// MARK: - Görünüm

struct KQQRView: View {
    var active: Bool
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var mode = 0
    @State private var text = ""
    @State private var scanned: String?
    @State private var photoError: String?
    @State private var shareImage: UIImage?
    @State private var sheet: KQSheet?
    @Environment(\.openURL) private var openURL

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 10) {
            Picker("", selection: $mode) {
                Text("Oluştur").tag(0)
                Text("Tara").tag(1)
            }.pickerStyle(.segmented)

            ScrollView {
                VStack(spacing: 12) {
                    if mode == 0 { generator(accent) } else { scanner(accent) }
                }
            }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .picker:
                KQPhotoPicker { img in
                    sheet = nil
                    guard let img = img else { return }
                    if let first = QRMaker.decode(img).first {
                        scanned = first; photoError = nil; Haptics.success()
                    } else {
                        photoError = "Görselde karekod bulunamadı."; Haptics.error()
                    }
                }
            case .share:
                if let img = shareImage { KQShareSheet(items: [img]) }
            }
        }
    }

    @ViewBuilder private func generator(_ accent: Color) -> some View {
        HStack(spacing: 8) {
            TextField("Metin, link veya veri yaz", text: $text)
                .textInputAutocapitalization(.never).disableAutocorrection(true)
                .padding(10).background(Color.gray.opacity(0.18)).cornerRadius(10)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.gray) }
            }
        }
        if text.isEmpty {
            Text("Yazdıkça karekod anında oluşur. Hata düzeltme seviyesi H (en güçlü).")
                .font(.caption).foregroundColor(.gray).padding(.top, 20)
        } else if let img = QRMaker.image(from: text) {
            Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
                .frame(maxWidth: 300).cornerRadius(10)
            Text("\(text.utf8.count) bayt").font(.caption2).foregroundColor(.gray)
            Button { shareImage = img; sheet = .share; Haptics.light() } label: {
                Label("Paylaş / Kaydet", systemImage: "square.and.arrow.up")
            }.buttonStyle(.borderedProminent).tint(accent)
        } else {
            Text("Metin çok uzun. En fazla yaklaşık 1270 bayt sığar.").font(.footnote).foregroundColor(.red)
        }
    }

    @ViewBuilder private func scanner(_ accent: Color) -> some View {
        if let value = scanned {
            resultCard(value, accent)
        } else {
            if active {
                QRScannerView { code in scanned = code }
                    .frame(height: 340).cornerRadius(16)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(accent.opacity(0.7), lineWidth: 2))
            } else {
                Color.black.frame(height: 340).cornerRadius(16)
            }
            Text("Karekodu kameraya tut").font(.caption).foregroundColor(.gray)
        }
        Button { sheet = .picker } label: {
            Label("Galeriden karekod oku", systemImage: "photo")
        }.buttonStyle(.bordered)
        if let e = photoError { Text(e).font(.caption).foregroundColor(.red) }
    }

    @ViewBuilder private func resultCard(_ value: String, _ accent: Color) -> some View {
        let payload = QRParser.parse(value)
        ATCard(title: "Karekod içindeki veri", accent: accent) {
            Text(value).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Tür: \(payload.kind)").font(.caption).foregroundColor(.gray)
            ForEach(Array(payload.fields.enumerated()), id: \.offset) { _, f in
                ATRow(key: f.0, value: f.1)
            }
            HStack {
                Button { UIPasteboard.general.string = value; Haptics.light() } label: {
                    Label("Kopyala", systemImage: "doc.on.doc")
                }.buttonStyle(.bordered)
                if let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                    Button { openURL(url) } label: { Label("Aç", systemImage: "safari") }.buttonStyle(.bordered)
                }
                Button { scanned = nil } label: { Label("Tekrar", systemImage: "qrcode.viewfinder") }
                    .buttonStyle(.borderedProminent).tint(accent)
            }
            .font(.footnote)
            if payload.kind == "Web bağlantısı" {
                Text("Bilmediğin linkleri açmadan önce adresi kontrol et.").font(.caption2).foregroundColor(.orange)
            }
        }
    }
}
