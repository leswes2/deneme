// Sources/Saber/SBOzet.swift
import Foundation

enum SBOzet {

    struct Aday {
        let metin: String
        let url: String
        let host: String
        let kaynak: Int      // 0 olgu, 1 sayfa
        var puan: Double
    }

    // MARK: Sözlükler
    private static let trDurak: Set<String> = [
        "ve", "bir", "bu", "için", "ile", "de", "da", "olarak", "en", "çok", "daha", "gibi",
        "olan", "ise", "ancak", "sonra", "tarafından", "her", "ya", "ki", "var", "adlı",
        "kadar", "veya", "ama", "fakat", "ayrıca", "sonucu", "arasında", "içinde", "göre",
        "yılında", "değil", "olduğu", "edilir", "olarak", "bunun", "şu", "o", "ne", "hem"
    ]

    private static let yabDurak: Set<String> = [
        "the", "and", "of", "to", "is", "for", "with", "that", "this", "are", "was", "from",
        "by", "on", "as", "at", "an", "you", "your", "please", "thank", "then", "try", "again",
        "der", "die", "das", "und", "ist", "nicht", "von", "mit", "den", "dem", "ein", "eine",
        "im", "für", "auf", "sich", "wurde", "el", "los", "las", "una", "que", "por", "para",
        "com", "uma", "não", "são", "les", "des", "du", "une", "est", "pas", "sur", "dans",
        "pour", "della", "nel", "che", "con", "per", "lliure", "ajuda", "como", "se"
    ]

    private static let copIfade: [String] = [
        "log in", "login", "upload", "wizard", "returnto", "&amp;", "special:", "javascript",
        "cookie", "çerez", "wikipedia:", "vikipedi:", "kategori:", "şablon:", "dosya:",
        "yardım:", "{{", "}}", "]]", "[[", "\">", "mediawiki", "telif hakkı", "bu sayfa",
        "son düzenleme", "içeriğe geç", "oturum aç", "kaydol", "tüm hakları", "menüyü",
        "gezinti", "arama yap", "http://", "https://", "title=", "href", "<", ">", "|"
    ]

    private static let soruDurak: Set<String> = [
        "ne", "nedir", "kim", "kimdir", "nasıl", "neden", "niçin", "hangi", "anlat", "anlatır",
        "mısın", "misin", "hakkında", "bana", "bilgi", "ver", "özetle", "özet", "yaz", "söyle",
        "nerede", "nedr", "mi", "mı", "mu", "mü", "şu", "bu", "bir", "ile", "için", "ve",
        "biliyor", "biliyorsun", "var", "varmı", "detay", "detaylı", "açıkla", "hakkındaki"
    ]

    // MARK: Genel yardımcılar
    private static func ham(_ s: String) -> [String] {
        s.split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map { String($0) }
    }

    private static func hostBul(_ url: String) -> String {
        URL(string: url)?.host ?? ""
    }

    private static func kok(_ k: String) -> String {
        String(k.prefix(5))
    }

    private static func sinir(_ x: Double) -> Double {
        min(max(x, 0), 1)
    }

    // MARK: Metin temizleme
    static func temizle(_ s: String) -> String {
        var t = s
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"")
        t = t.replacingOccurrences(of: "\\[\\d+\\]", with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\s+([,.;:)])", with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\(\\s+", with: "(", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parantezDuzelt(_ s: String) -> String {
        var t = s
        let a = t.filter { $0 == "(" }.count
        let b = t.filter { $0 == ")" }.count
        if a > b, let r = t.range(of: "(", options: .backwards) {
            t = String(t[..<r.lowerBound]).trimmingCharacters(in: .whitespaces)
        }
        return t
    }

    private static func kisalt(_ s: String, _ maks: Int) -> String {
        if s.count <= maks { return s }
        let on = String(s.prefix(maks))
        if let r = on.range(of: " ", options: .backwards) {
            return String(on[..<r.lowerBound]) + "…"
        }
        return on + "…"
    }

    private static func noktala(_ s: String) -> String {
        guard let son = s.last else { return s }
        if son == "." || son == "!" || son == "?" || son == "…" { return s }
        return s + "."
    }

    // MARK: Cümle bölme
    static func cumleBol(_ metin: String) -> [String] {
        var out: [String] = []
        var cur = ""
        func bosalt() {
            let t = cur.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { out.append(t) }
            cur = ""
        }
        let ch = Array(metin)
        var i = 0
        while i < ch.count {
            let c = ch[i]
            cur.append(c)
            if c == "\n" {
                bosalt()
            } else if c == "." || c == "!" || c == "?" {
                let sonraki: Character = i + 1 < ch.count ? ch[i + 1] : " "
                if sonraki.isWhitespace {
                    var j = i + 1
                    while j < ch.count && ch[j].isWhitespace { j += 1 }
                    let basla: Character = j < ch.count ? ch[j] : "A"
                    let sonKelime = cur.split(separator: " ").last.map { String($0) } ?? ""
                    let kisaltma = (c == "." && sonKelime.count <= 3)
                    if !kisaltma && (basla.isUppercase || basla.isNumber || c != ".") {
                        bosalt()
                    }
                }
            }
            i += 1
        }
        bosalt()
        return out
    }

