// Sources/SiteXCekirdek.swift
import SwiftUI
import Security

// MARK: - Yardımcılar
enum SiteXYardim {
    /// Sadece harf/rakam bırakır (sunucudaki temizle() ile aynı)
    static func temizle(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.filter {
            ($0.value >= 48 && $0.value <= 57) || ($0.value >= 65 && $0.value <= 90) || ($0.value >= 97 && $0.value <= 122)
        }))
    }
    static func tokenMi(_ s: String) -> Bool {
        s.hasPrefix("github_pat_") || s.hasPrefix("ghp_")
    }
    /// "adres|anahtar" (veya boşlukla ayrılmış) girdiyi çözer
    static func coz(_ girdi: String) -> (adres: String, anahtar: String)? {
        let t = girdi.trimmingCharacters(in: .whitespacesAndNewlines)
        var a = "", k = ""
        if let i = t.firstIndex(of: "|") {
            a = String(t[t.startIndex..<i]); k = String(t[t.index(after: i)...])
        } else {
            let p = t.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            guard p.count >= 2 else { return nil }
            a = p[0]; k = p[1]
        }
        a = a.trimmingCharacters(in: .whitespacesAndNewlines)
        while a.hasSuffix("/") { a.removeLast() }
        if a.isEmpty { return nil }
        if !a.lowercased().hasPrefix("http://") && !a.lowercased().hasPrefix("https://") { a = "https://" + a }
        let kt = temizle(k)
        guard a.contains("."), !kt.isEmpty else { return nil }
        return (a, kt)
    }
}

// MARK: - Keychain
enum SiteXKasa {
    private static let servis = "darktools.sitex"
    static func oku(_ hesap: String) -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servis,
            kSecAttrAccount as String: hesap,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne]
        var s: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &s) == errSecSuccess, let d = s as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func yaz(_ hesap: String, _ deger: String) {
        sil(hesap)
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servis,
            kSecAttrAccount as String: hesap,
            kSecValueData as String: Data(deger.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        SecItemAdd(q as CFDictionary, nil)
    }
    static func sil(_ hesap: String) {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servis,
            kSecAttrAccount as String: hesap]
        SecItemDelete(q as CFDictionary)
    }
}

// MARK: - Hata
enum SiteXHata: Error {
    case ayarYok, anahtarYanlis, portKapali, baglanamadi, cozumlenemedi, tokenYok
    case sunucu(String)
    case github(String)
    var metin: String {
        switch self {
        case .ayarYok: return "Sunucu adresi ve anahtar girilmemiş."
        case .anahtarYanlis: return "Anahtar yanlış."
        case .portKapali: return "Port 3001 herkese açık değil. Codespace'te 3001'i Public yap."
        case .baglanamadi: return "Bağlanamadı. Codespace uyumuş olabilir."
        case .cozumlenemedi: return "Beklenmeyen cevap geldi (Codespace uyumuş olabilir)."
        case .tokenYok: return "GitHub token girilmemiş. Menüden \"GitHub token gir\" de."
        case .sunucu(let m): return "Sunucu hatası: \(m)"
        case .github(let m): return "GitHub: \(m)"
        }
    }
}

// MARK: - Modeller
extension KeyedDecodingContainer {
    /// String veya sayı gelse de String'e çevirir
    func sxEsnek(_ k: Key) -> String? {
        if let s = try? decodeIfPresent(String.self, forKey: k) { return s }
        if let d = try? decodeIfPresent(Double.self, forKey: k) {
            return d == d.rounded() ? String(Int64(d)) : String(d)
        }
        return nil
    }
}

struct SiteXZiyaret: Decodable {
    let zaman, ulke, cihaz, os, tarayici, dil, referer: String?
    let utmSource, utmMedium, utmCampaign, sayfa: String?
    let engellendi: Bool
    let sureMs: Double?
    enum K: String, CodingKey {
        case zaman, ulke, cihaz, os, tarayici, dil, referer, sayfa, engellendi
        case utmSource = "utm_source", utmMedium = "utm_medium", utmCampaign = "utm_campaign", sureMs = "sure_ms"
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        zaman = c.sxEsnek(.zaman); ulke = c.sxEsnek(.ulke); cihaz = c.sxEsnek(.cihaz)
        os = c.sxEsnek(.os); tarayici = c.sxEsnek(.tarayici); dil = c.sxEsnek(.dil)
        referer = c.sxEsnek(.referer); sayfa = c.sxEsnek(.sayfa)
        utmSource = c.sxEsnek(.utmSource); utmMedium = c.sxEsnek(.utmMedium); utmCampaign = c.sxEsnek(.utmCampaign)
        engellendi = (try? c.decodeIfPresent(Bool.self, forKey: .engellendi)) ?? false
        sureMs = try? c.decodeIfPresent(Double.self, forKey: .sureMs)
    }
    var kaynak: String {
        if let u = utmSource, !u.isEmpty { return u }
        if let r = referer, !r.isEmpty { return URL(string: r)?.host ?? r }
        return "doğrudan"
    }
}

