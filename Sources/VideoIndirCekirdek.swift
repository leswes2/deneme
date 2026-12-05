import Foundation
import AVFoundation
import YouTubeKit

enum VIPlatform: String {
    case youtube = "YouTube"
    case tiktok = "TikTok"
}

struct VIKalite: Identifiable {
    let cozunurluk: Int
    let videoAdaylari: [URL]
    let sesURL: URL?
    let oturum: URLSession
    let basliklar: [String: String]
    var id: Int { cozunurluk }
    var etiket: String { cozunurluk > 0 ? "\(cozunurluk)p" : "Orijinal" }
}

struct VIBilgi {
    let platform: VIPlatform
    let baslik: String
    let kaliteler: [VIKalite]
}

enum VIHata: LocalizedError {
    case gecersizLink
    case kaliteYok
    case youtube(String)
    case tiktokSayfa
    case tiktokGiris
    case tiktokFoto
    case tiktokDurum(Int)
    case sunucu(Int)
    case eksikIndirme
    case dosya
    case birlestirme
    case izinYok
    case galeri(String)
    case kayit(String)

    var errorDescription: String? {
        switch self {
        case .gecersizLink: return "Geçerli bir YouTube veya TikTok linki bulunamadı."
        case .kaliteYok: return "Uygun MP4 kalitesi bulunamadı."
        case .youtube(let m): return "YouTube bilgisi alınamadı: \(m)"
        case .tiktokSayfa: return "TikTok video verisini vermedi (doğrulama istemiş olabilir). Sonra tekrar dene."
        case .tiktokGiris: return "Bu TikTok videosu giriş istiyor."
        case .tiktokFoto: return "Fotoğraf gönderileri desteklenmiyor."
        case .tiktokDurum(let k): return "TikTok videosu erişilebilir değil (kod \(k))."
        case .sunucu(let k): return "Sunucu hatası (HTTP \(k)). Bilgileri yeniden getirip dene."
        case .eksikIndirme: return "Dosya eksik indi. Tekrar dene."
        case .dosya: return "Geçici dosya oluşturulamadı."
        case .birlestirme: return "Ses ve görüntü birleştirilemedi."
        case .izinYok: return "Galeri izni yok. Ayarlar'dan izin ver."
        case .galeri(let m): return "Galeriye kaydedilemedi: \(m)"
        case .kayit(let m): return "Kütüphaneye kaydedilemedi: \(m)"
        }
    }
}

enum VIMotor {
    private static let parcaBoyutu: Int64 = 8 * 1024 * 1024
    private static let safari = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    // MARK: - Link çözme
    static func linkCoz(_ metin: String) -> (platform: VIPlatform, url: URL)? {
        let kirp = CharacterSet(charactersIn: "<>()[]{}\"'.,;!")
        for parca in metin.split(whereSeparator: { $0.isWhitespace }) {
            var s = String(parca).trimmingCharacters(in: kirp)
            if let aralik = s.range(of: "https://", options: .caseInsensitive)
                ?? s.range(of: "http://", options: .caseInsensitive) {
                s = String(s[aralik.lowerBound...])
            } else {
                s = "https://" + s
            }
            guard var c = URLComponents(string: s), let host = c.host?.lowercased() else { continue }
            c.scheme = "https"
            guard let url = c.url else { continue }
            if host == "tiktok.com" || host.hasSuffix(".tiktok.com") {
                return (.tiktok, url)
            }
            if youtubeID(url) != nil {
                return (.youtube, url)
            }
        }
        return nil
    }

    private static func youtubeID(_ url: URL) -> String? {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = c.host?.lowercased() else { return nil }
        let yol = c.path.split(separator: "/").map(String.init)
        var aday: String?
        if host == "youtu.be" {
            aday = yol.first
        } else if host == "youtube.com" || host.hasSuffix(".youtube.com") {
            if yol.first == "watch" {
                aday = c.queryItems?.first(where: { $0.name == "v" })?.value
            } else if yol.count >= 2, ["shorts", "live", "embed"].contains(yol[0]) {
                aday = yol[1]
            }
        }
        guard let id = aday, id.count == 11,
              id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else { return nil }
        return id
    }

    // MARK: - Bilgi alma
    static func getir(_ metin: String) async throws -> VIBilgi {
        guard let link = linkCoz(metin) else { throw VIHata.gecersizLink }
        switch link.platform {
        case .youtube:
            guard let id = youtubeID(link.url) else { throw VIHata.gecersizLink }
            return try await youtubeGetir(id)
        case .tiktok:
            return try await tekrarla(3) { try await tiktokDene(link.url) }
        }
    }

