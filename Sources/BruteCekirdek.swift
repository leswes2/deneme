// Sources/BruteCekirdek.swift
import Foundation
import Network
import Citadel
import Combine
import CryptoKit
import Security

enum BruteProtokol: String, CaseIterable, Identifiable {
    case ssh = "SSH"
    case ftp = "FTP"
    case mysql = "MySQL"
    case httpBasic = "HTTP"
    case httpForm = "HTTP Form"
    var id: String { rawValue }
    var varsayilanPort: Int {
        switch self {
        case .ssh: return 22
        case .ftp: return 21
        case .mysql: return 3306
        case .httpBasic, .httpForm: return 80
        }
    }
    var proxyDestekli: Bool { self != .ssh }
}

enum BruteSonucTuru: Hashable { case basarili, hatali, hata, zamanAsimi }

enum BruteSoketHata: Error {
    case baglanamadi, proxyReddetti, zamanAsimi, tcpZamanAsimi
    case bosYanit, cokBuyukYanit, gecersizProxy
}

struct BruteLogSatiri: Identifiable {
    let id = UUID()
    let kullanici: String
    let sifre: String
    let proxy: String?
    let tur: BruteSonucTuru
    let detay: String
}

struct BruteFormAyarlar {
    var kullaniciAlani: String = "username"
    var sifreAlani: String = "password"
    var ekAlanlar: [String: String] = [:]
    var hataIfadesi: String = ""
    var basariIfadesi: String = ""
    var otomatikCSRF: Bool = false
    var csrfIpucu: String = "csrf"
    var captchaIfadesi: String = ""
    var kilitIfadesi: String = ""
    var ikiFaktorIfadesi: String = ""
    var yogunlukIfadesi: String = ""
    var yonlendirmeBasarili: Bool = false
    var basariCereziAdi: String = ""
}

struct FormBaseline {
    let durum: Int
    let uzunluk: Int
    let govde: String
}

// MARK: - Proxy yardımcıları (HTTP/HTTPS proxy ayrımı + iOS 17 ProxyConfiguration)

struct BruteProxyBilgi {
    let host: String
    let port: Int
    let isHTTPS: Bool   // true ise proxy'ye TLS ile bağlan (HTTPS proxy)
}

enum BruteProxyYardimci {
    /// "ip:port" → HTTP proxy; "https://ip:port" → HTTPS proxy (TLS over proxy).
    static func ayristir(_ s: String) -> BruteProxyBilgi? {
        var metin = s.trimmingCharacters(in: .whitespaces)
        var isHTTPS = false
        if metin.lowercased().hasPrefix("https://") {
            isHTTPS = true
            metin = String(metin.dropFirst(8))
        } else if metin.lowercased().hasPrefix("http://") {
            metin = String(metin.dropFirst(7))
        }
        let p = metin.split(separator: ":")
        guard p.count == 2, let port = Int(p[1]), port > 0, port <= 65535 else { return nil }
        let host = String(p[0]).trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty else { return nil }
        return BruteProxyBilgi(host: host, port: port, isHTTPS: isHTTPS)
    }

    /// URLSessionConfiguration'a proxy uygular.
    /// iOS 17+ ise ProxyConfiguration (HTTPS proxy / TLS over proxy destekler);
    /// değilse connectionProxyDictionary (yalnızca HTTP proxy) kullanır.
    static func uygula(_ cfg: URLSessionConfiguration, proxy: BruteProxyBilgi?) {
        guard let proxy = proxy else { return }
        if #available(iOS 17.0, *) {
            let endpoint = NWEndpoint.hostPort(
                host: NWEndpoint.Host(proxy.host),
                port: NWEndpoint.Port(rawValue: UInt16(proxy.port))!
            )
            let pc = ProxyConfiguration(httpCONNECTProxy: endpoint)
            if proxy.isHTTPS {
                // HTTPS proxy: proxy'ye TLS ile bağlan
                pc.tlsOptions = NWProtocolTLS.Options()
            }
            cfg.proxyConfigurations = [pc]
        } else {
            // Fallback: yalnızca HTTP CONNECT proxy (HTTPS hedefler için iOS tünel kurar)
            cfg.connectionProxyDictionary = [
                "HTTPEnable": 1, "HTTPProxy": proxy.host, "HTTPPort": proxy.port,
                "HTTPSEnable": 1, "HTTPSProxy": proxy.host, "HTTPSPort": proxy.port
            ]
        }
    }
}

enum BruteDogrulama {
    static func gecerliPort(_ metin: String) -> Bool {
        guard let p = Int(metin) else { return false }
        return p > 0 && p <= 65535
    }
    static func hedefUyarisi(_ hedef: String, protokol: BruteProtokol) -> String? {
        let h = hedef.trimmingCharacters(in: .whitespacesAndNewlines)
        if h.isEmpty { return "Hedef boş olamaz" }
        if protokol == .httpBasic || protokol == .httpForm {
            if !h.lowercased().hasPrefix("http://") && !h.lowercased().hasPrefix("https://") && h.contains("/") {
                return "Yol (/...) var ama http:// veya https:// ile başlamıyor"
            }
            if !h.lowercased().hasPrefix("http://") && !h.lowercased().hasPrefix("https://") {
                return "Sadece IP/host girdin — sayfa kökte değilse tam URL gir"
            }
        } else {
            if h.contains("://") { return "\(protokol.rawValue) için adres sadece IP/hostname olmalı" }
        }
        return nil
    }
    static func hedefListesiAyristir(_ metin: String) -> [String] {
        metin.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    static let maksHedefSayisi = 200
    static func guvenliTemizle(_ hedefler: [String]) -> (temiz: [String], kirpildiMi: Bool) {
        let temizlenmis = hedefler.map { hedef -> String in
            var sonuc = ""
            for skalar in hedef.unicodeScalars where !CharacterSet.controlCharacters.contains(skalar) {
                sonuc.unicodeScalars.append(skalar)
            }
            return sonuc.trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }
        if temizlenmis.count > maksHedefSayisi {
            return (Array(temizlenmis.prefix(maksHedefSayisi)), true)
        }
        return (temizlenmis, false)
    }
}

enum BruteGuvenliDepo {
    private static let anahtarEtiketi = "com.darktools.brute.sifrelemeAnahtari"
    private static func anahtarAlVeyaOlustur() -> SymmetricKey {
        if let m = keychainOku() { return SymmetricKey(data: m) }
        let y = SymmetricKey(size: .bits256)
        keychainYaz(y.withUnsafeBytes { Data($0) })
        return y
    }
    private static func keychainOku() -> Data? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: anahtarEtiketi,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var s: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &s) == errSecSuccess, let v = s as? Data else { return nil }
        return v
    }
    private static func keychainYaz(_ veri: Data) {
        let silQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: anahtarEtiketi
        ]
        SecItemDelete(silQuery as CFDictionary)
        let ekle: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: anahtarEtiketi,
            kSecValueData as String: veri,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemAdd(ekle as CFDictionary, nil)
    }
    static func anahtariSil() {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: anahtarEtiketi]
        SecItemDelete(q as CFDictionary)
    }
    static func sifrele(_ veri: Data) -> Data? {
        let a = anahtarAlVeyaOlustur()
        guard let k = try? AES.GCM.seal(veri, using: a) else { return nil }
        return k.combined
    }
    static func cozumle(_ veri: Data) -> Data? {
        guard let k = keychainOku() else { return nil }
        let a = SymmetricKey(data: k)
        guard let kutu = try? AES.GCM.SealedBox(combined: veri),
              let c = try? AES.GCM.open(kutu, using: a) else { return nil }
        return c
    }
}

struct BruteOturum: Codable {
    var hedefIP: String
    var port: String
    var protokolHam: String
    var hiz: Int
    var proxyKullan: Bool
    private static let anahtar = "brute.sonOturum"
    static func kaydet(_ o: BruteOturum) {
        guard let v = try? JSONEncoder().encode(o) else { return }
        UserDefaults.standard.set(v, forKey: anahtar)
    }
    static func yukle() -> BruteOturum? {
        guard let v = UserDefaults.standard.data(forKey: anahtar) else { return nil }
        return try? JSONDecoder().decode(BruteOturum.self, from: v)
    }
}

enum BruteSureBicimi {
    static func okunabilir(_ sn: Double) -> String {
        guard sn.isFinite, sn >= 0 else { return "—" }
        let t = Int(sn.rounded()); let dk = t / 60; let s = t % 60
        return dk > 0 ? "\(dk) dk \(s) sn" : "\(s) sn"
    }
}

enum BruteSiralama {
    static func akilliSirala(kullanicilar: [String], sifreler: [String], protokol: BruteProtokol) -> [(String, String)] {
        var sonuc: [(String, String)] = []
        var eklenmis = Set<String>()
        let ku = Set(kullanicilar), sf = Set(sifreler)
        func ekle(_ u: String, _ p: String) {
            guard ku.contains(u), sf.contains(p) else { return }
            let a = "\(u)\u{1}\(p)"; guard !eklenmis.contains(a) else { return }
            eklenmis.insert(a); sonuc.append((u, p))
        }
        for (u, p) in BruteWordlist.protokoleOzelCiftler(protokol) { ekle(u, p) }
        for u in kullanicilar { ekle(u, u) }
        for u in kullanicilar { for p in BruteWordlist.yayginSifreler.prefix(5) { ekle(u, p) } }
        for u in kullanicilar { for p in sifreler { ekle(u, p) } }
        return sonuc
    }
}

