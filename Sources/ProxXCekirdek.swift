// Sources/ProxXCekirdek.swift
import Foundation
import Network
import Combine
import UIKit

// MARK: - Temel tipler

enum ProxXTur: String, CaseIterable, Identifiable, Codable {
    case socks5 = "SOCKS5"
    case http = "HTTP"
    case https = "HTTPS"
    var id: String { rawValue }
}

struct ProxXSonuc: Identifiable, Hashable, Codable {
    let adres: String          // host:port
    var gecikmeMs: Int         // iki ölçümün ortalaması
    var cikisIP: String
    var ulke: String? = nil        // iki harfli ülke kodu (TR, US ...)
    var anonimlik: String? = nil   // "elit" / "anonim" / "bilinmiyor"
    var kararlilik: Int? = nil     // 0-100
    var tunel: Bool? = nil         // HTTPS (CONNECT + TLS doğrulamalı) çalışıyor mu
    var id: String { adres }
}

struct ProxXKaynak {
    let url: String
    let semaSart: Bool     // true: sadece "tur://" önekli satırlar alınır
    let oncelikli: Bool    // true: taze/güvenilir liste, önce bunlar denenir
}

struct ProxXKaynakRapor: Identifiable {
    let id: String         // kaynak url
    let ad: String
    var durum: String      // "ok" / "hata" / "atlandı" / "bekliyor"
    var aday: Int          // bu çekimde kaynaktan gelen adet
    var denenen: Int       // bu testte denenen adet
    var canli: Int         // bu testte canlı çıkan adet
    var skor: Double?      // geçmiş toplam başarı oranı (0...1), yeterli veri yoksa nil
    var kotu: Bool
}

struct ProxXGecmisKaydi: Codable {
    let adres: String
    var ilk: Date          // ilk canlı görüldüğü an
    var son: Date          // son canlı görüldüğü an
    var canli: Int
    var deneme: Int
    var oran: Double { deneme > 0 ? Double(canli) / Double(deneme) : 0 }
}

// MARK: - Kaynaklar

enum ProxXKaynaklar {
    private static let gh = "https://raw.githubusercontent.com/"
    private static let cdn = "https://cdn.jsdelivr.net/gh/"

    private static func k(_ url: String, sema: Bool = false, onc: Bool = false) -> ProxXKaynak {
        ProxXKaynak(url: url, semaSart: sema, oncelikli: onc)
    }

    static func liste(_ tur: ProxXTur) -> [ProxXKaynak] {
        let taban: [ProxXKaynak]
        switch tur {
        case .socks5: taban = socks5
        case .http: taban = http
        case .https: taban = https
        }
        return taban + ozel(tur)
    }

