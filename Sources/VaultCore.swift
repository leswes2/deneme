import Foundation
import SwiftUI
import UIKit
import CryptoKit
import ImageIO
import AVFoundation
import PDFKit
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Model
struct VXKV: Codable, Hashable, Identifiable {
    var k: String
    var v: String
    var id: String { k }
}

struct VXItem: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var kind: String
    var typeDesc: String
    var size: Int64
    var added: Date
    var duration: Double?
    var hasThumb: Bool
    var snippet: String?
    var summary: [VXKV]
    var details: [VXKV]
}

enum VXKind {
    static func of(_ ut: UTType?) -> String {
        guard let ut = ut else { return "other" }
        if ut.conforms(to: .image) { return "image" }
        if ut.conforms(to: .movie) || ut.conforms(to: .video) { return "video" }
        if ut.conforms(to: .audio) { return "audio" }
        if ut.conforms(to: .pdf) { return "pdf" }
        if ut.conforms(to: .text) || ut.conforms(to: .json) || ut.conforms(to: .xml) { return "text" }
        return "other"
    }
    static func symbol(_ k: String) -> String {
        switch k {
        case "image": return "photo"
        case "video": return "film"
        case "audio": return "waveform"
        case "pdf": return "doc.richtext"
        case "text": return "doc.text"
        default: return "doc"
        }
    }
}

// MARK: - Yollar
enum VXPaths {
    static let root: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vault", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()
    static var index: URL { root.appendingPathComponent("index.dat") }
    static var indexBak: URL { root.appendingPathComponent("index.bak") }
    static var keyBak: URL { root.appendingPathComponent("vault.key.bak") }
    static func bin(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString + ".bin") }
    static func thm(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString + ".thm") }
    static var tmp: URL { URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("VaultTmp", isDirectory: true) }
}

// MARK: - Şifreleme (1 MB'lık parçalar, AES-256-GCM)
enum VXCryptoError: Error { case bad }

enum VXCrypto {
    static let magic = Data("DVLT1".utf8)
    static let chunk = 1 << 20
    static let tagIndex: UInt64 = 0xFFFF_FFFF_FFFF_FF01
    static let tagThumb: UInt64 = 0xFFFF_FFFF_FFFF_FF02

    static func aad(_ n: UInt64) -> Data { withUnsafeBytes(of: n.bigEndian) { Data($0) } }

    static func seal(_ d: Data, key: SymmetricKey, tag: UInt64) throws -> Data {
        let box = try AES.GCM.seal(d, using: key, authenticating: aad(tag))
        guard let c = box.combined else { throw VXCryptoError.bad }
        return c
    }
    static func open(_ d: Data, key: SymmetricKey, tag: UInt64) throws -> Data {
        let box = try AES.GCM.SealedBox(combined: d)
        return try AES.GCM.open(box, using: key, authenticating: aad(tag))
    }

    /// Dosyayı parça parça şifreler. Döner: (bayt sayısı, SHA-256)
    static func encryptFile(from src: URL, to dst: URL, key: SymmetricKey) throws -> (Int64, String) {
        let inH = try FileHandle(forReadingFrom: src)
        defer { try? inH.close() }
        guard FileManager.default.createFile(atPath: dst.path, contents: magic) else { throw VXCryptoError.bad }
        let outH = try FileHandle(forWritingTo: dst)
        defer { try? outH.close() }
        _ = try outH.seekToEnd()
        var hasher = SHA256()
        var total: Int64 = 0
        var index: UInt64 = 0
        var finished = false
        while !finished {
            try autoreleasepool {
                let d = try inH.read(upToCount: chunk) ?? Data()
                if d.isEmpty { finished = true; return }
                hasher.update(data: d)
                total += Int64(d.count)
                let c = try seal(d, key: key, tag: index)
                var len = UInt32(c.count).bigEndian
                try outH.write(contentsOf: Data(bytes: &len, count: 4))
                try outH.write(contentsOf: c)
                index += 1
            }
        }
        try outH.synchronize()
        let hex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return (total, hex)
    }

