// Sources/DarkExifAraclar.swift
import SwiftUI
import PhotosUI
import Photos
import ImageIO
import UniformTypeIdentifiers
import UIKit

// MARK: - Sonuç modeli
struct XAResult: Identifiable {
    let id = UUID()
    let name: String
    let url: URL?
    let thumb: UIImage?
    let lines: [String]
}

// MARK: - Sahte cihaz profilleri
private struct XAProfil {
    let make: String
    let model: String
    let software: String
    let lensMake: String?
    let lens: String?
    let focal: Double
    let focal35: Int
    let fN: Double
    let isoBase: Int
    let serial: Bool
}

private let xaProfiller: [XAProfil] = [
    XAProfil(make: "Apple", model: "iPhone 12", software: "17.4.1", lensMake: "Apple",
             lens: "iPhone 12 back dual wide camera 4.2mm f/1.6", focal: 4.2, focal35: 26, fN: 1.6, isoBase: 32, serial: false),
    XAProfil(make: "Apple", model: "iPhone 13", software: "17.5.1", lensMake: "Apple",
             lens: "iPhone 13 back dual wide camera 5.1mm f/1.6", focal: 5.1, focal35: 26, fN: 1.6, isoBase: 32, serial: false),
    XAProfil(make: "samsung", model: "SM-G991B", software: "G991BXXU9GXC1", lensMake: nil,
             lens: nil, focal: 5.4, focal35: 26, fN: 1.8, isoBase: 50, serial: false),
    XAProfil(make: "Google", model: "Pixel 6", software: "HDR+ 1.0.402215123zd", lensMake: nil,
             lens: nil, focal: 6.81, focal35: 25, fN: 1.85, isoBase: 50, serial: false),
    XAProfil(make: "Canon", model: "Canon EOS 90D", software: "Firmware Version 1.1.1", lensMake: "Canon",
             lens: "EF-S18-135mm f/3.5-5.6 IS USM", focal: 35, focal35: 56, fN: 5.6, isoBase: 100, serial: true),
    XAProfil(make: "SONY", model: "ILCE-7M3", software: "ILCE-7M3 v3.10", lensMake: "Sony",
             lens: "FE 35mm F1.8", focal: 35, focal35: 35, fN: 5.6, isoBase: 100, serial: true),
    XAProfil(make: "NIKON CORPORATION", model: "NIKON D5600", software: "Ver.1.03", lensMake: "Nikon",
             lens: "AF-S DX VR Zoom-Nikkor 18-55mm f/3.5-5.6G", focal: 28, focal35: 42, fN: 8, isoBase: 100, serial: true),
    XAProfil(make: "FUJIFILM", model: "X-T4", software: "Digital Camera X-T4 Ver1.20", lensMake: "Fujifilm",
             lens: "XF18-55mmF2.8-4 R LM OIS", focal: 23, focal35: 35, fN: 5.6, isoBase: 160, serial: true)
]

// MARK: - Sahte konumlar
private struct XASehir {
    let ad: String
    let lat: Double
    let lon: Double
    let alt: Double
    let tz: String
}

