// Sources/BruteCekirdek.swift
import Foundation
import Network
import Citadel
import Combine

enum BruteProtokol: String, CaseIterable, Identifiable {
    case ssh = "SSH"
    case ftp = "FTP"
    case httpBasic = "HTTP"
    case httpForm = "HTTP Form"
    var id: String { rawValue }
    var varsayilanPort: Int {
        switch self {
        case .ssh: return 22
        case .ftp: return 21
        case .httpBasic: return 80
        case .httpForm: return 80
        }
    }
}

enum BruteSonucTuru {
    case basarili, hatali, hata, zamanAsimi
}

// DÜZELTİLDİ: tcpZamanAsimi eklendi — TCP bağlantı kurma aşamasındaki zaman
// aşımı artık genel "zamanAsimi"dan ayrı, net bir hata olarak işaretleniyor.
enum BruteSoketHata: Error {
    case baglanamadi, proxyReddetti, zamanAsimi, tcpZamanAsimi, bosYanit, cokBuyukYanit
}

struct BruteLogSatiri: Identifiable {
    let id = UUID()
    let kullanici: String
    let sifre: String
    let proxy: String?
    let tur: BruteSonucTuru
    let detay: String
}

/// HTTP Form (POST login formu) modu için alan adları, başarı/hata tespiti ve CSRF ayarları.
struct BruteFormAyarlar {
    var kullaniciAlani: String = "username"
    var sifreAlani: String = "password"
    var ekAlanlar: [String: String] = [:]
    var hataIfadesi: String = ""
    var basariIfadesi: String = ""
    /// Açıksa her denemeden önce sayfa GET ile çekilip gizli bir CSRF token input'u aranır.
    var otomatikCSRF: Bool = false
    /// CSRF input'unun name="..." içinde aranacak ipucu metni (örn. "csrf", "token", "_token").
    var csrfIpucu: String = "csrf"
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
                return "Yol (/...) belirttin ama http:// veya https:// ile başlamıyor"
            }
            if !h.lowercased().hasPrefix("http://") && !h.lowercased().hasPrefix("https://") {
                return "Not: sadece IP/host girdin — hedef sayfa kökte değilse tam URL (http://ip/yol) gir"
            }
        } else {
            if h.contains("://") { return "\(protokol.rawValue) için adres sadece IP/hostname olmalı" }
        }
        return nil
    }

    /// Çoklu hedef metnini satır satır ayrıştırır, boş satırları eler.
    static func hedefListesiAyristir(_ metin: String) -> [String] {
        metin.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

struct BruteOturum: Codable {
    var hedefIP: String
    var port: String
    var protokolHam: String
    var hiz: Int
    var proxyKullan: Bool

    private static let anahtar = "brute.sonOturum"

    static func kaydet(_ oturum: BruteOturum) {
        guard let veri = try? JSONEncoder().encode(oturum) else { return }
        UserDefaults.standard.set(veri, forKey: anahtar)
    }

    static func yukle() -> BruteOturum? {
        guard let veri = UserDefaults.standard.data(forKey: anahtar) else { return nil }
        return try? JSONDecoder().decode(BruteOturum.self, from: veri)
    }
}

enum BruteSureBicimi {
    static func okunabilir(_ saniye: Double) -> String {
        guard saniye.isFinite, saniye >= 0 else { return "—" }
        let toplamSn = Int(saniye.rounded())
        let dk = toplamSn / 60
        let sn = toplamSn % 60
        if dk > 0 { return "\(dk) dk \(sn) sn" }
        return "\(sn) sn"
    }
}

/// Tüm kombinasyonları rastgele sırayla denemek yerine önce klasik zayıf
/// çiftleri dener; başarı genelde çok daha erken bulunur.
enum BruteSiralama {
    static func akilliSirala(kullanicilar: [String], sifreler: [String], protokol: BruteProtokol) -> [(String, String)] {
        var sonuc: [(String, String)] = []
        var eklenmis = Set<String>()
        let kullaniciSeti = Set(kullanicilar)
        let sifreSeti = Set(sifreler)

        func ekle(_ u: String, _ p: String) {
            guard kullaniciSeti.contains(u), sifreSeti.contains(p) else { return }
            let anahtar = "\(u)\u{1}\(p)"
            guard !eklenmis.contains(anahtar) else { return }
            eklenmis.insert(anahtar)
            sonuc.append((u, p))
        }

        for (u, p) in BruteWordlist.protokoleOzelCiftler(protokol) { ekle(u, p) }
        for u in kullanicilar { ekle(u, u) }
        for u in kullanicilar { for p in BruteWordlist.yaygınSifreler.prefix(5) { ekle(u, p) } }
        for u in kullanicilar { for p in sifreler { ekle(u, p) } }
        return sonuc
    }
}

/// Tamamlanan taramaları cihazda saklar; geçmiş sekmesinde listelemek içindir.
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
    private static let anahtar = "brute.gecmis"
    private static let maksKayit = 30

    static func kaydet(_ kayit: BruteGecmisKaydi) {
        var liste = hepsi()
        liste.insert(kayit, at: 0)
        if liste.count > maksKayit { liste = Array(liste.prefix(maksKayit)) }
        guard let veri = try? JSONEncoder().encode(liste) else { return }
        UserDefaults.standard.set(veri, forKey: anahtar)
    }

    static func hepsi() -> [BruteGecmisKaydi] {
        guard let veri = UserDefaults.standard.data(forKey: anahtar),
              let liste = try? JSONDecoder().decode([BruteGecmisKaydi].self, from: veri) else { return [] }
        return liste
    }

    static func temizle() {
        UserDefaults.standard.removeObject(forKey: anahtar)
    }
}

