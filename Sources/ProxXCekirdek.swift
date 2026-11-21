import Foundation
import Network
import Combine

// MARK: - Temel tipler

enum ProxXTur: String, CaseIterable, Identifiable, Codable {
    case socks5 = "SOCKS5"
    case http = "HTTP"
    case https = "HTTPS"
    var id: String { rawValue }
}

struct ProxXSonuc: Identifiable, Hashable, Codable {
    let adres: String      // host:port
    let gecikmeMs: Int
    let cikisIP: String
    var id: String { adres }
}

struct ProxXKaynak {
    let url: String
    let semaSart: Bool     // true: sadece "tur://" önekli satırlar alınır
    let oncelikli: Bool    // true: doğrulanmış/taze liste, önce bunlar denenir
}

// MARK: - Kaynaklar

enum ProxXKaynaklar {
    private static let gh = "https://raw.githubusercontent.com/"
    private static let cdn = "https://cdn.jsdelivr.net/gh/"

    private static func k(_ url: String, sema: Bool = false, onc: Bool = false) -> ProxXKaynak {
        ProxXKaynak(url: url, semaSart: sema, oncelikli: onc)
    }

    static func liste(_ tur: ProxXTur) -> [ProxXKaynak] {
        switch tur {
        case .socks5: return socks5
        case .http: return http
        case .https: return https
        }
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
        k("https://proxyspace.pro/socks5.txt")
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
        k("https://proxyspace.pro/http.txt")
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
        k(gh + "monosans/proxy-list/main/proxies/http.txt")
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

enum ProxXTest {
    static let testHttps = URL(string: "https://api.iplocate.io/ip")!
    static let sureSn: TimeInterval = 5

    static func dene(adres: String, tur: ProxXTur, benimIP: String?) async -> ProxXSonuc? {
        let p = adres.split(separator: ":")
        guard p.count == 2, let port = Int(p[1]) else { return nil }
        let host = String(p[0])
        let bas = Date()
        let ip: String?
        switch tur {
        case .http: ip = await httpHam(host: host, port: port)
        case .socks5, .https: ip = await urlSessionIle(host: host, port: port, tur: tur)
        }
        guard let cikis = ip else { return nil }
        if let b = benimIP, b == cikis { return nil }   // IP'yi gizlemiyor
        let ms = Int(Date().timeIntervalSince(bas) * 1000)
        return ProxXSonuc(adres: adres, gecikmeMs: ms, cikisIP: cikis)
    }

    // SOCKS5 ve HTTPS (CONNECT tüneli): gerçek HTTPS isteği proxy üzerinden gider
    static func urlSessionIle(host: String, port: Int, tur: ProxXTur) async -> String? {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = sureSn
        cfg.timeoutIntervalForResource = sureSn
        cfg.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        cfg.waitsForConnectivity = false
        cfg.urlCache = nil
        if tur == .socks5 {
            cfg.connectionProxyDictionary = [
                "SOCKSEnable": 1,
                "SOCKSProxy": host,
                "SOCKSPort": port
            ]
        } else {
            cfg.connectionProxyDictionary = [
                "HTTPSEnable": 1,
                "HTTPSProxy": host,
                "HTTPSPort": port
            ]
        }
        let oturum = URLSession(configuration: cfg)
        defer { oturum.invalidateAndCancel() }
        var istek = URLRequest(url: testHttps)
        istek.setValue("curl/8.4.0", forHTTPHeaderField: "User-Agent")
        do {
            let (veri, yanit) = try await oturum.data(for: istek)
            guard let h = yanit as? HTTPURLResponse, h.statusCode == 200 else { return nil }
            return ipBul(String(decoding: veri.prefix(400), as: UTF8.self))
        } catch {
            return nil
        }
    }

    // HTTP proxy: ham TCP ile düz HTTP isteği (ATS'e takılmaz)
    static func httpHam(host: String, port: Int) async -> String? {
        guard port > 0, port < 65536, let p = NWEndpoint.Port(rawValue: UInt16(port)) else { return nil }
        return await withCheckedContinuation { (devam: CheckedContinuation<String?, Never>) in
            let baglanti = NWConnection(host: NWEndpoint.Host(host), port: p, using: .tcp)
            let kuyruk = DispatchQueue(label: "proxx.ham")
            let tek = ProxXTek()
            let kutu = ProxXKutu()
            let bitir: (String?) -> Void = { sonuc in
                if tek.ilk() {
                    baglanti.cancel()
                    devam.resume(returning: sonuc)
                }
            }
            func oku() {
                baglanti.receive(minimumIncompleteLength: 1, maximumLength: 4096) { veri, _, kapali, hata in
                    if let v = veri { kutu.veri.append(v) }
                    let son = kapali || hata != nil
                    let r = ProxXTest.degerlendir(kutu.veri, kapali: son)
                    if r.bitti { bitir(r.ip); return }
                    if kutu.veri.count > 8192 { bitir(nil); return }
                    oku()
                }
            }
            baglanti.stateUpdateHandler = { durum in
                switch durum {
                case .ready:
                    let istek = "GET http://api.iplocate.io/ip HTTP/1.0\r\nHost: api.iplocate.io\r\nUser-Agent: curl/8.4.0\r\nAccept: */*\r\nConnection: close\r\n\r\n"
                    baglanti.send(content: istek.data(using: .utf8), completion: .contentProcessed { hata in
                        if hata != nil { bitir(nil); return }
                        oku()
                    })
                case .waiting, .failed:
                    bitir(nil)
                default:
                    break
                }
            }
            baglanti.start(queue: kuyruk)
            kuyruk.asyncAfter(deadline: .now() + sureSn) { bitir(nil) }
        }
    }

    static func degerlendir(_ d: Data, kapali: Bool) -> (bitti: Bool, ip: String?) {
        let s = String(decoding: d, as: UTF8.self)
        guard let r = s.range(of: "\r\n\r\n") else { return (kapali, nil) }
        let baslik = String(s[s.startIndex..<r.lowerBound])
        let govde = String(s[r.upperBound...])
        let ilkSatir = baslik.components(separatedBy: "\r\n").first ?? ""
        if !ilkSatir.contains(" 200") { return (true, nil) }
        if kapali { return (true, ipBul(govde)) }
        for satir in baslik.lowercased().components(separatedBy: "\r\n") where satir.hasPrefix("content-length:") {
            let sayi = satir.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
            if let n = Int(sayi), govde.utf8.count >= n { return (true, ipBul(govde)) }
        }
        return (false, nil)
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

    private var gorev: Task<Void, Never>? = nil
    private let oturum: URLSession
    private let dosya: URL

    private struct Kayit: Codable {
        let tarih: Date
        let sonuclar: [ProxXSonuc]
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
        yukle()
    }

    // MARK: Dış komutlar

    /// Kaynaklardan baştan çek, test et, en hızlı `hedef` kadarını göster.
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

    /// Ekrandaki listeyi aynen tekrar dener, ölenleri eler.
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

    @MainActor func durdur() {
        gorev?.cancel()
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
            durumMesaji = "Durduruldu."
            calisiyor = false
            return
        }
        let adaylar = r.oncelikli.shuffled() + Array(r.normal.shuffled().prefix(4000))
        if adaylar.isEmpty {
            durumMesaji = "Hiç proxy alınamadı (\(r.ok)/\(r.toplam) kaynak yanıt verdi). İnterneti kontrol et."
            calisiyor = false
            return
        }
        await testEt(adaylar: adaylar, hedef: hedef, hepsi: false, onek: "")
    }

    @MainActor private func akisListe(adaylar: [String], onek: String) async {
        calisiyor = true
        sonuclar = []
        ilerleme = 0
        denenen = 0
        await testEt(adaylar: adaylar, hedef: Int.max, hepsi: true, onek: onek)
    }

    @MainActor private func testEt(adaylar: [String], hedef: Int, hepsi: Bool, onek: String) async {
        let tur = self.tur
        adayToplam = adaylar.count
        denenen = 0
        durumMesaji = "Test ediliyor…"
        let benimIP = await benimIPBul()
        var bulunan: [ProxXSonuc] = []
        let baslangic = Date()
        let esZamanli = 40
        let zamanSiniri: TimeInterval = hepsi ? 900 : 150
        let durmaAdedi = hepsi ? Int.max : max(hedef * 2, hedef + 10)
        var iptalEdildi = false

        await withTaskGroup(of: ProxXSonuc?.self) { g in
            var i = 0
            var aktif = 0
            while i < adaylar.count && aktif < esZamanli {
                let a = adaylar[i]
                g.addTask { await ProxXTest.dene(adres: a, tur: tur, benimIP: benimIP) }
                i += 1
                aktif += 1
            }
            while let s = await g.next() {
                aktif -= 1
                denenen += 1
                ilerleme = Double(denenen) / Double(max(adaylar.count, 1))
                if let s = s {
                    bulunan.append(s)
                    let sirali = bulunan.sorted { $0.gecikmeMs < $1.gecikmeMs }
                    sonuclar = hepsi ? sirali : Array(sirali.prefix(hedef))
                    durumMesaji = "Test ediliyor… \(bulunan.count) çalışan bulundu (\(denenen)/\(adaylar.count))"
                }
                if Task.isCancelled {
                    iptalEdildi = true
                    g.cancelAll()
                    break
                }
                if bulunan.count >= durmaAdedi || Date().timeIntervalSince(baslangic) > zamanSiniri {
                    g.cancelAll()
                    break
                }
                if i < adaylar.count {
                    let a = adaylar[i]
                    g.addTask { await ProxXTest.dene(adres: a, tur: tur, benimIP: benimIP) }
                    i += 1
                    aktif += 1
                }
            }
        }

        let sirali = bulunan.sorted { $0.gecikmeMs < $1.gecikmeMs }
        sonuclar = hepsi ? sirali : Array(sirali.prefix(hedef))
        ilerleme = 1
        if iptalEdildi {
            durumMesaji = "Durduruldu. \(sirali.count) çalışan bulundu."
        } else if hepsi {
            durumMesaji = "\(onek): \(sirali.count) tanesi canlı."
        } else if sirali.count >= hedef {
            durumMesaji = "En hızlı \(hedef) proxy listelendi (toplam \(sirali.count) canlı bulundu, \(denenen) denendi)."
        } else {
            durumMesaji = "\(hedef) istedin, \(sirali.count) bulundu (\(denenen)/\(adaylar.count) denendi). Ücretsiz listeler bu kadarını verdi."
        }
        sonGuncelleme = Date()
        kaydet()
        calisiyor = false
    }

    // MARK: Ağ yardımcıları

    private func kaynaklariCek() async -> (oncelikli: [String], normal: [String], ok: Int, toplam: Int) {
        let kaynaklar = ProxXKaynaklar.liste(tur)
        let tur = self.tur
        let oturum = self.oturum
        var onc = Set<String>()
        var nor = Set<String>()
        var ok = 0
        await withTaskGroup(of: (Bool, [String]?).self) { g in
            for k in kaynaklar {
                g.addTask {
                    guard let u = URL(string: k.url) else { return (k.oncelikli, nil) }
                    do {
                        let (v, y) = try await oturum.data(from: u)
                        guard let h = y as? HTTPURLResponse, h.statusCode == 200 else { return (k.oncelikli, nil) }
                        let m = String(decoding: v, as: UTF8.self)
                        return (k.oncelikli, ProxXAyir.ayristir(m, tur: tur, semaSart: k.semaSart))
                    } catch {
                        return (k.oncelikli, nil)
                    }
                }
            }
            for await (oncelik, liste) in g {
                guard let liste = liste else { continue }
                ok += 1
                if oncelik { onc.formUnion(liste) } else { nor.formUnion(liste) }
            }
        }
        nor.subtract(onc)
        return (Array(onc), Array(nor), ok, kaynaklar.count)
    }

    private func benimIPBul() async -> String? {
        do {
            let (v, _) = try await oturum.data(from: ProxXTest.testHttps)
            return ProxXTest.ipBul(String(decoding: v.prefix(400), as: UTF8.self))
        } catch {
            return nil
        }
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
