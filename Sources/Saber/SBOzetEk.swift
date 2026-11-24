// Sources/Saber/SBOzetEk.swift
import Foundation

extension SBOzet {

    private static let ekAtla: Set<String> = [
        "ne", "nedir", "kim", "kimdir", "nasıl", "neden", "niçin", "hangi", "anlat",
        "anlatır", "hakkında", "hakkındaki", "bana", "bilgi", "ver", "verir", "özetle",
        "özet", "yaz", "söyle", "söyler", "nerede", "nerelidir", "mi", "mı", "mu", "mü",
        "mısın", "misin", "musun", "müsün", "mıdır", "midir", "bir", "ile", "için", "ve",
        "araştır", "araştırır", "detay", "detaylı", "açıkla", "lütfen", "şunu", "bunu",
        "biliyor", "biliyorsun", "kaç", "yaşında", "zaman", "sence", "acaba", "demek"
    ]

    /// "Alan Walker aranıyor…" yazısı için konu adı.
    static func cevapKonusu(_ soru: String) -> String {
        let tr = Locale(identifier: "tr_TR")
        // Kesme işaretinden sonraki eki at: Walker'ın -> Walker
        let temiz = soru.replacingOccurrences(of: "['’‘`´]\\p{L}*",
                                              with: "",
                                              options: .regularExpression)
        let ham = temiz
            .split(whereSeparator: { !($0.isLetter || $0.isNumber) })
            .map { String($0) }

        var kelimeler: [String] = []
        var gorulen = Set<String>()
        for w in ham {
            if w.count < 2 { continue }
            let kucuk = w.lowercased(with: tr)
            if ekAtla.contains(kucuk) { continue }
            if !gorulen.insert(kucuk).inserted { continue }

            let hepsiBuyuk = w.count >= 2
                && w == w.uppercased(with: tr)
                && w.contains(where: { $0.isLetter })
            if hepsiBuyuk {
                kelimeler.append(w)
            } else {
                let ilk = String(w.prefix(1)).uppercased(with: tr)
                kelimeler.append(ilk + String(w.dropFirst()))
            }
            if kelimeler.count >= 4 { break }
        }

        if kelimeler.isEmpty { return "Bu konu" }
        var konu = kelimeler.joined(separator: " ")
        if konu.count > 40 {
            konu = String(konu.prefix(40)).trimmingCharacters(in: .whitespaces)
        }
        return konu
    }

    /// Ekranda gösterilecek "aranıyor" yazısı.
    static func aramaYazisi(_ soru: String) -> String {
        cevapKonusu(soru) + " aranıyor…"
    }
}
