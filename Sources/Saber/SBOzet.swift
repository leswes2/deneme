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

    /// Araştırmada bakılan bir site.
    struct Kaynak {
        let host: String
        let url: String
        let guven: String
        let kullanildi: Bool
    }

    /// Araştırma sonucu: cevap metni + bakılan siteler.
    struct Sonuc {
        let metin: String
        let aranan: String
        let kaynaklar: [Kaynak]
    }

    // MARK: Sözlükler
    private static let trDurak: Set<String> = [
        "ve", "bir", "bu", "için", "ile", "de", "da", "olarak", "en", "çok", "daha", "gibi",
        "olan", "ise", "ancak", "sonra", "tarafından", "her", "ya", "ki", "var", "adlı",
        "kadar", "veya", "ama", "fakat", "ayrıca", "sonucu", "arasında", "içinde", "göre",
        "yılında", "değil", "olduğu", "edilir", "olarak", "bunun", "şu", "o", "ne", "hem"
    ]

    /// Türkçeyi diğer dillerden ayıran güçlü kelimeler ("ya", "ki", "de" gibi kısa/karışık olanlar yok).
    private static let trGucluKelime: Set<String> = [
        "ve", "bir", "bu", "için", "ile", "olarak", "daha", "gibi", "olan", "ise", "ancak",
        "sonra", "tarafından", "kadar", "veya", "göre", "değil", "olduğu", "olduğunu", "çok",
        "bunun", "arasında", "içinde", "yılında", "adı", "adlı", "edilir", "olmuştur", "tir", "tır"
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
        "gizlilik politikası", "ücretsiz kargo", "satın al",
        "devamını oku", "daha fazla bilgi", "paylaş", "yorum yap", "yorumlar", "©",
        "reklam", "sponsor", "bülten", "üye ol", "giriş yap", "tüm hakkı", "yazar:",
        "etiketler:", "kaynak göster", "doğrulama gerek", "referanslar",
        "canlı izle", "son dakika", "haberler", "ilgili haberler", "fotoğraf galeri",
        "anasayfa", "ana sayfa", "iletişim", "künye", "rss"
    ]

    private static let soruDurak: Set<String> = [
        "ne", "nedir", "kim", "kimdir", "nasıl", "neden", "niçin", "hangi", "anlat", "anlatır",
        "mısın", "misin", "hakkında", "bana", "bilgi", "ver", "özetle", "özet", "yaz", "söyle",
        "nerede", "nedr", "mi", "mı", "mu", "mü", "şu", "bu", "bir", "ile", "için", "ve",
        "biliyor", "biliyorsun", "var", "varmı", "detay", "detaylı", "açıkla", "hakkındaki",
        "zaman", "kaç", "niye", "araştır", "öğren"
    ]

    private static let baglamKelime: Set<String> = [
        "bu", "bunlar", "o", "onlar", "şu", "ayrıca", "ancak", "fakat", "ama", "ve", "ya",
        "ise", "böylece", "dolayısıyla", "bunun", "onun", "burada", "orada", "ayrıca,",
        "ayrıca", "yine", "ardından", "ancak,", "bunların", "onların", "ayrıca", "üstelik",
        "ancak", "oysa", "çünkü", "yani", "nitekim", "bununla", "buna"
    ]

    /// Cümlenin sonunda duramayan bağlaç/edat kelimeleri (yarım cümle işareti).
    private static let bagSon: Set<String> = [
        "ve", "ile", "bir", "bu", "için", "gibi", "olan", "de", "da", "ki", "ama", "veya",
        "ya", "en", "çok", "daha", "olarak", "göre", "kadar", "ise", "her", "şu", "o"
    ]

    /// Tek başına anlamsız genel kelimeler: aramada dikkatli puanlanır.
    private static let genelKelime: Set<String> = [
        "bugün", "yarın", "dün", "şimdi", "hava", "gün", "yıl", "ay", "saat", "tarih",
        "haber", "son", "yeni", "güncel"
    ]

    private static let tanimKalip: [String] = [
        " bir ", " denir", " adı verilir", " olarak bilinir", " olarak tanımlan",
        " ismi verilen", "dır.", "dir.", "dur.", "dür.", "tır.", "tir.", "tur.", "tür.",
        " anlamına gelir", " olarak adlandırılır"
    ]

    private static let nedenKalip: [String] = [
        "çünkü", "nedeniyle", "sebebiyle", "yüzünden", "sonucunda", "neden olur", "sebep"
    ]

    // MARK: Genel yardımcılar
    private static func ham(_ s: String) -> [String] {
        s.split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map { String($0) }
    }

    private static func hostBul(_ url: String) -> String {
        var h = URL(string: url)?.host ?? ""
        if h.hasPrefix("www.") { h = String(h.dropFirst(4)) }
        return h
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

    /// Güçlü Türkçe kanıtı: Türkçe harf veya güçlü Türkçe kelime. Hausa vb. dilleri eler.
    private static func trGuclu(_ s: String) -> Bool {
        if s.contains(where: { "çğıöşüÇĞİÖŞÜ".contains($0) }) { return true }
        for w in ham(s) where trGucluKelime.contains(SBMetin.kucuk(w)) { return true }
        return false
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

    /// Çoğu kelimesi büyük harfle başlıyorsa liste/menü gibidir.
    private static func listeGibi(_ s: String) -> Bool {
        let w = s.split(separator: " ")
        if w.count < 6 { return false }
        var buyuk = 0
        for x in w {
            if let f = x.first, f.isUppercase { buyuk += 1 }
        }
        return Double(buyuk) / Double(w.count) > 0.45
    }

    /// Üç veya daha fazla BÜYÜK HARFLİ kısaltma varsa başlık/menü gibidir.
    private static func buyukHarfYogun(_ s: String) -> Bool {
        var n = 0
        for w in s.split(separator: " ") {
            let x = String(w).trimmingCharacters(in: .punctuationCharacters)
            if x.count >= 2 && x == x.uppercased() && x.contains(where: { $0.isLetter }) { n += 1 }
        }
        return n >= 3
    }

    /// Bağlama bağımlı veya yarım cümle mi?
    private static func baglamli(_ s: String) -> Bool {
        guard let ilk = s.first else { return true }
        if ilk.isLowercase { return true }
        if s.hasSuffix(":") || s.contains("?") { return true }
        if let w = ham(s).first, baglamKelime.contains(SBMetin.kucuk(w)) { return true }
        return false
    }

    /// Kırık başlangıç: "P askalya…", noktalama ile başlama, tek harfli ilk kelime.
    private static func kirikBasla(_ s: String) -> Bool {
        let w = s.split(separator: " ").map { String($0) }
        guard let ilk = w.first, let f = ilk.first else { return true }
        if !(f.isLetter || f.isNumber || f == "\"" || f == "“" || f == "'") { return true }
        if ilk.count == 1 && f.isLetter && w.count > 1, let n = w[1].first, n.isLowercase { return true }
        if w.count > 1, ilk.count == 2, ilk.allSatisfy({ $0.isLetter }),
           let n = w[1].first, n.isLowercase, ilk.first?.isUppercase == true,
           ilk.last?.isLowercase == true, !trDurak.contains(SBMetin.kucuk(ilk)) {
            // "Pa skalya" gibi bölünmüş kelime ihtimali
            if SBMetin.kucuk(w[1]).count <= 6 && !trDurak.contains(SBMetin.kucuk(w[1])) { return true }
        }
        return false
    }

    /// Kırık son: bağlaçla biten yarım cümle.
    private static func kirikSon(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: CharacterSet(charactersIn: ".!?…\"”) "))
        guard let son = ham(t).last else { return true }
        return bagSon.contains(SBMetin.kucuk(son))
    }

    private static func noktaVar(_ s: String) -> Bool {
        guard let n = s.last else { return false }
        return [".", "!", "?", "\"", "”", ")"].contains(n)
    }

    /// Cümle olarak kullanılabilir mi?
    private static func uygun(_ t: String) -> Bool {
        if t.count < 40 { return false }
        if t.split(separator: " ").count < 6 { return false }
        if cop(t) { return false }
        if listeGibi(t) { return false }
        if buyukHarfYogun(t) { return false }
        if !trKabul(t) { return false }
        if !trGuclu(t) { return false }
        if baglamli(t) { return false }
        if kirikBasla(t) { return false }
        if kirikSon(t) { return false }
        return true
    }

    /// Dışarıdan da kullanılabilir: metin Türkçe ve temiz mi?
    static func temizMi(_ s: String) -> Bool {
        let t = temizle(s)
        if t.count < 10 { return false }
        return !cop(t) && trKabul(t)
    }

    // MARK: Kaynak güvenilirliği
    private static func guvenEtiket(_ host: String) -> String {
        let h = host.lowercased()
        for x in [".gov.tr", ".edu.tr", ".gov", ".edu", ".bel.tr", ".k12.tr", ".int"] where h.hasSuffix(x) {
            return "yüksek (resmî kurum)"
        }
        if h.contains("wikipedia.org") || h.contains("vikipedi") {
            return "orta (ansiklopedi, herkes düzenleyebilir)"
        }
        for x in ["britannica.com", "aa.com.tr", "trt", "bbc.", "reuters.com", "nature.com", "nasa.gov"] where h.contains(x) {
            return "orta-yüksek (bilinen kuruluş)"
        }
        let p = sinir(SBBilgi.hostPuani(host))
        if p >= 0.7 { return "orta (daha önce işe yaradı)" }
        return "belirsiz (doğrulanmadı)"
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

    /// Anahtarların kaçı cümlede tam kelime (veya en çok 3 harf ekli) olarak geçiyor?
    private static func tamOran(_ t: String, _ keys: [String]) -> Double {
        if keys.isEmpty { return 0 }
        let kel = ham(t).map { SBMetin.kucuk($0) }
        var n = 0
        for k in keys {
            if kel.contains(where: { $0.hasPrefix(k) && $0.count <= k.count + 3 }) { n += 1 }
        }
        return Double(n) / Double(keys.count)
    }

    /// Anahtarlardan biri cümlenin ilk N kelimesinde (tam kelime) geçiyor mu?
    private static func basta(_ t: String, _ keys: [String], _ n: Int) -> Bool {
        let kel = ham(t).prefix(n).map { SBMetin.kucuk($0) }
        for k in keys {
            if kel.contains(where: { $0.hasPrefix(k) && $0.count <= k.count + 3 }) { return true }
        }
        return false
    }

    /// Soru türü: 0 genel, 1 neden, 2 zaman/sayı.
    private static func soruTuru(_ low: String) -> Int {
        if low.contains("neden") || low.contains("niçin") || low.contains("niye") { return 1 }
        if low.contains("ne zaman") || low.contains("kaç") || low.contains("hangi yıl") || low.contains("tarih") { return 2 }
        return 0
    }

    // MARK: Aday toplama
    private static func topla(_ soru: String, _ keys: [String], tur: Int, genis: Bool) -> (adaylar: [Aday], yabanci: Int, baslik: [String]) {
        let keySt = Set(keys.map { kok($0) })
        let sadeceGenel = keys.count == 1 && genelKelime.contains(keys[0])
        var adaylar: [Aday] = []
        var yabanci = 0
        var gorulen = Set<String>()
        var baslik: [String] = []
        var urlGorulen = Set<String>()

        func isle(_ ham0: String, url: String, kaynak: Int, onem: Double, baslikEs: Bool) {
            var t = temizle(ham0)
            t = parantezDuzelt(t)
            if t.count < 40 { return }
            if t.count > 300 { return }
            if t.split(separator: " ").count < 6 { return }
            if cop(t) { return }
            if listeGibi(t) { return }
            if buyukHarfYogun(t) { return }
            if !trKabul(t) { yabanci += 1; return }
            if !trGuclu(t) { yabanci += 1; return }
            if baglamli(t) { return }
            if kirikBasla(t) { return }
            if kirikSon(t) { return }
            let imza = String(SBMetin.kucuk(t).prefix(60))
            if !gorulen.insert(imza).inserted { return }

            let st = kokler(t)
            let ort = keySt.isEmpty ? 0.0 : Double(keySt.intersection(st).count) / Double(keySt.count)
            if !keySt.isEmpty {
                if keySt.count >= 2 && ort < 0.6 { return }
                if ort <= 0 { return }
            }
            let tam = tamOran(t, keys)
            if keys.count == 1 && tam <= 0 { return }
            // Doğrulama: anahtarlar cümlede tam kelime olarak geçmeli (ek alan kelimeler sayılmaz).
            if keys.count == 2 && tam < 1 { return }
            if keys.count >= 3 && tam < 0.6 { return }
            // Tek anahtarlı sorularda konu cümlenin başında olmalı.
            if keys.count == 1 && tur == 0 && !basta(t, keys, genis ? 6 : 3) { return }

            var p = ort * 3
            p += tam * 1.2
            if t.count >= 60 && t.count <= 240 { p += 0.6 }
            if t.count > 260 { p -= 0.4 }
            if !noktaVar(t) { p -= 0.7 }

            let ilkKokler = Set(ham(String(t.prefix(60))).map { kok(SBMetin.kucuk($0)) })
            let ilkEs = !keySt.isDisjoint(with: ilkKokler)
            if ilkEs { p += 0.6 }

            // Genel kelime ("bugün" gibi) ile başlayan cümleler çoğu zaman başlık/menüdür.
            if sadeceGenel {
                let ilkK = ham(t).first.map { SBMetin.kucuk($0) } ?? ""
                if ilkK.hasPrefix(keys[0]) { p -= 1.5 }
                if t.split(separator: " ").count < 9 { p -= 1.0 }
            }

            // Tanım cümlesi: konu başta ve tanım kalıbı var
            let low = SBMetin.kucuk(String(t.prefix(140)))
            let kalipVar = tanimKalip.contains(where: { low.contains($0) })
            let tanim = ilkEs && kalipVar && tur == 0
            if tanim { p += 1.5 }

            // Soru türüne göre puan
            if tur == 1 {
                let l2 = SBMetin.kucuk(t)
                if nedenKalip.contains(where: { l2.contains($0) }) { p += 1.2 }
            } else if tur == 2 {
                if t.contains(where: { $0.isNumber }) { p += 1.0 }
            }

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
    private static func sec(_ adaylar: [Aday], keys: [String], adet: Int) -> [Secim] {
        let keySt = Set(keys.map { kok($0) })
        let kaliteli = adaylar.filter { $0.puan >= 1.4 }
        let sirali = Array(kaliteli.sorted { $0.puan > $1.puan }.prefix(80))
        var secilen: [Aday] = []
        var hostSayac: [String: Int] = [:]
        for a in sirali {
            if secilen.count >= adet { break }
            if !a.host.isEmpty && (hostSayac[a.host] ?? 0) >= 2 { continue }
            var benzer = false
            for s in secilen where SBMetin.benzerlik(a.metin, s.metin) > 0.55 {
                benzer = true
                break
            }
            if benzer { continue }
            secilen.append(a)
            if !a.host.isEmpty { hostSayac[a.host, default: 0] += 1 }
        }
        var out: [Secim] = []
        for s in secilen {
            var hostlar = Set<String>()
            if !s.host.isEmpty { hostlar.insert(s.host) }
            let ozel = kokler(s.metin).subtracting(keySt)
            for a in adaylar {
                if a.host.isEmpty || hostlar.contains(a.host) { continue }
                // Teyit 1: neredeyse aynı cümle
                if SBMetin.benzerlik(a.metin, s.metin) > 0.5 {
                    hostlar.insert(a.host)
                    continue
                }
                // Teyit 2: farklı sitede aynı konuda aynı ayrıntılar (en az 3 ortak kök)
                if ozel.count >= 3 {
                    let ortak = ozel.intersection(kokler(a.metin).subtracting(keySt)).count
                    if ortak >= 3 && Double(ortak) / Double(ozel.count) >= 0.4 {
                        hostlar.insert(a.host)
                    }
                }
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
        parca.append("Not: Taranan sayfalardan çıkarıldı, doğrulanmamış olabilir.")
        return parca.joined(separator: "\n\n")
    }

    // MARK: Ana giriş
    /// Anahtarsız modda cevap üretir. Her zaman bir metin döner.
    static func cevap(_ soru: String) -> String {
        arastir(soru).metin
    }

    /// Güven düzeyi: 0 düşük, 1 orta, 2 yüksek.
    private static func guvenDuzeyi(_ secim: [Secim], _ siteler: [Kaynak]) -> Int {
        let enCok = secim.map { $0.sayi }.max() ?? 1
        var d = 0
        if enCok >= 3 { d = 2 } else if enCok == 2 { d = 1 }
        let resmi = siteler.contains(where: { $0.kullanildi && $0.guven.hasPrefix("yüksek") })
        if resmi && d < 2 { d += 1 }
        return d
    }

    /// Kayıtlı bilgilerde araştırır; metin ve bakılan siteleri döner.
    static func arastir(_ soru: String) -> Sonuc {
        let duz = SBYazim.duzelt(anahtarlar(soru))
        let keys = duz.anahtarlar
        let low = soru.lowercased()
        let konu = keys.isEmpty
            ? "Bu konu"
            : keys.prefix(4).joined(separator: " ").capitalized(with: Locale(identifier: "tr_TR"))

        if keys.isEmpty && low.contains("öğren") {
            return Sonuc(metin: ogrendiklerim(), aranan: "Öğrenilenler", kaynaklar: [])
        }

        let tur = soruTuru(low)
        let genis = low.contains("özet") || low.contains("anlat") || low.contains("detay") || low.contains("hakkında")
        let adet = genis ? 5 : 3

        let sonuc = topla(soru, keys, tur: tur, genis: genis)
        let secim = sec(sonuc.adaylar, keys: keys, adet: adet)

        // Hafıza
        var hafSatir: [String] = []
        for h in SBHafiza.hafizaBul(soru, n: 4) {
            let t = temizle(h)
            if t.hasPrefix("Sahip ") { continue }
            if !temizMi(t) { continue }
            hafSatir.append(t)
            if hafSatir.count >= 1 { break }
        }

        if secim.isEmpty && hafSatir.isEmpty {
            var sebep = "kayıtlarda uygun bilgi yok"
            if sonuc.yabanci > 0 {
                sebep = "eşleşen kayıtlar Türkçe değil; \(sonuc.yabanci) yabancı dilli kayıt elendi"
            } else if !sonuc.adaylar.isEmpty {
                sebep = "\(sonuc.adaylar.count) cümle bulundu ama konuyla yeterince eşleşmedi"
            }
            var m = "veri yok (\(sebep))\n\n" + SBZeka.anahtarsizNot
            if !duz.notlar.isEmpty {
                m = "Yazımı şöyle anladım: " + duz.notlar.joined(separator: ", ") + "\n\n" + m
            }
            return Sonuc(metin: m, aranan: konu, kaynaklar: [])
        }

        // Bakılan siteler: önce cevapta kullanılanlar, sonra diğerleri
        var urlHarita: [String: String] = [:]
        for a in sonuc.adaylar where !a.host.isEmpty && urlHarita[a.host] == nil {
            urlHarita[a.host] = a.url
        }
        var kullanilan: [String] = []
        for s in secim {
            for h in s.kaynak where !kullanilan.contains(h) { kullanilan.append(h) }
        }
        var siteler: [Kaynak] = []
        for h in kullanilan {
            siteler.append(Kaynak(host: h, url: urlHarita[h] ?? "", guven: guvenEtiket(h), kullanildi: true))
        }
        var digerler: [(String, Double)] = []
        for a in sonuc.adaylar where !a.host.isEmpty && !kullanilan.contains(a.host) {
            if !digerler.contains(where: { $0.0 == a.host }) { digerler.append((a.host, a.puan)) }
        }
        digerler.sort { $0.1 > $1.1 }
        for d in digerler.prefix(8) {
            siteler.append(Kaynak(host: d.0, url: urlHarita[d.0] ?? "", guven: guvenEtiket(d.0), kullanildi: false))
        }

        var parca: [String] = []
        if !duz.notlar.isEmpty {
            parca.append("Yazımı şöyle anladım: " + duz.notlar.joined(separator: ", "))
        }

        let seviyeNo = secim.isEmpty ? 0 : guvenDuzeyi(secim, siteler)
        if !secim.isEmpty && seviyeNo == 0 {
            parca.append("Doğrulanamadı: aşağıdaki bilgi tek kaynakta geçiyor, kesin bilgi sayma.")
        }

        if !secim.isEmpty {
            var baslikYazildi = false
            var maddeler: [String] = []
            for (i, s) in secim.enumerated() {
                var t = noktala(kisalt(s.metin, i == 0 ? 260 : 200))
                if s.sayi >= 2 { t += " (\(s.sayi) kaynakta teyit)" }
                if i == 0 && s.tanim {
                    parca.append("\(konu)\n" + t)
                    baslikYazildi = true
                } else {
                    maddeler.append("• " + t)
                }
            }
            if baslikYazildi {
                if !maddeler.isEmpty {
                    parca.append("Ayrıca:\n" + maddeler.joined(separator: "\n"))
                }
            } else {
                parca.append("\(konu) hakkında bulduklarım:\n" + maddeler.joined(separator: "\n"))
            }
        }
        if !hafSatir.isEmpty {
            parca.append("Hafızamda:\n" + hafSatir.map { "• " + noktala(kisalt($0, 200)) }.joined(separator: "\n"))
        }

        if !secim.isEmpty {
            let seviye = ["düşük", "orta", "yüksek"][seviyeNo]
            var son = "Güven: \(seviye) · \(kullanilan.count) site"
            if seviye == "düşük" { son += " · tek kaynak, doğrulanmadı" }
            parca.append(son)
        }

        return Sonuc(metin: parca.joined(separator: "\n\n"), aranan: konu, kaynaklar: siteler)
    }
}