    // MARK: Dil ve çöp filtresi
    private static func dilSkoru(_ s: String) -> (tr: Int, yab: Int, latinDisi: Double) {
        var tr = 0
        var yab = 0
        for w in ham(s) {
            if trDurak.contains(SBMetin.kucuk(w)) { tr += 1 }
            if yabDurak.contains(w.lowercased()) { yab += 1 }
        }
        var harf = 0
        var disi = 0
        for u in s.unicodeScalars {
            if CharacterSet.letters.contains(u) {
                harf += 1
                if u.value > 0x24F { disi += 1 }
            }
        }
        let oran = harf == 0 ? 1.0 : Double(disi) / Double(harf)
        let trHarf = s.contains(where: { "çğıöşüÇĞİÖŞÜ".contains($0) })
        if trHarf { tr += 1 }
        return (tr, yab, oran)
    }

    private static func trKabul(_ s: String) -> Bool {
        let d = dilSkoru(s)
        if d.latinDisi > 0.2 { return false }
        if d.yab >= 2 { return false }
        if d.yab == 1 && d.tr == 0 { return false }
        return true
    }

    private static func cop(_ s: String) -> Bool {
        let low = s.lowercased()
        for x in copIfade where low.contains(x) { return true }
        let harf = s.filter { $0.isLetter }.count
        if s.count > 0 && Double(harf) / Double(s.count) < 0.6 { return true }
        let rakam = s.filter { $0.isNumber }.count
        if s.count > 0 && Double(rakam) / Double(s.count) > 0.3 { return true }
        return false
    }

    /// Dışarıdan da kullanılabilir: metin Türkçe ve temiz mi?
    static func temizMi(_ s: String) -> Bool {
        let t = temizle(s)
        if t.count < 10 { return false }
        return !cop(t) && trKabul(t)
    }

    // MARK: Sorgu
    private static func anahtarlar(_ soru: String) -> [String] {
        var out: [String] = []
        for w in ham(soru) {
            let k = SBMetin.kucuk(w)
            if k.count < 2 || soruDurak.contains(k) || SBMetin.durak.contains(k) { continue }
            if !out.contains(k) { out.append(k) }
        }
        return out
    }

    private static func kokler(_ s: String) -> Set<String> {
        var r = Set<String>()
        for w in ham(s) {
            let k = SBMetin.kucuk(w)
            if k.count < 3 || SBMetin.durak.contains(k) { continue }
            r.insert(kok(k))
        }
        return r
    }

    // MARK: Aday toplama
    private static func topla(_ soru: String, _ keys: [String]) -> (adaylar: [Aday], yabanci: Int, baslik: [String]) {
        let keySt = Set(keys.map { kok($0) })
        var adaylar: [Aday] = []
        var yabanci = 0
        var gorulen = Set<String>()
        var baslik: [String] = []
        var urlGorulen = Set<String>()

        func isle(_ ham0: String, url: String, kaynak: Int, onem: Double) {
            var t = temizle(ham0)
            t = parantezDuzelt(t)
            if t.count < 30 { return }
            if t.split(separator: " ").count < 5 { return }
            if cop(t) { return }
            if !trKabul(t) { yabanci += 1; return }
            let imza = String(SBMetin.kucuk(t).prefix(60))
            if !gorulen.insert(imza).inserted { return }

            let st = kokler(t)
            let ort = keySt.isEmpty ? 0.0 : Double(keySt.intersection(st).count) / Double(keySt.count)
            if !keySt.isEmpty {
                if keySt.count >= 2 && ort < 0.5 { return }
                if ort <= 0 { return }
            }
            var p = ort * 3
            if t.count >= 60 && t.count <= 220 { p += 0.6 }
            if t.count > 320 { p -= 0.5 }
            let ilk = Set(ham(String(t.prefix(60))).map { kok(SBMetin.kucuk($0)) })
            if !keySt.isDisjoint(with: ilk) { p += 0.6 }
            p += sinir(onem) * 0.8
            let host = hostBul(url)
            p += sinir(SBBilgi.hostPuani(host)) * 0.4
            if kaynak == 1 { p -= 0.1 }
            adaylar.append(Aday(metin: t, url: url, host: host, kaynak: kaynak, puan: p))
        }

        // 1) Olgular: tam sorgu + her anahtar
        var sorgular: [String] = []
        if !keys.isEmpty { sorgular.append(keys.joined(separator: " ")) }
        for k in keys.prefix(4) { sorgular.append(k) }
        if keys.isEmpty { sorgular.append(soru) }
        for q in sorgular {
            for o in SBBilgi.olguBul(q, n: 10) {
                isle(o.s("metin"), url: o.s("url"), kaynak: 0, onem: 0.5)
            }
        }
        // 2) Olgular: LIKE yedek araması (FTS kaçırırsa)
        for k in keys.prefix(3) {
            let satirlar = SBVeri.shared.sor("SELECT metin, url, onem FROM olgu WHERE metin LIKE ? ORDER BY onem DESC LIMIT 30",
                                             ["%" + kok(k) + "%"])
            for o in satirlar {
                isle(o.s("metin"), url: o.s("url"), kaynak: 0, onem: o.f("onem"))
            }
        }
        // 3) Sayfalar: cümle çıkar
        var sayfaSorgu: [(String, Int)] = []
        if !keys.isEmpty { sayfaSorgu.append((keys.joined(separator: " "), 6)) }
        for k in keys.prefix(3) { sayfaSorgu.append((k, 3)) }
        if keys.isEmpty { sayfaSorgu.append((soru, 4)) }
        for (q, n) in sayfaSorgu {
            for s in SBBilgi.sayfaBul(q, n: n) {
                let url = s.s("url")
                if !urlGorulen.insert(url).inserted { continue }
                let b = temizle(s.s("baslik"))
                if !b.isEmpty && !cop(b) && trKabul(b) && baslik.count < 4 { baslik.append(b) }
                let metin = String(s.s("metin").prefix(8000))
                if !trKabul(String(metin.prefix(600))) { yabanci += 1; continue }
                var sayac = 0
                for c in cumleBol(metin) {
                    let st = kokler(c)
                    if !keySt.isEmpty && keySt.isDisjoint(with: st) { continue }
                    isle(c, url: url, kaynak: 1, onem: 0.3)
                    sayac += 1
                    if sayac >= 40 { break }
                }
            }
        }
        return (adaylar, yabanci, baslik)
    }

