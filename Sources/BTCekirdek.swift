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

final class BTTarayici: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published var cihazlar: [BTCihaz] = []
    @Published var durum: String = "Başlatılmadı"
    @Published var taramaAcik: Bool = false

    private var manager: CBCentralManager!
    private var tablo: [UUID: BTCihaz] = [:]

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
        manager.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        taramaAcik = true
        durum = "Taranıyor"
    }

    func taramayiDurdur() {
        manager.stopScan()
        taramaAcik = false
        durum = "Durduruldu"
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
        cihazlar = Array(tablo.values).sorted { $0.rssi > $1.rssi }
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
