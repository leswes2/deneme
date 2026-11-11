// DarkExif.swift — dark_exif v1.0 | Yapımcı: leswes2
// Fotoğraf metadata / dijital iz / adli tutarlılık analizörü. Kendi fotoğraflarında kullan.
// iOS 16+, Swift 5 modu. Info.plist: NSPhotoLibraryUsageDescription (orijinal dosya adı/düzenleme izi için, isteğe bağlı).
// DarkPort.swift ile aynı projede çalışır; entegrasyon: TabView { ContentView(); ExifView() }
import SwiftUI
import PhotosUI
import Photos
import ImageIO
import CryptoKit
import CoreLocation
import MapKit
import UniformTypeIdentifiers

// MARK: - Modeller
enum ExSev: Int {
    case info, low, medium, high
    var tag: String { ["BİLGİ", "DÜŞÜK", "ORTA", "YÜKSEK"][rawValue] }
    var color: Color { [Color.gray, .cyan, .yellow, .red][rawValue] }
}
struct ExFind: Identifiable { let id = UUID(); let sev: ExSev; let text: String }
struct ExSection: Identifiable { let id = UUID(); let title: String; var rows: [(String, String)] }
struct ExReport {
    var sections = [ExSection](), finds = [ExFind]()
    var lat: Double?, lon: Double?, utc: Date?, offsetMin: Int?, ev: Double?, alt: Double?, thumb: CGImage?
    var score: Int { finds.reduce(0) { $0 + [0, 1, 3, 6][$1.sev.rawValue] } }
    var text: String {
        var s = "dark_exif raporu | risk puanı: \(score)\n\n== BULGULAR ==\n"
        for f in finds.sorted(by: { $0.sev.rawValue > $1.sev.rawValue }) { s += "[\(f.sev.tag)] \(f.text)\n" }
        for sec in sections { s += "\n== \(sec.title) ==\n"; for (k, v) in sec.rows { s += "\(k): \(v)\n" } }
        return s
    }
}

// MARK: - Yardımcılar
func exNum(_ a: Any?) -> Double? { if let n = a as? NSNumber { return n.doubleValue }; if let s = a as? String { return Double(s) }; return nil }
func exFmt(_ v: Any) -> String {
    if let d = v as? Data { return "<\(d.count) bayt> " + d.prefix(12).map { String(format: "%02x", $0) }.joined() }
    if let a = v as? [Any] { return "[" + a.prefix(16).map(exFmt).joined(separator: ", ") + (a.count > 16 ? ", …+\(a.count - 16)" : "") + "]" }
    if let d = v as? [String: Any] { return "{" + d.sorted { $0.key < $1.key }.map { "\($0.key)=\(exFmt($0.value))" }.joined(separator: ", ") + "}" }
    if let n = v as? NSNumber { return n.stringValue }
    return "\(v)"
}
func exRx(_ p: String, _ s: String, max: Int = 12) -> [String] {
    guard let r = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) else { return [] }
    let ns = s as NSString; var seen = Set<String>(), out = [String]()
    for m in r.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
        let t = ns.substring(with: m.range); if seen.insert(t).inserted { out.append(t); if out.count >= max { break } }
    }
    return out
}
func exHex(_ d: [UInt8]) -> String { d.map { String(format: "%02x", $0) }.joined() }
func exDMS(_ v: Double, pos: String, neg: String) -> String {
    let a = abs(v), d = Int(a), m = Int((a - Double(d)) * 60), s = (a - Double(d) - Double(m) / 60) * 3600
    return String(format: "%d°%02d'%05.2f\" %@", d, m, s, v >= 0 ? pos : neg)
}
func exGeohash(_ lat: Double, _ lon: Double, _ prec: Int = 10) -> String {
    let b32 = Array("0123456789bcdefghjkmnpqrstuvwxyz"); var la = (-90.0, 90.0), lo = (-180.0, 180.0)
    var bit = 0, ch = 0, even = true, out = ""
    while out.count < prec {
        if even { let mid = (lo.0 + lo.1) / 2; if lon >= mid { ch = ch << 1 | 1; lo.0 = mid } else { ch <<= 1; lo.1 = mid } }
        else { let mid = (la.0 + la.1) / 2; if lat >= mid { ch = ch << 1 | 1; la.0 = mid } else { ch <<= 1; la.1 = mid } }
        even.toggle(); bit += 1
        if bit == 5 { out.append(b32[ch]); bit = 0; ch = 0 }
    }
    return out
}
func exOffsetStr(_ min: Int) -> String { String(format: "UTC%@%02d:%02d", min < 0 ? "-" : "+", abs(min) / 60, abs(min) % 60) }
func exParseOffset(_ s: String?) -> Int? {
    guard let s = s, let m = try? NSRegularExpression(pattern: #"^([+-])(\d{2}):?(\d{2})$"#).firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) else { return nil }
    let ns = s as NSString
    let v = (Int(ns.substring(with: m.range(at: 2))) ?? 0) * 60 + (Int(ns.substring(with: m.range(at: 3))) ?? 0)
    return ns.substring(with: m.range(at: 1)) == "-" ? -v : v
}
func exParseDate(_ s: String?, offsetMin: Int?) -> Date? {
    guard let s = s else { return nil }
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy:MM:dd HH:mm:ss"
    f.timeZone = TimeZone(secondsFromGMT: (offsetMin ?? 0) * 60)
    return f.date(from: String(s.prefix(19)))
}
/// NOAA yaklaşık güneş konumu (azimut kuzeyden saat yönünde, yükseklik derece)
func exSun(_ date: Date, _ lat: Double, _ lon: Double) -> (az: Double, el: Double) {
    let rad = Double.pi / 180
    let n = date.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545.0
    let L = (280.460 + 0.9856474 * n).truncatingRemainder(dividingBy: 360)
    let g = ((357.528 + 0.9856003 * n).truncatingRemainder(dividingBy: 360)) * rad
    let lam = (L + 1.915 * sin(g) + 0.020 * sin(2 * g)) * rad
    let eps = (23.439 - 0.0000004 * n) * rad
    let ra = atan2(cos(eps) * sin(lam), cos(lam)), dec = asin(sin(eps) * sin(lam))
    let gmst = (18.697374558 + 24.06570982441908 * n).truncatingRemainder(dividingBy: 24) * 15
    let H = (gmst + lon) * rad - ra, p = lat * rad
    let el = asin(sin(p) * sin(dec) + cos(p) * cos(dec) * cos(H)) / rad
    var az = atan2(-cos(dec) * sin(H), sin(dec) * cos(p) - cos(dec) * sin(p) * cos(H)) / rad
    az = (az + 360).truncatingRemainder(dividingBy: 360)
    return (az, el)
}
func exDHash(_ cg: CGImage) -> UInt64 {
    var px = [UInt8](repeating: 0, count: 72)
    px.withUnsafeMutableBytes { p in
        guard let ctx = CGContext(data: p.baseAddress, width: 9, height: 8, bitsPerComponent: 8, bytesPerRow: 9, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
        ctx.interpolationQuality = .medium; ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 9, height: 8))
    }
    var h: UInt64 = 0
    for y in 0..<8 { for x in 0..<8 { h = h << 1 | (px[y * 9 + x] > px[y * 9 + x + 1] ? 1 : 0) } }
    return h
}
func exThumb(_ src: CGImageSource, _ maxPx: Int, transform: Bool, embeddedOnly: Bool) -> CGImage? {
    var o: [CFString: Any] = [kCGImageSourceCreateThumbnailWithTransform: transform]
    if embeddedOnly { o[kCGImageSourceCreateThumbnailFromImageIfAbsent] = false; o[kCGImageSourceCreateThumbnailFromImageAlways] = false }
    else { o[kCGImageSourceCreateThumbnailFromImageAlways] = true; o[kCGImageSourceThumbnailMaxPixelSize] = maxPx }
    return CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary)
}