    static func forEachChunk(_ src: URL, key: SymmetricKey, limit: Int = .max, _ body: (Data) throws -> Void) throws {
        let inH = try FileHandle(forReadingFrom: src)
        defer { try? inH.close() }
        guard let m = try inH.read(upToCount: magic.count), m == magic else { throw VXCryptoError.bad }
        var index: UInt64 = 0
        var finished = false
        while !finished && Int(index) < limit {
            try autoreleasepool {
                guard let lh = try inH.read(upToCount: 4), lh.count == 4 else { finished = true; return }
                let b = [UInt8](lh)
                let len = Int(b[0]) << 24 | Int(b[1]) << 16 | Int(b[2]) << 8 | Int(b[3])
                guard len > 28, len <= chunk + 64 else { throw VXCryptoError.bad }
                guard let c = try inH.read(upToCount: len), c.count == len else { throw VXCryptoError.bad }
                let plain = try open(c, key: key, tag: index)
                try body(plain)
                index += 1
            }
        }
    }
}

// MARK: - Anahtar (Keychain; olmazsa yedek dosya)
enum VXKey {
    static let name = "vault.key"
    static func load(create: Bool) -> SymmetricKey? {
        if let d = SecureStore.get(name), d.count == 32 { return SymmetricKey(data: d) }
        if let d = try? Data(contentsOf: VXPaths.keyBak), d.count == 32 {
            SecureStore.set(d, name)
            return SymmetricKey(data: d)
        }
        guard create else { return nil }
        let d = PinStore.randomBytes(32)
        if !SecureStore.set(d, name) { try? d.write(to: VXPaths.keyBak, options: .atomic) }
        return SymmetricKey(data: d)
    }
}

// MARK: - Dosya bilgileri / önizleme çıkarma
struct VXMetaResult {
    var summary: [VXKV] = []
    var details: [VXKV] = []
    var snippet: String? = nil
    var thumb: Data? = nil
    var duration: Double? = nil
}

enum VXMeta {
    static func human(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }

