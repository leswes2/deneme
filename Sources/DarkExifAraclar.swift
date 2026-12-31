// Sources/DarkExifAraclar.swift
import SwiftUI
import PhotosUI
import Photos
import ImageIO
import UniformTypeIdentifiers
import UIKit

struct XAResult: Identifiable {
    let id = UUID()
    let name: String
    let url: URL?
    let thumb: UIImage?
    let lines: [String]
}

/// -1 = Otomatik
struct XAAyar: Equatable {
    var ulke = -1
    var sehir = -1
    var semt = -1
    var cihaz = -1
    var koordinat = ""
    var elleTarih = false
    var tarih = Date()
}

let xaSehirAdlari: [String] = XV.ulkeler.flatMap { $0.sehirler.map { $0.ad } }

private func xaHex(_ n: Int) -> String {
    String((0..<n).map { _ in "0123456789abcdef".randomElement()! })
}
private func xaSec<T>(_ dizi: [T], _ i: Int) -> T? {
    dizi.indices.contains(i) ? dizi[i] : dizi.randomElement()
}
private func xaHata(_ s: String) -> XAResult {
    XAResult(name: "Hata", url: nil, thumb: nil, lines: [s])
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
        let n = tags.filter { !skip.contains((CGImageMetadataTagCopyPrefix($0) as String?) ?? "") }.count
        if n > 0 { out.append("XMP/ek metadata etiketi (\(n))") }
    }
    return out
}

/// Görüntüyü piksellerinden sıfırdan yazar.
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

    let hasAlpha: Bool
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
    var dp = props
    dp[kCGImageDestinationLossyCompressionQuality as String] = 0.95
    dp[kCGImagePropertyOrientation as String] = 1
    CGImageDestinationAddImage(dst, cg, dp as CFDictionary)
    guard CGImageDestinationFinalize(dst) else { return nil }
    let ext = outType.preferredFilenameExtension ?? "jpg"
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(prefix)_\(xaHex(6)).\(ext)")
    do { try (out as Data).write(to: url) } catch { return nil }
    return url
}

func xaCleanRun(_ d: Data) -> XAResult {
    let before = CGImageSourceCreateWithData(d as CFData, nil).map { xaFound($0) } ?? []
    guard let url = xaWrite(d, props: [:], prefix: "temiz") else { return xaHata("Dosya görüntü olarak okunamadı.") }
    let after = CGImageSourceCreateWithURL(url as CFURL, nil).map { xaFound($0) } ?? []
    let newSize = (try? Data(contentsOf: url).count) ?? 0
    func boyut(_ n: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file) }
    let l = [
        "Önce: " + (before.isEmpty ? "zaten temizdi" : before.joined(separator: ", ")),
        after.isEmpty ? "Sonra: iz bulunamadı ✓" : "Sonra kalan: " + after.joined(separator: ", "),
        "Boyut: \(boyut(d.count)) → \(boyut(newSize))"
    ]
    return XAResult(name: url.lastPathComponent, url: url, thumb: xaThumb(url), lines: l)
}

