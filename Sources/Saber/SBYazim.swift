// Sources/Saber/SBYazim.swift
import Foundation

enum SBYazim {

    struct Sonuc {
        let anahtarlar: [String]
        let notlar: [String]
    }

    private static func katla(_ s: String) -> String {
        var out = ""
        for c in SBMetin.kucuk(s) {
            switch c {
            case "ç": out.append("c")
            case "ğ": out.append("g")
            case "ı": out.append("i")
            case "ö": out.append("o")
            case "ş": out.append("s")
            case "ü": out.append("u")
            case "â": out.append("a")
            case "î": out.append("i")
            case "û": out.append("u")
            default: out.append(c)
            }
        }
        return out
    }

    private static func mesafe(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var onceki = Array(0...b.count)
        for i in 1...a.count {
            var simdiki = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                let maliyet = a[i - 1] == b[j - 1] ? 0 : 1
                simdiki[j] = min(onceki[j] + 1, simdiki[j - 1] + 1, onceki[j - 1] + maliyet)
            }
            onceki = simdiki
        }
        return onceki[b.count]
    }

    private static func sozluk() -> [String] {
        var out: [String] = []
        var gorulen = Set<String>()
        for r in SBVeri.shared.sor("SELECT kelime FROM anahtar ORDER BY agirlik DESC LIMIT 5000") {
            let k = SBMetin.kucuk(r.s("kelime"))
            if k.count < 3 { continue }
            if gorulen.insert(k).inserted { out.append(k) }
        }
        return out
    }

    /// Yanlış yazılmış anahtar kelimeleri, öğrenilmiş kelimelere göre düzeltir.
    static func duzelt(_ keys: [String]) -> Sonuc {
        if keys.isEmpty { return Sonuc(anahtarlar: keys, notlar: []) }
        let soz = sozluk()
        if soz.isEmpty { return Sonuc(anahtarlar: keys, notlar: []) }
        let set = Set(soz)
        let katli: [String] = soz.map { katla($0) }

        var yeni: [String] = []
        var notlar: [String] = []

        for k in keys {
            let kk = SBMetin.kucuk(k)
            if kk.count < 4 || set.contains(kk) {
                yeni.append(kk)
                continue
            }
            // Ek almış doğru kelime: sözlükte başında aynı kelime varsa dokunma
            var ekli = false
            for w in soz where w.count >= 4 && kk.hasPrefix(w) {
                ekli = true
                break
            }
            if ekli {
                yeni.append(kk)
                continue
            }

            let kf = katla(kk)
            let kc = Array(kf)
            let sinir = kk.count >= 8 ? 2 : 1
            var en: Int? = nil
            var enMesafe = Int.max

            for (i, w) in soz.enumerated() {
                let wf = katli[i]
                if abs(wf.count - kf.count) > sinir { continue }
                let d = wf == kf ? 0 : mesafe(kc, Array(wf))
                if d <= sinir && d < enMesafe {
                    enMesafe = d
                    en = i
                    if d == 0 { break }
                }
            }

            if let i = en {
                yeni.append(soz[i])
                notlar.append("\(kk) → \(soz[i])")
            } else {
                yeni.append(kk)
            }
        }
        return Sonuc(anahtarlar: yeni, notlar: notlar)
    }
}
