// Sources/BTCozumleyici.swift
import SwiftUI
import CoreBluetooth

struct BTCozum {
    let tur: String
    let satirlar: [(String, String)]
    var kisa: String? = nil
}

private struct BTHomeNesne {
    let ad: String
    let boy: Int
    let isaretli: Bool
    let carpan: Double
    let birim: String
    let basamak: Int
}

enum BTCozumleyici {

    private static let appleTurleri: [UInt8: String] = [
        0x03: "AirPrint", 0x05: "AirDrop", 0x06: "HomeKit",
        0x07: "Yakınlık eşleştirme (AirPods vb.)", 0x08: "Hey Siri",
        0x09: "AirPlay hedefi", 0x0A: "AirPlay kaynağı", 0x0B: "Magic Switch (Watch)",
        0x0C: "Handoff", 0x0D: "Erişim noktası hedefi", 0x0E: "Erişim noktası kaynağı",
        0x0F: "Nearby Action", 0x10: "Nearby Info", 0x12: "Find My"
    ]

    private static let appleKisa: [UInt8: String] = [
        0x03: "Yazıcı (AirPrint)", 0x05: "Apple cihaz (AirDrop)", 0x06: "HomeKit aksesuarı",
        0x08: "Apple cihaz (Siri)", 0x09: "AirPlay hedefi (Apple TV/HomePod olası)",
        0x0A: "Apple cihaz (AirPlay kaynağı)", 0x0B: "Apple Watch (olası)",
        0x0C: "Apple cihaz (Handoff)", 0x0D: "Apple cihaz (Wi-Fi paylaşımı)",
        0x0E: "Apple cihaz (Wi-Fi paylaşımı)", 0x0F: "Apple cihaz (Nearby Action)",
        0x10: "Apple cihaz (iPhone/iPad/Mac olası)", 0x12: "Find My aksesuarı (AirTag olabilir)"
    ]

    private static let nearbyEylemleri: [UInt8: String] = [
        0x00: "etkinlik bilinmiyor", 0x01: "etkinlik bildirimi kapalı", 0x03: "boşta",
        0x05: "ekran kilitli, ses çalıyor", 0x07: "ekran açık", 0x09: "ekran açık, video",
        0x0A: "saat bilekte, kilidi açık", 0x0B: "yakın zamanda kullanıldı",
        0x0D: "araç kullanıyor", 0x0E: "telefon/FaceTime görüşmesi"
    ]

    private static let airpodsModelleri: [UInt16: String] = [
        0x0220: "AirPods (1. nesil)", 0x0F20: "AirPods (2. nesil)", 0x1320: "AirPods (3. nesil)",
        0x0E20: "AirPods Pro", 0x1420: "AirPods Pro (2. nesil)", 0x2420: "AirPods Pro (2. nesil, USB-C)",
        0x0A20: "AirPods Max", 0x0B20: "Powerbeats Pro"
    ]