struct SiteXKayit: Decodable, Identifiable {
    let ip: String
    let ilk, son, ulke, sehir, isp: String?
    let sayi, engelliSayi: Int
    let ziyaretler: [SiteXZiyaret]
    var id: String { ip }
    enum K: String, CodingKey {
        case ip, ilk, son, sayi, ulke, sehir, isp, ziyaretler
        case engelliSayi = "engelli_sayi"
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        ip = c.sxEsnek(.ip) ?? "?"
        ilk = c.sxEsnek(.ilk); son = c.sxEsnek(.son)
        ulke = c.sxEsnek(.ulke); sehir = c.sxEsnek(.sehir); isp = c.sxEsnek(.isp)
        sayi = (try? c.decodeIfPresent(Int.self, forKey: .sayi)) ?? 0
        engelliSayi = (try? c.decodeIfPresent(Int.self, forKey: .engelliSayi)) ?? 0
        ziyaretler = (try? c.decodeIfPresent([SiteXZiyaret].self, forKey: .ziyaretler)) ?? []
    }
}

struct SiteXOzet: Decodable {
    let toplam, benzersizIp, engellenen: Int
    let kaynaklar, ulkeler: [String: Int]
    let guncelleme: String?
    enum K: String, CodingKey {
        case toplam, engellenen, kaynaklar, ulkeler, guncelleme
        case benzersizIp = "benzersiz_ip"
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        toplam = (try? c.decodeIfPresent(Int.self, forKey: .toplam)) ?? 0
        benzersizIp = (try? c.decodeIfPresent(Int.self, forKey: .benzersizIp)) ?? 0
        engellenen = (try? c.decodeIfPresent(Int.self, forKey: .engellenen)) ?? 0
        kaynaklar = (try? c.decodeIfPresent([String: Int].self, forKey: .kaynaklar)) ?? [:]
        ulkeler = (try? c.decodeIfPresent([String: Int].self, forKey: .ulkeler)) ?? [:]
        guncelleme = c.sxEsnek(.guncelleme)
    }
}

private struct SiteXTunel: Decodable { let acik: Bool?; let link: String?; let aciliyor: Bool? }
private struct SiteXDurum: Decodable { let tunel: SiteXTunel?; let mod: String? }
private struct SiteXLogCevap: Decodable { let kayitlar: [SiteXKayit]?; let ozet: SiteXOzet?; let mod: String? }
private struct SiteXLinkCevap: Decodable { let link: String? }
private struct SiteXHataCevap: Decodable { let hata: String? }
private struct SiteXGHKod: Decodable { let name: String; let state: String? }
private struct SiteXGHListe: Decodable { let codespaces: [SiteXGHKod]? }
private struct SiteXGHHata: Decodable { let message: String? }

// MARK: - Çekirdek
@MainActor
final class SiteXCekirdek: ObservableObject {
    @Published private(set) var kurulu = false
    @Published private(set) var adres = ""
    @Published private(set) var bagli = false
    @Published private(set) var yukleniyor = false
    @Published private(set) var islemde = false
    @Published private(set) var tunelAcik = false
    @Published private(set) var aciliyor = false
    @Published private(set) var link: String? = nil
    @Published private(set) var mod = "ayri"
    @Published private(set) var kayitlar: [SiteXKayit] = []
    @Published private(set) var ozet: SiteXOzet? = nil
    @Published private(set) var sonYenileme: Date? = nil
    @Published private(set) var tokenVar = false
    @Published private(set) var uyandiriliyor = false
    @Published private(set) var uyandirmaMetni: String? = nil
    @Published var hataMetni: String? = nil
    @Published var ziyaretSayisi = 30

    private var anahtar = ""
    private var ghToken = ""
    private var sonOtoUyandirma = Date.distantPast
    private let oturum: URLSession

    init() {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        c.waitsForConnectivity = false
        oturum = URLSession(configuration: c)
        if let k = SiteXKasa.oku("anahtar"), !k.isEmpty { anahtar = SiteXYardim.temizle(k) }
        if let a = SiteXKasa.oku("adres"), !a.isEmpty { adres = a }
        if let t = SiteXKasa.oku("ghtoken"), !t.isEmpty { ghToken = t; tokenVar = true }
        kurulu = !anahtar.isEmpty && (!adres.isEmpty || tokenVar)
    }