enum BruteMutasyon {
    static let yayginEkler = ["1", "12", "123", "1234", "!", "01", "99", "2023", "2024", "2025", "2026"]
    static func turet(_ sifreler: [String], maksToplam: Int = 3000) -> [String] {
        var s = Set<String>()
        for x in sifreler {
            guard !x.isEmpty else { continue }
            s.insert(x); s.insert(ilk(x)); s.insert(x.lowercased()); s.insert(x.uppercased())
            s.insert(leet(x)); s.insert(leet(ilk(x)))
            for e in yayginEkler { s.insert(x + e); s.insert(ilk(x) + e) }
            if s.count > maksToplam { break }
        }
        return Array(s.prefix(maksToplam))
    }
    private static func ilk(_ s: String) -> String {
        guard let f = s.first else { return s }
        return f.uppercased() + s.dropFirst()
    }
    private static func leet(_ s: String) -> String {
        var r = ""
        for c in s {
            switch c {
            case "a", "A": r.append("@")
            case "o", "O": r.append("0")
            case "i", "I": r.append("1")
            case "e", "E": r.append("3")
            case "s", "S": r.append("$")
            default: r.append(c)
            }
        }
        return r
    }
}

struct BruteGecmisKaydi: Codable, Identifiable {
    var id = UUID()
    let hedef: String
    let protokolHam: String
    let tarih: String
    let bulunanlar: [String]
    let denenen: Int
    let toplam: Int
}

enum BruteGecmis {
    private static let anahtar = "brute.gecmis.sifreli"
    private static let eskiDuzMetin = "brute.gecmis"
    private static let maks = 30

    static func kaydet(_ k: BruteGecmisKaydi) {
        var l = hepsi(); l.insert(k, at: 0)
        if l.count > maks { l = Array(l.prefix(maks)) }
        guard let veri = try? JSONEncoder().encode(l) else { return }
        if let sifreli = BruteGuvenliDepo.sifrele(veri) {
            UserDefaults.standard.set(sifreli, forKey: anahtar)
            UserDefaults.standard.removeObject(forKey: eskiDuzMetin)
        } else {
            UserDefaults.standard.set(veri, forKey: eskiDuzMetin)
            UserDefaults.standard.removeObject(forKey: anahtar)
        }
    }
    static func hepsi() -> [BruteGecmisKaydi] {
        if let s = UserDefaults.standard.data(forKey: anahtar),
           let c = BruteGuvenliDepo.cozumle(s),
           let l = try? JSONDecoder().decode([BruteGecmisKaydi].self, from: c) { return l }
        if let d = UserDefaults.standard.data(forKey: eskiDuzMetin),
           let l = try? JSONDecoder().decode([BruteGecmisKaydi].self, from: d) { return l }
        return []
    }
    static func temizle() {
        UserDefaults.standard.removeObject(forKey: anahtar)
        UserDefaults.standard.removeObject(forKey: eskiDuzMetin)
    }
    static func tamamenSil() { temizle(); BruteGuvenliDepo.anahtariSil() }
}

enum BruteZamanAsimi {
    static func calistir<T>(_ sn: Double, varsayilan: T, _ islem: @escaping () async -> T) async -> T {
        await withTaskGroup(of: T.self) { g in
            g.addTask { await islem() }
            g.addTask {
                try? await Task.sleep(nanoseconds: UInt64(sn * 1_000_000_000))
                return varsayilan
            }
            var s = varsayilan
            for await r in g { s = r; g.cancelAll(); break }
            return s
        }
    }
}

enum BruteAgGuvenligi {
    static func hassasHedefUyarisi(_ hostVeyaIP: String) -> String? {
        var h = hostVeyaIP
        if let r = h.range(of: "://") { h = String(h[r.upperBound...]) }
        var sadeceHost = h
        if sadeceHost.hasPrefix("[") {
            if let k = sadeceHost.firstIndex(of: "]") {
                sadeceHost = String(sadeceHost[sadeceHost.index(after: sadeceHost.startIndex)..<k])
            }
        } else {
            sadeceHost = sadeceHost.split(separator: "/").first.map(String.init) ?? sadeceHost
            sadeceHost = sadeceHost.split(separator: ":").first.map(String.init) ?? sadeceHost
        }
        if sadeceHost == "::1" { return "IPv6 localhost — kasıtlı mı?" }
        if sadeceHost == "169.254.169.254" { return "Bulut metadata (SSRF) — emin misin?" }
        if sadeceHost == "localhost" || sadeceHost == "127.0.0.1" { return "Bu cihazın kendisi" }
        let p = sadeceHost.split(separator: ".").compactMap { Int($0) }
        if p.count == 4 {
            let a = p[0], b = p[1]
            if a == 10 { return "Özel ağ (10.0.0.0/8)" }
            if a == 172, (16...31).contains(b) { return "Özel ağ (172.16.0.0/12)" }
            if a == 192, b == 168 { return "Özel ağ (192.168.0.0/16)" }
            if a == 169, b == 254 { return "Link-local" }
        }
        return nil
    }
}

enum BruteOnKontrolSonucu { case gecerli, uyari(String), hata(String) }

enum BruteAyarDogrulayici {
    static func kontrolEt(
        hedefler: [String], protokol: BruteProtokol, portMetni: String,
        kullanicilar: [String], sifreler: [String],
        proxyListesi: [String], proxyKullan: Bool
    ) -> [BruteOnKontrolSonucu] {
        var s: [BruteOnKontrolSonucu] = []
        if hedefler.isEmpty { s.append(.hata("En az bir hedef girmelisin.")) }
        var g = Set<String>()
        for h in hedefler {
            if g.contains(h) { s.append(.uyari("'\(h)' mükerrer, tekrarlar atlanacak.")) }
            g.insert(h)
            if let u = BruteDogrulama.hedefUyarisi(h, protokol: protokol) { s.append(.uyari("\(h): \(u)")) }
            if let a = BruteAgGuvenligi.hassasHedefUyarisi(h) { s.append(.uyari("\(h): \(a)")) }
        }
        if !BruteDogrulama.gecerliPort(portMetni) { s.append(.hata("Port geçersiz.")) }
        if kullanicilar.isEmpty { s.append(.hata("Kullanıcı listesi boş.")) }
        if sifreler.isEmpty { s.append(.hata("Şifre listesi boş.")) }
        let top = kullanicilar.count * sifreler.count * max(hedefler.count, 1)
        if top > 50_000 { s.append(.uyari("Toplam \(top) kombinasyon — uzun sürebilir.")) }
        if proxyKullan {
            if !protokol.proxyDestekli {
                s.append(.uyari("\(protokol.rawValue) için proxy desteklenmiyor — yok sayılacak."))
            }
            if proxyListesi.isEmpty {
                s.append(.uyari("Proxy açık ama liste boş — tüm denemeler atlanacak."))
            } else {
                for p in proxyListesi {
                    if BruteProxyYardimci.ayristir(p) == nil {
                        s.append(.hata("Geçersiz proxy: '\(p)' — 'ip:port' veya 'https://ip:port' olmalı.")); continue
                    }
                }
            }
        }
        if s.isEmpty { s.append(.gecerli) }
        return s
    }
    static func engelleyiciHataVarMi(_ s: [BruteOnKontrolSonucu]) -> Bool {
        s.contains { if case .hata = $0 { return true }; return false }
    }
}

// MARK: - Motor

@MainActor
final class BruteMotor: ObservableObject {
    @Published var calisiyor = false
    @Published var loglar: [BruteLogSatiri] = []
    @Published var bulunanlar: [String] = []
    @Published var denenen = 0
    @Published var toplam = 0
    @Published var durum = "Hazır"
    @Published var uyari: String? = nil
    @Published var duraklatildi = false

    private var durdurmaIstegi = false
    private let maksDeneme = 20_000
    private let proxyMaksBasarisiz = 3
    private var proxyBasarisizSayisi: [String: Int] = [:]
    private var oluProxyler: Set<String> = []
    private var ardArdaEngelleme = 0
    private let ardArdaEngellemeEsigi = 6
    private var devamEtContinuation: CheckedContinuation<Void, Never>?

    func durdur() {
        durdurmaIstegi = true
        durum = "Durduruluyor…"
        if duraklatildi {
            duraklatildi = false
            devamEtContinuation?.resume(); devamEtContinuation = nil
        }
    }
    func duraklat() {
        guard calisiyor, !duraklatildi else { return }
        duraklatildi = true; durum = "Duraklatıldı (\(denenen)/\(toplam))"
    }
    func devamEt() {
        guard duraklatildi else { return }
        duraklatildi = false; durum = "Çalışıyor…"
        devamEtContinuation?.resume(); devamEtContinuation = nil
    }
    private func duraklamayiBekle() async {
        guard duraklatildi else { return }
        await withCheckedContinuation { c in devamEtContinuation = c }
    }
    private func hizAyari(_ s: Int) -> (esZamanli: Int, gecikmeMs: Int, zamanAsimiSn: Double) {
        switch s {
        case 1: return (1, 1200, 10)
        case 2: return (2, 700, 8)
        case 3: return (3, 300, 6)
        case 4: return (5, 100, 5)
        default: return (8, 0, 4)
        }
    }
    private func sirasizTekillestir(_ l: [String]) -> [String] {
        var g = Set<String>(); var s: [String] = []
        for e in l where !g.contains(e) { g.insert(e); s.append(e) }
        return s
    }
    private func uyarlamaliGecikmeCarpani() -> Double {
        let p = loglar.suffix(15); guard p.count >= 8 else { return 1.0 }
        let h = p.filter { $0.tur == .hata || $0.tur == .zamanAsimi }.count
        let o = Double(h) / Double(p.count)
        return o >= 0.7 ? 3.0 : (o >= 0.4 ? 1.8 : 1.0)
    }

