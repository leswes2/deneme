import SwiftUI
import MapKit
import UIKit

// MARK: - Veri modeli

struct PKRow: Codable, Identifiable, Hashable {
    let kod: String
    let mahalle: String
    let il: String
    let ilce: String
    let lat: Double
    let lon: Double
    var id: String { "\(kod)|\(mahalle)|\(ilce)|\(lat)|\(lon)" }
}

struct PKCount: Identifiable {
    let name: String
    let n: Int
    var id: String { name }
}

struct PKPin: Identifiable {
    let id = UUID()
    let name: String
    let coord: CLLocationCoordinate2D
}

struct PKGroup: Identifiable, Hashable {
    let name: String
    let parent: String
    let codes: Int
    let rows: Int
    var id: String { parent + "|" + name }
}

struct PKNear: Identifiable {
    let row: PKRow
    let km: Double
    var id: String { row.id }
}

struct PKAgg {
    var il = ""
    var ilce = ""
    var codes = Set<String>()
    var rows = 0
}

// Arama için önceden hazırlanmış (katlanmış) alanlar
struct PKIx {
    let m: String
    let mt: [String]
    let i: String
    let it: [String]
    let l: String
    let lt: [String]
}

// Bir sorgu kelimesinin aranacak biçimi (tam ya da benzer yazım)
struct PKForm {
    let t: String
    let pen: Int
    let fz: Bool
}

enum PKSearchMode: String {
    case bos = "boş sorgu"
    case kod = "kod öneki"
    case tam = "tam eşleşme"
    case benzer = "benzer yazım"
    case kismi = "kısmi eşleşme"
    case yok = "sonuç yok"
}

struct PKSearchInfo {
    var mode: PKSearchMode = .bos
    var note = ""
    var query = ""
}

struct PKSearchResult {
    let rows: [PKRow]
    let info: PKSearchInfo
}

struct PKBuild {
    var rows: [PKRow] = []
    var ix: [PKIx] = []
    var vocab: [Int: [String]] = [:]
    var index: [String: [PKRow]] = [:]
    var byIlce: [String: [PKRow]] = [:]
    var ilGroups: [PKGroup] = []
    var ilceGroups: [String: [PKGroup]] = [:]
    var ilceMap: [String: PKGroup] = [:]
    var skipped = 0
    var badCode = 0
    var badPos = 0
    var badName = 0
    var dupes = 0
    var error: String? = nil
}

// MARK: - Metin yardımcıları

func pkFold(_ s: String) -> String {
    var out = ""
    out.reserveCapacity(s.count)
    for ch in s {
        if let a = ch.asciiValue {
            if a >= 65 && a <= 90 {
                out.append(Character(UnicodeScalar(a + 32)))
            } else {
                out.append(ch)
            }
            continue
        }
        switch ch {
        case "ı", "İ": out.append("i")
        case "ş", "Ş": out.append("s")
        case "ğ", "Ğ": out.append("g")
        case "ü", "Ü", "û", "Û": out.append("u")
        case "ö", "Ö": out.append("o")
        case "ç", "Ç": out.append("c")
        case "â", "Â": out.append("a")
        case "î", "Î": out.append("i")
        default:
            out.append(contentsOf: String(ch).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil))
        }
    }
    return out
}

