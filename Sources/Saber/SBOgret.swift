// Sources/Saber/SBOgret.swift
import SwiftUI

struct SBOgretKayit: Identifiable {
    let id: Int
    let soru: String
    let cevap: String
}

struct SBNotKayit: Identifiable {
    let id: Int
    let metin: String
    let zaman: Double
}

struct SBGorevKayit: Identifiable {
    let id: Int
    let metin: String
    let bitti: Bool
}

enum SBOgret {

    // MARK: Tablolar
    static func hazirla() {
        _ = SBVeri.shared.calistir("CREATE TABLE IF NOT EXISTS ogret(id INTEGER PRIMARY KEY AUTOINCREMENT, soru TEXT NOT NULL, cevap TEXT NOT NULL, zaman REAL)")
        _ = SBVeri.shared.calistir("CREATE TABLE IF NOT EXISTS ogret_kisi(id INTEGER PRIMARY KEY AUTOINCREMENT, tur TEXT NOT NULL, deger TEXT NOT NULL, zaman REAL)")
        _ = SBVeri.shared.calistir("CREATE TABLE IF NOT EXISTS notlar(id INTEGER PRIMARY KEY AUTOINCREMENT, metin TEXT NOT NULL, zaman REAL)")
        _ = SBVeri.shared.calistir("CREATE TABLE IF NOT EXISTS gorev(id INTEGER PRIMARY KEY AUTOINCREMENT, metin TEXT NOT NULL, bitti INTEGER DEFAULT 0, zaman REAL)")
    }

    // MARK: Tek giriş fonksiyonu (SBZeka çağırır)
    /// Eşleşme varsa cevabı döner, yoksa nil (o zaman LLM / anahtarsız akış devam eder).
    static func onCevap(_ mesaj: String) -> String? {
        hazirla()
        let m = mesaj.trimmingCharacters(in: .whitespacesAndNewlines)
        if m.isEmpty { return nil }
        let h = ham(m)
        let w = h.map { SBMetin.kucuk($0) }
        if w.isEmpty { return nil }

        if let c = ogretilenCevap(m) { return c }
        if let c = ogretKomutu(m) { return c }
        if let c = notKomut(m, w) { return c }
        if let c = gorevKomut(m, w) { return c }
        if let c = SBHatirlat.kur(m) { return c }
        if let c = komut(m, w) { return c }
        if let c = zamanSorusu(w) { return c }
        if let c = sansKomut(w) { return c }
        if let c = hesap(m) { return c }
        if let c = kurSorusu(w) { return c }
        if let c = birimCevir(m) { return c }
        if let c = kisiSorusu(w) { return c }
        if let c = kisiYakala(h, w) { return c }
        if let c = SBSohbet.cevap(m, w) { return c }
        if let c = kalip(w) { return c }
        if !SBAnahtar.var_, let c = bilgiCumlesi(m) { return c }
        return nil
    }

    // MARK: Öğretme (ekran kullanır)
    @discardableResult
    static func ogret(soru: String, cevap: String) -> Bool {
        hazirla()
        let s = soru.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = cevap.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || c.isEmpty { return false }
        let norm = anahtar(s)
        for r in SBVeri.shared.sor("SELECT id, soru FROM ogret") {
            if anahtar(r.s("soru")) == norm {
                _ = SBVeri.shared.calistir("DELETE FROM ogret WHERE id=?", [r.i("id")])
            }
        }
        let sonuc = SBVeri.shared.calistir("INSERT INTO ogret(soru,cevap,zaman) VALUES(?,?,?)",
                                           [String(s.prefix(500)), String(c.prefix(1000)), SBBilgi.simdi()])
        return sonuc.tamam
    }

    static func hepsi() -> [SBOgretKayit] {
        hazirla()
        return SBVeri.shared.sor("SELECT id, soru, cevap FROM ogret ORDER BY id DESC").map {
            SBOgretKayit(id: Int($0.i("id")), soru: $0.s("soru"), cevap: $0.s("cevap"))
        }
    }

    static func sil(_ id: Int) {
        _ = SBVeri.shared.calistir("DELETE FROM ogret WHERE id=?", [id])
    }

    // MARK: Not defteri (ekran ve komut kullanır)
    static func notlar() -> [SBNotKayit] {
        hazirla()
        return SBVeri.shared.sor("SELECT id, metin, zaman FROM notlar ORDER BY id ASC").map {
            SBNotKayit(id: Int($0.i("id")), metin: $0.s("metin"), zaman: $0.f("zaman"))
        }
    }