    func baslat(
        protokol: BruteProtokol, hedefIP: String, port: Int,
        kullanicilar girdiK: [String], sifreler girdiS: [String],
        proxyListesi girdiP: [String], proxyKullan: Bool, hiz: Int,
        ilkBasarilidaDur: Bool, formAyarlar: BruteFormAyarlar? = nil,
        akilliSiralama: Bool = false, akilliMutasyon: Bool = false
    ) async {
        guard !calisiyor else { return }
        calisiyor = true; durdurmaIstegi = false; duraklatildi = false
        loglar = []; bulunanlar = []; denenen = 0; uyari = nil
        proxyBasarisizSayisi = [:]; oluProxyler = []; ardArdaEngelleme = 0

        let ku = sirasizTekillestir(girdiK)
        var sf = sirasizTekillestir(girdiS)
        if akilliMutasyon { sf = sirasizTekillestir(BruteMutasyon.turet(sf)) }
        let pl = sirasizTekillestir(girdiP)

        var denemeler: [(String, String)] = akilliSiralama
            ? BruteSiralama.akilliSirala(kullanicilar: ku, sifreler: sf, protokol: protokol)
            : ku.flatMap { k in sf.map { (k, $0) } }

        if denemeler.count > maksDeneme {
            uyari = "Liste büyük (\(denemeler.count)), ilk \(maksDeneme) ile sınırlı."
            denemeler = Array(denemeler.prefix(maksDeneme))
        }
        toplam = denemeler.count; durum = "Çalışıyor…"

        BruteOturum.kaydet(BruteOturum(hedefIP: hedefIP, port: "\(port)", protokolHam: protokol.rawValue, hiz: hiz, proxyKullan: proxyKullan))
        let denetimID = BruteDenetimGunlugu.baslangicKaydet(hedef: hedefIP, protokol: protokol)

        var formBaseline: FormBaseline? = nil
        if protokol == .httpForm, let f = formAyarlar {
            formBaseline = await self.formBaselineOlustur(
                hedefIP: hedefIP, port: port, ayarlar: f,
                proxyStr: proxyKullan ? pl.first : nil
            )
        }

        var ayar = hizAyari(hiz)
        if protokol == .ssh { ayar.esZamanli = min(ayar.esZamanli, 2) }
        var proxyIndex = 0

        await withTaskGroup(of: Void.self) { grup in
            var aktif = 0, sira = 0
            while sira < denemeler.count {
                if durdurmaIstegi { break }
                await duraklamayiBekle()
                if durdurmaIstegi { break }
                if aktif >= ayar.esZamanli {
                    _ = await grup.next(); aktif -= 1; continue
                }
                let (kullanici, sifre) = denemeler[sira]; sira += 1

                var proxy: String? = nil
                var atla = false
                if proxyKullan && protokol.proxyDestekli {
                    if pl.isEmpty { atla = true }
                    else {
                        let canli = pl.filter { !self.oluProxyler.contains($0) }
                        if canli.isEmpty { atla = true }
                        else { proxy = canli[proxyIndex % canli.count]; proxyIndex += 1 }
                    }
                }

                aktif += 1
                grup.addTask { [weak self] in
                    guard let self else { return }
                    if atla {
                        await self.sonucuIsle(
                            kullanici: kullanici, sifre: sifre,
                            sonuc: (.hata, "Proxy zorunlu ama kullanılabilir proxy yok — atlandı"),
                            proxy: nil, ilkBasarilidaDur: false)
                        return
                    }
                    if ayar.gecikmeMs > 0 {
                        let sapma = Double.random(in: 0.7...1.3)
                        let carpan = await self.uyarlamaliGecikmeCarpani()
                        let g = UInt64(Double(ayar.gecikmeMs) * sapma * carpan) * 1_000_000
                        try? await Task.sleep(nanoseconds: g)
                    }
                    let sonuc = await self.tekDeneme(
                        protokol: protokol, hedefIP: hedefIP, port: port,
                        kullanici: kullanici, sifre: sifre, proxy: proxy,
                        zamanAsimiSn: ayar.zamanAsimiSn, formAyarlar: formAyarlar,
                        formBaseline: formBaseline
                    )
                    await self.sonucuIsle(kullanici: kullanici, sifre: sifre, sonuc: sonuc,
                                          proxy: proxy, ilkBasarilidaDur: ilkBasarilidaDur)
                }
            }
            for await _ in grup {}
        }

        calisiyor = false
        durum = durdurmaIstegi ? "Durduruldu (\(denenen)/\(toplam))" : "Tamamlandı (\(denenen)/\(toplam))"
        BruteDenetimGunlugu.bitisKaydet(id: denetimID, sonuc: durum)
    }

    private func engellenmeKontrolEt(_ tur: BruteSonucTuru, _ detay: String) {
        let e = tur == .zamanAsimi ||
            (tur == .hata && (detay.contains("hız sınırlaması") || detay.contains("too many") ||
                              detay.contains("engelle") || detay.contains("rate limit")))
        if e {
            ardArdaEngelleme += 1
            if ardArdaEngelleme >= ardArdaEngellemeEsigi {
                durdurmaIstegi = true
                let m = "Otomatik durduruldu: ard arda \(ardArdaEngellemeEsigi) kez engelleme sinyali."
                uyari = uyari == nil ? m : uyari! + " / " + m
                if duraklatildi {
                    duraklatildi = false
                    devamEtContinuation?.resume(); devamEtContinuation = nil
                }
            }
        } else {
            ardArdaEngelleme = 0
        }
    }

    private func sonucuIsle(kullanici: String, sifre: String, sonuc: (BruteSonucTuru, String), proxy: String?, ilkBasarilidaDur: Bool) {
        engellenmeKontrolEt(sonuc.0, sonuc.1)
        denenen += 1
        loglar.append(BruteLogSatiri(kullanici: kullanici, sifre: sifre, proxy: proxy, tur: sonuc.0, detay: sonuc.1))
        if loglar.count > 500 { loglar.removeFirst(loglar.count - 500) }
        if let p = proxy {
            if sonuc.0 == .hata || sonuc.0 == .zamanAsimi {
                let y = (proxyBasarisizSayisi[p] ?? 0) + 1
                proxyBasarisizSayisi[p] = y
                if y >= proxyMaksBasarisiz { oluProxyler.insert(p) }
            } else {
                proxyBasarisizSayisi[p] = 0
            }
        }
        if sonuc.0 == .basarili {
            let k = "\(kullanici):\(sifre)"
            if !bulunanlar.contains(k) { bulunanlar.append(k) }
            Haptics.success()
            if ilkBasarilidaDur { durdurmaIstegi = true }
        }
    }

    private func zamanAsimliCalistir(_ sn: Double, _ islem: @escaping () async -> (BruteSonucTuru, String)) async -> (BruteSonucTuru, String) {
        await withTaskGroup(of: (BruteSonucTuru, String).self) { g in
            g.addTask { await islem() }
            g.addTask {
                try? await Task.sleep(nanoseconds: UInt64(sn * 1_000_000_000))
                return (.zamanAsimi, "Zaman aşımı (\(Int(sn))sn)")
            }
            var s: (BruteSonucTuru, String) = (.hata, "iptal")
            for await r in g { s = r; g.cancelAll(); break }
            return s
        }
    }

    private func tekrarDenenebilirMi(_ s: (BruteSonucTuru, String), protokol: BruteProtokol) -> Bool {
        guard s.0 == .hata || s.0 == .zamanAsimi else { return false }
        if protokol == .ssh && s.0 == .zamanAsimi { return false }
        let kalici = ["TCP bağlantı", "Bağlantı kurulamadı", "reddedildi"]
        return !kalici.contains { s.1.contains($0) }
    }

    private func tekDeneme(
        protokol: BruteProtokol, hedefIP: String, port: Int,
        kullanici: String, sifre: String, proxy: String?,
        zamanAsimiSn: Double, formAyarlar: BruteFormAyarlar?, formBaseline: FormBaseline?
    ) async -> (BruteSonucTuru, String) {
        func denemeYap() async -> (BruteSonucTuru, String) {
            switch protokol {
            case .ssh:
                return await self.sshDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre, zamanAsimiSn: zamanAsimiSn)
            case .ftp, .mysql:
                return await self.zamanAsimliCalistir(zamanAsimiSn) { [weak self] in
                    guard let self else { return (.hata, "iptal") }
                    if protokol == .ftp {
                        return await self.ftpDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre, proxy: proxy, zamanAsimiSn: zamanAsimiSn)
                    } else {
                        return await self.mysqlDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre, proxy: proxy, zamanAsimiSn: zamanAsimiSn)
                    }
                }
            case .httpBasic:
                return await self.httpBasicDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre, proxyStr: proxy)
            case .httpForm:
                return await self.httpFormDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre,
                                               proxyStr: proxy, ayarlar: formAyarlar ?? BruteFormAyarlar(),
                                               baseline: formBaseline)
            }
        }
        let ilk = await denemeYap()
        if tekrarDenenebilirMi(ilk, protokol: protokol) { return await denemeYap() }
        return ilk
    }

    // DÜZELTME: hataMesaji nonisolated (actor dışından erişilebilir)
    nonisolated private func hataMesaji(_ error: Error) -> String {
        if let e = error as? BruteSoketHata {
            switch e {
            case .baglanamadi: return "Bağlantı kurulamadı"
            case .proxyReddetti: return "Proxy reddetti"
            case .zamanAsimi: return "Zaman aşımı"
            case .tcpZamanAsimi: return "TCP zaman aşımı — port kapalı/filtreli"
            case .bosYanit: return "Sunucu bağlantıyı kapattı"
            case .cokBuyukYanit: return "Yanıt çok büyük"
            case .gecersizProxy: return "Proxy formatı geçersiz"
            }
        }
        if let e = error as? NWError {
            switch e {
            case .posix(let k):
                if k == .ECONNREFUSED { return "Bağlantı reddedildi" }
                if k == .ETIMEDOUT { return "TCP zaman aşımı" }
                if k == .ECONNRESET { return "Bağlantı sıfırlandı" }
                return "Ağ hatası (\(k))"
            default: return "Ağ hatası: \(e)"
            }
        }
        return "\(error)"
    }
}

// MARK: - FTP / MySQL

