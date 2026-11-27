// Sources/BTCozumleyici.swift
import SwiftUI
import CoreBluetooth

struct BTCozum {
    let tur: String
    let satirlar: [(String, String)]
}

enum BTCozumleyici {

    private static let appleTurleri: [UInt8: String] = [
        0x03: "AirPrint", 0x05: "AirDrop", 0x06: "HomeKit",
        0x07: "Yakınlık eşleştirme (AirPods vb.)", 0x08: "Hey Siri",
        0x09: "AirPlay hedefi", 0x0A: "AirPlay kaynağı", 0x0B: "Magic Switch (Watch)",
        0x0C: "Handoff", 0x0D: "Erişim noktası hedefi", 0x0E: "Erişim noktası kaynağı",
        0x0F: "Nearby Action", 0x10: "Nearby Info", 0x12: "Find My"
    ]

    static func coz(_ reklam: [String: Any]) -> [BTCozum] {
        var sonuc: [BTCozum] = []
        if let d = reklam[CBAdvertisementDataManufacturerDataKey] as? Data {
            sonuc += apple([UInt8](d))
        }
        if let sd = reklam[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
            if let d = sd[CBUUID(string: "FEAA")], let c = eddystone([UInt8](d)) {
                sonuc.append(c)
            }
            if let d = sd[CBUUID(string: "FE2C")], let c = fastPair([UInt8](d)) {
                sonuc.append(c)
            }
        }
        return sonuc
    }

    static func etiketler(_ reklam: [String: Any]) -> [String] {
        var l: [String] = []
        for c in coz(reklam) where !l.contains(c.tur) {
            l.append(c.tur)
        }
        return l
    }

    private static func hex(_ b: ArraySlice<UInt8>) -> String {
        if b.isEmpty { return "veri yok (boş)" }
        return BTTarayici.hex(Data(b))
    }

    private static func sayi(_ b: ArraySlice<UInt8>) -> UInt32 {
        b.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    private static func apple(_ b: [UInt8]) -> [BTCozum] {
        guard b.count >= 4, b[0] == 0x4C, b[1] == 0x00 else { return [] }
        var sonuc: [BTCozum] = []
        var i = 2
        while i + 1 < b.count {
            let tur = b[i]
            if tur == 0x01 {
                sonuc.append(BTCozum(tur: "Olası Apple arka plan servisi",
                                     satirlar: [("Veri", hex(b[i...]))]))
                break
            }
            let uzunluk = Int(b[i + 1])
            let bas = i + 2
            let son = min(bas + uzunluk, b.count)
            let veri = b[bas..<son]
            if tur == 0x02, veri.count >= 21 {
                sonuc.append(iBeacon([UInt8](veri)))
            } else {
                let ad = appleTurleri[tur] ?? String(format: "tür 0x%02X", Int(tur))
                var satirlar: [(String, String)] = [("Veri", hex(veri))]
                if tur == 0x07, veri.count >= 3 {
                    let p = [UInt8](veri)
                    satirlar.insert(("Model kodu", String(format: "0x%02X%02X", Int(p[1]), Int(p[2]))), at: 0)
                }
                if bas + uzunluk > b.count {
                    satirlar.append(("Not", "eksik paket"))
                }
                sonuc.append(BTCozum(tur: "Olası Apple \(ad)", satirlar: satirlar))
            }
            i = bas + uzunluk
        }
        return sonuc
    }

    private static func iBeacon(_ p: [UInt8]) -> BTCozum {
        let uuid = CBUUID(data: Data(p[0..<16])).uuidString
        return BTCozum(tur: "iBeacon", satirlar: [
            ("UUID", uuid),
            ("Major", "\(sayi(p[16..<18]))"),
            ("Minor", "\(sayi(p[18..<20]))"),
            ("1 m gücü", "\(Int8(bitPattern: p[20])) dBm")
        ])
    }

    private static func eddystone(_ b: [UInt8]) -> BTCozum? {
        guard b.count >= 2 else { return nil }
        let guc = "\(Int8(bitPattern: b[1])) dBm"
        switch b[0] {
        case 0x00 where b.count >= 18:
            return BTCozum(tur: "Eddystone UID", satirlar: [
                ("Namespace", hex(b[2..<12])),
                ("Instance", hex(b[12..<18])),
                ("0 m gücü", guc)
            ])
        case 0x10 where b.count >= 3:
            return BTCozum(tur: "Eddystone URL", satirlar: [
                ("Adres", url(b)),
                ("0 m gücü", guc)
            ])
        case 0x20:
            return tlm(b)
        case 0x30 where b.count >= 10:
            return BTCozum(tur: "Eddystone EID", satirlar: [
                ("Geçici kimlik", hex(b[2..<10])),
                ("0 m gücü", guc)
            ])
        default:
            return BTCozum(tur: "Eddystone (çözülemedi)", satirlar: [("Veri", hex(b[0...]))])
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
            return BTCozum(tur: "Eddystone TLM", satirlar: [("Durum", "veri yok (şifreli veya eksik)")])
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
        ])
    }

    private static func fastPair(_ b: [UInt8]) -> BTCozum? {
        guard !b.isEmpty else { return nil }
        if b.count == 3 {
            return BTCozum(tur: "Google Fast Pair", satirlar: [
                ("Model kimliği", String(format: "0x%06X", Int(sayi(b[0...])))),
                ("Model adı", "veri yok (Google veritabanı gerekir)")
            ])
        }
        return BTCozum(tur: "Google Fast Pair", satirlar: [
            ("Model kimliği", "veri yok (eşleştirme modunda değil)"),
            ("Veri", hex(b[0...]))
        ])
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