    @discardableResult
    static func notEkle(_ metin: String) -> Bool {
        hazirla()
        let t = metin.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return false }
        let r = SBVeri.shared.calistir("INSERT INTO notlar(metin,zaman) VALUES(?,?)",
                                       [String(t.prefix(1000)), Date().timeIntervalSince1970])
        return r.tamam
    }

    static func notSil(_ id: Int) {
        _ = SBVeri.shared.calistir("DELETE FROM notlar WHERE id=?", [id])
    }

    // MARK: Görev listesi
    static func gorevler() -> [SBGorevKayit] {
        hazirla()
        return SBVeri.shared.sor("SELECT id, metin, bitti FROM gorev ORDER BY id ASC").map {
            SBGorevKayit(id: Int($0.i("id")), metin: $0.s("metin"), bitti: Int($0.i("bitti")) == 1)
        }
    }

    @discardableResult
    static func gorevEkle(_ metin: String) -> Bool {
        hazirla()
        let t = metin.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return false }
        let r = SBVeri.shared.calistir("INSERT INTO gorev(metin,bitti,zaman) VALUES(?,?,?)",
                                       [String(t.prefix(500)), 0, Date().timeIntervalSince1970])
        return r.tamam
    }

    static func gorevDurum(_ id: Int, bitti: Bool) {
        _ = SBVeri.shared.calistir("UPDATE gorev SET bitti=? WHERE id=?", [bitti ? 1 : 0, id])
    }

    static func gorevSil(_ id: Int) {
        _ = SBVeri.shared.calistir("DELETE FROM gorev WHERE id=?", [id])
    }

    // MARK: Metin yardımcıları
    private static let trLocale = Locale(identifier: "tr_TR")

    private static func ham(_ s: String) -> [String] {
        s.split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map { String($0) }
    }

    private static func kokler(_ s: String) -> [String] {
        ham(s).map { String(SBMetin.kucuk($0).prefix(5)) }
    }

    private static func anahtar(_ s: String) -> String {
        Array(Set(kokler(s))).sorted().joined(separator: " ")
    }

    private static func sec(_ kat: String, _ liste: [String]) -> String {
        if liste.count <= 1 { return liste.first ?? "" }
        let k = "sb_ogret_son_" + kat
        let son = Int(SBVeri.shared.metaOku(k) ?? "") ?? -1
        var i = Int.random(in: 0..<liste.count)
        if i == son { i = (i + 1) % liste.count }
        SBVeri.shared.metaYaz(k, String(i))
        return liste[i]
    }

    /// Regex eşleşmesi: [0] tüm eşleşme, [1...] gruplar. Yoksa nil.
    private static func eslesme(_ desen: String, _ s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: desen, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return nil }
        let ns = s as NSString
        guard let r = re.firstMatch(in: s, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        var out: [String] = []
        for i in 0..<r.numberOfRanges {
            let g = r.range(at: i)
            out.append(g.location == NSNotFound ? "" : ns.substring(with: g))
        }
        return out
    }

    private static func sayiAl(_ s: String) -> Double? {
        Double(s.replacingOccurrences(of: ",", with: "."))
    }

    private static func tamSayi(_ w: [String]) -> Int? {
        for x in w {
            if let n = Int(x) { return n }
        }
        return nil
    }

    private static func bicim(_ d: Double, _ ondalik: Int = 4) -> String {
        if !d.isFinite { return "?" }
        if d == d.rounded() && abs(d) < 1e15 { return String(Int64(d)) }
        if abs(d) >= 1e15 { return String(format: "%.4g", d) }
        var s = String(format: "%.\(ondalik)f", d)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s.replacingOccurrences(of: ".", with: ",")
    }

    private static func zamanYaz(_ t: Double, _ kalip: String) -> String {
        let f = DateFormatter()
        f.locale = trLocale
        f.dateFormat = kalip
        return f.string(from: Date(timeIntervalSince1970: t))
    }

    private static func kisalt(_ s: String, _ maks: Int) -> String {
        if s.count <= maks { return s }
        return String(s.prefix(maks)) + "…"
    }

    // MARK: Öğretilen cevap eşleştirme
    private static func ogretilenCevap(_ m: String) -> String? {
        let mk = Set(kokler(m))
        if mk.isEmpty { return nil }
        var en = 0.0
        var cev: String? = nil
        for r in SBVeri.shared.sor("SELECT soru, cevap FROM ogret") {
            let sk = Set(kokler(r.s("soru")))
            if sk.isEmpty { continue }
            let p = Double(mk.intersection(sk).count) / Double(mk.union(sk).count)
            if p > en {
                en = p
                cev = r.s("cevap")
            }
        }
        return en >= 0.6 ? cev : nil
    }

    // MARK: Sohbetten öğretme: "öğret: soru => cevap", "unut: soru"
    private static func ogretKomutu(_ m: String) -> String? {
        if let g = eslesme("^\\s*öğret\\s*[:：]\\s*(.+?)\\s*(?:=>|->|→|=)\\s*(.+)$", m), g.count >= 3 {
            if ogret(soru: g[1], cevap: g[2]) {
                return "Öğrendim. \"\(kisalt(g[1], 60))\" denirse şöyle cevap vereceğim."
            }
            return "veri yok (öğretilemedi; soru ve cevap boş olamaz)"
        }
        if let g = eslesme("^\\s*unut\\s*[:：]?\\s*(.+)$", m), g.count >= 2 {
            let norm = anahtar(g[1])
            if norm.isEmpty { return "veri yok (unutulacak soru yazılmadı)" }
            var silinen = 0
            for r in SBVeri.shared.sor("SELECT id, soru FROM ogret") {
                if anahtar(r.s("soru")) == norm {
                    _ = SBVeri.shared.calistir("DELETE FROM ogret WHERE id=?", [r.i("id")])
                    silinen += 1
                }
            }
            return silinen > 0 ? "Unuttum." : "veri yok (bu soruyla öğretilmiş cevap bulunamadı)"
        }
        return nil
    }

    // MARK: Not komutları
    private static func notKomut(_ m: String, _ w: [String]) -> String? {
        guard let ilk = w.first else { return nil }
        let notVar = w.contains { $0.hasPrefix("not") }
        if !notVar { return nil }
        let sayi = tamSayi(w)
        let hepsiKelime = ["tüm", "hepsini", "bütün", "notları", "notlarımı", "notlarim"]

        // Ekleme
        if let g = eslesme("^\\s*(?:(?:şunu|bunu|bir)\\s+)?not\\s+(?:al|ekle|et|yaz|tut)\\b\\s*[:：,\\-–]?\\s*(.+)$", m), g.count >= 2 {
            return notEkle(g[1]) ? "Not aldım: \(kisalt(g[1].trimmingCharacters(in: .whitespacesAndNewlines), 120))" : "veri yok (not kaydedilemedi)"
        }
        if let g = eslesme("^\\s*not\\s*[:：]\\s*(.+)$", m), g.count >= 2 {
            return notEkle(g[1]) ? "Not aldım: \(kisalt(g[1].trimmingCharacters(in: .whitespacesAndNewlines), 120))" : "veri yok (not kaydedilemedi)"
        }
        if let g = eslesme("^\\s*(.+?)\\s+not\\s+(?:al|et)\\s*$", m), g.count >= 2, w.count <= 40 {
            return notEkle(g[1]) ? "Not aldım: \(kisalt(g[1], 120))" : "veri yok (not kaydedilemedi)"
        }

        // Arama
        if ilk == "not" && w.count >= 3 && w[1] == "ara" {
            let q = w.dropFirst(2).joined(separator: " ")
            let kk = Set(kokler(q))
            var bulunan: [String] = []
            var n = 0
            for k in notlar() {
                n += 1
                let nk = Set(kokler(k.metin))
                if !kk.isDisjoint(with: nk) {
                    bulunan.append("\(n). \(kisalt(k.metin, 140))")
                }
            }
            if bulunan.isEmpty { return "veri yok (\"\(q)\" geçen not bulunamadı)" }
            return "Bulunan notlar:\n" + bulunan.prefix(10).joined(separator: "\n")
        }

        // Düzenleme
        if ilk == "not", let g = eslesme("düzenle\\s+(\\d+)\\s*[:：\\-–]?\\s*(.+)$", m), g.count >= 3 {
            guard let n = Int(g[1]) else { return nil }
            let l = notlar()
            if n < 1 || n > l.count { return "veri yok (\(n) numaralı not yok; toplam \(l.count) not var)" }
            let yeni = g[2].trimmingCharacters(in: .whitespacesAndNewlines)
            if yeni.isEmpty { return "veri yok (yeni metin yazılmadı)" }
            _ = SBVeri.shared.calistir("UPDATE notlar SET metin=? WHERE id=?", [String(yeni.prefix(1000)), l[n - 1].id])
            return "\(n). notu güncelledim."
        }

        // Silme
        if w.contains("sil") || w.contains("temizle") {
            if w.count > 5 { return nil }
            if let n = sayi {
                let l = notlar()
                if n < 1 || n > l.count { return "veri yok (\(n) numaralı not yok; toplam \(l.count) not var)" }
                notSil(l[n - 1].id)
                return "\(n). notu sildim."
            }
            if w.contains(where: { hepsiKelime.contains($0) }) || w.contains("temizle") {
                let l = notlar()
                if l.isEmpty { return "veri yok (not defteri zaten boş)" }
                _ = SBVeri.shared.calistir("DELETE FROM notlar")
                return "\(l.count) notun hepsini sildim."
            }
            return "veri yok (silinecek not numarası yazılmadı; örnek: not sil 2)"
        }

        // Son not
        if w.count <= 3 && w.contains("son") && (w.contains("not") || w.contains("notum") || w.contains("notu")) {
            guard let k = notlar().last else { return "veri yok (not defteri boş)" }
            return "Son notun: \(k.metin) — \(zamanYaz(k.zaman, "d MMM HH:mm"))"
        }

        // Liste
        let listeKelime = ["listesi", "liste", "göster", "listele", "defteri", "defterim"]
        let listeIstegi = (ilk.hasPrefix("notlar") && w.count <= 4 && !w.contains("nedir"))
            || (ilk == "not" && w.count >= 2 && w.count <= 3 && listeKelime.contains(w[1]))
        if listeIstegi { return notListesi() }
        return nil
    }

    private static func notListesi() -> String {
        let l = notlar()
        if l.isEmpty { return "veri yok (not defteri boş; örnek: not al: süt al)" }
        let son = l.suffix(15)
        var n = l.count - son.count
        var s = "Notların (\(l.count)):"
        if n > 0 { s += "\n(önceki \(n) not gizli; 'not ara <kelime>' ile bul)" }
        for k in son {
            n += 1
            s += "\n\(n). \(kisalt(k.metin, 160)) — \(zamanYaz(k.zaman, "d MMM HH:mm"))"
        }
        return s
    }

    // MARK: Görev komutları
    private static func gorevKomut(_ m: String, _ w: [String]) -> String? {
        guard let ilk = w.first else { return nil }
        let gorevAnahtar = ["görev", "gorev", "görevlerim", "görevler", "görevleri", "yapılacak", "yapılacaklar", "yapılacaklara", "gorevlerim"]
        if !w.contains(where: { gorevAnahtar.contains($0) }) { return nil }

        // Ekleme
        if let g = eslesme("^\\s*(?:görev|gorev|yapılacaklar|yapılacaklara|yapılacak)\\s*(?:ekle)?\\s*[:：]\\s*(.+)$", m), g.count >= 2 {
            return gorevEkle(g[1]) ? "Göreve ekledim: \(kisalt(g[1].trimmingCharacters(in: .whitespacesAndNewlines), 120))" : "veri yok (görev kaydedilemedi)"
        }
        if let g = eslesme("^\\s*(?:görev|gorev|yapılacaklara|yapılacak)\\s+ekle\\s+(.+)$", m), g.count >= 2 {
            return gorevEkle(g[1]) ? "Göreve ekledim: \(kisalt(g[1].trimmingCharacters(in: .whitespacesAndNewlines), 120))" : "veri yok (görev kaydedilemedi)"
        }

        // Biten görevleri temizle
        if (w.contains("biten") || w.contains("bitenleri") || w.contains("tamamlananları")) && (w.contains("temizle") || w.contains("sil")) {
            let l = gorevler().filter { $0.bitti }
            if l.isEmpty { return "veri yok (biten görev yok)" }
            _ = SBVeri.shared.calistir("DELETE FROM gorev WHERE bitti=1")
            return "\(l.count) biten görevi temizledim."
        }

        let l = gorevler()
        if let n = tamSayi(w), w.count <= 5 {
            let bittiKelime = ["bitti", "tamam", "yapıldı", "tamamla", "tamamlandı", "bitir"]
            let acKelime = ["geri", "aç", "açık"]
            if n < 1 || n > l.count {
                if w.contains("sil") || w.contains(where: { bittiKelime.contains($0) }) {
                    return "veri yok (\(n) numaralı görev yok; toplam \(l.count) görev var)"
                }
                return nil
            }
            let g = l[n - 1]
            if w.contains("sil") {
                gorevSil(g.id)
                return "\(n). görevi sildim."
            }
            if w.contains(where: { bittiKelime.contains($0) }) {
                gorevDurum(g.id, bitti: true)
                return "Tamamlandı: \(kisalt(g.metin, 100))"
            }
            if w.contains(where: { acKelime.contains($0) }) {
                gorevDurum(g.id, bitti: false)
                return "Tekrar açtım: \(kisalt(g.metin, 100))"
            }
        }

        // Liste
        let listeIstegi = ["görevlerim", "görevler", "yapılacaklar", "görevleri", "gorevlerim"].contains(ilk)
            || (w.count <= 3 && (w.contains("listesi") || w.contains("listem") || w.contains("göster")))
        if listeIstegi && w.count <= 4 {
            if l.isEmpty { return "veri yok (görev listesi boş; örnek: görev ekle: fatura öde)" }
            let acik = l.filter { !$0.bitti }.count
            var s = "Görevlerin (açık \(acik) / toplam \(l.count)):"
            var n = 0
            for g in l.suffix(20) {
                n += 1
                let no = l.count - min(l.count, 20) + n
                s += "\n\(no). \(g.bitti ? "☑" : "☐") \(kisalt(g.metin, 140))"
            }
            return s
        }
        return nil
    }

    // MARK: Komutlar
    private static func komut(_ m: String, _ w: [String]) -> String? {
        guard let ilk = w.first else { return nil }

        var govde = ""
        if let r = m.firstIndex(where: { $0.isWhitespace }) {
            govde = String(m[r...]).trimmingCharacters(in: CharacterSet(charactersIn: " :-–\n\t"))
        }

        if ilk == "araştır" || ilk == "arastir" {
            if govde.isEmpty { return "veri yok (araştırılacak konu yazılmadı)" }
            let konu = String(govde.prefix(120))
            let ok = SBBilgi.merakEkle(konu, oncelik: 1, kaynak: "kullanici")
            if ok {
                return "Araştırıyorum: \(konu). Uygulama açıkken taranır; kapalıyken tarama olmaz."
            }
            return "veri yok (konu eklenemedi; zaten kuyrukta olabilir)"
        }

        if ilk == "hatırla" || ilk == "hatirla" {
            if govde.isEmpty { return "veri yok (hatırlanacak bilgi yazılmadı)" }
            let ok = SBHafiza.hafizaEkle(govde, tur: "bilgi", onem: 0.8)
            return ok ? "Kaydettim, hatırlayacağım: \(govde)" : "veri yok (kaydedilemedi)"
        }

        let ogrendinKelime = ["öğrendin", "ogrendin", "öğrendiklerin", "öğrendiklerini", "öğrendiklerim"]
        if w.count <= 7 && w.contains(where: { ogrendinKelime.contains($0) }) {
            let dur: Set<String> = ["ne", "neler", "neleri", "bana", "söyle", "anlat", "özetle", "bugün", "bu", "şu",
                                    "ana", "kadar", "son", "bir", "bakalım", "peki", "sen", "yeni", "özet", "listele",
                                    "göster", "hakkında", "şimdiye", "şimdi", "kaç", "tane", "dün", "gün", "içinde",
                                    "saatte", "24", "öğrendin", "ogrendin", "öğrendiklerin", "öğrendiklerini", "öğrendiklerim"]
            let kalan = w.filter { !dur.contains($0) }
            if !kalan.isEmpty { return nil }
            if w.contains("bugün") || w.contains("yeni") || w.contains("dün") { return bugunOgrendim() }
            return SBOzet.ogrendiklerim()
        }
        return nil
    }

    /// Son 24 saatte öğrenilenler.
    private static func bugunOgrendim() -> String {
        let esik = Int(SBBilgi.simdi() - 86400)
        let sayfaN = SBVeri.shared.sayi("SELECT COUNT(*) FROM sayfa WHERE zaman > \(esik)")
        let olguN = SBVeri.shared.sayi("SELECT COUNT(*) FROM olgu WHERE zaman > \(esik)")
        if sayfaN == 0 && olguN == 0 {
            return "veri yok (son 24 saatte yeni kayıt yok; tarama uygulama açıkken çalışır)"
        }
        var secilen: [String] = []
        var satirlar: [String] = []
        let kayitlar = SBVeri.shared.sor("SELECT metin, url FROM olgu WHERE zaman > \(esik) ORDER BY onem DESC LIMIT 80")
        for r in kayitlar {
            let t = SBOzet.temizle(r.s("metin"))
            if !SBOzet.temizMi(t) || t.count < 30 { continue }
            var benzer = false
            for s in secilen where SBMetin.benzerlik(t, s) > 0.5 {
                benzer = true
                break
            }
            if benzer { continue }
            secilen.append(t)
            var satir = "• " + kisalt(t, 200)
            if let h = URL(string: r.s("url"))?.host { satir += " (" + h + ")" }
            satirlar.append(satir)
            if satirlar.count >= 6 { break }
        }
        var s = "Son 24 saatte \(sayfaN) sayfa okudum, \(olguN) olgu kaydettim."
        if satirlar.isEmpty {
            s += "\n\nveri yok (temiz ve Türkçe yeni olgu bulunamadı)"
        } else {
            s += "\n\nÖne çıkanlar:\n" + satirlar.joined(separator: "\n")
        }
        return s + "\n\nNot: Taranan sayfalardan çıkarıldı, doğrulanmamış olabilir."
    }

    // MARK: Cümleyle sunma
    static func bilgiCumlesi(_ soru: String) -> String? {
        guard let ilk = SBBilgi.olguBul(soru, n: 1).first else { return nil }
        return "Bu konuda şunu öğrendim: \(ilk.s("metin")), kaynağı: \(ilk.s("url"))"
    }

    // MARK: Saat ve tarih
    private static func zamanSorusu(_ w: [String]) -> String? {
        if w.count > 5 { return nil }
        let s = Set(w)
        let simdi = Date().timeIntervalSince1970
        if s.contains("saat") && !s.isDisjoint(with: ["kaç", "kaçtı", "kac", "kaçta"]) {
            return "Saat \(zamanYaz(simdi, "HH:mm"))."
        }
        if s.contains("tarih") && (s.contains("bugün") || w.count == 1 || s.contains("ne")) {
            return "Bugün \(zamanYaz(simdi, "d MMMM yyyy EEEE"))."
        }
        if s.contains("günlerden") && s.contains("ne") {
            return "Bugün \(zamanYaz(simdi, "EEEE"))."
        }
        if s.contains("bugün") && s.contains("ayın") && s.contains("kaçı") {
            return "Bugün ayın \(zamanYaz(simdi, "d")). günü: \(zamanYaz(simdi, "d MMMM yyyy EEEE"))."
        }
        if s.contains("hangi") && (s.contains("gündeyiz") || s.contains("aydayız")) {
            return "Bugün \(zamanYaz(simdi, "d MMMM yyyy EEEE"))."
        }
        return nil
    }

    // MARK: Zar, yazı tura
    private static func sansKomut(_ w: [String]) -> String? {
        if w.count > 4 { return nil }
        let s = Set(w)
        if s.contains("zar") && !s.isDisjoint(with: ["at", "atar", "atsana", "atalım"]) {
            return "Zar: \(Int.random(in: 1...6))"
        }
        if s.contains("yazı") && s.contains("tura") {
            return Bool.random() ? "Yazı." : "Tura."
        }
        if s.contains("yazıtura") {
            return Bool.random() ? "Yazı." : "Tura."
        }
        return nil
    }

    // MARK: Hesaplama
    private struct Cozucu {
        let c: [Character]
        var i = 0
        var hata = false

        init(_ s: String) {
            c = Array(s.filter { !$0.isWhitespace })
        }

        mutating func coz() -> Double? {
            let v = toplama()
            if hata || i != c.count || !v.isFinite { return nil }
            return v
        }

        mutating func toplama() -> Double {
            var v = carpma()
            while i < c.count, c[i] == "+" || c[i] == "-" {
                let op = c[i]
                i += 1
                let r = carpma()
                v = op == "+" ? v + r : v - r
            }
            return v
        }

        mutating func carpma() -> Double {
            var v = us()
            while i < c.count, c[i] == "*" || c[i] == "/" {
                let op = c[i]
                i += 1
                let r = us()
                if op == "*" {
                    v = v * r
                } else {
                    if r == 0 { hata = true; return 0 }
                    v = v / r
                }
            }
            return v
        }

        mutating func us() -> Double {
            let v = tekli()
            if i < c.count, c[i] == "^" {
                i += 1
                let r = us()
                return pow(v, r)
            }
            return v
        }

        mutating func tekli() -> Double {
            if i < c.count, c[i] == "-" {
                i += 1
                return -tekli()
            }
            if i < c.count, c[i] == "+" {
                i += 1
                return tekli()
            }
            return atom()
        }

        mutating func atom() -> Double {
            if i >= c.count { hata = true; return 0 }
            if c[i] == "(" {
                i += 1
                let v = toplama()
                if i < c.count, c[i] == ")" {
                    i += 1
                } else {
                    hata = true
                }
                return v
            }
            var s = ""
            while i < c.count, c[i].isNumber || c[i] == "." {
                s.append(c[i])
                i += 1
            }
            if let d = Double(s) { return d }
            hata = true
            return 0
        }
    }

    private static func yuzdeHesap(_ t: String) -> String? {
        let N = "(-?\\d+(?:[.,]\\d+)?)"
        let ek = "[a-zçğıöşü]*"

        // 200 yüzde 15 artır / indir
        if let g = eslesme("^\(N)\(ek)\\s+yüzde\\s+\(N)\(ek)\\s+(artır|ekle|zam|indir|çıkar|düş|indirim)\\w*$", t), g.count >= 4,
           let a = sayiAl(g[1]), let b = sayiAl(g[2]) {
            let artis = ["artır", "ekle", "zam"].contains(g[3])
            let sonuc = artis ? a * (1 + b / 100) : a * (1 - b / 100)
            return "\(bicim(a)) sayısına %\(bicim(b)) \(artis ? "eklenince" : "indirilince"): \(bicim(sonuc))"
        }
        // 50 nin yüzde kaçı 10
        if let g = eslesme("^\(N)\\s*\(ek)\\s+yüzde\\s+kaçı\\s+\(N)\(ek)$", t), g.count >= 3,
           let a = sayiAl(g[1]), let b = sayiAl(g[2]) {
            if a == 0 { return "veri yok (sıfırın yüzdesi hesaplanamaz)" }
            return "\(bicim(b)), \(bicim(a)) sayısının %\(bicim(b / a * 100, 2)) kadarıdır."
        }
        // 15 yüzde 20
        if let g = eslesme("^\(N)\(ek)\\s+yüzde\\s+\(N)\(ek)(?:\\s+(?:kaç|kaçtır|eder))?$", t), g.count >= 3,
           let a = sayiAl(g[1]), let b = sayiAl(g[2]) {
            return "\(bicim(a)) sayısının %\(bicim(b))'i: \(bicim(a * b / 100))"
        }
        // yüzde 20 si 150 / yüzde 20 150
        if let g = eslesme("^yüzde\\s+\(N)\(ek)\\s+\(N)\(ek)?$", t), g.count >= 3,
           let b = sayiAl(g[1]), let a = sayiAl(g[2]) {
            return "\(bicim(a)) sayısının %\(bicim(b))'i: \(bicim(a * b / 100))"
        }
        return nil
    }

    private static func hesap(_ m: String) -> String? {
        var t = SBMetin.kucuk(m)
        guard t.contains(where: { $0.isNumber }), t.count <= 90 else { return nil }
        t = t.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
        for x in ["hesapla", "kaç eder", "kaçtır", "kaç yapar", "eşittir", "=", "?"] {
            t = t.replacingOccurrences(of: x, with: " ")
        }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if let y = yuzdeHesap(t) { return y }

        t = " " + t + " "
        let kelimeler: [(String, String)] = [(" artı ", " + "), (" eksi ", " - "), (" çarpı ", " * "),
                                             (" bölü ", " / "), (" kere ", " * "), (" üssü ", " ^ ")]
        for (a, b) in kelimeler { t = t.replacingOccurrences(of: a, with: b) }
        t = t.replacingOccurrences(of: "(?<=\\d)\\s*x\\s*(?=\\d)", with: "*", options: .regularExpression)
        t = t.replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/")
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)

        let izin = Set("0123456789+-*/^()., ")
        if t.contains(where: { !izin.contains($0) }) { return nil }
        if !t.contains(where: { "+-*/^".contains($0) }) { return nil }
        if eslesme("^\\d{1,2}\\s*[-/.]\\s*\\d{1,2}\\s*[-/.]\\s*\\d{2,4}$", t) != nil { return nil }

        let temiz = t.replacingOccurrences(of: ",", with: ".")
        var c = Cozucu(temiz)
        guard let v = c.coz() else { return "veri yok (işlem çözülemedi veya sıfıra bölme)" }
        return "\(t) = \(bicim(v))"
    }

    // MARK: Kur sorusu (internet gerekir)
    private static func kurSorusu(_ w: [String]) -> String? {
        if w.count > 6 { return nil }
        let s = Set(w)
        let para = ["dolar", "euro", "sterlin", "altın", "bitcoin", "btc", "usd", "eur", "gbp", "gram"]
        if s.isDisjoint(with: para) { return nil }
        if s.contains("tl") || s.contains("kur") || s.contains("kaç") || s.contains("fiyat") || s.contains("fiyatı") {
            return "veri yok (kur ve fiyat için internet gerekir; hesaplama ve birim çevirme yerel çalışır)"
        }
        return nil
    }

    // MARK: Birim çevirme
    private static let birimTablo: [String: (String, Double)] = [
        "km": ("uzunluk", 1000), "kilometre": ("uzunluk", 1000),
        "m": ("uzunluk", 1), "metre": ("uzunluk", 1),
        "cm": ("uzunluk", 0.01), "santimetre": ("uzunluk", 0.01), "santim": ("uzunluk", 0.01),
        "mm": ("uzunluk", 0.001), "milimetre": ("uzunluk", 0.001),
        "mil": ("uzunluk", 1609.344), "mile": ("uzunluk", 1609.344),
        "ft": ("uzunluk", 0.3048), "fit": ("uzunluk", 0.3048), "foot": ("uzunluk", 0.3048),
        "inç": ("uzunluk", 0.0254), "inc": ("uzunluk", 0.0254), "inch": ("uzunluk", 0.0254),
        "yard": ("uzunluk", 0.9144),
        "kg": ("ağırlık", 1), "kilo": ("ağırlık", 1), "kilogram": ("ağırlık", 1),
        "g": ("ağırlık", 0.001), "gram": ("ağırlık", 0.001),
        "lb": ("ağırlık", 0.45359237), "libre": ("ağırlık", 0.45359237), "pound": ("ağırlık", 0.45359237),
        "ons": ("ağırlık", 0.0283495), "oz": ("ağırlık", 0.0283495),
        "l": ("hacim", 1), "lt": ("hacim", 1), "litre": ("hacim", 1),
        "ml": ("hacim", 0.001), "mililitre": ("hacim", 0.001),
        "galon": ("hacim", 3.78541),
        "c": ("sıcaklık", 1), "celsius": ("sıcaklık", 1), "santigrat": ("sıcaklık", 1),
        "f": ("sıcaklık", 2), "fahrenheit": ("sıcaklık", 2),
        "k": ("sıcaklık", 3), "kelvin": ("sıcaklık", 3)
    ]

    private static func sicaklikCevir(_ v: Double, _ a: Double, _ b: Double) -> Double {
        let c: Double = a == 1 ? v : (a == 2 ? (v - 32) * 5 / 9 : v - 273.15)
        return b == 1 ? c : (b == 2 ? c * 9 / 5 + 32 : c + 273.15)
    }

    private static func birimCevir(_ m: String) -> String? {
        var t = SBMetin.kucuk(m)
        guard t.contains(where: { $0.isNumber }), t.count <= 60 else { return nil }
        t = t.replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
        t = t.replacingOccurrences(of: "°", with: "").replacingOccurrences(of: "?", with: "")
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        let N = "(-?\\d+(?:[.,]\\d+)?)"
        guard let g = eslesme("^\(N)\\s*([a-zçğıöşü]+)\\s+(?:kaç|kac)\\s+([a-zçğıöşü]+)\\s*(?:eder|yapar|dır|dir)?$", t),
              g.count >= 4, let v = sayiAl(g[1]) else { return nil }
        guard let a = birimTablo[g[2]], let b = birimTablo[g[3]] else { return nil }
        if a.0 != b.0 {
            return "veri yok (birimler uyuşmuyor: \(a.0) ile \(b.0) çevrilemez)"
        }
        var sonuc = 0.0
        if a.0 == "sıcaklık" {
            sonuc = sicaklikCevir(v, a.1, b.1)
        } else {
            sonuc = v * a.1 / b.1
        }
        return "\(bicim(v)) \(g[2]) = \(bicim(sonuc)) \(g[3])"
    }

    // MARK: Kişi bilgisi
    private static func kisiAl(_ tur: String) -> [String] {
        SBVeri.shared.sor("SELECT deger FROM ogret_kisi WHERE tur=? ORDER BY id", [tur]).map { $0.s("deger") }
    }

    private static func kisiSorusu(_ w: [String]) -> String? {
        if w.count > 6 { return nil }
        let s = Set(w)
        let soruKelime: Set<String> = ["ne", "neleri", "neyi", "nelerden", "hangi"]

        if s.contains("adım") && !s.isDisjoint(with: ["ne", "neydi", "nedir", "biliyor", "hatırlıyor"]) {
            if let ad = kisiAl("ad").last { return "Adın \(ad)." }
            return "veri yok (adını henüz söylemedin)"
        }
        if (s.contains("severim") || s.contains("seviyorum")) && !s.isDisjoint(with: soruKelime) {
            let l = kisiAl("sever")
            if l.isEmpty { return "veri yok (neleri sevdiğini henüz söylemedin)" }
            return "Sevdiklerin: " + l.joined(separator: ", ") + "."
        }
        if s.contains("beni") && !s.isDisjoint(with: ["tanıyor", "tanıyorsun", "biliyor", "biliyorsun"]) {
            let ad = kisiAl("ad").last
            let l = kisiAl("sever")
            if ad == nil && l.isEmpty { return "veri yok (hakkında henüz bir şey öğrenmedim)" }
            var p: [String] = []
            if let a = ad { p.append("Adın \(a).") }
            if !l.isEmpty { p.append("Sevdiklerin: " + l.joined(separator: ", ") + ".") }
            return p.joined(separator: " ")
        }
        return nil
    }

    private static func kisiYakala(_ h: [String], _ w: [String]) -> String? {
        if w.count > 8 { return nil }

        if let i = w.firstIndex(of: "adım"), i + 1 < h.count, (i == 0 || w[i - 1] == "benim") {
            let sonraki = w[i + 1]
            if !["ne", "neydi", "nedir"].contains(sonraki) && h[i + 1].count >= 2 {
                let ham = h[i + 1]
                let ad = String(ham.prefix(1)).uppercased(with: trLocale) + String(ham.dropFirst()).lowercased(with: trLocale)
                _ = SBVeri.shared.calistir("DELETE FROM ogret_kisi WHERE tur='ad'")
                _ = SBVeri.shared.calistir("INSERT INTO ogret_kisi(tur,deger,zaman) VALUES(?,?,?)",
                                           ["ad", ad, SBBilgi.simdi()])
                _ = SBHafiza.hafizaEkle("Kullanıcının adı \(ad).", tur: "bilgi", onem: 0.8)
                return "Memnun oldum, \(ad). Adını kaydettim."
            }
        }

        if let i = w.firstIndex(of: "severim"), i >= 1 {
            let dur: Set<String> = ["ben", "çok", "en", "de", "da", "bir", "gerçekten", "hep", "ama"]
            let parca = h[0..<i].filter { !dur.contains(SBMetin.kucuk($0)) }
            let ne = parca.suffix(4).joined(separator: " ")
            if !ne.isEmpty {
                let var_ = kisiAl("sever").contains { SBMetin.kucuk($0) == SBMetin.kucuk(ne) }
                if !var_ {
                    _ = SBVeri.shared.calistir("INSERT INTO ogret_kisi(tur,deger,zaman) VALUES(?,?,?)",
                                               ["sever", ne, SBBilgi.simdi()])
                    _ = SBHafiza.hafizaEkle("Kullanıcı şunu sever: \(ne).", tur: "bilgi", onem: 0.6)
                }
                return "Tamam, \(ne) sevdiğini kaydettim."
            }
        }
        return nil
    }

    // MARK: Kalıp sohbet (SBSohbet eşleşmezse yedek)
    private static func kalip(_ w: [String]) -> String? {
        let s = Set(w)
        let n = w.count
        func icerir(_ x: [String]) -> Bool { !s.isDisjoint(with: x) }

        if n <= 4 && icerir(["günaydın", "gunaydin", "tünaydın"]) {
            return sec("gunaydin", ["Günaydın. Dinliyorum.", "Günaydın. Güne hazırım."])
        }
        if n <= 4 && s.contains("iyi") && s.contains("geceler") {
            return sec("gece", ["İyi geceler.", "İyi geceler. İyi dinlenmeler."])
        }
        if n <= 4 && s.contains("iyi") && s.contains("akşamlar") {
            return sec("aksam", ["İyi akşamlar.", "İyi akşamlar. Dinliyorum."])
        }
        if n <= 5 && icerir(["nasılsın", "nasılsınız", "naber", "nbr", "nasilsin"]) {
            return sec("nasilsin", ["İyiyim, teşekkür ederim. Dinliyorum.",
                                    "Gayet iyiyim. Dinliyorum.",
                                    "Düzgün çalışıyorum, teşekkür ederim."])
        }
        if n <= 4 && icerir(["selam", "merhaba", "selamlar", "slm", "meraba", "selamün", "selamun"]) {
            return sec("selam", ["Selam. Dinliyorum.",
                                 "Merhaba. Nasıl yardımcı olabilirim?",
                                 "Selam. Buradayım.",
                                 "Merhaba. Emrinizdeyim."])
        }
        if n <= 5 && icerir(["teşekkürler", "teşekkür", "sağol", "sağolun", "eyvallah", "tesekkurler", "saol"]) {
            return sec("tesekkur", ["Rica ederim.", "Ne demek.", "Görevim."])
        }
        if n <= 5 && (icerir(["kimsin", "kimsiniz"]) || (s.contains("adın") && icerir(["ne", "nedir"]))) {
            let ad = SBAyar.ad
            return sec("kimsin", ["Ben \(ad). Bu telefonda çalışan, yerel ve kişisel bir yapay zekâ asistanıyım.",
                                  "Adım \(ad). Kendi kendine öğrenen kişisel bir asistanım."])
        }
        if n <= 5 && icerir(["yardım", "yardim", "komutlar", "yapabilirsin"]) {
            return "Yapabildiklerim:\n• araştır <konu>\n• hatırla <bilgi>\n• ne öğrendin / bugün ne öğrendin\n• yarın 15:00'te anımsat <şey>\n• not al: <metin> | notlarım | not sil 2 | not ara <kelime> | not düzenle 2: <metin>\n• görev ekle: <metin> | görevlerim | görev 2 bitti | görev sil 2\n• 15 yüzde 20 | (12+8)*3 | 200 yüzde 15 artır\n• 10 km kaç mil | 100 f kaç c\n• saat kaç | bugün günlerden ne | zar at | yazı tura\n• öğret: soru => cevap | unut: soru\n• Adım <ad>, <şey> severim\n\nKalıp dışı sohbet için dil modeli gerekir; bilmediğime 'veri yok' derim."
        }
        if n <= 3 && icerir(["görüşürüz", "hoşçakal", "hoşça", "bye", "bay"]) {
            return sec("hosca", ["Görüşmek üzere.", "Hoşça kalın.", "İyi günler."])
        }
        return nil
    }
}