    /// Kullanıcının eklediği kaynaklar (UserDefaults "proxx_ozel_<TUR>", sadece https).
    static func ozel(_ tur: ProxXTur) -> [ProxXKaynak] {
        let a = UserDefaults.standard.stringArray(forKey: "proxx_ozel_" + tur.rawValue) ?? []
        return a.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.hasPrefix("https://") }
            .map { k($0) }
    }

    static func kisaAd(_ url: String) -> String {
        guard let u = URL(string: url), let host = u.host else { return url }
        let c = u.pathComponents.filter { $0 != "/" }
        if host == "raw.githubusercontent.com", c.count >= 2 { return c[0] + "/" + c[1] }
        if host == "cdn.jsdelivr.net", c.count >= 3 {
            return c[1] + "/" + (c[2].components(separatedBy: "@").first ?? c[2]) + " (cdn)"
        }
        return host
    }

    private static let socks5: [ProxXKaynak] = [
        k(gh + "iplocate/free-proxy-list/main/protocols/socks5.txt", onc: true),
        k(cdn + "proxifly/free-proxy-list@main/proxies/protocols/socks5/data.txt", onc: true),
        k(gh + "proxifly/free-proxy-list/main/proxies/protocols/socks5/data.txt", onc: true),
        k(cdn + "proxyscrape/free-proxy-list@main/proxies/protocols/socks5/data.txt", onc: true),
        k(cdn + "proxyscrape/free-proxy-list@main/proxies/all/data.txt", sema: true, onc: true),
        k(gh + "monosans/proxy-list/main/proxies/socks5.txt", onc: true),
        k(cdn + "monosans/proxy-list@main/proxies/socks5.txt", onc: true),
        k(gh + "monosans/proxy-list/main/proxies/all.txt", sema: true, onc: true),
        k(gh + "TheSpeedX/SOCKS-List/master/socks5.txt"),
        k(cdn + "TheSpeedX/SOCKS-List@master/socks5.txt"),
        k(gh + "hookzof/socks5_list/master/proxy.txt"),
        k(gh + "ShiftyTR/Proxy-List/master/socks5.txt"),
        k(gh + "roosterkid/openproxylist/main/SOCKS5_RAW.txt"),
        k(gh + "ErcinDedeoglu/proxies/main/proxies/socks5.txt"),
        k(gh + "mmpx12/proxy-list/master/socks5.txt"),
        k(gh + "Zaeem20/FREE_PROXIES_LIST/master/socks5.txt"),
        k(gh + "prxchk/proxy-list/main/socks5.txt"),
        k(gh + "im-razvan/proxy_list/main/socks5.txt"),
        k(gh + "zevtyardt/proxy-list/main/socks5.txt"),
        k(gh + "B4RC0DE-TM/proxy-list/main/SOCKS5.txt"),
        k(gh + "saschazesiger/Free-Proxies/master/proxies/socks5.txt"),
        k(gh + "jetkai/proxy-list/main/online-proxies/txt/proxies-socks5.txt"),
        k(gh + "rdavydov/proxy-list/main/proxies/socks5.txt"),
        k(gh + "TuanMinPay/live-proxy/master/socks5.txt"),
        k(gh + "manuGMG/proxy-365/main/SOCKS5.txt"),
        k(gh + "HyperBeats/proxy-list/main/socks5.txt"),
        k(gh + "ALIILAPRO/Proxy/main/socks5.txt"),
        k(gh + "zloi-user/hideip.me/main/socks5.txt"),
        k("https://api.proxyscrape.com/?request=displayproxies&proxytype=socks5"),
        k("https://proxyspace.pro/socks5.txt"),
        // Yeni kaynaklar
        k(gh + "vakhov/fresh-proxy-list/master/socks5.txt"),
        k(cdn + "vakhov/fresh-proxy-list@master/socks5.txt"),
        k(gh + "officialputuid/KangProxy/KangProxy/socks5/socks5.txt"),
        k(gh + "MuRongPIG/Proxy-Master/main/socks5.txt"),
        k(gh + "Anonym0usWork1221/Free-Proxies/main/proxy_files/socks5_proxies.txt"),
        k(gh + "fyvri/fresh-proxy-list/archive/txt/socks5.txt"),
        k(gh + "gfpcom/free-proxy-list/main/list/socks5.txt"),
        k(gh + "vmheaven/VMHeaven-Free-Proxy-Updated/main/socks5.txt"),
        k(gh + "proxy4parsing/proxy-list/main/socks5.txt"),
        k(gh + "r00tee/Proxy-List/main/Socks5.txt"),
        k(gh + "Vann-Dev/proxy-list/main/proxies/socks5.txt"),
        k(gh + "ClearProxy/checked-proxy-list/main/socks5/raw/all.txt"),
        k(gh + "Skillter/ProxyGather/master/proxies/working-proxies-socks5.txt"),
        k(gh + "dpangestuw/Free-Proxy/main/socks5_proxies.txt"),
        k(gh + "sunny9577/proxy-scraper/master/generated/socks5_proxies.txt"),
        k(gh + "TheSpeedX/PROXY-List/master/socks5.txt"),
        k(cdn + "TheSpeedX/PROXY-List@master/socks5.txt")
    ]

    private static let httpBulk: [ProxXKaynak] = [
        k(gh + "TheSpeedX/SOCKS-List/master/http.txt"),
        k(cdn + "TheSpeedX/SOCKS-List@master/http.txt"),
        k(gh + "jetkai/proxy-list/main/online-proxies/txt/proxies-http.txt"),
        k(gh + "clarketm/proxy-list/master/proxy-list-raw.txt"),
        k(gh + "sunny9577/proxy-scraper/master/proxies.txt"),
        k(gh + "roosterkid/openproxylist/main/HTTPS_RAW.txt"),
        k(gh + "opsxcq/proxy-list/master/list.txt"),
        k(gh + "saschazesiger/Free-Proxies/master/proxies/http.txt"),
        k(gh + "HyperBeats/proxy-list/main/http.txt"),
        k(gh + "mmpx12/proxy-list/master/http.txt"),
        k(gh + "prxchk/proxy-list/main/http.txt"),
        k(gh + "casals-ar/proxy-list/main/http"),
        k(gh + "ErcinDedeoglu/proxies/main/proxies/http.txt"),
        k(gh + "rdavydov/proxy-list/main/proxies/http.txt"),
        k(gh + "zevtyardt/proxy-list/main/http.txt"),
        k(gh + "ShiftyTR/Proxy-List/master/http.txt"),
        k("https://api.proxyscrape.com/?request=displayproxies&proxytype=http"),
        k("https://proxyspace.pro/http.txt"),
        // Yeni kaynaklar
        k(gh + "vakhov/fresh-proxy-list/master/http.txt"),
        k(cdn + "vakhov/fresh-proxy-list@master/http.txt"),
        k(gh + "officialputuid/KangProxy/KangProxy/http/http.txt"),
        k(gh + "MuRongPIG/Proxy-Master/main/http.txt"),
        k(gh + "Anonym0usWork1221/Free-Proxies/main/proxy_files/http_proxies.txt"),
        k(gh + "fyvri/fresh-proxy-list/archive/txt/http.txt"),
        k(gh + "gfpcom/free-proxy-list/main/list/http.txt"),
        k(gh + "vmheaven/VMHeaven-Free-Proxy-Updated/main/http.txt"),
        k(gh + "proxy4parsing/proxy-list/main/http.txt"),
        k(gh + "Vann-Dev/proxy-list/main/proxies/http.txt"),
        k(gh + "ClearProxy/checked-proxy-list/main/http/raw/all.txt"),
        k(gh + "dpangestuw/Free-Proxy/main/http_proxies.txt"),
        k(gh + "TheSpeedX/PROXY-List/master/http.txt"),
        k(gh + "Zaeem20/FREE_PROXIES_LIST/master/http.txt"),
        k(gh + "databay-labs/free-proxy-list/master/http.txt")
    ]

    private static let http: [ProxXKaynak] = [
        k(gh + "iplocate/free-proxy-list/main/protocols/http.txt", onc: true),
        k(cdn + "proxifly/free-proxy-list@main/proxies/protocols/http/data.txt", onc: true),
        k(gh + "proxifly/free-proxy-list/main/proxies/protocols/http/data.txt", onc: true),
        k(cdn + "proxyscrape/free-proxy-list@main/proxies/protocols/http/data.txt", onc: true),
        k(cdn + "proxyscrape/free-proxy-list@main/proxies/all/data.txt", sema: true, onc: true),
        k(gh + "monosans/proxy-list/main/proxies/http.txt", onc: true),
        k(cdn + "monosans/proxy-list@main/proxies/http.txt", onc: true),
        k(gh + "monosans/proxy-list/main/proxies_anonymous/http.txt", onc: true),
        k(gh + "monosans/proxy-list/main/proxies/all.txt", sema: true, onc: true)
    ] + httpBulk

    private static let https: [ProxXKaynak] = [
        k(gh + "iplocate/free-proxy-list/main/protocols/https.txt", onc: true),
        k(cdn + "proxifly/free-proxy-list@main/proxies/protocols/https/data.txt", onc: true),
        k(gh + "proxifly/free-proxy-list/main/proxies/protocols/https/data.txt", onc: true),
        k(cdn + "proxyscrape/free-proxy-list@main/proxies/protocols/https/data.txt", onc: true),
        k(cdn + "proxyscrape/free-proxy-list@main/proxies/all/data.txt", sema: true, onc: true),
        k(gh + "monosans/proxy-list/main/proxies/all.txt", sema: true, onc: true),
        k(gh + "roosterkid/openproxylist/main/HTTPS_RAW.txt", onc: true),
        k(gh + "iplocate/free-proxy-list/main/protocols/http.txt"),
        k(cdn + "proxifly/free-proxy-list@main/proxies/protocols/http/data.txt"),
        k(gh + "monosans/proxy-list/main/proxies/http.txt"),
        // Yeni kaynaklar
        k(gh + "vakhov/fresh-proxy-list/master/https.txt"),
        k(gh + "officialputuid/KangProxy/KangProxy/https/https.txt"),
        k(gh + "MuRongPIG/Proxy-Master/main/https.txt"),
        k(gh + "Anonym0usWork1221/Free-Proxies/main/proxy_files/https_proxies.txt"),
        k(gh + "fyvri/fresh-proxy-list/archive/txt/https.txt"),
        k(gh + "gfpcom/free-proxy-list/main/list/https.txt"),
        k(gh + "r00tee/Proxy-List/main/Https.txt"),
        k(gh + "Vann-Dev/proxy-list/main/proxies/https.txt")
    ] + httpBulk
}

// MARK: - Ayrıştırma

enum ProxXAyir {
    static func gecerliIPv4(_ s: String) -> Bool {
        let p = s.split(separator: ".", omittingEmptySubsequences: false)
        guard p.count == 4 else { return false }
        for x in p {
            guard !x.isEmpty, x.count <= 3, let n = Int(x), n >= 0, n <= 255 else { return false }
        }
        return true
    }

    /// Metindeki satırlardan "host:port" listesi çıkarır (sadece IPv4, kimlik bilgisi olmayanlar).
    static func ayristir(_ metin: String, tur: ProxXTur, semaSart: Bool) -> [String] {
        var sonuc: [String] = []
        var gorulen = Set<String>()
        for parca in metin.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            var s = String(parca).trimmingCharacters(in: .whitespaces)
            if s.isEmpty || s.hasPrefix("#") { continue }
            var sema: String? = nil
            if let r = s.range(of: "://") {
                sema = String(s[s.startIndex..<r.lowerBound]).lowercased()
                s = String(s[r.upperBound...])
            }
            if semaSart && sema == nil { continue }
            if let sm = sema {
                switch tur {
                case .socks5: if sm != "socks5" { continue }
                case .http: if sm != "http" { continue }
                case .https: if sm != "https" && sm != "http" { continue }
                }
            }
            if let ilk = s.components(separatedBy: .whitespaces).first { s = ilk }
            if s.contains("@") { continue }
            while s.hasSuffix("/") { s.removeLast() }
            let p = s.split(separator: ":", omittingEmptySubsequences: false)
            guard p.count == 2 else { continue }
            let host = String(p[0])
            guard gecerliIPv4(host), let port = Int(p[1]), port > 0, port < 65536 else { continue }
            if host.hasPrefix("0.") || host.hasPrefix("127.") || host.hasPrefix("10.") || host.hasPrefix("192.168.") { continue }
            let adres = "\(host):\(port)"
            if gorulen.insert(adres).inserted { sonuc.append(adres) }
        }
        return sonuc
    }
}

// MARK: - Test

final class ProxXTek {
    private let kilit = NSLock()
    private var kullanildi = false
    func ilk() -> Bool {
        kilit.lock(); defer { kilit.unlock() }
        if kullanildi { return false }
        kullanildi = true
        return true
    }
}