// MARK: - Ham dosya yapısı (JPEG / PNG / ISO-BMFF)
func exBeU32(_ d: [UInt8], _ i: Int) -> Int { i + 4 <= d.count ? Int(d[i]) << 24 | Int(d[i + 1]) << 16 | Int(d[i + 2]) << 8 | Int(d[i + 3]) : 0 }
func exAscii(_ d: [UInt8], _ r: Range<Int>) -> String { r.upperBound <= d.count ? String(decoding: d[r], as: UTF8.self) : "" }
func exTrailKind(_ t: [UInt8]) -> String {
    if t.count >= 12, exAscii(t, 4..<8) == "ftyp" { return "MP4/MOV video (hareketli fotoğraf / canlı foto)" }
    if t.starts(with: [0x50, 0x4B]) { return "ZIP arşivi (gizli yük olabilir)" }
    if t.starts(with: Array("Rar!".utf8)) { return "RAR arşivi" }
    if t.starts(with: [0xFF, 0xD8]) { return "ikinci JPEG (MPF / gömülü görüntü)" }
    if t.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "PNG" }
    if t.starts(with: Array("%PDF".utf8)) { return "PDF" }
    if t.starts(with: [0x37, 0x7A, 0xBC, 0xAF]) { return "7-Zip" }
    if t.suffix(4).elementsEqual(Array("SEFT".utf8)) { return "Samsung SEF verisi" }
    return "tanımsız veri"
}
func exJpegWalk(_ d: [UInt8]) -> (rows: [(String, String)], trailing: Int, kind: String, quality: Int?) {
    var rows = [(String, String)](), q: Int?
    guard d.count > 4, d[0] == 0xFF, d[1] == 0xD8 else { return (rows, 0, "", nil) }
    var i = 2, end = d.count, n = 0
    func starts(_ at: Int, _ s: String) -> Bool { let u = Array(s.utf8); return at + u.count <= d.count && Array(d[at..<at + u.count]) == u }
    while i + 3 < d.count {
        guard d[i] == 0xFF else { i += 1; continue }
        let m = d[i + 1]
        if m == 0xFF { i += 1; continue }
        if m == 0xD9 { end = i + 2; break }
        if m == 0x00 || m == 0x01 || (0xD0...0xD8).contains(m) { i += 2; continue }
        let len = Int(d[i + 2]) << 8 | Int(d[i + 3])
        guard len >= 2, i + 2 + len <= d.count else { break }
        let b = i + 4
        var name = ""
        switch m {
        case 0xE0: name = starts(b, "JFIF") ? "APP0 JFIF" : "APP0"
        case 0xE1: name = starts(b, "Exif") ? "APP1 Exif" : (starts(b, "http://ns.adobe.com/xap") ? "APP1 XMP" : "APP1")
        case 0xE2: name = starts(b, "ICC_PROFILE") ? "APP2 ICC profili" : (starts(b, "MPF") ? "APP2 MPF (çoklu resim)" : "APP2")
        case 0xE3: name = "APP3 (Meta/Samsung)"
        case 0xED: name = starts(b, "Photoshop") ? "APP13 Photoshop/IPTC" : "APP13"
        case 0xEE: name = starts(b, "Adobe") ? "APP14 Adobe" : "APP14"
        case 0xFE: name = "COM yorum: " + String(exAscii(d, b..<min(i + 2 + len, b + 200)).filter { !$0.isNewline })
        case 0xC0, 0xC1, 0xC2: name = "SOF\(m - 0xC0) \(Int(d[b + 3]) << 8 | Int(d[b + 4]))×\(Int(d[b + 1]) << 8 | Int(d[b + 2])) \(m == 0xC2 ? "progressive" : "baseline")"
        case 0xDB:
            if d[b] >> 4 == 0, len >= 67, q == nil {
                let avg = Double((1...64).reduce(0) { $0 + Int(d[b + $1]) }) / 64
                let scale = avg / 57.625 * 100
                q = Int(max(1, min(100, scale <= 100 ? (200 - scale) / 2 : 5000 / scale)))
            }
        default: break
        }
        if !name.isEmpty { n += 1; rows.append(("#\(n) @0x\(String(i, radix: 16))", "\(name) (\(len) bayt)")) }
        i += 2 + len
        if m == 0xDA { while i + 1 < d.count { if d[i] == 0xFF, d[i + 1] != 0, !(0xD0...0xD7).contains(d[i + 1]) { break }; i += 1 } }
    }
    let trailing = max(0, d.count - end)
    return (rows, trailing, trailing > 0 ? exTrailKind(Array(d[end..<min(d.count, end + 16)]) + Array(d.suffix(4))) : "", q)
}
func exPngWalk(_ d: [UInt8]) -> (rows: [(String, String)], trailing: Int) {
    var rows = [(String, String)]()
    guard d.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) else { return (rows, 0) }
    var i = 8, end = d.count, counts = [String: Int]()
    while i + 12 <= d.count {
        let len = exBeU32(d, i), type = exAscii(d, i + 4..<i + 8)
        guard i + 12 + len <= d.count else { break }
        let body = Array(d[i + 8..<i + 8 + len]); counts[type, default: 0] += 1
        switch type {
        case "tEXt": if let z = body.firstIndex(of: 0) { rows.append(("tEXt " + String(decoding: body[..<z], as: UTF8.self), String(String(decoding: body[(z + 1)...], as: UTF8.self).prefix(600)))) }
        case "iTXt": let p = body.split(separator: 0, maxSplits: 4, omittingEmptySubsequences: false)
            if p.count >= 5 { rows.append(("iTXt " + String(decoding: p[0], as: UTF8.self), String(String(decoding: p[4].dropFirst(0), as: UTF8.self).prefix(600)))) }
        case "zTXt": if let z = body.firstIndex(of: 0) { rows.append(("zTXt " + String(decoding: body[..<z], as: UTF8.self), "(sıkıştırılmış metin)")) }
        case "tIME": if body.count == 7 { rows.append(("tIME", String(format: "%04d-%02d-%02d %02d:%02d:%02d UTC", Int(body[0]) << 8 | Int(body[1]), body[2], body[3], body[4], body[5], body[6]))) }
        case "iCCP": if let z = body.firstIndex(of: 0) { rows.append(("iCCP profil", String(decoding: body[..<z], as: UTF8.self))) }
        case "eXIf": rows.append(("eXIf", "gömülü EXIF bloğu (\(len) bayt)"))
        case "IEND": end = i + 12 + len
        default: break
        }
        if type == "IEND" { break }
        i += 12 + len
    }
    rows.insert(("Chunk özeti", counts.sorted { $0.key < $1.key }.map { "\($0.key)×\($0.value)" }.joined(separator: " ")), at: 0)
    return (rows, max(0, d.count - end))
}
func exBmffWalk(_ d: [UInt8]) -> [(String, String)] {
    var rows = [(String, String)](), i = 0, types = [String]()
    while i + 8 <= d.count, types.count < 30 {
        var size = exBeU32(d, i); let t = exAscii(d, i + 4..<i + 8); var hdr = 8
        if size == 1, i + 16 <= d.count { size = exBeU32(d, i + 12); hdr = 16 }
        if size == 0 { size = d.count - i }
        if size < hdr { break }
        types.append("\(t)(\(size))")
        if t == "ftyp", i + hdr + 8 <= d.count {
            var brands = [exAscii(d, i + hdr..<i + hdr + 4)], j = i + hdr + 8
            while j + 4 <= min(i + size, d.count) { brands.append(exAscii(d, j..<j + 4)); j += 4 }
            rows.append(("ftyp markalar", brands.joined(separator: ", ")))
        }
        i += size
    }
    rows.insert(("Üst kutular", types.joined(separator: " ")), at: 1 <= rows.count ? 1 : 0)
    return rows
}
let exSignatures: [(String, ExSev, String)] = [
    ("photoshop", .low, "Adobe Photoshop izi (düzenlenmiş olabilir)"), ("lightroom", .low, "Adobe Lightroom izi"), ("adobe", .info, "Adobe imzası"),
    ("gimp", .low, "GIMP izi"), ("snapseed", .low, "Snapseed izi"), ("picsart", .low, "PicsArt izi"), ("facetune", .low, "Facetune izi (yüz rötuşu)"),
    ("vsco", .info, "VSCO izi"), ("canva", .info, "Canva izi"), ("capcut", .info, "CapCut izi"), ("imagemagick", .low, "ImageMagick ile işlenmiş"),
    ("exiftool", .low, "ExifTool ile işlenmiş (metadata değiştirilmiş olabilir)"), ("midjourney", .high, "YAPAY ZEKÂ: Midjourney izi"),
    ("stable diffusion", .high, "YAPAY ZEKÂ: Stable Diffusion izi"), ("stablediffusion", .high, "YAPAY ZEKÂ: Stable Diffusion izi"),
    ("dall-e", .high, "YAPAY ZEKÂ: DALL·E izi"), ("openai", .high, "OpenAI izi"), ("chatgpt", .high, "ChatGPT izi"), ("firefly", .medium, "Adobe Firefly (AI) izi olabilir"),
    ("comfyui", .high, "YAPAY ZEKÂ: ComfyUI iş akışı"), ("automatic1111", .high, "YAPAY ZEKÂ: AUTOMATIC1111"), ("novelai", .high, "YAPAY ZEKÂ: NovelAI"),
    ("trainedalgorithmicmedia", .high, "IPTC DigitalSourceType: yapay zekâ üretimi"), ("c2pa", .info, "C2PA / Content Credentials köken kaydı"),
    ("contentcredentials", .info, "Content Credentials köken kaydı"), ("whatsapp", .info, "WhatsApp izi"), ("telegram", .info, "Telegram izi"), ("screenshot", .info, "Ekran görüntüsü izi")]

