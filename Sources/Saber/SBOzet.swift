// Sources/Saber/SBOzet.swift
import Foundation

enum SBOzet {

    struct Aday {
        let metin: String
        let url: String
        let host: String
        let kaynak: Int      // 0 olgu, 1 sayfa
        var puan: Double
        let tanim: Bool
    }

    struct Secim {
        let metin: String
        let kaynak: [String]
        let sayi: Int
        let tanim: Bool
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
        "gezinti", "arama yap", "http://", "https://", "title=", "href", "<", ">", "|",
        "tartışma sayfa", "anlam ayrımı", "diğer anlamları için", "adlı madde",
        "bakınız", "değişikliklerin konuşulduğu",
        "tıklay", "sepete", "indirim", "kampanya", "abone ol", "bizi takip",
        "gizlilik politikası", "ücretsiz kargo", "satın al"
    ]

    private static let soruDurak: Set<String> = [
        "ne", "nedir", "kim", "kimdir", "nasıl", "neden", "niçin", "hangi", "anlat", "anlatır",
        "mısın", "misin", "hakkında", "bana", "bilgi", "ver", "özetle", "özet", "yaz", "söyle",
        "nerede", "nedr", "mi", "mı", "mu", "mü", "şu", "bu", "bir", "ile", "için", "ve",
        "biliyor", "biliyorsun", "var", "varmı", "detay", "detaylı", "açıkla", "hakkındaki"
    ]