private let xaSehirler: [XASehir] = [
    XASehir(ad: "Lizbon", lat: 38.7223, lon: -9.1393, alt: 55, tz: "Europe/Lisbon"),
    XASehir(ad: "Madrid", lat: 40.4168, lon: -3.7038, alt: 650, tz: "Europe/Madrid"),
    XASehir(ad: "Prag", lat: 50.0755, lon: 14.4378, alt: 235, tz: "Europe/Prague"),
    XASehir(ad: "Viyana", lat: 48.2082, lon: 16.3738, alt: 190, tz: "Europe/Vienna"),
    XASehir(ad: "Atina", lat: 37.9838, lon: 23.7275, alt: 70, tz: "Europe/Athens"),
    XASehir(ad: "Bükreş", lat: 44.4268, lon: 26.1025, alt: 85, tz: "Europe/Bucharest"),
    XASehir(ad: "Varşova", lat: 52.2297, lon: 21.0122, alt: 100, tz: "Europe/Warsaw"),
    XASehir(ad: "Toronto", lat: 43.6532, lon: -79.3832, alt: 76, tz: "America/Toronto"),
    XASehir(ad: "Denver", lat: 39.7392, lon: -104.9903, alt: 1609, tz: "America/Denver"),
    XASehir(ad: "Mexico City", lat: 19.4326, lon: -99.1332, alt: 2240, tz: "America/Mexico_City"),
    XASehir(ad: "Buenos Aires", lat: -34.6037, lon: -58.3816, alt: 25, tz: "America/Argentina/Buenos_Aires"),
    XASehir(ad: "Santiago", lat: -33.4489, lon: -70.6693, alt: 520, tz: "America/Santiago"),
    XASehir(ad: "Tokyo", lat: 35.6762, lon: 139.6503, alt: 40, tz: "Asia/Tokyo"),
    XASehir(ad: "Seul", lat: 37.5665, lon: 126.9780, alt: 40, tz: "Asia/Seoul"),
    XASehir(ad: "Bangkok", lat: 13.7563, lon: 100.5018, alt: 5, tz: "Asia/Bangkok"),
    XASehir(ad: "Sydney", lat: -33.8688, lon: 151.2093, alt: 25, tz: "Australia/Sydney"),
    XASehir(ad: "Cape Town", lat: -33.9249, lon: 18.4241, alt: 25, tz: "Africa/Johannesburg"),
    XASehir(ad: "Nairobi", lat: -1.2921, lon: 36.8219, alt: 1795, tz: "Africa/Nairobi"),
    XASehir(ad: "Tiflis", lat: 41.7151, lon: 44.8271, alt: 400, tz: "Asia/Tbilisi"),
    XASehir(ad: "Lima", lat: -12.0464, lon: -77.0428, alt: 154, tz: "America/Lima")
]

let xaSehirAdlari: [String] = xaSehirler.map { $0.ad }

// MARK: - Yardımcılar
private func xaHex(_ n: Int) -> String {
    String((0..<n).map { _ in "0123456789abcdef".randomElement()! })
}
private func xaDigits(_ n: Int) -> String {
    String((0..<n).map { _ in "0123456789".randomElement()! })
}

func xaThumb(_ url: URL) -> UIImage? {
    guard let s = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    let o: [String: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways as String: true,
        kCGImageSourceCreateThumbnailWithTransform as String: true,
        kCGImageSourceThumbnailMaxPixelSize as String: 320
    ]
    guard let c = CGImageSourceCreateThumbnailAtIndex(s, 0, o as CFDictionary) else { return nil }
    return UIImage(cgImage: c)
}

/// Kaynakta kalan hassas izleri listeler.
private func xaFound(_ src: CGImageSource) -> [String] {
    var out = [String]()
    let p = (CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any]) ?? [:]
    let exif = (p["{Exif}"] as? [String: Any]) ?? [:]
    let tiff = (p["{TIFF}"] as? [String: Any]) ?? [:]
    let gps = (p["{GPS}"] as? [String: Any]) ?? [:]
    if !gps.isEmpty { out.append("GPS konumu") }
    if tiff["Make"] != nil || tiff["Model"] != nil { out.append("cihaz markası/modeli") }
    if tiff["Software"] != nil || tiff["HostComputer"] != nil { out.append("yazılım") }
    if tiff["Artist"] != nil || tiff["Copyright"] != nil || exif["CameraOwnerName"] != nil { out.append("sahip/yazar") }
    if exif["BodySerialNumber"] != nil || exif["LensSerialNumber"] != nil { out.append("seri no") }
    if exif["ImageUniqueID"] != nil { out.append("benzersiz görüntü ID") }
    if exif["DateTimeOriginal"] != nil || tiff["DateTime"] != nil { out.append("çekim zamanı") }
    if exif["LensModel"] != nil { out.append("lens bilgisi") }
    if p["{IPTC}"] != nil { out.append("IPTC") }
    if p.keys.contains(where: { $0.hasPrefix("{Maker") }) { out.append("MakerNote") }
    if let md = CGImageSourceCopyMetadataAtIndex(src, 0, nil),
       let tags = CGImageMetadataCopyTags(md) as? [CGImageMetadataTag] {
        let skip: Set<String> = ["tiff", "exif", "exifEX", "jfif", "aux"]
        let n = tags.filter { t in
            let pre = (CGImageMetadataTagCopyPrefix(t) as String?) ?? ""
            return !skip.contains(pre)
        }.count
        if n > 0 { out.append("XMP/ek metadata etiketi (\(n))") }
    }
    return out
}