// MARK: - Ana analiz (senkron, ağır)
func exAnalyze(_ data: Data, _ url: URL?) -> ExReport {
    var R = ExReport()
    func sec(_ t: String, _ rows: [(String, String)]) { if !rows.isEmpty { R.sections.append(ExSection(title: t, rows: rows)) } }
    func add(_ s: ExSev, _ t: String) { if !R.finds.contains(where: { $0.text == t }) { R.finds.append(ExFind(sev: s, text: t)) } }
    guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { add(.high, "Dosya görüntü olarak çözülemedi"); return R }
    let bytes = [UInt8](data)
    let utType = (CGImageSourceGetType(src) as String?) ?? "?"
    let props = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any]) ?? [:]
    var raw = [String: [String: Any]](), top = [String: Any]()
    for (k, v) in props { if let d = v as? [String: Any] { raw[k.trimmingCharacters(in: CharacterSet(charactersIn: "{}"))] = d } else { top[k] = v } }
    func g(_ k: String) -> Any? { raw["Exif"]?[k] ?? raw["TIFF"]?[k] ?? top[k] ?? raw["ExifAux"]?[k] }
    func gs(_ k: String) -> String? { g(k).map(exFmt) }
    let W = Int(exNum(top["PixelWidth"]) ?? 0), H = Int(exNum(top["PixelHeight"]) ?? 0)

    // Özet
    var s: [(String, String)] = [("Biçim", "\(utType) (\(UTType(utType)?.localizedDescription ?? "?"))"),
                                 ("Boyut", "\(W)×\(H) px (\(String(format: "%.1f", Double(W * H) / 1e6)) MP)"),
                                 ("Dosya boyutu", ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file) + " (\(data.count) bayt)"),
                                 ("Görüntü sayısı", "\(CGImageSourceGetCount(src))")]
    if W * H > 0 { s.append(("Bit/piksel (sıkıştırma)", String(format: "%.2f", Double(data.count) * 8 / Double(W * H)))) }
    for (k, l) in [("ColorModel", "Renk modeli"), ("Depth", "Bit derinliği"), ("ProfileName", "Renk profili"), ("DPIWidth", "DPI"), ("HasAlpha", "Alfa kanalı"), ("Orientation", "Yönelim kodu")] { if let v = top[k] { s.append((l, exFmt(v))) } }
    if let u = url, let a = try? FileManager.default.attributesOfItem(atPath: u.path) {
        s.append(("Dosya adı", u.lastPathComponent))
        if let c = a[.creationDate] as? Date { s.append(("Dosya oluşturma (FS)", c.formatted(date: .abbreviated, time: .standard))) }
        if let m = a[.modificationDate] as? Date { s.append(("Dosya değişiklik (FS)", m.formatted(date: .abbreviated, time: .standard))) }
    }
    sec("Özet", s)

    // Cihaz / kimlik
    var dev = [(String, String)]()
    for (k, l) in [("Make", "Marka"), ("Model", "Model"), ("HostComputer", "Host cihaz"), ("Software", "Yazılım"), ("LensMake", "Lens markası"), ("LensModel", "Lens modeli"),
                   ("LensSpecification", "Lens özellikleri"), ("BodySerialNumber", "Gövde seri no"), ("LensSerialNumber", "Lens seri no"), ("CameraOwnerName", "Cihaz sahibi"),
                   ("ImageUniqueID", "Benzersiz görüntü ID"), ("Artist", "Sanatçı/Yazar"), ("Copyright", "Telif"), ("ImageDescription", "Açıklama"), ("UserComment", "Kullanıcı yorumu")] {
        if let v = gs(k), !v.isEmpty { dev.append((l, v)) }
    }
    sec("Cihaz & Kimlik", dev)
    if gs("BodySerialNumber") != nil { add(.high, "Kamera/cihaz SERİ NUMARASI gömülü: aynı cihazla çekilen tüm fotoğraflar sana bağlanabilir") }
    if gs("LensSerialNumber") != nil { add(.medium, "Lens seri numarası gömülü") }
    if let o = gs("CameraOwnerName") { add(.high, "Cihaz sahibi adı gömülü: \(o)") }
    if let a = gs("Artist") { add(.medium, "Yazar/sanatçı adı gömülü: \(a)") }
    if gs("ImageUniqueID") != nil { add(.low, "Benzersiz görüntü kimliği (ImageUniqueID) var: dosya takibi için kullanılabilir") }
    if let m = gs("Model") { add(.low, "Cihaz modeli açık: \(gs("Make") ?? "") \(m)") }
    if let u = gs("UserComment"), u.lowercased().contains("screenshot") { add(.info, "Ekran görüntüsü olarak işaretli") }

    // Çekim parametreleri
    var cap = [(String, String)]()
    let t = exNum(g("ExposureTime")), N = exNum(g("FNumber"))
    var iso = exNum((g("ISOSpeedRatings") as? [Any])?.first) ?? exNum(g("ISOSpeed"))
    if iso == nil { iso = exNum(g("ISOSpeedRatings")) }
    let f = exNum(g("FocalLength")), f35 = exNum(g("FocalLenIn35mmFilm"))
    if let t = t { cap.append(("Enstantane", t < 1 ? "1/\(Int((1 / t).rounded())) s" : "\(t) s")) }
    if let N = N { cap.append(("Diyafram", "f/\(N)")) }
    if let i = iso { cap.append(("ISO", "\(Int(i))")) }
    if let f = f { cap.append(("Odak uzaklığı", "\(f) mm")) }
    if let f35 = f35, f35 > 0 { cap.append(("35mm eşdeğeri", "\(Int(f35)) mm (yatay görüş açısı ≈ \(Int(2 * atan(36 / (2 * f35)) * 180 / .pi))°)")) }
    if let t = t, let N = N, let i = iso, t > 0, N > 0, i > 0 {
        let ev = log2(N * N / t) - log2(i / 100); R.ev = ev
        cap.append(("EV100 (sahne parlaklığı)", String(format: "%.1f → %@", ev, ev >= 13 ? "güneşli dış mekân" : ev >= 10 ? "bulutlu/gölge" : ev >= 6 ? "iç mekân/akşam" : "karanlık/gece")))
    }
    if let e = exNum(g("ExposureBiasValue")) { cap.append(("Pozlama telafisi", "\(e) EV")) }
    let prog = ["Tanımsız", "Manuel", "Normal", "Diyafram öncelikli", "Enstantane öncelikli", "Yaratıcı", "Aksiyon", "Portre", "Manzara"]
    if let p = exNum(g("ExposureProgram")), Int(p) < prog.count { cap.append(("Pozlama programı", prog[Int(p)])) }
    let met = [0: "Bilinmiyor", 1: "Ortalama", 2: "Merkez ağırlıklı", 3: "Spot", 4: "Çok noktalı", 5: "Desen", 6: "Kısmi"]
    if let p = exNum(g("MeteringMode")) { cap.append(("Ölçüm modu", met[Int(p)] ?? "\(Int(p))")) }
    if let fl = exNum(g("Flash")) {
        let v = Int(fl), mode = (v >> 3) & 3
        cap.append(("Flaş", "\(v & 1 == 1 ? "ATEŞLENDİ" : "ateşlenmedi")\(mode == 1 ? ", zorunlu" : mode == 2 ? ", bastırılmış" : mode == 3 ? ", otomatik" : "")\(v & 64 != 0 ? ", kırmızı göz azaltma" : "") (kod \(v))"))
    }
    for (k, l) in [("DigitalZoomRatio", "Dijital zoom"), ("WhiteBalance", "Beyaz dengesi"), ("SceneCaptureType", "Sahne tipi"), ("BrightnessValue", "Parlaklık değeri"), ("SubjectDistance", "Özne mesafesi"), ("ColorSpace", "Renk uzayı"), ("ExifVersion", "EXIF sürümü")] { if let v = gs(k) { cap.append((l, v)) } }
    sec("Çekim Parametreleri (türetilmiş)", cap)

    // Zaman damgaları
    let offStr = gs("OffsetTimeOriginal") ?? gs("OffsetTime")
    let offMin = exParseOffset(offStr); R.offsetMin = offMin
    let dtoS = gs("DateTimeOriginal"), dtS = raw["TIFF"]?["DateTime"] as? String
    var tm = [(String, String)]()
    for (k, l) in [("DateTimeOriginal", "Çekim zamanı (Original)"), ("DateTimeDigitized", "Sayısallaştırma"), ("OffsetTimeOriginal", "Saat dilimi farkı (Original)"), ("OffsetTime", "Saat dilimi farkı"), ("SubsecTimeOriginal", "Alt saniye")] { if let v = gs(k) { tm.append((l, v)) } }
    if let v = dtS { tm.append(("Son kayıt/düzenleme (TIFF DateTime)", v)) }
    let local = exParseDate(dtoS, offsetMin: offMin)
    var gpsUTC: Date?
    if let gp = raw["GPS"], let ds = gp["DateStamp"] as? String, let ts = gp["TimeStamp"] as? String { gpsUTC = exParseDate("\(ds) \(String(ts.prefix(8)))", offsetMin: 0); tm.append(("GPS UTC zamanı", "\(ds) \(ts)")) }
    if let l = local, let gu = gpsUTC {
        if offMin != nil {
            let d = abs(l.timeIntervalSince(gu))
            if d > 120 { add(.medium, "EXIF saati ile GPS UTC saati \(Int(d / 60)) dk farklı: saat elle değiştirilmiş veya sahte olabilir") }
            else { tm.append(("Tutarlılık", "EXIF saati ile GPS UTC uyumlu (fark \(Int(d)) sn)")) }
        } else {
            let diff = l.timeIntervalSince(gu), r = (diff / 900).rounded() * 900
            tm.append(("GPS'ten çıkarılan saat dilimi", exOffsetStr(Int(r / 60)) + (abs(diff - r) < 180 ? "" : " (⚠ yuvarlanamadı, fark \(Int(diff)) sn)")))
            if abs(diff - r) >= 180 { add(.medium, "EXIF yerel saati ile GPS UTC saati tutarsız (ofset fark \(Int(diff - r)) sn)") }
        }
    }
    if let a = exParseDate(dtoS, offsetMin: 0), let b = dtS.flatMap({ exParseDate($0, offsetMin: 0) }) {
        let d = b.timeIntervalSince(a)
        if d > 86400 { add(.low, "Dosya çekimden \(Int(d / 86400)) gün sonra yeniden kaydedilmiş/düzenlenmiş") }
        else if d > 5 && gs("Software") != nil { add(.info, "Dosya çekimden \(Int(d)) sn sonra yeniden kaydedilmiş") }
    }
    R.utc = gpsUTC ?? (offMin != nil ? local : nil)
    sec("Zaman Damgaları", tm)

    // GPS
    if let gp = raw["GPS"], var lat = exNum(gp["Latitude"]), var lon = exNum(gp["Longitude"]) {
        if (gp["LatitudeRef"] as? String) == "S" { lat = -abs(lat) }
        if (gp["LongitudeRef"] as? String) == "W" { lon = -abs(lon) }
        R.lat = lat; R.lon = lon
        var rows: [(String, String)] = [("Enlem/Boylam", String(format: "%.6f, %.6f", lat, lon)), ("DMS", exDMS(lat, pos: "N", neg: "S") + "  " + exDMS(lon, pos: "E", neg: "W")), ("Geohash", exGeohash(lat, lon)),
                                        ("Apple Maps", "https://maps.apple.com/?ll=\(lat),\(lon)"), ("Google Maps", "https://maps.google.com/?q=\(lat),\(lon)")]
        if var a = exNum(gp["Altitude"]) { if exNum(gp["AltitudeRef"]) == 1 { a = -a }; R.alt = a; rows.append(("Rakım", String(format: "%.1f m", a))) }
        if let sp = exNum(gp["Speed"]) {
            let ref = (gp["SpeedRef"] as? String) ?? "K", kmh = ref == "M" ? sp * 1.609 : ref == "N" ? sp * 1.852 : sp
            rows.append(("Çekim anı hızı", String(format: "%.1f km/h", kmh)))
            if kmh > 15 { add(.medium, String(format: "Çekim anında hareket halindeydin (%.0f km/h): araç/ulaşım bilgisi çıkarılabilir", kmh)) }
        }
        if let d = exNum(gp["ImgDirection"]) { rows.append(("Kamera yönü", String(format: "%.0f° (%@)", d, (gp["ImgDirectionRef"] as? String) == "M" ? "manyetik" : "gerçek kuzey"))); add(.medium, "Kameranın baktığı yön (pusula) kayıtlı: çekim noktası ve hedef çıkarılabilir") }
        if let d = exNum(gp["DestBearing"]) { rows.append(("Hedef yön", String(format: "%.0f°", d))) }
        if let h = exNum(gp["HPositioningError"]) { rows.append(("Yatay doğruluk", String(format: "±%.0f m", h))) }
        if let d = exNum(gp["DOP"]) { rows.append(("DOP", "\(d)")) }
        sec("Konum (GPS)", rows)
        add(.high, String(format: "TAM KONUM gömülü (%.5f, %.5f): paylaşırsan çekim yeri/ev/iş yeri ifşa olabilir", lat, lon))
        if let u = R.utc {
            let sn = exSun(u, lat, lon)
            sec("Güneş Konumu (hesaplanan)", [("Azimut / yükseklik", String(format: "%.1f° / %.1f°", sn.az, sn.el)), ("Durum", sn.el > 0 ? "gündüz" : sn.el > -6 ? "alacakaranlık" : "gece")])
            if let ev = R.ev {
                if sn.el < -10 && ev > 11 { add(.medium, "Güneş ufkun \(Int(-sn.el))° altında ama sahne gündüz parlaklığında (EV \(Int(ev))): saat/konum sahte olabilir (ya da yapay aydınlatma)") }
                if sn.el > 25 && ev < 3 { add(.low, "Kayıtlı saatte güneş yüksek ama sahne çok karanlık: kapalı mekân/sahte saat olabilir") }
            }
        }
    }

    // Ham ImageIO verisi: HER anahtar
    if !top.isEmpty { sec("Ham: Genel", top.sorted { $0.key < $1.key }.map { ($0.key, exFmt($0.value)) }) }
    for (k, d) in raw.sorted(by: { $0.key < $1.key }) where k != "GPS" || R.lat == nil { sec("Ham: \(k)", d.sorted { $0.key < $1.key }.map { ($0.key, exFmt($0.value)) }) }
    if raw["MakerApple"] != nil { add(.low, "Apple MakerNote var: cihaza özgü iç veriler (sensör/çalışma durumu) taşır") }
    if raw["IPTC"] != nil { add(.medium, "IPTC bloğu var: başlık/anahtar kelime/telif/iletişim bilgisi içerebilir") }

    // XMP
    if let md = CGImageSourceCopyMetadataAtIndex(src, 0, nil) {
        var xmp = [(String, String)]()
        CGImageMetadataEnumerateTagsUsingBlock(md, nil, nil) { _, tag in
            let n = (CGImageMetadataTagCopyName(tag) as String?) ?? "?", p = (CGImageMetadataTagCopyPrefix(tag) as String?) ?? ""
            xmp.append(("\(p):\(n)", String(exFmt(CGImageMetadataTagCopyValue(tag) as Any).prefix(500)))); return true
        }
        sec("XMP (\(xmp.count) etiket)", xmp.sorted { $0.0 < $1.0 })
        for (k, v) in xmp {
            let kl = k.lowercased()
            if kl.contains("creatortool") { add(.low, "XMP CreatorTool: \(v)") }
            if kl.contains("history") || kl.contains("derivedfrom") { add(.low, "XMP düzenleme geçmişi / türetilmiş-kaynak kaydı var (\(k))") }
            if kl.contains("digitalsourcetype"), v.lowercased().contains("algorithmic") { add(.high, "XMP DigitalSourceType: yapay zekâ üretimi/işlemi") }
            if kl.contains("creator") && !kl.contains("tool") || kl.contains("rights") || kl.contains("email") || kl.contains("phone") { add(.medium, "XMP kimlik/iletişim alanı: \(k) = \(v.prefix(60))") }
        }
    }

    // Dosya yapısı
    if utType.contains("jpeg") {
        let w = exJpegWalk(bytes)
        sec("JPEG Yapısı", w.rows + (w.quality.map { [("Tahmini JPEG kalitesi", "≈ \($0) (DQT'den)")] } ?? []))
        if w.trailing > 0 { add(w.kind.hasPrefix("tanımsız") || w.kind.hasPrefix("ZIP") || w.kind.hasPrefix("RAR") || w.kind.hasPrefix("7") ? .high : .info, "EOI sonrası \(w.trailing) bayt ek veri: \(w.kind)") }
        if let q = w.quality, q < 70 { add(.info, "Düşük JPEG kalitesi (≈\(q)): çok kez yeniden sıkıştırılmış/mesajlaşma uygulamasından geçmiş olabilir") }
    } else if utType.contains("png") {
        let w = exPngWalk(bytes); sec("PNG Chunk'ları", w.rows)
        for (k, v) in w.rows where k.hasPrefix("tEXt") || k.hasPrefix("iTXt") {
            let kl = k.lowercased()
            if kl.contains("parameters") || kl.contains("prompt") || kl.contains("workflow") || kl.contains("sd-metadata") { add(.high, "PNG metni yapay zekâ üretim parametresi içeriyor (\(k)): \(v.prefix(80))") }
        }
        if w.trailing > 0 { add(.high, "IEND sonrası \(w.trailing) bayt ek veri (gizli yük olabilir)") }
    } else if utType.contains("heic") || utType.contains("heif") || utType.contains("avif") { sec("ISO-BMFF Yapısı", exBmffWalk(bytes)) }

    // Yardımcı veriler
    var aux = [(String, String)]()
    let auxTypes: [(String, CFString)] = [("Derinlik (Depth)", kCGImageAuxiliaryDataTypeDepth), ("Disparity", kCGImageAuxiliaryDataTypeDisparity), ("Portre efekti matte", kCGImageAuxiliaryDataTypePortraitEffectsMatte),
                                         ("HDR gain map", kCGImageAuxiliaryDataTypeHDRGainMap), ("Cilt matte", kCGImageAuxiliaryDataTypeSemanticSegmentationSkinMatte), ("Saç matte", kCGImageAuxiliaryDataTypeSemanticSegmentationHairMatte),
                                         ("Diş matte", kCGImageAuxiliaryDataTypeSemanticSegmentationTeethMatte), ("Gözlük matte", kCGImageAuxiliaryDataTypeSemanticSegmentationGlassesMatte)]
    for (n, t) in auxTypes where CGImageSourceCopyAuxiliaryDataInfoAtIndex(src, 0, t) != nil { aux.append((n, "mevcut")) }
    if aux.contains(where: { $0.0.hasPrefix("Derinlik") || $0.0.hasPrefix("Disparity") || $0.0.contains("matte") && !$0.0.hasPrefix("HDR") }) { add(.low, "Derinlik/matte verisi gömülü: kişi/yüz bölütlemesi ve 3B sahne bilgisi taşır") }
    if let main = exThumb(src, 128, transform: false, embeddedOnly: false), let emb = exThumb(src, 0, transform: false, embeddedOnly: true) {
        let dist = (exDHash(main) ^ exDHash(emb)).nonzeroBitCount
        aux.append(("Gömülü küçük resim", "\(emb.width)×\(emb.height) | ana görselle dHash farkı: \(dist)/64"))
        let ra = Double(max(emb.width, emb.height)) / Double(max(1, min(emb.width, emb.height))), rb = Double(max(W, H)) / Double(max(1, min(W, H)))
        if abs(ra - rb) > 0.03 { add(.medium, "Gömülü küçük resmin oranı ana görselle uyuşmuyor: görsel kırpılmış/düzenlenmiş olabilir") }
        else if dist > 16 { add(.low, "Gömülü küçük resim ana görselden farklı içerikte (dHash farkı \(dist)): düzenleme izi olabilir") }
    }
    sec("Gömülü / Yardımcı Veri", aux)

    // Parmak izi
    var fp: [(String, String)] = [("SHA-256", SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()),
                                  ("SHA-1", Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()),
                                  ("MD5", Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined())]
    var cnt = [Int](repeating: 0, count: 256); for b in bytes { cnt[Int(b)] += 1 }
    let ent = cnt.reduce(0.0) { $0 + ($1 == 0 ? 0 : -Double($1) / Double(bytes.count) * log2(Double($1) / Double(bytes.count))) }
    fp.append(("Bayt entropisi", String(format: "%.3f / 8", ent)))
    if let th = exThumb(src, 256, transform: false, embeddedOnly: false) { fp.append(("Algısal hash (dHash)", String(format: "%016llx", exDHash(th)))) }
    sec("Parmak İzi", fp)

    // Gömülü metin izleri
    var cur = [UInt8](), buf = "", i = 0
    while i < min(bytes.count, 12_000_000), buf.count < 600_000 {
        let b = bytes[i]
        if b >= 0x20 && b < 0x7F { cur.append(b) } else { if cur.count >= 6 { buf += String(decoding: cur, as: UTF8.self) + "\n" }; cur.removeAll(keepingCapacity: true) }
        i += 1
    }
    let low = buf.lowercased()
    for (k, sv, d) in exSignatures where low.contains(k) { add(sv, d) }
    var tr = [(String, String)]()
    let em = exRx(#"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, buf), ur = exRx(#"https?://[^\s"'<>]{4,80}"#, buf), ip = exRx(#"\b(?:\d{1,3}\.){3}\d{1,3}\b"#, buf)
    if !em.isEmpty { tr.append(("E-posta", em.joined(separator: ", "))); add(.high, "Dosya içinde e-posta adresi bulundu: \(em.first!)") }
    if !ur.isEmpty { tr.append(("URL", ur.joined(separator: "\n"))) }
    if !ip.isEmpty { tr.append(("IP benzeri", ip.joined(separator: ", "))) }
    sec("Gömülü Metin İzleri", tr)

    if raw["Exif"] == nil && raw["GPS"] == nil && raw["TIFF"] == nil { add(.info, "EXIF/GPS/TIFF yok: metadata zaten temizlenmiş (mesajlaşma uygulaması/ekran görüntüsü/metadata sıyırıcı) olabilir") }
    R.thumb = exThumb(src, 900, transform: true, embeddedOnly: false)
    return R
}