// MARK: Öğret / Notlar / Görevler ekranı
struct SBOgretEkrani: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    @State private var sekme = 0
    @State private var soru = ""
    @State private var cevap = ""
    @State private var liste: [SBOgretKayit] = []
    @State private var bilgi: String? = nil

    @State private var notMetin = ""
    @State private var notlar: [SBNotKayit] = []

    @State private var gorevMetin = ""
    @State private var gorevler: [SBGorevKayit] = []

    private let basliklar = ["Öğret", "Notlar", "Görevler"]

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 0) {
            ust(accent)
            Picker("", selection: $sekme) {
                Text("Öğret").tag(0)
                Text("Notlar").tag(1)
                Text("Görevler").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if sekme == 0 {
                        ogretSekme(accent)
                    } else if sekme == 1 {
                        notSekme(accent)
                    } else {
                        gorevSekme(accent)
                    }
                    Color.clear.frame(height: 70)
                }
                .padding(12)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { yukle() }
    }

    private func ust(_ accent: Color) -> some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(accent)
                    .frame(width: 40, height: 40)
            }
            Spacer()
            Text(basliklar[min(max(sekme, 0), 2)])
                .font(.system(size: 17, weight: .bold))
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    private func dugme(_ yazi: String, _ accent: Color, _ islem: @escaping () -> Void) -> some View {
        Button {
            islem()
        } label: {
            Text(yazi)
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(accent.opacity(0.2))
                .foregroundColor(accent)
                .cornerRadius(10)
        }
    }

    // MARK: Öğret sekmesi
    private func ogretSekme(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            form(accent)
            if let b = bilgi {
                Text(b)
                    .font(.footnote)
                    .foregroundColor(.gray)
            }
            Text("Öğretilenler (\(liste.count))")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.gray)
                .padding(.top, 6)
            if liste.isEmpty {
                Text("veri yok (henüz öğretilmiş cevap yok)")
                    .font(.footnote)
                    .foregroundColor(.gray)
            }
            ForEach(liste) { k in
                kart(k, accent)
            }
        }
    }

    private func form(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Şu denirse")
                .font(.system(size: 12))
                .foregroundColor(.gray)
            TextField("Soru", text: $soru, axis: .vertical)
                .lineLimit(1...3)
                .padding(10)
                .background(Color.gray.opacity(0.15))
                .cornerRadius(10)
            Text("Şöyle cevap ver")
                .font(.system(size: 12))
                .foregroundColor(.gray)
            TextField("Cevap", text: $cevap, axis: .vertical)
                .lineLimit(1...6)
                .padding(10)
                .background(Color.gray.opacity(0.15))
                .cornerRadius(10)
            dugme("Kaydet", accent) { kaydet() }
        }
    }

    private func kart(_ k: SBOgretKayit, _ accent: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(k.soru)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(accent)
                Text(k.cevap)
                    .font(.system(size: 14))
            }
            Spacer(minLength: 8)
            Button {
                Haptics.light()
                SBOgret.sil(k.id)
                yukle()
            } label: {
                Image(systemName: "trash")
                    .foregroundColor(.red)
                    .frame(width: 32, height: 32)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.15))
        .cornerRadius(12)
    }

    // MARK: Not sekmesi
    private func notSekme(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Yeni not", text: $notMetin, axis: .vertical)
                .lineLimit(1...5)
                .padding(10)
                .background(Color.gray.opacity(0.15))
                .cornerRadius(10)
            dugme("Notu ekle", accent) { notKaydet() }
            Text("Notlar (\(notlar.count))")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.gray)
                .padding(.top, 6)
            if notlar.isEmpty {
                Text("veri yok (not defteri boş)")
                    .font(.footnote)
                    .foregroundColor(.gray)
            }
            ForEach(Array(notlar.reversed())) { k in
                notKart(k)
            }
        }
    }

    private func notKart(_ k: SBNotKayit) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(k.metin)
                    .font(.system(size: 14))
                Text(Self.zamanYaz(k.zaman))
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
            }
            Spacer(minLength: 8)
            Button {
                Haptics.light()
                SBOgret.notSil(k.id)
                yukle()
            } label: {
                Image(systemName: "trash")
                    .foregroundColor(.red)
                    .frame(width: 32, height: 32)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.15))
        .cornerRadius(12)
    }

    // MARK: Görev sekmesi
    private func gorevSekme(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Yeni görev", text: $gorevMetin, axis: .vertical)
                .lineLimit(1...3)
                .padding(10)
                .background(Color.gray.opacity(0.15))
                .cornerRadius(10)
            dugme("Görevi ekle", accent) { gorevKaydet() }
            let acik = gorevler.filter { !$0.bitti }.count
            Text("Görevler (açık \(acik) / toplam \(gorevler.count))")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.gray)
                .padding(.top, 6)
            if gorevler.isEmpty {
                Text("veri yok (görev listesi boş)")
                    .font(.footnote)
                    .foregroundColor(.gray)
            }
            ForEach(gorevler) { g in
                gorevKart(g, accent)
            }
        }
    }

    private func gorevKart(_ g: SBGorevKayit, _ accent: Color) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                Haptics.light()
                SBOgret.gorevDurum(g.id, bitti: !g.bitti)
                yukle()
            } label: {
                Image(systemName: g.bitti ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundColor(accent)
                    .frame(width: 32, height: 32)
            }
            Text(g.metin)
                .font(.system(size: 14))
                .strikethrough(g.bitti)
                .foregroundColor(g.bitti ? .gray : .primary)
            Spacer(minLength: 8)
            Button {
                Haptics.light()
                SBOgret.gorevSil(g.id)
                yukle()
            } label: {
                Image(systemName: "trash")
                    .foregroundColor(.red)
                    .frame(width: 32, height: 32)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.15))
        .cornerRadius(12)
    }

    // MARK: İşlemler
    private static func zamanYaz(_ t: Double) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "d MMM yyyy HH:mm"
        return f.string(from: Date(timeIntervalSince1970: t))
    }

    private func kaydet() {
        Haptics.light()
        if SBOgret.ogret(soru: soru, cevap: cevap) {
            soru = ""
            cevap = ""
            bilgi = "Kaydedildi."
            yukle()
        } else {
            bilgi = "Kaydedilemedi (soru ve cevap boş olamaz)."
        }
    }

    private func notKaydet() {
        Haptics.light()
        if SBOgret.notEkle(notMetin) {
            notMetin = ""
            yukle()
        }
    }

    private func gorevKaydet() {
        Haptics.light()
        if SBOgret.gorevEkle(gorevMetin) {
            gorevMetin = ""
            yukle()
        }
    }

    private func yukle() {
        liste = SBOgret.hepsi()
        notlar = SBOgret.notlar()
        gorevler = SBOgret.gorevler()
    }
}
