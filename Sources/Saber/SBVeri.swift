// Sources/Saber/SBVeri.swift
import Foundation
import SQLite3

enum SBDeger {
    case null
    case tam(Int64)
    case ondalik(Double)
    case metin(String)

    var s: String {
        switch self {
        case .metin(let v): return v
        case .tam(let v): return String(v)
        case .ondalik(let v): return String(v)
        case .null: return ""
        }
    }
    var i: Int {
        switch self {
        case .tam(let v): return Int(v)
        case .ondalik(let v): return Int(v)
        case .metin(let v): return Int(v) ?? 0
        case .null: return 0
        }
    }
    var f: Double {
        switch self {
        case .ondalik(let v): return v
        case .tam(let v): return Double(v)
        case .metin(let v): return Double(v) ?? 0
        case .null: return 0
        }
    }
}

struct SBSatir {
    let alan: [String: SBDeger]
    let sira: [SBDeger]
    func s(_ k: String) -> String { alan[k]?.s ?? "" }
    func i(_ k: String) -> Int { alan[k]?.i ?? 0 }
    func f(_ k: String) -> Double { alan[k]?.f ?? 0 }
}

struct SBSonuc {
    let tamam: Bool
    let degisen: Int
    let sonId: Int64
}

final class SBVeri {
    static let shared = SBVeri()

    private var db: OpaquePointer?
    private let kilit = NSLock()
    private(set) var sonHata = ""
    private static let gecici = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private static let sema = """
    CREATE TABLE IF NOT EXISTS kuyruk(url TEXT PRIMARY KEY, host TEXT, derinlik INT, oncelik REAL,
        durum TEXT DEFAULT 'yeni', kaynak TEXT, eklenme REAL, deneme INT DEFAULT 0);
    CREATE INDEX IF NOT EXISTS kuyruk_idx ON kuyruk(durum, oncelik DESC);
    CREATE TABLE IF NOT EXISTS sayfa(id INTEGER PRIMARY KEY, url TEXT UNIQUE, host TEXT, baslik TEXT,
        metin TEXT, hash TEXT, zaman REAL, dil TEXT, ozetlendi INT DEFAULT 0);
    CREATE VIRTUAL TABLE IF NOT EXISTS ara USING fts5(url UNINDEXED, baslik, metin);
    CREATE TABLE IF NOT EXISTS olgu(id INTEGER PRIMARY KEY, url TEXT, metin TEXT UNIQUE, onem REAL, zaman REAL);
    CREATE VIRTUAL TABLE IF NOT EXISTS olgu_ara USING fts5(metin);
    CREATE TABLE IF NOT EXISTS merak(konu TEXT PRIMARY KEY, durum TEXT DEFAULT 'yeni', oncelik REAL, kaynak TEXT, zaman REAL);
    CREATE TABLE IF NOT EXISTS hafiza(id INTEGER PRIMARY KEY, metin TEXT UNIQUE, tur TEXT, onem REAL, zaman REAL);
    CREATE VIRTUAL TABLE IF NOT EXISTS haf_ara USING fts5(metin);
    CREATE TABLE IF NOT EXISTS ders(id INTEGER PRIMARY KEY, metin TEXT UNIQUE, zaman REAL, kullanim INT DEFAULT 0);
    CREATE TABLE IF NOT EXISTS konusma(id INTEGER PRIMARY KEY, rol TEXT, icerik TEXT, zaman REAL);
    CREATE TABLE IF NOT EXISTS gunluk(id INTEGER PRIMARY KEY, zaman REAL, tur TEXT, mesaj TEXT);
    CREATE TABLE IF NOT EXISTS kaynak_puani(host TEXT PRIMARY KEY, puan REAL DEFAULT 0.5, sayi INT DEFAULT 0);
    CREATE TABLE IF NOT EXISTS feed(url TEXT PRIMARY KEY, son_kontrol REAL DEFAULT 0, hata INT DEFAULT 0);
    CREATE TABLE IF NOT EXISTS anahtar(kelime TEXT PRIMARY KEY, agirlik REAL);
    CREATE TABLE IF NOT EXISTS meta(k TEXT PRIMARY KEY, v TEXT);
    """