// MARK: - Canlı sorgular + temizleme
func exAssetSection(_ id: String) async -> ExSection? {
    let st = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    guard st == .authorized || st == .limited, let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
    var r = [(String, String)]()
    if let d = a.creationDate { r.append(("Kitaplık oluşturma", d.formatted(date: .abbreviated, time: .standard))) }
    if let d = a.modificationDate { r.append(("Kitaplık değişiklik", d.formatted(date: .abbreviated, time: .standard))) }
    if let l = a.location { r.append(("Kitaplık konumu", String(format: "%.6f, %.6f | rakım %.0f m | ±%.0f m | hız %.1f m/s | yön %.0f°", l.coordinate.latitude, l.coordinate.longitude, l.altitude, l.horizontalAccuracy, l.speed, l.course))) }
    var sub = [String]()
    for (o, n) in [(PHAssetMediaSubtype.photoScreenshot, "ekran görüntüsü"), (.photoLive, "Live Photo"), (.photoHDR, "HDR"), (.photoPanorama, "panorama"), (.photoDepthEffect, "portre/derinlik")] where a.mediaSubtypes.contains(o) { sub.append(n) }
    if !sub.isEmpty { r.append(("Alt türler", sub.joined(separator: ", "))) }
    r.append(("Kaynak", a.sourceType.contains(.typeCloudShared) ? "paylaşılan iCloud albümü" : a.sourceType.contains(.typeiTunesSynced) ? "iTunes/Finder ile senkronize" : "kullanıcı kitaplığı"))
    r.append(("Favori / Gizli", "\(a.isFavorite) / \(a.isHidden)"))
    if let b = a.burstIdentifier { r.append(("Seri çekim ID", b)) }
    let res = PHAssetResource.assetResources(for: a)
    for x in res { r.append(("Kaynak dosya", "\(x.originalFilename) | \(x.uniformTypeIdentifier) | tür \(x.type.rawValue)")) }
    if res.contains(where: { $0.type == .adjustmentData || $0.type == .fullSizePhoto }) { r.append(("Düzenleme", "Fotoğraf Uygulaması'nda DÜZENLENMİŞ (orijinal + ayar verisi var)")) }
    return ExSection(title: "Fotoğraf Kitaplığı Kayıtları", rows: r)
}
func exWeatherText(_ c: Int) -> String {
    switch c { case 0: return "açık"; case 1...3: return "az bulutlu/parçalı/kapalı"; case 45, 48: return "sis"; case 51...57: return "çise"; case 61...67: return "yağmur"; case 71...77: return "kar"; case 80...82: return "sağanak"; case 95...99: return "fırtına"; default: return "kod \(c)" }
}
func exClean(_ data: Data) -> URL? {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil), let t = CGImageSourceGetType(src) else { return nil }
    let out = NSMutableData()
    guard let dst = CGImageDestinationCreateWithData(out, t, 1, nil) else { return nil }
    let p = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any]) ?? [:]
    var o: [CFString: Any] = [kCGImageMetadataShouldExcludeGPS: true, kCGImageMetadataShouldExcludeXMP: true, kCGImagePropertyExifDictionary: kCFNull as Any,
                              kCGImagePropertyGPSDictionary: kCFNull as Any, kCGImagePropertyTIFFDictionary: kCFNull as Any, kCGImagePropertyIPTCDictionary: kCFNull as Any,
                              kCGImagePropertyMakerAppleDictionary: kCFNull as Any, kCGImagePropertyExifAuxDictionary: kCFNull as Any]
    if let or = p["Orientation"] { o[kCGImagePropertyOrientation] = or }
    CGImageDestinationAddImageFromSource(dst, src, 0, o as CFDictionary)
    guard CGImageDestinationFinalize(dst) else { return nil }
    let ext = UTType(t as String)?.preferredFilenameExtension ?? "jpg"
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("temiz_\(UUID().uuidString.prefix(6)).\(ext)")
    return (try? (out as Data).write(to: u)) != nil ? u : nil
}