@MainActor
final class BruteMotor: ObservableObject {
    @Published var calisiyor = false
    @Published var loglar: [BruteLogSatiri] = []
    @Published var bulunanlar: [String] = []
    @Published var denenen = 0
    @Published var toplam = 0
    @Published var durum = "Hazır"
    @Published var uyari: String? = nil

    private var durdurmaIstegi = false
    private let maksDeneme = 20_000
    private let proxyMaksBasarisiz = 3
    private var proxyBasarisizSayisi: [String: Int] = [:]
    private var oluProxyler: Set<String> = []

    func durdur() {
        durdurmaIstegi = true
        durum = "Durduruluyor…"
    }

    private func hizAyari(_ seviye: Int) -> (esZamanli: Int, gecikmeMs: Int, zamanAsimiSn: Double) {
        switch seviye {
        case 1: return (1, 1200, 10)
        case 2: return (2, 700, 8)
        case 3: return (3, 300, 6)
        case 4: return (5, 100, 5)
        default: return (8, 0, 4)
        }
    }

    private func sirasizTekillestir(_ liste: [String]) -> [String] {
        var gorulen = Set<String>()
        var sonuc: [String] = []
        for e in liste where !gorulen.contains(e) {
            gorulen.insert(e)
            sonuc.append(e)
        }
        return sonuc
    }

    func baslat(
        protokol: BruteProtokol,
        hedefIP: String,
        port: Int,
        kullanicilar girdiKullanicilar: [String],
        sifreler girdiSifreler: [String],
        proxyListesi girdiProxyListesi: [String],
        proxyKullan: Bool,
        hiz: Int,
        ilkBasarilidaDur: Bool,
        formAyarlar: BruteFormAyarlar? = nil,
        akilliSiralama: Bool = false
    ) async {
        guard !calisiyor else { return }
        calisiyor = true
        durdurmaIstegi = false
        loglar = []
        bulunanlar = []
        denenen = 0
        uyari = nil
        proxyBasarisizSayisi = [:]
        oluProxyler = []

        let kullanicilar = sirasizTekillestir(girdiKullanicilar)
        let sifreler = sirasizTekillestir(girdiSifreler)
        let proxyListesi = sirasizTekillestir(girdiProxyListesi)

        var denemeler: [(String, String)] = akilliSiralama
            ? BruteSiralama.akilliSirala(kullanicilar: kullanicilar, sifreler: sifreler, protokol: protokol)
            : kullanicilar.flatMap { k in sifreler.map { (k, $0) } }

        if denemeler.count > maksDeneme {
            uyari = "Liste çok büyük (\(denemeler.count) kombinasyon), ilk \(maksDeneme) ile sınırlandı."
            denemeler = Array(denemeler.prefix(maksDeneme))
        }
        toplam = denemeler.count
        durum = "Çalışıyor…"

        BruteOturum.kaydet(BruteOturum(hedefIP: hedefIP, port: "\(port)", protokolHam: protokol.rawValue, hiz: hiz, proxyKullan: proxyKullan))

        let ayar = hizAyari(hiz)
        var proxyIndex = 0

        await withTaskGroup(of: Void.self) { grup in
            var aktif = 0
            var sira = 0
            while sira < denemeler.count {
                if durdurmaIstegi { break }
                if aktif >= ayar.esZamanli {
                    _ = await grup.next()
                    aktif -= 1
                    continue
                }
                let (kullanici, sifre) = denemeler[sira]
                sira += 1

                var proxy: String? = nil
                var atlaGuvenlikIcin = false
                if proxyKullan && protokol == .ftp {
                    if proxyListesi.isEmpty {
                        atlaGuvenlikIcin = true
                    } else {
                        let canliProxyler = proxyListesi.filter { !self.oluProxyler.contains($0) }
                        if canliProxyler.isEmpty {
                            atlaGuvenlikIcin = true
                        } else {
                            proxy = canliProxyler[proxyIndex % canliProxyler.count]
                            proxyIndex += 1
                        }
                    }
                }

                aktif += 1
                grup.addTask { [weak self] in
                    guard let self else { return }
                    if atlaGuvenlikIcin {
                        await self.sonucuIsle(
                            kullanici: kullanici, sifre: sifre,
                            sonuc: (.hata, "Proxy zorunlu ama kullanılabilir proxy yok — atlandı"),
                            proxy: nil, ilkBasarilidaDur: false
                        )
                        return
                    }
                    if ayar.gecikmeMs > 0 {
                        try? await Task.sleep(nanoseconds: UInt64(ayar.gecikmeMs) * 1_000_000)
                    }
                    let sonuc = await self.tekDeneme(
                        protokol: protokol, hedefIP: hedefIP, port: port,
                        kullanici: kullanici, sifre: sifre, proxy: proxy,
                        zamanAsimiSn: ayar.zamanAsimiSn, formAyarlar: formAyarlar
                    )
                    await self.sonucuIsle(kullanici: kullanici, sifre: sifre, sonuc: sonuc, proxy: proxy, ilkBasarilidaDur: ilkBasarilidaDur)
                }
            }
            for await _ in grup {}
        }

        calisiyor = false
        durum = durdurmaIstegi ? "Durduruldu (\(denenen)/\(toplam))" : "Tamamlandı (\(denenen)/\(toplam))"
    }

