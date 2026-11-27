// Sources/Saber/SBBilgi.swift
import Foundation
import CryptoKit

enum SBBilgi {
    private static var v: SBVeri { SBVeri.shared }
    private static let kilit = NSLock()
    private static var ilgiOnbellek: [String: Double] = [:]
    private static var ilgiZaman: Double = 0

    static func simdi() -> Double { Date().timeIntervalSince1970 }

    static func gunBasi() -> Double {
        Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
    }

    static func sha1(_ s: String) -> String {
        Insecure.SHA1.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func hostBul(_ url: String) -> String {
        URL(string: url)?.host?.lowercased() ?? ""
    }

    // MARK: İlgi alanları
    static func ilgiSozlugu() -> [String: Double] {
        kilit.lock()
        defer { kilit.unlock() }
        if simdi() - ilgiZaman > 60 {
            var d: [String: Double] = [:]
            for r in v.sor("SELECT kelime, agirlik FROM anahtar") {
                d[r.s("kelime")] = r.f("agirlik")
            }
            ilgiOnbellek = d
            ilgiZaman = simdi()
        }
        return ilgiOnbellek
    }

    static func ilgiSkoru(_ metin: String) -> Double {
        let d = ilgiSozlugu()
        if d.isEmpty { return 0.3 }
        var toplam = 0.0
        for k in Set(SBMetin.kelimeler(metin, minUzun: 4)) {
            toplam += (d[String(k.prefix(8))] ?? 0) + (d[k] ?? 0)
        }
        return min(1.0, toplam / 6.0)
    }

    static func ilgiArtir(_ kelimeler: [String], miktar: Double = 1.0) {
        for k0 in kelimeler {
            let k = String(k0.prefix(8))
            v.calistir("INSERT INTO anahtar(kelime,agirlik) VALUES(?,?) ON CONFLICT(kelime) DO UPDATE SET agirlik=MIN(20, agirlik+?)",
                       [k, miktar, miktar])
        }
        kilit.lock()
        ilgiZaman = 0
        kilit.unlock()
    }

    static func ilgiOnbellekSifirla() {
        kilit.lock()
        ilgiZaman = 0
        kilit.unlock()
    }

    // MARK: Kaynak puanı
    static func hostPuani(_ host: String) -> Double {
        v.bir("SELECT puan FROM kaynak_puani WHERE host=?", [host])?.f("puan") ?? 0.5
    }

    static func hostPuaniGuncelle(_ host: String, _ delta: Double) {
        v.calistir("INSERT OR IGNORE INTO kaynak_puani(host) VALUES(?)", [host])
        v.calistir("UPDATE kaynak_puani SET puan=MIN(1,MAX(0,puan+?)), sayi=sayi+1 WHERE host=?", [delta, host])
    }

    // MARK: Kuyruk ve merak
    @discardableResult
    static func kuyrugaEkle(_ url: String, derinlik: Int = 0, oncelik: Double = 0.5, kaynak: String = "link") -> Bool {
        let r = v.calistir("INSERT OR IGNORE INTO kuyruk(url,host,derinlik,oncelik,kaynak,eklenme) VALUES(?,?,?,?,?,?)",
                           [url, hostBul(url), derinlik, oncelik, kaynak, simdi()])
        return r.tamam && r.degisen > 0
    }

    @discardableResult
    static func merakEkle(_ konu0: String, oncelik: Double = 0.5, kaynak: String = "sohbet") -> Bool {
        let konu = String(konu0.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(120))
        if konu.count < 4 { return false }
        let r = v.calistir("INSERT OR IGNORE INTO merak(konu,oncelik,kaynak,zaman) VALUES(?,?,?,?)",
                           [SBMetin.kucuk(konu), oncelik, kaynak, simdi()])
        return r.tamam && r.degisen > 0
    }

    // MARK: Sayfa kaydı ve arama
    static func sayfaKaydet(url: String, host: String, baslik: String, metin: String, dil: String) -> Bool {
        let h = sha1(metin)
        if v.bir("SELECT 1 AS x FROM sayfa WHERE hash=? AND url<>?", [h, url]) != nil { return false }
        if let satir = v.bir("SELECT id, hash FROM sayfa WHERE url=?", [url]) {
            let sid = Int64(satir.i("id"))
            if satir.s("hash") == h {
                v.calistir("UPDATE sayfa SET zaman=? WHERE id=?", [simdi(), sid])
                return false
            }
            v.calistir("UPDATE sayfa SET baslik=?, metin=?, hash=?, zaman=?, dil=?, ozetlendi=0 WHERE id=?",
                       [baslik, metin, h, simdi(), dil, sid])
            v.calistir("DELETE FROM ara WHERE rowid=?", [sid])
            v.calistir("INSERT INTO ara(rowid,url,baslik,metin) VALUES(?,?,?,?)", [sid, url, baslik, metin])
            return true
        }
        let r = v.calistir("INSERT INTO sayfa(url,host,baslik,metin,hash,zaman,dil) VALUES(?,?,?,?,?,?,?)",
                           [url, host, baslik, metin, h, simdi(), dil])
        if !r.tamam { return false }
        v.calistir("INSERT INTO ara(rowid,url,baslik,metin) VALUES(?,?,?,?)", [r.sonId, url, baslik, metin])
        return true
    }

    static func sayfaBul(_ soru: String, n: Int = 3) -> [SBSatir] {
        let q = SBMetin.ftsSorgu(SBAnlam.genislet(soru))
        if q.isEmpty { return [] }
        return v.sor("SELECT url, baslik, metin FROM ara WHERE ara MATCH ? ORDER BY bm25(ara,0,4,1) LIMIT ?", [q, n])
    }

    // MARK: Olgular
    static func olguBul(_ soru: String, n: Int = 5) -> [SBSatir] {
        let q = SBMetin.ftsSorgu(SBAnlam.genislet(soru))
        if q.isEmpty { return [] }
        return v.sor("SELECT olgu.metin AS metin, olgu.url AS url FROM olgu_ara JOIN olgu ON olgu.id = olgu_ara.rowid WHERE olgu_ara MATCH ? ORDER BY bm25(olgu_ara) LIMIT ?",
                     [q, n])
    }

    @discardableResult
    static func olguEkle(url: String, metin metin0: String, onem: Double = 0.6) -> Bool {
        let metin = metin0.trimmingCharacters(in: .whitespacesAndNewlines)
        if metin.isEmpty { return false }
        for r in v.sor("SELECT metin FROM olgu ORDER BY id DESC LIMIT 200") {
            if SBMetin.benzerlik(metin, r.s("metin")) > 0.8 { return false }
        }
        let r = v.calistir("INSERT INTO olgu(url,metin,onem,zaman) VALUES(?,?,?,?)", [url, metin, onem, simdi()])
        if !r.tamam { return false }
        v.calistir("INSERT INTO olgu_ara(rowid,metin) VALUES(?,?)", [r.sonId, metin])
        return true
    }
}