final class ProxXKutu {
    var veri = Data()
}

/// Bir ölçümün neden başarısız olduğu.
enum ProxXNeden {
    case ok, zaman, baglanti, kod, govde

    var anahtar: String {
        switch self {
        case .ok: return "ok"
        case .zaman: return "zaman"
        case .baglanti: return "baglanti"
        case .kod: return "kod"
        case .govde: return "govde"
        }
    }
}

/// Test sırasında eleme nedenlerini sayar (iş parçacığı güvenli).
final class ProxXIstatistik: @unchecked Sendable {
    private let kilit = NSLock()
    private var d: [String: Int] = [:]

    func say(_ k: String) {
        kilit.lock()
        d[k, default: 0] += 1
        kilit.unlock()
    }

    private func al(_ k: String) -> Int {
        kilit.lock(); defer { kilit.unlock() }
        return d[k] ?? 0
    }

    func ozet() -> String {
        "tcp kapalı \(al("tcp")) · zaman aşımı \(al("zaman")) · bağlantı hatası \(al("baglanti")) · HTTP kodu \(al("kod")) · bozuk yanıt \(al("govde")) · senin IP'n \(al("benim")) · sızıntı \(al("sizinti"))"
    }
}

/// IP öğrenme hedefleri. Hepsi yalnızca IP metni döndürür.
enum ProxXHedef: CaseIterable {
    case ipify, iplocate, amazon, icanhazip

    var host: String {
        switch self {
        case .ipify: return "api.ipify.org"
        case .iplocate: return "api.iplocate.io"
        case .amazon: return "checkip.amazonaws.com"
        case .icanhazip: return "icanhazip.com"
        }
    }
    var yol: String {
        switch self {
        case .iplocate: return "/ip"
        default: return "/"
        }
    }
    var httpsURL: URL { URL(string: "https://\(host)\(yol)")! }
}

enum ProxXTest {
    /// Tam test (HTTPS isteği) için zaman aşımı.
    static let sureSn: TimeInterval = 7
    /// Ucuz ön eleme (sadece TCP bağlantısı) için zaman aşımı.
    static let tcpSn: TimeInterval = 3

    /// Ölçüm hedef sırası. Düz HTTP (ham GET) yönlendirme yapmayan hedeflerle denenir.
    static func hedefSirasi(_ tur: ProxXTur) -> [ProxXHedef] {
        if tur == .http { return [.ipify, .amazon, .icanhazip] }
        return [.ipify, .iplocate, .amazon, .icanhazip]
    }

    /// Tam test: önce ucuz TCP kontrolü, sonra ilk hedef (hedef kaynaklı hatada sıradaki hedef),
    /// farklı hedefle kararlılık ölçümü, HTTP için tünel (CONNECT + TLS) ve başlık sızıntısı kontrolü.
    static func dene(adres: String, tur: ProxXTur, benimIP: String?, denemeSayisi: Int = 1, ist: ProxXIstatistik? = nil) async -> ProxXSonuc? {
        let p = adres.split(separator: ":")
        guard p.count == 2, let port = Int(p[1]) else { return nil }
        let host = String(p[0])
        let sira = hedefSirasi(tur)

        var ilk: (ip: String, ms: Int, hedef: ProxXHedef)? = nil
        for _ in 0..<max(1, denemeSayisi) {
            if Task.isCancelled { return nil }
            // Ölü proxy'lerin çoğu burada ucuza elenir (pahalı HTTPS isteği yapılmaz)
            if !(await tcpAcik(host: host, port: port)) {
                ist?.say("tcp")
                continue
            }
            for h in sira {
                if Task.isCancelled { return nil }
                let r = await olc(host: host, port: port, tur: tur, hedef: h, tunel: false)
                if let ok = r.sonuc {
                    ilk = (ok.ip, ok.ms, h)
                    break
                }
                ist?.say(r.neden.anahtar)
                // Zaman aşımı veya bağlantı hatası proxy'nin sorunudur, başka hedef denemeye değmez
                if r.neden == .zaman || r.neden == .baglanti { break }
            }
            if ilk != nil { break }
        }
        guard let a = ilk else { return nil }
        if let b = benimIP, b == a.ip {   // IP'yi gizlemiyor veya proxy uygulanmadı
            ist?.say("benim")
            return nil
        }
        if Task.isCancelled { return nil }

        let h2 = sira.first(where: { $0 != a.hedef }) ?? a.hedef
        let b2 = await olc(host: host, port: port, tur: tur, hedef: h2, tunel: false).sonuc

        var tunel = true
        var anonim = "elit"   // SOCKS5/HTTPS tüneli şifreli, proxy başlık ekleyemez
        if tur == .http {
            let t = await olc(host: host, port: port, tur: .http, hedef: a.hedef, tunel: true).sonuc
            tunel = (t != nil)
            if let g = await httpHamGovde(host: host, port: port, hedefHost: "httpbin.org", yol: "/headers").govde {
                guard let sonuc = anonimlikBul(g, benimIP: benimIP) else {   // gerçek IP'yi sızdırıyor
                    ist?.say("sizinti")
                    return nil
                }
                anonim = sonuc
            } else {
                anonim = "bilinmiyor"
            }
        }

        var ms = a.ms
        var kar = 30   // ikinci ölçüm başarısız
        if let b = b2 {
            if let bi = benimIP, bi == b.ip {
                ist?.say("sizinti")
                return nil
            }
            ms = (a.ms + b.ms) / 2
            kar = max(10, 100 - abs(a.ms - b.ms) / 15)
            if b.ip != a.ip { kar = min(kar, 55) }   // çıkış IP'si değişiyor (döner proxy)
        }
        return ProxXSonuc(adres: adres, gecikmeMs: ms, cikisIP: a.ip, ulke: nil,
                          anonimlik: anonim, kararlilik: kar, tunel: tunel)
    }