    private func sonucuIsle(kullanici: String, sifre: String, sonuc: (BruteSonucTuru, String), proxy: String?, ilkBasarilidaDur: Bool) {
        denenen += 1
        loglar.append(BruteLogSatiri(kullanici: kullanici, sifre: sifre, proxy: proxy, tur: sonuc.0, detay: sonuc.1))
        if loglar.count > 500 { loglar.removeFirst(loglar.count - 500) }

        if let proxy = proxy {
            if sonuc.0 == .hata || sonuc.0 == .zamanAsimi {
                let yeni = (proxyBasarisizSayisi[proxy] ?? 0) + 1
                proxyBasarisizSayisi[proxy] = yeni
                if yeni >= proxyMaksBasarisiz { oluProxyler.insert(proxy) }
            } else {
                proxyBasarisizSayisi[proxy] = 0
            }
        }

        if sonuc.0 == .basarili {
            let kayit = "\(kullanici):\(sifre)"
            if !bulunanlar.contains(kayit) { bulunanlar.append(kayit) }
            Haptics.success()
            if ilkBasarilidaDur { durdurmaIstegi = true }
        }
    }

    private func zamanAsimliCalistir(_ saniye: Double, _ islem: @escaping () async -> (BruteSonucTuru, String)) async -> (BruteSonucTuru, String) {
        await withTaskGroup(of: (BruteSonucTuru, String).self) { grup in
            grup.addTask { await islem() }
            grup.addTask {
                try? await Task.sleep(nanoseconds: UInt64(saniye * 1_000_000_000))
                return (.zamanAsimi, "Zaman aşımı (\(Int(saniye))sn)")
            }
            let sonuc = await grup.next()!
            grup.cancelAll()
            return sonuc
        }
    }

    // DÜZELTİLDİ: TCP bağlantı seviyesinde kesin başarısızlık (port kapalı/
    // filtreleniyor) artık tekrar denenmiyor — aynı sonucu vermesi garanti,
    // boşuna ikinci kez zaman aşımı beklemek yerine hemen sıradaki denemeye geçiliyor.
    private func tekrarDenenebilirMi(_ sonuc: (BruteSonucTuru, String)) -> Bool {
        guard sonuc.0 == .hata || sonuc.0 == .zamanAsimi else { return false }
        let kalıcıHataIpuclari = ["TCP bağlantı", "Bağlantı kurulamadı", "reddedildi"]
        return !kalıcıHataIpuclari.contains { sonuc.1.contains($0) }
    }

