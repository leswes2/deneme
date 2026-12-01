import Foundation
import CryptoKit

// MARK: - Temel tipler

enum EQDurum: String {
    case kayitli, yok, bilinmiyor, engellendi

    var etiket: String {
        switch self {
        case .kayitli: return "Kayıtlı"
        case .yok: return "Yok"
        case .bilinmiyor: return "Bilinmiyor"
        case .engellendi: return "Engellendi"
        }
    }

    var sira: Int {
        switch self {
        case .kayitli: return 0
        case .engellendi: return 1
        case .bilinmiyor: return 2
        case .yok: return 3
        }
    }
}

struct EQSonuc: Identifiable {
    let id = UUID()
    let site: String
    let kategori: String
    let durum: EQDurum
    let not: String
    let sure: Int
}

struct EQBilgi: Identifiable {
    let id = UUID()
    let baslik: String
    let deger: String
}

struct EQKayit: Codable, Identifiable {
    let eposta: String
    let tarih: Date
    let kayitli: [String]
    let engel: Int
    let bilinmiyor: Int
    let yok: Int
    var id: String { eposta }
}

struct EQToplu: Identifiable {
    let id = UUID()
    let eposta: String
    var kayitli: [String] = []
    var engel = 0
    var bilinmiyor = 0
    var yok = 0
    var bitti = false
}

enum EQHata: Error {
    case engel(String)
    case belirsiz(String)
}

struct EQYanit {
    let kod: Int
    let govde: Data
    let basliklar: [String: String]
    let cerezler: [HTTPCookie]
    var metin: String { String(data: govde, encoding: .utf8) ?? "" }
    var json: Any? { try? JSONSerialization.jsonObject(with: govde) }
}

typealias EQKarar = (EQDurum, String)

struct EQModul {
    let ad: String
    let kategori: String
    let alanlar: [String]
    let cagri: @Sendable (String) async throws -> EQKarar

    init(ad: String,
         kategori: String = "Genel",
         alanlar: [String] = [],
         cagri: @escaping @Sendable (String) async throws -> EQKarar) {
        self.ad = ad
        self.kategori = kategori
        self.alanlar = alanlar
        self.cagri = cagri
    }
}

// MARK: - Ağ katmanı

enum EQAg {
    static let oturum: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 12
        c.timeoutIntervalForResource = 20
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    static let ua = "Mozilla/5.0 (iPhone; CPU iPhone OS like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Safari/604.1"

    static func kodla(_ s: String) -> String {
        var izin = CharacterSet.alphanumerics
        izin.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: izin) ?? s
    }

    static func jsonGovde(_ nesne: Any) -> Data? {
        guard JSONSerialization.isValidJSONObject(nesne) else { return nil }
        return try? JSONSerialization.data(withJSONObject: nesne)
    }

    static func formGovde(_ d: [String: String]) -> Data {
        let s = d.map { "\(kodla($0.key))=\(kodla($0.value))" }.joined(separator: "&")
        return Data(s.utf8)
    }

    static func md5(_ s: String) -> String {
        Insecure.MD5.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func cerezTemizle() {
        if let depo = oturum.configuration.httpCookieStorage {
            for c in depo.cookies ?? [] { depo.deleteCookie(c) }
        }
    }

    static func istek(_ adres: String,
                      metot: String = "GET",
                      baslik: [String: String] = [:],
                      govde: Data? = nil,
                      koruma: Bool = true) async throws -> EQYanit {
        guard let url = URL(string: adres) else { throw EQHata.belirsiz("Geçersiz adres") }
        var r = URLRequest(url: url)
        r.httpMethod = metot
        r.setValue(ua, forHTTPHeaderField: "User-Agent")
        r.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        r.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        for (k, v) in baslik { r.setValue(v, forHTTPHeaderField: k) }
        if let g = govde { r.httpBody = g }

        let (d, resp) = try await oturum.data(for: r)
        guard let h = resp as? HTTPURLResponse else { throw EQHata.belirsiz("Yanıt okunamadı") }

        var kucuk: [String: String] = [:]
        var orijinal: [String: String] = [:]
        for (k, v) in h.allHeaderFields {
            if let ks = k as? String, let vs = v as? String {
                kucuk[ks.lowercased()] = vs
                orijinal[ks] = vs
            }
        }
        let cerezler = HTTPCookie.cookies(withResponseHeaderFields: orijinal, for: url)
        let y = EQYanit(kod: h.statusCode, govde: d, basliklar: kucuk, cerezler: cerezler)

        if h.statusCode == 429 { throw EQHata.engel("Hız sınırı (429)") }
        if h.statusCode == 403 || h.statusCode == 503 || h.statusCode == 451 {
            throw EQHata.engel("Site isteği reddetti (\(h.statusCode))")
        }
        if koruma {
            let m = y.metin.lowercased()
            if m.hasPrefix("<") || m.contains("<html") {
                let isaretler = ["captcha", "just a moment", "cf-chl", "access denied", "unusual traffic", "are you a robot"]
                if isaretler.contains(where: { m.contains($0) }) {
                    throw EQHata.engel("Koruma/captcha sayfası")
                }
            }
        }
        return y
    }
}