func pkClean(_ s: String) -> String {
    s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

func pkTokens(_ folded: String) -> [String] {
    folded.split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map(String.init)
}

let pkNoise: Set<String> = [
    "mah", "mh", "mahallesi", "mahalle", "koyu", "koy", "mevkii", "mevki",
    "belde", "beldesi", "kasabasi", "posta", "kodu", "kod", "pk", "adres",
    "ilcesi", "ili"
]

// Sorguyu kelimelere ayırır: katlar, "Mah./Mahallesi/Köyü" gibi ekleri atar.
func pkQueryWords(_ q: String) -> [String] {
    var out: [String] = []
    for t in pkTokens(pkFold(q)) {
        var w = t
        for suf in ["mahallesi", "mahalle"] where w.count > suf.count + 2 && w.hasSuffix(suf) {
            w = String(w.dropLast(suf.count))
            break
        }
        if !out.contains(w) { out.append(w) }
    }
    let core = out.filter { !pkNoise.contains($0) }
    return core.isEmpty ? out : core
}

// Damerau (bitişik harf yer değişimi dahil) düzenleme mesafesi, sınır aşılınca erken çıkar.
func pkDist(_ a: [UInt8], _ b: [UInt8], limit: Int) -> Int {
    let n = a.count
    let m = b.count
    if abs(n - m) > limit { return limit + 1 }
    if n == 0 { return m }
    if m == 0 { return n }
    var prev2 = [Int](repeating: 0, count: m + 1)
    var prev = Array(0...m)
    var cur = [Int](repeating: 0, count: m + 1)
    for i in 1...n {
        cur[0] = i
        var rowMin = cur[0]
        for j in 1...m {
            let cost = a[i - 1] == b[j - 1] ? 0 : 1
            var v = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
            if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                v = min(v, prev2[j - 2] + 1)
            }
            cur[j] = v
            if v < rowMin { rowMin = v }
        }
        if rowMin > limit { return limit + 1 }
        let t = prev2
        prev2 = prev
        prev = cur
        cur = t
    }
    return prev[m]
}

// MARK: - Mesafe

func pkKm(_ la1: Double, _ lo1: Double, _ la2: Double, _ lo2: Double) -> Double {
    let p1 = la1 * .pi / 180
    let p2 = la2 * .pi / 180
    let dp = (la2 - la1) * .pi / 180
    let dl = (lo2 - lo1) * .pi / 180
    let a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
    return 2 * 6371.0 * asin(min(1, sqrt(a)))
}

func pkKmText(_ km: Double) -> String {
    km < 1 ? String(format: "%.0f m", km * 1000) : String(format: "%.1f km", km)
}

// MARK: - Sorgu çözümleme

private func pkNum(_ s: String) -> Double? {
    let t = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
    if t.isEmpty { return nil }
    if !t.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == "-") }) { return nil }
    guard let v = Double(t), v.isFinite else { return nil }
    return v
}

// Türkiye sınırları içindeki "enlem boylam" çiftini çözer. Ondalık nokta ve virgül, ; ayırıcı kabul edilir.
func pkParseCoord(_ s: String) -> (Double, Double)? {
    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
    if t.isEmpty { return nil }
    var pair: (Double, Double)? = nil
    if t.contains(";") {
        let h = t.split(separator: ";").map(String.init)
        if h.count == 2, let a = pkNum(h[0]), let b = pkNum(h[1]) { pair = (a, b) }
    } else {
        let cut = CharacterSet(charactersIn: ",")
        let sp = t.components(separatedBy: .whitespaces).filter { !$0.isEmpty && $0 != "," }
        if sp.count == 2 {
            if let a = pkNum(sp[0].trimmingCharacters(in: cut)), let b = pkNum(sp[1].trimmingCharacters(in: cut)) {
                pair = (a, b)
            }
        } else if sp.count == 1 {
            let p = sp[0].split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            if p.count == 2 {
                if let a = pkNum(p[0]), let b = pkNum(p[1]) { pair = (a, b) }
            } else if p.count == 4 {
                if let a = pkNum(p[0] + "." + p[1]), let b = pkNum(p[2] + "." + p[3]) { pair = (a, b) }
            }
        }
    }
    guard let c = pair else { return nil }
    func inLat(_ x: Double) -> Bool { x >= 34 && x <= 43.5 }
    func inLon(_ x: Double) -> Bool { x >= 25 && x <= 46 }
    if inLat(c.0) && inLon(c.1) { return c }
    if inLat(c.1) && inLon(c.0) && !inLat(c.0) { return (c.1, c.0) }
    return nil
}