/// Görüntüyü piksellerinden sıfırdan yazar: eski dosyadan hiçbir bayt taşınmaz.
private func xaWrite(_ data: Data, props: [String: Any], prefix: String) -> URL? {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
          let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any] else { return nil }
    let w = (p["PixelWidth"] as? NSNumber)?.intValue ?? 0
    let h = (p["PixelHeight"] as? NSNumber)?.intValue ?? 0
    guard max(w, h) > 0 else { return nil }
    let topts: [String: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways as String: true,
        kCGImageSourceCreateThumbnailWithTransform as String: true,
        kCGImageSourceShouldCacheImmediately as String: true,
        kCGImageSourceThumbnailMaxPixelSize as String: max(w, h)
    ]
    guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, topts as CFDictionary) else { return nil }

    var hasAlpha = true
    switch cg.alphaInfo {
    case .none, .noneSkipFirst, .noneSkipLast: hasAlpha = false
    default: hasAlpha = true
    }
    let supported = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
    var outType = UTType.jpeg
    if let t = CGImageSourceGetType(src) as String?, let u = UTType(t) {
        if u.conforms(to: .png) { outType = .png }
        else if (u.conforms(to: .heic) || u.conforms(to: .heif)) && supported.contains(UTType.heic.identifier) { outType = .heic }
    }
    if hasAlpha { outType = .png }

    let out = NSMutableData()
    guard let dst = CGImageDestinationCreateWithData(out, outType.identifier as CFString, 1, nil) else { return nil }
    var dp: [String: Any] = props
    dp[kCGImageDestinationLossyCompressionQuality as String] = 0.95
    dp[kCGImagePropertyOrientation as String] = 1
    CGImageDestinationAddImage(dst, cg, dp as CFDictionary)
    guard CGImageDestinationFinalize(dst) else { return nil }
    let ext = outType.preferredFilenameExtension ?? "jpg"
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("\(prefix)_\(xaHex(6)).\(ext)")
    do { try (out as Data).write(to: url) } catch { return nil }
    return url
}

private func xaSizeText(_ n: Int) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
}

// MARK: - Temizleme
func xaCleanRun(_ d: Data) -> XAResult {
    let before: [String] = CGImageSourceCreateWithData(d as CFData, nil).map { xaFound($0) } ?? []
    guard let url = xaWrite(d, props: [:], prefix: "temiz") else {
        return XAResult(name: "Hata", url: nil, thumb: nil, lines: ["Dosya görüntü olarak okunamadı."])
    }
    let after: [String] = CGImageSourceCreateWithURL(url as CFURL, nil).map { xaFound($0) } ?? []
    let newSize = (try? Data(contentsOf: url).count) ?? 0
    var l = [String]()
    l.append("Önce: " + (before.isEmpty ? "zaten temizdi" : before.joined(separator: ", ")))
    l.append(after.isEmpty ? "Sonra: iz bulunamadı ✓" : "Sonra kalan: " + after.joined(separator: ", "))
    l.append("Boyut: \(xaSizeText(d.count)) → \(xaSizeText(newSize))")
    return XAResult(name: url.lastPathComponent, url: url, thumb: xaThumb(url), lines: l)
}