// MARK: - Yardımcılar

enum EQYardimci {
    static let tekKullanimlik: Set<String> = [
        "mailinator.com", "guerrillamail.com", "10minutemail.com", "temp-mail.org", "tempmail.com",
        "yopmail.com", "trashmail.com", "throwawaymail.com", "sharklasers.com", "getnada.com",
        "maildrop.cc", "dispostable.com", "fakeinbox.com", "mohmal.com", "tempail.com",
        "emailondeck.com", "mintemail.com", "spambox.us", "mailnesia.com", "burnermail.io",
        "moakt.com", "tmpmail.org", "discard.email", "mytemp.email", "inboxkitten.com"
    ]

    static let ucretsiz: Set<String> = [
        "gmail.com", "googlemail.com", "outlook.com", "hotmail.com", "live.com", "yahoo.com",
        "icloud.com", "me.com", "proton.me", "protonmail.com", "pm.me", "yandex.com", "yandex.ru",
        "mail.ru", "gmx.com", "gmx.net", "aol.com", "zoho.com", "hotmail.com.tr", "outlook.com.tr"
    ]

    static func yerel(_ e: String) -> String {
        guard let i = e.firstIndex(of: "@") else { return e }
        return String(e[..<i])
    }

    static func alan(_ e: String) -> String {
        guard let i = e.firstIndex(of: "@") else { return "" }
        return String(e[e.index(after: i)...]).lowercased()
    }

    static func gecerli(_ e: String) -> Bool {
        guard let at = e.firstIndex(of: "@") else { return false }
        let yerel = e[..<at]
        let alan = e[e.index(after: at)...]
        return !yerel.isEmpty && alan.contains(".") && !alan.hasPrefix(".")
            && !alan.hasSuffix(".") && !e.contains(" ")
            && e.filter({ $0 == "@" }).count == 1
    }

    static func varyasyonlar(_ e: String) -> [String] {
        let y = yerel(e)
        let a = alan(e)
        var temel = y
        if let p = temel.firstIndex(of: "+") { temel = String(temel[..<p]) }
        let gmail = (a == "gmail.com" || a == "googlemail.com")
        if gmail { temel = temel.replacingOccurrences(of: ".", with: "") }
        var s: [String] = []
        if !temel.isEmpty && temel != y { s.append(temel + "@" + a) }
        if gmail && !temel.isEmpty {
            s.append(temel + "@" + (a == "gmail.com" ? "googlemail.com" : "gmail.com"))
        }
        return Array(Set(s)).filter { $0 != e }.sorted()
    }

    static func sirali(_ l: [EQSonuc]) -> [EQSonuc] {
        l.sorted { ($0.durum.sira, $0.site) < ($1.durum.sira, $1.site) }
    }

