// Sources/BTCekirdek.swift
import Foundation
import CoreBluetooth
import UserNotifications

struct BTCihaz: Identifiable {
    let id: UUID
    var ad: String?
    var rssi: Int
    var sonGorulme: Date
    var baglanabilir: Bool
    var ureticiKodu: UInt16?
    var advertisementData: [String: Any]
    var ilkGorulme: Date
    var izleyiciUyarisi: String?
    var servisTurleri: [String]
}

struct BTKarakteristik: Identifiable {
    let id: CBUUID
    var deger: String?
    var durum: String
    var okunabilir: Bool
}

struct BTServis: Identifiable {
    let id: CBUUID
    var karakteristikler: [BTKarakteristik]
}

final class BTTarayici: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var cihazlar: [BTCihaz] = []
    @Published var durum: String = "Başlatılmadı"
    @Published var taramaAcik: Bool = false

    @Published var baglananPeripheral: CBPeripheral?
    @Published var baglantiDurumu: String = ""
    @Published var servisler: [BTServis] = []

    @Published var ureticiAdlari: [UInt16: String] = [:]
    @Published var ureticiListeDurumu: String = "Üretici listesi yükleniyor"

    @Published var favoriler: Set<UUID> = []
    @Published var rssiGecmisi: [UUID: [(Date, Int)]] = [:]

    private var manager: CBCentralManager!
    private var tablo: [UUID: BTCihaz] = [:]
    private var peripheralTablo: [UUID: CBPeripheral] = [:]
    private var kayipBildirildi: [UUID: Bool] = [:]
    private var favoriKontrolTimer: Timer?

    private var hedefCihazID: UUID?
    private var denemeSayisi = 0
    private let maksDeneme = 3

    private let ureticiListeURL = "https://bitbucket.org/bluetooth-SIG/public/raw/main/assigned_numbers/company_identifiers/company_identifiers.yaml"

    private static let bilinenServisler: [String: String] = [
        "1800": "Genel Erişim", "1801": "Genel Öznitelik", "1802": "Acil Uyarı",
        "1803": "Bağlantı Kaybı", "1804": "Verici Gücü", "1805": "Güncel Zaman",
        "180A": "Cihaz Bilgisi", "180D": "Kalp Atışı", "180F": "Pil Servisi",
        "1812": "HID", "1814": "Koşu Hızı/Kadansı", "1816": "Bisiklet Hızı/Kadansı",
        "181A": "Çevresel Sensör", "181D": "Tartı", "1822": "Nabız Oksimetre"
    ]

    override init() {
        super.init()
        manager = CBCentralManager(delegate: self, queue: nil)
        if let kayitli = UserDefaults.standard.array(forKey: "favoriCihazlar") as? [String] {
            favoriler = Set(kayitli.compactMap { UUID(uuidString: $0) })
        }
        ureticiListesiniYukle()
        favoriKontrolTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            self?.favoriDurumKontrolEt()
        }
    }

    deinit {
        favoriKontrolTimer?.invalidate()
    }

    // MARK: - Tarama

    func taramayaBasla() {
        guard manager.state == .poweredOn else {
            durum = bluetoothDurumMetni(manager.state)
            return
        }
        tablo.removeAll()
        cihazlar.removeAll()
        peripheralTablo.removeAll()
        manager.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        taramaAcik = true
        durum = "Taranıyor"
    }

    func taramayiDurdur() {
        manager.stopScan()
        taramaAcik = false
        durum = "Durduruldu"
    }

    // MARK: - Bağlantı

    func baglan(_ cihaz: BTCihaz) {
        guard let p = peripheralTablo[cihaz.id] else {
            baglantiDurumu = "cihaz bulunamadı, tekrar tara"
            return
        }
        hedefCihazID = cihaz.id
        denemeSayisi = 0
        p.delegate = self
        baglananPeripheral = p
        servisler = []
        baglantiDurumu = "Bağlanıyor"
        manager.connect(p, options: nil)
    }

    func baglantiyiKes() {
        hedefCihazID = nil
        denemeSayisi = 0
        guard let p = baglananPeripheral else { return }
        manager.cancelPeripheralConnection(p)
    }

    private func yenidenDene(_ p: CBPeripheral, sebep: String) {
        guard hedefCihazID == p.identifier else {
            baglantiDurumu = sebep
            baglananPeripheral = nil
            return
        }
        guard denemeSayisi < maksDeneme else {
            baglantiDurumu = "\(sebep) (\(maksDeneme) deneme başarısız)"
            hedefCihazID = nil
            baglananPeripheral = nil
            return
        }
        denemeSayisi += 1
        baglantiDurumu = "\(sebep), yeniden bağlanılıyor (\(denemeSayisi)/\(maksDeneme))"
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self = self,
                  self.hedefCihazID == p.identifier,
                  self.manager.state == .poweredOn else { return }
            p.delegate = self
            self.manager.connect(p, options: nil)
        }
    }

    // MARK: - Central delegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        durum = bluetoothDurumMetni(central.state)
        if central.state != .poweredOn {
            taramaAcik = false
            if baglananPeripheral != nil {
                baglantiDurumu = "Bağlantı kesildi: \(bluetoothDurumMetni(central.state))"
                baglananPeripheral = nil
                servisler = []
                hedefCihazID = nil
            }
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let id = peripheral.identifier
        let baglanabilir = (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        let ad = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        let kod = BTTarayici.ureticiKoduOku(advertisementData)
        let ilkGorulme = tablo[id]?.ilkGorulme ?? Date()

        var gecmis = rssiGecmisi[id] ?? []
        gecmis.append((Date(), RSSI.intValue))
        if gecmis.count > 20 { gecmis.removeFirst(gecmis.count - 20) }
        rssiGecmisi[id] = gecmis

        let yeni = BTCihaz(id: id,
                           ad: ad,
                           rssi: RSSI.intValue,
                           sonGorulme: Date(),
                           baglanabilir: baglanabilir,
                           ureticiKodu: kod,
                           advertisementData: advertisementData,
                           ilkGorulme: ilkGorulme,
                           izleyiciUyarisi: BTTarayici.izleyiciKontrol(ureticiKodu: kod, reklam: advertisementData),
                           servisTurleri: BTTarayici.servisTurleriOku(advertisementData))
        tablo[id] = yeni
        peripheralTablo[id] = peripheral
        cihazlar = Array(tablo.values).sorted { $0.rssi > $1.rssi }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        denemeSayisi = 0
        baglananPeripheral = peripheral
        baglantiDurumu = "Bağlandı, servisler aranıyor"
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        yenidenDene(peripheral, sebep: "Bağlanamadı: \(error?.localizedDescription ?? "bilinmeyen hata")")
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        servisler = []
        if error != nil {
            yenidenDene(peripheral, sebep: "Bağlantı koptu")
        } else {
            baglantiDurumu = "Bağlantı kesildi"
            baglananPeripheral = nil
        }
    }

    // MARK: - Peripheral delegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else {
            baglantiDurumu = "Servis okunamadı"
            return
        }
        servisler = services.map { BTServis(id: $0.uuid, karakteristikler: []) }
        baglantiDurumu = services.isEmpty ? "Servis yok" : "Bağlandı"
        for s in services {
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let chars = service.characteristics else {
            baglantiDurumu = "Karakteristik okunamadı (\(service.uuid.uuidString))"
            return
        }
        let yeni = chars.map { c -> BTKarakteristik in
            let okunabilir = c.properties.contains(.read)
            return BTKarakteristik(id: c.uuid,
                                   deger: nil,
                                   durum: okunabilir ? "okunuyor" : "okunamaz (okuma özelliği yok)",
                                   okunabilir: okunabilir)
        }
        if let idx = servisler.firstIndex(where: { $0.id == service.uuid }) {
            servisler[idx].karakteristikler = yeni
        }
        for c in chars where c.properties.contains(.read) {
            peripheral.readValue(for: c)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let service = characteristic.service,
              let sIdx = servisler.firstIndex(where: { $0.id == service.uuid }),
              let cIdx = servisler[sIdx].karakteristikler.firstIndex(where: { $0.id == characteristic.uuid }) else { return }

        if let error = error {
            servisler[sIdx].karakteristikler[cIdx].durum = BTTarayici.hataMetni(error)
            servisler[sIdx].karakteristikler[cIdx].deger = nil
            return
        }
        guard let data = characteristic.value, !data.isEmpty else {
            servisler[sIdx].karakteristikler[cIdx].durum = "veri yok (boş değer)"
            return
        }
        if let text = String(data: data, encoding: .utf8), text.rangeOfCharacter(from: .controlCharacters) == nil {
            servisler[sIdx].karakteristikler[cIdx].deger = text
        } else {
            servisler[sIdx].karakteristikler[cIdx].deger = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        }
        servisler[sIdx].karakteristikler[cIdx].durum = "ok"
    }

    // MARK: - Üretici (Company ID)

    func ureticiMetni(_ c: BTCihaz) -> String {
        guard let kod = c.ureticiKodu else { return "veri yok (reklamda üretici verisi yok)" }
        let hex = String(format: "0x%04X", kod)
        if let ad = ureticiAdlari[kod] { return "\(ad) (\(hex))" }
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
            let tablo = (kod == 200 && metin != nil) ? BTTarayici.yamlAyristir(metin!) : [:]
            DispatchQueue.main.async {
                guard let self = self else { return }
                if tablo.isEmpty {
                    if self.ureticiAdlari.isEmpty {
                        self.ureticiListeDurumu = kod == 0
                            ? "veri yok (liste indirilemedi)"
                            : "veri yok (liste çözümlenemedi, HTTP \(kod))"
                    }
                    return
                }
                self.ureticiAdlari = tablo
                self.ureticiListeDurumu = "Üretici listesi: \(tablo.count) kayıt"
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
        if ureticiKodu == 0x004C,
           let d = reklam[CBAdvertisementDataManufacturerDataKey] as? Data,
           d.count > 2, d[2] == 0x12 {
            return "Olası izleyici (Apple Find My türünde veri, kesin değil)"
        }
        if let uuids = reklam[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID],
           uuids.contains(where: { $0.uuidString.uppercased() == "FEED" }) {
            return "Olası izleyici (Tile benzeri servis UUID'si, kesin değil)"
        }
        return nil
    }

    static func servisTurleriOku(_ reklam: [String: Any]) -> [String] {
        guard let uuids = reklam[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] else { return [] }
        return uuids.compactMap { bilinenServisler[$0.uuidString.uppercased()] }
    }

    // MARK: - Favoriler / Bildirim

    func favoriyeEkleCikar(_ id: UUID) {
        if favoriler.contains(id) {
            favoriler.remove(id)
            kayipBildirildi[id] = nil
        } else {
            favoriler.insert(id)
            kayipBildirildi[id] = false
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        UserDefaults.standard.set(favoriler.map { $0.uuidString }, forKey: "favoriCihazlar")
    }

    private func favoriDurumKontrolEt() {
        let simdi = Date()
        for id in favoriler {
            let kayit = tablo[id]
            let gorulduMu = kayit != nil && simdi.timeIntervalSince(kayit!.sonGorulme) < 60
            let kayipMiydi = kayipBildirildi[id] ?? false
            if !gorulduMu && !kayipMiydi {
                kayipBildirildi[id] = true
                bildirimGonder(baslik: "Cihaz görünmüyor", govde: (kayit?.ad ?? "Favori cihaz") + " artık görünmüyor")
            } else if gorulduMu && kayipMiydi {
                kayipBildirildi[id] = false
                bildirimGonder(baslik: "Cihaz tekrar görüldü", govde: (kayit?.ad ?? "Favori cihaz") + " tekrar görünüyor")
            }
        }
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
        rssiGecmisi[id] ?? []
    }

    // MARK: - Dışa aktarma

    func csvDisaAktar() -> URL? {
        var csv = "ID,Ad,RSSI,Uretici,Tarih\n"
        for c in cihazlar {
            let ad = (c.ad ?? "Adsız").replacingOccurrences(of: ",", with: " ")
            let uretici = ureticiMetni(c).replacingOccurrences(of: ",", with: " ")
            let tarih = ISO8601DateFormatter().string(from: c.sonGorulme)
            csv += "\(c.id.uuidString),\(ad),\(c.rssi),\(uretici),\(tarih)\n"
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ble_tarama.csv")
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
func yaklasikUzaklik(rssi: Int, olculenGuc: Int = -59) -> Double? {
    if rssi == 0 { return nil }
    let oran = Double(olculenGuc - rssi) / 20.0
    return pow(10.0, oran)
}