func xaAnonRun(_ d: Data, _ a: XAAyar) -> XAResult {
    let before = CGImageSourceCreateWithData(d as CFData, nil).map { xaFound($0) } ?? []
    guard let ulke = xaSec(XV.ulkeler, a.ulke),
          let sehir = xaSec(ulke.sehirler, a.sehir),
          let semt = xaSec(sehir.semtler, a.semt),
          let c = xaSec(XV.cihazlar, a.cihaz) else { return xaHata("Seçim listesi boş.") }

    var lat = semt.lat + Double.random(in: -0.004...0.004)
    var lon = semt.lon + Double.random(in: -0.004...0.004)
    var yer = "\(semt.ad), \(sehir.ad), \(ulke.ad)"
    let girilen = a.koordinat.trimmingCharacters(in: .whitespaces)
    if a.sehir >= 0 && !girilen.isEmpty {
        let k = girilen.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard k.count == 2, abs(k[0]) <= 90, abs(k[1]) <= 180 else { return xaHata("Koordinat biçimi: 41.039, 28.856") }
        lat = k[0]
        lon = k[1]
        yer = "Elle: \(lat), \(lon)"
    }

    guard let tz = TimeZone(identifier: sehir.tz) else { return xaHata("Saat dilimi bulunamadı.") }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = tz
    let cikis = cal.date(from: DateComponents(year: c.yil, month: c.ay, day: 1)) ?? .distantPast

    let local: Date
    if a.elleTarih {
        var yerel = Calendar(identifier: .gregorian)
        yerel.timeZone = .current
        let secilen = yerel.dateComponents([.year, .month, .day, .hour, .minute], from: a.tarih)
        local = cal.date(from: secilen) ?? a.tarih
    } else {
        let ust = Date().addingTimeInterval(-20 * 86400)
        let alt = min(max(cikis, ust.addingTimeInterval(-680 * 86400)), ust)
        let gun = Date(timeIntervalSince1970: Double.random(in: alt.timeIntervalSince1970...ust.timeIntervalSince1970))
        local = cal.date(bySettingHour: Int.random(in: 10...14), minute: Int.random(in: 0...59),
                         second: Int.random(in: 0...59), of: gun) ?? gun
    }

    func fmt(_ f: String, _ z: TimeZone) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.calendar = Calendar(identifier: .gregorian)
        df.timeZone = z
        df.dateFormat = f
        return df.string(from: local)
    }
    let utc = TimeZone(secondsFromGMT: 0) ?? tz
    let dts = fmt("yyyy:MM:dd HH:mm:ss", tz)
    let offMin = tz.secondsFromGMT(for: local) / 60
    let offStr = String(format: "%@%02d:%02d", offMin < 0 ? "-" : "+", abs(offMin) / 60, abs(offMin) % 60)

    let saat = cal.component(.hour, from: local)
    let gece = saat < 7 || saat >= 19
    let ev = gece ? Double.random(in: 5.5...7.0) : Double.random(in: 12.8...14.2)
    let iso = gece ? 1600 : c.iso
    let n = XV.enYakinEnstantane(c.fN * c.fN / (pow(2.0, ev) * Double(iso) / 100.0))

    var exif: [String: Any] = [
        "DateTimeOriginal": dts,
        "DateTimeDigitized": dts,
        "SubsecTimeOriginal": String(format: "%02d", Int.random(in: 0...99)),
        "OffsetTime": offStr,
        "OffsetTimeOriginal": offStr,
        "OffsetTimeDigitized": offStr,
        "ExposureTime": 1.0 / Double(n),
        "FNumber": c.fN,
        "ISOSpeedRatings": [iso],
        "FocalLength": c.focal,
        "FocalLenIn35mmFilm": c.focal35,
        "LensModel": c.lens,
        "ExposureProgram": 2,
        "MeteringMode": 5,
        "Flash": 16,
        "WhiteBalance": 0,
        "ExposureBiasValue": 0.0,
        "ColorSpace": 1,
        "ExifVersion": [2, 3, 2]
    ]
    if c.make == "Apple" { exif["LensMake"] = "Apple" }
    let tiff: [String: Any] = ["Make": c.make, "Model": c.model, "Software": c.software, "DateTime": dts, "Orientation": 1]
    let gps: [String: Any] = [
        "Latitude": abs(lat),
        "LatitudeRef": lat >= 0 ? "N" : "S",
        "Longitude": abs(lon),
        "LongitudeRef": lon >= 0 ? "E" : "W",
        "Altitude": max(0, sehir.alt + Double.random(in: -5...5)),
        "AltitudeRef": 0,
        "DateStamp": fmt("yyyy:MM:dd", utc),
        "TimeStamp": fmt("HH:mm:ss", utc),
        "HPositioningError": Double(Int.random(in: 5...12))
    ]
    guard let url = xaWrite(d, props: ["{Exif}": exif, "{TIFF}": tiff, "{GPS}": gps], prefix: "anonim") else {
        return xaHata("Dosya görüntü olarak okunamadı.")
    }

    let rep = exAnalyze((try? Data(contentsOf: url)) ?? Data(), nil)
    let probs = rep.finds.filter { $0.sev.rawValue >= ExSev.medium.rawValue && !$0.text.hasPrefix("TAM KONUM") }
    var l = [
        "Önce (gerçek): " + (before.isEmpty ? "iz yoktu" : before.joined(separator: ", ")),
        "Yazılan cihaz: \(c.make) \(c.model)",
        "Yazılan konum: \(yer)",
        "Yazılan zaman: \(dts) (UTC\(offStr))",
        "Pozlama: f/\(c.fN) · 1/\(n) s · ISO \(iso)"
    ]
    if local < cikis { l.append("⚠ Seçilen tarih cihazın çıkışından önce.") }
    if local > Date() { l.append("⚠ Seçilen tarih gelecekte.") }
    l.append(probs.isEmpty ? "dark_exif testi: orta/yüksek sorun yok ✓" : "dark_exif testi:")
    for f in probs { l.append("[\(f.sev.tag)] \(f.text)") }
    return XAResult(name: url.lastPathComponent, url: url, thumb: xaThumb(url), lines: l)
}

@MainActor
final class XAModel: ObservableObject {
    @Published var results: [XAResult] = []
    @Published var busy = false
    @Published var status = ""
    @Published var showShare = false
    @Published var savedMsg = ""

    func process(_ ins: [Data], atlanan: Int, anon: Bool, ayar: XAAyar) async {
        busy = true
        results = []
        savedMsg = atlanan > 0 ? "\(atlanan) dosya yüklenemedi." : ""
        for (i, d) in ins.enumerated() {
            status = "İşleniyor \(i + 1)/\(ins.count)…"
            let r = await Task.detached(priority: .userInitiated) {
                anon ? xaAnonRun(d, ayar) : xaCleanRun(d)
            }.value
            results.append(r)
        }
        busy = false
        status = ""
        if results.contains(where: { $0.url != nil }) { Haptics.success() }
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
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: u, options: nil)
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

struct XAToolView: View {
    let anon: Bool
    @StateObject private var m = XAModel()
    @State private var items: [PhotosPickerItem] = []
    @State private var importing = false
    @State private var ayar = XAAyar()

