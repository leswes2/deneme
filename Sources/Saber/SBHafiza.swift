// Sources/Saber/SBHafiza.swift
import Foundation

enum SBHafiza {
    private static var v: SBVeri { SBVeri.shared }
    private static let temizSet = CharacterSet(charactersIn: "-•* ")

    private static func temizle(_ s: String) -> String {
        s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").trimmingCharacters(in: temizSet)
    }

    private static func benzersiz(_ a: [String]) -> [String] {
        var gorulen = Set<String>()
        var cikti: [String] = []
        for x in a where !gorulen.contains(x) {
            gorulen.insert(x)
            cikti.append(x)
        }
        return cikti
    }

    // MARK: Hafıza
    @discardableResult
    static func hafizaEkle(_ metin0: String, tur: String = "bilgi", onem: Double = 0.6) -> Bool {
        let metin = temizle(metin0)
        if metin.count < 6 || metin.count > 300 || metin.uppercased() == "YOK" { return false }
        for r in v.sor("SELECT id, metin FROM hafiza") {
            if SBMetin.benzerlik(metin, r.s("metin")) > 0.7 {
                v.calistir("UPDATE hafiza SET onem=MIN(1,onem+0.1), zaman=? WHERE id=?",
                           [SBBilgi.simdi(), Int64(r.i("id"))])
                return false
            }
        }
        let r = v.calistir("INSERT INTO hafiza(metin,tur,onem,zaman) VALUES(?,?,?,?)",
                           [metin, tur, onem, SBBilgi.simdi()])
        if !r.tamam { return false }
        v.calistir("INSERT INTO haf_ara(rowid,metin) VALUES(?,?)", [r.sonId, metin])
        v.gunluk("hafıza", "(\(tur)) \(metin)")
        return true
    }

    static func hafizaBul(_ soru: String, n: Int = 6) -> [String] {
        var sonuc = v.sor("SELECT metin FROM hafiza WHERE tur IN ('kimlik','kural') ORDER BY onem DESC, zaman DESC LIMIT 6").map { $0.s("metin") }
        let q = SBMetin.ftsSorgu(soru)
        if !q.isEmpty {
            sonuc += v.sor("SELECT hafiza.metin AS metin FROM haf_ara JOIN hafiza ON hafiza.id = haf_ara.rowid WHERE haf_ara MATCH ? ORDER BY bm25(haf_ara) LIMIT ?",
                           [q, n]).map { $0.s("metin") }
        }
        sonuc += v.sor("SELECT metin FROM hafiza ORDER BY zaman DESC LIMIT 3").map { $0.s("metin") }
        return Array(benzersiz(sonuc).prefix(n + 6))
    }

    // MARK: Dersler
    @discardableResult
    static func dersEkle(_ metin0: String) -> Bool {
        let metin = temizle(metin0)
        if metin.count < 10 || metin.count > 300 || metin.uppercased() == "YOK" { return false }
        for r in v.sor("SELECT metin FROM ders") {
            if SBMetin.benzerlik(metin, r.s("metin")) > 0.7 { return false }
        }
        v.calistir("INSERT OR IGNORE INTO ders(metin,zaman) VALUES(?,?)", [metin, SBBilgi.simdi()])
        v.gunluk("ders", metin)
        return true
    }

    static func dersleriAl(n: Int = 8) -> [String] {
        let rows = v.sor("SELECT id, metin FROM ders ORDER BY kullanim DESC, zaman DESC LIMIT ?", [n])
        for r in rows {
            v.calistir("UPDATE ders SET kullanim=kullanim+1 WHERE id=?", [Int64(r.i("id"))])
        }
        return rows.map { $0.s("metin") }
    }

    // MARK: Kural tabanlı hızlı çıkarım
    private static let kuralOnekleri = ["her zaman", "asla", "bundan sonra", "bundan böyle", "unutma", "sakın", "hep "]
    private static let duzeltmeOnekleri = ["hayır", "yanlış", "öyle değil", "olmadı", "saçmalama",
                                           "bu doğru değil", "yanlış bildin", "hata yaptın", "düzelt"]

    private static func ilkEslesme(_ kalip: String, _ metin: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: kalip, options: [.caseInsensitive]) else { return nil }
        let ns = metin as NSString
        guard let m = re.firstMatch(in: metin, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges > 1 else { return nil }
        let r = m.range(at: 1)
        if r.location == NSNotFound { return nil }
        return ns.substring(with: r)
    }

    static func duzeltmeMi(_ mesaj: String) -> Bool {
        let k = SBMetin.kucuk(mesaj.trimmingCharacters(in: .whitespacesAndNewlines))
        return duzeltmeOnekleri.contains { k.hasPrefix($0) }
    }

    static func kurallardanHafiza(_ mesaj: String) {
        if let ad = ilkEslesme("(?:benim adım|adım)\\s+([\\wçğıöşüÇĞİÖŞÜ]{2,20})", mesaj) {
            hafizaEkle("Kullanıcının adı \(ad).", tur: "kimlik", onem: 0.95)
        }
        let kisa = mesaj.trimmingCharacters(in: .whitespacesAndNewlines)
        let k = SBMetin.kucuk(kisa)
        if kisa.count < 250 && kuralOnekleri.contains(where: { k.hasPrefix($0) }) {
            hafizaEkle("Kullanıcı kuralı: " + kisa, tur: "kural", onem: 0.95)
        }
    }
}