    private static func tekrarla<T>(_ kez: Int, _ islem: () async throws -> T) async throws -> T {
        var sira = 1
        while true {
            do {
                return try await islem()
            } catch {
                try Task.checkCancellation()
                if sira >= kez { throw error }
                try await Task.sleep(nanoseconds: UInt64(sira) * 1_000_000_000)
                sira += 1
            }
        }
    }

    // MARK: - YouTube
    private static func youtubeGetir(_ id: String) async throws -> VIBilgi {
        do {
            let akislar = try await tekrarla(2) {
                try await YouTube(videoID: id, methods: [.local, .remote]).streams
            }
            let oturum = URLSession(configuration: .ephemeral)
            let uygun = akislar.filter { $0.isNativelyPlayable }
            let ses = uygun.filterAudioOnly()
                .filter { $0.fileExtension == .m4a }
                .highestAudioBitrateStream()

            var secenekler: [Int: VIKalite] = [:]
            if let ses = ses {
                for a in uygun.filterVideoOnly().filter({ $0.fileExtension == .mp4 }) {
                    guard let r = a.videoResolution, secenekler[r] == nil else { continue }
                    secenekler[r] = VIKalite(cozunurluk: r, videoAdaylari: [a.url], sesURL: ses.url,
                                             oturum: oturum, basliklar: [:])
                }
            }
            // Sesli hazır akış varsa birleştirmeye gerek yok
            for a in uygun.filterVideoAndAudio().filter({ $0.fileExtension == .mp4 }) {
                guard let r = a.videoResolution else { continue }
                secenekler[r] = VIKalite(cozunurluk: r, videoAdaylari: [a.url], sesURL: nil,
                                         oturum: oturum, basliklar: [:])
            }

            let liste = secenekler.values.sorted { $0.cozunurluk > $1.cozunurluk }
            guard !liste.isEmpty else { throw VIHata.kaliteYok }
            let ad = await youtubeBaslik(id)
            return VIBilgi(platform: .youtube, baslik: ad, kaliteler: liste)
        } catch let hata as VIHata {
            throw hata
        } catch {
            try Task.checkCancellation()
            throw VIHata.youtube(error.localizedDescription)
        }
    }

