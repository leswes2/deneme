import Foundation
import CryptoKit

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
    let durum: EQDurum
    let not: String
}

enum EQHata: Error {
    case engel(String)
    case belirsiz(String)
}

struct EQYanit {
    let kod: Int
    let govde: Data
    var metin: String { String(data: govde, encoding: .utf8) ?? "" }
    var json: Any? { try? JSONSerialization.jsonObject(with: govde) }
}

typealias EQKarar = (EQDurum, String)

struct EQModul {
    let ad: String
    let cagri: @Sendable (String) async throws -> EQKarar
}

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

    static func istek(_ adres: String,
                      metot: String = "GET",
                      baslik: [String: String] = [:],
                      govde: Data? = nil) async throws -> EQYanit {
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
        let y = EQYanit(kod: h.statusCode, govde: d)

        if h.statusCode == 429 { throw EQHata.engel("Hız sınırı (429)") }
        if h.statusCode == 403 || h.statusCode == 503 || h.statusCode == 451 {
            throw EQHata.engel("Site isteği reddetti (\(h.statusCode))")
        }
        let m = y.metin.lowercased()
        if m.hasPrefix("<") || m.contains("<html") {
            let isaretler = ["captcha", "just a moment", "cf-chl", "access denied", "unusual traffic", "are you a robot"]
            if isaretler.contains(where: { m.contains($0) }) {
                throw EQHata.engel("Koruma/captcha sayfası")
            }
        }
        return y
    }
}

enum EQModuller {

