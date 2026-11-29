// Sources/BTCekirdek.swift
import Foundation
import CoreBluetooth
import UserNotifications

enum BTSiralama: String, CaseIterable, Identifiable {
    case sinyal = "Sinyal"
    case ad = "Ad"
    case ilk = "İlk görülme"
    case son = "Son görülme"
    case uretici = "Üretici"
    var id: String { rawValue }
}

struct BTOlay: Identifiable {
    let id = UUID()
    let zaman: Date
    let metin: String
}

enum BTYazmaFormat: String, CaseIterable, Identifiable {
    case metin = "Metin"
    case hex = "Hex"
    var id: String { rawValue }
}

struct BTYazmaGecmisKaydi: Identifiable {
    let id = UUID()
    let zaman: Date
    var cihazAdi: String
    var servis: CBUUID
    var karakteristik: CBUUID
    var gonderilenHex: String
    var sonuc: String
    var dogrulama: String?
    var ciddi: Bool
}

struct BTKomutSablonu: Identifiable {
    let id = UUID()
    let ad: String
    let servis: CBUUID
    let karakteristik: CBUUID
    let hex: String
    let aciklama: String
    let ciddi: Bool
}

struct BTCihaz: Identifiable {
    let id: UUID
    var ad: String?
    var rssi: Int
    var rssiYumusak: Double
    var sonGorulme: Date
    var ilkGorulme: Date
    var gorulmeSayisi: Int
    var baglanabilir: Bool
    var ureticiKodu: UInt16?
    var txGucu: Int?
    var advertisementData: [String: Any]
    var izleyiciUyarisi: String?
    var servisTurleri: [String]
}

struct BTKarakteristik: Identifiable {
    let id: CBUUID
    var ad: String
    var ozellikler: String
    var deger: String?
    var durum: String
    var okunabilir: Bool
    var bildirimli: Bool
    var yazilabilir: Bool
    var dinleniyor: Bool
    var guncelleme: Date?
    var sonYazmaDurumu: String?
    var sonYazilanHex: String?
}

struct BTServis: Identifiable {
    let id: CBUUID
    var ad: String
    var karakteristikler: [BTKarakteristik]
}

struct BTServisOzet {
    var acikServis: Int = 0
    var toplamKarakteristik: Int = 0
    var yazilabilirKarakteristik: Int = 0
    var bildirimliKarakteristik: Int = 0
    var pil: String?
    var cihazBilgisi: [(String, String)] = []
}

struct BTIstatistik {
    var toplam = 0
    var baglanabilir = 0
    var izleyici = 0
    var favori = 0
    var enYakin: BTCihaz?
    var ortalamaRSSI: Double?
    var uretici: [(String, Int)] = []
}

struct BTOturumCihaz: Codable, Identifiable {
    var id: String
    var ad: String?
    var izleyici: Bool
    var enGucluRSSI: Int
}

struct BTOturum: Codable, Identifiable {
    var id: UUID
    var baslangic: Date
    var bitis: Date
    var cihazlar: [BTOturumCihaz]
}

struct BTGizlilik {
    var puan: Int
    var satirlar: [(String, String)]
    var sinif: String {
        if puan >= 70 { return "iyi" }
        if puan >= 40 { return "orta" }
        return "zayıf"
    }
}

final class BTTarayici: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate, UNUserNotificationCenterDelegate {
    @Published var cihazlar: [BTCihaz] = []
    @Published var durum: String = "Başlatılmadı"
    @Published var taramaAcik: Bool = false

    @Published var baglananPeripheral: CBPeripheral?
    @Published var baglantiDurumu: String = ""
    @Published var baglantiRSSI: Int?
    @Published var servisler: [BTServis] = []

    @Published var ureticiAdlari: [UInt16: String] = [:]
    @Published var ureticiListeDurumu: String = "Üretici listesi yükleniyor"

    @Published var favoriler: Set<UUID> = []
    @Published var olaylar: [BTOlay] = []

    @Published var etiketler: [UUID: String] = [:]
    @Published var tanidiklar: Set<UUID> = []
    @Published var oturumlar: [BTOturum] = []

    @Published var aramaMetni: String = ""
    @Published var sadeceBaglanabilir: Bool = false
    @Published var sadeceIzleyici: Bool = false
    @Published var sadeceFavori: Bool = false
    @Published var minRSSI: Double = -100
    @Published var siralama: BTSiralama = .sinyal

    // Yalnızca favorilere, keşfedildiklerinde otomatik bağlanma
    @Published var otomatikBaglanmaAcik: Bool = false {
        didSet { UserDefaults.standard.set(otomatikBaglanmaAcik, forKey: "otomatikBaglanmaAcik") }
    }
    @Published var otomatikDurum: [UUID: String] = [:]
    private var otomatikPeripheraller: [UUID: CBPeripheral] = [:]
    private var otomatikDenemeZamani: [UUID: Date] = [:]
    private let otomatikDenemeAraligi: TimeInterval = 15

    // Yazma (GATT)
    @Published var yazmaGecmisi: [BTYazmaGecmisKaydi] = []
    @Published var topluDenemeCalisiyor: Bool = false
    @Published var topluDenemeIlerleme: String = ""
    private var yazmaBekleyenID: [String: UUID] = [:]
    private var dogrulamaBekleyenHex: [String: String] = [:]

    static let komutSablonlari: [BTKomutSablonu] = [
        BTKomutSablonu(ad: "Find Me - Uyarıyı kapat", servis: CBUUID(string: "1802"), karakteristik: CBUUID(string: "2A06"), hex: "00", aciklama: "Immediate Alert Service: uyarıyı kapat (Bluetooth SIG standart)", ciddi: false),
        BTKomutSablonu(ad: "Find Me - Hafif uyarı", servis: CBUUID(string: "1802"), karakteristik: CBUUID(string: "2A06"), hex: "01", aciklama: "Immediate Alert Service: hafif seviye (SIG standart)", ciddi: false),
        BTKomutSablonu(ad: "Find Me - Yüksek uyarı", servis: CBUUID(string: "1802"), karakteristik: CBUUID(string: "2A06"), hex: "02", aciklama: "Immediate Alert Service: yüksek seviye, bazı cihazlarda ses/titreşim tetikler (SIG standart)", ciddi: false),
        BTKomutSablonu(ad: "Link Loss - Uyarı yok", servis: CBUUID(string: "1803"), karakteristik: CBUUID(string: "2A06"), hex: "00", aciklama: "Link Loss Service: bağlantı koptuğunda uyarı verme (SIG standart)", ciddi: false),
        BTKomutSablonu(ad: "Link Loss - Yüksek uyarı", servis: CBUUID(string: "1803"), karakteristik: CBUUID(string: "2A06"), hex: "02", aciklama: "Link Loss Service: bağlantı koptuğunda yüksek seviyeli uyarı (SIG standart)", ciddi: false),
        BTKomutSablonu(ad: "Kalp atışı - enerji sıfırla", servis: CBUUID(string: "180D"), karakteristik: CBUUID(string: "2A39"), hex: "01", aciklama: "Heart Rate Control Point: toplam enerji harcamasını sıfırla (SIG standart)", ciddi: false),
        BTKomutSablonu(ad: "Cihaz adı 'Test' yap", servis: CBUUID(string: "1800"), karakteristik: CBUUID(string: "2A00"), hex: "54 65 73 74", aciklama: "Device Name yazma denemesi; çoğu cihazda salt-okunurdur, reddedilebilir", ciddi: true)
    ]

    // Detayı açık cihaz listeden silinmez
    var acikDetayID: UUID?

    // Ortam yoğunluğu (10 sn'de bir canlı cihaz sayısı)
    private(set) var yogunluk: [Int] = []

    private var manager: CBCentralManager!
    private var tablo: [UUID: BTCihaz] = [:]
    private var peripheralTablo: [UUID: CBPeripheral] = [:]
    private var rssiGecmisiTablo: [UUID: [(Date, Int)]] = [:]
    private var kayipBildirildi: [UUID: Bool] = [:]
    private var izleyiciBildirildi: Set<UUID> = []
    private var yeniBildirildi: Set<UUID> = []
    private var takipBildirildi: Set<UUID> = []
    private var anomaliBildirildi: Set<UUID> = []
    private var sonAnomaliBildirimi = Date.distantPast
    private var favoriAdlari: [String: String] = [:]

    // Oturum geçmişi
    private var aktifOturum: BTOturum?
    private var aktifCihazlar: [UUID: BTOturumCihaz] = [:]
    private var gecmisSayac: [String: Int] = [:]
    private let maksOturum = 10
    private let maksOturumCihaz = 300
    private let takipEsikOturum = 2