// MARK: - Anonim (sahte ama tutarlı bilgi)
func xaAnonRun(_ d: Data, _ cityIdx: Int) -> XAResult {
    let before: [String] = CGImageSourceCreateWithData(d as CFData, nil).map { xaFound($0) } ?? []
    let prof = xaProfiller.randomElement()!
    let city = (cityIdx >= 0 && cityIdx < xaSehirler.count) ? xaSehirler[cityIdx] : xaSehirler.randomElement()!
    let tz = TimeZone(identifier: city.tz) ?? TimeZone(secondsFromGMT: 0)!
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz
    let base = Date().addingTimeInterval(-Double(Int.random(in: 20...700)) * 86400)
    var dc = cal.dateComponents([.year, .month, .day], from: base)
    dc.hour = Int.random(in: 10...14)
    dc.minute = Int.random(in: 0...59)
    dc.second = Int.random(in: 0...59)
    guard let local = cal.date(from: dc) else {
        return XAResult(name: "Hata", url: nil, thumb: nil, lines: ["Sahte zaman üretilemedi."])
    }
    let offMin = tz.secondsFromGMT(for: local) / 60
    let offStr = String(format: "%@%02d:%02d", offMin < 0 ? "-" : "+", abs(offMin) / 60, abs(offMin) % 60)
    func fmt(_ f: String, _ z: TimeZone) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = z
        df.dateFormat = f
        return df.string(from: local)
    }
    let utc = TimeZone(secondsFromGMT: 0)!
    let dts = fmt("yyyy:MM:dd HH:mm:ss", tz)

    // Pozlama: gündüz parlaklığıyla (EV100 ≈ 13–14) uyumlu
    let ev = Double.random(in: 12.8...14.2)
    let iso = Double(prof.isoBase)
    let t = prof.fN * prof.fN / (pow(2.0, ev) * iso / 100.0)
    let n = max(1, Int((1.0 / t).rounded()))
    let expo = 1.0 / Double(n)

    var exif: [String: Any] = [
        "DateTimeOriginal": dts,
        "DateTimeDigitized": dts,
        "SubsecTimeOriginal": String(format: "%02d", Int.random(in: 0...99)),
        "OffsetTime": offStr,
        "OffsetTimeOriginal": offStr,
        "OffsetTimeDigitized": offStr,
        "ExposureTime": expo,
        "FNumber": prof.fN,
        "ISOSpeedRatings": [Int(iso)],
        "FocalLength": prof.focal,
        "FocalLenIn35mmFilm": prof.focal35,
        "ExposureProgram": 2,
        "MeteringMode": 5,
        "Flash": 16,
        "WhiteBalance": 0,
        "ExposureBiasValue": 0.0,
        "ColorSpace": 1,
        "ExifVersion": [2, 3, 2],
        "ImageUniqueID": xaHex(32),
        "LensSpecification": [prof.focal, prof.focal, prof.fN, prof.fN]
    ]
    if let lm = prof.lensMake { exif["LensMake"] = lm }
    if let ln = prof.lens { exif["LensModel"] = ln }
    if prof.serial { exif["BodySerialNumber"] = xaDigits(10) }

    let tiff: [String: Any] = [
        "Make": prof.make,
        "Model": prof.model,
        "Software": prof.software,
        "DateTime": dts,
        "Orientation": 1
    ]

    let lat = city.lat + Double.random(in: -0.012...0.012)
    let lon = city.lon + Double.random(in: -0.012...0.012)
    let alt = max(0, city.alt + Double.random(in: -8...8))
    let gps: [String: Any] = [
        "Latitude": abs(lat),
        "LatitudeRef": lat >= 0 ? "N" : "S",
        "Longitude": abs(lon),
        "LongitudeRef": lon >= 0 ? "E" : "W",
        "Altitude": alt,
        "AltitudeRef": 0,
        "DateStamp": fmt("yyyy:MM:dd", utc),
        "TimeStamp": fmt("HH:mm:ss", utc),
        "HPositioningError": Double(Int.random(in: 5...12))
    ]

    let props: [String: Any] = ["{Exif}": exif, "{TIFF}": tiff, "{GPS}": gps]
    guard let url = xaWrite(d, props: props, prefix: "anonim") else {
        return XAResult(name: "Hata", url: nil, thumb: nil, lines: ["Dosya görüntü olarak okunamadı."])
    }

    // dark_exif'in kendi tutarlılık kontrolü
    let outData = (try? Data(contentsOf: url)) ?? Data()
    let rep = exAnalyze(outData, nil)
    let probs = rep.finds.filter { $0.sev.rawValue >= ExSev.medium.rawValue && !$0.text.hasPrefix("TAM KONUM") }

    var l = [String]()
    l.append("Önce (gerçek): " + (before.isEmpty ? "iz yoktu" : before.joined(separator: ", ")))
    l.append("Yazılan cihaz: \(prof.make) \(prof.model)")
    l.append("Yazılan konum: \(city.ad)")
    l.append("Yazılan zaman: \(dts) (UTC\(offStr))")
    l.append("Pozlama: f/\(prof.fN) · 1/\(n) s · ISO \(Int(iso))")
    if probs.isEmpty {
        l.append("dark_exif tutarlılık testi: sorun bulunmadı ✓")
    } else {
        l.append("dark_exif tutarlılık testi:")
        for f in probs { l.append("[\(f.sev.tag)] \(f.text)") }
    }
    return XAResult(name: url.lastPathComponent, url: url, thumb: xaThumb(url), lines: l)
}