    static let hepsi: [EQModul] = [

        EQModul(ad: "Gravatar") { e in
            let h = Insecure.MD5.hash(data: Data(e.utf8)).map { String(format: "%02x", $0) }.joined()
            let y = try await EQAg.istek("https://gravatar.com/avatar/\(h)?d=404&s=8")
            if y.kod == 200 { return (.kayitli, "Avatar bulundu") }
            if y.kod == 404 { return (.yok, "Avatar yok (hesap olsa da avatarı olmayabilir)") }
            return (.bilinmiyor, "Beklenmeyen kod \(y.kod)")
        },

        EQModul(ad: "Spotify") { e in
            let y = try await EQAg.istek("https://spclient.wg.spotify.com/signup/public/v1/account?validate=1&email=\(EQAg.kodla(e))")
            guard let j = y.json as? [String: Any], let s = j["status"] as? Int else {
                return (.bilinmiyor, "Yanıt anlaşılamadı (\(y.kod))")
            }
            if s == 20 { return (.kayitli, "E-posta zaten kayıtlı") }
            if s == 1 { return (.yok, "Kayıt için müsait") }
            return (.bilinmiyor, "Durum kodu \(s)")
        },

        EQModul(ad: "Pinterest") { e in
            let veri: [String: Any] = ["options": ["email": e], "context": [String: String]()]
            guard let g = EQAg.jsonGovde(veri), let s = String(data: g, encoding: .utf8) else {
                throw EQHata.belirsiz("İstek hazırlanamadı")
            }
            let adres = "https://www.pinterest.com/_ngjs/resource/EmailExistsResource/get/?source_url=%2F&data=\(EQAg.kodla(s))"
            let y = try await EQAg.istek(adres, baslik: ["X-Requested-With": "XMLHttpRequest"])
            guard let j = y.json as? [String: Any],
                  let rr = j["resource_response"] as? [String: Any],
                  let b = rr["data"] as? Bool else {
                return (.bilinmiyor, "Yanıt anlaşılamadı (\(y.kod))")
            }
            return b ? (.kayitli, "E-posta kayıtlı") : (.yok, "Kayıt bulunamadı")
        },

        EQModul(ad: "Firefox Hesabı") { e in
            let y = try await EQAg.istek("https://api.accounts.firefox.com/v1/account/status",
                                         metot: "POST",
                                         baslik: ["Content-Type": "application/json"],
                                         govde: EQAg.jsonGovde(["email": e]))
            guard let j = y.json as? [String: Any], let b = j["exists"] as? Bool else {
                return (.bilinmiyor, "Yanıt anlaşılamadı (\(y.kod))")
            }
            return b ? (.kayitli, "Hesap var") : (.yok, "Hesap yok")
        },

        EQModul(ad: "Microsoft (iş/okul)") { e in
            let y = try await EQAg.istek("https://login.microsoftonline.com/common/GetCredentialType?mkt=en-US",
                                         metot: "POST",
                                         baslik: ["Content-Type": "application/json"],
                                         govde: EQAg.jsonGovde(["Username": e]))
            guard let j = y.json as? [String: Any] else {
                return (.bilinmiyor, "Yanıt anlaşılamadı (\(y.kod))")
            }
            if let t = j["ThrottleStatus"] as? Int, t == 1 { throw EQHata.engel("Microsoft hız sınırı") }
            guard let r = j["IfExistsResult"] as? Int else { return (.bilinmiyor, "Sonuç alanı yok") }
            switch r {
            case 0: return (.kayitli, "Microsoft/Entra hesabı var")
            case 5, 6: return (.kayitli, "Başka kimlik sağlayıcıda hesap var")
            case 1: return (.yok, "Microsoft iş/okul hesabı yok")
            default: return (.bilinmiyor, "Sonuç kodu \(r)")
            }
        },

        EQModul(ad: "Microsoft (kişisel)") { e in
            let g: [String: Any] = ["username": e, "uaid": UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(),
                                    "isOtherIdpSupported": false, "checkPhones": false, "isSignup": false]
            let y = try await EQAg.istek("https://login.live.com/GetCredentialType.srf",
                                         metot: "POST",
                                         baslik: ["Content-Type": "application/json"],
                                         govde: EQAg.jsonGovde(g))
            guard let j = y.json as? [String: Any] else {
                return (.bilinmiyor, "Yanıt anlaşılamadı (\(y.kod))")
            }
            if let t = j["ThrottleStatus"] as? Int, t == 1 { throw EQHata.engel("Microsoft hız sınırı") }
            guard let r = j["IfExistsResult"] as? Int else { return (.bilinmiyor, "Sonuç alanı yok") }
            switch r {
            case 0: return (.kayitli, "Microsoft kişisel hesabı var")
            case 1: return (.yok, "Microsoft kişisel hesabı yok")
            default: return (.bilinmiyor, "Sonuç kodu \(r)")
            }
        },

        EQModul(ad: "WordPress.com") { e in
            let y = try await EQAg.istek("https://public-api.wordpress.com/rest/v1.1/users/\(EQAg.kodla(e))/auth-options")
            if y.kod == 200 { return (.kayitli, "Hesap var") }
            if y.kod == 404 { return (.yok, "Hesap yok") }
            return (.bilinmiyor, "Beklenmeyen kod \(y.kod)")
        },

        EQModul(ad: "Duolingo") { e in
            let y = try await EQAg.istek("https://www.duolingo.com/2017-06-30/users?email=\(EQAg.kodla(e))")
            guard let j = y.json as? [String: Any], let u = j["users"] as? [Any] else {
                return (.bilinmiyor, "Yanıt anlaşılamadı (\(y.kod))")
            }
            return u.isEmpty ? (.yok, "Hesap yok") : (.kayitli, "Hesap var")
        },

        EQModul(ad: "Strava") { e in
            let y = try await EQAg.istek("https://www.strava.com/athletes/email_unique?email=\(EQAg.kodla(e))")
            let m = y.metin.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if m == "false" { return (.kayitli, "E-posta kayıtlı") }
            if m == "true" { return (.yok, "E-posta kayıtlı değil") }
            return (.bilinmiyor, "Yanıt anlaşılamadı (\(y.kod))")
        },

        EQModul(ad: "X (Twitter)") { e in
            let y = try await EQAg.istek("https://api.twitter.com/i/users/email_available.json?email=\(EQAg.kodla(e))")
            guard let j = y.json as? [String: Any], let t = j["taken"] as? Bool else {
                return (.bilinmiyor, "Yanıt anlaşılamadı (\(y.kod))")
            }
            return t ? (.kayitli, "E-posta kayıtlı") : (.yok, "E-posta kayıtlı değil")
        }
    ]