// Sorgudaki tam 5 haneli posta kodlarını çıkarır. Koordinat girildiyse boş döner.
func pkParse(_ s: String) -> [String] {
    if pkParseCoord(s) != nil { return [] }
    let seps = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;/|-_()[]:+–—"))
    let trim = CharacterSet(charactersIn: ".'\"“”‘’")
    var out: [String] = []
    for raw in s.components(separatedBy: seps) {
        let p = raw.trimmingCharacters(in: trim)
        if p.count == 5, p.allSatisfy({ $0.isASCII && $0.isNumber }), !out.contains(p) {
            out.append(p)
        }
    }
    return out
}

func pkCSV(_ s: String) -> String {
    "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
}

func pkRegion(_ rows: [PKRow]) -> MKCoordinateRegion {
    guard !rows.isEmpty else {
        return MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 39.0, longitude: 35.0),
                                  span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 10))
    }
    let lats = rows.map { $0.lat }
    let lons = rows.map { $0.lon }
    let center = CLLocationCoordinate2D(latitude: (lats.min()! + lats.max()!) / 2,
                                        longitude: (lons.min()! + lons.max()!) / 2)
    let dLat = max(0.01, (lats.max()! - lats.min()!) * 1.4)
    let dLon = max(0.01, (lons.max()! - lons.min()!) * 1.4)
    return MKCoordinateRegion(center: center, span: MKCoordinateSpan(latitudeDelta: dLat, longitudeDelta: dLon))
}

// MARK: - Dışa aktarma (CSV + JSON + GeoJSON)

func pkExport(_ list: [PKRow]) -> [URL] {
    if list.isEmpty { return [] }
    let dir = FileManager.default.temporaryDirectory
    var csv = "\u{FEFF}kod,mahalle,ilce,il,lat,lon\n"
    var arr: [[String: Any]] = []
    var feats: [[String: Any]] = []
    for r in list {
        let cols = [pkCSV(r.kod), pkCSV(r.mahalle), pkCSV(r.ilce), pkCSV(r.il), "\(r.lat)", "\(r.lon)"]
        csv += cols.joined(separator: ",") + "\n"
        arr.append(["kod": r.kod, "mahalle": r.mahalle, "ilce": r.ilce,
                    "il": r.il, "lat": r.lat, "lon": r.lon])
        let geom: [String: Any] = ["type": "Point", "coordinates": [r.lon, r.lat]]
        let props: [String: Any] = ["kod": r.kod, "mahalle": r.mahalle, "ilce": r.ilce, "il": r.il]
        feats.append(["type": "Feature", "geometry": geom, "properties": props])
    }
    var urls: [URL] = []
    let c = dir.appendingPathComponent("posta_kodu.csv")
    if (try? csv.write(to: c, atomically: true, encoding: .utf8)) != nil { urls.append(c) }
    let j = dir.appendingPathComponent("posta_kodu.json")
    if let d = try? JSONSerialization.data(withJSONObject: arr, options: [.prettyPrinted]),
       (try? d.write(to: j)) != nil { urls.append(j) }
    let g = dir.appendingPathComponent("posta_kodu.geojson")
    let gj: [String: Any] = ["type": "FeatureCollection", "features": feats]
    if let d = try? JSONSerialization.data(withJSONObject: gj, options: []),
       (try? d.write(to: g)) != nil { urls.append(g) }
    return urls
}

// MARK: - Favoriler ve geçmiş

final class PKFavs: ObservableObject {
    @Published var items: [PKRow] = []
    @Published var history: [String] = []
    private let favKey = "pk_fav_v1"
    private let hisKey = "pk_hist_v1"

    init() {
        if let d = UserDefaults.standard.data(forKey: favKey),
           let v = try? JSONDecoder().decode([PKRow].self, from: d) {
            items = v
        }
        history = UserDefaults.standard.stringArray(forKey: hisKey) ?? []
    }

    func has(_ r: PKRow) -> Bool {
        items.contains { $0.id == r.id }
    }

    func toggle(_ r: PKRow) {
        if let i = items.firstIndex(where: { $0.id == r.id }) {
            items.remove(at: i)
        } else {
            items.insert(r, at: 0)
        }
        if let d = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(d, forKey: favKey)
        }
    }

    func remember(_ q: String) {
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return }
        history.removeAll { $0 == t }
        history.insert(t, at: 0)
        if history.count > 15 { history = Array(history.prefix(15)) }
        UserDefaults.standard.set(history, forKey: hisKey)
    }

    func clearHistory() {
        history = []
        UserDefaults.standard.removeObject(forKey: hisKey)
    }
}