    private func tekDeneme(protokol: BruteProtokol, hedefIP: String, port: Int, kullanici: String, sifre: String, proxy: String?, zamanAsimiSn: Double, formAyarlar: BruteFormAyarlar?) async -> (BruteSonucTuru, String) {
        func denemeYap() async -> (BruteSonucTuru, String) {
            await zamanAsimliCalistir(zamanAsimiSn) { [weak self] in
                guard let self else { return (.hata, "iptal edildi") }
                switch protokol {
                case .ssh: return await self.sshDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre)
                case .ftp: return await self.ftpDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre, proxy: proxy, zamanAsimiSn: zamanAsimiSn)
                case .httpBasic: return await self.httpBasicDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre)
                case .httpForm: return await self.httpFormDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre, ayarlar: formAyarlar ?? BruteFormAyarlar())
                }
            }
        }
        let ilk = await denemeYap()
        if tekrarDenenebilirMi(ilk) {
            return await denemeYap()
        }
        return ilk
    }

    private func hataMesaji(_ error: Error) -> String {
        if let e = error as? BruteSoketHata {
            switch e {
            case .baglanamadi: return "Bağlantı kurulamadı"
            case .proxyReddetti: return "Proxy isteği reddetti"
            case .zamanAsimi: return "Zaman aşımı"
            case .tcpZamanAsimi: return "TCP bağlantı zaman aşımı — port kapalı veya ağ tarafından filtreleniyor olabilir"
            case .bosYanit: return "Sunucu beklenmedik şekilde bağlantıyı kapattı"
            case .cokBuyukYanit: return "Sunucu çok büyük/anlamsız yanıt gönderdi"
            }
        }
        if let e = error as? NWError {
            switch e {
            case .posix(let kod):
                if kod == .ECONNREFUSED { return "Bağlantı reddedildi (port kapalı olabilir)" }
                if kod == .ETIMEDOUT { return "TCP bağlantı zaman aşımı (port kapalı/filtrelenmiş olabilir)" }
                if kod == .ECONNRESET { return "Bağlantı sıfırlandı" }
                return "Ağ hatası (\(kod))"
            default: return "Ağ hatası: \(e)"
            }
        }
        return "\(error)"
    }

    private func sshDene(hedefIP: String, port: Int, kullanici: String, sifre: String) async -> (BruteSonucTuru, String) {
        do {
            let client = try await SSHClient.connect(
                host: hedefIP,
                port: port,
                authenticationMethod: .passwordBased(username: kullanici, password: sifre),
                hostKeyValidator: .acceptAnything(),
                reconnect: .never
            )
            try? await client.close()
            return (.basarili, "SSH girişi başarılı")
        } catch {
            let msg = "\(error)".lowercased()
            let yanlisSifreIpuclari = ["auth", "denied", "credential", "permission", "unauthorized", "password"]
            if yanlisSifreIpuclari.contains(where: { msg.contains($0) }) {
                return (.hatali, "Yanlış kullanıcı/şifre")
            }
            return (.hata, hataMesaji(error))
        }
    }

    private func ftpDene(hedefIP: String, port: Int, kullanici: String, sifre: String, proxy: String?, zamanAsimiSn: Double) async -> (BruteSonucTuru, String) {
        do {
            let baglanti = try await BruteSoket.ac(hedefIP: hedefIP, port: port, proxy: proxy, zamanAsimiSn: zamanAsimiSn)
            defer { baglanti.cancel() }
            _ = try await baglanti.yanitOku()
            try await baglanti.yaz("USER \(kullanici)")
            let r1 = try await baglanti.yanitOku()

            if r1.hasPrefix("230") {
                return (.basarili, "FTP girişi başarılı (şifresiz kabul: \(r1))")
            }
            if r1.hasPrefix("421") {
                return (.hata, "Sunucu geçici olarak reddetti: \(r1)")
            }
            if r1.hasPrefix("530") {
                return (.hatali, "Kullanıcı reddedildi: \(r1)")
            }
            if r1.hasPrefix("5") {
                return (.hatali, "USER reddedildi: \(r1)")
            }
            if !r1.hasPrefix("3") {
                return (.hata, "Beklenmeyen USER yanıtı: \(r1)")
            }

            try await baglanti.yaz("PASS \(sifre)")
            let r2 = try await baglanti.yanitOku()

            if r2.hasPrefix("230") {
                return (.basarili, "FTP girişi başarılı")
            }
            if r2.hasPrefix("421") {
                return (.hata, "Sunucu geçici olarak reddetti: \(r2)")
            }
            if r2.hasPrefix("530") {
                return (.hatali, "Yanlış şifre: \(r2)")
            }
            if r2.hasPrefix("5") {
                return (.hatali, "PASS reddedildi: \(r2)")
            }
            return (.hata, "Beklenmeyen PASS yanıtı: \(r2)")
        } catch {
            return (.hata, hataMesaji(error))
        }
    }
}

final class BruteSoket {
    private let baglanti: NWConnection
    private init(_ c: NWConnection) { baglanti = c }

    static func ac(hedefIP: String, port: Int, proxy: String?, zamanAsimiSn: Double = 6) async throws -> BruteSoket {
        if let proxy = proxy, let (pIP, pPort) = ayristir(proxy) {
            let c = try await tcpBaglan(ip: pIP, port: pPort, zamanAsimiSn: zamanAsimiSn)
            try await socks5BaglantiKur(c, hedefIP: hedefIP, hedefPort: port)
            return BruteSoket(c)
        } else {
            let c = try await tcpBaglan(ip: hedefIP, port: port, zamanAsimiSn: zamanAsimiSn)
            return BruteSoket(c)
        }
    }

    private static func ayristir(_ s: String) -> (String, Int)? {
        let p = s.split(separator: ":")
        guard p.count == 2, let port = Int(p[1]) else { return nil }
        return (String(p[0]), port)
    }

    private static func ipv4Bayt(_ s: String) -> [UInt8]? {
        let parcalar = s.split(separator: ".")
        guard parcalar.count == 4 else { return nil }
        var sonuc: [UInt8] = []
        for p in parcalar {
            guard let deger = UInt8(p) else { return nil }
            sonuc.append(deger)
        }
        return sonuc
    }