    static func dateStr(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: d)
    }

    static func dur(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "—" }
        let t = Int(s.rounded())
        let h = t / 3600, m = (t % 3600) / 60, x = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, x) : String(format: "%d:%02d", m, x)
    }

    static func fourCC(_ n: FourCharCode) -> String {
        let b = [UInt8((n >> 24) & 255), UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)]
        return String(bytes: b, encoding: .ascii) ?? String(n)
    }

    static func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }

    static func head(_ url: URL, _ n: Int) -> Data {
        guard let h = try? FileHandle(forReadingFrom: url) else { return Data() }
        defer { try? h.close() }
        return (try? h.read(upToCount: n)) ?? Data()
    }

    static func decodeUTF8(_ d: Data) -> String? {
        var data = d
        for _ in 0..<4 {
            if let s = String(data: data, encoding: .utf8) { return s }
            if data.isEmpty { return "" }
            data = data.dropLast()
        }
        return nil
    }

    static func flatten(_ d: [String: Any], prefix: String, into out: inout [String: String]) {
        for (k, v) in d {
            if out.count > 300 { return }
            let name = k.trimmingCharacters(in: CharacterSet(charactersIn: "{}"))
            let key = prefix.isEmpty ? name : prefix + " › " + name
            if let sub = v as? [String: Any] {
                flatten(sub, prefix: key, into: &out)
            } else if let data = v as? Data {
                out[key] = "\(data.count) bayt"
            } else {
                let s = "\(v)".replacingOccurrences(of: "\n", with: " ")
                out[key] = s.count > 160 ? String(s.prefix(160)) + "…" : s
            }
        }
    }

    static func sorted(_ d: [String: String]) -> [VXKV] {
        d.keys.sorted().map { VXKV(k: $0, v: d[$0] ?? "") }
    }

    static func analyze(url: URL, kind: String) -> VXMetaResult {
        switch kind {
        case "image": return image(url)
        case "video": return av(url, video: true)
        case "audio": return av(url, video: false)
        case "pdf": return pdf(url)
        case "text": return text(url)
        default: return VXMetaResult()
        }
    }

    static func image(_ url: URL) -> VXMetaResult {
        var r = VXMetaResult()
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return r }
        let props = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any]) ?? [:]
        let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
        let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any] ?? [:]
        let gps = props[kCGImagePropertyGPSDictionary as String] as? [String: Any] ?? [:]
        func add(_ k: String, _ v: String?) {
            if let v = v, !v.isEmpty { r.summary.append(VXKV(k: k, v: v)) }
        }
        let w = Int(num(props[kCGImagePropertyPixelWidth as String]) ?? 0)
        let h = Int(num(props[kCGImagePropertyPixelHeight as String]) ?? 0)
        if w > 0 && h > 0 {
            add("Çözünürlük", "\(w) × \(h) px")
            add("Megapiksel", String(format: "%.1f MP", Double(w * h) / 1_000_000))
        }
        let frames = CGImageSourceGetCount(src)
        if frames > 1 { add("Kare sayısı", "\(frames)") }
        if let dpi = num(props[kCGImagePropertyDPIWidth as String]) { add("DPI", String(format: "%.0f", dpi)) }
        add("Renk modeli", props[kCGImagePropertyColorModel as String] as? String)
        if let d = num(props[kCGImagePropertyDepth as String]) { add("Renk derinliği", "\(Int(d)) bit") }
        add("Çekim tarihi", exif[kCGImagePropertyExifDateTimeOriginal as String] as? String)
        let cihaz = [tiff[kCGImagePropertyTIFFMake as String] as? String,
                     tiff[kCGImagePropertyTIFFModel as String] as? String].compactMap { $0 }.joined(separator: " ")
        add("Cihaz", cihaz)
        add("Lens", exif[kCGImagePropertyExifLensModel as String] as? String)
        if let f = num(exif[kCGImagePropertyExifFNumber as String]) { add("Diyafram", String(format: "f/%.1f", f)) }
        if let t = num(exif[kCGImagePropertyExifExposureTime as String]), t > 0 {
            add("Pozlama", t < 1 ? "1/\(Int((1 / t).rounded())) sn" : String(format: "%.1f sn", t))
        }
        if let first = (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [Any])?.first, let v = num(first) {
            add("ISO", "\(Int(v))")
        }
        if let fl = num(exif[kCGImagePropertyExifFocalLength as String]) { add("Odak uzaklığı", String(format: "%.1f mm", fl)) }
        if var la = num(gps[kCGImagePropertyGPSLatitude as String]), var lo = num(gps[kCGImagePropertyGPSLongitude as String]) {
            if (gps[kCGImagePropertyGPSLatitudeRef as String] as? String) == "S" { la = -la }
            if (gps[kCGImagePropertyGPSLongitudeRef as String] as? String) == "W" { lo = -lo }
            add("Konum", String(format: "%.5f, %.5f", la, lo))
        }
        var det: [String: String] = [:]
        flatten(props, prefix: "", into: &det)
        r.details = sorted(det)
        let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                  kCGImageSourceCreateThumbnailWithTransform: true,
                                  kCGImageSourceThumbnailMaxPixelSize: 480]
        if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary) {
            r.thumb = UIImage(cgImage: cg).jpegData(compressionQuality: 0.7)
        }
        return r
    }

    static func av(_ url: URL, video: Bool) -> VXMetaResult {
        var r = VXMetaResult()
        let asset = AVURLAsset(url: url)
        let secs = CMTimeGetSeconds(asset.duration)
        if secs.isFinite && secs > 0 {
            r.duration = secs
            r.summary.append(VXKV(k: "Süre", v: dur(secs)))
        }
        if let v = asset.tracks(withMediaType: .video).first {
            let s = v.naturalSize.applying(v.preferredTransform)
            r.summary.append(VXKV(k: "Çözünürlük", v: "\(Int(abs(s.width))) × \(Int(abs(s.height))) px"))
            if v.nominalFrameRate > 0 {
                r.summary.append(VXKV(k: "Kare hızı", v: String(format: "%.0f fps", v.nominalFrameRate)))
            }
            if v.estimatedDataRate > 0 {
                r.summary.append(VXKV(k: "Video bit hızı", v: String(format: "%.1f Mb/sn", Double(v.estimatedDataRate) / 1_000_000)))
            }
            if let fd = (v.formatDescriptions as? [CMFormatDescription])?.first {
                r.summary.append(VXKV(k: "Video codec", v: fourCC(CMFormatDescriptionGetMediaSubType(fd))))
            }
        }
        let audio = asset.tracks(withMediaType: .audio)
        if !audio.isEmpty { r.summary.append(VXKV(k: "Ses izi", v: "\(audio.count)")) }
        var det: [String: String] = [:]
        for item in asset.commonMetadata {
            if let k = item.commonKey?.rawValue, let s = item.stringValue, !s.isEmpty { det[k] = s }
        }
        for (label, key) in [("Başlık", "title"), ("Sanatçı", "artist"), ("Albüm", "albumName")] {
            if let s = det[key] { r.summary.append(VXKV(k: label, v: s)) }
        }
        r.details = sorted(det)
        if video {
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 480, height: 480)
            let base = secs.isFinite ? secs : 0
            let t = CMTime(seconds: min(1.0, max(0, base / 2)), preferredTimescale: 600)
            if let cg = try? gen.copyCGImage(at: t, actualTime: nil) {
                r.thumb = UIImage(cgImage: cg).jpegData(compressionQuality: 0.7)
            }
        }
        return r
    }

    static func pdf(_ url: URL) -> VXMetaResult {
        var r = VXMetaResult()
        guard let doc = PDFDocument(url: url) else { return r }
        r.summary.append(VXKV(k: "Sayfa sayısı", v: "\(doc.pageCount)"))
        if doc.isEncrypted { r.summary.append(VXKV(k: "Şifreli", v: doc.isLocked ? "Evet (kilitli)" : "Evet")) }
        if let p = doc.page(at: 0) {
            let b = p.bounds(for: .mediaBox)
            r.summary.append(VXKV(k: "Sayfa boyutu", v: "\(Int(b.width)) × \(Int(b.height)) pt"))
            r.thumb = p.thumbnail(of: CGSize(width: 360, height: 480), for: .mediaBox).jpegData(compressionQuality: 0.7)
        }
        var det: [String: String] = [:]
        if let a = doc.documentAttributes {
            for (k, v) in a {
                let key: String
                if let s = k as? String { key = s }
                else if let attr = k.base as? PDFDocumentAttribute { key = attr.rawValue }
                else { key = "\(k)" }
                if let d = v as? Date { det[key] = dateStr(d) }
                else if let arr = v as? [Any] { det[key] = arr.map { "\($0)" }.joined(separator: ", ") }
                else { det[key] = "\(v)" }
            }
        }
        for (label, key) in [("Başlık", "Title"), ("Yazar", "Author"), ("Konu", "Subject"),
                             ("Anahtar kelimeler", "Keywords"), ("Oluşturan uygulama", "Creator"), ("PDF üretici", "Producer")] {
            if let s = det[key], !s.isEmpty { r.summary.append(VXKV(k: label, v: s)) }
        }
        r.details = sorted(det)
        var s = ""
        var i = 0
        while i < min(doc.pageCount, 3) && s.count < 600 {
            s += doc.page(at: i)?.string ?? ""
            i += 1
        }
        let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if !clean.isEmpty { r.snippet = String(clean.prefix(600)) }
        return r
    }

    static func text(_ url: URL) -> VXMetaResult {
        var r = VXMetaResult()
        if let s = decodeUTF8(head(url, 8192)) {
            r.snippet = String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(600))
            r.summary.append(VXKV(k: "Kodlama", v: "UTF-8"))
        }
        return r
    }
}