    // MARK: Giriş
    /// Kabul edilen biçimler:
    /// 1) github_pat_...|ANAHTAR  (adres otomatik bulunur)
    /// 2) sadece ANAHTAR (token zaten kayıtlıysa)
    /// 3) adres|ANAHTAR (eski biçim)
    @discardableResult
    func kaydet(_ girdi: String) -> Bool {
        let t = girdi.trimmingCharacters(in: .whitespacesAndNewlines)
        let kelimeler = t.split(whereSeparator: { $0 == "|" || $0.isWhitespace }).map(String.init)

        // 1) token + anahtar
        if let tk = kelimeler.first(where: { SiteXYardim.tokenMi($0) }) {
            let digerleri = kelimeler.filter { !SiteXYardim.tokenMi($0) && !$0.contains(".") }
            var ak = anahtar
            if let son = digerleri.last {
                let tmz = SiteXYardim.temizle(son)
                if tmz.count >= 24 { ak = tmz }
            }
            guard ak.count >= 24 else {
                hataMetni = "Anahtar eksik. Şu biçimde yapıştır: github_pat_...|anahtar"
                return false
            }
            SiteXKasa.yaz("ghtoken", tk); ghToken = tk; tokenVar = true
            SiteXKasa.yaz("anahtar", ak); anahtar = ak
            SiteXKasa.sil("adres"); adres = ""
            kurulu = true; hataMetni = nil; bagli = false
            return true
        }

        // 3) eski biçim: adres|anahtar
        if let r = SiteXYardim.coz(girdi) {
            SiteXKasa.yaz("adres", r.adres)
            SiteXKasa.yaz("anahtar", r.anahtar)
            adres = r.adres; anahtar = r.anahtar; kurulu = true
            hataMetni = nil; bagli = false
            return true
        }

        // 2) sadece anahtar (token kayıtlıysa adres otomatik bulunur)
        if tokenVar, let son = kelimeler.last {
            let tmz = SiteXYardim.temizle(son)
            if tmz.count >= 24 {
                SiteXKasa.yaz("anahtar", tmz); anahtar = tmz
                kurulu = true; hataMetni = nil; bagli = false
                return true
            }
        }

        hataMetni = "Geçersiz giriş. Şu biçimde yapıştır: github_pat_...|anahtar"
        return false
    }
    func cikis() {
        SiteXKasa.sil("adres"); SiteXKasa.sil("anahtar")
        adres = ""; anahtar = ""; kurulu = false; bagli = false
        tunelAcik = false; aciliyor = false; link = nil
        kayitlar = []; ozet = nil; hataMetni = nil; sonYenileme = nil
    }

    // MARK: GitHub token
    @discardableResult
    func tokenKaydet(_ girdi: String) -> Bool {
        let t = girdi.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 20, !t.contains(" ") else {
            hataMetni = "Geçersiz GitHub token."
            return false
        }
        SiteXKasa.yaz("ghtoken", t)
        ghToken = t; tokenVar = true
        hataMetni = nil
        return true
    }
    func tokenSil() {
        SiteXKasa.sil("ghtoken")
        ghToken = ""; tokenVar = false
    }