    static func csvHucre(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    static func hataMetni(_ e: Error) -> String {
        if let h = e as? EQHata {
            switch h {
            case .engel(let n): return n
            case .belirsiz(let n): return n
            }
        }
        return e.localizedDescription
    }

    static func yerelBilgiler(_ e: String) -> [EQBilgi] {
        let y = yerel(e)
        let a = alan(e)
        var b = [EQBilgi(baslik: "Alan adı", deger: a),
                 EQBilgi(baslik: "Kullanıcı kısmı", deger: y)]
        if tekKullanimlik.contains(a) {
            b.append(EQBilgi(baslik: "Uyarı", deger: "Tek kullanımlık e-posta servisi"))
        }
        if ucretsiz.contains(a) {
            b.append(EQBilgi(baslik: "Sağlayıcı türü", deger: "Ücretsiz genel sağlayıcı"))
        }
        if let p = y.firstIndex(of: "+") {
            b.append(EQBilgi(baslik: "Etiketli adres", deger: "+etiket içeriyor, asıl kullanıcı: " + String(y[..<p])))
        }
        return b
    }
}

// MARK: - Ön analiz

enum EQOnAnaliz {
    static func calistir(_ e: String) async -> [EQBilgi] {
        let alan = EQYardimci.alan(e)
        async let mx = mxBilgisi(alan)
        async let gr = gravatarProfil(e)
        async let er = emailRep(e)
        var b = EQYardimci.yerelBilgiler(e)
        b += await mx
        b += await gr
        b += await er
        return b
    }

    static func saglayici(_ hostlar: [String]) -> String? {
        let h = hostlar.joined(separator: " ")
        if h.contains("google.com") || h.contains("googlemail.com") { return "Google (Gmail/Workspace)" }
        if h.contains("outlook.com") || h.contains("protection.outlook") { return "Microsoft 365/Outlook" }
        if h.contains("yahoodns") || h.contains("yahoo.com") { return "Yahoo" }
        if h.contains("protonmail") || h.contains("proton.ch") { return "Proton Mail" }
        if h.contains("yandex") { return "Yandex" }
        if h.contains("icloud") || h.contains("mail.me.com") { return "Apple iCloud" }
        if h.contains("zoho") { return "Zoho" }
        if h.contains("mimecast") { return "Mimecast (kurumsal filtre)" }
        if h.contains("mail.ru") { return "Mail.ru" }
        return nil
    }

    static func mxBilgisi(_ alan: String) async -> [EQBilgi] {
        do {
            let y = try await EQAg.istek("https://dns.google/resolve?name=\(EQAg.kodla(alan))&type=MX", koruma: false)
            guard let j = y.json as? [String: Any] else {
                return [EQBilgi(baslik: "MX kaydı", deger: "Yanıt anlaşılamadı")]
            }
            if let s = j["Status"] as? Int, s == 3 {
                return [EQBilgi(baslik: "MX kaydı", deger: "Alan adı bulunamadı (NXDOMAIN), adres büyük ihtimalle geçersiz")]
            }
            let cevap = (j["Answer"] as? [[String: Any]]) ?? []
            var kayitlar: [(Int, String)] = []
            for c in cevap {
                if let t = c["type"] as? Int, t != 15 { continue }
                guard let d = c["data"] as? String else { continue }
                let p = d.split(separator: " ")
                if p.count >= 2, let oncelik = Int(p[0]) {
                    let host = String(p[1]).trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
                    kayitlar.append((oncelik, host))
                }
            }
            if kayitlar.isEmpty {
                return [EQBilgi(baslik: "MX kaydı", deger: "MX kaydı yok, posta alamıyor olabilir")]
            }
            kayitlar.sort { $0.0 < $1.0 }
            let hostlar = kayitlar.map { $0.1 }
            var cikti = [EQBilgi(baslik: "MX sunucuları", deger: hostlar.prefix(3).joined(separator: ", "))]
            if let s = saglayici(hostlar) {
                cikti.append(EQBilgi(baslik: "Posta sağlayıcısı", deger: s))
            }
            return cikti
        } catch {
            return [EQBilgi(baslik: "MX kaydı", deger: "Sorgulanamadı: " + EQYardimci.hataMetni(error))]
        }
    }

