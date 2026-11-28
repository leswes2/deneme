// Shared/EngelAyar.swift
import Foundation

enum EngelAyar {
    static let grupAdi = "group.com.leswes.klavye"
    private static let anahtarSMS = "smsFiltreAcik"
    private static let anahtarListe = "engelliNumaralar"

    // Her çağrıda yeni nesne: uzantı ile uygulama arasında eski değer okunmasın.
    private static var depo: UserDefaults? { UserDefaults(suiteName: grupAdi) }

    // Düğme ayarı. YAZMA sadece ana uygulamadan yapılır, uzantı sadece okur.
    static var smsFiltreAcik: Bool {
        get { depo?.bool(forKey: anahtarSMS) ?? false }
        set { depo?.set(newValue, forKey: anahtarSMS) }
    }

    // Engelli numaralar (+90 biçiminde). YAZMA sadece ana uygulamadan.
    static var engelliListe: [String] {
        get { depo?.stringArray(forKey: anahtarListe) ?? [] }
        set { depo?.set(newValue, forKey: anahtarListe) }
    }

    // 05xx, 5xx, 905xx, 00905xx, +905xx hepsini +905xxxxxxxxx yapar.
    // Harf içeren gönderen (BANKA gibi) veya tanınmayan biçim: nil.
    static func duzenle(_ ham: String) -> String? {
        let kirp = ham.trimmingCharacters(in: .whitespacesAndNewlines)
        if kirp.isEmpty { return nil }
        if kirp.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) }) { return nil }

        var d = String(kirp.unicodeScalars.filter { $0.value >= 48 && $0.value <= 57 })
        var uluslararasi = kirp.hasPrefix("+")
        if !uluslararasi && d.hasPrefix("00") {
            d = String(d.dropFirst(2))
            uluslararasi = true
        }

        let sonuc: String
        if uluslararasi {
            sonuc = "+" + d
        } else if d.count == 11 && d.hasPrefix("0") {
            sonuc = "+90" + String(d.dropFirst())
        } else if d.count == 10 && d.hasPrefix("5") {
            sonuc = "+90" + d
        } else if d.count == 12 && d.hasPrefix("90") {
            sonuc = "+" + d
        } else {
            return nil
        }
        let rakamSayisi = sonuc.count - 1
        return (8...15).contains(rakamSayisi) ? sonuc : nil
    }

    // Ana uygulama için: numara ekle. Geçersizse false.
    @discardableResult
    static func ekle(_ ham: String) -> Bool {
        guard let n = duzenle(ham) else { return false }
        var liste = engelliListe
        if !liste.contains(n) {
            liste.append(n)
            engelliListe = liste
        }
        return true
    }

    // Ana uygulama için: numara sil.
    static func sil(_ numara: String) {
        engelliListe = engelliListe.filter { $0 != numara }
    }

    static func engelliMi(_ gonderen: String) -> Bool {
        guard let n = duzenle(gonderen) else { return false }
        return Set(engelliListe).contains(n)
    }
}