// MARK: - Model
@MainActor
final class XAModel: ObservableObject {
    @Published var results: [XAResult] = []
    @Published var busy = false
    @Published var status = ""
    @Published var showShare = false
    @Published var savedMsg = ""

    func process(_ ins: [(Data, String)], anon: Bool, cityIdx: Int) async {
        busy = true
        results = []
        savedMsg = ""
        for (i, x) in ins.enumerated() {
            status = "İşleniyor \(i + 1)/\(ins.count)…"
            let d = x.0
            let r: XAResult = await Task.detached(priority: .userInitiated) {
                anon ? xaAnonRun(d, cityIdx) : xaCleanRun(d)
            }.value
            results.append(r)
        }
        busy = false
        status = ""
        Haptics.success()
    }

    func saveToPhotos() async {
        let st = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard st == .authorized || st == .limited else {
            savedMsg = "Fotoğraflar izni verilmedi."
            return
        }
        var n = 0
        for r in results {
            guard let u = r.url else { continue }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    let req = PHAssetCreationRequest.forAsset()
                    req.addResource(with: .photo, fileURL: u, options: nil)
                }
                n += 1
            } catch {}
        }
        savedMsg = "\(n) dosya Fotoğraflar'a kaydedildi."
    }
}

struct XAShare: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: urls, applicationActivities: nil)
    }
    func updateUIViewController(_ ui: UIActivityViewController, context: Context) {}
}