    /// Ucuz ön eleme: proxy'nin portuna TCP bağlantısı kurulabiliyor mu?
    /// .waiting yalnızca POSIX hatasında (reddedildi, ulaşılamıyor) ölü sayılır, diğer durumlarda süre dolana kadar beklenir.
    static func tcpAcik(host: String, port: Int) async -> Bool {
        if Task.isCancelled { return false }
        guard port > 0, port < 65536, let p = NWEndpoint.Port(rawValue: UInt16(port)) else { return false }
        let baglanti = NWConnection(host: NWEndpoint.Host(host), port: p, using: .tcp)
        let kuyruk = DispatchQueue(label: "proxx.tcp")
        let tek = ProxXTek()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (devam: CheckedContinuation<Bool, Never>) in
                let bitir: (Bool) -> Void = { ok in
                    if tek.ilk() {
                        baglanti.cancel()
                        devam.resume(returning: ok)
                    }
                }
                baglanti.stateUpdateHandler = { durum in
                    switch durum {
                    case .ready:
                        bitir(true)
                    case .waiting(let hata):
                        if case .posix(_) = hata { bitir(false) }
                    case .failed, .cancelled:
                        bitir(false)
                    default:
                        break
                    }
                }
                baglanti.start(queue: kuyruk)
                kuyruk.asyncAfter(deadline: .now() + tcpSn) { bitir(false) }
            }
        } onCancel: {
            baglanti.cancel()
        }
    }

    /// Tek ölçüm: (çıkış IP, ms) ya da başarısızlık nedeni. tunel true ise HTTP proxy'de bile HTTPS CONNECT tüneli denenir.
    static func olc(host: String, port: Int, tur: ProxXTur, hedef: ProxXHedef, tunel: Bool) async -> (sonuc: (ip: String, ms: Int)?, neden: ProxXNeden) {
        let bas = Date()
        let ip: String?
        var neden: ProxXNeden = .ok
        if tur == .http && !tunel {
            let g = await httpHamGovde(host: host, port: port, hedefHost: hedef.host, yol: hedef.yol)
            neden = g.neden
            ip = g.govde.flatMap { ipBul($0) }
            if ip == nil && g.govde != nil { neden = .govde }
        } else {
            let r = await urlSessionIle(host: host, port: port, tur: (tur == .socks5 ? .socks5 : .https), hedef: hedef)
            ip = r.ip
            neden = r.neden
        }
        guard let cikis = ip else { return (nil, neden == .ok ? .govde : neden) }
        return ((cikis, Int(Date().timeIntervalSince(bas) * 1000)), .ok)
    }

    // SOCKS5 ve HTTPS (CONNECT tüneli): gerçek HTTPS isteği proxy üzerinden gider, sertifika doğrulanır
    static func urlSessionIle(host: String, port: Int, tur: ProxXTur, hedef: ProxXHedef) async -> (ip: String?, neden: ProxXNeden) {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = sureSn
        cfg.timeoutIntervalForResource = sureSn + 2
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        cfg.waitsForConnectivity = false
        cfg.urlCache = nil
        cfg.httpMaximumConnectionsPerHost = 1
        if tur == .socks5 {
            cfg.connectionProxyDictionary = [
                "SOCKSEnable": 1,
                "SOCKSProxy": host,
                "SOCKSPort": port
            ]
        } else {
            cfg.connectionProxyDictionary = [
                "HTTPEnable": 1,
                "HTTPProxy": host,
                "HTTPPort": port,
                "HTTPSEnable": 1,
                "HTTPSProxy": host,
                "HTTPSPort": port
            ]
        }
        let oturum = URLSession(configuration: cfg)
        defer { oturum.invalidateAndCancel() }
        var istek = URLRequest(url: hedef.httpsURL)
        istek.setValue("curl/8.4.0", forHTTPHeaderField: "User-Agent")
        do {
            let (veri, yanit) = try await oturum.data(for: istek)
            guard let h = yanit as? HTTPURLResponse else { return (nil, .baglanti) }
            if h.statusCode != 200 { return (nil, .kod) }
            guard let ip = ipBul(String(decoding: veri.prefix(400), as: UTF8.self)) else { return (nil, .govde) }
            return (ip, .ok)
        } catch let e as URLError {
            return (nil, e.code == .timedOut ? .zaman : .baglanti)
        } catch {
            return (nil, .baglanti)
        }
    }

    // HTTP proxy: ham TCP ile düz HTTP isteği (ATS'e takılmaz). Gövdeyi ve başarısızlık nedenini döndürür.
    // Görev iptal edilince bağlantı hemen kapanır.
    static func httpHamGovde(host: String, port: Int, hedefHost: String, yol: String) async -> (govde: String?, neden: ProxXNeden) {
        if Task.isCancelled { return (nil, .baglanti) }
        guard port > 0, port < 65536, let p = NWEndpoint.Port(rawValue: UInt16(port)) else { return (nil, .baglanti) }
        let baglanti = NWConnection(host: NWEndpoint.Host(host), port: p, using: .tcp)
        let kuyruk = DispatchQueue(label: "proxx.ham")
        let tek = ProxXTek()
        let kutu = ProxXKutu()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (devam: CheckedContinuation<(govde: String?, neden: ProxXNeden), Never>) in
                let bitir: (String?, ProxXNeden) -> Void = { sonuc, neden in
                    if tek.ilk() {
                        baglanti.cancel()
                        devam.resume(returning: (sonuc, neden))
                    }
                }
                func oku() {
                    baglanti.receive(minimumIncompleteLength: 1, maximumLength: 4096) { veri, _, kapali, hata in
                        if let v = veri { kutu.veri.append(v) }
                        let son = kapali || hata != nil
                        let r = ProxXTest.degerlendir(kutu.veri, kapali: son)
                        if r.bitti {
                            if let g = r.govde {
                                bitir(g, .ok)
                            } else {
                                bitir(nil, kutu.veri.isEmpty ? .baglanti : .kod)
                            }
                            return
                        }
                        if kutu.veri.count > 8192 { bitir(nil, .govde); return }
                        if son { bitir(nil, .baglanti); return }
                        oku()
                    }
                }
                baglanti.stateUpdateHandler = { durum in
                    switch durum {
                    case .ready:
                        let istek = "GET http://\(hedefHost)\(yol) HTTP/1.0\r\nHost: \(hedefHost)\r\nUser-Agent: curl/8.4.0\r\nAccept: */*\r\nConnection: close\r\n\r\n"
                        baglanti.send(content: istek.data(using: .utf8), completion: .contentProcessed { hata in
                            if hata != nil { bitir(nil, .baglanti); return }
                            oku()
                        })
                    case .waiting(let hata):
                        if case .posix(_) = hata { bitir(nil, .baglanti) }
                    case .failed, .cancelled:
                        bitir(nil, .baglanti)
                    default:
                        break
                    }
                }
                baglanti.start(queue: kuyruk)
                kuyruk.asyncAfter(deadline: .now() + sureSn) { bitir(nil, .zaman) }
            }
        } onCancel: {
            baglanti.cancel()
        }
    }

    static func degerlendir(_ d: Data, kapali: Bool) -> (bitti: Bool, govde: String?) {
        let s = String(decoding: d, as: UTF8.self)
        guard let r = s.range(of: "\r\n\r\n") else { return (kapali, nil) }
        let baslik = String(s[s.startIndex..<r.lowerBound])
        let govde = String(s[r.upperBound...])
        let ilkSatir = baslik.components(separatedBy: "\r\n").first ?? ""
        if !ilkSatir.contains(" 200") { return (true, nil) }
        if kapali { return (true, govde) }
        for satir in baslik.lowercased().components(separatedBy: "\r\n") where satir.hasPrefix("content-length:") {
            let sayi = satir.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
            if let n = Int(sayi), govde.utf8.count >= n { return (true, govde) }
        }
        return (false, nil)
    }

    /// nil dönerse proxy gerçek IP'yi sızdırıyor demektir (elenir).
    static func anonimlikBul(_ govde: String, benimIP: String?) -> String? {
        let k = govde.lowercased()
        if let b = benimIP, !b.isEmpty, k.contains(b.lowercased()) { return nil }
        let izler = ["x-forwarded-for", "via", "forwarded", "x-real-ip", "client-ip", "x-proxy-id"]
        for iz in izler where k.contains("\"" + iz + "\"") { return "anonim" }
        return "elit"
    }

    static func ipBul(_ metin: String) -> String? {
        let k = metin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard k.count >= 3, k.count <= 300 else { return nil }
        if let r = k.range(of: #"(?<![\d.])(\d{1,3}\.){3}\d{1,3}(?![\d.])"#, options: .regularExpression) {
            let ip = String(k[r])
            if ProxXAyir.gecerliIPv4(ip) { return ip }
        }
        if k.contains(":"), k.range(of: #"^[0-9a-fA-F:]{3,45}$"#, options: .regularExpression) != nil {
            return k
        }
        return nil
    }
}

// MARK: - Kaynak başarı kaydı

final class ProxXKaynakDeposu {
    struct Kayit: Codable {
        var denenen = 0
        var canli = 0
        var basarisizSeri = 0
    }
    private struct Dosya: Codable {
        var calistirma: Int
        var kayitlar: [String: Kayit]
    }

    private var kayitlar: [String: Kayit] = [:]
    private var calistirma = 0
    private let dosya: URL

    init(tur: ProxXTur) {
        let kok = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        // v2: eski (hatalı test yüzünden bozulmuş) kaynak geçmişi devre dışı
        dosya = kok.appendingPathComponent("ProxX_kaynak2_\(tur.rawValue).json")
        if let d = try? Data(contentsOf: dosya), let x = try? JSONDecoder().decode(Dosya.self, from: d) {
            kayitlar = x.kayitlar
            calistirma = x.calistirma
        }
    }