    // DÜZELTİLDİ: bağlantı aşamasındaki zaman aşımı artık .tcpZamanAsimi — "Zaman
    // aşımı (Xsn)" genel mesajıyla karışmıyor, port kapalı/filtreli ihtimalini net söylüyor.
    // Ayrıca geçersiz port UInt16'ya çökmeden önce güvenle reddediliyor.
    private static func tcpBaglan(ip: String, port: Int, zamanAsimiSn: Double) async throws -> NWConnection {
        guard port > 0, port <= 65535, let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            throw BruteSoketHata.baglanamadi
        }
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<NWConnection, Error>) in
            let kilit = NSLock()
            var devam = false
            let c = NWConnection(host: NWEndpoint.Host(ip), port: nwPort, using: .tcp)
            func tekSeferBitir(_ islem: () -> Void) {
                kilit.lock()
                let zatenBitti = devam
                if !zatenBitti { devam = true }
                kilit.unlock()
                if !zatenBitti { islem() }
            }
            c.stateUpdateHandler = { durum in
                switch durum {
                case .ready: tekSeferBitir { cont.resume(returning: c) }
                case .failed(let e): tekSeferBitir { cont.resume(throwing: e) }
                case .cancelled: tekSeferBitir { cont.resume(throwing: BruteSoketHata.baglanamadi) }
                default: break
                }
            }
            c.start(queue: .global())
            DispatchQueue.global().asyncAfter(deadline: .now() + zamanAsimiSn) {
                tekSeferBitir { c.cancel(); cont.resume(throwing: BruteSoketHata.tcpZamanAsimi) }
            }
        }
    }

    private static func socks5BaglantiKur(_ c: NWConnection, hedefIP: String, hedefPort: Int) async throws {
        try await yazStatik(c, Data([0x05, 0x01, 0x00]))
        let secim = try await okuTamSayida(c, 2)
        guard secim.count == 2, secim[0] == 0x05, secim[1] == 0x00 else { throw BruteSoketHata.proxyReddetti }

        var istek = Data([0x05, 0x01, 0x00])
        if let ipv4 = ipv4Bayt(hedefIP) {
            istek.append(0x01)
            istek.append(contentsOf: ipv4)
        } else {
            istek.append(0x03)
            let adresVerisi = Array(hedefIP.utf8)
            istek.append(UInt8(adresVerisi.count))
            istek.append(contentsOf: adresVerisi)
        }
        istek.append(UInt8((hedefPort >> 8) & 0xFF))
        istek.append(UInt8(hedefPort & 0xFF))
        try await yazStatik(c, istek)

        let yanit = try await okuTamSayida(c, 4)
        guard yanit.count == 4, yanit[1] == 0x00 else { throw BruteSoketHata.proxyReddetti }
        switch yanit[3] {
        case 0x01: _ = try await okuTamSayida(c, 4 + 2)
        case 0x03:
            let uzunluk = try await okuTamSayida(c, 1)
            _ = try await okuTamSayida(c, Int(uzunluk[0]) + 2)
        case 0x04: _ = try await okuTamSayida(c, 16 + 2)
        default: break
        }
    }

    private static func yazStatik(_ c: NWConnection, _ veri: Data) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            c.send(content: veri, completion: .contentProcessed { hata in
                if let hata = hata { cont.resume(throwing: hata) } else { cont.resume() }
            })
        }
    }

    private static func okuTamSayida(_ c: NWConnection, _ adet: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            c.receive(minimumIncompleteLength: adet, maximumLength: adet) { veri, _, _, hata in
                if let hata = hata { cont.resume(throwing: hata); return }
                guard let veri = veri, veri.count == adet else { cont.resume(throwing: BruteSoketHata.bosYanit); return }
                cont.resume(returning: veri)
            }
        }
    }

    private static func okuParca(_ c: NWConnection) async throws -> Data {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            c.receive(minimumIncompleteLength: 1, maximumLength: 4096) { veri, _, _, hata in
                if let hata = hata { cont.resume(throwing: hata); return }
                guard let veri = veri, !veri.isEmpty else { cont.resume(throwing: BruteSoketHata.bosYanit); return }
                cont.resume(returning: veri)
            }
        }
    }

    func yaz(_ s: String) async throws {
        try await BruteSoket.yazStatik(baglanti, (s + "\r\n").data(using: .utf8)!)
    }

    func yanitOku() async throws -> String {
        var arabellek = Data()
        let maksBoyut = 64 * 1024
        while true {
            arabellek.append(try await BruteSoket.okuParca(baglanti))
            if arabellek.count > maksBoyut { throw BruteSoketHata.cokBuyukYanit }
            guard let metin = String(data: arabellek, encoding: .utf8) else { continue }
            let satirlar = metin.components(separatedBy: "\r\n").filter { !$0.isEmpty }
            if let son = satirlar.last, son.count >= 4 {
                let kod = son.prefix(3)
                let ayiraç = son[son.index(son.startIndex, offsetBy: 3)]
                if ayiraç == " " && kod.allSatisfy({ $0.isNumber }) {
                    return son
                }
            }
        }
    }

    func cancel() { baglanti.cancel() }
}

// MARK: ════════════════════════════════════════════════════════════════
// MARK: - EKLENTİ BÖLÜMÜ
// MARK: ════════════════════════════════════════════════════════════════

enum BruteWordlist {
    static let yaygınKullanicilar: [String] = [
        "root", "admin", "administrator", "user", "test", "guest",
        "ubuntu", "pi", "oracle", "postgres", "ftp", "www", "web",
        "service", "support", "backup", "demo", "operator", "deploy"
    ]

    static let yaygınSifreler: [String] = [
        "123456", "password", "admin", "root", "toor", "12345678",
        "qwerty", "letmein", "welcome", "changeme", "password123",
        "admin123", "test123", "12345", "1234", "1234567890",
        "iloveyou", "abc123", "000000", "trustno1", "guest", "ftp"
    ]