    static func gravatarProfil(_ e: String) async -> [EQBilgi] {
        do {
            let y = try await EQAg.istek("https://gravatar.com/\(EQAg.md5(e)).json", koruma: false)
            guard y.kod == 200,
                  let j = y.json as? [String: Any],
                  let giris = (j["entry"] as? [[String: Any]])?.first else { return [] }
            var b: [EQBilgi] = []
            if let s = giris["displayName"] as? String, !s.isEmpty {
                b.append(EQBilgi(baslik: "Gravatar adı", deger: s))
            }
            if let s = giris["preferredUsername"] as? String, !s.isEmpty {
                b.append(EQBilgi(baslik: "Gravatar kullanıcı adı", deger: s))
            }
            if let s = giris["currentLocation"] as? String, !s.isEmpty {
                b.append(EQBilgi(baslik: "Gravatar konum", deger: s))
            }
            if let s = giris["aboutMe"] as? String, !s.isEmpty {
                b.append(EQBilgi(baslik: "Gravatar hakkında", deger: String(s.prefix(160))))
            }
            if let h = giris["accounts"] as? [[String: Any]] {
                let l = h.compactMap { a -> String? in
                    let ad = (a["shortname"] as? String) ?? (a["name"] as? String) ?? "hesap"
                    guard let u = a["url"] as? String else { return nil }
                    return ad + ": " + u
                }
                if !l.isEmpty {
                    b.append(EQBilgi(baslik: "Gravatar'a bağlı hesaplar", deger: l.joined(separator: "\n")))
                }
            }
            if let u = giris["urls"] as? [[String: Any]] {
                let l = u.compactMap { $0["value"] as? String }
                if !l.isEmpty {
                    b.append(EQBilgi(baslik: "Gravatar bağlantıları", deger: l.joined(separator: "\n")))
                }
            }
            if b.isEmpty { b.append(EQBilgi(baslik: "Gravatar", deger: "Profil var")) }
            return b
        } catch {
            return []
        }
    }

    static func emailRep(_ e: String) async -> [EQBilgi] {
        do {
            let y = try await EQAg.istek("https://emailrep.io/\(EQAg.kodla(e))", koruma: false)
            guard y.kod == 200, let j = y.json as? [String: Any] else {
                return [EQBilgi(baslik: "EmailRep", deger: "Yanıt alınamadı (\(y.kod))")]
            }
            var b: [EQBilgi] = []
            if let r = j["reputation"] as? String { b.append(EQBilgi(baslik: "EmailRep itibar", deger: r)) }
            if let s = j["suspicious"] as? Bool {
                b.append(EQBilgi(baslik: "Şüpheli", deger: s ? "Evet" : "Hayır"))
            }
            if let n = j["references"] as? Int {
                b.append(EQBilgi(baslik: "Web'de referans sayısı", deger: String(n)))
            }
            if let d = j["details"] as? [String: Any] {
                let alanlar: [(String, String)] = [
                    ("first_seen", "İlk görülme"), ("last_seen", "Son görülme"),
                    ("credentials_leaked", "Kimlik bilgisi sızıntısı"), ("data_breach", "Veri ihlali kaydı"),
                    ("malicious_activity", "Zararlı etkinlik"), ("blacklisted", "Kara listede"),
                    ("disposable", "Tek kullanımlık"), ("free_provider", "Ücretsiz sağlayıcı"),
                    ("deliverable", "Teslim edilebilir"), ("days_since_domain_creation", "Alan yaşı (gün)")
                ]
                for (k, etiket) in alanlar {
                    guard let v = d[k] else { continue }
                    if k == "days_since_domain_creation" {
                        if let n = v as? Int { b.append(EQBilgi(baslik: etiket, deger: String(n))) }
                        continue
                    }
                    if let s = v as? String {
                        if !s.isEmpty { b.append(EQBilgi(baslik: etiket, deger: s)) }
                    } else if let bo = v as? Bool {
                        b.append(EQBilgi(baslik: etiket, deger: bo ? "Evet" : "Hayır"))
                    }
                }
                if let p = d["profiles"] as? [String], !p.isEmpty {
                    b.append(EQBilgi(baslik: "EmailRep profilleri", deger: p.joined(separator: ", ")))
                }
            }
            return b
        } catch {
            return [EQBilgi(baslik: "EmailRep", deger: "Sorgulanamadı: " + EQYardimci.hataMetni(error))]
        }
    }
}

// MARK: - Geçmiş (sadece cihazda)

enum EQDepo {
    private static let anahtar = "eqGecmis"

