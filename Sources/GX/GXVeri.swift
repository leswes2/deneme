// Sources/GX/GXVeri.swift
import Foundation
import SwiftUI

// MARK: - Güven seviyesi

enum GXGuven: Int, Codable, Comparable {
    case zayif = 1
    case orta = 2
    case guclu = 3

    static func < (a: GXGuven, b: GXGuven) -> Bool { a.rawValue < b.rawValue }

    var etiket: String {
        switch self {
        case .guclu: return "GÜÇLÜ"
        case .orta: return "ORTA"
        case .zayif: return "ZAYIF"
        }
    }
}

// MARK: - Bulgu türü

enum GXTur: String, Codable, CaseIterable {
    case ad
    case foto
    case eposta
    case kullaniciAdi
    case hesap
    case konum
    case yorum
    case tarih
    case anahtar
    case kimlik
    case diger

    var baslik: String {
        switch self {
        case .ad: return "Ad"
        case .foto: return "Fotoğraf"
        case .eposta: return "E-posta"
        case .kullaniciAdi: return "Kullanıcı adı"
        case .hesap: return "Bağlı hesap"
        case .konum: return "Konum"
        case .yorum: return "Yorum / içerik"
        case .tarih: return "Tarih"
        case .anahtar: return "Anahtar (PGP vb.)"
        case .kimlik: return "Kimlik (Gaia ID vb.)"
        case .diger: return "Diğer"
        }
    }
}

// MARK: - Bulgu

struct GXBulgu: Identifiable, Codable, Hashable {
    var id = UUID()
    var modul: String
    var tur: GXTur
    var deger: String
    var kaynak: String
    var guven: GXGuven
    var zaman: Date
    var aciklama: String

    init(modul: String, tur: GXTur, deger: String, kaynak: String = "",
         guven: GXGuven, aciklama: String = "") {
        self.modul = modul
        self.tur = tur
        self.deger = deger
        self.kaynak = kaynak
        self.guven = guven
        self.zaman = Date()
        self.aciklama = aciklama
    }

    /// Aynı bilgiyi tekrar saymamak için anahtar
    var anahtar: String {
        tur.rawValue + "|" + deger.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Girdi

struct GXGiris: Codable {
    var eposta: String = ""
    var gaiaID: String = ""

    static func epostaTemizle(_ ham: String) -> String? {
        let e = ham.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let kalip = "^[a-z0-9._%+-]+@[a-z0-9.-]+\\.[a-z]{2,}$"
        if e.range(of: kalip, options: .regularExpression) == nil { return nil }
        return e
    }

    static func gaiaTemizle(_ ham: String) -> String? {
        let g = ham.trimmingCharacters(in: .whitespacesAndNewlines)
        if g.count < 10 || g.count > 30 { return nil }
        if !g.allSatisfy({ $0.isNumber }) { return nil }
        return g
    }

    var bos: Bool { eposta.isEmpty && gaiaID.isEmpty }
}

// MARK: - Modül durumu

enum GXDurum: Equatable {
    case bekliyor
    case calisiyor
    case bitti(Int)
    case veriYok(String)
    case hata(String)

    var metin: String {
        switch self {
        case .bekliyor: return "sırada"
        case .calisiyor: return "çalışıyor…"
        case .bitti(let n): return "\(n) bulgu"
        case .veriYok(let s): return "veri yok (\(s))"
        case .hata(let s): return "hata (\(s))"
        }
    }

    var bittiMi: Bool {
        switch self {
        case .bekliyor, .calisiyor: return false
        default: return true
        }
    }
}

// MARK: - Modül protokolü

protocol GXModul {
    var ad: String { get }
    func calistir(_ giris: GXGiris, _ rapor: GXRapor) async
}

// MARK: - Rapor

@MainActor
final class GXRapor: ObservableObject {
    @Published private(set) var bulgular: [GXBulgu] = []
    @Published private(set) var durumlar: [String: GXDurum] = [:]
    @Published var giris = GXGiris()
    @Published private(set) var baslangic = Date()

    func sifirla(_ yeni: GXGiris, modulAdlari: [String]) {
        giris = yeni
        bulgular = []
        baslangic = Date()
        var d: [String: GXDurum] = [:]
        for m in modulAdlari { d[m] = .bekliyor }
        durumlar = d
    }

    /// Yeni ise ekler, aynı bilgi varsa güveni yüksek olanı tutar. Yeni eklendiyse true döner.
    @discardableResult
    func ekle(_ b: GXBulgu) -> Bool {
        let temiz = b.deger.trimmingCharacters(in: .whitespacesAndNewlines)
        if temiz.isEmpty { return false }
        var k = b
        k.deger = temiz
        if let i = bulgular.firstIndex(where: { $0.anahtar == k.anahtar }) {
            if k.guven > bulgular[i].guven {
                bulgular[i].guven = k.guven
                if !k.kaynak.isEmpty { bulgular[i].kaynak = k.kaynak }
                if !k.aciklama.isEmpty { bulgular[i].aciklama = k.aciklama }
            }
            return false
        }
        bulgular.append(k)
        return true
    }

    func durumYaz(_ modul: String, _ d: GXDurum) {
        durumlar[modul] = d
    }

    func bulguSayisi(_ modul: String) -> Int {
        bulgular.filter { $0.modul == modul }.count
    }

    var bitti: Bool {
        !durumlar.isEmpty && durumlar.values.allSatisfy { $0.bittiMi }
    }

    var sirali: [GXBulgu] {
        bulgular.sorted {
            if $0.guven != $1.guven { return $0.guven > $1.guven }
            if $0.tur != $1.tur { return $0.tur.rawValue < $1.tur.rawValue }
            return $0.deger < $1.deger
        }
    }

    func turBulgulari(_ t: GXTur) -> [GXBulgu] {
        sirali.filter { $0.tur == t }
    }

    // MARK: Çıktı

    private struct Disari: Codable {
        var olusturma: Date
        var giris: GXGiris
        var durumlar: [String: String]
        var bulgular: [GXBulgu]
    }

    func json() -> String {
        var d: [String: String] = [:]
        for (k, v) in durumlar { d[k] = v.metin }
        let paket = Disari(olusturma: Date(), giris: giris, durumlar: d, bulgular: sirali)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(paket), let s = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return s
    }

    func metin() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        var s = "GX raporu · " + f.string(from: Date()) + "\n"
        if !giris.eposta.isEmpty { s += "E-posta: " + giris.eposta + "\n" }
        if !giris.gaiaID.isEmpty { s += "Gaia ID: " + giris.gaiaID + "\n" }
        s += "\nModüller:\n"
        for k in durumlar.keys.sorted() {
            s += "- " + k + ": " + (durumlar[k]?.metin ?? "") + "\n"
        }
        s += "\nBulgular:\n"
        if bulgular.isEmpty { s += "veri yok (hiçbir modül bulgu döndürmedi)\n" }
        for b in sirali {
            s += "[" + b.guven.etiket + "] " + b.tur.baslik + ": " + b.deger
            s += " (" + b.modul + ")"
            if !b.kaynak.isEmpty { s += "\n    kaynak: " + b.kaynak }
            if !b.aciklama.isEmpty { s += "\n    not: " + b.aciklama }
            s += "\n"
        }
        return s
    }
}