    static func protokoleOzelCiftler(_ p: BruteProtokol) -> [(String, String)] {
        switch p {
        case .ssh:
            return [("root", "toor"), ("root", "root"), ("admin", "admin"), ("pi", "raspberry")]
        case .ftp:
            return [("anonymous", ""), ("ftp", "ftp"), ("admin", "admin")]
        case .httpBasic, .httpForm:
            return [("admin", "admin"), ("admin", "password")]
        }
    }
}

enum BruteDosyaOkuyucu {
    static func satirlariOku(url: URL) -> [String] {
        let erisimAlindi = url.startAccessingSecurityScopedResource()
        defer { if erisimAlindi { url.stopAccessingSecurityScopedResource() } }
        guard let veri = try? Data(contentsOf: url),
              let metin = String(data: veri, encoding: .utf8) ?? String(data: veri, encoding: .isoLatin1) else {
            return []
        }
        return satirlariAyikla(metin)
    }

    static func satirlariAyikla(_ metin: String) -> [String] {
        metin
            .split(whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
    }

    static func eslesmisCiftleriAyristir(_ satirlar: [String]) -> [(String, String)] {
        satirlar.compactMap { satir -> (String, String)? in
            guard let ayracIndex = satir.firstIndex(of: ":") else { return nil }
            let kullanici = String(satir[satir.startIndex..<ayracIndex])
            let sifre = String(satir[satir.index(after: ayracIndex)...])
            guard !kullanici.isEmpty else { return nil }
            return (kullanici, sifre)
        }
    }

    static func birlesikListeMi(_ satirlar: [String]) -> Bool {
        guard !satirlar.isEmpty else { return false }
        let ikiNoktaliSayisi = satirlar.filter { $0.contains(":") }.count
        return Double(ikiNoktaliSayisi) / Double(satirlar.count) > 0.6
    }

    static func anahtarDegerSozlugu(_ metin: String) -> [String: String] {
        var sozluk: [String: String] = [:]
        for satir in satirlariAyikla(metin) {
            guard let esitIndex = satir.firstIndex(of: "=") else { continue }
            let anahtar = String(satir[satir.startIndex..<esitIndex]).trimmingCharacters(in: .whitespaces)
            let deger = String(satir[satir.index(after: esitIndex)...]).trimmingCharacters(in: .whitespaces)
            if !anahtar.isEmpty { sozluk[anahtar] = deger }
        }
        return sozluk
    }
}

extension BruteMotor {
    func httpBasicDene(hedefIP: String, port: Int, kullanici: String, sifre: String) async -> (BruteSonucTuru, String) {
        let semaIceriyorMu = hedefIP.lowercased().hasPrefix("http://") || hedefIP.lowercased().hasPrefix("https://")
        let temelAdres = semaIceriyorMu ? hedefIP : "http://\(hedefIP):\(port)"
        guard let url = URL(string: temelAdres) else {
            return (.hata, "Geçersiz hedef adres")
        }

        var istek = URLRequest(url: url)
        istek.timeoutInterval = 6
        istek.httpMethod = "GET"
        let kimlikMetni = "\(kullanici):\(sifre)"
        guard let kimlikVerisi = kimlikMetni.data(using: .utf8) else {
            return (.hata, "Kimlik bilgisi kodlanamadı")
        }
        istek.setValue("Basic \(kimlikVerisi.base64EncodedString())", forHTTPHeaderField: "Authorization")

        do {
            let (_, yanit) = try await URLSession.shared.data(for: istek)
            guard let http = yanit as? HTTPURLResponse else {
                return (.hata, "HTTP yanıtı okunamadı")
            }
            switch http.statusCode {
            case 200..<300: return (.basarili, "HTTP \(http.statusCode) — giriş kabul edildi")
            case 401, 403: return (.hatali, "HTTP \(http.statusCode) — reddedildi")
            default: return (.hata, "HTTP \(http.statusCode) — beklenmeyen yanıt")
            }
        } catch {
            return (.hata, "Bağlantı hatası: \(error.localizedDescription)")
        }
    }
}

/// HTTP Form (POST login formu) desteği + opsiyonel CSRF token otomatik yakalama.
/// CSRF regex heuristiktir — her sitenin HTML yapısı farklı olduğundan garanti değildir,
/// çalışmazsa "otomatikCSRF" kapatılıp token manuel olarak "ek alanlar" kısmına girilebilir.
extension BruteMotor {
    func httpFormDene(hedefIP: String, port: Int, kullanici: String, sifre: String, ayarlar: BruteFormAyarlar) async -> (BruteSonucTuru, String) {
        let semaIceriyorMu = hedefIP.lowercased().hasPrefix("http://") || hedefIP.lowercased().hasPrefix("https://")
        let temelAdres = semaIceriyorMu ? hedefIP : "http://\(hedefIP):\(port)"
        guard let url = URL(string: temelAdres) else {
            return (.hata, "Geçersiz hedef adres")
        }

        let oturumAyarlari = URLSessionConfiguration.ephemeral
        if !ayarlar.otomatikCSRF {
            oturumAyarlari.httpCookieStorage = nil
        }
        let oturum = URLSession(configuration: oturumAyarlari)

        var ekAlanlar = ayarlar.ekAlanlar
        if ayarlar.otomatikCSRF {
            if let (anahtar, deger) = await csrfTokenGetir(url: url, oturum: oturum, ipucu: ayarlar.csrfIpucu) {
                ekAlanlar[anahtar] = deger
            }
        }

        var govdeParcalari = [
            "\(ayarlar.kullaniciAlani)=\(formKodla(kullanici))",
            "\(ayarlar.sifreAlani)=\(formKodla(sifre))"
        ]
        for (anahtar, deger) in ekAlanlar {
            govdeParcalari.append("\(formKodla(anahtar))=\(formKodla(deger))")
        }
        let govde = govdeParcalari.joined(separator: "&")

        var istek = URLRequest(url: url)
        istek.httpMethod = "POST"
        istek.timeoutInterval = 6
        istek.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        istek.httpBody = govde.data(using: .utf8)

        do {
            let (veri, yanit) = try await oturum.data(for: istek)
            guard let http = yanit as? HTTPURLResponse else {
                return (.hata, "HTTP yanıtı okunamadı")
            }
            let govdeMetni = String(data: veri, encoding: .utf8) ?? ""

            if !ayarlar.hataIfadesi.isEmpty {
                return govdeMetni.contains(ayarlar.hataIfadesi)
                    ? (.hatali, "HTTP \(http.statusCode) — hata ifadesi bulundu")
                    : (.basarili, "HTTP \(http.statusCode) — hata ifadesi yok")
            }
            if !ayarlar.basariIfadesi.isEmpty {
                return govdeMetni.contains(ayarlar.basariIfadesi)
                    ? (.basarili, "HTTP \(http.statusCode) — başarı ifadesi bulundu")
                    : (.hatali, "HTTP \(http.statusCode) — başarı ifadesi yok")
            }
            switch http.statusCode {
            case 200..<300: return (.basarili, "HTTP \(http.statusCode) — durum koduna göre (zayıf tespit)")
            case 401, 403: return (.hatali, "HTTP \(http.statusCode) — reddedildi")
            default: return (.hata, "HTTP \(http.statusCode) — beklenmeyen yanıt")
            }
        } catch {
            return (.hata, "Bağlantı hatası: \(error.localizedDescription)")
        }
    }