    static func yukle() -> [EQKayit] {
        guard let d = UserDefaults.standard.data(forKey: anahtar),
              let k = try? JSONDecoder().decode([EQKayit].self, from: d) else { return [] }
        return k
    }

    static func kaydet(_ k: [EQKayit]) {
        if let d = try? JSONEncoder().encode(k) {
            UserDefaults.standard.set(d, forKey: anahtar)
        }
    }
}

// MARK: - Çalıştırıcı

enum EQCalistirici {
    static func calistir(_ m: EQModul, _ eposta: String) async -> EQSonuc {
        let t0 = Date()
        func bitir(_ d: EQDurum, _ n: String) -> EQSonuc {
            EQSonuc(site: m.ad, kategori: m.kategori, durum: d, not: n,
                    sure: Int(Date().timeIntervalSince(t0) * 1000))
        }
        for deneme in 0..<2 {
            if Task.isCancelled { return bitir(.bilinmiyor, "İptal edildi") }
            do {
                let (d, n) = try await m.cagri(eposta)
                return bitir(d, n)
            } catch let h as EQHata {
                switch h {
                case .engel(let n): return bitir(.engellendi, n)
                case .belirsiz(let n): return bitir(.bilinmiyor, n)
                }
            } catch {
                if deneme == 0 {
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    continue
                }
                return bitir(.bilinmiyor, "Ağ hatası: \(error.localizedDescription)")
            }
        }
        return bitir(.bilinmiyor, "Sonuç alınamadı")
    }
}

// MARK: - Motor

@MainActor
final class EQMotor: ObservableObject {
    static let esZamanli = 6

    @Published var sonuclar: [EQSonuc] = []
    @Published var bilgiler: [EQBilgi] = []
    @Published var calisiyor = false
    @Published var bilgiYukleniyor = false
    @Published var toplam = 0
    @Published var bitti = 0
    @Published var sonEposta = ""
    @Published var gecmis: [EQKayit] = EQDepo.yukle()
    @Published var toplu: [EQToplu] = []
    @Published var topluCalisiyor = false

    private var gorev: Task<Void, Never>?
    private var bilgiGorevi: Task<Void, Never>?
    private var topluGorevi: Task<Void, Never>?

    // Tek sorgu
    func tara(_ eposta: String, hibpAnahtar: String) {
        gorev?.cancel()
        bilgiGorevi?.cancel()
        sonuclar = []
        bilgiler = []
        toplam = 0
        bitti = 0
        sonEposta = eposta
        calisiyor = true
        bilgiYukleniyor = true
        EQAg.cerezTemizle()

        bilgiGorevi = Task {
            let b = await EQOnAnaliz.calistir(eposta)
            if Task.isCancelled { return }
            self.bilgiler = b
            self.bilgiYukleniyor = false
        }
        gorev = Task {
            let r = await self.tarama(eposta, hibpAnahtar, canli: true)
            if Task.isCancelled { return }
            self.kaydet(eposta, r)
            self.calisiyor = false
        }
    }

    func durdur() {
        gorev?.cancel()
        bilgiGorevi?.cancel()
        topluGorevi?.cancel()
        calisiyor = false
        bilgiYukleniyor = false
        topluCalisiyor = false
    }

    // Toplu sorgu
    func topluTara(_ adresler: [String], hibpAnahtar: String) {
        topluGorevi?.cancel()
        var gorulen = Set<String>()
        let temiz = adresler
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty && EQYardimci.gecerli($0) && gorulen.insert($0).inserted }
        let liste = Array(temiz.prefix(25))
        toplu = liste.map { EQToplu(eposta: $0) }
        if liste.isEmpty { return }
        topluCalisiyor = true
        EQAg.cerezTemizle()