// MARK: - Arayüz
struct XAToolView: View {
    let anon: Bool
    @StateObject private var m = XAModel()
    @State private var items: [PhotosPickerItem] = []
    @State private var importing = false
    @State private var cityIdx = -1

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(anon ? "Anonim mod" : "Metadata temizle").font(.largeTitle.bold())
                Text(anon
                     ? "Gerçek cihaz, konum, zaman ve seri bilgileri silinir; yerine birbiriyle tutarlı sahte bilgiler yazılır. Yalnızca kendi fotoğrafların için kullan; belge/delil amaçlı kullanma. Piksel ve sıkıştırma izleri adli analizde fark edilebilir."
                     : "EXIF, GPS, XMP, IPTC, MakerNote ve eklenmiş ek veriler silinir. Temiz dosya piksellerden sıfırdan yazılır, orijinal dosyaya dokunulmaz.")
                    .font(.footnote).foregroundColor(.secondary)
                if anon {
                    Picker("Sahte konum", selection: $cityIdx) {
                        Text("Rastgele şehir").tag(-1)
                        ForEach(0..<xaSehirAdlari.count, id: \.self) { i in
                            Text(xaSehirAdlari[i]).tag(i)
                        }
                    }.pickerStyle(.menu)
                }
                HStack {
                    PhotosPicker(selection: $items, maxSelectionCount: 20, matching: .images) {
                        Label("Fotoğraf", systemImage: "photo")
                    }.buttonStyle(.borderedProminent)
                    Button { importing = true } label: { Label("Dosyalar", systemImage: "folder") }
                        .buttonStyle(.bordered)
                }
                if m.busy {
                    HStack { ProgressView(); Text(m.status).font(.caption).foregroundColor(.gray) }
                }
                ForEach(m.results) { r in
                    HStack(alignment: .top, spacing: 10) {
                        if let t = r.thumb {
                            Image(uiImage: t).resizable().scaledToFill()
                                .frame(width: 72, height: 72).clipped().cornerRadius(8)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(r.lines.enumerated()), id: \.offset) { _, s in
                                Text(s).font(.footnote)
                            }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.06))
                    .cornerRadius(10)
                }
                if m.results.contains(where: { $0.url != nil }) {
                    VStack(alignment: .leading, spacing: 8) {
                        Button { m.showShare = true } label: {
                            Label("Paylaş / Dosyalar'a kaydet", systemImage: "square.and.arrow.up")
                        }.buttonStyle(.bordered)
                        Button { Task { await m.saveToPhotos() } } label: {
                            Label("Fotoğraflar'a kaydet", systemImage: "photo.on.rectangle")
                        }.buttonStyle(.bordered)
                    }
                }
                if !m.savedMsg.isEmpty { Text(m.savedMsg).font(.footnote).foregroundColor(.secondary) }
            }
            .padding()
        }
        .sheet(isPresented: $m.showShare) {
            XAShare(urls: m.results.compactMap { $0.url })
        }
        .onChange(of: items) { new in
            guard !new.isEmpty else { return }
            let picked = new
            Task {
                var ins: [(Data, String)] = []
                for it in picked {
                    if let d = try? await it.loadTransferable(type: Data.self) { ins.append((d, "Fotoğraf")) }
                }
                items = []
                await m.process(ins, anon: anon, cityIdx: cityIdx)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: true) { res in
            guard case .success(let urls) = res else { return }
            var ins: [(Data, String)] = []
            for u in urls {
                let ok = u.startAccessingSecurityScopedResource()
                if let d = try? Data(contentsOf: u) { ins.append((d, u.lastPathComponent)) }
                if ok { u.stopAccessingSecurityScopedResource() }
            }
            Task { await m.process(ins, anon: anon, cityIdx: cityIdx) }
        }
    }
}

struct ExifSarmal: View {
    @State private var mod = 0
    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $mod) {
                Text("Analiz").tag(0)
                Text("Temizle").tag(1)
                Text("Anonim").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            ZStack {
                ExifView()
                    .opacity(mod == 0 ? 1 : 0)
                    .allowsHitTesting(mod == 0)
                    .accessibilityHidden(mod != 0)
                XAToolView(anon: false)
                    .opacity(mod == 1 ? 1 : 0)
                    .allowsHitTesting(mod == 1)
                    .accessibilityHidden(mod != 1)
                XAToolView(anon: true)
                    .opacity(mod == 2 ? 1 : 0)
                    .allowsHitTesting(mod == 2)
                    .accessibilityHidden(mod != 2)
            }
        }
    }
}