    // Sahte paket / klon
    private var veriImza: [String: [UUID: Date]] = [:]
    private var klonImza: [String: [UUID: Date]] = [:]
    private var sahteSuphe: [UUID: Int] = [:]
    private var klonSuphe: [UUID: Int] = [:]
    private var sahteBildirilen: Set<String> = []
    private var klonBildirilen: Set<String> = []
    private let sahtePencere: TimeInterval = 10
    private let klonPencere: TimeInterval = 60
    private let anomaliEsik = -50

    private var saniyeTimer: Timer?
    private var kontrolTimer: Timer?
    private var sayac = 0
    private var taramaBaslangic: Date?
    private var bildirimIzniIstendi = false

    private var hedefCihazID: UUID?
    private var denemeSayisi = 0
    private let maksDeneme = 3
    private var sonDenemeZamani = Date.distantPast
    private var zamanAsimi: DispatchWorkItem?

    private let ureticiListeURL = "https://bitbucket.org/bluetooth-SIG/public/raw/main/assigned_numbers/company_identifiers/company_identifiers.yaml"

    private static let yerlesikUreticiler: [UInt16: String] = [
        0x004C: "Apple, Inc.", 0x0006: "Microsoft", 0x0075: "Samsung Electronics Co. Ltd.",
        0x00E0: "Google", 0x0059: "Nordic Semiconductor ASA", 0x0087: "Garmin International, Inc.",
        0x02E5: "Espressif Incorporated", 0x012D: "Sony Corporation", 0x009E: "Bose Corporation",
        0x0030: "ST Microelectronics"
    ]

    private static let bilinenServisler: [String: String] = [
        "1800": "Genel Erişim", "1801": "Genel Öznitelik", "1802": "Acil Uyarı",
        "1803": "Bağlantı Kaybı", "1804": "Verici Gücü", "1805": "Güncel Zaman",
        "1808": "Glikoz", "1809": "Sağlık Termometresi", "180A": "Cihaz Bilgisi",
        "180D": "Kalp Atışı", "180E": "Telefon Uyarı Durumu", "180F": "Pil Servisi",
        "1810": "Kan Basıncı", "1811": "Uyarı Bildirimi", "1812": "HID",
        "1813": "Tarama Parametreleri", "1814": "Koşu Hızı/Kadansı", "1815": "Otomasyon G/Ç",
        "1816": "Bisiklet Hızı/Kadansı", "1818": "Bisiklet Gücü", "1819": "Konum ve Navigasyon",
        "181A": "Çevresel Sensör", "181B": "Vücut Kompozisyonu", "181D": "Tartı",
        "1820": "İnternet Protokol Desteği", "1821": "İç Mekan Konumlama",
        "1822": "Nabız Oksimetre", "1823": "HTTP Proxy", "1826": "Fitness Makinesi",
        "FD6F": "Maruziyet Bildirimi", "FEAA": "Eddystone", "FEED": "Tile", "FD84": "Tile"
    ]

    private static let bilinenKarakteristikler: [String: String] = [
        "2A00": "Cihaz Adı", "2A01": "Görünüm", "2A04": "Tercih Edilen Bağlantı Parametreleri",
        "2A05": "Servis Değişti", "2A19": "Pil Seviyesi", "2A23": "Sistem ID",
        "2A24": "Model Numarası", "2A25": "Seri Numarası", "2A26": "Firmware Sürümü",
        "2A27": "Donanım Sürümü", "2A28": "Yazılım Sürümü", "2A29": "Üretici Adı",
        "2A2A": "IEEE Sertifika Verisi", "2A37": "Kalp Atışı Ölçümü", "2A38": "Vücut Sensör Konumu",
        "2A39": "Kalp Atışı Kontrol Noktası", "2A06": "Uyarı Seviyesi",
        "2A50": "PnP ID", "2A6E": "Sıcaklık", "2A6F": "Nem"
    ]

