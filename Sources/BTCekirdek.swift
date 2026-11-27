// Sources/BTCekirdek.swift
import Foundation
import CoreBluetooth

struct BTCihaz: Identifiable {
    let id: UUID
    var ad: String?
    var rssi: Int
    var sonGorulme: Date
    var baglanabilir: Bool
    var advertisementData: [String: Any]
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

    private var manager: CBCentralManager!
    private var tablo: [UUID: BTCihaz] = [:]
    private var peripheralTablo: [UUID: CBPeripheral] = [:]

    override init() {
        super.init()
        manager = CBCentralManager(delegate: self, queue: nil)
    }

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

    func baglan(_ cihaz: BTCihaz) {
        guard let p = peripheralTablo[cihaz.id] else {
            baglantiDurumu = "cihaz bulunamadı, tekrar tara"
            return
        }
        p.delegate = self
        baglananPeripheral = p
        servisler = []
        baglantiDurumu = "Bağlanıyor"
        manager.connect(p, options: nil)
    }

    func baglantiyiKes() {
        guard let p = baglananPeripheral else { return }
        manager.cancelPeripheralConnection(p)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        durum = bluetoothDurumMetni(central.state)
        if central.state != .poweredOn {
            taramaAcik = false
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let id = peripheral.identifier
        let baglanabilir = (advertisementData[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        let ad = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        let yeni = BTCihaz(id: id, ad: ad, rssi: RSSI.intValue, sonGorulme: Date(), baglanabilir: baglanabilir, advertisementData: advertisementData)
        tablo[id] = yeni
        peripheralTablo[id] = peripheral
        cihazlar = Array(tablo.values).sorted { $0.rssi > $1.rssi }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        baglantiDurumu = "Bağlandı, servisler aranıyor"
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        baglantiDurumu = "Bağlanamadı: \(error?.localizedDescription ?? "bilinmeyen hata")"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        baglantiDurumu = "Bağlantı kesildi"
        baglananPeripheral = nil
        servisler = []
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else {
            baglantiDurumu = "Servis okunamadı"
            return
        }
        servisler = services.map { BTServis(id: $0.uuid, karakteristikler: []) }
        if services.isEmpty {
            baglantiDurumu = "Servis yok"
        } else {
            baglantiDurumu = "Bağlandı"
        }
        for s in services {
            peripheral.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let chars = service.characteristics else { return }
        let yeni = chars.map { c -> BTKarakteristik in
            let okunabilir = c.properties.contains(.read)
            return BTKarakteristik(id: c.uuid, deger: nil, durum: okunabilir ? "" : "okunamıyor", okunabilir: okunabilir)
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

        if error != nil {
            servisler[sIdx].karakteristikler[cIdx].durum = "okunamadı/şifreli"
            servisler[sIdx].karakteristikler[cIdx].deger = nil
            return
        }
        guard let data = characteristic.value, !data.isEmpty else {
            servisler[sIdx].karakteristikler[cIdx].durum = "veri yok"
            return
        }
        if let text = String(data: data, encoding: .utf8), text.rangeOfCharacter(from: .controlCharacters) == nil {
            servisler[sIdx].karakteristikler[cIdx].deger = text
        } else {
            servisler[sIdx].karakteristikler[cIdx].deger = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        }
        servisler[sIdx].karakteristikler[cIdx].durum = "ok"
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