    // MARK: Ağ
    private func istek(_ yol: String, yontem: String = "GET", govde: [String: Any]? = nil, zaman: TimeInterval = 20) async throws -> Data {
        guard kurulu else { throw SiteXHata.ayarYok }
        guard !adres.isEmpty, let url = URL(string: adres + yol) else { throw SiteXHata.baglanamadi }
        var r = URLRequest(url: url)
        r.httpMethod = yontem
        r.timeoutInterval = zaman
        r.setValue(anahtar, forHTTPHeaderField: "X-Key")
        if yontem == "POST" {
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            r.httpBody = (try? JSONSerialization.data(withJSONObject: govde ?? [:])) ?? Data("{}".utf8)
        }
        let d: Data
        let y: URLResponse
        do {
            (d, y) = try await oturum.data(for: r)
        } catch let e as URLError {
            if e.code == .cancelled { throw CancellationError() }
            throw SiteXHata.baglanamadi
        }
        guard let h = y as? HTTPURLResponse else { throw SiteXHata.baglanamadi }
        switch h.statusCode {
        case 200...299: return d
        case 401: throw d.isEmpty ? SiteXHata.anahtarYanlis : SiteXHata.portKapali
        case 404, 502, 503, 504: throw SiteXHata.baglanamadi
        default:
            if let hc = try? JSONDecoder().decode(SiteXHataCevap.self, from: d), let m = hc.hata { throw SiteXHata.sunucu(m) }
            throw SiteXHata.sunucu("HTTP \(h.statusCode)")
        }
    }
    private func ghIstek(_ yol: String, yontem: String = "GET") async throws -> Data {
        guard !ghToken.isEmpty else { throw SiteXHata.tokenYok }
        guard let url = URL(string: "https://api.github.com" + yol) else { throw SiteXHata.github("Geçersiz adres.") }
        var r = URLRequest(url: url)
        r.httpMethod = yontem
        r.timeoutInterval = 25
        r.setValue("Bearer " + ghToken, forHTTPHeaderField: "Authorization")
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        let d: Data
        let y: URLResponse
        do {
            (d, y) = try await oturum.data(for: r)
        } catch let e as URLError {
            if e.code == .cancelled { throw CancellationError() }
            throw SiteXHata.github("GitHub'a bağlanılamadı (internet?).")
        }
        guard let h = y as? HTTPURLResponse else { throw SiteXHata.github("Cevap okunamadı.") }
        switch h.statusCode {
        case 200...299: return d
        case 401: throw SiteXHata.github("Token geçersiz veya süresi dolmuş (401).")
        case 403, 404: throw SiteXHata.github("İzin yok veya bulunamadı (\(h.statusCode)). Token izinlerini kontrol et.")
        default:
            if let g = try? JSONDecoder().decode(SiteXGHHata.self, from: d), let m = g.message { throw SiteXHata.github(m) }
            throw SiteXHata.github("HTTP \(h.statusCode)")
        }
    }
    private func cozumle<T: Decodable>(_ t: T.Type, _ d: Data) throws -> T {
        do { return try JSONDecoder().decode(t, from: d) } catch { throw SiteXHata.cozumlenemedi }
    }
    private func hataYaz(_ e: Error) {
        if e is CancellationError { return }
        hataMetni = (e as? SiteXHata)?.metin ?? e.localizedDescription
        if let h = e as? SiteXHata, case .sunucu = h { return }
        bagli = false
    }
    private func uyudu(_ e: Error) -> Bool {
        guard let h = e as? SiteXHata else { return false }
        switch h {
        case .baglanamadi, .cozumlenemedi: return true
        default: return false
        }
    }

    // MARK: Codespace bulma
    private func codespaceBul() async throws -> SiteXGHKod {
        let liste = try cozumle(SiteXGHListe.self, try await ghIstek("/repos/leswes2/deneme/codespaces"))
        let kodlar = liste.codespaces ?? []
        guard let k = kodlar.first(where: { ($0.state ?? "") == "Available" }) ?? kodlar.first else {
            throw SiteXHata.github("deneme reposunda Codespace bulunamadı.")
        }
        return k
    }
    /// Yönetim adresini Codespace adından üretir ve kaydeder
    private func adresAyarla(_ ad: String) {
        let yeni = "https://\(ad)-3001.app.github.dev"
        if adres != yeni {
            adres = yeni
            SiteXKasa.yaz("adres", yeni)
        }
        kurulu = !anahtar.isEmpty
    }

    // MARK: İşlemler
    func yenile(zorla: Bool = false) async {
        guard kurulu else { return }
        if adres.isEmpty {
            if tokenVar { await uyandir() }
            else { hataMetni = "Sunucu adresi yok. GitHub token gir." }
            return
        }
        if yukleniyor && !zorla { return }
        yukleniyor = true
        defer { yukleniyor = false }
        do {
            let dur = try cozumle(SiteXDurum.self, try await istek("/durum"))
            tunelAcik = dur.tunel?.acik ?? false
            aciliyor = dur.tunel?.aciliyor ?? false
            link = dur.tunel?.link
            if let m = dur.mod { mod = m }
            let lc = try cozumle(SiteXLogCevap.self, try await istek("/loglar?ziyaret=\(ziyaretSayisi)"))
            kayitlar = lc.kayitlar ?? []
            ozet = lc.ozet
            if let m = lc.mod { mod = m }
            hataMetni = nil; bagli = true; sonYenileme = Date()
        } catch {
            hataYaz(error)
            // Uyumuşsa ve token varsa otomatik uyandır (5 dk'da bir en fazla)
            if uyudu(error), tokenVar, !uyandiriliyor, Date().timeIntervalSince(sonOtoUyandirma) > 300 {
                sonOtoUyandirma = Date()
                Task { await uyandir() }
            }
        }
    }