    private var sehirler: [XVSehir] {
        XV.ulkeler.indices.contains(ayar.ulke) ? XV.ulkeler[ayar.ulke].sehirler : []
    }
    private var semtler: [XVSemt] {
        sehirler.indices.contains(ayar.sehir) ? sehirler[ayar.sehir].semtler : []
    }

    private func secici(_ baslik: String, _ adlar: [String], _ secim: Binding<Int>) -> some View {
        HStack {
            Text(baslik).font(.subheadline)
            Spacer()
            Picker(baslik, selection: secim) {
                Text("Otomatik").tag(-1)
                ForEach(Array(adlar.enumerated()), id: \.offset) { i, ad in Text(ad).tag(i) }
            }.pickerStyle(.menu)
        }
    }

    @ViewBuilder private var ayarlar: some View {
        secici("Ülke", XV.ulkeler.map { $0.ad }, Binding(
            get: { ayar.ulke },
            set: { ayar.ulke = $0; ayar.sehir = -1; ayar.semt = -1; ayar.koordinat = "" }))
        if !sehirler.isEmpty {
            secici("Şehir", sehirler.map { $0.ad }, Binding(
                get: { ayar.sehir },
                set: { ayar.sehir = $0; ayar.semt = -1; ayar.koordinat = "" }))
        }
        if !semtler.isEmpty {
            secici("İlçe / semt", semtler.map { $0.ad }, $ayar.semt)
            TextField("Elle koordinat (isteğe bağlı): 41.039, 28.856", text: $ayar.koordinat)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.numbersAndPunctuation)
        }
        secici("Cihaz", XV.cihazlar.map { $0.model }, $ayar.cihaz)
        Toggle("Tarih/saati elle seç", isOn: $ayar.elleTarih)
        if ayar.elleTarih {
            DatePicker("Çekim zamanı (yerel)", selection: $ayar.tarih, in: ...Date())
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(anon ? "Anonim mod" : "Metadata temizle").font(.largeTitle.bold())
                Text(anon
                     ? "Gerçek metadata silinir, yerine sahte bilgiler yazılır. Yalnızca kendi fotoğrafların için kullan; belge/delil amaçlı kullanma. Görüntü içeriği ve sıkıştırma izleri gerçeği ele verebilir."
                     : "EXIF, GPS, XMP, IPTC, MakerNote ve eklenmiş ek veriler silinir. Temiz dosya piksellerden sıfırdan yazılır, orijinal dosyaya dokunulmaz.")
                    .font(.footnote).foregroundColor(.secondary)
                if anon { ayarlar }
                HStack {
                    PhotosPicker(selection: $items, maxSelectionCount: 20, matching: .images) {
                        Label("Fotoğraf", systemImage: "photo")
                    }.buttonStyle(.borderedProminent)
                    Button { importing = true } label: { Label("Dosyalar", systemImage: "folder") }
                        .buttonStyle(.bordered)
                }.disabled(m.busy)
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
                            ForEach(Array(r.lines.enumerated()), id: \.offset) { _, s in Text(s).font(.footnote) }
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.06))
                    .cornerRadius(10)
                }
                if m.results.contains(where: { $0.url != nil }) {
                    Button { m.showShare = true } label: {
                        Label("Paylaş / Dosyalar'a kaydet", systemImage: "square.and.arrow.up")
                    }.buttonStyle(.bordered)
                    Button { Task { await m.saveToPhotos() } } label: {
                        Label("Fotoğraflar'a kaydet", systemImage: "photo.on.rectangle")
                    }.buttonStyle(.bordered)
                }
                if !m.savedMsg.isEmpty { Text(m.savedMsg).font(.footnote).foregroundColor(.secondary) }
            }
            .padding()
        }
        .sheet(isPresented: $m.showShare) {
            XAShare(urls: m.results.compactMap { $0.url })
        }
        .onChange(of: ayar) { _, _ in
            m.results = []
            m.savedMsg = ""
        }
        .onChange(of: items) { _, picked in
            guard !picked.isEmpty else { return }
            let secilen = ayar
            Task {
                var ins: [Data] = []
                for it in picked {
                    if let d = try? await it.loadTransferable(type: Data.self) { ins.append(d) }
                }
                items = []
                await m.process(ins, atlanan: picked.count - ins.count, anon: anon, ayar: secilen)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: true) { res in
            guard case .success(let urls) = res else { return }
            var ins: [Data] = []
            for u in urls {
                let ok = u.startAccessingSecurityScopedResource()
                if let d = try? Data(contentsOf: u) { ins.append(d) }
                if ok { u.stopAccessingSecurityScopedResource() }
            }
            let secilen = ayar
            let atlanan = urls.count - ins.count
            Task { await m.process(ins, atlanan: atlanan, anon: anon, ayar: secilen) }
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