    private func formKodla(_ s: String) -> String {
        var izinliler = CharacterSet.alphanumerics
        izinliler.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: izinliler) ?? s
    }

    /// Sayfayı GET ile çekip name="...ipucu..." içeren gizli input'u regex ile arar,
    /// name/value sırası her iki yönde de denenir.
    private func csrfTokenGetir(url: URL, oturum: URLSession, ipucu: String) async -> (String, String)? {
        var istek = URLRequest(url: url)
        istek.httpMethod = "GET"
        istek.timeoutInterval = 6
        guard let (veri, _) = try? await oturum.data(for: istek),
              let html = String(data: veri, encoding: .utf8) else { return nil }

        let kacanIpucu = NSRegularExpression.escapedPattern(for: ipucu)
        let desen1 = "<input[^>]*name=[\"']([^\"']*\(kacanIpucu)[^\"']*)[\"'][^>]*value=[\"']([^\"']*)[\"']"
        let desen2 = "<input[^>]*value=[\"']([^\"']*)[\"'][^>]*name=[\"']([^\"']*\(kacanIpucu)[^\"']*)[\"']"

        if let eslesme = ilkEslesme(desen1, html) { return (eslesme.0, eslesme.1) }
        if let eslesme = ilkEslesme(desen2, html) { return (eslesme.1, eslesme.0) }
        return nil
    }

    private func ilkEslesme(_ desen: String, _ metin: String) -> (String, String)? {
        guard let regex = try? NSRegularExpression(pattern: desen, options: .caseInsensitive) else { return nil }
        let aralik = NSRange(metin.startIndex..., in: metin)
        guard let sonuc = regex.firstMatch(in: metin, range: aralik), sonuc.numberOfRanges >= 3,
              let r1 = Range(sonuc.range(at: 1), in: metin), let r2 = Range(sonuc.range(at: 2), in: metin) else { return nil }
        return (String(metin[r1]), String(metin[r2]))
    }
}

extension BruteMotor {
    func bulunanlariMetneDonustur(hedef: String, protokol: BruteProtokol) -> String {
        var satirlar = [
            "# Brute-force sonuç raporu",
            "# Hedef: \(hedef) — Protokol: \(protokol.rawValue)",
            "# Oluşturulma: \(Stamp.now())",
            "# Toplam deneme: \(denenen)/\(toplam)",
            ""
        ]
        if bulunanlar.isEmpty {
            satirlar.append("Bulunan hesap yok.")
        } else {
            satirlar.append("Bulunan hesaplar:")
            satirlar.append(contentsOf: bulunanlar.map { "  - \($0)" })
        }
        return satirlar.joined(separator: "\n")
    }