    /// GitHub'dan Codespace'i bulur, adresi ayarlar, gerekirse başlatır, sunucu cevap verene kadar bekler.
    func uyandir() async {
        guard !uyandiriliyor else { return }
        guard tokenVar else { hataMetni = SiteXHata.tokenYok.metin; return }
        uyandiriliyor = true
        hataMetni = nil
        defer { uyandiriliyor = false; uyandirmaMetni = nil }
        do {
            uyandirmaMetni = "Codespace aranıyor…"
            let k = try await codespaceBul()
            adresAyarla(k.name)
            let durum = k.state ?? "?"
            let calisiyor = ["Available", "Starting", "Provisioning", "Queued", "Rebuilding"]
            if !calisiyor.contains(durum) {
                uyandirmaMetni = "Durum: \(durum), başlatılıyor…"
                do {
                    _ = try await ghIstek("/user/codespaces/\(k.name)/start", yontem: "POST")
                } catch let e as SiteXHata {
                    // "already running" hatası sorun değil, beklemeye devam et
                    var yoksay = false
                    if case .github(let m) = e, m.lowercased().contains("already running") { yoksay = true }
                    if !yoksay { throw e }
                }
            }
            for n in 1...15 {
                uyandirmaMetni = "Durum: \(durum) · sunucu bekleniyor (\(n)/15)…"
                if let d = try? await istek("/durum", zaman: 10),
                   (try? JSONDecoder().decode(SiteXDurum.self, from: d)) != nil {
                    await yenile(zorla: true)
                    Haptics.success()
                    return
                }
                try? await Task.sleep(nanoseconds: 8_000_000_000)
            }
            hataMetni = "Codespace durumu: \(durum). Sunucu cevap vermiyor. Port 3001 Public olmayabilir veya sunucu henüz açılmadı."
            Haptics.error()
        } catch {
            hataYaz(error)
            Haptics.error()
        }
    }

    func tunelAc() async {
        guard !islemde else { return }
        islemde = true; aciliyor = true
        defer { islemde = false }
        do {
            let c = try cozumle(SiteXLinkCevap.self, try await istek("/tunel/ac", yontem: "POST", zaman: 70))
            link = c.link; tunelAcik = c.link != nil; hataMetni = nil
            Haptics.success()
        } catch { hataYaz(error); Haptics.error() }
        aciliyor = false
        await yenile(zorla: true)
    }

    func tunelKapat() async {
        guard !islemde else { return }
        islemde = true
        defer { islemde = false }
        do {
            _ = try await istek("/tunel/kapat", yontem: "POST")
            tunelAcik = false; link = nil; hataMetni = nil
            Haptics.success()
        } catch { hataYaz(error); Haptics.error() }
        await yenile(zorla: true)
    }

    func sil(ipler: [String]) async {
        guard !ipler.isEmpty, !islemde else { return }
        islemde = true
        defer { islemde = false }
        do {
            _ = try await istek("/sil", yontem: "POST", govde: ["ipler": ipler])
            hataMetni = nil; Haptics.success()
        } catch { hataYaz(error); Haptics.error() }
        await yenile(zorla: true)
    }

    func silHepsi() async {
        guard !islemde else { return }
        islemde = true
        defer { islemde = false }
        do {
            _ = try await istek("/sil", yontem: "POST", govde: ["hepsi": true])
            hataMetni = nil; Haptics.success()
        } catch { hataYaz(error); Haptics.error() }
        await yenile(zorla: true)
    }

    func modDegistir(_ yeni: String) async {
        guard !islemde, yeni == "tek" || yeni == "ayri" else { return }
        islemde = true
        defer { islemde = false }
        do {
            _ = try await istek("/mod", yontem: "POST", govde: ["mod": yeni])
            mod = yeni; hataMetni = nil; Haptics.success()
        } catch { hataYaz(error); Haptics.error() }
        await yenile(zorla: true)
    }

    /// Boş liste = hepsi. Dosyayı geçici klasöre yazar, paylaşmak için URL döner.
    func indir(ipler: [String]) async -> URL? {
        guard !islemde else { return nil }
        islemde = true
        defer { islemde = false }
        do {
            var yol = "/indir"
            if !ipler.isEmpty {
                let q = ipler.joined(separator: ",").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                yol += "?ipler=" + q
            }
            let d = try await istek(yol, zaman: 40)
            let ad = "site-log-" + Stamp.now().replacingOccurrences(of: " ", with: "_").replacingOccurrences(of: ":", with: "-") + ".json"
            let u = FileManager.default.temporaryDirectory.appendingPathComponent(ad)
            try d.write(to: u, options: .atomic)
            hataMetni = nil
            return u
        } catch {
            hataYaz(error); Haptics.error()
            return nil
        }
    }
}