    override init() {
        super.init()
        manager = CBCentralManager(delegate: self, queue: nil)
        otomatikBaglanmaAcik = UserDefaults.standard.bool(forKey: "otomatikBaglanmaAcik")
        if let kayitli = UserDefaults.standard.array(forKey: "favoriCihazlar") as? [String] {
            favoriler = Set(kayitli.compactMap { UUID(uuidString: $0) })
        }
        if let s = UserDefaults.standard.dictionary(forKey: "favoriAdlari") as? [String: String] {
            favoriAdlari = s
        }
        if let et = UserDefaults.standard.dictionary(forKey: "cihazEtiketleri") as? [String: String] {
            etiketler = Dictionary(uniqueKeysWithValues: et.compactMap { k, v in UUID(uuidString: k).map { ($0, v) } })
        }
        if let t = UserDefaults.standard.array(forKey: "tanidikCihazlar") as? [String] {
            tanidiklar = Set(t.compactMap { UUID(uuidString: $0) })
        }
        if let d = UserDefaults.standard.data(forKey: "taramaOturumlari"),
           let o = try? JSONDecoder().decode([BTOturum].self, from: d) {
            oturumlar = o
        }
        gecmisSayaciniGuncelle()
        ureticiListesiniYukle()
        saniyeTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.saniyelikGuncelle()
        }
        kontrolTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            self?.periyodikKontrol()
        }
    }

    deinit {
        saniyeTimer?.invalidate()
        kontrolTimer?.invalidate()
    }

    // MARK: - Etiket

    func etiketAyarla(_ id: UUID, _ metin: String) {
        let t = metin.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty {
            etiketler[id] = nil
        } else {
            etiketler[id] = t
        }
        let kayit = Dictionary(uniqueKeysWithValues: etiketler.map { ($0.key.uuidString, $0.value) })
        UserDefaults.standard.set(kayit, forKey: "cihazEtiketleri")
    }

    func gorunenAd(_ c: BTCihaz) -> String {
        etiketler[c.id] ?? c.ad ?? "Adsız cihaz"
    }

    // MARK: - Tanıdık / Yeni

    func tanidikMi(_ id: UUID) -> Bool {
        tanidiklar.contains(id)
    }

    func tanidikIsaretle(_ id: UUID) {
        tanidiklar.insert(id)
        tanidikKaydet()
        olayEkle("Tanıdık işaretlendi: \(adBul(id))")
    }

    func tanidikKaldir(_ id: UUID) {
        tanidiklar.remove(id)
        tanidikKaydet()
        olayEkle("Tanıdıktan çıkarıldı: \(adBul(id))")
    }

    private func tanidikKaydet() {
        UserDefaults.standard.set(tanidiklar.map { $0.uuidString }, forKey: "tanidikCihazlar")
    }

    private func adBul(_ id: UUID) -> String {
        if let c = tablo[id] { return gorunenAd(c) }
        return etiketler[id] ?? "Adsız cihaz"
    }

    // MARK: - Oturum geçmişi

    private func oturumBaslat() {
        aktifOturum = BTOturum(id: UUID(), baslangic: Date(), bitis: Date(), cihazlar: [])
        aktifCihazlar = [:]
    }

    private func oturumKaydet(bitti: Bool) {
        guard var o = aktifOturum else { return }
        o.bitis = Date()
        o.cihazlar = Array(aktifCihazlar.values.sorted { $0.enGucluRSSI > $1.enGucluRSSI }.prefix(maksOturumCihaz))
        aktifOturum = bitti ? nil : o
        if o.cihazlar.isEmpty {
            oturumlar.removeAll { $0.id == o.id }
        } else if let i = oturumlar.firstIndex(where: { $0.id == o.id }) {
            oturumlar[i] = o
        } else {
            oturumlar.insert(o, at: 0)
        }
        if oturumlar.count > maksOturum {
            oturumlar.removeLast(oturumlar.count - maksOturum)
        }
        oturumlariYaz()
        gecmisSayaciniGuncelle()
        if bitti && !o.cihazlar.isEmpty {
            olayEkle("Oturum kaydedildi: \(o.cihazlar.count) cihaz")
        }
    }

    private func oturumlariYaz() {
        if let d = try? JSONEncoder().encode(oturumlar) {
            UserDefaults.standard.set(d, forKey: "taramaOturumlari")
        }
    }

    private func gecmisSayaciniGuncelle() {
        var s: [String: Int] = [:]
        let aktifID = aktifOturum?.id
        for o in oturumlar where o.id != aktifID {
            for c in o.cihazlar {
                s[c.id, default: 0] += 1
            }
        }
        gecmisSayac = s
    }

    func gecmisiTemizle() {
        oturumlar.removeAll()
        oturumlariYaz()
        gecmisSayaciniGuncelle()
        olayEkle("Oturum geçmişi temizlendi")
    }

    func gecmisOturumSayisi(_ id: UUID) -> Int {
        gecmisSayac[id.uuidString] ?? 0
    }

    func oturumFarki(eski: BTOturum, yeni: BTOturum) -> (gelen: [BTOturumCihaz], giden: [BTOturumCihaz]) {
        let e = Set(eski.cihazlar.map { $0.id })
        let y = Set(yeni.cihazlar.map { $0.id })
        let gelen = yeni.cihazlar.filter { !e.contains($0.id) }
        let giden = eski.cihazlar.filter { !y.contains($0.id) }
        return (gelen, giden)
    }

    func oturumCihazAdi(_ oc: BTOturumCihaz) -> String {
        if let u = UUID(uuidString: oc.id), let et = etiketler[u] { return et }
        return oc.ad ?? "Adsız cihaz"
    }

    // MARK: - Uyarılar (takip / sahte / klon)

    func takipSuphesi(_ c: BTCihaz) -> Bool {
        c.izleyiciUyarisi != nil && !tanidiklar.contains(c.id) && gecmisOturumSayisi(c.id) >= takipEsikOturum
    }

    func kirmiziUyarilar(_ c: BTCihaz) -> [String] {
        var l: [String] = []
        if takipSuphesi(c) {
            l.append("Takip ediyor olabilir: \(gecmisOturumSayisi(c.id)) önceki oturumda da görüldü")
        }
        if let n = sahteSuphe[c.id] {
            l.append("Sahte paket olabilir: aynı reklam verisi \(n) farklı kimlikle geldi")
        }
        if let n = klonSuphe[c.id] {
            l.append("Klon olabilir: aynı ad/üretici/servis \(n) farklı kimlikle görünüyor")
        }
        return l
    }

    static func veriImzasi(_ reklam: [String: Any]) -> String? {
        var parca: [String] = []
        if let d = reklam[CBAdvertisementDataManufacturerDataKey] as? Data, d.count >= 4 {
            parca.append("M:" + hex(d))
        }
        if let sd = reklam[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
            for (k, v) in sd.sorted(by: { $0.key.uuidString < $1.key.uuidString }) where v.count >= 4 {
                parca.append("S:\(k.uuidString):" + hex(v))
            }
        }
        return parca.isEmpty ? nil : parca.joined(separator: "|")
    }

    static func klonImzasi(ad: String?, kod: UInt16?, reklam: [String: Any]) -> String? {
        guard let ad = ad, !ad.isEmpty else { return nil }
        let k = kod.map { String(format: "%04X", $0) } ?? "-"
        let s = ((reklam[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? [])
            .map { $0.uuidString }.sorted().joined(separator: ",")
        return "\(ad)|\(k)|\(s)"
    }

    static func imzaEkle(_ t: inout [String: [UUID: Date]], _ imza: String, _ id: UUID, _ simdi: Date, _ pencere: TimeInterval) -> [UUID] {
        var k = (t[imza] ?? [:]).filter { simdi.timeIntervalSince($0.value) < pencere }
        k[id] = simdi
        t[imza] = k
        return Array(k.keys)
    }

    static func imzaTemizle(_ t: [String: [UUID: Date]], _ simdi: Date, _ sure: TimeInterval) -> [String: [UUID: Date]] {
        var y: [String: [UUID: Date]] = [:]
        for (k, v) in t {
            let f = v.filter { simdi.timeIntervalSince($0.value) < sure }
            if !f.isEmpty { y[k] = f }
        }
        return y
    }

    // MARK: - Gizlilik skoru (tahmini)

    func gizlilikSkoru(_ c: BTCihaz) -> BTGizlilik {
        var p = 100
        var s: [(String, String)] = []
        let a = c.advertisementData

        if a[CBAdvertisementDataLocalNameKey] as? String != nil {
            p -= 30
            s.append(("Ad yayını", "evet, adını yayıyor (−30)"))
        } else {
            s.append(("Ad yayını", "hayır"))
        }

        let n = gecmisOturumSayisi(c.id)
        if n >= 1 {
            p -= 30
            s.append(("Kimlik", "sabit görünüyor, \(n) önceki oturumda aynı kimlik (tahmini, −30)"))
        } else if oturumlar.filter({ $0.id != aktifOturum?.id }).isEmpty {
            s.append(("Kimlik", "veri yok (önceki oturum yok, tahmin edilemedi)"))
        } else {
            s.append(("Kimlik", "değişken olabilir, önceki oturumlarda görülmedi (tahmini)"))
        }

        let veriVar = a[CBAdvertisementDataManufacturerDataKey] != nil || a[CBAdvertisementDataServiceDataKey] != nil
        let cozulen = BTCozumleyici.etiketler(a)
        if !cozulen.isEmpty {
            p -= 25
            s.append(("Reklam verisi", "çözülebildi, şifresiz görünüyor (−25)"))
        } else if veriVar {
            s.append(("Reklam verisi", "çözülemedi (şifreli veya bilinmeyen format)"))
        } else {
            s.append(("Reklam verisi", "veri yok (reklamda veri yok)"))
        }

        if c.baglanabilir {
            p -= 15
            s.append(("Bağlantı", "bağlantı kabul ediyor (−15)"))
        } else {
            s.append(("Bağlantı", "bağlantı kabul etmiyor"))
        }
        return BTGizlilik(puan: max(p, 0), satirlar: s)
    }

    // MARK: - Liste (filtre, sıralama, istatistik)

    var filtreliCihazlar: [BTCihaz] {
        let q = aramaMetni.trimmingCharacters(in: .whitespaces).lowercased()
        var l = cihazlar.filter { (c: BTCihaz) -> Bool in
            if sadeceBaglanabilir && !c.baglanabilir { return false }
            if sadeceIzleyici && c.izleyiciUyarisi == nil { return false }
            if sadeceFavori && !favoriler.contains(c.id) { return false }
            if c.rssiYumusak < minRSSI { return false }
            if !q.isEmpty {
                let hepsi = [c.ad ?? "", etiketler[c.id] ?? "", ureticiMetni(c), c.id.uuidString, c.servisTurleri.joined(separator: " ")]
                    .joined(separator: " ").lowercased()
                if !hepsi.contains(q) { return false }
            }
            return true
        }
        switch siralama {
        case .sinyal:
            l.sort { $0.rssiYumusak > $1.rssiYumusak }
        case .ad:
            l.sort { gorunenAd($0).lowercased() < gorunenAd($1).lowercased() }
        case .ilk:
            l.sort { $0.ilkGorulme < $1.ilkGorulme }
        case .son:
            l.sort { $0.sonGorulme > $1.sonGorulme }
        case .uretici:
            l.sort { (ureticiAdi($0.ureticiKodu) ?? "~").lowercased() < (ureticiAdi($1.ureticiKodu) ?? "~").lowercased() }
        }
        return l
    }

    var istatistik: BTIstatistik {
        var s = BTIstatistik()
        s.toplam = cihazlar.count
        s.baglanabilir = cihazlar.filter { $0.baglanabilir }.count
        s.izleyici = cihazlar.filter { $0.izleyiciUyarisi != nil }.count
        s.favori = cihazlar.filter { favoriler.contains($0.id) }.count
        s.enYakin = cihazlar.max(by: { $0.rssiYumusak < $1.rssiYumusak })
        if !cihazlar.isEmpty {
            s.ortalamaRSSI = cihazlar.map { $0.rssiYumusak }.reduce(0, +) / Double(cihazlar.count)
        }
        var sayaclar: [String: Int] = [:]
        for c in cihazlar {
            var ad = "veri yok (reklamda üretici verisi yok)"
            if let kod = c.ureticiKodu {
                if kod == 0x0000 {
                    ad = "veri yok (üretici kodu güvenilmez)"
                } else {
                    ad = ureticiAdi(kod) ?? String(format: "0x%04X (listede yok)", kod)
                }
            }
            sayaclar[ad, default: 0] += 1
        }
        s.uretici = sayaclar.sorted { $0.value > $1.value }.prefix(8).map { ($0.key, $0.value) }
        return s
    }

    func cihazBul(_ id: UUID) -> BTCihaz? {
        tablo[id]
    }

    func listeyiTemizle() {
        tablo.removeAll()
        peripheralTablo.removeAll()
        rssiGecmisiTablo.removeAll()
        veriImza.removeAll()
        klonImza.removeAll()
        sahteSuphe.removeAll()
        klonSuphe.removeAll()
        cihazlar = []
        if taramaAcik { taramaBaslangic = Date() }
        olayEkle("Liste temizlendi")
    }

    func gunluguTemizle() {
        olaylar.removeAll()
    }

    // MARK: - Tarama

    func taramayaBasla() {
        guard manager.state == .poweredOn else {
            durum = bluetoothDurumMetni(manager.state)
            return
        }
        bildirimIzniIste()
        if aktifOturum != nil { oturumKaydet(bitti: true) }
        yeniBildirildi.removeAll()
        takipBildirildi.removeAll()
        anomaliBildirildi.removeAll()
        yogunluk = []
        oturumBaslat()
        manager.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        taramaAcik = true
        taramaBaslangic = Date()
        durum = "Taranıyor"
        olayEkle("Tarama başladı")
    }

    func taramayiDurdur() {
        manager.stopScan()
        taramaAcik = false
        cihazlar = Array(tablo.values)
        durum = "Durduruldu"
        oturumKaydet(bitti: true)
        olayEkle("Tarama durdu")
    }

    private func saniyelikGuncelle() {
        sayac += 1
        if sayac % 2 == 0, let p = baglananPeripheral, p.state == .connected {
            p.readRSSI()
        }
        guard taramaAcik else { return }
        cihazlar = Array(tablo.values)
        if sayac % 10 == 0 {
            let simdi = Date()
            let n = tablo.values.filter { simdi.timeIntervalSince($0.sonGorulme) < 60 }.count
            yogunluk.append(n)
            if yogunluk.count > 180 { yogunluk.removeFirst(yogunluk.count - 180) }
        }
    }

    // MARK: - Bağlantı (manuel, detay ekranı)

    func baglan(_ cihaz: BTCihaz) {
        guard let p = peripheralTablo[cihaz.id] else {
            baglantiDurumu = "veri yok (cihaz bulunamadı, tekrar tara)"
            return
        }
        if let eski = baglananPeripheral, eski.identifier != p.identifier {
            manager.cancelPeripheralConnection(eski)
        }
        zamanAsimi?.cancel()
        hedefCihazID = cihaz.id
        denemeSayisi = 0
        sonDenemeZamani = Date.distantPast
        p.delegate = self
        baglananPeripheral = p
        servisler = []
        baglantiRSSI = nil
        if p.state == .connected {
            baglantiDurumu = "Bağlandı, servisler aranıyor"
            p.discoverServices(nil)
            p.readRSSI()
            return
        }
        baglantiDurumu = "Bağlanıyor"
        olayEkle("Bağlanılıyor: \(gorunenAd(cihaz))")
        baglantiBaslat(p)
    }

    func baglantiyiKes() {
        hedefCihazID = nil
        denemeSayisi = 0
        zamanAsimi?.cancel()
        guard let p = baglananPeripheral else { return }
        baglananPeripheral = nil
        servisler = []
        baglantiRSSI = nil
        baglantiDurumu = "Bağlantı kesildi"
        manager.cancelPeripheralConnection(p)
    }

    private func baglantiBaslat(_ p: CBPeripheral) {
        zamanAsimi?.cancel()
        manager.connect(p, options: nil)
        let is_ = DispatchWorkItem { [weak self] in
            guard let self = self,
                  self.hedefCihazID == p.identifier,
                  p.state != .connected else { return }
            self.manager.cancelPeripheralConnection(p)
            self.yenidenDene(p, sebep: "Zaman aşımı")
        }
        zamanAsimi = is_
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: is_)
    }

    private func yenidenDene(_ p: CBPeripheral, sebep: String) {
        zamanAsimi?.cancel()
        guard hedefCihazID == p.identifier else {
            baglantiDurumu = sebep
            baglananPeripheral = nil
            return
        }
        if Date().timeIntervalSince(sonDenemeZamani) < 1.0 { return }
        sonDenemeZamani = Date()
        guard denemeSayisi < maksDeneme else {
            baglantiDurumu = "\(sebep) (\(maksDeneme) deneme başarısız)"
            olayEkle("Bağlantı kurulamadı: \(sebep)")
            hedefCihazID = nil
            baglananPeripheral = nil
            return
        }
        denemeSayisi += 1
        baglantiDurumu = "\(sebep), yeniden bağlanılıyor (\(denemeSayisi)/\(maksDeneme))"
        let bekle = Double(denemeSayisi) * 2
        DispatchQueue.main.asyncAfter(deadline: .now() + bekle) { [weak self] in
            guard let self = self,
                  self.hedefCihazID == p.identifier,
                  p.state != .connected,
                  self.manager.state == .poweredOn else { return }
            p.delegate = self
            self.baglantiBaslat(p)
        }
    }

    // MARK: - Otomatik bağlanma (yalnızca favoriler)

    private func otomatikBaglanmayiDene(id: UUID, peripheral: CBPeripheral, cihaz: BTCihaz) {
        guard otomatikBaglanmaAcik, favoriler.contains(id), cihaz.baglanabilir, hedefCihazID != id else { return }
        if peripheral.state == .connected {
            if otomatikDurum[id] != "BAĞLANDI" {
                otomatikDurum[id] = "BAĞLANDI"
            }
            return
        }
        if otomatikPeripheraller[id] != nil { return }
        if let son = otomatikDenemeZamani[id], Date().timeIntervalSince(son) < otomatikDenemeAraligi { return }
        otomatikDenemeZamani[id] = Date()
        otomatikPeripheraller[id] = peripheral
        otomatikDurum[id] = "Bağlanıyor"
        peripheral.delegate = self
        manager.connect(peripheral, options: nil)
    }

    // MARK: - Değer okuma / dinleme

    func degerleriYenile() {
        guard let p = baglananPeripheral, p.state == .connected else { return }
        for s in p.services ?? [] {
            for c in s.characteristics ?? [] where c.properties.contains(.read) {
                p.readValue(for: c)
            }
        }
    }

    func dinlemeDegistir(servis: CBUUID, karakteristik: CBUUID) {
        guard let p = baglananPeripheral,
              let c = karakteristikBul(servis, karakteristik) else { return }
        p.setNotifyValue(!c.isNotifying, for: c)
    }

    private func karakteristikBul(_ sID: CBUUID, _ kID: CBUUID) -> CBCharacteristic? {
        let servis = baglananPeripheral?.services?.first(where: { $0.uuid == sID })
        return servis?.characteristics?.first(where: { $0.uuid == kID })
    }

    private func indeksler(_ c: CBCharacteristic) -> (Int, Int)? {
        guard let s = c.service,
              let si = servisler.firstIndex(where: { $0.id == s.uuid }),
              let ki = servisler[si].karakteristikler.firstIndex(where: { $0.id == c.uuid }) else { return nil }
        return (si, ki)
    }

    private func guncelMi(_ p: CBPeripheral) -> Bool {
        baglananPeripheral?.identifier == p.identifier
    }

    // MARK: - Servis özeti (GATT yüzeyi)

    var servisOzeti: BTServisOzet {
        var o = BTServisOzet()
        o.acikServis = servisler.count
        for s in servisler {
            for k in s.karakteristikler {
                o.toplamKarakteristik += 1
                if k.yazilabilir { o.yazilabilirKarakteristik += 1 }
                if k.bildirimli { o.bildirimliKarakteristik += 1 }
                let uid = k.id.uuidString.uppercased()
                if uid == "2A19", let d = k.deger {
                    o.pil = d
                }
                if ["2A24", "2A25", "2A26", "2A27", "2A28", "2A29"].contains(uid), let d = k.deger {
                    o.cihazBilgisi.append((k.ad, d))
                }
            }
        }
        return o
    }

    // MARK: - Yazma (GATT)

    static func hexCoz(_ girdi: String) -> Data? {
        let temiz = girdi.uppercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "0X", with: "")
        guard !temiz.isEmpty, temiz.count % 2 == 0 else { return nil }
        var veri = Data()
        var i = temiz.startIndex
        while i < temiz.endIndex {
            let j = temiz.index(i, offsetBy: 2)
            guard let b = UInt8(temiz[i..<j], radix: 16) else { return nil }
            veri.append(b)
            i = j
        }
        return veri
    }

    func karakteristikCiddiMi(_ uuid: CBUUID) -> Bool {
        !BTTarayici.bilinenKarakteristikler.keys.contains(uuid.uuidString.uppercased())
    }

    func uygulanabilirSablonlar(servisID: CBUUID, karakteristikID: CBUUID) -> [BTKomutSablonu] {
        BTTarayici.komutSablonlari.filter { $0.servis == servisID && $0.karakteristik == karakteristikID }
    }

    private func yazmaSonucGuncelle(anahtar: String, sonuc: String, dogrulama: String? = nil) {
        if let id = yazmaBekleyenID[anahtar], let i = yazmaGecmisi.firstIndex(where: { $0.id == id }) {
            yazmaGecmisi[i].sonuc = sonuc
            if let d = dogrulama { yazmaGecmisi[i].dogrulama = d }
        }
        let parcalar = anahtar.components(separatedBy: "|")
        guard parcalar.count == 2 else { return }
        let sUUID = CBUUID(string: parcalar[0])
        let kUUID = CBUUID(string: parcalar[1])
        if let si = servisler.firstIndex(where: { $0.id == sUUID }),
           let ki = servisler[si].karakteristikler.firstIndex(where: { $0.id == kUUID }) {
            servisler[si].karakteristikler[ki].sonYazmaDurumu = sonuc
        }
    }

    func yaz(servisID: CBUUID, karakteristikID: CBUUID, girdi: String, format: BTYazmaFormat, dogrulamaIstenen: Bool) {
        guard let p = baglananPeripheral, p.state == .connected,
              let servis = p.services?.first(where: { $0.uuid == servisID }),
              let karak = servis.characteristics?.first(where: { $0.uuid == karakteristikID }) else {
            olayEkle("Yazma başarısız: karakteristik bulunamadı")
            return
        }
        let veri: Data?
        switch format {
        case .hex:
            veri = BTTarayici.hexCoz(girdi)
        case .metin:
            veri = girdi.data(using: .utf8)
        }
        guard let gonderilecek = veri, !gonderilecek.isEmpty else {
            olayEkle("Yazma başarısız: geçersiz girdi")
            return
        }
        let hexMetin = BTTarayici.hex(gonderilecek)
        let anahtar = "\(servisID.uuidString)|\(karakteristikID.uuidString)"
        let ciddi = karakteristikCiddiMi(karakteristikID)
        let kayit = BTYazmaGecmisKaydi(zaman: Date(), cihazAdi: adBul(p.identifier), servis: servisID, karakteristik: karakteristikID, gonderilenHex: hexMetin, sonuc: "Yazılıyor", dogrulama: nil, ciddi: ciddi)
        yazmaGecmisi.insert(kayit, at: 0)
        if yazmaGecmisi.count > 300 { yazmaGecmisi.removeLast(yazmaGecmisi.count - 300) }
        yazmaBekleyenID[anahtar] = kayit.id

        if let idx = indeksler(karak) {
            servisler[idx.0].karakteristikler[idx.1].sonYazmaDurumu = "Yazılıyor"
            servisler[idx.0].karakteristikler[idx.1].sonYazilanHex = hexMetin
        }

        let yazmaTipi: CBCharacteristicWriteType = karak.properties.contains(.write) ? .withResponse : .withoutResponse
        p.writeValue(gonderilecek, for: karak, type: yazmaTipi)
        olayEkle("Yazma gönderildi: \(hexMetin) → \(BTTarayici.karakteristikAdi(karakteristikID))")

        if yazmaTipi == .withoutResponse {
            yazmaSonucGuncelle(anahtar: anahtar, sonuc: "Gönderildi (yanıt beklenmiyor)")
            if dogrulamaIstenen {
                dogrulamaBekleyenHex[anahtar] = hexMetin
                if karak.properties.contains(.read) {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                        guard let self = self, self.guncelMi(p) else { return }
                        p.readValue(for: karak)
                    }
                } else {
                    yazmaSonucGuncelle(anahtar: anahtar, sonuc: "Gönderildi (yanıt beklenmiyor)", dogrulama: "veri yok (karakteristik okunamıyor, doğrulanamadı)")
                    dogrulamaBekleyenHex[anahtar] = nil
                }
            }
        } else if dogrulamaIstenen {
            dogrulamaBekleyenHex[anahtar] = hexMetin
        }
    }

    func topluYazmaDenemesi() {
        guard let p = baglananPeripheral, p.state == .connected else { return }
        let hedefler = servisler.flatMap { s in s.karakteristikler.filter { $0.yazilabilir }.map { (s.id, $0.id) } }
        guard !hedefler.isEmpty else {
            olayEkle("Toplu deneme: yazılabilir karakteristik yok")
            return
        }
        topluDenemeCalisiyor = true
        topluDenemeIlerleme = "0/\(hedefler.count)"
        olayEkle("Toplu yazma denemesi başladı: \(hedefler.count) karakteristik")
        for (i, hedef) in hedefler.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 1.2) { [weak self] in
                guard let self = self, self.baglananPeripheral?.identifier == p.identifier, p.state == .connected else { return }
                self.yaz(servisID: hedef.0, karakteristikID: hedef.1, girdi: "00", format: .hex, dogrulamaIstenen: true)
                self.topluDenemeIlerleme = "\(i + 1)/\(hedefler.count)"
                if i == hedefler.count - 1 {
                    self.topluDenemeCalisiyor = false
                    self.olayEkle("Toplu yazma denemesi bitti")
                }
            }
        }
    }

    func paketDizisiGonder(servisID: CBUUID, karakteristikID: CBUUID, hexListesi: [String], araMs: Int) {
        guard !hexListesi.isEmpty else { return }
        olayEkle("Paket dizisi gönderiliyor: \(hexListesi.count) paket")
        for (i, hex) in hexListesi.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i * araMs) / 1000.0) { [weak self] in
                self?.yaz(servisID: servisID, karakteristikID: karakteristikID, girdi: hex, format: .hex, dogrulamaIstenen: false)
            }
        }
    }

    // MARK: - Central delegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        durum = bluetoothDurumMetni(central.state)
        if central.state != .poweredOn {
            if aktifOturum != nil { oturumKaydet(bitti: true) }
            taramaAcik = false
            if baglananPeripheral != nil {
                baglantiDurumu = "Bağlantı kesildi: \(bluetoothDurumMetni(central.state))"
                baglananPeripheral = nil
                servisler = []
                hedefCihazID = nil
            }
            otomatikPeripheraller.removeAll()
            otomatikDurum.removeAll()
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let r = RSSI.intValue
        if r == 127 { return } // 127 = RSSI okunamadı
        let simdi = Date()
        let id = peripheral.identifier
        let eski = tablo[id]

        // Paketler parça parça gelir, önceki alanlar korunur
        var birlesik: [String: Any] = eski?.advertisementData ?? [:]
        for (anahtar, deger) in advertisementData {
            if anahtar == CBAdvertisementDataServiceDataKey,
               let yeniVeri = deger as? [CBUUID: Data],
               let eskiVeri = birlesik[anahtar] as? [CBUUID: Data] {
                birlesik[anahtar] = eskiVeri.merging(yeniVeri) { _, y in y }
            } else {
                birlesik[anahtar] = deger
            }
        }

        let baglanabilir = (birlesik[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        let ad = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? eski?.ad
        let kod = BTTarayici.ureticiKoduOku(birlesik)
        let tx = (birlesik[CBAdvertisementDataTxPowerLevelKey] as? NSNumber)?.intValue

        var yumusak = Double(r)
        if let e = eski, simdi.timeIntervalSince(e.sonGorulme) < 30 {
            yumusak = e.rssiYumusak * 0.7 + Double(r) * 0.3
        }

        var g = rssiGecmisiTablo[id] ?? []
        if g.isEmpty || simdi.timeIntervalSince(g[g.count - 1].0) >= 1 {
            g.append((simdi, r))
            if g.count > 60 { g.removeFirst(g.count - 60) }
            rssiGecmisiTablo[id] = g
        }

        let paketUyarisi = BTTarayici.izleyiciKontrol(
            ureticiKodu: BTTarayici.ureticiKoduOku(advertisementData),
            reklam: advertisementData)
        let uyari = paketUyarisi ?? eski?.izleyiciUyarisi
        let yeni = BTCihaz(id: id,
                           ad: ad,
                           rssi: r,
                           rssiYumusak: yumusak,
                           sonGorulme: simdi,
                           ilkGorulme: eski?.ilkGorulme ?? simdi,
                           gorulmeSayisi: (eski?.gorulmeSayisi ?? 0) + 1,
                           baglanabilir: baglanabilir,
                           ureticiKodu: kod,
                           txGucu: tx,
                           advertisementData: birlesik,
                           izleyiciUyarisi: uyari,
                           servisTurleri: BTTarayici.servisTurleriOku(birlesik))
        tablo[id] = yeni
        peripheralTablo[id] = peripheral

        // Oturum kaydı
        if aktifOturum != nil {
            var oc = aktifCihazlar[id] ?? BTOturumCihaz(id: id.uuidString, ad: nil, izleyici: false, enGucluRSSI: r)
            if let a = ad { oc.ad = a }
            if uyari != nil { oc.izleyici = true }
            oc.enGucluRSSI = max(oc.enGucluRSSI, r)
            aktifCihazlar[id] = oc
        }

        // Tanıdık olmayan cihaz bu oturumda ilk kez görüldüyse günlüğe yaz
        if !tanidiklar.contains(id) && !yeniBildirildi.contains(id) {
            yeniBildirildi.insert(id)
            olayEkle("Yeni cihaz: \(gorunenAd(yeni)) (\(id.uuidString.prefix(8)))")
        }

        // Anomali: tanıdık olmayan, çok güçlü sinyalli cihaz aniden belirdi
        if eski == nil, !tanidiklar.contains(id), r > anomaliEsik,
           let bas = taramaBaslangic, simdi.timeIntervalSince(bas) > 30,
           !anomaliBildirildi.contains(id) {
            anomaliBildirildi.insert(id)
            olayEkle("Anomali: güçlü sinyalli yeni cihaz aniden belirdi — \(gorunenAd(yeni)) (\(r) dBm)")
            if simdi.timeIntervalSince(sonAnomaliBildirimi) > 30 {
                sonAnomaliBildirimi = simdi
                bildirimGonder(baslik: "Yakında yeni cihaz", govde: "\(gorunenAd(yeni)) aniden belirdi (\(r) dBm, kesin değil)")
            }
        }

        // Sahte paket: aynı reklam verisi kısa sürede farklı kimlikle
        if let vi = BTTarayici.veriImzasi(advertisementData) {
            let ids = BTTarayici.imzaEkle(&veriImza, vi, id, simdi, sahtePencere)
            if ids.count >= 2 {
                for u in ids { sahteSuphe[u] = max(sahteSuphe[u] ?? 0, ids.count) }
                if !sahteBildirilen.contains(vi) {
                    if sahteBildirilen.count > 500 { sahteBildirilen.removeAll() }
                    sahteBildirilen.insert(vi)
                    olayEkle("Sahte paket olabilir: aynı reklam verisi \(ids.count) farklı kimlikle — \(gorunenAd(yeni))")
                }
            }
        }

        // Klon: aynı ad + üretici + servis farklı kimliklerle
        if let ki = BTTarayici.klonImzasi(ad: ad, kod: kod, reklam: birlesik) {
            let ids = BTTarayici.imzaEkle(&klonImza, ki, id, simdi, klonPencere)
            if ids.count >= 2 {
                for u in ids { klonSuphe[u] = max(klonSuphe[u] ?? 0, ids.count) }
                if !klonBildirilen.contains(ki) {
                    if klonBildirilen.count > 500 { klonBildirilen.removeAll() }
                    klonBildirilen.insert(ki)
                    olayEkle("Klon olabilir: \(ad ?? "Adsız cihaz") \(ids.count) farklı kimlikle görünüyor")
                }
            }
        }

        if let u = uyari, eski?.izleyiciUyarisi == nil {
            olayEkle("\(u) — \(ad ?? "Adsız cihaz")")
        }

        otomatikBaglanmayiDene(id: id, peripheral: peripheral, cihaz: yeni)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        if otomatikPeripheraller[peripheral.identifier] != nil {
            otomatikDurum[peripheral.identifier] = "BAĞLANDI"
            olayEkle("Otomatik bağlandı (favori): \(adBul(peripheral.identifier))")
            return
        }
        guard hedefCihazID == peripheral.identifier else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        zamanAsimi?.cancel()
        denemeSayisi = 0
        baglananPeripheral = peripheral
        baglantiDurumu = "Bağlandı, servisler aranıyor"
        olayEkle("Bağlandı: \(peripheral.name ?? "Adsız cihaz")")
        peripheral.discoverServices(nil)
        peripheral.readRSSI()
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        if otomatikPeripheraller[peripheral.identifier] != nil {
            otomatikPeripheraller[peripheral.identifier] = nil
            otomatikDurum[peripheral.identifier] = "Başarısız: \(error?.localizedDescription ?? "bilinmeyen hata")"
            return
        }
        guard guncelMi(peripheral) else { return }
        yenidenDene(peripheral, sebep: "Bağlanamadı: \(error?.localizedDescription ?? "bilinmeyen hata")")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if otomatikPeripheraller[peripheral.identifier] != nil {
            otomatikPeripheraller[peripheral.identifier] = nil
            otomatikDurum[peripheral.identifier] = nil
            return
        }
        guard guncelMi(peripheral) else { return }
        servisler = []
        baglantiRSSI = nil
        dogrulamaBekleyenHex.removeAll()
        yenidenDene(peripheral, sebep: error != nil ? "Bağlantı koptu" : "Bağlantı kesildi")
    }

    // MARK: - Peripheral delegate

    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard guncelMi(peripheral) else { return }
        if error == nil { baglantiRSSI = RSSI.intValue }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard guncelMi(peripheral) else { return }
        guard error == nil, let services = peripheral.services else {
            baglantiDurumu = "Servis okunamadı"
            return
        }
        servisler = services.map { BTServis(id: $0.uuid, ad: BTTarayici.servisAdi($0.uuid), karakteristikler: []) }
        baglantiDurumu = services.isEmpty ? "Servis yok" : "Bağlandı"
        for s in services {
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard guncelMi(peripheral) else { return }
        guard error == nil, let chars = service.characteristics else {
            baglantiDurumu = "Karakteristik okunamadı (\(service.uuid.uuidString))"
            return
        }
        let yeni = chars.map { c -> BTKarakteristik in
            let okunabilir = c.properties.contains(.read)
            let bildirimli = c.properties.contains(.notify) || c.properties.contains(.indicate)
            let yazilabilir = c.properties.contains(.write) || c.properties.contains(.writeWithoutResponse)
            var durum = "okunuyor"
            if !okunabilir {
                durum = bildirimli ? "okunamaz (yalnız bildirim)" : "okunamaz (okuma özelliği yok)"
            }
            return BTKarakteristik(id: c.uuid,
                                   ad: BTTarayici.karakteristikAdi(c.uuid),
                                   ozellikler: BTTarayici.ozellikMetni(c.properties),
                                   deger: nil,
                                   durum: durum,
                                   okunabilir: okunabilir,
                                   bildirimli: bildirimli,
                                   yazilabilir: yazilabilir,
                                   dinleniyor: c.isNotifying,
                                   guncelleme: nil,
                                   sonYazmaDurumu: nil,
                                   sonYazilanHex: nil)
        }
        if let idx = servisler.firstIndex(where: { $0.id == service.uuid }) {
            servisler[idx].karakteristikler = yeni
        }
        for c in chars where c.properties.contains(.read) {
            peripheral.readValue(for: c)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard guncelMi(peripheral), let idx = indeksler(characteristic) else { return }
        let si = idx.0
        let ki = idx.1
        if let error = error {
            servisler[si].karakteristikler[ki].durum = BTTarayici.hataMetni(error)
            servisler[si].karakteristikler[ki].deger = nil
            return
        }
        guard let data = characteristic.value, !data.isEmpty else {
            servisler[si].karakteristikler[ki].durum = "veri yok (boş değer)"
            return
        }
        servisler[si].karakteristikler[ki].deger = degerCoz(characteristic.uuid, data)
        servisler[si].karakteristikler[ki].durum = "ok"
        servisler[si].karakteristikler[ki].guncelleme = Date()

        if let sID = characteristic.service?.uuid {
            let anahtar = "\(sID.uuidString)|\(characteristic.uuid.uuidString)"
            if let beklenenHex = dogrulamaBekleyenHex[anahtar] {
                dogrulamaBekleyenHex[anahtar] = nil
                let okunanHex = BTTarayici.hex(data)
                let mevcutSonuc = yazmaBekleyenID[anahtar].flatMap { id in yazmaGecmisi.first(where: { $0.id == id })?.sonuc } ?? "Yazıldı"
                let dogrulamaSonuc = (okunanHex == beklenenHex) ? "Doğrulandı (değer eşleşiyor)" : "Yazıldı ama okunan değer farklı: \(okunanHex)"
                yazmaSonucGuncelle(anahtar: anahtar, sonuc: mevcutSonuc, dogrulama: dogrulamaSonuc)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard guncelMi(peripheral) else { return }
        guard let s = characteristic.service else { return }
        let anahtar = "\(s.uuid.uuidString)|\(characteristic.uuid.uuidString)"
        if let error = error {
            yazmaSonucGuncelle(anahtar: anahtar, sonuc: "Hata: \(BTTarayici.hataMetni(error))")
            olayEkle("Yazma başarısız: \(BTTarayici.hataMetni(error))")
            dogrulamaBekleyenHex[anahtar] = nil
            return
        }
        yazmaSonucGuncelle(anahtar: anahtar, sonuc: "Yazıldı")
        olayEkle("Yazıldı: \(BTTarayici.karakteristikAdi(characteristic.uuid))")
        if dogrulamaBekleyenHex[anahtar] != nil {
            if characteristic.properties.contains(.read) {
                peripheral.readValue(for: characteristic)
            } else {
                yazmaSonucGuncelle(anahtar: anahtar, sonuc: "Yazıldı", dogrulama: "veri yok (karakteristik okunamıyor, doğrulanamadı)")
                dogrulamaBekleyenHex[anahtar] = nil
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard guncelMi(peripheral), let idx = indeksler(characteristic) else { return }
        if let error = error {
            servisler[idx.0].karakteristikler[idx.1].durum = BTTarayici.hataMetni(error)
            servisler[idx.0].karakteristikler[idx.1].dinleniyor = false
            return
        }
        servisler[idx.0].karakteristikler[idx.1].dinleniyor = characteristic.isNotifying
    }

    // MARK: - Değer çözme

    func degerCoz(_ uuid: CBUUID, _ data: Data) -> String {
        let k = uuid.uuidString.uppercased()
        let b = [UInt8](data)
        switch k {
        case "2A00", "2A24", "2A25", "2A26", "2A27", "2A28", "2A29":
            if let s = String(data: data, encoding: .utf8) {
                let t = s.replacingOccurrences(of: "\u{0}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { return t }
            }
        case "2A19":
            if let v = b.first { return "% \(v)" }
        case "2A01":
            if b.count >= 2 {
                let v = UInt16(b[0]) | (UInt16(b[1]) << 8)
                return String(format: "0x%04X", v)
            }
        case "2A6E":
            if b.count >= 2 {
                let v = Int16(bitPattern: UInt16(b[0]) | (UInt16(b[1]) << 8))
                return String(format: "%.2f °C", Double(v) / 100.0)
            }
        case "2A6F":
            if b.count >= 2 {
                let v = UInt16(b[0]) | (UInt16(b[1]) << 8)
                return String(format: "%.2f", Double(v) / 100.0) + " %"
            }
        case "2A50":
            if b.count >= 7 {
                let kaynak = b[0]
                let vid = UInt16(b[1]) | (UInt16(b[2]) << 8)
                let pid = UInt16(b[3]) | (UInt16(b[4]) << 8)
                let ver = UInt16(b[5]) | (UInt16(b[6]) << 8)
                var vAd = String(format: "0x%04X", vid)
                if kaynak == 1, let ad = ureticiAdi(vid) { vAd = "\(ad) (\(vAd))" }
                let kay = kaynak == 1 ? "Bluetooth SIG" : (kaynak == 2 ? "USB" : "kaynak \(kaynak)")
                return "\(kay) · Üretici \(vAd) · Ürün \(String(format: "0x%04X", pid)) · Sürüm \(String(format: "0x%04X", ver))"
            }
        default:
            break
        }
        if b.allSatisfy({ $0 >= 0x20 && $0 < 0x7F }), let t = String(data: data, encoding: .utf8) {
            return t
        }
        return BTTarayici.hex(data)
    }

    static func hex(_ d: Data) -> String {
        d.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    static func servisAdi(_ u: CBUUID) -> String {
        bilinenServisler[u.uuidString.uppercased()] ?? "Bilinmeyen servis"
    }

    static func karakteristikAdi(_ u: CBUUID) -> String {
        bilinenKarakteristikler[u.uuidString.uppercased()] ?? "Bilinmeyen karakteristik"
    }

    static func ozellikMetni(_ p: CBCharacteristicProperties) -> String {
        var l: [String] = []
        if p.contains(.read) { l.append("Okuma") }
        if p.contains(.write) { l.append("Yazma") }
        if p.contains(.writeWithoutResponse) { l.append("Yanıtsız yazma") }
        if p.contains(.notify) { l.append("Bildirim") }
        if p.contains(.indicate) { l.append("Gösterge") }
        if p.contains(.authenticatedSignedWrites) { l.append("İmzalı yazma") }
        return l.isEmpty ? "yok" : l.joined(separator: ", ")
    }

    // MARK: - Ham reklam verisi

    func reklamSatirlari(_ c: BTCihaz) -> [(String, String)] {
        var s: [(String, String)] = []
        let a = c.advertisementData
        s.append(("Yerel ad", (a[CBAdvertisementDataLocalNameKey] as? String) ?? "veri yok (reklamda ad yok)"))
        s.append(("Bağlanabilir", c.baglanabilir ? "evet" : "hayır"))
        if let tx = c.txGucu {
            s.append(("TX gücü", "\(tx) dBm"))
        } else {
            s.append(("TX gücü", "veri yok (reklamda yok)"))
        }
        if let d = a[CBAdvertisementDataManufacturerDataKey] as? Data {
            s.append(("Üretici verisi", BTTarayici.hex(d)))
        } else {
            s.append(("Üretici verisi", "veri yok (reklamda yok)"))
        }
        if let u = a[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID], !u.isEmpty {
            s.append(("Servis UUID'leri", u.map { $0.uuidString }.joined(separator: ", ")))
        } else {
            s.append(("Servis UUID'leri", "veri yok (reklamda yok)"))
        }
        if let sd = a[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
            for (k, v) in sd {
                s.append(("Servis verisi \(k.uuidString)", BTTarayici.hex(v)))
            }
        }
        if let ov = a[CBAdvertisementDataOverflowServiceUUIDsKey] as? [CBUUID], !ov.isEmpty {
            s.append(("Ek servis UUID'leri", ov.map { $0.uuidString }.joined(separator: ", ")))
        }
        return s
    }

    // MARK: - Üretici (Company ID)

    func ureticiAdi(_ kod: UInt16?) -> String? {
        guard let k = kod else { return nil }
        if k == 0x0000 { return nil }
        if let ad = ureticiAdlari[k] { return ad }
        if let y = BTTarayici.yerlesikUreticiler[k] { return "\(y) (yerleşik)" }
        return nil
    }

    func ureticiMetni(_ c: BTCihaz) -> String {
        guard let kod = c.ureticiKodu else { return "veri yok (reklamda üretici verisi yok)" }
        if kod == 0x0000 { return "veri yok (üretici kodu güvenilmez)" }
        let hex = String(format: "0x%04X", kod)
        if let ad = ureticiAdi(kod) { return "\(ad) (\(hex))" }
        if ureticiAdlari.isEmpty { return "\(hex) – veri yok (liste yüklenmedi)" }
        return "\(hex) – listede yok"
    }

    static func ureticiKoduOku(_ reklam: [String: Any]) -> UInt16? {
        guard let d = reklam[CBAdvertisementDataManufacturerDataKey] as? Data, d.count >= 2 else { return nil }
        let b = [UInt8](d.prefix(2))
        return UInt16(b[0]) | (UInt16(b[1]) << 8)
    }

    private func ureticiListesiniYukle() {
        let klasor = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        let dosya = klasor?.appendingPathComponent("company_identifiers.yaml")

        if let dosya = dosya,
           let d = try? Data(contentsOf: dosya),
           let s = String(data: d, encoding: .utf8) {
            let t = BTTarayici.yamlAyristir(s)
            if !t.isEmpty {
                ureticiAdlari = t
                ureticiListeDurumu = "Üretici listesi: \(t.count) kayıt (önbellek)"
            }
        }

        guard let url = URL(string: ureticiListeURL) else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, response, _ in
            let kod = (response as? HTTPURLResponse)?.statusCode ?? 0
            let metin = data.flatMap { String(data: $0, encoding: .utf8) }
            let liste = (kod == 200 && metin != nil) ? BTTarayici.yamlAyristir(metin!) : [:]
            DispatchQueue.main.async {
                guard let self = self else { return }
                if liste.isEmpty {
                    if self.ureticiAdlari.isEmpty {
                        self.ureticiListeDurumu = kod == 0
                            ? "veri yok (liste indirilemedi), yalnız yerleşik kayıtlar"
                            : "veri yok (liste çözümlenemedi, HTTP \(kod)), yalnız yerleşik kayıtlar"
                    }
                    return
                }
                self.ureticiAdlari = liste
                self.ureticiListeDurumu = "Üretici listesi: \(liste.count) kayıt"
                if let dosya = dosya, let data = data {
                    try? data.write(to: dosya)
                }
            }
        }.resume()
    }

    static func yamlAyristir(_ metin: String) -> [UInt16: String] {
        var sonuc: [UInt16: String] = [:]
        var bekleyen: UInt16?
        for hamSatir in metin.components(separatedBy: .newlines) {
            let satir = hamSatir.trimmingCharacters(in: .whitespaces)
            if satir.hasPrefix("- value:") || satir.hasPrefix("value:") {
                let ham = (satir.components(separatedBy: "value:").last ?? "").trimmingCharacters(in: .whitespaces)
                let hex = ham.lowercased().hasPrefix("0x") ? String(ham.dropFirst(2)) : ham
                bekleyen = UInt16(hex, radix: 16)
            } else if satir.hasPrefix("name:"), let v = bekleyen {
                var ad = String(satir.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                if ad.count >= 2, let ilk = ad.first, (ilk == "'" || ilk == "\""), ad.last == ilk {
                    ad = String(ad.dropFirst().dropLast())
                }
                ad = ad.replacingOccurrences(of: "''", with: "'")
                sonuc[v] = ad
                bekleyen = nil
            }
        }
        return sonuc
    }

    // MARK: - İzleyici / Servis tipi

    static func izleyiciKontrol(ureticiKodu: UInt16?, reklam: [String: Any]) -> String? {
        if ureticiKodu == 0x004C, let d = reklam[CBAdvertisementDataManufacturerDataKey] as? Data {
            let b = [UInt8](d)
            if b.count > 2, b[2] == 0x12 {
                return "Olası izleyici: Apple Find My türü (AirTag olabilir), kesin değil"
            }
        }
        var uuidler: [String] = []
        if let u = reklam[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] {
            uuidler += u.map { $0.uuidString.uppercased() }
        }
        if let sd = reklam[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
            uuidler += sd.keys.map { $0.uuidString.uppercased() }
        }
        if uuidler.contains("FEED") || uuidler.contains("FD84") {
            return "Olası izleyici: Tile benzeri servis, kesin değil"
        }
        if uuidler.contains("FD5A") {
            return "Olası izleyici: Samsung SmartTag benzeri servis, kesin değil"
        }
        return nil
    }

    static func servisTurleriOku(_ reklam: [String: Any]) -> [String] {
        guard let uuids = reklam[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] else { return [] }
        return uuids.map { bilinenServisler[$0.uuidString.uppercased()] ?? $0.uuidString }
    }

    // MARK: - Favoriler / Bildirim / Günlük

    private func olayEkle(_ metin: String) {
        olaylar.insert(BTOlay(zaman: Date(), metin: metin), at: 0)
        if olaylar.count > 200 { olaylar.removeLast(olaylar.count - 200) }
    }

    private func bildirimIzniIste() {
        guard !bildirimIzniIstendi else { return }
        bildirimIzniIstendi = true
        let merkez = UNUserNotificationCenter.current()
        if merkez.delegate == nil { merkez.delegate = self }
        merkez.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func favoriyeEkleCikar(_ id: UUID) {
        if favoriler.contains(id) {
            favoriler.remove(id)
            kayipBildirildi[id] = nil
            favoriAdlari[id.uuidString] = nil
            if let p = otomatikPeripheraller[id] {
                manager.cancelPeripheralConnection(p)
                otomatikPeripheraller[id] = nil
            }
            otomatikDurum[id] = nil
            otomatikDenemeZamani[id] = nil
        } else {
            favoriler.insert(id)
            kayipBildirildi[id] = false
            if let ad = tablo[id]?.ad { favoriAdlari[id.uuidString] = ad }
            bildirimIzniIste()
        }
        UserDefaults.standard.set(favoriler.map { $0.uuidString }, forKey: "favoriCihazlar")
        UserDefaults.standard.set(favoriAdlari, forKey: "favoriAdlari")
    }

    private func favoriAdi(_ id: UUID) -> String {
        tablo[id]?.ad ?? favoriAdlari[id.uuidString] ?? "Favori cihaz"
    }

    private func periyodikKontrol() {
        guard taramaAcik else { return }
        let simdi = Date()

        if simdi.timeIntervalSince(taramaBaslangic ?? simdi) >= 60 {
            for id in favoriler {
                let kayit = tablo[id]
                let goruldu = kayit != nil && simdi.timeIntervalSince(kayit!.sonGorulme) < 60
                let kayip = kayipBildirildi[id] ?? false
                if !goruldu && !kayip {
                    kayipBildirildi[id] = true
                    bildirimGonder(baslik: "Cihaz görünmüyor", govde: favoriAdi(id) + " artık görünmüyor")
                    olayEkle("Favori görünmüyor: \(favoriAdi(id))")
                } else if goruldu && kayip {
                    kayipBildirildi[id] = false
                    bildirimGonder(baslik: "Cihaz tekrar görüldü", govde: favoriAdi(id) + " tekrar görünüyor")
                    olayEkle("Favori tekrar görüldü: \(favoriAdi(id))")
                }
            }
        }

        for (id, c) in tablo where c.izleyiciUyarisi != nil {
            let sure = simdi.timeIntervalSince(c.ilkGorulme)
            let canli = simdi.timeIntervalSince(c.sonGorulme) < 60
            if sure > 600, canli, !izleyiciBildirildi.contains(id) {
                izleyiciBildirildi.insert(id)
                let ad = c.ad ?? "Adsız cihaz"
                bildirimGonder(baslik: "Olası izleyici yanınızda", govde: "\(ad) 10 dakikadan uzun süredir görünüyor (kesin değil)")
                olayEkle("Olası izleyici 10+ dk yanında: \(ad)")
            }
        }

        // Takip: izleyici türü cihaz önceki oturumlarda da görüldüyse
        for (id, c) in tablo where takipSuphesi(c) && !takipBildirildi.contains(id) {
            takipBildirildi.insert(id)
            let n = gecmisOturumSayisi(id)
            bildirimGonder(baslik: "Takip ediyor olabilir", govde: "\(gorunenAd(c)) \(n) önceki oturumda da yanınızdaydı (kesin değil)")
            olayEkle("Takip ediyor olabilir: \(gorunenAd(c)) (\(n) önceki oturum)")
        }

        veriImza = BTTarayici.imzaTemizle(veriImza, simdi, 120)
        klonImza = BTTarayici.imzaTemizle(klonImza, simdi, 120)

        let bagliID = baglananPeripheral?.identifier
        let eskiler = tablo.filter { (id, c) in
            !favoriler.contains(id) && id != bagliID && id != acikDetayID
                && simdi.timeIntervalSince(c.sonGorulme) > 300
        }.map { $0.key }
        for id in eskiler {
            tablo[id] = nil
            peripheralTablo[id] = nil
            rssiGecmisiTablo[id] = nil
            sahteSuphe[id] = nil
            klonSuphe[id] = nil
        }

        oturumKaydet(bitti: false)
    }

    private func bildirimGonder(baslik: String, govde: String) {
        let icerik = UNMutableNotificationContent()
        icerik.title = baslik
        icerik.body = govde
        icerik.sound = .default
        let istek = UNNotificationRequest(identifier: UUID().uuidString, content: icerik, trigger: nil)
        UNUserNotificationCenter.current().add(istek, withCompletionHandler: nil)
    }

    func rssiGecmisiAl(_ id: UUID) -> [(Date, Int)] {
        rssiGecmisiTablo[id] ?? []
    }

    // MARK: - Dışa aktarma

    private static func csvKacis(_ s: String) -> String {
        if s.contains(",") || s.contains("\"") || s.contains("\n") {
            return "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    func csvDisaAktar() -> URL? {
        let liste = filtreliCihazlar
        if liste.isEmpty { return nil }
        let iso = ISO8601DateFormatter()
        var csv = "ID,Ad,Etiket,Uretici,UreticiKodu,RSSI,YumusakRSSI,UzaklikM,Baglanabilir,Izleyici,Servisler,IlkGorulme,SonGorulme\n"
        for c in liste {
            let uzaklik = yaklasikUzaklik(rssi: c.rssiYumusak).map { String(format: "%.1f", $0) } ?? "veri yok (RSSI yok)"
            let kod = c.ureticiKodu.map { String(format: "0x%04X", $0) } ?? "veri yok"
            let alanlar: [String] = [
                c.id.uuidString,
                c.ad ?? "veri yok (reklamda ad yok)",
                etiketler[c.id] ?? "veri yok (etiket yok)",
                ureticiMetni(c),
                kod,
                "\(c.rssi)",
                String(format: "%.1f", c.rssiYumusak),
                uzaklik,
                c.baglanabilir ? "evet" : "hayır",
                c.izleyiciUyarisi ?? "yok",
                c.servisTurleri.isEmpty ? "veri yok" : c.servisTurleri.joined(separator: "; "),
                iso.string(from: c.ilkGorulme),
                iso.string(from: c.sonGorulme)
            ]
            csv += alanlar.map { BTTarayici.csvKacis($0) }.joined(separator: ",") + "\n"
        }
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd_HHmmss"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ble_tarama_\(f.string(from: Date())).csv")
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    // MARK: - Yardımcılar

    static func hataMetni(_ error: Error) -> String {
        if let e = error as? CBATTError {
            switch e.code {
            case .insufficientAuthentication, .insufficientEncryption,
                 .insufficientEncryptionKeySize, .insufficientAuthorization:
                return "şifreli (eşleştirme gerekli)"
            case .readNotPermitted:
                return "okunamadı (izin yok)"
            default:
                return "okunamadı (ATT hata \(e.code.rawValue))"
            }
        }
        return "okunamadı (\(error.localizedDescription))"
    }

    private func bluetoothDurumMetni(_ s: CBManagerState) -> String {
        switch s {
        case .poweredOn: return "Hazır"
        case .poweredOff: return "Bluetooth kapalı"
        case .unauthorized: return "İzin verilmedi"
        case .unsupported: return "Cihaz desteklemiyor"
        case .resetting: return "Sıfırlanıyor"
        case .unknown: return "Bilinmiyor"
        @unknown default: return "Bilinmiyor"
        }
    }
}

// RSSI'den kabaca uzaklık tahmini (standart yaklaşım formülü, gerçek değil tahmindir)
func yaklasikUzaklik(rssi: Double, olculenGuc: Double = -59) -> Double? {
    if rssi == 0 { return nil }
    return pow(10.0, (olculenGuc - rssi) / 20.0)
}

func uzaklikSinifi(_ metre: Double) -> String {
    if metre < 1 { return "çok yakın" }
    if metre < 3 { return "yakın" }
    if metre < 10 { return "orta" }
    return "uzak"
}
