// Sources/GX/GXEsle.swift
import Foundation

struct GXEsle: GXModul {
    let ad = "Eşleştirme"

    private enum Cins { case ad, kullanici, diger }

    private struct Aday {
        let sira: Int?          // rapordaki bulgu sırası (nil: sanal aday)
        let modul: String
        let norm: String
        let cins: Cins
    }

    func calistir(_ giris: GXGiris, _ rapor: GXRapor) async {
        await rapor.durumYaz(ad, .calisiyor)
        let mevcut = await rapor.bulgular

        var kayit: [Int: Set<String>] = [:]

        func isle(_ liste: [Aday], esik: Double, atla: (Aday, Aday) -> Bool = { _, _ in false }) {
            guard liste.count > 1 else { return }
            for i in 0..<liste.count {
                for j in (i + 1)..<liste.count {
                    let a = liste[i], b = liste[j]
                    if a.modul == b.modul { continue }
                    if a.sira == nil && b.sira == nil { continue }
                    if atla(a, b) { continue }
                    if a.norm.isEmpty || b.norm.isEmpty { continue }
                    if Self.benzerlik(a.norm, b.norm) >= esik {
                        if let s = a.sira { kayit[s, default: []].insert(b.modul) }
                        if let s = b.sira { kayit[s, default: []].insert(a.modul) }
                    }
                }
            }
        }

        // 1) Aynı / benzer ad
        var adlar: [Aday] = []
        // 2) Kullanıcı adı benzerliği (ad ve e-posta ön eki ile birlikte)
        var kullanicilar: [Aday] = []
        // 3) Aynı foto, 4) aynı hesap/URL
        var fotolar: [Aday] = []
        var urller: [Aday] = []

        for (i, b) in mevcut.enumerated() {
            switch b.tur {
            case .ad:
                let p = Self.parcala(b.deger)
                guard !p.isEmpty else { continue }
                adlar.append(Aday(sira: i, modul: b.modul,
                                  norm: p.sorted().joined(separator: " "), cins: .ad))
                let birlesik = p.joined()
                if birlesik.count >= 5 {
                    kullanicilar.append(Aday(sira: i, modul: b.modul, norm: birlesik, cins: .ad))
                }
            case .kullaniciAdi:
                let n = Self.parcala(b.deger).joined()
                if n.count >= 4 {
                    kullanicilar.append(Aday(sira: i, modul: b.modul, norm: n, cins: .kullanici))
                }
            case .foto:
                fotolar.append(Aday(sira: i, modul: b.modul, norm: Self.urlNorm(b.deger), cins: .diger))
            case .hesap:
                urller.append(Aday(sira: i, modul: b.modul, norm: Self.urlNorm(b.deger), cins: .diger))
            default:
                break
            }
        }

        if let ep = giris.eposta as String?, let at = ep.firstIndex(of: "@") {
            let n = Self.parcala(String(ep[ep.startIndex..<at])).joined()
            if n.count >= 4 {
                kullanicilar.append(Aday(sira: nil, modul: "Giriş e-postası", norm: n, cins: .kullanici))
            }
        }

        isle(adlar, esik: 0.85)
        isle(kullanicilar, esik: 0.8, atla: { $0.cins == .ad && $1.cins == .ad })
        isle(fotolar, esik: 1.0)
        isle(urller, esik: 1.0)

        // Güven yükselt
        var yukselen = 0
        for (sira, ilgili) in kayit.sorted(by: { $0.key < $1.key }) {
            guard sira < mevcut.count, !ilgili.isEmpty else { continue }
            let b = mevcut[sira]
            guard let yeni = GXGuven(rawValue: min(3, b.guven.rawValue + 1)), yeni > b.guven else { continue }
            let not = "Eşleşti: " + ilgili.sorted().joined(separator: ", ")
            let acik = b.aciklama.isEmpty ? not : b.aciklama + " · " + not
            let yb = GXBulgu(modul: b.modul, tur: b.tur, deger: b.deger,
                             kaynak: b.kaynak, guven: yeni, aciklama: acik)
            await rapor.ekle(yb)
            yukselen += 1
        }

        if yukselen > 0 {
            await rapor.durumYaz(ad, .bitti(yukselen))
        } else {
            await rapor.durumYaz(ad, .veriYok("eşleşme yok"))
        }
    }

    // MARK: - Yardımcılar

    private static func temizle(_ s: String) -> String {
        var t = s
        for k in ["İ", "I", "ı"] { t = t.replacingOccurrences(of: k, with: "i") }
        t = t.lowercased()
        return t.folding(options: [.diacriticInsensitive, .caseInsensitive],
                         locale: Locale(identifier: "tr"))
    }

    private static func parcala(_ s: String) -> [String] {
        let t = temizle(s)
        return t.split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map(String.init)
    }

    private static func urlNorm(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let r = t.range(of: "://") { t = String(t[r.upperBound...]) }
        if let q = t.firstIndex(of: "?") { t = String(t[t.startIndex..<q]) }
        if let h = t.firstIndex(of: "#") { t = String(t[t.startIndex..<h]) }
        if let e = t.lastIndex(of: "=") {
            let son = t[t.index(after: e)...]
            if !son.contains("/") { t = String(t[t.startIndex..<e]) }
        }
        while t.hasSuffix("/") { t.removeLast() }
        return t
    }

    private static func benzerlik(_ a: String, _ b: String) -> Double {
        if a == b { return 1.0 }
        let x = Array(a), y = Array(b)
        let m = max(x.count, y.count)
        if m == 0 { return 1.0 }
        return 1.0 - Double(lev(x, y)) / Double(m)
    }

    private static func lev(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var onceki = Array(0...b.count)
        var simdi = [Int](repeating: 0, count: b.count + 1)
        for i in 1...a.count {
            simdi[0] = i
            for j in 1...b.count {
                let maliyet = a[i - 1] == b[j - 1] ? 0 : 1
                simdi[j] = min(onceki[j] + 1, simdi[j - 1] + 1, onceki[j - 1] + maliyet)
            }
            swap(&onceki, &simdi)
        }
        return onceki[b.count]
    }
}
