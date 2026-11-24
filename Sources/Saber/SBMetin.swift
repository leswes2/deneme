// Sources/Saber/SBMetin.swift
import Foundation

enum SBMetin {
    static let durak: Set<String> = Set("""
    ve veya ile bu şu o bir de da ki mi mı mu mü için gibi daha çok en ama fakat ancak ise ya her ne ben sen
    biz siz onlar olan olarak kadar sonra önce var yok değil nasıl neden nedir kim hangi bana sana bunu şunu ona
    the a an and or of to in is are was for on with as by at from that this it be not you what how why who
    """.split(whereSeparator: { $0 == " " || $0 == "\n" }).map(String.init))

    static let trIpuc: Set<String> = Set("ve bir bu için ile da de çok olarak daha gibi ama ise olan kadar sonra her".split(separator: " ").map(String.init))
    static let enIpuc: Set<String> = Set("the and of to in is for with that this are was as on by from".split(separator: " ").map(String.init))

    static func kucuk(_ s: String) -> String {
        s.replacingOccurrences(of: "İ", with: "i").replacingOccurrences(of: "I", with: "ı").lowercased()
    }

    static func kelimeler(_ s: String, minUzun: Int = 3) -> [String] {
        var cikti: [String] = []
        var simdiki = ""
        for ch in kucuk(s) {
            if ch.isLetter || ch.isNumber || ch == "_" {
                simdiki.append(ch)
            } else if !simdiki.isEmpty {
                cikti.append(simdiki)
                simdiki = ""
            }
        }
        if !simdiki.isEmpty { cikti.append(simdiki) }
        return cikti.filter { k in k.count >= minUzun && !k.allSatisfy({ c in c.isNumber }) }
    }

    static func anahtarlar(_ s: String, n: Int = 8) -> [String] {
        var sayac: [String: Int] = [:]
        for k in kelimeler(s, minUzun: 4) where !durak.contains(k) {
            sayac[k, default: 0] += 1
        }
        let sirali = sayac.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
        return sirali.prefix(n).map { $0.key }
    }

    /// Türkçe ek çeşitliliği için uzun kelimelerde önek eşleşmesi.
    static func ftsSorgu(_ s: String, maks: Int = 12) -> String {
        var kel: [String] = []
        for k in kelimeler(s, minUzun: 3) {
            if durak.contains(k) || kel.contains(k) { continue }
            kel.append(k)
        }
        var parcalar: [String] = []
        for k0 in kel.prefix(maks) {
            let k = k0.replacingOccurrences(of: "\"", with: "")
            if k.isEmpty { continue }
            parcalar.append(k.count > 6 ? "\"\(String(k.prefix(6)))\"*" : "\"\(k)\"")
        }
        return parcalar.joined(separator: " OR ")
    }

    static func dilBul(_ m: String) -> String {
        let w = kelimeler(String(m.prefix(4000)), minUzun: 1)
        let tr = w.filter { trIpuc.contains($0) }.count
        let en = w.filter { enIpuc.contains($0) }.count
        if tr >= en && tr >= 5 { return "tr" }
        if en > tr && en >= 5 { return "en" }
        return "?"
    }

    static func benzerlik(_ a: String, _ b: String) -> Double {
        let x = Set(kelimeler(a)), y = Set(kelimeler(b))
        if x.isEmpty || y.isEmpty { return 0 }
        return Double(x.intersection(y).count) / Double(x.union(y).count)
    }

    static func cumleler(_ metin: String) -> [String] {
        var cikti: [String] = []
        for satir in metin.split(separator: "\n", omittingEmptySubsequences: true) {
            var simdiki = ""
            var sonBitis = false
            for ch in satir {
                if ch == " " && sonBitis {
                    if !simdiki.isEmpty { cikti.append(simdiki) }
                    simdiki = ""
                    sonBitis = false
                    continue
                }
                simdiki.append(ch)
                sonBitis = (ch == "." || ch == "!" || ch == "?")
            }
            if !simdiki.isEmpty { cikti.append(simdiki) }
        }
        return cikti
    }

    /// Sayfanın tamamını değil, sorguyla en çok örtüşen pencereyi döndürür.
    static func enIyiParca(_ metin: String, sorgu: String, uzunluk: Int = 900) -> String {
        let hedef = Set(kelimeler(sorgu).filter { !durak.contains($0) }.map { String($0.prefix(6)) })
        if metin.count <= uzunluk || hedef.isEmpty { return String(metin.prefix(uzunluk)) }
        let c = cumleler(metin)
        if c.isEmpty { return String(metin.prefix(uzunluk)) }
        var enSkor = -1
        var enI = 0
        for i in 0..<c.count {
            let pencere = c[i..<min(i + 4, c.count)].joined(separator: " ")
            let skor = Set(kelimeler(pencere)).filter { hedef.contains(String($0.prefix(6))) }.count
            if skor > enSkor {
                enSkor = skor
                enI = i
            }
        }
        return String(c[enI..<min(enI + 6, c.count)].joined(separator: " ").prefix(uzunluk))
    }
}