    private static let bthomeNesneleri: [UInt8: BTHomeNesne] = [
        0x00: BTHomeNesne(ad: "Paket no", boy: 1, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x01: BTHomeNesne(ad: "Pil", boy: 1, isaretli: false, carpan: 1, birim: "%", basamak: 0),
        0x02: BTHomeNesne(ad: "Sıcaklık", boy: 2, isaretli: true, carpan: 0.01, birim: "°C", basamak: 2),
        0x03: BTHomeNesne(ad: "Nem", boy: 2, isaretli: false, carpan: 0.01, birim: "%", basamak: 2),
        0x04: BTHomeNesne(ad: "Basınç", boy: 3, isaretli: false, carpan: 0.01, birim: "hPa", basamak: 2),
        0x05: BTHomeNesne(ad: "Işık", boy: 3, isaretli: false, carpan: 0.01, birim: "lux", basamak: 2),
        0x08: BTHomeNesne(ad: "Çiy noktası", boy: 2, isaretli: true, carpan: 0.01, birim: "°C", basamak: 2),
        0x09: BTHomeNesne(ad: "Sayaç", boy: 1, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x0A: BTHomeNesne(ad: "Enerji", boy: 3, isaretli: false, carpan: 0.001, birim: "kWh", basamak: 3),
        0x0B: BTHomeNesne(ad: "Güç", boy: 3, isaretli: false, carpan: 0.01, birim: "W", basamak: 2),
        0x0C: BTHomeNesne(ad: "Gerilim", boy: 2, isaretli: false, carpan: 0.001, birim: "V", basamak: 3),
        0x0D: BTHomeNesne(ad: "PM2.5", boy: 2, isaretli: false, carpan: 1, birim: "µg/m³", basamak: 0),
        0x0E: BTHomeNesne(ad: "PM10", boy: 2, isaretli: false, carpan: 1, birim: "µg/m³", basamak: 0),
        0x0F: BTHomeNesne(ad: "Genel durum", boy: 1, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x10: BTHomeNesne(ad: "Güç açık", boy: 1, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x11: BTHomeNesne(ad: "Açık/kapalı", boy: 1, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x12: BTHomeNesne(ad: "CO2", boy: 2, isaretli: false, carpan: 1, birim: "ppm", basamak: 0),
        0x13: BTHomeNesne(ad: "TVOC", boy: 2, isaretli: false, carpan: 1, birim: "µg/m³", basamak: 0),
        0x14: BTHomeNesne(ad: "Toprak nemi", boy: 2, isaretli: false, carpan: 0.01, birim: "%", basamak: 2),
        0x15: BTHomeNesne(ad: "Pil düşük", boy: 1, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x20: BTHomeNesne(ad: "Islaklık", boy: 1, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x21: BTHomeNesne(ad: "Hareket", boy: 1, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x2D: BTHomeNesne(ad: "Pencere", boy: 1, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x2E: BTHomeNesne(ad: "Nem", boy: 1, isaretli: false, carpan: 1, birim: "%", basamak: 0),
        0x2F: BTHomeNesne(ad: "Toprak nemi", boy: 1, isaretli: false, carpan: 1, birim: "%", basamak: 0),
        0x3A: BTHomeNesne(ad: "Düğme olayı", boy: 1, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x3D: BTHomeNesne(ad: "Sayaç", boy: 2, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x3E: BTHomeNesne(ad: "Sayaç", boy: 4, isaretli: false, carpan: 1, birim: "", basamak: 0),
        0x3F: BTHomeNesne(ad: "Dönüş", boy: 2, isaretli: true, carpan: 0.1, birim: "°", basamak: 1),
        0x40: BTHomeNesne(ad: "Mesafe", boy: 2, isaretli: false, carpan: 1, birim: "mm", basamak: 0),
        0x41: BTHomeNesne(ad: "Mesafe", boy: 2, isaretli: false, carpan: 0.1, birim: "m", basamak: 1),
        0x43: BTHomeNesne(ad: "Akım", boy: 2, isaretli: false, carpan: 0.001, birim: "A", basamak: 3),
        0x45: BTHomeNesne(ad: "Sıcaklık", boy: 2, isaretli: true, carpan: 0.1, birim: "°C", basamak: 1),
        0x46: BTHomeNesne(ad: "UV indeksi", boy: 1, isaretli: false, carpan: 0.1, birim: "", basamak: 1),
        0x4A: BTHomeNesne(ad: "Gerilim", boy: 2, isaretli: false, carpan: 0.1, birim: "V", basamak: 1)
    ]

    static func coz(_ reklam: [String: Any]) -> [BTCozum] {
        var sonuc: [BTCozum] = []
        if let d = reklam[CBAdvertisementDataManufacturerDataKey] as? Data {
            let b = [UInt8](d)
            sonuc += apple(b)
            if let c = swiftPair(b) { sonuc.append(c) }
            if let c = govee(b) { sonuc.append(c) }
            if let c = ruuvi(b) { sonuc.append(c) }
        }
        let sd = reklam[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] ?? [:]
        if let d = sd[CBUUID(string: "FEAA")], let c = eddystone([UInt8](d)) {
            sonuc.append(c)
        }
        if let d = sd[CBUUID(string: "FE2C")], let c = fastPair([UInt8](d)) {
            sonuc.append(c)
        }
        if let d = sd[CBUUID(string: "FE95")] {
            sonuc.append(xiaomi([UInt8](d)))
        }
        if let d = sd[CBUUID(string: "181A")] {
            sonuc.append(atc([UInt8](d)))
        }
        if let d = sd[CBUUID(string: "FCD2")] {
            sonuc.append(bthome([UInt8](d)))
        }

        var uuidler: [String] = []
        if let u = reklam[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] {
            uuidler += u.map { $0.uuidString.uppercased() }
        }
        uuidler += sd.keys.map { $0.uuidString.uppercased() }

        for t in ["FEED", "FEEC", "FD84"] where uuidler.contains(t) {
            let veri = sd[CBUUID(string: t)].map { BTTarayici.hex($0) } ?? "veri yok (reklamda servis verisi yok)"
            sonuc.append(BTCozum(tur: "Tile", satirlar: [
                ("Servis", t),
                ("Veri", veri),
                ("Ayrıntı", "veri yok (format bilinmiyor)")
            ], kisa: "Tile izleyici (olası)"))
            break
        }
        if uuidler.contains("FD5A") {
            let veri = sd[CBUUID(string: "FD5A")].map { BTTarayici.hex($0) } ?? "veri yok (reklamda servis verisi yok)"
            sonuc.append(BTCozum(tur: "Samsung SmartTag", satirlar: [
                ("Veri", veri),
                ("Ayrıntı", "veri yok (format bilinmiyor)")
            ], kisa: "Samsung SmartTag (olası)"))
        }
        return sonuc
    }

    static func etiketler(_ reklam: [String: Any]) -> [String] {
        var l: [String] = []
        for c in coz(reklam) {
            let e = c.kisa ?? c.tur
            if !l.contains(e) { l.append(e) }
        }
        return l
    }

    // MARK: - Yardımcılar

    private static func hex(_ b: ArraySlice<UInt8>) -> String {
        if b.isEmpty { return "veri yok (boş)" }
        return BTTarayici.hex(Data(b))
    }

    private static func sayi(_ b: ArraySlice<UInt8>) -> UInt32 {
        b.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    private static func le16(_ b: [UInt8], _ i: Int) -> UInt16 {
        UInt16(b[i]) | (UInt16(b[i + 1]) << 8)
    }

    private static func be16(_ b: [UInt8], _ i: Int) -> UInt16 {
        (UInt16(b[i]) << 8) | UInt16(b[i + 1])
    }

    private static func le24(_ b: [UInt8], _ i: Int) -> UInt32 {
        UInt32(b[i]) | (UInt32(b[i + 1]) << 8) | (UInt32(b[i + 2]) << 16)
    }

    private static func mac(_ b: ArraySlice<UInt8>, ters: Bool) -> String {
        let l = ters ? Array(b.reversed()) : Array(b)
        return l.map { String(format: "%02X", $0) }.joined(separator: ":")
    }

    // MARK: - Apple

    private static func apple(_ b: [UInt8]) -> [BTCozum] {
        guard b.count >= 4, b[0] == 0x4C, b[1] == 0x00 else { return [] }
        var sonuc: [BTCozum] = []
        var i = 2
        while i + 1 < b.count {
            let tur = b[i]
            if tur == 0x01 {
                sonuc.append(BTCozum(tur: "Olası Apple arka plan servisi",
                                     satirlar: [("Veri", hex(b[i...]))],
                                     kisa: "Apple cihaz (arka plan)"))
                break
            }
            let uzunluk = Int(b[i + 1])
            let bas = i + 2
            let son = min(bas + uzunluk, b.count)
            let veri = bas < son ? Array(b[bas..<son]) : []
            if tur == 0x02, veri.count >= 21 {
                sonuc.append(iBeacon(veri))
            } else {
                let ad = appleTurleri[tur] ?? String(format: "tür 0x%02X", Int(tur))
                var satirlar: [(String, String)] = [("Veri", hex(veri[...]))]
                var kisa: String? = appleKisa[tur]
                switch tur {
                case 0x07:
                    let a = airpods(veri)
                    satirlar = a.0 + satirlar
                    kisa = a.1
                case 0x10:
                    satirlar = nearbyInfo(veri) + satirlar
                case 0x12:
                    satirlar = findMy(veri) + satirlar
                case 0x0C:
                    satirlar.insert(("İçerik", "veri yok (şifreli, iCloud anahtarı gerekir)"), at: 0)
                default:
                    break
                }
                if bas + uzunluk > b.count {
                    satirlar.append(("Not", "eksik paket"))
                }
                sonuc.append(BTCozum(tur: "Olası Apple \(ad)", satirlar: satirlar, kisa: kisa))
            }
            i = bas + uzunluk
        }
        return sonuc
    }

    private static func pilMetni(_ v: UInt8) -> String {
        if v == 0x0F { return "veri yok (bağlı değil)" }
        if v <= 10 { return "~%\(Int(v) * 10)" }
        return "veri yok (geçersiz değer)"
    }

    private static func airpods(_ p: [UInt8]) -> ([(String, String)], String?) {
        guard p.count >= 6, p[0] == 0x01 else {
            return ([("Pil", "veri yok (paket formatı tanınmadı)")], "Apple uyumlu kulaklık (olası)")
        }
        var s: [(String, String)] = []
        let model = (UInt16(p[1]) << 8) | UInt16(p[2])
        let kodMetni = String(format: "0x%04X", Int(model))
        let modelAdi = airpodsModelleri[model]
        if let ad = modelAdi {
            s.append(("Model", "\(ad) (\(kodMetni)), kesin değil"))
        } else {
            s.append(("Model", "bilinmeyen model (\(kodMetni)), pil yorumu kesin değil"))
        }
        s.append(("Durum baytı", String(format: "0x%02X", Int(p[3]))))
        let ters = (p[3] & 0x20) == 0
        let pil = p[4]
        let sol = ters ? (pil >> 4) : (pil & 0x0F)
        let sag = ters ? (pil & 0x0F) : (pil >> 4)
        let sarj = p[5] >> 4
        let kilif = p[5] & 0x0F
        let solSarj = (sarj & (ters ? 0x02 : 0x01)) != 0
        let sagSarj = (sarj & (ters ? 0x01 : 0x02)) != 0
        let kilifSarj = (sarj & 0x04) != 0
        s.append(("Sol kulaklık", pilMetni(sol) + (solSarj && sol <= 10 ? " (şarj oluyor)" : "")))
        s.append(("Sağ kulaklık", pilMetni(sag) + (sagSarj && sag <= 10 ? " (şarj oluyor)" : "")))
        s.append(("Kılıf", pilMetni(kilif) + (kilifSarj && kilif <= 10 ? " (şarj oluyor)" : "")))
        if p.count >= 7 {
            s.append(("Kapak sayacı", "\(p[6])"))
        }
        if p.count < 25 {
            s.append(("Orijinallik", "paket boyu standart dışı (\(p.count)/25 bayt), klon olabilir, kesin değil"))
        } else if p[9..<25].allSatisfy({ $0 == 0 }) {
            s.append(("Orijinallik", "şifreli bölüm boş, klon olabilir, kesin değil"))
        } else {
            s.append(("Orijinallik", "veri yok (reklamdan ayırt edilemiyor)"))
        }
        let kisa = modelAdi.map { "\($0) (olası)" } ?? "Apple uyumlu kulaklık (bilinmeyen model)"
        return (s, kisa)
    }

    private static func nearbyInfo(_ p: [UInt8]) -> [(String, String)] {
        guard let ilk = p.first else {
            return [("Etkinlik", "veri yok (boş paket)")]
        }
        let eylem = ilk & 0x0F
        let e = nearbyEylemleri[eylem] ?? String(format: "bilinmeyen kod 0x%02X", Int(eylem))
        return [
            ("Etkinlik", "\(e) (kesin değil)"),
            ("Durum bayrakları", String(format: "0x%X", Int(ilk >> 4)))
        ]
    }

    private static func findMy(_ p: [UInt8]) -> [(String, String)] {
        guard let ilk = p.first else {
            return [("Durum", "veri yok (boş paket)")]
        }
        let pilAdlari = ["dolu", "orta", "düşük", "çok düşük"]
        let pil = Int((ilk >> 6) & 0x03)
        let yakinlik = p.count >= 22
            ? "sahibinden ayrı olabilir (uzun paket, kesin değil)"
            : "sahibinin yakınında olabilir (kısa paket, kesin değil)"
        return [
            ("Pil", "\(pilAdlari[pil]) (kesin değil)"),
            ("Sahip", yakinlik)
        ]
    }

    private static func iBeacon(_ p: [UInt8]) -> BTCozum {
        let uuid = CBUUID(data: Data(p[0..<16])).uuidString
        return BTCozum(tur: "iBeacon", satirlar: [
            ("UUID", uuid),
            ("Major", "\(sayi(p[16..<18]))"),
            ("Minor", "\(sayi(p[18..<20]))"),
            ("1 m gücü", "\(Int8(bitPattern: p[20])) dBm")
        ], kisa: "iBeacon işaretçi")
    }

    // MARK: - Microsoft Swift Pair

    private static func swiftPair(_ b: [UInt8]) -> BTCozum? {
        guard b.count >= 5, b[0] == 0x06, b[1] == 0x00, b[2] == 0x03 else { return nil }
        let alt = b[3]
        var s: [(String, String)] = []
        switch alt {
        case 0x00:
            s.append(("Tür", "Yalnız Bluetooth LE"))
            if b.count > 5, let ad = String(bytes: b[5...], encoding: .utf8), !ad.isEmpty {
                s.append(("Görünen ad", ad))
            } else {
                s.append(("Görünen ad", "veri yok (pakette ad yok)"))
            }
        case 0x01, 0x02:
            s.append(("Tür", alt == 0x01 ? "LE + Classic" : "Classic"))
            s.append(("Ek veri", hex(b[5...])))
            s.append(("Ayrıntı", "veri yok (format bilinmiyor)"))
        default:
            s.append(("Tür", String(format: "veri yok (alt senaryo 0x%02X bilinmiyor)", Int(alt))))
        }
        return BTCozum(tur: "Microsoft Swift Pair", satirlar: s, kisa: "Windows eşleştirme aksesuarı")
    }

    // MARK: - Govee

    private static func govee(_ b: [UInt8]) -> BTCozum? {
        guard b.count >= 2, b[0] == 0x88, b[1] == 0xEC else { return nil }
        if b.count == 8 {
            var v = (UInt32(b[3]) << 16) | (UInt32(b[4]) << 8) | UInt32(b[5])
            var negatif = false
            if v & 0x800000 != 0 {
                negatif = true
                v ^= 0x800000
            }
            var t = Double(v / 1000) / 10
            if negatif { t = -t }
            let h = Double(v % 1000) / 10
            return BTCozum(tur: "Govee sensörü", satirlar: [
                ("Model türü", "H5072/H5075 benzeri (tahmini)"),
                ("Sıcaklık", String(format: "%.1f °C", t)),
                ("Nem", String(format: "%.1f", h) + " %"),
                ("Pil", "%\(b[6])")
            ])
        }
        if b.count == 9 {
            let t = Double(Int16(bitPattern: le16(b, 3))) / 100
            let h = Double(le16(b, 5)) / 100
            return BTCozum(tur: "Govee sensörü", satirlar: [
                ("Model türü", "H5074 benzeri (tahmini)"),
                ("Sıcaklık", String(format: "%.2f °C", t)),
                ("Nem", String(format: "%.2f", h) + " %"),
                ("Pil", "%\(b[7])")
            ])
        }
        return BTCozum(tur: "Govee sensörü", satirlar: [
            ("Durum", "veri yok (format bilinmiyor)"),
            ("Veri", hex(b[...]))
        ])
    }

    // MARK: - RuuviTag

    private static func ruuvi(_ b: [UInt8]) -> BTCozum? {
        guard b.count >= 3, b[0] == 0x99, b[1] == 0x04 else { return nil }
        let f = b[2]
        if f == 0x05, b.count >= 20 {
            var s: [(String, String)] = [("Format", "5 (RAWv2)")]
            let tHam = Int16(bitPattern: be16(b, 3))
            s.append(("Sıcaklık", tHam == Int16.min ? "veri yok (geçersiz)" : String(format: "%.2f °C", Double(tHam) * 0.005)))
            let hHam = be16(b, 5)
            s.append(("Nem", hHam == 0xFFFF ? "veri yok (geçersiz)" : String(format: "%.2f", Double(hHam) * 0.0025) + " %"))
            let pHam = be16(b, 7)
            s.append(("Basınç", pHam == 0xFFFF ? "veri yok (geçersiz)" : String(format: "%.2f hPa", (Double(pHam) + 50000) / 100)))
            let ax = Int16(bitPattern: be16(b, 9))
            let ay = Int16(bitPattern: be16(b, 11))
            let az = Int16(bitPattern: be16(b, 13))
            s.append(("İvme (x/y/z)", "\(ax) / \(ay) / \(az) mG"))
            let guc = be16(b, 15)
            let mv = Int(guc >> 5)
            s.append(("Pil", mv == 2047 ? "veri yok (geçersiz)" : "\(mv + 1600) mV"))
            s.append(("TX gücü", "\(Int(guc & 0x1F) * 2 - 40) dBm"))
            s.append(("Hareket sayacı", "\(b[17])"))
            s.append(("Ölçüm no", "\(be16(b, 18))"))
            if b.count >= 26 {
                s.append(("MAC", mac(b[20..<26], ters: false)))
            }
            return BTCozum(tur: "RuuviTag", satirlar: s)
        }
        if f == 0x03, b.count >= 16 {
            let isaret: Double = (b[4] & 0x80) != 0 ? -1 : 1
            let t = isaret * (Double(b[4] & 0x7F) + Double(b[5]) / 100)
            let ax = Int16(bitPattern: be16(b, 8))
            let ay = Int16(bitPattern: be16(b, 10))
            let az = Int16(bitPattern: be16(b, 12))
            return BTCozum(tur: "RuuviTag", satirlar: [
                ("Format", "3 (RAWv1)"),
                ("Sıcaklık", String(format: "%.2f °C", t)),
                ("Nem", String(format: "%.1f", Double(b[3]) * 0.5) + " %"),
                ("Basınç", String(format: "%.2f hPa", (Double(be16(b, 6)) + 50000) / 100)),
                ("İvme (x/y/z)", "\(ax) / \(ay) / \(az) mG"),
                ("Pil", "\(be16(b, 14)) mV")
            ])
        }
        return BTCozum(tur: "RuuviTag", satirlar: [
            ("Durum", String(format: "veri yok (format 0x%02X bilinmiyor)", Int(f))),
            ("Veri", hex(b[...]))
        ])
    }

    // MARK: - Xiaomi

    private static func xiaomi(_ b: [UInt8]) -> BTCozum {
        guard b.count >= 5 else {
            return BTCozum(tur: "Xiaomi MiBeacon", satirlar: [("Durum", "veri yok (eksik paket)")])
        }
        var s: [(String, String)] = []
        let fc = le16(b, 0)
        s.append(("Ürün kimliği", String(format: "0x%04X", Int(le16(b, 2)))))
        s.append(("Sayaç", "\(b[4])"))
        let sifreli = (fc & 0x0008) != 0
        var i = 5
        if (fc & 0x0010) != 0 {
            if b.count >= i + 6 {
                s.append(("MAC", mac(b[i..<(i + 6)], ters: true)))
            }
            i += 6
        }
        if (fc & 0x0020) != 0, i < b.count {
            let yetenek = b[i]
            i += 1
            if (yetenek & 0x20) != 0 { i += 2 }
        }
        if sifreli {
            s.append(("Ölçüm", "veri yok (şifreli, anahtar gerekli)"))
        } else if (fc & 0x0040) != 0 {
            var bulundu = false
            while i + 3 <= b.count {
                let oid = le16(b, i)
                let boy = Int(b[i + 2])
                let bas = i + 3
                guard bas + boy <= b.count else {
                    s.append(("Not", "eksik paket"))
                    break
                }
                let d = Array(b[bas..<(bas + boy)])
                bulundu = true
                switch oid {
                case 0x1004 where boy >= 2:
                    s.append(("Sıcaklık", String(format: "%.1f °C", Double(Int16(bitPattern: le16(d, 0))) / 10)))
                case 0x1006 where boy >= 2:
                    s.append(("Nem", String(format: "%.1f", Double(le16(d, 0)) / 10) + " %"))
                case 0x100A where boy >= 1:
                    s.append(("Pil", "%\(d[0])"))
                case 0x100D where boy >= 4:
                    s.append(("Sıcaklık", String(format: "%.1f °C", Double(Int16(bitPattern: le16(d, 0))) / 10)))
                    s.append(("Nem", String(format: "%.1f", Double(le16(d, 2)) / 10) + " %"))
                case 0x1007 where boy >= 3:
                    s.append(("Işık", "\(le24(d, 0)) lux"))
                case 0x1008 where boy >= 1:
                    s.append(("Toprak nemi", "%\(d[0])"))
                case 0x1009 where boy >= 2:
                    s.append(("İletkenlik", "\(le16(d, 0)) µS/cm"))
                default:
                    s.append((String(format: "Nesne 0x%04X", Int(oid)), "veri yok (format bilinmiyor): " + hex(d[...])))
                }
                i = bas + boy
            }
            if !bulundu {
                s.append(("Ölçüm", "veri yok (pakette ölçüm yok)"))
            }
        } else {
            s.append(("Ölçüm", "veri yok (pakette ölçüm yok)"))
        }
        return BTCozum(tur: "Xiaomi MiBeacon", satirlar: s)
    }

    private static func atc(_ b: [UInt8]) -> BTCozum {
        if b.count == 13 {
            return BTCozum(tur: "Xiaomi sensör (ATC yazılımı)", satirlar: [
                ("MAC", mac(b[0..<6], ters: false)),
                ("Sıcaklık", String(format: "%.1f °C", Double(Int16(bitPattern: be16(b, 6))) / 10)),
                ("Nem", "%\(b[8])"),
                ("Pil", "%\(b[9]) (\(be16(b, 10)) mV)"),
                ("Sayaç", "\(b[12])")
            ])
        }
        if b.count >= 15 {
            return BTCozum(tur: "Xiaomi sensör (pvvx yazılımı)", satirlar: [
                ("MAC", mac(b[0..<6], ters: true)),
                ("Sıcaklık", String(format: "%.2f °C", Double(Int16(bitPattern: le16(b, 6))) / 100)),
                ("Nem", String(format: "%.2f", Double(le16(b, 8)) / 100) + " %"),
                ("Pil", "%\(b[12]) (\(le16(b, 10)) mV)"),
                ("Sayaç", "\(b[13])")
            ])
        }
        return BTCozum(tur: "Çevresel sensör (181A)", satirlar: [
            ("Durum", "veri yok (format bilinmiyor)"),
            ("Veri", hex(b[...]))
        ])
    }

    // MARK: - BTHome

    private static func bthome(_ b: [UInt8]) -> BTCozum {
        guard let ilk = b.first else {
            return BTCozum(tur: "BTHome", satirlar: [("Durum", "veri yok (boş paket)")])
        }
        let surum = ilk >> 5
        var s: [(String, String)] = [("Sürüm", "\(surum)")]
        if surum != 2 {
            s.append(("Ölçüm", "veri yok (format bilinmiyor, sürüm \(surum))"))
            return BTCozum(tur: "BTHome", satirlar: s)
        }
        if (ilk & 0x01) != 0 {
            s.append(("Ölçüm", "veri yok (şifreli, anahtar gerekli)"))
            return BTCozum(tur: "BTHome", satirlar: s)
        }
        var i = 1
        while i < b.count {
            let id = b[i]
            i += 1
            guard let n = bthomeNesneleri[id] else {
                s.append((String(format: "Nesne 0x%02X", Int(id)), "veri yok (format bilinmiyor, kalan veri çözülmedi)"))
                break
            }
            guard i + n.boy <= b.count else {
                s.append(("Not", "eksik paket"))
                break
            }
            var v: Int64 = 0
            for k in 0..<n.boy {
                v |= Int64(b[i + k]) << (8 * k)
            }
            if n.isaretli {
                let bit = Int64(1) << (8 * n.boy - 1)
                if (v & bit) != 0 { v -= bit << 1 }
            }
            let deger = Double(v) * n.carpan
            let metin = String(format: "%.\(n.basamak)f", deger)
            s.append((n.ad, n.birim.isEmpty ? metin : "\(metin) \(n.birim)"))
            i += n.boy
        }
        if s.count == 1 {
            s.append(("Ölçüm", "veri yok (pakette ölçüm yok)"))
        }
        return BTCozum(tur: "BTHome", satirlar: s)
    }

    // MARK: - Eddystone / Fast Pair

    private static func eddystone(_ b: [UInt8]) -> BTCozum? {
        guard b.count >= 2 else { return nil }
        let guc = "\(Int8(bitPattern: b[1])) dBm"
        let kisa = "Eddystone işaretçi"
        switch b[0] {
        case 0x00 where b.count >= 18:
            return BTCozum(tur: "Eddystone UID", satirlar: [
                ("Namespace", hex(b[2..<12])),
                ("Instance", hex(b[12..<18])),
                ("0 m gücü", guc)
            ], kisa: kisa)
        case 0x10 where b.count >= 3:
            return BTCozum(tur: "Eddystone URL", satirlar: [
                ("Adres", url(b)),
                ("0 m gücü", guc)
            ], kisa: kisa)
        case 0x20:
            return tlm(b)
        case 0x30 where b.count >= 10:
            return BTCozum(tur: "Eddystone EID", satirlar: [
                ("Geçici kimlik", hex(b[2..<10])),
                ("0 m gücü", guc)
            ], kisa: kisa)
        default:
            return BTCozum(tur: "Eddystone (çözülemedi)", satirlar: [("Veri", hex(b[0...]))], kisa: kisa)
        }
    }

    private static func url(_ b: [UInt8]) -> String {
        let onekler = ["http://www.", "https://www.", "http://", "https://"]
        let ekler = [".com/", ".org/", ".edu/", ".net/", ".info/", ".biz/", ".gov/",
                     ".com", ".org", ".edu", ".net", ".info", ".biz", ".gov"]
        let sema = Int(b[2])
        guard sema < onekler.count else { return "veri yok (bilinmeyen şema)" }
        var s = onekler[sema]
        for x in b.dropFirst(3) {
            if Int(x) < ekler.count {
                s += ekler[Int(x)]
            } else if x > 0x20 && x < 0x7F {
                s.append(Character(UnicodeScalar(x)))
            }
        }
        return s
    }

    private static func tlm(_ b: [UInt8]) -> BTCozum {
        guard b.count >= 14, b[1] == 0x00 else {
            return BTCozum(tur: "Eddystone TLM", satirlar: [("Durum", "veri yok (şifreli veya eksik)")], kisa: "Eddystone işaretçi")
        }
        let mv = sayi(b[2..<4])
        let ham = UInt16(sayi(b[4..<6]))
        let pil = mv == 0 ? "veri yok (desteklenmiyor)" : "\(mv) mV"
        let sicaklik = ham == 0x8000
            ? "veri yok (desteklenmiyor)"
            : String(format: "%.2f °C", Double(Int16(bitPattern: ham)) / 256.0)
        let saniye = Double(sayi(b[10..<14])) / 10.0
        return BTCozum(tur: "Eddystone TLM", satirlar: [
            ("Pil", pil),
            ("Sıcaklık", sicaklik),
            ("Yayın sayısı", "\(sayi(b[6..<10]))"),
            ("Çalışma süresi", String(format: "%.0f sn", saniye))
        ], kisa: "Eddystone işaretçi")
    }

    private static func fastPair(_ b: [UInt8]) -> BTCozum? {
        guard !b.isEmpty else { return nil }
        let kisa = "Fast Pair kulaklık/aksesuar (olası)"
        if b.count == 3 {
            return BTCozum(tur: "Google Fast Pair", satirlar: [
                ("Durum", "eşleştirme modunda"),
                ("Model kimliği", String(format: "0x%06X", Int(sayi(b[0...])))),
                ("Model adı", "veri yok (Google veritabanı gerekir)")
            ], kisa: kisa)
        }
        return BTCozum(tur: "Google Fast Pair", satirlar: [
            ("Durum", "eşleştirilmiş, hesap verisi yayınlıyor"),
            ("Model kimliği", "veri yok (eşleştirme modunda değil)"),
            ("Veri", hex(b[0...]))
        ], kisa: kisa)
    }
}

struct BTCozumBolumu: View {
    let reklam: [String: Any]

    var body: some View {
        let liste = BTCozumleyici.coz(reklam)
        Section("Çözümlenen reklam") {
            if liste.isEmpty {
                Text("veri yok (tanınan biçim yok)")
                    .foregroundColor(.secondary)
            }
            ForEach(Array(liste.enumerated()), id: \.offset) { _, c in
                VStack(alignment: .leading, spacing: 3) {
                    Text(c.tur)
                        .font(.footnote.weight(.semibold))
                    if let k = c.kisa {
                        Text("Tahmini tür: \(k)")
                            .font(.caption)
                            .foregroundColor(.blue)
                    }
                    ForEach(Array(c.satirlar.enumerated()), id: \.offset) { _, s in
                        Text("\(s.0): \(s.1)")
                            .font(.caption)
                            .textSelection(.enabled)
                    }
                }
            }
            Text("iBeacon: veri yok (iOS gizliyor)")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}
