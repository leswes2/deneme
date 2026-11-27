// Sources/Saber/SBCanli.swift
import Foundation

/// Sohbet sırasında canlı internet taraması.
enum SBCanli {

    struct Sonuc {
        let sayfa: Int
        let sebep: String?
    }

    private static let azamiSayfa = 3

    /// Cümle kullanılabilir mi? Sıkı filtre.
    private static func uygunCumle(_ t: String) -> Bool {
        if t.count < 40 || t.count > 420 { return false }
        let w = t.split(separator: " ")
        if w.count < 6 { return false }
        if !SBOzet.temizMi(t) { return false }
        if t.contains("?") || t.hasSuffix(":") { return false }
        guard let ilk = t.first, ilk.isUppercase else { return false }
        var buyuk = 0
        for x in w {
            if let f = x.first, f.isUppercase { buyuk += 1 }
        }
        if Double(buyuk) / Double(w.count) > 0.5 { return false }
        return true
    }

    private static func temizCumleler(_ metin: String) -> [String] {
        var out: [String] = []
        var gorulen = Set<String>()
        for c in SBOzet.cumleBol(String(metin.prefix(30000))) {
            let t = SBOzet.temizle(c)
            if !uygunCumle(t) { continue }
            let imza = String(SBMetin.kucuk(t).prefix(60))
            if !gorulen.insert(imza).inserted { continue }
            out.append(t)
            if out.count >= 60 { break }
        }
        return out
    }

    private static func hostAl(_ u: URL) -> String {
        var h = u.host?.lowercased() ?? ""
        if h.hasPrefix("www.") { h = String(h.dropFirst(4)) }
        return h
    }

    /// Konuyu internette arar, temiz sayfaları kaydeder.
    static func tara(_ konu: String) async -> Sonuc {
        let k = konu.trimmingCharacters(in: .whitespacesAndNewlines)
        if k.count < 3 { return Sonuc(sayfa: 0, sebep: "konu anlaşılamadı") }

        let yasakli = SBAyar.yasakli
        let arama = await SBAg.ara(k, yasakli: yasakli)
        if arama.sonuclar.isEmpty {
            return Sonuc(sayfa: 0, sebep: arama.sebep ?? "arama sonucu yok")
        }

        // Vikipedi önce, sonra diğerleri
        let wiki = arama.sonuclar.filter { $0.url.contains("wikipedia.org") }
        let diger = arama.sonuclar.filter { !$0.url.contains("wikipedia.org") }
        let sirali = wiki + diger

        var kaydedilen = 0
        var gorulen = Set<String>()
        var sebepler: [String] = []

        for r in sirali {
            if kaydedilen >= azamiSayfa { break }
            if !gorulen.insert(r.url).inserted { continue }
            guard let u = URL(string: r.url) else { continue }
            do {
                let p = try await SBAg.sayfaGetir(u, yasakli: yasakli)
                if !p.dil.isEmpty && !p.dil.hasPrefix("tr") {
                    sebepler.append("yabancı dilli sayfa elendi")
                    continue
                }
                let temiz = temizCumleler(p.metin)
                if temiz.count < 3 {
                    sebepler.append("temiz cümle yetersiz")
                    continue
                }
                var baslik = SBOzet.temizle(p.baslik)
                if baslik.isEmpty { baslik = SBOzet.temizle(r.baslik) }
                let metin = temiz.joined(separator: "\n")
                if SBBilgi.sayfaKaydet(url: r.url, host: hostAl(u), baslik: baslik, metin: metin, dil: "tr") {
                    kaydedilen += 1
                }
            } catch let h as SBAgHata {
                sebepler.append(h.sebep)
            } catch {
                sebepler.append("ağ hatası")
            }
        }

        if kaydedilen == 0 {
            return Sonuc(sayfa: 0, sebep: sebepler.first ?? "uygun Türkçe sayfa bulunamadı")
        }
        return Sonuc(sayfa: kaydedilen, sebep: nil)
    }
}