    func calistirmaArtir() { calistirma += 1 }

    /// Üst üste 4+ kez yanıt vermeyen kaynak atlanır; her 5. çalıştırmada yeniden denenir.
    func atla(_ u: String) -> Bool {
        (kayitlar[u]?.basarisizSeri ?? 0) >= 4 && calistirma % 5 != 0
    }

    func cekimSonucu(url u: String, ok: Bool) {
        var k = kayitlar[u] ?? Kayit()
        k.basarisizSeri = ok ? 0 : k.basarisizSeri + 1
        kayitlar[u] = k
    }

    func testSonucu(url u: String, denenen: Int, canli: Int) {
        var k = kayitlar[u] ?? Kayit()
        k.denenen += denenen
        k.canli += canli
        if k.denenen > 3000 { k.denenen /= 2; k.canli /= 2 }
        kayitlar[u] = k
    }

    func skor(url u: String) -> Double? {
        guard let k = kayitlar[u], k.denenen >= 30 else { return nil }
        return Double(k.canli) / Double(k.denenen)
    }

    /// Aday sıralaması için 0...1 kalite (veri yoksa orta değer).
    func kalite(url u: String) -> Double {
        guard let s = skor(url: u) else { return 0.5 }
        return min(1, s * 10)
    }

    func kotu(url u: String) -> Bool {
        guard let k = kayitlar[u], k.denenen >= 60 else { return false }
        return Double(k.canli) / Double(k.denenen) < 0.005
    }

    func kaydet() {
        let x = Dosya(calistirma: calistirma, kayitlar: kayitlar)
        guard let d = try? JSONEncoder().encode(x) else { return }
        try? d.write(to: dosya, options: .atomic)
    }
}

// MARK: - Proxy test geçmişi (son görülme, kaç kez canlı)

final class ProxXGecmisDeposu {
    private var kayitlar: [String: ProxXGecmisKaydi] = [:]
    private let dosya: URL

    init(tur: ProxXTur) {
        let kok = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        dosya = kok.appendingPathComponent("ProxX_gecmis_\(tur.rawValue).json")
        if let d = try? Data(contentsOf: dosya),
           let x = try? JSONDecoder().decode([String: ProxXGecmisKaydi].self, from: d) {
            kayitlar = x
        }
    }

    func kayit(_ adres: String) -> ProxXGecmisKaydi? { kayitlar[adres] }

    /// Canlı çıkanlar her zaman kaydedilir; ölü çıkanlar yalnızca zaten geçmişte olanlar için sayılır.
    func isle(canli: [String], olu: [String]) {
        let simdi = Date()
        for a in canli {
            var k = kayitlar[a] ?? ProxXGecmisKaydi(adres: a, ilk: simdi, son: simdi, canli: 0, deneme: 0)
            k.canli += 1
            k.deneme += 1
            k.son = simdi
            kayitlar[a] = k
        }
        for a in olu {
            if var k = kayitlar[a] {
                k.deneme += 1
                kayitlar[a] = k
            }
        }
        temizle()
        kaydet()
    }

    /// Son `saat` içinde canlı görülenler (yeni testte öncelikli denenir).
    func taze(saat: Int) -> [ProxXGecmisKaydi] {
        let sinir = Date().addingTimeInterval(-Double(saat) * 3600)
        let l = kayitlar.values.filter { $0.son >= sinir && $0.canli > 0 }.sorted { $0.son > $1.son }
        return Array(l.prefix(300))
    }

    private func temizle() {
        let sinir = Date().addingTimeInterval(-7 * 86400)
        kayitlar = kayitlar.filter { $0.value.son >= sinir }
        if kayitlar.count > 3000 {
            let tut = kayitlar.values.sorted { $0.son > $1.son }.prefix(3000)
            var yeni: [String: ProxXGecmisKaydi] = [:]
            for k in tut { yeni[k.adres] = k }
            kayitlar = yeni
        }
    }

    func kaydet() {
        guard let d = try? JSONEncoder().encode(kayitlar) else { return }
        try? d.write(to: dosya, options: .atomic)
    }
}

// MARK: - Ülke bilgisi (anahtarsız ücretsiz servisler, IP başına önbellek)

final class ProxXUlke {
    static let paylasilan = ProxXUlke()

    private let kilit = NSLock()
    private var onbellek: [String: String] = [:]
    private var yasakBitis = Date.distantPast
    private let oturum: URLSession
    private let dosya: URL

    private init() {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 6
        c.timeoutIntervalForResource = 8
        c.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        oturum = URLSession(configuration: c)
        let kok = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        dosya = kok.appendingPathComponent("ProxX_ulke.json")
        if let d = try? Data(contentsOf: dosya),
           let m = try? JSONDecoder().decode([String: String].self, from: d) {
            onbellek = m
        }
    }

    func onbellekten(_ ip: String) -> String? {
        kilit.lock(); defer { kilit.unlock() }
        return onbellek[ip]
    }

    private func yaz(_ ip: String, _ kod: String) {
        kilit.lock(); defer { kilit.unlock() }
        onbellek[ip] = kod
    }

    private func yasakMi() -> Bool {
        kilit.lock(); defer { kilit.unlock() }
        return Date() < yasakBitis
    }

    private func yasakKoy() {
        kilit.lock(); defer { kilit.unlock() }
        yasakBitis = Date().addingTimeInterval(600)
    }

    func diskeYaz() {
        kilit.lock()
        var kopya = onbellek
        kilit.unlock()
        if kopya.count > 5000 {
            kopya = Dictionary(uniqueKeysWithValues: Array(kopya.prefix(5000)))
        }
        guard let d = try? JSONEncoder().encode(kopya) else { return }
        try? d.write(to: dosya, options: .atomic)
    }

    func bul(_ ip: String) async -> String? {
        guard ProxXAyir.gecerliIPv4(ip) else { return nil }
        if let c = onbellekten(ip) { return c }
        if yasakMi() { return nil }
        let r1 = await ipwho(ip)
        var kod = r1.kod
        var sinir = r1.sinir
        if kod == nil && !Task.isCancelled {
            let r2 = await ipapi(ip)
            kod = r2.kod
            sinir = sinir || r2.sinir
        }
        if let k = kod {
            yaz(ip, k)
            return k
        }
        if sinir { yasakKoy() }
        return nil
    }

    private func ipwho(_ ip: String) async -> (kod: String?, sinir: Bool) {
        guard let u = URL(string: "https://ipwho.is/\(ip)?fields=success,country_code") else { return (nil, false) }
        do {
            let (v, y) = try await oturum.data(from: u)
            if let h = y as? HTTPURLResponse {
                if h.statusCode == 429 { return (nil, true) }
                if h.statusCode != 200 { return (nil, false) }
            }
            if let j = try JSONSerialization.jsonObject(with: v) as? [String: Any],
               (j["success"] as? Bool) == true,
               let c = j["country_code"] as? String, c.count == 2 {
                return (c.uppercased(), false)
            }
        } catch {}
        return (nil, false)
    }

    private func ipapi(_ ip: String) async -> (kod: String?, sinir: Bool) {
        guard let u = URL(string: "https://ipapi.co/\(ip)/country/") else { return (nil, false) }
        do {
            let (v, y) = try await oturum.data(from: u)
            if let h = y as? HTTPURLResponse {
                if h.statusCode == 429 { return (nil, true) }
                if h.statusCode != 200 { return (nil, false) }
            }
            let m = String(decoding: v.prefix(10), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if m.count == 2, m.range(of: "^[A-Za-z]{2}$", options: .regularExpression) != nil {
                return (m.uppercased(), false)
            }
        } catch {}
        return (nil, false)
    }

    /// "TR" -> bayrak emojisi
    static func bayrak(_ kod: String) -> String {
        guard kod.count == 2 else { return "" }
        var s = ""
        for u in kod.uppercased().unicodeScalars {
            guard u.value >= 65, u.value <= 90, let x = UnicodeScalar(127397 + u.value) else { return "" }
            s.unicodeScalars.append(x)
        }
        return s
    }
}

// MARK: - Sekme motoru (her tür için bir tane)

final class ProxXSekme: ObservableObject, Identifiable {
    let tur: ProxXTur
    var id: String { tur.rawValue }