extension BruteMotor {
    func ftpDene(hedefIP: String, port: Int, kullanici: String, sifre: String, proxy: String?, zamanAsimiSn: Double) async -> (BruteSonucTuru, String) {
        do {
            let b = try await BruteSoket.ac(hedefIP: hedefIP, port: port, proxy: proxy, zamanAsimiSn: zamanAsimiSn)
            defer { b.cancel() }
            _ = try await b.yanitOku()
            try await b.yaz("USER \(kullanici)")
            let r1 = try await b.yanitOku()
            if r1.hasPrefix("230") { return (.basarili, "FTP USER kabul (şifresiz: \(r1))") }
            if r1.hasPrefix("421") { return (.hata, "Sunucu geçici red: \(r1)") }
            if r1.hasPrefix("530") { return (.hatali, "Kullanıcı red: \(r1)") }
            if r1.hasPrefix("5") { return (.hatali, "USER red: \(r1)") }
            if !r1.hasPrefix("3") { return (.hata, "Beklenmeyen USER: \(r1)") }
            try await b.yaz("PASS \(sifre)")
            let r2 = try await b.yanitOku()
            if r2.hasPrefix("230") { return (.basarili, "FTP girişi başarılı") }
            if r2.hasPrefix("421") { return (.hata, "Sunucu geçici red: \(r2)") }
            if r2.hasPrefix("530") { return (.hatali, "Yanlış şifre: \(r2)") }
            if r2.hasPrefix("5") { return (.hatali, "PASS red: \(r2)") }
            return (.hata, "Beklenmeyen PASS: \(r2)")
        } catch {
            return (.hata, hataMesaji(error))
        }
    }

    func mysqlDene(hedefIP: String, port: Int, kullanici: String, sifre: String, proxy: String?, zamanAsimiSn: Double) async -> (BruteSonucTuru, String) {
        do {
            let b = try await BruteSoket.ac(hedefIP: hedefIP, port: port, proxy: proxy, zamanAsimiSn: zamanAsimiSn)
            defer { b.cancel() }
            let hs = try await b.mysqlOkuPaket()
            guard hs.count >= 4, hs[0] == 10 else { return (.hata, "MySQL handshake alınamadı") }
            var i = 1
            while i < hs.count && hs[i] != 0 { i += 1 }
            i += 1
            guard i + 8 <= hs.count else { return (.hata, "MySQL handshake eksik") }
            let part1 = hs[i..<i+8]; i += 8
            i += 1
            guard i + 2 <= hs.count else { return (.hata, "MySQL handshake eksik") }
            i += 2; i += 1; i += 2; i += 2
            guard i < hs.count else { return (.hata, "MySQL handshake eksik") }
            let authLen = Int(hs[i]); i += 1
            i += 10
            let part2Len = max(13, authLen - 8)
            guard i + part2Len <= hs.count else { return (.hata, "MySQL handshake eksik") }
            let part2 = hs[i..<i+part2Len]; i += part2Len
            var plugin = ""
            if i < hs.count {
                var j = i
                while j < hs.count && hs[j] != 0 { j += 1 }
                plugin = String(data: hs[i..<j], encoding: .utf8) ?? ""
            }
            var nonce = Data(part1)
            nonce.append(contentsOf: part2.prefix(12))
            if nonce.count < 20 { nonce.append(contentsOf: Data(repeating: 0, count: 20 - nonce.count)) }

            let authResp = plugin.contains("caching_sha2")
                ? BruteMotor.cachingSha2Scramble(sifre, nonce: nonce)
                : BruteMotor.mysqlNativeScramble(sifre, nonce: nonce)

            var payload = Data([0x05, 0xA2, 0x02, 0x00])
            payload.append(contentsOf: [0x00, 0x00, 0x00, 0x01])
            payload.append(45)
            payload.append(contentsOf: Data(repeating: 0, count: 23))
            payload.append(Data(kullanici.utf8)); payload.append(0)
            payload.append(UInt8(authResp.count)); payload.append(authResp)
            payload.append(0)

            try await b.mysqlYazPaket(payload, seq: 1)
            let resp = try await b.mysqlOkuPaket()
            guard !resp.isEmpty else { return (.hata, "MySQL boş yanıt") }
            return await BruteMotor.mysqlYanitSinifla(resp, conn: b)
        } catch {
            return (.hata, hataMesaji(error))
        }
    }

    static func mysqlYanitSinifla(_ resp: Data, conn: BruteSoket) async -> (BruteSonucTuru, String) {
        switch resp[0] {
        case 0x00:
            return (.basarili, "MySQL girişi başarılı")
        case 0xFF:
            let code = resp.count >= 3 ? (UInt16(resp[1]) | (UInt16(resp[2]) << 8)) : 0
            var mesaj = ""
            if resp.count > 10 {
                if resp[3] == UInt8(ascii: "#") && resp.count > 9 {
                    mesaj = String(data: resp[10...], encoding: .utf8) ?? ""
                } else {
                    mesaj = String(data: resp[3...], encoding: .utf8) ?? ""
                }
            }
            if code == 1045 { return (.hatali, "MySQL 1045 — yanlış kullanıcı/şifre") }
            if code == 1044 { return (.basarili, "MySQL 1044 — kimlik doğru, DB erişimi yok") }
            if [1040, 1129, 1130, 1203].contains(code) {
                return (.hata, "MySQL \(code) — host engelli/limit: \(mesaj.prefix(60))")
            }
            return (.hatali, "MySQL \(code) — \(mesaj.prefix(80))")
        case 0xFE:
            return (.hata, "MySQL auth switch — full auth gerekli, atlandı")
        case 0x01:
            if resp.count >= 2 && resp[1] == 0x03 {
                if let ok = try? await conn.mysqlOkuPaket(), ok.first == 0x00 {
                    return (.basarili, "MySQL caching_sha2 fast auth OK")
                }
                return (.basarili, "MySQL fast auth success — scramble eşleşti (creds doğru)")
            }
            if resp.count >= 2 && resp[1] == 0x04 {
                return (.basarili, "MySQL full auth gerekli — scramble doğrulandı (creds doğru)")
            }
            return (.hata, "MySQL auth more data: \(resp.count > 1 ? resp[1] : 0)")
        default:
            return (.hata, "MySQL beklenmedik paket: \(resp[0])")
        }
    }

    static func mysqlNativeScramble(_ sifre: String, nonce: Data) -> Data {
        guard !sifre.isEmpty else { return Data() }
        let p = Data(sifre.utf8)
        let h1 = Data(Insecure.SHA1.hash(data: p))
        let h2 = Data(Insecure.SHA1.hash(data: h1))
        let h3 = Data(Insecure.SHA1.hash(data: nonce + h2))
        return Data(zip(h1, h3).map { $0 ^ $1 })
    }
    static func cachingSha2Scramble(_ sifre: String, nonce: Data) -> Data {
        guard !sifre.isEmpty else { return Data() }
        let p = Data(sifre.utf8)
        let h1 = Data(SHA256.hash(data: p))
        let h2 = Data(SHA256.hash(data: h1))
        let h3 = Data(SHA256.hash(data: h2 + nonce))
        return Data(zip(h1, h3).map { $0 ^ $1 })
    }
}

// MARK: - HTTP Basic

extension BruteMotor {
    func httpBasicDene(hedefIP: String, port: Int, kullanici: String, sifre: String, proxyStr: String?) async -> (BruteSonucTuru, String) {
        let sema = hedefIP.lowercased().hasPrefix("http://") || hedefIP.lowercased().hasPrefix("https://")
            ? hedefIP : "http://\(hedefIP):\(port)"
        guard let url = URL(string: sema) else { return (.hata, "Geçersiz hedef") }
        let cfg = URLSessionConfiguration.ephemeral
        let proxy = proxyStr.flatMap { BruteProxyYardimci.ayristir($0) }
        BruteProxyYardimci.uygula(cfg, proxy: proxy)
        let oturum = URLSession(configuration: cfg)
        var req = URLRequest(url: url)
        req.timeoutInterval = 6; req.httpMethod = "GET"
        guard let kd = "\(kullanici):\(sifre)".data(using: .utf8) else { return (.hata, "Kimlik kodlanamadı") }
        req.setValue("Basic \(kd.base64EncodedString())", forHTTPHeaderField: "Authorization")
        do {
            let (_, yanit) = try await oturum.data(for: req)
            guard let http = yanit as? HTTPURLResponse else { return (.hata, "Yanıt okunamadı") }
            switch http.statusCode {
            case 200..<300: return (.basarili, "HTTP \(http.statusCode) — kabul")
            case 401, 403: return (.hatali, "HTTP \(http.statusCode) — red")
            default: return (.hata, "HTTP \(http.statusCode)")
            }
        } catch {
            let msg = "\(error)".lowercased()
            if msg.contains("proxy") || msg.contains("connection") {
                return (.hata, "Bağlantı/proxy hatası: \(error.localizedDescription)")
            }
            return (.hata, "Bağlantı: \(error.localizedDescription)")
        }
    }
}

// MARK: - HTTP Form