    private init() {
        let fm = FileManager.default
        let dizin = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                 appropriateFor: nil, create: true)) ?? fm.temporaryDirectory
        let yol = dizin.appendingPathComponent("saber.db").path
        let bayrak = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(yol, &db, bayrak, nil) != SQLITE_OK {
            sonHata = "veritabanı açılamadı"
            return
        }
        ham("PRAGMA journal_mode=WAL")
        ham("PRAGMA synchronous=NORMAL")
        ham("PRAGMA busy_timeout=5000")
        ham(SBVeri.sema)
    }

    private func ham(_ sql: String) {
        var hata: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &hata) != SQLITE_OK {
            sonHata = hata.map { String(cString: $0) } ?? "bilinmeyen hata"
        }
        sqlite3_free(hata)
    }

    private func hazirla(_ sql: String, _ args: [Any?]) -> OpaquePointer? {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else {
            sonHata = String(cString: sqlite3_errmsg(db))
            sqlite3_finalize(st)
            return nil
        }
        for (idx, a) in args.enumerated() {
            let n = Int32(idx + 1)
            switch a {
            case nil: sqlite3_bind_null(st, n)
            case let v as Bool: sqlite3_bind_int64(st, n, v ? 1 : 0)
            case let v as Int: sqlite3_bind_int64(st, n, Int64(v))
            case let v as Int64: sqlite3_bind_int64(st, n, v)
            case let v as Double: sqlite3_bind_double(st, n, v)
            case let v as String: sqlite3_bind_text(st, n, v, -1, SBVeri.gecici)
            default: sqlite3_bind_null(st, n)
            }
        }
        return st
    }

    @discardableResult
    func calistir(_ sql: String, _ args: [Any?] = []) -> SBSonuc {
        kilit.lock()
        defer { kilit.unlock() }
        for deneme in 0..<6 {
            guard let st = hazirla(sql, args) else { return SBSonuc(tamam: false, degisen: 0, sonId: 0) }
            let rc = sqlite3_step(st)
            sqlite3_finalize(st)
            if rc == SQLITE_DONE || rc == SQLITE_ROW {
                return SBSonuc(tamam: true, degisen: Int(sqlite3_changes(db)), sonId: sqlite3_last_insert_rowid(db))
            }
            if (rc == SQLITE_BUSY || rc == SQLITE_LOCKED) && deneme < 5 {
                Thread.sleep(forTimeInterval: 0.2 * Double(deneme + 1))
                continue
            }
            sonHata = String(cString: sqlite3_errmsg(db))
            return SBSonuc(tamam: false, degisen: 0, sonId: 0)
        }
        return SBSonuc(tamam: false, degisen: 0, sonId: 0)
    }

    func sor(_ sql: String, _ args: [Any?] = []) -> [SBSatir] {
        kilit.lock()
        defer { kilit.unlock() }
        guard let st = hazirla(sql, args) else { return [] }
        defer { sqlite3_finalize(st) }
        var cikti: [SBSatir] = []
        let n = sqlite3_column_count(st)
        while sqlite3_step(st) == SQLITE_ROW {
            var alan: [String: SBDeger] = [:]
            var sira: [SBDeger] = []
            for c in 0..<n {
                let ad = String(cString: sqlite3_column_name(st, c))
                var d: SBDeger = .null
                switch sqlite3_column_type(st, c) {
                case SQLITE_INTEGER: d = .tam(sqlite3_column_int64(st, c))
                case SQLITE_FLOAT: d = .ondalik(sqlite3_column_double(st, c))
                case SQLITE_TEXT:
                    if let p = sqlite3_column_text(st, c) { d = .metin(String(cString: p)) }
                default: d = .null
                }
                alan[ad] = d
                sira.append(d)
            }
            cikti.append(SBSatir(alan: alan, sira: sira))
        }
        return cikti
    }

    func bir(_ sql: String, _ args: [Any?] = []) -> SBSatir? {
        sor(sql, args).first
    }

    /// İlk satırın ilk sütununu sayı olarak döndürür (COUNT vb.).
    func sayi(_ sql: String, _ args: [Any?] = []) -> Int {
        sor(sql, args).first?.sira.first?.i ?? 0
    }

    func metaOku(_ k: String) -> String? {
        guard let r = bir("SELECT v FROM meta WHERE k=?", [k]) else { return nil }
        return r.s("v")
    }

    func metaYaz(_ k: String, _ v: String) {
        calistir("INSERT OR REPLACE INTO meta(k,v) VALUES(?,?)", [k, v])
    }

    func gunluk(_ tur: String, _ mesaj: String) {
        calistir("INSERT INTO gunluk(zaman,tur,mesaj) VALUES(?,?,?)",
                 [Date().timeIntervalSince1970, tur, String(mesaj.prefix(500))])
    }
}