    private static func youtubeBaslik(_ id: String) async -> String {
        let varsayilan = "YouTube videosu"
        var c = URLComponents(string: "https://www.youtube.com/oembed")
        c?.queryItems = [
            URLQueryItem(name: "url", value: "https://www.youtube.com/watch?v=\(id)"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = c?.url else { return varsayilan }
        let yanit = try? await URLSession.shared.data(from: url)
        guard let veri = yanit?.0,
              let json = (try? JSONSerialization.jsonObject(with: veri)) as? [String: Any],
              let ad = json["title"] as? String else { return varsayilan }
        return ad
    }

    // MARK: - TikTok
    private static func tiktokDene(_ url: URL) async throws -> VIBilgi {
        // Sayfanın verdiği çerezler indirmede de kullanılsın diye aynı oturum saklanır
        let oturum = URLSession(configuration: .ephemeral)
        var istek = URLRequest(url: url, timeoutInterval: 30)
        istek.setValue(safari, forHTTPHeaderField: "User-Agent")
        let (veri, yanit) = try await oturum.data(for: istek)
        guard let http = yanit as? HTTPURLResponse else { throw VIHata.sunucu(0) }
        guard http.statusCode == 200 else { throw VIHata.sunucu(http.statusCode) }
        if http.url?.path.hasPrefix("/login") == true { throw VIHata.tiktokGiris }

        guard let html = String(data: veri, encoding: .utf8),
              let bas = html.range(of: "id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\""),
              let ac = html.range(of: ">", range: bas.upperBound..<html.endIndex),
              let kapa = html.range(of: "</script>", range: ac.upperBound..<html.endIndex),
              let kok = (try? JSONSerialization.jsonObject(
                with: Data(html[ac.upperBound..<kapa.lowerBound].utf8))) as? [String: Any],
              let kapsam = kok["__DEFAULT_SCOPE__"] as? [String: Any],
              let detay = kapsam["webapp.video-detail"] as? [String: Any]
        else { throw VIHata.tiktokSayfa }

        let durumKodu = sayi(detay["statusCode"])
        guard durumKodu == 0 else { throw VIHata.tiktokDurum(durumKodu) }
        guard let bilgi = detay["itemInfo"] as? [String: Any],
              let oge = bilgi["itemStruct"] as? [String: Any] else { throw VIHata.tiktokSayfa }
        if oge["imagePost"] != nil { throw VIHata.tiktokFoto }
        guard let video = oge["video"] as? [String: Any] else { throw VIHata.kaliteYok }

        var adaylar: [Int: [URL]] = [:]
        for kayit in video["bitrateInfo"] as? [[String: Any]] ?? [] {
            let kodek = (kayit["CodecType"] as? String ?? "").lowercased()
            guard kodek.hasPrefix("h264") || kodek.hasPrefix("h265"),
                  let adres = kayit["PlayAddr"] as? [String: Any],
                  let liste = adres["UrlList"] as? [String] else { continue }
            let boy = min(sayi(adres["Width"]), sayi(adres["Height"]))
            adaylar[boy, default: []].append(contentsOf: liste.compactMap { URL(string: $0) })
        }
        if adaylar.values.allSatisfy({ $0.isEmpty }),
           let tek = video["playAddr"] as? String, let tekURL = URL(string: tek) {
            let boy = min(sayi(video["width"]), sayi(video["height"]))
            adaylar = [boy: [tekURL]]
        }

        let basliklar = [
            "User-Agent": safari,
            "Referer": http.url?.absoluteString ?? "https://www.tiktok.com/"
        ]
        let kaliteler = adaylar
            .filter { !$0.value.isEmpty }
            .map { boy, urller -> VIKalite in
                // www.tiktok.com adresleri daha sorunlu, en sona alınır
                let sirali = urller.filter { $0.host != "www.tiktok.com" }
                    + urller.filter { $0.host == "www.tiktok.com" }
                return VIKalite(cozunurluk: boy, videoAdaylari: sirali, sesURL: nil,
                                oturum: oturum, basliklar: basliklar)
            }
            .sorted { $0.cozunurluk > $1.cozunurluk }
        guard !kaliteler.isEmpty else { throw VIHata.kaliteYok }

        let aciklama = oge["desc"] as? String ?? ""
        return VIBilgi(platform: .tiktok,
                       baslik: aciklama.isEmpty ? "TikTok videosu" : aciklama,
                       kaliteler: kaliteler)
    }

    private static func sayi(_ deger: Any?) -> Int {
        if let i = deger as? Int { return i }
        if let s = deger as? String { return Int(s) ?? 0 }
        return 0
    }

    // MARK: - İndir ve kütüphaneye kaydet
    // Dönen metin teşhis çıktısıdır: kaydedilmeden önce dosyaların ölçülen süreleri
    @discardableResult
    static func indirVeKaydet(_ kalite: VIKalite,
                              bilgi: VIBilgi? = nil,
                              durum: @escaping @MainActor (String, Double) -> Void) async throws -> String {
        let klasor = FileManager.default.temporaryDirectory
            .appendingPathComponent("VI-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: klasor) }

        let video = klasor.appendingPathComponent("video.mp4")
        await durum("Video indiriliyor", 0)
        try await indir(kalite.videoAdaylari, kalite: kalite, hedef: video) {
            await durum("Video indiriliyor", $0)
        }

        let videoOlcum = await olc(video)
        var teshis = "İndirilen video → " + videoOlcum

        var sonuc = video
        if let sesURL = kalite.sesURL {
            let ses = klasor.appendingPathComponent("ses.m4a")
            await durum("Ses indiriliyor", 0)
            try await indir([sesURL], kalite: kalite, hedef: ses) {
                await durum("Ses indiriliyor", $0)
            }
            let sesOlcum = await olc(ses)
            teshis += "\nİndirilen ses → " + sesOlcum

            await durum("Birleştiriliyor", 1)
            let cikti = klasor.appendingPathComponent("sonuc.mp4")
            try await birlestir(video: video, ses: ses, cikti: cikti)
            let birlesikOlcum = await olc(cikti)
            teshis += "\nBirleştirilmiş → " + birlesikOlcum
            sonuc = cikti
        } else {
            teshis += "\n(birleştirme yok, dosya olduğu gibi kaydedildi)"
        }

        try Task.checkCancellation()
        await durum("Kütüphaneye kaydediliyor", 1)
        let dosya = sonuc
        do {
            _ = try await VIKutuphane.ortak.ekle(dosya: dosya,
                                                 baslik: bilgi?.baslik ?? "Video",
                                                 platform: bilgi?.platform.rawValue ?? "",
                                                 kalite: kalite.etiket)
        } catch {
            throw VIHata.kayit(error.localizedDescription)
        }
        return teshis
    }

    // MARK: - Teşhis ölçümü
    private static func olc(_ url: URL) async -> String {
        let varlik = AVURLAsset(url: url)
        var parcalar: [String] = []
        if let dosya = try? await varlik.load(.duration) {
            parcalar.append("dosya \(saniyeYazi(dosya)) sn")
        }
        let vIzler = (try? await varlik.loadTracks(withMediaType: .video)) ?? []
        if let v = vIzler.first, let r = try? await v.load(.timeRange) {
            parcalar.append("görüntü izi \(saniyeYazi(r.duration)) sn")
        }
        let sIzler = (try? await varlik.loadTracks(withMediaType: .audio)) ?? []
        if let s = sIzler.first, let r = try? await s.load(.timeRange) {
            parcalar.append("ses izi \(saniyeYazi(r.duration)) sn")
        }
        let ozellik = try? FileManager.default.attributesOfItem(atPath: url.path)
        if let b = (ozellik?[.size] as? NSNumber)?.int64Value {
            parcalar.append(String(format: "%.1f MB", Double(b) / 1_048_576))
        }
        return parcalar.joined(separator: ", ")
    }

    private static func saniyeYazi(_ t: CMTime) -> String {
        let s = t.seconds
        return s.isFinite ? String(format: "%.1f", s) : "?"
    }

    private static func indir(_ adaylar: [URL], kalite: VIKalite, hedef: URL,
                              ilerleme: (Double) async -> Void) async throws {
        var sonHata: Error = VIHata.sunucu(0)
        for url in adaylar {
            do {
                try await tekAdresIndir(url, kalite: kalite, hedef: hedef, ilerleme: ilerleme)
                return
            } catch {
                try Task.checkCancellation()
                sonHata = error
            }
        }
        throw sonHata
    }

    private static func tekAdresIndir(_ url: URL, kalite: VIKalite, hedef: URL,
                                      ilerleme: (Double) async -> Void) async throws {
        guard FileManager.default.createFile(atPath: hedef.path, contents: nil) else {
            throw VIHata.dosya
        }
        let dosya = try FileHandle(forWritingTo: hedef)
        defer { try? dosya.close() }

        var konum: Int64 = 0
        var toplam: Int64 = 0
        repeat {
            try Task.checkCancellation()
            var istek = URLRequest(url: url, timeoutInterval: 60)
            for (ad, deger) in kalite.basliklar {
                istek.setValue(deger, forHTTPHeaderField: ad)
            }
            istek.setValue("bytes=\(konum)-\(konum + parcaBoyutu - 1)",
                           forHTTPHeaderField: "Range")

            let (veri, http) = try await tekrarla(3) { () async throws -> (Data, HTTPURLResponse) in
                let (veri, yanit) = try await kalite.oturum.data(for: istek)
                guard let http = yanit as? HTTPURLResponse else { throw VIHata.sunucu(0) }
                guard http.statusCode == 200 || http.statusCode == 206 else {
                    throw VIHata.sunucu(http.statusCode)
                }
                return (veri, http)
            }
            guard !veri.isEmpty, http.mimeType?.hasPrefix("text/") != true else {
                throw VIHata.eksikIndirme
            }

            if http.statusCode == 200 {
                guard konum == 0 else { throw VIHata.eksikIndirme }
                try dosya.write(contentsOf: veri)
                await ilerleme(1)
                return
            }
            guard let aralik = http.value(forHTTPHeaderField: "Content-Range"),
                  let son = aralik.split(separator: "/").last,
                  let boyut = Int64(son), boyut > 0 else { throw VIHata.eksikIndirme }
            try dosya.write(contentsOf: veri)
            konum += Int64(veri.count)
            toplam = boyut
            await ilerleme(min(Double(konum) / Double(toplam), 1))
        } while konum < toplam

        guard konum == toplam else { throw VIHata.eksikIndirme }
    }

    private static func birlestir(video: URL, ses: URL, cikti: URL) async throws {
        let videoVarlik = AVURLAsset(url: video)
        let sesVarlik = AVURLAsset(url: ses)
        let karisim = AVMutableComposition()

        guard let v = try await videoVarlik.loadTracks(withMediaType: .video).first,
              let s = try await sesVarlik.loadTracks(withMediaType: .audio).first,
              let vIz = karisim.addMutableTrack(withMediaType: .video,
                                                preferredTrackID: kCMPersistentTrackID_Invalid),
              let sIz = karisim.addMutableTrack(withMediaType: .audio,
                                                preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw VIHata.birlestirme }

        let vSure = try await videoVarlik.load(.duration)
        let sSure = try await sesVarlik.load(.duration)
        let aralik = CMTimeRange(start: .zero, duration: CMTimeMinimum(vSure, sSure))
        try vIz.insertTimeRange(aralik, of: v, at: .zero)
        try sIz.insertTimeRange(aralik, of: s, at: .zero)
        vIz.preferredTransform = try await v.load(.preferredTransform)

        guard let aktarim = AVAssetExportSession(asset: karisim,
                                                 presetName: AVAssetExportPresetPassthrough)
        else { throw VIHata.birlestirme }
        aktarim.outputURL = cikti
        aktarim.outputFileType = .mp4
        await aktarim.export()
        guard aktarim.status == .completed else {
            throw aktarim.error ?? VIHata.birlestirme
        }
    }
}