        topluGorevi = Task {
            for (i, e) in liste.enumerated() {
                if Task.isCancelled { break }
                let r = await self.tarama(e, hibpAnahtar, canli: false)
                if Task.isCancelled { break }
                var t = self.toplu[i]
                t.kayitli = r.filter { $0.durum == .kayitli }.map { $0.site }
                t.engel = r.filter { $0.durum == .engellendi }.count
                t.bilinmiyor = r.filter { $0.durum == .bilinmiyor }.count
                t.yok = r.filter { $0.durum == .yok }.count
                t.bitti = true
                self.toplu[i] = t
                self.kaydet(e, r)
                if i < liste.count - 1 {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                }
            }
            self.topluCalisiyor = false
        }
    }

    // Ortak tarama
    private func tarama(_ eposta: String, _ hibp: String, canli: Bool) async -> [EQSonuc] {
        var l = EQModuller.uygun(alan: EQYardimci.alan(eposta))
        let a = hibp.trimmingCharacters(in: .whitespacesAndNewlines)
        if !a.isEmpty { l.append(EQModuller.hibp(anahtar: a)) }
        let liste = l
        if canli {
            toplam = liste.count
            bitti = 0
        }
        var hepsi: [EQSonuc] = []
        await withTaskGroup(of: EQSonuc.self) { grup in
            var it = liste.makeIterator()
            var aktif = 0
            while aktif < EQMotor.esZamanli, let m = it.next() {
                grup.addTask { await EQCalistirici.calistir(m, eposta) }
                aktif += 1
            }
            while let s = await grup.next() {
                if Task.isCancelled {
                    grup.cancelAll()
                    break
                }
                hepsi.append(s)
                if canli {
                    self.sonuclar.append(s)
                    self.bitti += 1
                }
                if let m = it.next() {
                    grup.addTask { await EQCalistirici.calistir(m, eposta) }
                }
            }
        }
        return hepsi
    }

    private func kaydet(_ e: String, _ r: [EQSonuc]) {
        guard !r.isEmpty else { return }
        let k = EQKayit(eposta: e,
                        tarih: Date(),
                        kayitli: r.filter { $0.durum == .kayitli }.map { $0.site },
                        engel: r.filter { $0.durum == .engellendi }.count,
                        bilinmiyor: r.filter { $0.durum == .bilinmiyor }.count,
                        yok: r.filter { $0.durum == .yok }.count)
        var l = gecmis.filter { $0.eposta != e }
        l.insert(k, at: 0)
        gecmis = Array(l.prefix(25))
        EQDepo.kaydet(gecmis)
    }

    func gecmisiTemizle() {
        gecmis = []
        EQDepo.kaydet([])
    }

    // Dışa aktarma
    func rapor() -> String {
        var s = "E-posta sorgu: \(sonEposta)\n"
        if !bilgiler.isEmpty {
            s += "\n-- Ön analiz --"
            for b in bilgiler { s += "\n\(b.baslik): \(b.deger)" }
        }
        s += "\n\n-- Siteler --"
        for r in EQYardimci.sirali(sonuclar) {
            s += "\n[\(r.durum.etiket)] \(r.site) - \(r.not)"
        }
        return s
    }

    func csv() -> String {
        var s = "eposta,site,kategori,durum,not,sure_ms"
        for r in EQYardimci.sirali(sonuclar) {
            let h = [sonEposta, r.site, r.kategori, r.durum.etiket, r.not, String(r.sure)]
            s += "\n" + h.map { EQYardimci.csvHucre($0) }.joined(separator: ",")
        }
        return s
    }

    func topluCsv() -> String {
        var s = "eposta,kayitli_sayisi,kayitli_siteler,engellendi,bilinmiyor,yok"
        for t in toplu {
            let h = [t.eposta, String(t.kayitli.count), t.kayitli.joined(separator: " | "),
                     String(t.engel), String(t.bilinmiyor), String(t.yok)]
            s += "\n" + h.map { EQYardimci.csvHucre($0) }.joined(separator: ",")
        }
        return s
    }
}