    static func hibp(anahtar: String) -> EQModul {
        EQModul(ad: "Veri sızıntıları (HIBP)") { e in
            let y = try await EQAg.istek("https://haveibeenpwned.com/api/v3/breachedaccount/\(EQAg.kodla(e))?truncateResponse=true",
                                         baslik: ["hibp-api-key": anahtar, "user-agent": "DarkTools"])
            if y.kod == 401 { throw EQHata.engel("HIBP anahtarı geçersiz") }
            if y.kod == 404 { return (.yok, "Bilinen sızıntıda yok") }
            if y.kod == 200 {
                guard let liste = y.json as? [[String: Any]] else { return (.bilinmiyor, "Yanıt anlaşılamadı") }
                let adlar = liste.compactMap { $0["Name"] as? String }
                let ilk = adlar.prefix(8).joined(separator: ", ")
                let fazla = adlar.count > 8 ? " +\(adlar.count - 8)" : ""
                return (.kayitli, "\(adlar.count) sızıntı: \(ilk)\(fazla)")
            }
            return (.bilinmiyor, "Beklenmeyen kod \(y.kod)")
        }
    }
}

enum EQCalistirici {
    static func calistir(_ m: EQModul, _ eposta: String) async -> EQSonuc {
        for deneme in 0..<2 {
            if Task.isCancelled { return EQSonuc(site: m.ad, durum: .bilinmiyor, not: "İptal edildi") }
            do {
                let (d, n) = try await m.cagri(eposta)
                return EQSonuc(site: m.ad, durum: d, not: n)
            } catch let h as EQHata {
                switch h {
                case .engel(let n): return EQSonuc(site: m.ad, durum: .engellendi, not: n)
                case .belirsiz(let n): return EQSonuc(site: m.ad, durum: .bilinmiyor, not: n)
                }
            } catch {
                if deneme == 0 {
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    continue
                }
                return EQSonuc(site: m.ad, durum: .bilinmiyor, not: "Ağ hatası: \(error.localizedDescription)")
            }
        }
        return EQSonuc(site: m.ad, durum: .bilinmiyor, not: "Sonuç alınamadı")
    }
}

@MainActor
final class EQMotor: ObservableObject {
    @Published var sonuclar: [EQSonuc] = []
    @Published var calisiyor = false
    @Published var toplam = 0
    @Published var bitti = 0
    @Published var sonEposta = ""
    private var gorev: Task<Void, Never>?

    func tara(_ eposta: String, hibpAnahtar: String) {
        gorev?.cancel()
        var l = EQModuller.hepsi
        let a = hibpAnahtar.trimmingCharacters(in: .whitespacesAndNewlines)
        if !a.isEmpty { l.append(EQModuller.hibp(anahtar: a)) }
        let liste = l

        sonuclar = []
        toplam = liste.count
        bitti = 0
        sonEposta = eposta
        calisiyor = true

        gorev = Task {
            await withTaskGroup(of: EQSonuc.self) { grup in
                for m in liste {
                    grup.addTask { await EQCalistirici.calistir(m, eposta) }
                }
                for await s in grup {
                    if Task.isCancelled {
                        grup.cancelAll()
                        break
                    }
                    self.sonuclar.append(s)
                    self.bitti += 1
                }
            }
            if !Task.isCancelled { self.calisiyor = false }
        }
    }

    func durdur() {
        gorev?.cancel()
        calisiyor = false
    }

    func rapor() -> String {
        var s = "E-posta sorgu: \(sonEposta)\n"
        let sirali = sonuclar.sorted { ($0.durum.sira, $0.site) < ($1.durum.sira, $1.site) }
        for r in sirali { s += "\n[\(r.durum.etiket)] \(r.site) - \(r.not)" }
        return s
    }
}