    // MARK: Seçim ve doğrulama
    private static func sec(_ adaylar: [Aday], adet: Int) -> [(metin: String, kaynak: [String], sayi: Int)] {
        let sirali = adaylar.sorted { $0.puan > $1.puan }.prefix(60)
        var secilen: [Aday] = []
        for a in sirali {
            if secilen.count >= adet { break }
            var benzer = false
            for s in secilen where SBMetin.benzerlik(a.metin, s.metin) > 0.55 {
                benzer = true
                break
            }
            if !benzer { secilen.append(a) }
        }
        var out: [(metin: String, kaynak: [String], sayi: Int)] = []
        for s in secilen {
            var hostlar = Set<String>()
            if !s.host.isEmpty { hostlar.insert(s.host) }
            for a in sirali where SBMetin.benzerlik(a.metin, s.metin) > 0.5 {
                if !a.host.isEmpty { hostlar.insert(a.host) }
            }
            out.append((s.metin, Array(hostlar).sorted(), hostlar.count))
        }
        return out
    }

    // MARK: Ana giriş
    /// Anahtarsız modda cevap üretir. Her zaman bir metin döner.
    static func cevap(_ soru: String) -> String {
        let keys = anahtarlar(soru)
        let low = soru.lowercased()
        let genis = low.contains("özet") || low.contains("anlat") || low.contains("detay") || low.contains("hakkında")
        let adet = genis ? 6 : 4

        let sonuc = topla(soru, keys)
        let secim = sec(sonuc.adaylar, adet: adet)

        // Hafıza
        var hafSatir: [String] = []
        for h in SBHafiza.hafizaBul(soru, n: 4) {
            let t = temizle(h)
            if t.hasPrefix("Sahip ") { continue }
            if !temizMi(t) { continue }
            hafSatir.append(t)
            if hafSatir.count >= 2 { break }
        }

        if secim.isEmpty && hafSatir.isEmpty {
            var sebep = "kayıtlarda eşleşme yok"
            if sonuc.yabanci > 0 {
                sebep = "eşleşen kayıtlar Türkçe değil; \(sonuc.yabanci) yabancı dilli kayıt elendi"
            }
            return "veri yok (\(sebep))\n\n" + SBZeka.anahtarsizNot
        }

        var parca: [String] = []
        let konu = keys.isEmpty ? "Sorduğun konu" : keys.prefix(4).joined(separator: " ")
        if !secim.isEmpty {
            var satirlar: [String] = []
            for s in secim {
                var t = noktala(kisalt(s.metin, 240))
                if s.sayi >= 2 { t += " (\(s.sayi) kaynakta doğrulandı)" }
                satirlar.append("• " + t)
            }
            parca.append("\(konu) hakkında kayıtlarda bulduklarım:\n\n" + satirlar.joined(separator: "\n"))

            var hostlar: [String] = []
            for s in secim {
                for h in s.kaynak where !hostlar.contains(h) { hostlar.append(h) }
            }
            if !hostlar.isEmpty {
                parca.append("Kaynak: " + hostlar.prefix(3).joined(separator: ", "))
            }
        }
        if !hafSatir.isEmpty {
            parca.append("Hafızamda:\n" + hafSatir.map { "• " + noktala($0) }.joined(separator: "\n"))
        }
        if secim.count >= 2 && !sonuc.baslik.isEmpty {
            parca.append("İlgili sayfalar: " + sonuc.baslik.prefix(3).joined(separator: " | "))
        }
        return parca.joined(separator: "\n\n")
    }
}