    private static let baglamKelime: Set<String> = [
        "bu", "bunlar", "o", "onlar", "şu", "ayrıca", "ancak", "fakat", "ama", "ve", "ya",
        "ise", "böylece", "dolayısıyla", "bunun", "onun", "burada", "orada", "ayrıca,",
        "ayrıca", "yine", "ardından", "ancak,", "bunların", "onların"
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
        t = t.replacingOccurrences(of: "\\[\\s*\\d+\\s*\\]", with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\[\\s*[a-zA-Z]\\s*\\]", with: "", options: .regularExpression)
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

    /// Bağlama bağımlı veya yarım cümle mi?
    private static func baglamli(_ s: String) -> Bool {
        guard let ilk = s.first else { return true }
        if ilk.isLowercase { return true }
        if s.hasSuffix(":") || s.contains("?") { return true }
        if let w = ham(s).first, baglamKelime.contains(SBMetin.kucuk(w)) { return true }
        return false
    }

    /// Cümle olarak kullanılabilir mi?
    private static func uygun(_ t: String) -> Bool {
        if t.count < 30 { return false }
        if t.split(separator: " ").count < 5 { return false }
        if cop(t) { return false }
        if !trKabul(t) { return false }
        if baglamli(t) { return false }
        return true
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

        func isle(_ ham0: String, url: String, kaynak: Int, onem: Double, baslikEs: Bool) {
            var t = temizle(ham0)
            t = parantezDuzelt(t)
            if t.count < 30 { return }
            if t.split(separator: " ").count < 5 { return }
            if cop(t) { return }
            if !trKabul(t) { yabanci += 1; return }
            if baglamli(t) { return }
            let imza = String(SBMetin.kucuk(t).prefix(60))
            if !gorulen.insert(imza).inserted { return }

            let st = kokler(t)
            let ort = keySt.isEmpty ? 0.0 : Double(keySt.intersection(st).count) / Double(keySt.count)
            if !keySt.isEmpty {
                if keySt.count >= 2 && ort < 0.5 { return }
                if ort <= 0 { return }
            }
            var p = ort * 3
            if t.count >= 60 && t.count <= 240 { p += 0.6 }
            if t.count > 320 { p -= 0.5 }
            let ilkKokler = Set(ham(String(t.prefix(60))).map { kok(SBMetin.kucuk($0)) })
            let ilkEs = !keySt.isDisjoint(with: ilkKokler)
            if ilkEs { p += 0.6 }

            // Tanım cümlesi: konu başta, "bir ... " kalıbı
            let low = SBMetin.kucuk(String(t.prefix(140)))
            let tanim = ilkEs && low.contains(" bir ")
            if tanim { p += 1.5 }

            if baslikEs { p += 0.5 }
            p += sinir(onem) * 0.8
            let host = hostBul(url)
            p += sinir(SBBilgi.hostPuani(host)) * 0.4
            if kaynak == 1 { p -= 0.1 }
            adaylar.append(Aday(metin: t, url: url, host: host, kaynak: kaynak, puan: p, tanim: tanim))
        }

        // 1) Olgular: tam sorgu + her anahtar
        var sorgular: [String] = []
        if !keys.isEmpty { sorgular.append(keys.joined(separator: " ")) }
        for k in keys.prefix(4) { sorgular.append(k) }
        if keys.isEmpty { sorgular.append(soru) }
        for q in sorgular {
            for o in SBBilgi.olguBul(q, n: 10) {
                isle(o.s("metin"), url: o.s("url"), kaynak: 0, onem: 0.5, baslikEs: false)
            }
        }
        // 2) Olgular: LIKE yedek araması (FTS kaçırırsa)
        for k in keys.prefix(3) {
            let satirlar = SBVeri.shared.sor("SELECT metin, url, onem FROM olgu WHERE metin LIKE ? ORDER BY onem DESC LIMIT 30",
                                             ["%" + kok(k) + "%"])
            for o in satirlar {
                isle(o.s("metin"), url: o.s("url"), kaynak: 0, onem: o.f("onem"), baslikEs: false)
            }
        }
        // 3) Sayfalar: cümle çıkar
        var sayfaSorgu: [(String, Int)] = []
        if !keys.isEmpty { sayfaSorgu.append((keys.joined(separator: " "), 8)) }
        for k in keys.prefix(3) { sayfaSorgu.append((k, 4)) }
        if keys.isEmpty { sayfaSorgu.append((soru, 4)) }
        for (q, n) in sayfaSorgu {
            for s in SBBilgi.sayfaBul(q, n: n) {
                let url = s.s("url")
                if !urlGorulen.insert(url).inserted { continue }
                let b = temizle(s.s("baslik"))
                if !b.isEmpty && !cop(b) && trKabul(b) && baslik.count < 4 { baslik.append(b) }
                let bEs = !keySt.isEmpty && !keySt.isDisjoint(with: kokler(b))
                let metin = String(s.s("metin").prefix(8000))
                if !trKabul(String(metin.prefix(600))) { yabanci += 1; continue }
                var sayac = 0
                for c in cumleBol(metin) {
                    let st = kokler(c)
                    if !keySt.isEmpty && keySt.isDisjoint(with: st) { continue }
                    isle(c, url: url, kaynak: 1, onem: 0.3, baslikEs: bEs)
                    sayac += 1
                    if sayac >= 50 { break }
                }
            }
        }
        return (adaylar, yabanci, baslik)
    }

    // MARK: Seçim ve doğrulama
    private static func sec(_ adaylar: [Aday], adet: Int) -> [Secim] {
        let sirali = Array(adaylar.sorted { $0.puan > $1.puan }.prefix(80))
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
        var out: [Secim] = []
        for s in secilen {
            var hostlar = Set<String>()
            if !s.host.isEmpty { hostlar.insert(s.host) }
            for a in sirali where SBMetin.benzerlik(a.metin, s.metin) > 0.5 {
                if !a.host.isEmpty { hostlar.insert(a.host) }
            }
            out.append(Secim(metin: s.metin, kaynak: Array(hostlar).sorted(), sayi: hostlar.count, tanim: s.tanim))
        }
        // Tanım cümlesi en başa
        if let i = out.firstIndex(where: { $0.tanim }), i > 0 {
            let t = out.remove(at: i)
            out.insert(t, at: 0)
        }
        return out
    }

    // MARK: Ne öğrendin
    /// Konu belirtilmeden "ne öğrendin" denince: öğrenilenlerin özeti.
    static func ogrendiklerim() -> String {
        let sayfaN = SBVeri.shared.sayi("SELECT COUNT(*) FROM sayfa")
        let olguN = SBVeri.shared.sayi("SELECT COUNT(*) FROM olgu")
        if sayfaN == 0 && olguN == 0 {
            return "veri yok (henüz kayıt yok; tarama uygulama açıkken çalışır)"
        }

        var konular: [String] = []
        for r in SBVeri.shared.sor("SELECT kelime FROM anahtar ORDER BY agirlik DESC LIMIT 60") {
            let k = SBMetin.kucuk(r.s("kelime"))
            if k.count < 3 || soruDurak.contains(k) || SBMetin.durak.contains(k) { continue }
            if yabDurak.contains(k) || trDurak.contains(k) { continue }
            if k.contains(where: { $0.isNumber }) { continue }
            if !konular.contains(k) { konular.append(k) }
            if konular.count >= 8 { break }
        }

        var bilgiler: [String] = []
        var secilen: [String] = []
        for r in SBVeri.shared.sor("SELECT metin, url FROM olgu ORDER BY onem DESC, zaman DESC LIMIT 150") {
            let t = parantezDuzelt(temizle(r.s("metin")))
            if !uygun(t) { continue }
            var benzer = false
            for s in secilen where SBMetin.benzerlik(t, s) > 0.5 {
                benzer = true
                break
            }
            if benzer { continue }
            secilen.append(t)
            var satir = "• " + noktala(kisalt(t, 220))
            let h = hostBul(r.s("url"))
            if !h.isEmpty { satir += " (" + h + ")" }
            bilgiler.append(satir)
            if bilgiler.count >= 8 { break }
        }

        var sayfalar: [String] = []
        for r in SBVeri.shared.sor("SELECT baslik FROM sayfa ORDER BY zaman DESC LIMIT 60") {
            let b = temizle(r.s("baslik"))
            if b.count < 4 || cop(b) || !trKabul(b) { continue }
            if !sayfalar.contains(b) { sayfalar.append(b) }
            if sayfalar.count >= 6 { break }
        }

        var parca: [String] = []
        parca.append("Şu ana kadar öğrendiklerim: \(sayfaN) sayfa okudum, \(olguN) olgu kaydettim.")
        if !konular.isEmpty {
            parca.append("En çok geçen konular:\n" + konular.map { "• " + $0 }.joined(separator: "\n"))
        }
        if !bilgiler.isEmpty {
            parca.append("Öne çıkan bilgiler:\n" + bilgiler.joined(separator: "\n"))
        } else {
            parca.append("veri yok (temiz ve Türkçe olgu bulunamadı)")
        }
        if !sayfalar.isEmpty {
            parca.append("Son okuduğum sayfalar: " + sayfalar.joined(separator: " | "))
        }
        parca.append("Not: Bunlar taranan sayfalardan çıkarıldı, doğrulanmamış olabilir.")
        return parca.joined(separator: "\n\n")
    }

    // MARK: Ana giriş
    /// Anahtarsız modda cevap üretir. Her zaman bir metin döner.
    static func cevap(_ soru: String) -> String {
        let keys = anahtarlar(soru)
        let low = soru.lowercased()

        if keys.isEmpty && low.contains("öğren") {
            return ogrendiklerim()
        }

        let genis = low.contains("özet") || low.contains("anlat") || low.contains("detay") || low.contains("hakkında")
        let adet = genis ? 8 : 5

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
            var tanimYazildi = false
            for (i, s) in secim.enumerated() {
                var t = noktala(kisalt(s.metin, 280))
                if s.sayi >= 2 { t += " (\(s.sayi) kaynakta doğrulandı)" }
                if i == 0 && s.tanim {
                    parca.append("\(konu) — kayıtlarda bulduklarım\n\nTanım:\n" + t)
                    tanimYazildi = true
                } else {
                    satirlar.append("• " + t)
                }
            }
            if tanimYazildi {
                if !satirlar.isEmpty {
                    parca.append("Ayrıntılar:\n" + satirlar.joined(separator: "\n"))
                }
            } else {
                parca.append("\(konu) — kayıtlarda bulduklarım:\n\n" + satirlar.joined(separator: "\n"))
            }

            var hostlar: [String] = []
            for s in secim {
                for h in s.kaynak where !hostlar.contains(h) { hostlar.append(h) }
            }
            if !hostlar.isEmpty {
                parca.append("Kaynak: " + hostlar.prefix(4).joined(separator: ", "))
            }

            // Güven ve kapsam
            let enCok = secim.map { $0.sayi }.max() ?? 1
            var guven = "düşük (tek kaynak, doğrulanmadı)"
            if enCok >= 3 { guven = "yüksek (\(enCok) kaynakta teyit)" }
            else if enCok == 2 { guven = "orta (2 kaynakta teyit)" }
            var tumHost = Set<String>()
            for a in sonuc.adaylar where !a.host.isEmpty { tumHost.insert(a.host) }
            parca.append("Güven: \(guven)\nKapsam: \(sonuc.adaylar.count) uygun cümle, \(tumHost.count) site tarandı; sadece kayıtlı sayfalara dayanır, eksik olabilir.")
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