extension BruteMotor {
    private func formKodla(_ s: String) -> String {
        var i = CharacterSet.alphanumerics; i.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: i) ?? s
    }
    private func csrfTokenGetir(url: URL, oturum: URLSession, ipucu: String) async -> (String, String)? {
        var r = URLRequest(url: url); r.httpMethod = "GET"; r.timeoutInterval = 6
        guard let (v, _) = try? await oturum.data(for: r), let h = String(data: v, encoding: .utf8) else { return nil }
        let k = NSRegularExpression.escapedPattern(for: ipucu)
        let d1 = "<input[^>]*name=[\"']([^\"']*\(k)[^\"']*)[\"'][^>]*value=[\"']([^\"']*)[\"']"
        let d2 = "<input[^>]*value=[\"']([^\"']*)[\"'][^>]*name=[\"']([^\"']*\(k)[^\"']*)[\"']"
        if let e = ilkEslesme(d1, h) { return (e.0, e.1) }
        if let e = ilkEslesme(d2, h) { return (e.1, e.0) }
        return nil
    }
    private func ilkEslesme(_ desen: String, _ metin: String) -> (String, String)? {
        guard let r = try? NSRegularExpression(pattern: desen, options: .caseInsensitive) else { return nil }
        let ar = NSRange(metin.startIndex..., in: metin)
        guard let m = r.firstMatch(in: metin, range: ar), m.numberOfRanges >= 3,
              let r1 = Range(m.range(at: 1), in: metin), let r2 = Range(m.range(at: 2), in: metin) else { return nil }
        return (String(metin[r1]), String(metin[r2]))
    }

    func formBaselineOlustur(hedefIP: String, port: Int, ayarlar: BruteFormAyarlar, proxyStr: String?) async -> FormBaseline? {
        let sema = hedefIP.lowercased().hasPrefix("http://") || hedefIP.lowercased().hasPrefix("https://")
            ? hedefIP : "http://\(hedefIP):\(port)"
        guard let url = URL(string: sema) else { return nil }
        let cfg = URLSessionConfiguration.ephemeral
        let proxy = proxyStr.flatMap { BruteProxyYardimci.ayristir($0) }
        BruteProxyYardimci.uygula(cfg, proxy: proxy)
        let oturum = URLSession(configuration: cfg)
        var r = URLRequest(url: url); r.httpMethod = "GET"; r.timeoutInterval = 6
        guard let (veri, yanit) = try? await oturum.data(for: r),
              let http = yanit as? HTTPURLResponse else { return nil }
        let govde = String(data: veri.prefix(64 * 1024), encoding: .utf8) ?? ""
        return FormBaseline(durum: http.statusCode, uzunluk: veri.count, govde: govde)
    }

    func httpFormDene(
        hedefIP: String, port: Int, kullanici: String, sifre: String,
        proxyStr: String?, ayarlar: BruteFormAyarlar, baseline: FormBaseline?
    ) async -> (BruteSonucTuru, String) {
        let sema = hedefIP.lowercased().hasPrefix("http://") || hedefIP.lowercased().hasPrefix("https://")
            ? hedefIP : "http://\(hedefIP):\(port)"
        guard let url = URL(string: sema) else { return (.hata, "Geçersiz hedef") }

        let cfg = URLSessionConfiguration.ephemeral
        if !ayarlar.otomatikCSRF { cfg.httpCookieStorage = nil }
        let proxy = proxyStr.flatMap { BruteProxyYardimci.ayristir($0) }
        BruteProxyYardimci.uygula(cfg, proxy: proxy)
        let oturum = URLSession(configuration: cfg)

        var ek = ayarlar.ekAlanlar
        if ayarlar.otomatikCSRF, let (k, v) = await csrfTokenGetir(url: url, oturum: oturum, ipucu: ayarlar.csrfIpucu) {
            ek[k] = v
        }
        var parcalar = [
            "\(ayarlar.kullaniciAlani)=\(formKodla(kullanici))",
            "\(ayarlar.sifreAlani)=\(formKodla(sifre))"
        ]
        for (k, v) in ek { parcalar.append("\(formKodla(k))=\(formKodla(v))") }
        let govde = parcalar.joined(separator: "&")

        var req = URLRequest(url: url)
        req.httpMethod = "POST"; req.timeoutInterval = 6
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = govde.data(using: .utf8)

        do {
            let (veri, yanit) = try await oturum.data(for: req)
            guard let http = yanit as? HTTPURLResponse else { return (.hata, "Yanıt okunamadı") }
            let metin = String(data: veri, encoding: .utf8) ?? ""
            var basliklar: [String: String] = [:]
            for (k, v) in http.allHeaderFields {
                if let ks = k as? String, let vs = v as? String { basliklar[ks] = vs }
            }
            let r = self.formYanitiniAnalizEt(govde: metin, durum: http.statusCode,
                                              basliklar: basliklar, ayarlar: ayarlar, baseline: baseline)
            return (r.0, r.1)
        } catch {
            return (.hata, "Bağlantı: \(error.localizedDescription)")
        }
    }

    func formYanitiniAnalizEt(
        govde: String, durum: Int, basliklar: [String: String],
        ayarlar: BruteFormAyarlar, baseline: FormBaseline?
    ) -> (BruteSonucTuru, String) {
        let alt = govde.lowercased()
        let baseAlt = baseline?.govde.lowercased() ?? ""

        let basariEtkin = !ayarlar.basariIfadesi.isEmpty && !baseAlt.contains(ayarlar.basariIfadesi.lowercased())
        let hataEtkin = !ayarlar.hataIfadesi.isEmpty && !baseAlt.contains(ayarlar.hataIfadesi.lowercased())

        if !ayarlar.captchaIfadesi.isEmpty, alt.contains(ayarlar.captchaIfadesi.lowercased()) {
            return (.hata, "CAPTCHA — sonuç belirlenemez")
        }
        let captcha = ["recaptcha", "hcaptcha", "cf-turnstile", "g-recaptcha",
                       "verify you are human", "verify you are not a robot",
                       "insan olduğunuzu doğrulayın", "robot olmadığınızı doğrulayın"]
        for g in captcha where alt.contains(g) {
            return (.hata, "CAPTCHA (\(g)) — sonuç belirlenemez")
        }

        if !ayarlar.kilitIfadesi.isEmpty, alt.contains(ayarlar.kilitIfadesi.lowercased()) {
            return (.hata, "Kilit sinyali — sonuç belirlenemez")
        }
        let kilit = ["account locked", "hesap kilitli", "too many attempts",
                     "çok fazla deneme", "temporarily blocked", "geçici olarak engellendi"]
        for g in kilit where alt.contains(g) {
            return (.hata, "Kilit (\(g))")
        }

        if !ayarlar.ikiFaktorIfadesi.isEmpty, alt.contains(ayarlar.ikiFaktorIfadesi.lowercased()) {
            return (.basarili, "2FA ekranı — kimlik kabul")
        }
        let iki = ["verification code", "doğrulama kodu", "authenticator app", "two-factor", "2fa code"]
        for g in iki where alt.contains(g) {
            return (.basarili, "2FA ekranı (\(g)) — kimlik kabul")
        }

        if !ayarlar.yogunlukIfadesi.isEmpty, alt.contains(ayarlar.yogunlukIfadesi.lowercased()) {
            return (.hata, "Rate limit")
        }
        let yg = ["rate limit", "too many requests", "slow down", "çok fazla istek"]
        for g in yg where alt.contains(g) {
            return (.hata, "Rate limit (\(g))")
        }

        if basariEtkin, alt.contains(ayarlar.basariIfadesi.lowercased()) {
            return (.basarili, "Başarı ifadesi bulundu")
        }
        if hataEtkin, alt.contains(ayarlar.hataIfadesi.lowercased()) {
            return (.hatali, "Hata ifadesi bulundu")
        }

        if (300..<400).contains(durum), ayarlar.yonlendirmeBasarili {
            return (.basarili, "HTTP \(durum) yönlendirme — başarı sayıldı")
        }
        if !ayarlar.basariCereziAdi.isEmpty {
            for (k, v) in basliklar where k.lowercased() == "set-cookie" && v.contains(ayarlar.basariCereziAdi) {
                return (.basarili, "Başarı çerezi (\(ayarlar.basariCereziAdi))")
            }
        }

        switch durum {
        case 200..<300:
            if let b = baseline, b.uzunluk > 0 {
                // DÜZELTME: Int / Int → Double'a çevrildi
                let fark = abs(govde.utf8.count - b.uzunluk)
                let oran = Double(fark) / Double(max(b.uzunluk, 1))
                if oran > 0.5 {
                    return (.hata, "HTTP \(durum) — baseline'dan %\(Int(oran*100)) farklı (belirsiz)")
                }
            }
            return (.hatali, "HTTP \(durum) — kesin başarı sinyali yok")
        case 401, 403: return (.hatali, "HTTP \(durum) — red")
        default: return (.hata, "HTTP \(durum) — beklenmeyen")
        }
    }
}

// MARK: - SSH

actor BruteSSHKutusu {
    private var client: SSHClient?
    private(set) var zamanAsimiOldu = false
    func ayarla(_ c: SSHClient) async {
        client = c
        if zamanAsimiOldu { try? await c.close() }
    }
    func zamanAsimiIsaretle() async {
        zamanAsimiOldu = true
        if let c = client { try? await c.close() }
    }
}

extension BruteMotor {
    func sshDene(hedefIP: String, port: Int, kullanici: String, sifre: String, zamanAsimiSn: Double) async -> (BruteSonucTuru, String) {
        let kutu = BruteSSHKutusu()
        return await withTaskGroup(of: (BruteSonucTuru, String).self) { g in
            g.addTask {
                do {
                    let c = try await SSHClient.connect(
                        host: hedefIP, port: port,
                        authenticationMethod: .passwordBased(username: kullanici, password: sifre),
                        hostKeyValidator: .acceptAnything(), reconnect: .never)
                    await kutu.ayarla(c)
                    if await kutu.zamanAsimiOldu {
                        return (.zamanAsimi, "Zaman aşımı sonrası — sayılmadı")
                    }
                    try? await c.close()
                    return (.basarili, "SSH girişi başarılı")
                } catch {
                    return self.sshHatasiniSinifla(error)
                }
            }
            g.addTask {
                try? await Task.sleep(nanoseconds: UInt64(zamanAsimiSn * 1_000_000_000))
                await kutu.zamanAsimiIsaretle()
                return (.zamanAsimi, "Zaman aşımı (\(Int(zamanAsimiSn))sn)")
            }
            var s: (BruteSonucTuru, String) = (.hata, "iptal")
            for await r in g { s = r; g.cancelAll(); break }
            return s
        }
    }