// MARK: - Kasa deposu
final class VXStore: ObservableObject {
    static let shared = VXStore()

    @Published var items: [VXItem] = []
    @Published var busy = 0
    @Published var problem: String?
    @Published var notice: String?

    private var key: SymmetricKey?
    private var readOnly = false
    private let io = DispatchQueue(label: "vault.io", qos: .userInitiated)
    private let bg = DispatchQueue(label: "vault.bg", qos: .userInitiated, attributes: .concurrent)
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 300
        clearTemp()
        setup()
    }

    var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }

    func setup() {
        problem = nil
        readOnly = false
        let fm = FileManager.default
        let hasIndex = fm.fileExists(atPath: VXPaths.index.path) || fm.fileExists(atPath: VXPaths.indexBak.path)
        key = VXKey.load(create: !hasIndex)
        guard let k = key else {
            problem = "Kasa anahtarı okunamadı. Dosyalar silinmedi, tekrar dene."
            return
        }
        guard hasIndex else { items = []; return }
        for url in [VXPaths.index, VXPaths.indexBak] {
            if let d = try? Data(contentsOf: url),
               let plain = try? VXCrypto.open(d, key: k, tag: VXCrypto.tagIndex),
               let list = try? JSONDecoder().decode([VXItem].self, from: plain) {
                items = list.sorted { $0.added > $1.added }
                return
            }
        }
        readOnly = true
        problem = "Kasa dizini okunamadı. Dosyalar silinmedi; üzerine yazılmasın diye kilitli tutuldu."
    }

    private func saveIndex() {
        guard !readOnly, let key = key,
              let json = try? JSONEncoder().encode(items),
              let enc = try? VXCrypto.seal(json, key: key, tag: VXCrypto.tagIndex) else { return }
        let fm = FileManager.default
        if fm.fileExists(atPath: VXPaths.index.path) {
            try? fm.removeItem(at: VXPaths.indexBak)
            try? fm.copyItem(at: VXPaths.index, to: VXPaths.indexBak)
        }
        try? enc.write(to: VXPaths.index, options: .atomic)
    }

    // MARK: İçe aktarma
    func importFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        busy += urls.count
        io.async {
            for u in urls {
                let ok = u.startAccessingSecurityScopedResource()
                self.runImport(url: u, name: nil)
                if ok { u.stopAccessingSecurityScopedResource() }
            }
        }
    }

    func importPhotos(_ results: [PHPickerResult]) {
        guard !results.isEmpty else { return }
        busy += results.count
        for r in results {
            let p = r.itemProvider
            let types = p.registeredTypeIdentifiers
            let tid = types.first(where: { t in
                guard let u = UTType(t) else { return false }
                return u.conforms(to: .image) || u.conforms(to: .movie)
            }) ?? types.first
            guard let typeID = tid else { finish(nil, "Öğe okunamadı"); continue }
            p.loadFileRepresentation(forTypeIdentifier: typeID) { url, err in
                guard let url = url else {
                    self.finish(nil, err?.localizedDescription ?? "Dosya alınamadı")
                    return
                }
                let ext = url.pathExtension
                var nm = url.lastPathComponent
                if let s = p.suggestedName, !s.isEmpty { nm = ext.isEmpty ? s : s + "." + ext }
                self.io.sync { self.runImport(url: url, name: nm) }
            }
        }
    }

    private func runImport(url: URL, name: String?) {
        guard let key = key, !readOnly else { finish(nil, "Kasa şu an kullanılamıyor"); return }
        let fname = name ?? url.lastPathComponent
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
            finish(nil, "Klasör eklenemez: " + fname)
            return
        }
        let uid = UUID()
        let ext = (fname as NSString).pathExtension
        let rv = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey, .contentTypeKey])
        let ut = rv?.contentType ?? UTType(filenameExtension: ext)
        var kind = VXKind.of(ut)
        if kind == "other" {
            let h = VXMeta.head(url, 2048)
            if !h.isEmpty && !h.contains(0) && VXMeta.decodeUTF8(h) != nil { kind = "text" }
        }
        do {
            let (total, sha) = try VXCrypto.encryptFile(from: url, to: VXPaths.bin(uid), key: key)
            let meta = VXMeta.analyze(url: url, kind: kind)
            let desc = ut?.localizedDescription ?? (ext.isEmpty ? "Dosya" : ext.uppercased() + " dosyası")
            var summary: [VXKV] = [VXKV(k: "Dosya adı", v: fname), VXKV(k: "Tür", v: desc)]
            if let u = ut { summary.append(VXKV(k: "Tür kimliği", v: u.identifier)) }
            summary.append(VXKV(k: "Boyut", v: VXMeta.human(total) + " (" + String(total) + " bayt)"))
            summary.append(VXKV(k: "Kasaya eklenme", v: VXMeta.dateStr(Date())))
            if let d = rv?.creationDate { summary.append(VXKV(k: "Oluşturulma", v: VXMeta.dateStr(d))) }
            if let d = rv?.contentModificationDate { summary.append(VXKV(k: "Değiştirilme", v: VXMeta.dateStr(d))) }
            summary += meta.summary
            summary.append(VXKV(k: "SHA-256", v: sha))
            summary.append(VXKV(k: "Şifreleme", v: "AES-256-GCM"))
            var hasThumb = false
            if let t = meta.thumb,
               let enc = try? VXCrypto.seal(t, key: key, tag: VXCrypto.tagThumb),
               (try? enc.write(to: VXPaths.thm(uid), options: .atomic)) != nil { hasThumb = true }
            let item = VXItem(id: uid, name: fname, kind: kind, typeDesc: desc, size: total, added: Date(),
                              duration: meta.duration, hasThumb: hasThumb, snippet: meta.snippet,
                              summary: summary, details: meta.details)
            finish(item, nil)
        } catch {
            try? FileManager.default.removeItem(at: VXPaths.bin(uid))
            finish(nil, fname + ": eklenemedi")
        }
    }

    private func finish(_ item: VXItem?, _ error: String?) {
        DispatchQueue.main.async {
            self.busy = max(0, self.busy - 1)
            if let it = item {
                self.items.insert(it, at: 0)
                self.saveIndex()
                Haptics.success()
            }
            if let e = error { self.notice = e }
        }
    }

    // MARK: Silme
    func delete(_ ids: Set<UUID>) {
        for id in ids {
            try? FileManager.default.removeItem(at: VXPaths.bin(id))
            try? FileManager.default.removeItem(at: VXPaths.thm(id))
            cache.removeObject(forKey: id.uuidString as NSString)
        }
        items.removeAll { ids.contains($0.id) }
        saveIndex()
    }

    // MARK: Okuma
    func thumbnail(_ item: VXItem, _ done: @escaping (UIImage?) -> Void) {
        let k = item.id.uuidString as NSString
        if let c = cache.object(forKey: k) { done(c); return }
        guard let key = key, item.hasThumb else { done(nil); return }
        bg.async {
            var img: UIImage?
            if let d = try? Data(contentsOf: VXPaths.thm(item.id)),
               let p = try? VXCrypto.open(d, key: key, tag: VXCrypto.tagThumb) { img = UIImage(data: p) }
            if let i = img { self.cache.setObject(i, forKey: k) }
            DispatchQueue.main.async { done(img) }
        }
    }

    func readHead(_ item: VXItem, _ done: @escaping (String) -> Void) {
        guard let key = key else { done(""); return }
        bg.async {
            var out = Data()
            _ = try? VXCrypto.forEachChunk(VXPaths.bin(item.id), key: key, limit: 1) { out.append($0) }
            let s = VXMeta.decodeUTF8(out) ?? String(decoding: out, as: UTF8.self)
            DispatchQueue.main.async { done(String(s.prefix(200_000))) }
        }
    }

    private func safeName(_ n: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?*\"<>|")
        let s = n.components(separatedBy: bad).joined(separator: "_")
        return s.isEmpty ? "dosya" : s
    }

    private func decrypt(_ id: UUID, to out: URL, key: SymmetricKey) -> Bool {
        FileManager.default.createFile(atPath: out.path, contents: nil)
        guard let h = try? FileHandle(forWritingTo: out) else { return false }
        defer { try? h.close() }
        do {
            try VXCrypto.forEachChunk(VXPaths.bin(id), key: key) { try h.write(contentsOf: $0) }
            return true
        } catch {
            try? FileManager.default.removeItem(at: out)
            return false
        }
    }

    /// Önizleme için geçici (şifresiz) kopya; kilitlenince / kapanınca silinir.
    func plainURL(_ item: VXItem, _ done: @escaping (URL?) -> Void) {
        guard let key = key else { done(nil); return }
        bg.async {
            let dir = VXPaths.tmp.appendingPathComponent(item.id.uuidString, isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let out = dir.appendingPathComponent(self.safeName(item.name))
            var ok = true
            if !FileManager.default.fileExists(atPath: out.path) { ok = self.decrypt(item.id, to: out, key: key) }
            DispatchQueue.main.async { done(ok ? out : nil) }
        }
    }

    func exportURLs(_ ids: [UUID], _ done: @escaping ([URL]) -> Void) {
        guard let key = key else { done([]); return }
        let list = items.filter { ids.contains($0.id) }
        let folder = "share-" + UUID().uuidString
        bg.async {
            var urls: [URL] = []
            for it in list {
                let dir = VXPaths.tmp.appendingPathComponent(folder, isDirectory: true)
                    .appendingPathComponent(it.id.uuidString, isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let out = dir.appendingPathComponent(self.safeName(it.name))
                if self.decrypt(it.id, to: out, key: key) { urls.append(out) }
            }
            DispatchQueue.main.async { done(urls) }
        }
    }

    func clearTemp() { try? FileManager.default.removeItem(at: VXPaths.tmp) }
    func clearTemp(for id: UUID) {
        try? FileManager.default.removeItem(at: VXPaths.tmp.appendingPathComponent(id.uuidString))
    }
}