// MARK: - Çevrimdışı veri (GeoNames, derleme sırasında gömülür)

final class PKStore: ObservableObject {
    @Published var loaded = false
    @Published var error: String? = nil
    @Published var total = 0
    @Published var skipped = 0
    @Published var skipDetail = ""
    @Published var codeCount = 0
    @Published var ilCount = 0
    @Published var ilceCount = 0
    @Published var searchInfo = PKSearchInfo()
    private var loading = false
    private var index: [String: [PKRow]] = [:]
    private var byIlce: [String: [PKRow]] = [:]
    private var all: [PKRow] = []
    private var ix: [PKIx] = []
    private var vocab: [Int: [String]] = [:]
    private var codeList: [String] = []
    private var codeNums: [Int] = []
    private var ilceGroups: [String: [PKGroup]] = [:]
    private var ilceMap: [String: PKGroup] = [:]
    private(set) var ilGroups: [PKGroup] = []
    private let cacheLock = NSLock()
    private var cache: [String: PKSearchResult] = [:]
    private var cacheOrder: [String] = []

    func load() {
        if loaded || loading { return }
        loading = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let b = PKStore.build()
            DispatchQueue.main.async { self?.apply(b) }
        }
    }

    private func apply(_ b: PKBuild) {
        loading = false
        if let e = b.error {
            error = e
            return
        }
        index = b.index
        byIlce = b.byIlce
        all = b.rows
        ix = b.ix
        vocab = b.vocab
        ilGroups = b.ilGroups
        ilceGroups = b.ilceGroups
        ilceMap = b.ilceMap
        codeList = b.index.keys.sorted()
        codeNums = codeList.map { Int($0) ?? -1 }
        cacheClear()
        total = b.rows.count
        skipped = b.skipped
        var parts: [String] = []
        if b.badCode > 0 { parts.append("\(b.badCode) hatalı kod") }
        if b.badPos > 0 { parts.append("\(b.badPos) konum dışı") }
        if b.badName > 0 { parts.append("\(b.badName) adsız") }
        if b.dupes > 0 { parts.append("\(b.dupes) yinelenen") }
        skipDetail = parts.joined(separator: ", ")
        codeCount = b.index.count
        ilCount = b.ilGroups.count
        ilceCount = b.ilceMap.count
        loaded = true
    }

    private static func normalize(_ r: PKRow) -> PKRow {
        var kod = r.kod.trimmingCharacters(in: .whitespacesAndNewlines)
        if kod.count == 4, kod.allSatisfy({ $0.isASCII && $0.isNumber }) { kod = "0" + kod }
        let m = pkClean(r.mahalle)
        let i = pkClean(r.ilce)
        let l = pkClean(r.il)
        if kod == r.kod && m == r.mahalle && i == r.ilce && l == r.il { return r }
        return PKRow(kod: kod, mahalle: m, il: l, ilce: i, lat: r.lat, lon: r.lon)
    }

    private static func build() -> PKBuild {
        var b = PKBuild()
        guard let url = Bundle.main.url(forResource: "tr_postal", withExtension: "json") else {
            b.error = "Posta kodu verisi uygulamada yok (tr_postal.json). Workflow'daki GeoNames adımını kontrol et."
            return b
        }
        guard let data = try? Data(contentsOf: url) else {
            b.error = "tr_postal.json okunamadı."
            return b
        }
        let rows: [PKRow]
        do {
            rows = try JSONDecoder().decode([PKRow].self, from: data)
        } catch {
            b.error = "tr_postal.json çözümlenemedi: \(error.localizedDescription)"
            return b
        }
        if rows.isEmpty {
            b.error = "Posta kodu verisi boş (tr_postal.json). GeoNames adımını kontrol et."
            return b
        }

        var seen = Set<String>()
        var pairs: [(String, PKRow)] = []
        pairs.reserveCapacity(rows.count)
        for raw in rows {
            let r = normalize(raw)
            let okKod = r.kod.count == 5 && r.kod.allSatisfy { $0.isASCII && $0.isNumber }
            let okPos = r.lat >= 34 && r.lat <= 43.5 && r.lon >= 25 && r.lon <= 46
            if !okKod {
                b.badCode += 1
                b.skipped += 1
                continue
            }
            if !okPos {
                b.badPos += 1
                b.skipped += 1
                continue
            }
            if r.mahalle.isEmpty {
                b.badName += 1
                b.skipped += 1
                continue
            }
            if !seen.insert(r.id).inserted {
                b.dupes += 1
                b.skipped += 1
                continue
            }
            pairs.append((pkFold(r.mahalle), r))
        }
        if pairs.isEmpty {
            b.error = "Posta kodu verisinde geçerli kayıt yok."
            return b
        }
        pairs.sort { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1.kod < $1.1.kod }

        var ilAgg: [String: PKAgg] = [:]
        var ilceAgg: [String: PKAgg] = [:]
        var words = Set<String>()
        var rowsOut: [PKRow] = []
        var ixOut: [PKIx] = []
        rowsOut.reserveCapacity(pairs.count)
        ixOut.reserveCapacity(pairs.count)
        for (fm, r) in pairs {
            let fi = pkFold(r.ilce)
            let fl = pkFold(r.il)
            let x = PKIx(m: fm, mt: pkTokens(fm), i: fi, it: pkTokens(fi), l: fl, lt: pkTokens(fl))
            for t in x.mt + x.it + x.lt where t.count >= 3 { words.insert(t) }
            rowsOut.append(r)
            ixOut.append(x)
            b.index[r.kod, default: []].append(r)
            let k = r.il + "|" + r.ilce
            b.byIlce[k, default: []].append(r)
            var a = ilAgg[r.il] ?? PKAgg(il: r.il, ilce: "")
            a.codes.insert(r.kod)
            a.rows += 1
            ilAgg[r.il] = a
            var c = ilceAgg[k] ?? PKAgg(il: r.il, ilce: r.ilce)
            c.codes.insert(r.kod)
            c.rows += 1
            ilceAgg[k] = c
        }
        for w in words {
            b.vocab[w.utf8.count, default: []].append(w)
        }
        for k in Array(b.vocab.keys) {
            b.vocab[k]?.sort()
        }
        for (_, a) in ilAgg {
            b.ilGroups.append(PKGroup(name: a.il, parent: "", codes: a.codes.count, rows: a.rows))
        }
        b.ilGroups.sort { pkFold($0.name) < pkFold($1.name) }
        for (k, a) in ilceAgg {
            let g = PKGroup(name: a.ilce, parent: a.il, codes: a.codes.count, rows: a.rows)
            b.ilceMap[k] = g
            b.ilceGroups[a.il, default: []].append(g)
        }
        for il in Array(b.ilceGroups.keys) {
            b.ilceGroups[il]?.sort { pkFold($0.name) < pkFold($1.name) }
        }
        b.rows = rowsOut
        b.ix = ixOut
        return b
    }

    // MARK: Önbellek (son aramalar)

    private func cacheGet(_ k: String) -> PKSearchResult? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return cache[k]
    }

    private func cachePut(_ k: String, _ v: PKSearchResult) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if cache[k] == nil { cacheOrder.append(k) }
        cache[k] = v
        while cacheOrder.count > 40 {
            let old = cacheOrder.removeFirst()
            cache.removeValue(forKey: old)
        }
    }

    private func cacheClear() {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        cache.removeAll()
        cacheOrder.removeAll()
    }

    // MARK: Sorgular

    func rows(for kod: String) -> [PKRow] {
        index[kod.trimmingCharacters(in: .whitespacesAndNewlines)] ?? []
    }

    func sameCode(_ r: PKRow) -> Int {
        index[r.kod]?.count ?? 0
    }

    func ilceList(_ il: String) -> [PKGroup] {
        ilceGroups[il] ?? []
    }

    func mahalleler(il: String, ilce: String) -> [PKRow] {
        byIlce[il + "|" + ilce] ?? []
    }

    func ilceInfo(_ r: PKRow) -> String {
        guard let g = ilceMap[r.il + "|" + r.ilce] else { return "veri yok" }
        return "\(g.codes) posta kodu, \(g.rows) kayıt"
    }

    // Kayıtta olmayan kod için sayısal olarak en yakın kayıtlı kodlar.
    func yakinKodlar(_ kod: String, count: Int = 4) -> [String] {
        guard let n = Int(kod), !codeNums.isEmpty, count > 0 else { return [] }
        var lo = 0
        var hi = codeNums.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if codeNums[mid] < n { lo = mid + 1 } else { hi = mid }
        }
        var cands: [Int] = []
        var a = lo - 1
        var b = lo
        while cands.count < count && (a >= 0 || b < codeNums.count) {
            let da = a >= 0 ? abs(codeNums[a] - n) : Int.max
            let db = b < codeNums.count ? abs(codeNums[b] - n) : Int.max
            if da <= db {
                cands.append(a)
                a -= 1
            } else {
                cands.append(b)
                b += 1
            }
        }
        return cands.map { codeList[$0] }
    }

    // Kod bulunamazsa sebebi: ilk iki hane hangi ilde kayıtlı, en yakın kodlar hangileri.
    func kodAciklama(_ kod: String) -> String {
        let k = kod.trimmingCharacters(in: .whitespacesAndNewlines)
        guard k.count == 5, k.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return "veri yok (geçersiz kod: 5 haneli sayı olmalı)"
        }
        if let r = index[k], !r.isEmpty { return "\(k): \(r.count) kayıt" }
        let pre = String(k.prefix(2))
        var count: [String: Int] = [:]
        for c in codeList where c.hasPrefix(pre) {
            if let r = index[c]?.first { count[r.il, default: 0] += 1 }
        }
        var s = "veri yok (\(k) GeoNames kaydında yok"
        if let top = count.sorted(by: { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }).first {
            s += "; \(pre) ile başlayan kodlar çoğunlukla \(top.key) için kayıtlı"
        } else {
            s += "; \(pre) ile başlayan hiç kod kayıtlı değil"
        }
        let near = yakinKodlar(k)
        if !near.isEmpty { s += "; en yakın kayıtlı kodlar: " + near.joined(separator: ", ") }
        return s + ")"
    }

    func search(_ q: String, limit: Int = 300) async -> [PKRow] {
        let r = await searchFull(q, limit: limit)
        return r.rows
    }

    func searchFull(_ q: String, limit: Int = 300) async -> PKSearchResult {
        let key = pkFold(pkClean(q)) + "|\(limit)"
        if let c = cacheGet(key) {
            await MainActor.run { self.searchInfo = c.info }
            return c
        }
        let rows = all
        let ixs = ix
        let voc = vocab
        let codes = codeList
        let idx = index
        let res = await Task.detached(priority: .userInitiated) {
            PKStore.engine(q, limit: limit, rows: rows, ix: ixs, vocab: voc, codes: codes, index: idx)
        }.value
        if !rows.isEmpty { cachePut(key, res) }
        await MainActor.run { self.searchInfo = res.info }
        return res
    }

    func nearest(lat: Double, lon: Double, count: Int = 15) async -> [PKNear] {
        let rows = all
        if count <= 0 || rows.isEmpty { return [] }
        return await Task.detached(priority: .userInitiated) {
            var best: [PKNear] = []
            best.reserveCapacity(count + 1)
            var worst = Double.infinity
            for r in rows {
                let dLatKm = abs(r.lat - lat) * 111.0
                if best.count >= count && dLatKm > worst { continue }
                let km = pkKm(lat, lon, r.lat, r.lon)
                if best.count >= count && km >= worst { continue }
                var pos = best.count
                while pos > 0 && best[pos - 1].km > km { pos -= 1 }
                best.insert(PKNear(row: r, km: km), at: pos)
                if best.count > count { best.removeLast() }
                if best.count >= count { worst = best[best.count - 1].km }
            }
            return best
        }.value
    }

    func nearby(of r: PKRow, count: Int = 12) async -> [PKNear] {
        let l = await nearest(lat: r.lat, lon: r.lon, count: count + 1)
        return Array(l.filter { $0.row.id != r.id }.prefix(count))
    }

    // MARK: Arama motoru

    private static func lowerBound(_ a: [String], _ x: String) -> Int {
        var lo = 0
        var hi = a.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if a[mid] < x { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    private static func fieldScore(_ w: String, _ whole: String, _ toks: [String],
                                   _ eq: Int, _ pre: Int, _ sub: Int) -> Int {
        var best = 0
        for t in toks {
            if t == w { return eq }
            if pre > 0 && pre > best && t.hasPrefix(w) { best = pre }
        }
        if best == 0 && sub > 0 && whole.contains(w) { best = sub }
        return best
    }

    private static func wordScore(_ forms: [PKForm], _ x: PKIx) -> Int {
        var best = 0
        for f in forms {
            var s = 0
            if f.fz {
                s = max(fieldScore(f.t, x.m, x.mt, 60, 0, 0),
                        fieldScore(f.t, x.i, x.it, 42, 0, 0),
                        fieldScore(f.t, x.l, x.lt, 36, 0, 0))
            } else {
                s = max(fieldScore(f.t, x.m, x.mt, 100, 80, 50),
                        fieldScore(f.t, x.i, x.it, 70, 55, 30),
                        fieldScore(f.t, x.l, x.lt, 60, 45, 25))
            }
            if s > 0 && s - f.pen > best { best = s - f.pen }
        }
        return best
    }

    private static func bonus(_ x: PKIx, _ full: String) -> Int {
        var b = 0
        if x.m == full {
            b += 200
        } else if x.m.hasPrefix(full) {
            b += 80
        } else if x.m.contains(full) {
            b += 40
        }
        b -= min(x.m.count, 60) / 6
        return b
    }

    private static func collect(_ forms: [[PKForm]], need: Int, ix: [PKIx], full: String) -> [(Int, Int)] {
        var out: [(Int, Int)] = []
        for i in ix.indices {
            let x = ix[i]
            var total = 0
            var matched = 0
            var miss = 0
            for fs in forms {
                let s = wordScore(fs, x)
                if s > 0 {
                    total += s
                    matched += 1
                } else {
                    miss += 1
                    if forms.count - miss < need { break }
                }
            }
            if matched < need { continue }
            out.append((total + bonus(x, full), i))
        }
        return out
    }

    // Kelimenin sözlükteki yakın yazımları (yazım hatası toleransı).
    private static func alternatives(_ w: String, vocab: [Int: [String]]) -> [PKForm] {
        var out: [PKForm] = [PKForm(t: w, pen: 0, fz: false)]
        if w.contains(where: { $0.isNumber }) { return out }
        let a = Array(w.utf8)
        let n = a.count
        let k = n < 4 ? 0 : (n <= 6 ? 1 : 2)
        if k == 0 { return out }
        var found: [(Int, String)] = []
        for len in (n - k)...(n + k) {
            guard let list = vocab[len] else { continue }
            for v in list where v != w {
                let d = pkDist(a, Array(v.utf8), limit: k)
                if d >= 1 && d <= k { found.append((d, v)) }
            }
        }
        found.sort { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
        for f in found.prefix(10) {
            out.append(PKForm(t: f.1, pen: f.0 * 10, fz: true))
        }
        return out
    }

    static func engine(_ q: String, limit: Int, rows: [PKRow], ix: [PKIx],
                       vocab: [Int: [String]], codes: [String],
                       index: [String: [PKRow]]) -> PKSearchResult {
        var info = PKSearchInfo()
        info.query = q
        let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty {
            info.mode = .bos
            info.note = "sorgu boş"
            return PKSearchResult(rows: [], info: info)
        }
        if ix.isEmpty || rows.isEmpty {
            info.mode = .yok
            info.note = "veri yok (posta verisi yüklenmedi)"
            return PKSearchResult(rows: [], info: info)
        }

        // 1) Yalnız rakam: kod öneki (345 → 345xx, baştaki sıfır yazılmadıysa 0345x de aranır)
        if t.allSatisfy({ $0.isASCII && $0.isNumber }) {
            if t.count < 3 {
                info.mode = .yok
                info.note = "veri yok (kod öneki en az 3 hane olmalı)"
                return PKSearchResult(rows: [], info: info)
            }
            if t.count > 5 {
                info.mode = .yok
                info.note = "veri yok (posta kodu en fazla 5 hane)"
                return PKSearchResult(rows: [], info: info)
            }
            var prefixes = [t]
            if !t.hasPrefix("0") && t.count < 5 { prefixes.append("0" + t) }
            var found = Set<String>()
            for p in prefixes {
                var i = lowerBound(codes, p)
                while i < codes.count && codes[i].hasPrefix(p) {
                    found.insert(codes[i])
                    i += 1
                }
            }
            let sortedCodes = found.sorted()
            var out: [PKRow] = []
            for k in sortedCodes {
                if out.count >= limit { break }
                out.append(contentsOf: index[k] ?? [])
            }
            let cut = Array(out.prefix(limit))
            if cut.isEmpty {
                info.mode = .yok
                info.note = "veri yok (\(t) ile başlayan kayıtlı kod yok)"
            } else {
                info.mode = .kod
                info.note = "\(t) ile başlayan \(sortedCodes.count) kod"
                if out.count > limit { info.note += " · ilk \(limit) kayıt gösteriliyor" }
            }
            return PKSearchResult(rows: cut, info: info)
        }

        // 2) Ad araması
        let words = pkQueryWords(t)
        if words.isEmpty || words.joined().count < 3 {
            info.mode = .yok
            info.note = "veri yok (en az 3 harf gir)"
            return PKSearchResult(rows: [], info: info)
        }
        let full = words.joined(separator: " ")

        func finish(_ h: [(Int, Int)], _ mode: PKSearchMode, _ note: String) -> PKSearchResult {
            var hs = h
            hs.sort { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }
            let cut = Array(hs.prefix(limit))
            var inf = info
            inf.mode = mode
            inf.note = note + (hs.count > limit ? " · ilk \(limit) gösteriliyor" : "")
            return PKSearchResult(rows: cut.map { rows[$0.1] }, info: inf)
        }

        // 2a) tam eşleşme: her kelime mahalle, ilçe veya il alanında geçmeli
        let exact = words.map { [PKForm(t: $0, pen: 0, fz: false)] }
        var hits = collect(exact, need: words.count, ix: ix, full: full)
        if !hits.isEmpty { return finish(hits, .tam, "\(hits.count) kayıt") }

        // 2b) benzer yazım
        var fuzzy: [[PKForm]] = []
        var fixes: [String] = []
        for w in words {
            let f = alternatives(w, vocab: vocab)
            fuzzy.append(f)
            if f.count > 1, !(vocab[w.utf8.count] ?? []).contains(w), let top = f.dropFirst().first {
                fixes.append("\(w) → \(top.t)")
            }
        }
        hits = collect(fuzzy, need: words.count, ix: ix, full: full)
        if !hits.isEmpty {
            let head = fixes.isEmpty ? "benzer yazımla bulundu" : "benzer yazım: " + fixes.joined(separator: ", ")
            return finish(hits, .benzer, head + " · \(hits.count) kayıt")
        }

        // 2c) kısmi eşleşme: yalnız 3+ kelimede, bir kelime eksik olabilir
        if words.count >= 3 {
            hits = collect(fuzzy, need: words.count - 1, ix: ix, full: full)
            if !hits.isEmpty {
                return finish(hits, .kismi,
                              "tüm kelimeler eşleşmedi, \(words.count - 1)/\(words.count) kelime eşleşti · \(hits.count) kayıt")
            }
        }

        info.mode = .yok
        info.note = "veri yok (\"\(full)\" hiçbir mahalle, ilçe veya il adıyla eşleşmedi)"
        return PKSearchResult(rows: [], info: info)
    }
}