    @Published var sonuclar: [ProxXSonuc] = []
    @Published var calisiyor = false
    @Published var durumMesaji = "Hazır"
    @Published var ilerleme: Double = 0
    @Published var denenen = 0
    @Published var adayToplam = 0
    @Published var kaynakOk = 0
    @Published var kaynakToplam = 0
    @Published var sonGuncelleme: Date? = nil
    @Published var kaynakRaporu: [ProxXKaynakRapor] = []
    @Published var otomatikDk: Int = 0   // 0 = kapalı

    private var gorev: Task<Void, Never>? = nil
    private var ulkeGorevi: Task<Void, Never>? = nil
    private let oturum: URLSession
    private let dosya: URL
    private let kaynakDeposu: ProxXKaynakDeposu
    private let gecmisDeposu: ProxXGecmisDeposu
    private var calismaKaynaklari: [ProxXKaynak] = []
    private var calismaRapor: [ProxXKaynakRapor] = []
    private var arkaPlanId: UIBackgroundTaskIdentifier = .invalid
    private var arkaPlanDurduruldu = false
    private var zamanlayici: Timer? = nil
    private var gozlemciler: [NSObjectProtocol] = []
    private var benimIPOnbellek: (ip: String, tarih: Date)? = nil

    /// Kaynak listesi çekimi için aynı anda en fazla bu kadar bağlantı açılır.
    private static let kaynakEsZamanli = 12
    /// Testten önce sıralanıp test edilecek en fazla aday sayısı.
    private static let adayUstSiniri = 20000
    /// Aynı anda test edilen aday sayısı (iPhone soket sınırının altında kalsın).
    private static let testEsZamanli = 100

    private struct Kayit: Codable {
        let tarih: Date
        let sonuclar: [ProxXSonuc]
    }

    private struct CekimSonucu {
        var harita: [String: [Int]] = [:]
        var oncelikli = Set<String>()
        var ok = 0
        var toplam = 0
    }