    // DÜZELTME: nonisolated — MainActor dışından çağrılabilir
    nonisolated private func sshHatasiniSinifla(_ error: Error) -> (BruteSonucTuru, String) {
        let m = "\(error)".lowercased()
        let engel = ["too many", "max auth", "administratively prohibited", "try again", "rate limit", "service not available"]
        if engel.contains(where: { m.contains($0) }) {
            return (.hata, "Sunucu engelliyor: \(error)")
        }
        let yanlis = ["authentication failed", "all configured authentication methods failed", "permission denied"]
        if yanlis.contains(where: { m.contains($0) }) {
            return (.hatali, "Yanlış kullanıcı/şifre (ham: \(error))")
        }
        return (.hata, hataMesaji(error))
    }
}

// MARK: - BruteSoket (FTP/MySQL, SOCKS5)

final class BruteSoket {
    private let baglanti: NWConnection
    private var arabellek = Data()
    private init(_ c: NWConnection) { baglanti = c }

    static func ac(hedefIP: String, port: Int, proxy: String?, zamanAsimiSn: Double = 6) async throws -> BruteSoket {
        if let proxy = proxy {
            // FTP/MySQL için proxy SOCKS5 olarak yorumlanır (HTTP proxy URLSession tarafında).
            guard let (pIP, pPort) = socks5Ayristir(proxy) else { throw BruteSoketHata.gecersizProxy }
            let c = try await tcpBaglan(ip: pIP, port: pPort, zamanAsimiSn: zamanAsimiSn)
            try await socks5Kur(c, hedefIP: hedefIP, hedefPort: port)
            return BruteSoket(c)
        }
        let c = try await tcpBaglan(ip: hedefIP, port: port, zamanAsimiSn: zamanAsimiSn)
        return BruteSoket(c)
    }
    private static func socks5Ayristir(_ s: String) -> (String, Int)? {
        var m = s.trimmingCharacters(in: .whitespaces)
        if m.lowercased().hasPrefix("socks5://") { m = String(m.dropFirst(9)) }
        let p = m.split(separator: ":")
        guard p.count == 2, let port = Int(p[1]), port > 0, port <= 65535 else { return nil }
        return (String(p[0]), port)
    }
    private static func ipv4Bayt(_ s: String) -> [UInt8]? {
        let p = s.split(separator: "."); guard p.count == 4 else { return nil }
        var o: [UInt8] = []
        for x in p { guard let v = UInt8(x) else { return nil }; o.append(v) }
        return o
    }
    private static func tcpBaglan(ip: String, port: Int, zamanAsimiSn: Double) async throws -> NWConnection {
        guard port > 0, port <= 65535, let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            throw BruteSoketHata.baglanamadi
        }
        let c = NWConnection(host: NWEndpoint.Host(ip), port: nwPort, using: .tcp)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<NWConnection, Error>) in
                let k = NSLock(); var bitti = false
                func bitir(_ islem: () -> Void) {
                    k.lock(); let z = bitti; if !z { bitti = true }; k.unlock()
                    if !z { islem() }
                }
                c.stateUpdateHandler = { d in
                    switch d {
                    case .ready: bitir { cont.resume(returning: c) }
                    case .failed(let e): bitir { cont.resume(throwing: e) }
                    case .cancelled: bitir { cont.resume(throwing: BruteSoketHata.baglanamadi) }
                    default: break
                    }
                }
                c.start(queue: .global())
                DispatchQueue.global().asyncAfter(deadline: .now() + zamanAsimiSn) {
                    bitir { c.cancel(); cont.resume(throwing: BruteSoketHata.tcpZamanAsimi) }
                }
            }
        } onCancel: { c.cancel() }
    }
    private static func socks5Kur(_ c: NWConnection, hedefIP: String, hedefPort: Int) async throws {
        try await yazStatik(c, Data([0x05, 0x01, 0x00]))
        let s = try await okuTamStatik(c, 2)
        guard s.count == 2, s[0] == 0x05, s[1] == 0x00 else { throw BruteSoketHata.proxyReddetti }
        var i = Data([0x05, 0x01, 0x00])
        if let v4 = ipv4Bayt(hedefIP) {
            i.append(0x01); i.append(contentsOf: v4)
        } else {
            i.append(0x03)
            let a = Array(hedefIP.utf8); i.append(UInt8(a.count)); i.append(contentsOf: a)
        }
        i.append(UInt8((hedefPort >> 8) & 0xFF))
        i.append(UInt8(hedefPort & 0xFF))
        try await yazStatik(c, i)
        let y = try await okuTamStatik(c, 4)
        guard y.count == 4, y[1] == 0x00 else { throw BruteSoketHata.proxyReddetti }
        switch y[3] {
        case 0x01: _ = try await okuTamStatik(c, 6)
        case 0x03:
            let u = try await okuTamStatik(c, 1)
            _ = try await okuTamStatik(c, Int(u[0]) + 2)
        case 0x04: _ = try await okuTamStatik(c, 18)
        default: break
        }
    }
    private static func yazStatik(_ c: NWConnection, _ v: Data) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                c.send(content: v, completion: .contentProcessed { hata in
                    if let hata = hata { cont.resume(throwing: hata) } else { cont.resume() }
                })
            }
        } onCancel: { c.cancel() }
    }
    private static func okuParcaStatik(_ c: NWConnection) async throws -> Data {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
                c.receive(minimumIncompleteLength: 1, maximumLength: 16384) { v, _, _, hata in
                    if let hata = hata { cont.resume(throwing: hata); return }
                    guard let v = v, !v.isEmpty else { cont.resume(throwing: BruteSoketHata.bosYanit); return }
                    cont.resume(returning: v)
                }
            }
        } onCancel: { c.cancel() }
    }
    private static func okuTamStatik(_ c: NWConnection, _ n: Int) async throws -> Data {
        var b = Data()
        while b.count < n { b.append(try await okuParcaStatik(c)) }
        return b
    }
    private func okuTam(_ n: Int) async throws -> Data {
        while arabellek.count < n { arabellek.append(try await BruteSoket.okuParcaStatik(baglanti)) }
        let out = Data(arabellek.prefix(n))
        arabellek = Data(arabellek.dropFirst(n))
        return out
    }
    func yaz(_ s: String) async throws {
        try await BruteSoket.yazStatik(baglanti, (s + "\r\n").data(using: .utf8)!)
    }
    func yanitOku() async throws -> String {
        let maks = 64 * 1024
        while true {
            if let m = String(data: arabellek, encoding: .utf8) {
                let p = m.components(separatedBy: "\r\n")
                if p.count >= 2 {
                    let tam = p.dropLast()
                    for (idx, satir) in tam.enumerated() {
                        if satir.count >= 4,
                           satir.prefix(3).allSatisfy({ $0.isNumber }),
                           satir[satir.index(satir.startIndex, offsetBy: 3)] == " " {
                            let sonuc = tam.prefix(idx + 1).joined(separator: "\r\n")
                            let tuk = (sonuc + "\r\n").utf8.count
                            arabellek = Data(arabellek.dropFirst(min(tuk, arabellek.count)))
                            return sonuc
                        }
                    }
                }
            }
            if arabellek.count > maks { throw BruteSoketHata.cokBuyukYanit }
            arabellek.append(try await BruteSoket.okuParcaStatik(baglanti))
        }
    }
    func ilkSatiriOku() async throws -> String {
        let maks = 4096
        while true {
            if let m = String(data: arabellek, encoding: .utf8), let ar = m.range(of: "\n") {
                let s = String(m[..<ar.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let tuk = m.distance(from: m.startIndex, to: ar.upperBound)
                arabellek = Data(arabellek.dropFirst(min(tuk, arabellek.count)))
                return s
            }
            if arabellek.count > maks { throw BruteSoketHata.cokBuyukYanit }
            arabellek.append(try await BruteSoket.okuParcaStatik(baglanti))
        }
    }
    func mysqlYazPaket(_ payload: Data, seq: UInt8) async throws {
        var pkt = Data()
        let len = payload.count
        pkt.append(UInt8(len & 0xFF))
        pkt.append(UInt8((len >> 8) & 0xFF))
        pkt.append(UInt8((len >> 16) & 0xFF))
        pkt.append(seq); pkt.append(payload)
        try await BruteSoket.yazStatik(baglanti, pkt)
    }
    func mysqlOkuPaket() async throws -> Data {
        let h = try await okuTam(4)
        let len = Int(h[0]) | (Int(h[1]) << 8) | (Int(h[2]) << 16)
        if len > 16 * 1024 * 1024 { throw BruteSoketHata.cokBuyukYanit }
        if len == 0 { return Data() }
        return try await okuTam(len)
    }
    func cancel() { baglanti.cancel() }
}

struct BruteBanner: Identifiable {
    let id = UUID()
    let hedef: String
    let port: Int
    let protokol: BruteProtokol
    let banner: String
    let alinanZaman: Date
}

enum BruteBannerAlici {
    static func al(hedefIP: String, port: Int, protokol: BruteProtokol, zamanAsimiSn: Double = 5) async -> BruteBanner? {
        switch protokol {
        case .ssh, .ftp: return await soketBannerAl(hedefIP: hedefIP, port: port, protokol: protokol, zamanAsimiSn: zamanAsimiSn)
        case .mysql: return await mysqlBannerAl(hedefIP: hedefIP, port: port, protokol: protokol, zamanAsimiSn: zamanAsimiSn)
        case .httpBasic, .httpForm: return await httpBannerAl(hedefIP: hedefIP, port: port, protokol: protokol, zamanAsimiSn: zamanAsimiSn)
        }
    }
    private static func soketBannerAl(hedefIP: String, port: Int, protokol: BruteProtokol, zamanAsimiSn: Double) async -> BruteBanner? {
        await BruteZamanAsimi.calistir(zamanAsimiSn, varsayilan: nil) {
            do {
                let b = try await BruteSoket.ac(hedefIP: hedefIP, port: port, proxy: nil, zamanAsimiSn: zamanAsimiSn)
                defer { b.cancel() }
                let s = try await b.ilkSatiriOku()
                return BruteBanner(hedef: hedefIP, port: port, protokol: protokol, banner: s, alinanZaman: Date())
            } catch { return nil }
        }
    }
    private static func mysqlBannerAl(hedefIP: String, port: Int, protokol: BruteProtokol, zamanAsimiSn: Double) async -> BruteBanner? {
        await BruteZamanAsimi.calistir(zamanAsimiSn, varsayilan: nil) {
            do {
                let b = try await BruteSoket.ac(hedefIP: hedefIP, port: port, proxy: nil, zamanAsimiSn: zamanAsimiSn)
                defer { b.cancel() }
                let h = try await b.mysqlOkuPaket()
                guard h.count >= 4, h[0] == 10 else { return nil }
                var j = 1
                while j < h.count && h[j] != 0 { j += 1 }
                let surum = String(data: h[1..<j], encoding: .utf8) ?? ""
                return BruteBanner(hedef: hedefIP, port: port, protokol: protokol, banner: "MySQL \(surum)", alinanZaman: Date())
            } catch { return nil }
        }
    }
    private static func httpBannerAl(hedefIP: String, port: Int, protokol: BruteProtokol, zamanAsimiSn: Double) async -> BruteBanner? {
        let sema = hedefIP.lowercased().hasPrefix("http://") || hedefIP.lowercased().hasPrefix("https://")
            ? hedefIP : "http://\(hedefIP):\(port)"
        guard let url = URL(string: sema) else { return nil }
        var r = URLRequest(url: url); r.httpMethod = "HEAD"; r.timeoutInterval = zamanAsimiSn
        do {
            let (_, y) = try await URLSession.shared.data(for: r)
            guard let h = y as? HTTPURLResponse else { return nil }
            let s = h.value(forHTTPHeaderField: "Server") ?? "Bilinmiyor"
            return BruteBanner(hedef: hedefIP, port: port, protokol: protokol, banner: "HTTP \(h.statusCode) — Server: \(s)", alinanZaman: Date())
        } catch { return nil }
    }
}

@MainActor
final class BruteKuyrukYoneticisi: ObservableObject {
    @Published var siradakiHedefler: [String] = []
    @Published var tamamlananlar: [BruteHedefSonucu] = []
    @Published var suankiHedef: String? = nil
    @Published var kuyrukCalisiyor = false
    private var durdurmaIstegi = false
    private weak var motor: BruteMotor?

    func durdur() { durdurmaIstegi = true; motor?.durdur() }

    func calistir(
        motor: BruteMotor, hedefler: [String], protokol: BruteProtokol, port: Int,
        kullanicilar: [String], sifreler: [String],
        proxyListesi: [String], proxyKullan: Bool, hiz: Int,
        ilkBasarilidaDur: Bool, akilliSiralama: Bool = false, akilliMutasyon: Bool = false
    ) async {
        guard !kuyrukCalisiyor else { return }
        self.motor = motor
        kuyrukCalisiyor = true; durdurmaIstegi = false
        siradakiHedefler = tekille(hedefler); tamamlananlar = []
        for hedef in siradakiHedefler {
            if durdurmaIstegi { break }
            suankiHedef = hedef
            await motor.baslat(
                protokol: protokol, hedefIP: hedef, port: port,
                kullanicilar: kullanicilar, sifreler: sifreler,
                proxyListesi: proxyListesi, proxyKullan: proxyKullan,
                hiz: hiz, ilkBasarilidaDur: ilkBasarilidaDur,
                akilliSiralama: akilliSiralama, akilliMutasyon: akilliMutasyon)
            tamamlananlar.append(BruteHedefSonucu(
                hedef: hedef, bulunanlar: motor.bulunanlar,
                denenen: motor.denenen, toplam: motor.toplam, durum: motor.durum))
            BruteGecmis.kaydet(BruteGecmisKaydi(
                hedef: hedef, protokolHam: protokol.rawValue, tarih: Stamp.now(),
                bulunanlar: motor.bulunanlar, denenen: motor.denenen, toplam: motor.toplam))
        }
        siradakiHedefler = siradakiHedefler.filter { h in !tamamlananlar.contains { $0.hedef == h } }
        suankiHedef = nil; kuyrukCalisiyor = false
    }
    private func tekille(_ l: [String]) -> [String] {
        var g = Set<String>(); var s: [String] = []
        for e in l where !g.contains(e) { g.insert(e); s.append(e) }
        return s
    }
    func ozetMetni() -> String {
        var s = ["# Çoklu Hedef Özeti", "# \(Stamp.now())", ""]
        for x in tamamlananlar {
            s.append("## \(x.hedef)")
            s.append("Durum: \(x.durum)")
            s.append("Bulunan: " + (x.bulunanlar.isEmpty ? "yok" : x.bulunanlar.joined(separator: ", ")))
            s.append("")
        }
        return s.joined(separator: "\n")
    }
}

struct BruteHedefSonucu: Identifiable {
    let id = UUID()
    let hedef: String
    let bulunanlar: [String]
    let denenen: Int
    let toplam: Int
    let durum: String
}

struct BruteDenetimKaydi: Codable, Identifiable {
    var id = UUID()
    let hedef: String
    let protokolHam: String
    let baslangicZamani: String
    var bitisZamani: String?
    var sonuc: String
}

enum BruteDenetimGunlugu {
    private static let anahtar = "brute.denetimGunlugu"
    private static let maks = 200
    @discardableResult
    static func baslangicKaydet(hedef: String, protokol: BruteProtokol) -> UUID {
        let k = BruteDenetimKaydi(hedef: hedef, protokolHam: protokol.rawValue,
            baslangicZamani: Stamp.now(), bitisZamani: nil, sonuc: "Devam ediyor")
        var l = hepsi(); l.insert(k, at: 0)
        if l.count > maks { l = Array(l.prefix(maks)) }
        kaydetListe(l); return k.id
    }
    static func bitisKaydet(id: UUID, sonuc: String) {
        var l = hepsi()
        guard let i = l.firstIndex(where: { $0.id == id }) else { return }
        l[i].bitisZamani = Stamp.now(); l[i].sonuc = sonuc
        kaydetListe(l)
    }
    static func hepsi() -> [BruteDenetimKaydi] {
        guard let v = UserDefaults.standard.data(forKey: anahtar),
              let l = try? JSONDecoder().decode([BruteDenetimKaydi].self, from: v) else { return [] }
        return l
    }
    private static func kaydetListe(_ l: [BruteDenetimKaydi]) {
        guard let v = try? JSONEncoder().encode(l) else { return }
        UserDefaults.standard.set(v, forKey: anahtar)
    }
    static func temizle() { UserDefaults.standard.removeObject(forKey: anahtar) }
    static func metneDonustur() -> String {
        var s = ["# Denetim Günlüğü", "# \(Stamp.now())", ""]
        for k in hepsi() { s.append("- [\(k.baslangicZamani) → \(k.bitisZamani ?? "—")] \(k.hedef) (\(k.protokolHam)) — \(k.sonuc)") }
        return s.joined(separator: "\n")
    }
}

enum BruteTamSifirlama {
    static func calistir() {
        BruteGecmis.tamamenSil()
        BruteDenetimGunlugu.temizle()
        UserDefaults.standard.removeObject(forKey: "brute.sonOturum")
    }
}

enum BruteWordlist {
    static let yayginKullanicilar: [String] = [
        "root", "admin", "administrator", "user", "test", "guest",
        "ubuntu", "pi", "oracle", "postgres", "ftp", "www", "web",
        "service", "support", "backup", "demo", "operator", "deploy",
        "mysql", "wordpress", "shop", "api"
    ]
    static let yayginSifreler: [String] = [
        "123456", "password", "admin", "root", "toor", "12345678",
        "qwerty", "letmein", "welcome", "changeme", "password123",
        "admin123", "test123", "12345", "1234", "1234567890",
        "iloveyou", "abc123", "000000", "trustno1", "guest", "ftp",
        "", "mysql", "pass", "secret", "default"
    ]
    static func protokoleOzelCiftler(_ p: BruteProtokol) -> [(String, String)] {
        switch p {
        case .ssh: return [("root","toor"),("root","root"),("admin","admin"),("pi","raspberry")]
        case .ftp: return [("anonymous",""),("ftp","ftp"),("admin","admin")]
        case .mysql: return [("root",""),("root","root"),("root","toor"),("admin","admin"),("mysql","mysql")]
        case .httpBasic, .httpForm: return [("admin","admin"),("admin","password"),("admin","1234")]
        }
    }
}

enum BruteDosyaOkuyucu {
    static func satirlariOku(url: URL) -> [String] {
        let e = url.startAccessingSecurityScopedResource()
        defer { if e { url.stopAccessingSecurityScopedResource() } }
        guard let v = try? Data(contentsOf: url),
              let m = String(data: v, encoding: .utf8) ?? String(data: v, encoding: .isoLatin1) else { return [] }
        return satirlariAyikla(m)
    }
    static func satirlariAyikla(_ m: String) -> [String] {
        m.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }
    static func eslesmisCiftleriAyristir(_ s: [String]) -> [(String, String)] {
        s.compactMap { satir -> (String, String)? in
            guard let i = satir.firstIndex(of: ":") else { return nil }
            let k = String(satir[..<i]); let p = String(satir[satir.index(after: i)...])
            guard !k.isEmpty else { return nil }
            return (k, p)
        }
    }
    static func birlesikListeMi(_ s: [String]) -> Bool {
        guard !s.isEmpty else { return false }
        return Double(s.filter { $0.contains(":") }.count) / Double(s.count) > 0.6
    }
    static func anahtarDegerSozlugu(_ m: String) -> [String: String] {
        var d: [String: String] = [:]
        for s in satirlariAyikla(m) {
            guard let i = s.firstIndex(of: "=") else { continue }
            let k = String(s[..<i]).trimmingCharacters(in: .whitespaces)
            let v = String(s[s.index(after: i)...]).trimmingCharacters(in: .whitespaces)
            if !k.isEmpty { d[k] = v }
        }
        return d
    }
}

struct BruteKullaniciIstatistik: Identifiable {
    let id = UUID()
    let kullanici: String
    let denenenSifreSayisi: Int
    let hataOrani: Double
    let bulunduMu: Bool
}

extension BruteMotor {
    func kullaniciIstatistikleri() -> [BruteKullaniciIstatistik] {
        Dictionary(grouping: loglar, by: { $0.kullanici }).map { k, s in
            let h = s.filter { $0.tur == .hata || $0.tur == .zamanAsimi }.count
            let o = s.isEmpty ? 0 : Double(h) / Double(s.count)
            let b = s.contains { $0.tur == .basarili }
            return BruteKullaniciIstatistik(kullanici: k, denenenSifreSayisi: s.count, hataOrani: o, bulunduMu: b)
        }.sorted { $0.kullanici < $1.kullanici }
    }
    func supheliKilitliKullanicilar(esikOran: Double = 0.9, minDeneme: Int = 5) -> [String] {
        kullaniciIstatistikleri()
            .filter { $0.denenenSifreSayisi >= minDeneme && $0.hataOrani >= esikOran && !$0.bulunduMu }
            .map { $0.kullanici }
    }
}

extension BruteMotor {
    private func csvKacis(_ s: String) -> String {
        var t = s
        if let f = t.first, ["=", "+", "-", "@"].contains(String(f)) { t = "'" + t }
        if t.contains(",") || t.contains("\"") || t.contains("\n") || t.contains("\r") {
            t = "\"" + t.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return t
    }
    func bulunanlariMetneDonustur(hedef: String, protokol: BruteProtokol) -> String {
        var s = [
            "# Brute-force sonuç raporu",
            "# Hedef: \(hedef) — Protokol: \(protokol.rawValue)",
            "# Oluşturulma: \(Stamp.now())",
            "# Toplam: \(denenen)/\(toplam)", ""
        ]
        if bulunanlar.isEmpty { s.append("Bulunan hesap yok.") }
        else { s.append("Bulunan hesaplar:"); s.append(contentsOf: bulunanlar.map { "  - \($0)" }) }
        return s.joined(separator: "\n")
    }
    func loguCSVDonustur() -> String {
        var s = ["kullanici,sifre,proxy,sonuc,detay"]
        for l in loglar {
            let p = csvKacis(l.proxy ?? ""); let t: String
            switch l.tur {
            case .basarili: t = "basarili"
            case .hatali: t = "hatali"
            case .hata: t = "hata"
            case .zamanAsimi: t = "zaman_asimi"
            }
            s.append("\(csvKacis(l.kullanici)),\(csvKacis(l.sifre)),\(p),\(t),\(csvKacis(l.detay))")
        }
        return s.joined(separator: "\n")
    }
    private func sifreMaskele(_ sifre: String) -> String {
        guard sifre.count > 2 else { return String(repeating: "•", count: max(sifre.count, 1)) }
        return "\(sifre.first!)\(String(repeating: "•", count: sifre.count - 2))\(sifre.last!)"
    }
    func loguCSVDonusturMaskeli() -> String {
        var s = ["kullanici,sifre,proxy,sonuc,detay"]
        for l in loglar {
            let p = csvKacis(l.proxy ?? ""); let t: String
            switch l.tur {
            case .basarili: t = "basarili"
            case .hatali: t = "hatali"
            case .hata: t = "hata"
            case .zamanAsimi: t = "zaman_asimi"
            }
            s.append("\(csvKacis(l.kullanici)),\(csvKacis(sifreMaskele(l.sifre))),\(p),\(t),\(csvKacis(l.detay))")
        }
        return s.joined(separator: "\n")
    }
    func bulunanlariMaskeliMetneDonustur(hedef: String, protokol: BruteProtokol) -> String {
        var s = [
            "# Brute-force raporu (MASKELENMİŞ)",
            "# Hedef: \(hedef) — Protokol: \(protokol.rawValue)",
            "# Oluşturulma: \(Stamp.now())", ""
        ]
        if bulunanlar.isEmpty { s.append("Bulunan hesap yok.") }
        else {
            s.append("Bulunan hesaplar:")
            for b in bulunanlar {
                let p = b.split(separator: ":", maxSplits: 1)
                if p.count == 2 { s.append("  - \(p[0]):\(sifreMaskele(String(p[1])))") }
                else { s.append("  - \(b)") }
            }
        }
        return s.joined(separator: "\n")
    }
    func loguJSONDonustur() -> String {
        struct S: Codable { let kullanici, sifre: String; let proxy: String?; let sonuc, detay: String }
        let l = loglar.map { x -> S in
            let s: String
            switch x.tur {
            case .basarili: s = "basarili"
            case .hatali: s = "hatali"
            case .hata: s = "hata"
            case .zamanAsimi: s = "zaman_asimi"
            }
            return S(kullanici: x.kullanici, sifre: x.sifre, proxy: x.proxy, sonuc: s, detay: x.detay)
        }
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let v = try? e.encode(l), let m = String(data: v, encoding: .utf8) else { return "[]" }
        return m
    }
    func markdownRaporuOlustur(hedef: String, protokol: BruteProtokol, port: Int) -> String {
        var s: [String] = ["# Brute-Force Raporu", ""]
        s.append("- **Hedef:** \(hedef):\(port)")
        s.append("- **Protokol:** \(protokol.rawValue)")
        s.append("- **Tarih:** \(Stamp.now())")
        s.append("- **Durum:** \(durum)")
        s.append("- **Toplam:** \(denenen)/\(toplam)"); s.append("")
        s.append("## Bulunan Hesaplar")
        if bulunanlar.isEmpty { s.append("_Yok._") } else { for b in bulunanlar { s.append("- `\(b)`") } }
        s.append("")
        let sup = supheliKilitliKullanicilar()
        if !sup.isEmpty {
            s.append("## ⚠️ Muhtemelen Kilitli/Hatalı")
            for x in sup { s.append("- `\(x)`") }
            s.append("")
        }
        s.append("## Kullanıcı Bazlı")
        s.append("| Kullanıcı | Denenen | Hata | Bulundu |")
        s.append("|---|---|---|---|")
        for i in kullaniciIstatistikleri() {
            s.append("| \(i.kullanici) | \(i.denenenSifreSayisi) | %\(Int(i.hataOrani*100)) | \(i.bulunduMu ? "✅" : "—") |")
        }
        if let u = uyari { s.append(""); s.append("## Uyarılar"); s.append(u) }
        return s.joined(separator: "\n")
    }
    func metniGeciciDosyayaYaz(_ icerik: String, dosyaAdi: String) -> URL? {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(dosyaAdi)
        do { try icerik.write(to: u, atomically: true, encoding: .utf8); return u } catch { return nil }
    }
    func kalanKombinasyonlar(kullanicilar: [String], sifreler: [String]) -> (kullanicilar: [String], sifreler: [String]) {
        guard denenen > 0, denenen < toplam else { return (kullanicilar, sifreler) }
        let denenmis = Set(loglar.map { $0.kullanici })
        let kalan = kullanicilar.filter { !denenmis.contains($0) || !tamamenDenendiMi($0, sifreler: sifreler) }
        return (kalan.isEmpty ? kullanicilar : kalan, sifreler)
    }
    private func tamamenDenendiMi(_ k: String, sifreler: [String]) -> Bool {
        let b = Set(loglar.filter { $0.kullanici == k }.map { $0.sifre })
        return Set(sifreler).isSubset(of: b)
    }
}

@MainActor
final class BruteIzleyici: ObservableObject {
    @Published private(set) var sonUyari: String? = nil
    @Published private(set) var saniyedeDeneme: Double = 0
    @Published private(set) var engellenmeSeviyesi: Int = 0
    private var iptal: AnyCancellable?
    private var sonDenenen = 0
    private var sonZaman = Date()

    func izlemeyeBasla(_ motor: BruteMotor) {
        sifirla()
        iptal = motor.$loglar.receive(on: DispatchQueue.main).sink { [weak self] l in self?.analizEt(l) }
    }
    func izlemeyiDurdur() { iptal?.cancel(); iptal = nil; sifirla() }
    private func sifirla() { sonUyari = nil; saniyedeDeneme = 0; engellenmeSeviyesi = 0; sonDenenen = 0; sonZaman = Date() }
    private func analizEt(_ l: [BruteLogSatiri]) {
        let s = Date(); let g = s.timeIntervalSince(sonZaman)
        if g > 0.4 { saniyedeDeneme = Double(max(0, l.count - sonDenenen)) / g; sonDenenen = l.count; sonZaman = s }
        let p = l.suffix(15); guard p.count >= 8 else { return }
        let h = p.filter { $0.tur == .hata || $0.tur == .zamanAsimi }.count
        let o = Double(h) / Double(p.count)
        if o >= 0.7 { engellenmeSeviyesi = 2; sonUyari = "Son denemelerin çoğu hata/zaman aşımı — hedef engelliyor olabilir." }
        else if o >= 0.4 { engellenmeSeviyesi = 1; sonUyari = "Hata oranı artıyor, yavaşlat." }
        else { engellenmeSeviyesi = 0; sonUyari = nil }
    }
    func kalanSureTahmini(denenen: Int, toplam: Int) -> String {
        guard saniyedeDeneme > 0, toplam > denenen else { return "—" }
        return BruteSureBicimi.okunabilir(Double(toplam - denenen) / saniyedeDeneme)
    }
}