@MainActor
final class ExifModel: ObservableObject {
    @Published var report: ExReport?
    @Published var preview: UIImage?
    @Published var busy = false
    @Published var status = ""
    @Published var cleanURL: URL?
    var data: Data?

    func load(_ d: Data, url: URL?, assetID: String?) async {
        busy = true; data = d; report = nil; preview = nil; cleanURL = nil; status = "Metadata çözülüyor…"
        var r = await Task.detached(priority: .userInitiated) { exAnalyze(d, url) }.value
        if let t = r.thumb { preview = UIImage(cgImage: t) }
        report = r
        if let id = assetID {
            status = "Fotoğraf kitaplığı kayıtları…"
            if let s = await exAssetSection(id) { report?.sections.insert(s, at: 1) }
        }
        if let lat = r.lat, let lon = r.lon {
            status = "Ters coğrafi kodlama (canlı)…"
            var rows = [(String, String)]()
            if let pm = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lon)).first {
                for (l, v) in [("Yer adı", pm.name), ("Cadde", [pm.thoroughfare, pm.subThoroughfare].compactMap { $0 }.joined(separator: " ")), ("Mahalle", pm.subLocality), ("İlçe/Şehir", pm.locality),
                               ("İl/Eyalet", pm.administrativeArea), ("Alt bölge", pm.subAdministrativeArea), ("Posta kodu", pm.postalCode), ("Ülke", [pm.country, pm.isoCountryCode].compactMap { $0 }.joined(separator: " / ")),
                               ("İlgi alanı", pm.areasOfInterest?.joined(separator: ", ")), ("Su kütlesi", pm.inlandWater ?? pm.ocean)] { if let v = v, !v.isEmpty { rows.append((l, v)) } }
                if let tz = pm.timeZone, let u = r.utc {
                    let off = tz.secondsFromGMT(for: u) / 60
                    rows.append(("Konumun saat dilimi", "\(tz.identifier) (\(exOffsetStr(off)))"))
                    if let o = r.offsetMin, o != off { r.finds.append(ExFind(sev: .medium, text: "EXIF saat dilimi (\(exOffsetStr(o))) konumun saat diliminden (\(exOffsetStr(off))) farklı: kamera saati yanlış/elle değiştirilmiş veya konum sahte olabilir")) }
                }
                if let a = pm.name, let s = [pm.thoroughfare].compactMap({ $0 }).first { r.finds.append(ExFind(sev: .high, text: "Konum bir adrese çözüldü: \(a), \(s), \(pm.locality ?? "")")) }
            } else { rows.append(("Durum", "Adres çözülemedi (çevrimdışı/sınır)")) }
            report?.sections.append(ExSection(title: "Canlı: Adres (Apple geocoder)", rows: rows))
            if let u = r.utc {
                status = "Hava durumu arşivi (canlı)…"
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC"); let day = f.string(from: u)
                let url = URL(string: "https://archive-api.open-meteo.com/v1/archive?latitude=\(lat)&longitude=\(lon)&start_date=\(day)&end_date=\(day)&hourly=temperature_2m,cloud_cover,precipitation,wind_speed_10m,weather_code,is_day&timezone=UTC")!
                var w = [(String, String)]()
                if let (dd, _) = try? await URLSession.shared.data(from: url), let j = try? JSONSerialization.jsonObject(with: dd) as? [String: Any], let h = j["hourly"] as? [String: Any] {
                    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
                    let i = cal.component(.hour, from: u)
                    func v(_ k: String) -> Double? { ((h[k] as? [Any])?.indices.contains(i) == true) ? exNum((h[k] as? [Any])?[i]) : nil }
                    if let tt = v("temperature_2m") { w.append(("Sıcaklık", "\(tt) °C")) }
                    if let c = v("cloud_cover") { w.append(("Bulut", "%\(Int(c))")) }
                    if let p = v("precipitation") { w.append(("Yağış", "\(p) mm")) }
                    if let ws = v("wind_speed_10m") { w.append(("Rüzgâr", "\(ws) km/h")) }
                    if let wc = v("weather_code") { w.append(("Durum", exWeatherText(Int(wc)))) }
                    if let d = v("is_day") {
                        w.append(("Gün/Gece (arşiv)", d == 1 ? "gündüz" : "gece"))
                        if d == 0, let ev = r.ev, ev > 11 { r.finds.append(ExFind(sev: .medium, text: "Arşiv verisine göre o saatte gece, ama sahne gündüz parlaklığında: zaman/konum tutarsız")) }
                    }
                    if let el = exNum(j["elevation"]) {
                        w.append(("Arazi yüksekliği (DEM)", "\(el) m"))
                        if let a = r.alt, abs(a - el) > 150 { r.finds.append(ExFind(sev: .low, text: String(format: "EXIF rakımı (%.0f m) arazi yüksekliğinden (%.0f m) çok farklı: konum değiştirilmiş olabilir (GPS rakımı hatalı da olabilir)", a, el))) }
                    }
                    if w.isEmpty { w.append(("Durum", "Arşivde bu saat için veri yok (çok yeni olabilir)")) }
                } else { w.append(("Durum", "Hava arşivine ulaşılamadı")) }
                report?.sections.append(ExSection(title: "Canlı: Hava durumu (Open-Meteo, o an)", rows: w))
            }
            report?.finds = r.finds
        }
        cleanURL = exClean(d)
        busy = false; status = ""
    }
}

