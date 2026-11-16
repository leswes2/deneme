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

struct PKBuild {
    var rows: [PKRow] = []
    var folded: [String] = []
    var index: [String: [PKRow]] = [:]
    var byIlce: [String: [PKRow]] = [:]
    var ilGroups: [PKGroup] = []
    var ilceGroups: [String: [PKGroup]] = [:]
    var ilceMap: [String: PKGroup] = [:]
    var skipped = 0
    var error: String? = nil
}

// MARK: - Yardımcılar

func pkFold(_ s: String) -> String {
    var out = ""
    for ch in s {
        switch ch {
        case "ı", "İ", "I", "i": out.append("i")
        case "ş", "Ş": out.append("s")
        case "ğ", "Ğ": out.append("g")
        case "ü", "Ü": out.append("u")
        case "ö", "Ö": out.append("o")
        case "ç", "Ç": out.append("c")
        default: out.append(contentsOf: String(ch).lowercased())
        }
    }
    return out
}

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

func pkParse(_ s: String) -> [String] {
    var out: [String] = []
    for p in s.components(separatedBy: CharacterSet.decimalDigits.inverted) where p.count == 5 && !out.contains(p) {
        out.append(p)
    }
    return out
}

func pkParseCoord(_ s: String) -> (Double, Double)? {
    let parts = s.replacingOccurrences(of: ";", with: " ")
        .replacingOccurrences(of: ",", with: " ")
        .split(separator: " ").map(String.init)
    var nums: [Double] = []
    if parts.count == 2 {
        nums = parts.compactMap { Double($0) }
    } else if parts.count == 4 {
        if let a = Double("\(parts[0]).\(parts[1])"), let b = Double("\(parts[2]).\(parts[3])") {
            nums = [a, b]
        }
    }
    guard nums.count == 2 else { return nil }
    let a = nums[0]
    let b = nums[1]
    guard a >= 34, a <= 43.5, b >= 25, b <= 46 else { return nil }
    return (a, b)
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
    @Published var codeCount = 0
    @Published var ilCount = 0
    @Published var ilceCount = 0
    private var loading = false
    private var index: [String: [PKRow]] = [:]
    private var byIlce: [String: [PKRow]] = [:]
    private var all: [PKRow] = []
    private var folded: [String] = []
    private var ilceGroups: [String: [PKGroup]] = [:]
    private var ilceMap: [String: PKGroup] = [:]
    private(set) var ilGroups: [PKGroup] = []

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
        folded = b.folded
        ilGroups = b.ilGroups
        ilceGroups = b.ilceGroups
        ilceMap = b.ilceMap
        total = b.rows.count
        skipped = b.skipped
        codeCount = b.index.count
        ilCount = b.ilGroups.count
        ilceCount = b.ilceMap.count
        loaded = true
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
        for r in rows {
            let okKod = r.kod.count == 5 && r.kod.allSatisfy { $0.isASCII && $0.isNumber }
            let okPos = r.lat >= 34 && r.lat <= 43.5 && r.lon >= 25 && r.lon <= 46
            if !okKod || !okPos || r.mahalle.isEmpty || !seen.insert(r.id).inserted {
                b.skipped += 1
                continue
            }
            pairs.append((pkFold(r.mahalle), r))
        }
        if pairs.isEmpty {
            b.error = "Posta kodu verisinde geçerli kayıt yok."
            return b
        }
        pairs.sort { $0.0 < $1.0 }
        let sorted = pairs.map { $0.1 }

        var ilAgg: [String: PKAgg] = [:]
        var ilceAgg: [String: PKAgg] = [:]
        var fold: [String] = []
        fold.reserveCapacity(sorted.count)
        for r in sorted {
            fold.append(pkFold(r.mahalle + " " + r.ilce + " " + r.il))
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
        b.rows = sorted
        b.folded = fold
        return b
    }

    // MARK: Sorgular

    func rows(for kod: String) -> [PKRow] {
        index[kod] ?? []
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

    func search(_ q: String, limit: Int = 300) async -> [PKRow] {
        let f = pkFold(q).trimmingCharacters(in: .whitespaces)
        if f.count < 3 { return [] }
        let words = f.split(separator: " ").map(String.init)
        let rows = all
        let fold = folded
        return await Task.detached(priority: .userInitiated) {
            var hits: [(Int, Int)] = []
            for i in rows.indices {
                let h = fold[i]
                if words.allSatisfy({ h.contains($0) }) {
                    let m = pkFold(rows[i].mahalle)
                    let s = m == f ? 0 : (m.hasPrefix(f) ? 1 : 2)
                    hits.append((s, i))
                }
            }
            hits.sort { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1 < $1.1 }
            return hits.prefix(limit).map { rows[$0.1] }
        }.value
    }

    func nearest(lat: Double, lon: Double, count: Int = 15) async -> [PKNear] {
        let rows = all
        return await Task.detached(priority: .userInitiated) {
            var list = rows.map { PKNear(row: $0, km: pkKm(lat, lon, $0.lat, $0.lon)) }
            list.sort { $0.km < $1.km }
            return Array(list.prefix(count))
        }.value
    }

    func nearby(of r: PKRow, count: Int = 12) async -> [PKNear] {
        let l = await nearest(lat: r.lat, lon: r.lon, count: count + 1)
        return Array(l.filter { $0.row.id != r.id }.prefix(count))
    }
}