    init(_ tur: ProxXTur) {
        self.tur = tur
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 25
        c.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        self.oturum = URLSession(configuration: c)
        let kok = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.dosya = kok.appendingPathComponent("ProxX_\(tur.rawValue).json")
        self.kaynakDeposu = ProxXKaynakDeposu(tur: tur)
        self.gecmisDeposu = ProxXGecmisDeposu(tur: tur)
        yukle()

        let nc = NotificationCenter.default
        gozlemciler.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.arkaPlanaGecti()
        })
        gozlemciler.append(nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.arkaPlaniBitir()
        })

        otomatikDk = UserDefaults.standard.integer(forKey: "proxx_oto_" + tur.rawValue)
        zamanlayiciKur()
    }

    deinit {
        for g in gozlemciler { NotificationCenter.default.removeObserver(g) }
        zamanlayici?.invalidate()
        arkaPlaniBitir()
    }

    // MARK: Dış komutlar

    /// Kaynaklardan baştan çek, test et, en hızlı `hedef` kadarını göster.
    /// hedef <= 0: "liste bitene kadar" (aday üst sınırına kadar hepsini dene, canlı olanların hepsini göster).
    @MainActor func cekVeTest(hedef: Int) {
        guard !calisiyor else { return }
        gorev = Task { await self.akisCek(hedef: hedef) }
    }

    /// Eski listeyi ve kaydı sil, kaynaklardan sıfırdan çek.
    @MainActor func yenile(hedef: Int) {
        guard !calisiyor else { return }
        sonuclar = []
        sonGuncelleme = nil
        try? FileManager.default.removeItem(at: dosya)
        gorev = Task { await self.akisCek(hedef: hedef) }
    }

    /// Ekrandaki listeyi aynen tekrar dener (çift denemeyle), ölenleri eler.
    @MainActor func yenidenTest() {
        guard !calisiyor, !sonuclar.isEmpty else { return }
        let adaylar = sonuclar.map { $0.adres }
        gorev = Task { await self.akisListe(adaylar: adaylar, onek: "Yeniden test") }
    }

    /// Kullanıcının kendi listesi (dosya içeriği veya yapıştırılan metin).
    @MainActor func listeyiTestEt(metin: String) {
        guard !calisiyor else { return }
        let adaylar = ProxXAyir.ayristir(metin, tur: tur, semaSart: false)
        if adaylar.isEmpty {
            durumMesaji = "Listede geçerli \(tur.rawValue) satırı bulunamadı (satır biçimi: ip:port)."
            return
        }
        gorev = Task { await self.akisListe(adaylar: adaylar, onek: "Listendeki \(adaylar.count) proxy") }
    }

    /// Çalışan testi ve ülke aramasını hemen durdurur (bekleyen bağlantılar kapanır).
    @MainActor func durdur() {
        gorev?.cancel()
        ulkeGorevi?.cancel()
    }

    /// Tek bir proxy'yi yeniden test eder (çift deneme). Canlıysa listedeki satırı günceller.
    @MainActor func tekTest(adres: String) async -> ProxXSonuc? {
        let benimIP = await benimIPBul()
        let s = await ProxXTest.dene(adres: adres, tur: tur, benimIP: benimIP, denemeSayisi: 2)
        gecmisDeposu.isle(canli: s != nil ? [adres] : [], olu: s == nil ? [adres] : [])
        if var yeni = s {
            yeni.ulke = ProxXUlke.paylasilan.onbellekten(yeni.cikisIP)
            if let i = sonuclar.firstIndex(where: { $0.adres == adres }) {
                if yeni.ulke == nil { yeni.ulke = sonuclar[i].ulke }
                sonuclar[i] = yeni
            }
            kaydet()
            ulkeleriDoldur()
        }
        return s
    }

    func gecmis(_ adres: String) -> ProxXGecmisKaydi? { gecmisDeposu.kayit(adres) }

    /// Otomatik yenileme: dakika (0 = kapalı). Yalnızca uygulama açıkken çalışır.
    @MainActor func otomatikAyarla(dk: Int) {
        otomatikDk = max(0, dk)
        UserDefaults.standard.set(otomatikDk, forKey: "proxx_oto_" + tur.rawValue)
        zamanlayiciKur()
    }

    /// Her satır host:port. onekli true ise tur:// öneki eklenir.
    func kopyaMetni(onekli: Bool = false) -> String {
        let onek = tur == .socks5 ? "socks5://" : (tur == .https ? "https://" : "http://")
        return sonuclar.map { onekli ? onek + $0.adres : $0.adres }.joined(separator: "\n")
    }

    /// Paylaşma menüsünden "Dosyalara Kaydet" için geçici .txt dosyası.
    func disaAktarDosyasi() -> URL? {
        guard !sonuclar.isEmpty else { return nil }
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmm"
        let ad = "proxx-\(tur.rawValue.lowercased())-\(f.string(from: Date())).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(ad)
        do {
            try kopyaMetni().write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    // MARK: Zamanlayıcı ve arka plan

    private func zamanlayiciKur() {
        zamanlayici?.invalidate()
        zamanlayici = nil
        guard otomatikDk > 0 else { return }
        let t = Timer(timeInterval: Double(otomatikDk) * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.otomatikTetik() }
        }
        RunLoop.main.add(t, forMode: .common)
        zamanlayici = t
    }

    @MainActor private func otomatikTetik() {
        guard !calisiyor, UIApplication.shared.applicationState == .active else { return }
        let hedef = (UserDefaults.standard.object(forKey: "proxx_hedef") as? Int) ?? 40
        if sonuclar.count < max(hedef / 2, 1) {
            cekVeTest(hedef: hedef)
        } else {
            yenidenTest()
        }
    }

    /// Uygulama arka plana giderse iOS'tan kısa ek süre ister; süre bitince testi düzgünce durdurur.
    private func arkaPlanaGecti() {
        guard calisiyor, arkaPlanId == .invalid else { return }
        arkaPlanId = UIApplication.shared.beginBackgroundTask(withName: "proxx-test") { [weak self] in
            guard let self = self else { return }
            self.arkaPlanDurduruldu = true
            self.gorev?.cancel()
            self.arkaPlaniBitir()
        }
    }

    private func arkaPlaniBitir() {
        if arkaPlanId != .invalid {
            let id = arkaPlanId
            arkaPlanId = .invalid
            UIApplication.shared.endBackgroundTask(id)
        }
    }

    // MARK: Akışlar

    @MainActor private func akisCek(hedef: Int) async {
        calisiyor = true
        sonuclar = []
        ilerleme = 0
        denenen = 0
        adayToplam = 0
        durumMesaji = "Kaynaklar çekiliyor…"
        let r = await kaynaklariCek()
        kaynakOk = r.ok
        kaynakToplam = r.toplam
        if Task.isCancelled {
            durumMesaji = arkaPlanDurduruldu ? "Arka plana geçildi, durduruldu." : "Durduruldu."
            calisiyor = false
            arkaPlaniBitir()
            return
        }

        var puanli: [(String, Double)] = []
        puanli.reserveCapacity(r.harita.count)
        for (adres, idxler) in r.harita {
            var p = 0.0
            for i in idxler { p = max(p, kaynakDeposu.kalite(url: calismaKaynaklari[i].url)) }
            if r.oncelikli.contains(adres) { p += 0.25 }
            if let g = gecmisDeposu.kayit(adres), g.canli > 0 { p += 0.2 + 0.6 * g.oran }
            // Birden çok kaynakta görünen aday daha taze/güvenilir sayılır
            p += min(0.15, 0.03 * Double(idxler.count - 1))
            p += Double.random(in: 0...0.08)
            puanli.append((adres, p))
        }
        // Listelerde olmasa bile son 12 saatte canlı görülenleri de öne al
        for g in gecmisDeposu.taze(saat: 12) where r.harita[g.adres] == nil {
            puanli.append((g.adres, 0.9 + Double.random(in: 0...0.08)))
        }
        puanli.sort { $0.1 > $1.1 }
        let adaylar = puanli.prefix(ProxXSekme.adayUstSiniri).map { $0.0 }

        if adaylar.isEmpty {
            durumMesaji = "Hiç proxy alınamadı (\(r.ok)/\(r.toplam) kaynak yanıt verdi). İnterneti kontrol et."
            calisiyor = false
            arkaPlaniBitir()
            return
        }
        await testEt(adaylar: adaylar, harita: r.harita, hedef: hedef, hepsi: false, onek: "")
    }

    @MainActor private func akisListe(adaylar: [String], onek: String) async {
        calisiyor = true
        sonuclar = []
        ilerleme = 0
        denenen = 0
        await testEt(adaylar: adaylar, harita: [:], hedef: Int.max, hepsi: true, onek: onek)
    }

    @MainActor private func testEt(adaylar: [String], harita: [String: [Int]], hedef: Int, hepsi: Bool, onek: String) async {
        let tur = self.tur
        adayToplam = adaylar.count
        denenen = 0
        durumMesaji = "Test ediliyor…"
        arkaPlanDurduruldu = false
        let benimIP = await benimIPBul()
        let ist = ProxXIstatistik()
        var bulunan: [ProxXSonuc] = []
        var oluler: [String] = []
        var kaynakDenenen: [Int: Int] = [:]
        var kaynakCanli: [Int: Int] = [:]
        let baslangic = Date()
        let sinirsiz = hepsi || hedef <= 0
        let esZamanli = ProxXSekme.testEsZamanli
        let deneme = hepsi ? 2 : 1
        let zamanSiniri: TimeInterval = hepsi ? 900 : (sinirsiz ? 1500 : 180)
        let durmaAdedi = sinirsiz ? Int.max : max(hedef * 2, hedef + 10)
        var iptalEdildi = false
        var zamanDoldu = false
        var say = 0
        var sonUI = Date.distantPast
        var degisti = false

        await withTaskGroup(of: (String, ProxXSonuc?).self) { g in
            var i = 0
            var aktif = 0
            while i < adaylar.count && aktif < esZamanli {
                let a = adaylar[i]
                g.addTask { (a, await ProxXTest.dene(adres: a, tur: tur, benimIP: benimIP, denemeSayisi: deneme, ist: ist)) }
                i += 1
                aktif += 1
            }
            while let (adres, s) = await g.next() {
                aktif -= 1
                say += 1
                if let idxler = harita[adres] {
                    for k in idxler {
                        kaynakDenenen[k, default: 0] += 1
                        if s != nil { kaynakCanli[k, default: 0] += 1 }
                    }
                }
                if let sonuc = s {
                    bulunan.append(sonuc)
                    degisti = true
                } else {
                    oluler.append(adres)
                }

                // Arayüzü saniyede ~3 kez güncelle (binlerce sonuçta takılmasın)
                let simdi = Date()
                if simdi.timeIntervalSince(sonUI) > 0.3 {
                    sonUI = simdi
                    denenen = say
                    ilerleme = Double(say) / Double(max(adaylar.count, 1))
                    if degisti {
                        degisti = false
                        let s2 = bulunan.sorted { $0.gecikmeMs < $1.gecikmeMs }
                        sonuclar = sinirsiz ? s2 : Array(s2.prefix(hedef))
                    }
                    durumMesaji = "Test ediliyor… \(bulunan.count) çalışan bulundu (\(say)/\(adaylar.count))\nElenme: " + ist.ozet()
                }

                if Task.isCancelled {
                    iptalEdildi = true
                    g.cancelAll()
                    break
                }
                if bulunan.count >= durmaAdedi {
                    g.cancelAll()
                    break
                }
                if simdi.timeIntervalSince(baslangic) > zamanSiniri {
                    zamanDoldu = true
                    g.cancelAll()
                    break
                }
                if i < adaylar.count {
                    let a = adaylar[i]
                    g.addTask { (a, await ProxXTest.dene(adres: a, tur: tur, benimIP: benimIP, denemeSayisi: deneme, ist: ist)) }
                    i += 1
                    aktif += 1
                }
            }
        }

        denenen = say
        let sirali = bulunan.sorted { $0.gecikmeMs < $1.gecikmeMs }
        var goster = sinirsiz ? sirali : Array(sirali.prefix(hedef))
        for i in goster.indices where goster[i].ulke == nil {
            goster[i].ulke = ProxXUlke.paylasilan.onbellekten(goster[i].cikisIP)
        }
        sonuclar = goster
        ilerleme = 1

        // Geçmiş ve kaynak istatistikleri
        gecmisDeposu.isle(canli: bulunan.map { $0.adres }, olu: oluler)
        if !harita.isEmpty {
            for (i, k) in calismaKaynaklari.enumerated() {
                if let d = kaynakDenenen[i], d > 0 {
                    kaynakDeposu.testSonucu(url: k.url, denenen: d, canli: kaynakCanli[i] ?? 0)
                }
            }
            kaynakDeposu.kaydet()
            var yeni = calismaRapor
            for i in yeni.indices {
                yeni[i].denenen = kaynakDenenen[i] ?? 0
                yeni[i].canli = kaynakCanli[i] ?? 0
                yeni[i].skor = kaynakDeposu.skor(url: yeni[i].id)
                yeni[i].kotu = kaynakDeposu.kotu(url: yeni[i].id)
            }
            yeni.sort {
                if $0.kotu != $1.kotu { return !$0.kotu }
                if $0.canli != $1.canli { return $0.canli > $1.canli }
                return $0.aday > $1.aday
            }
            kaynakRaporu = yeni
        }

        let ipNotu = benimIP == nil ? " Kendi IP'n alınamadığı için şeffaf proxy elemesi yapılamadı." : ""
        if arkaPlanDurduruldu {
            durumMesaji = "Arka plana geçildiği için durduruldu. \(sirali.count) çalışan bulundu."
        } else if iptalEdildi {
            durumMesaji = "Durduruldu. \(sirali.count) çalışan bulundu."
        } else if hepsi {
            durumMesaji = "\(onek): \(sirali.count) tanesi canlı.\(ipNotu)"
        } else if sinirsiz {
            if zamanDoldu {
                durumMesaji = "Süre doldu: \(sirali.count) canlı bulundu (\(denenen)/\(adaylar.count) denendi).\(ipNotu)"
            } else {
                durumMesaji = "Liste bitti: \(sirali.count) canlı bulundu (\(denenen)/\(adaylar.count) denendi).\(ipNotu)"
            }
        } else if sirali.count >= hedef {
            durumMesaji = "En hızlı \(hedef) proxy listelendi (toplam \(sirali.count) canlı bulundu, \(denenen) denendi).\(ipNotu)"
        } else {
            durumMesaji = "\(hedef) istedin, \(sirali.count) bulundu (\(denenen)/\(adaylar.count) denendi). Ücretsiz listeler bu kadarını verdi.\(ipNotu)"
        }
        durumMesaji += "\nElenme: " + ist.ozet()
        sonGuncelleme = Date()
        kaydet()
        calisiyor = false
        arkaPlaniBitir()
        ulkeleriDoldur()
    }

    // MARK: Ülke doldurma

    @MainActor private func ulkeleriDoldur() {
        ulkeGorevi?.cancel()
        var ipler: [String] = []
        for s in sonuclar where s.ulke == nil && !ipler.contains(s.cikisIP) {
            ipler.append(s.cikisIP)
            if ipler.count >= 80 { break }
        }
        guard !ipler.isEmpty else { return }
        ulkeGorevi = Task { @MainActor [weak self] in
            guard let self = self else { return }
            await withTaskGroup(of: (String, String?).self) { g in
                var i = 0
                var aktif = 0
                while i < ipler.count && aktif < 3 {
                    let ip = ipler[i]
                    g.addTask { (ip, await ProxXUlke.paylasilan.bul(ip)) }
                    i += 1
                    aktif += 1
                }
                while let (ip, kod) = await g.next() {
                    aktif -= 1
                    if let kod = kod { self.ulkeUygula(ip: ip, kod: kod) }
                    if Task.isCancelled {
                        g.cancelAll()
                        break
                    }
                    if i < ipler.count {
                        let sonraki = ipler[i]
                        g.addTask { (sonraki, await ProxXUlke.paylasilan.bul(sonraki)) }
                        i += 1
                        aktif += 1
                    }
                }
            }
            ProxXUlke.paylasilan.diskeYaz()
            self.kaydet()
        }
    }

    @MainActor private func ulkeUygula(ip: String, kod: String) {
        for i in sonuclar.indices where sonuclar[i].cikisIP == ip {
            sonuclar[i].ulke = kod
        }
    }

    // MARK: Ağ yardımcıları

    /// Tek kaynağı indirir ve ayrıştırır. Başarısızsa liste nil döner.
    private static func kaynakIndir(indeks: Int, kaynak: ProxXKaynak, tur: ProxXTur, oturum: URLSession) async -> (Int, [String]?) {
        guard let u = URL(string: kaynak.url) else { return (indeks, nil) }
        do {
            let (v, y) = try await oturum.data(from: u)
            guard let h = y as? HTTPURLResponse, h.statusCode == 200 else { return (indeks, nil) }
            let m = String(decoding: v, as: UTF8.self)
            return (indeks, ProxXAyir.ayristir(m, tur: tur, semaSart: kaynak.semaSart))
        } catch {
            return (indeks, nil)
        }
    }

    @MainActor private func kaynaklariCek() async -> CekimSonucu {
        let kaynaklar = ProxXKaynaklar.liste(tur)
        calismaKaynaklari = kaynaklar
        kaynakDeposu.calistirmaArtir()
        let atla: [Bool] = kaynaklar.map { kaynakDeposu.atla($0.url) }
        var rapor: [ProxXKaynakRapor] = kaynaklar.map {
            ProxXKaynakRapor(id: $0.url, ad: ProxXKaynaklar.kisaAd($0.url), durum: "bekliyor",
                             aday: 0, denenen: 0, canli: 0,
                             skor: kaynakDeposu.skor(url: $0.url), kotu: kaynakDeposu.kotu(url: $0.url))
        }
        let tur = self.tur
        let oturum = self.oturum
        let sira: [Int] = kaynaklar.indices.filter { !atla[$0] }
        let es = ProxXSekme.kaynakEsZamanli
        var sonuc = CekimSonucu()

        await withTaskGroup(of: (Int, [String]?).self) { g in
            var n = 0
            while n < sira.count && n < es {
                let i = sira[n]
                let k = kaynaklar[i]
                g.addTask { await ProxXSekme.kaynakIndir(indeks: i, kaynak: k, tur: tur, oturum: oturum) }
                n += 1
            }
            while let (i, liste) = await g.next() {
                // Sıradaki kaynağı hemen başlat (aynı anda en fazla `es` bağlantı)
                if n < sira.count {
                    let j = sira[n]
                    let k = kaynaklar[j]
                    g.addTask { await ProxXSekme.kaynakIndir(indeks: j, kaynak: k, tur: tur, oturum: oturum) }
                    n += 1
                }
                sonuc.toplam += 1
                kaynakDeposu.cekimSonucu(url: kaynaklar[i].url, ok: liste != nil)
                guard let ham = liste else {
                    rapor[i].durum = "hata"
                    continue
                }
                let l = ham.count > 12000 ? Array(ham.shuffled().prefix(12000)) : ham
                sonuc.ok += 1
                rapor[i].durum = "ok"
                rapor[i].aday = l.count
                if kaynaklar[i].oncelikli {
                    for a in l { sonuc.oncelikli.insert(a) }
                }
                for a in l { sonuc.harita[a, default: []].append(i) }
            }
        }
        for i in kaynaklar.indices where atla[i] { rapor[i].durum = "atlandı" }
        kaynakDeposu.kaydet()
        calismaRapor = rapor
        kaynakRaporu = rapor
        return sonuc
    }

    private func benimIPBul() async -> String? {
        if let o = benimIPOnbellek, Date().timeIntervalSince(o.tarih) < 120 { return o.ip }
        for hedef in ProxXHedef.allCases {
            do {
                let (v, _) = try await oturum.data(from: hedef.httpsURL)
                if let ip = ProxXTest.ipBul(String(decoding: v.prefix(400), as: UTF8.self)) {
                    benimIPOnbellek = (ip, Date())
                    return ip
                }
            } catch {
                continue
            }
        }
        return nil
    }

    // MARK: Kayıt

    private func kaydet() {
        let k = Kayit(tarih: Date(), sonuclar: sonuclar)
        guard let d = try? JSONEncoder().encode(k) else { return }
        try? d.write(to: dosya, options: .atomic)
    }

    private func yukle() {
        guard let d = try? Data(contentsOf: dosya),
              let k = try? JSONDecoder().decode(Kayit.self, from: d) else { return }
        sonuclar = k.sonuclar
        sonGuncelleme = k.tarih
        durumMesaji = "Son kayıtlı liste yüklendi (eskimiş olabilir, yeniden test et)."
    }
}