// MARK: - Arayüz
struct ExPin: Identifiable { let id = UUID(); let c: CLLocationCoordinate2D }
struct ExMap: View {
    let c: CLLocationCoordinate2D
    @State private var region: MKCoordinateRegion
    init(_ c: CLLocationCoordinate2D) { self.c = c; _region = State(initialValue: MKCoordinateRegion(center: c, latitudinalMeters: 700, longitudinalMeters: 700)) }
    var body: some View { Map(coordinateRegion: $region, annotationItems: [ExPin(c: c)]) { MapMarker(coordinate: $0.c, tint: .red) }.frame(height: 220).cornerRadius(10) }
}

struct ExifView: View {
    @StateObject private var m = ExifModel()
    @State private var item: PhotosPickerItem?
    @State private var importing = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        PhotosPicker(selection: $item, matching: .images, photoLibrary: .shared()) { Label("Fotoğraf", systemImage: "photo") }.buttonStyle(.borderedProminent)
                        Button { importing = true } label: { Label("Dosyalar", systemImage: "folder") }.buttonStyle(.bordered)
                        if let r = m.report { ShareLink(item: r.text) { Label("Rapor", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered) }
                    }
                    if m.busy { HStack { ProgressView(); Text(m.status).font(.caption).foregroundColor(.gray) } }
                    if let img = m.preview { Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 260).cornerRadius(10).frame(maxWidth: .infinity) }
                    if let r = m.report {
                        let color: Color = r.score >= 12 ? .red : r.score >= 5 ? .yellow : .green
                        Text("Dijital iz risk puanı: \(r.score)").font(.headline).foregroundColor(color)
                        if let lat = r.lat, let lon = r.lon { ExMap(CLLocationCoordinate2D(latitude: lat, longitude: lon)) }
                        if let u = m.cleanURL { ShareLink(item: u) { Label("Metadata'sız temiz kopyayı paylaş", systemImage: "eye.slash") }.buttonStyle(.bordered).tint(.green) }
                        Text("BULGULAR (\(r.finds.count))").font(.caption.bold()).foregroundColor(.gray)
                        ForEach(r.finds.sorted { $0.sev.rawValue > $1.sev.rawValue }) { f in
                            HStack(alignment: .top, spacing: 6) {
                                Text(f.sev.tag).font(.system(size: 9, weight: .bold, design: .monospaced)).padding(3).background(f.sev.color.opacity(0.25)).cornerRadius(4).foregroundColor(f.sev.color)
                                Text(f.text).font(.footnote)
                            }
                        }
                        ForEach(r.sections) { sec in
                            DisclosureGroup("\(sec.title) (\(sec.rows.count))") {
                                VStack(alignment: .leading, spacing: 5) {
                                    ForEach(Array(sec.rows.enumerated()), id: \.offset) { _, kv in
                                        VStack(alignment: .leading, spacing: 0) {
                                            Text(kv.0).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundColor(.cyan)
                                            Text(kv.1).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                                        }
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.font(.footnote)
                        }
                    } else if !m.busy { Text("Bir fotoğraf seç: tüm EXIF/XMP/IPTC/MakerNote, GPS, dosya yapısı, gömülü izler, canlı adres ve hava doğrulaması çıkarılır.").font(.footnote).foregroundColor(.gray) }
                }.padding()
            }.navigationTitle("dark_exif")
        }
        .onChange(of: item) { new in
            guard let new = new else { return }
            Task { if let d = try? await new.loadTransferable(type: Data.self) { await m.load(d, url: nil, assetID: new.itemIdentifier) } }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image]) { res in
            guard case .success(let u) = res else { return }
            let ok = u.startAccessingSecurityScopedResource(); defer { if ok { u.stopAccessingSecurityScopedResource() } }
            if let d = try? Data(contentsOf: u) { Task { await m.load(d, url: u, assetID: nil) } }
        }
    }
}