    func loguCSVDonustur() -> String {
        var satirlar = ["kullanici,sifre,proxy,sonuc,detay"]
        for l in loglar {
            let proxyMetin = l.proxy ?? ""
            let turMetin: String
            switch l.tur {
            case .basarili: turMetin = "basarili"
            case .hatali: turMetin = "hatali"
            case .hata: turMetin = "hata"
            case .zamanAsimi: turMetin = "zaman_asimi"
            }
            let guvenliDetay = l.detay
                .replacingOccurrences(of: ",", with: ";")
                .replacingOccurrences(of: "\n", with: " ")
            satirlar.append("\(l.kullanici),\(l.sifre),\(proxyMetin),\(turMetin),\(guvenliDetay)")
        }
        return satirlar.joined(separator: "\n")
    }

    func loguJSONDonustur() -> String {
        struct Satir: Codable {
            let kullanici: String
            let sifre: String
            let proxy: String?
            let sonuc: String
            let detay: String
        }
        let satirlar = loglar.map { l -> Satir in
            let s: String
            switch l.tur {
            case .basarili: s = "basarili"
            case .hatali: s = "hatali"
            case .hata: s = "hata"
            case .zamanAsimi: s = "zaman_asimi"
            }
            return Satir(kullanici: l.kullanici, sifre: l.sifre, proxy: l.proxy, sonuc: s, detay: l.detay)
        }
        let kodlayici = JSONEncoder()
        kodlayici.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let veri = try? kodlayici.encode(satirlar), let metin = String(data: veri, encoding: .utf8) else { return "[]" }
        return metin
    }

    func metniGeciciDosyayaYaz(_ icerik: String, dosyaAdi: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(dosyaAdi)
        do {
            try icerik.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    func kalanKombinasyonlar(kullanicilar: [String], sifreler: [String]) -> (kullanicilar: [String], sifreler: [String]) {
        guard denenen > 0, denenen < toplam else { return (kullanicilar, sifreler) }
        let denenmisKullanicilar = Set(loglar.map { $0.kullanici })
        let kalanKullanicilar = kullanicilar.filter { !denenmisKullanicilar.contains($0) || !tamamenDenendiMi($0, sifreler: sifreler) }
        return (kalanKullanicilar.isEmpty ? kullanicilar : kalanKullanicilar, sifreler)
    }

    private func tamamenDenendiMi(_ kullanici: String, sifreler: [String]) -> Bool {
        let buKullanicininDenemeleri = Set(loglar.filter { $0.kullanici == kullanici }.map { $0.sifre })
        return Set(sifreler).isSubset(of: buKullanicininDenemeleri)
    }
}

@MainActor
final class BruteIzleyici: ObservableObject {
    @Published private(set) var sonUyari: String? = nil
    @Published private(set) var saniyedeDeneme: Double = 0
    @Published private(set) var engellenmeSeviyesi: Int = 0

    private var iptal: AnyCancellable?
    private var sonDenenenSayisi = 0
    private var sonOlcumZamani = Date()

    func izlemeyeBasla(_ motor: BruteMotor) {
        sıfirla()
        iptal = motor.$loglar
            .receive(on: DispatchQueue.main)
            .sink { [weak self] loglar in
                self?.analizEt(loglar)
            }
    }

    func izlemeyiDurdur() {
        iptal?.cancel()
        iptal = nil
        sıfirla()
    }

    private func sıfirla() {
        sonUyari = nil
        saniyedeDeneme = 0
        engellenmeSeviyesi = 0
        sonDenenenSayisi = 0
        sonOlcumZamani = Date()
    }

    private func analizEt(_ loglar: [BruteLogSatiri]) {
        let simdi = Date()
        let gecenSure = simdi.timeIntervalSince(sonOlcumZamani)
        if gecenSure > 0.4 {
            let delta = max(0, loglar.count - sonDenenenSayisi)
            saniyedeDeneme = Double(delta) / gecenSure
            sonDenenenSayisi = loglar.count
            sonOlcumZamani = simdi
        }

        let pencere = loglar.suffix(15)
        guard pencere.count >= 8 else { return }
        let hataSayisi = pencere.filter { $0.tur == .hata || $0.tur == .zamanAsimi }.count
        let oran = Double(hataSayisi) / Double(pencere.count)

        if oran >= 0.7 {
            engellenmeSeviyesi = 2
            sonUyari = "Son denemelerin çoğu hata/zaman aşımı veriyor — hedef muhtemelen engelliyor. Durdur veya hızı düşür."
        } else if oran >= 0.4 {
            engellenmeSeviyesi = 1
            sonUyari = "Hata oranı artıyor. Bir kademe yavaşlatmanı öneririm."
        } else {
            engellenmeSeviyesi = 0
            sonUyari = nil
        }
    }

    func kalanSureTahmini(denenen: Int, toplam: Int) -> String {
        guard saniyedeDeneme > 0, toplam > denenen else { return "—" }
        return BruteSureBicimi.okunabilir(Double(toplam - denenen) / saniyedeDeneme)
    }
}
