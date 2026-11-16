import SwiftUI
import MapKit
import UIKit

// MARK: - Hata ve metin yardımcıları

enum PKErr: Error { case http(Int) }

func pkErrText(_ e: Error) -> String {
    if let pe = e as? PKErr, case .http(let c) = pe {
        return (c == 429 || c == 502 || c == 503 || c == 504) ? "sunucu meşgul (\(c))" : "sunucu hatası (\(c))"
    }
    if let u = e as? URLError {
        switch u.code {
        case .notConnectedToInternet: return "internet yok"
        case .timedOut: return "zaman aşımı"
        case .cancelled: return "iptal edildi"
        case .cannotParseResponse, .badServerResponse: return "yanıt çözümlenemedi"
        default: return "bağlantı hatası"
        }
    }
    return "yanıt alınamadı"
}

func pkNum(_ n: Double) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "tr_TR")
    f.maximumFractionDigits = 0
    return f.string(from: NSNumber(value: n)) ?? String(format: "%.0f", n)
}

func pkEnc(_ s: String) -> String {
    s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
}

func pkHash(_ s: String) -> String {
    var h: UInt64 = 5381
    for b in s.utf8 { h = (h &* 33) &+ UInt64(b) }
    return String(h, radix: 16)
}

func pkWeatherText(_ c: Int) -> String {
    switch c {
    case 0: return "Açık"
    case 1, 2: return "Az bulutlu"
    case 3: return "Bulutlu"
    case 45, 48: return "Sisli"
    case 51, 53, 55, 56, 57: return "Çisenti"
    case 61, 63, 65, 66, 67: return "Yağmur"
    case 71, 73, 75, 77: return "Kar"
    case 80, 81, 82: return "Sağanak"
    case 85, 86: return "Kar sağanağı"
    case 95, 96, 99: return "Gök gürültülü fırtına"
    default: return "bilinmiyor"
    }
}

func pkAQIText(_ a: Double) -> String {
    if a < 20 { return "Çok iyi" }
    if a < 40 { return "İyi" }
    if a < 60 { return "Orta" }
    if a < 80 { return "Kötü" }
    if a < 100 { return "Çok kötü" }
    return "Aşırı kötü"
}

func pkDayLabel(_ s: String) -> String {
    let p = DateFormatter()
    p.dateFormat = "yyyy-MM-dd"
    p.locale = Locale(identifier: "en_US_POSIX")
    guard let d = p.date(from: s) else { return s }
    let o = DateFormatter()
    o.locale = Locale(identifier: "tr_TR")
    o.dateFormat = "EEE d MMM"
    return o.string(from: d)
}

// MARK: - Sınır çokgeni

struct PKBoundary {
    let rings: [[CLLocationCoordinate2D]]
    let name: String
    let area: Double
}

func pkRings(_ g: [String: Any]) -> [[CLLocationCoordinate2D]] {
    guard let t = g["type"] as? String else { return [] }
    func ring(_ a: Any?) -> [CLLocationCoordinate2D] {
        guard let pts = a as? [[Double]] else { return [] }
        return pts.compactMap { $0.count >= 2 ? CLLocationCoordinate2D(latitude: $0[1], longitude: $0[0]) : nil }
    }
    if t == "Polygon", let c = g["coordinates"] as? [Any], let first = c.first {
        let r = ring(first)
        return r.count > 2 ? [r] : []
    }
    if t == "MultiPolygon", let c = g["coordinates"] as? [[Any]] {
        return c.compactMap { $0.first }.map { ring($0) }.filter { $0.count > 2 }
    }
    return []
}

func pkAreaKm2(_ rings: [[CLLocationCoordinate2D]]) -> Double {
    var total = 0.0
    for r in rings {
        guard let f = r.first else { continue }
        let c = cos(f.latitude * .pi / 180)
        var s = 0.0
        for i in 0..<r.count {
            let a = r[i]
            let b = r[(i + 1) % r.count]
            let x1 = (a.longitude - f.longitude) * 111.32 * c
            let y1 = (a.latitude - f.latitude) * 110.574
            let x2 = (b.longitude - f.longitude) * 111.32 * c
            let y2 = (b.latitude - f.latitude) * 110.574
            s += x1 * y2 - x2 * y1
        }
        total += abs(s) / 2
    }
    return total
}

// MARK: - Önbellek ve hız sınırı

actor PKCache {
    static let shared = PKCache()
    private var mem: [String: (Date, Data)] = [:]
    private let dir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("pk_cache", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    func get(_ key: String, ttl: TimeInterval) -> Data? {
        if ttl <= 0 { return nil }
        if let m = mem[key], Date().timeIntervalSince(m.0) < ttl { return m.1 }
        let f = dir.appendingPathComponent(pkHash(key))
        if let a = try? FileManager.default.attributesOfItem(atPath: f.path),
           let d = a[.modificationDate] as? Date,
           Date().timeIntervalSince(d) < ttl,
           let data = try? Data(contentsOf: f) {
            mem[key] = (d, data)
            return data
        }
        return nil
    }

    func set(_ key: String, _ data: Data) {
        mem[key] = (Date(), data)
        _ = try? data.write(to: dir.appendingPathComponent(pkHash(key)), options: .atomic)
    }

    func clear() {
        mem = [:]
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for f in files { try? FileManager.default.removeItem(at: f) }
    }
}

actor PKNom {
    static let shared = PKNom()
    private var last = Date.distantPast

    func wait() async {
        let now = Date()
        let at = max(now, last.addingTimeInterval(1.1))
        last = at
        let d = at.timeIntervalSince(now)
        if d > 0 { try? await Task.sleep(nanoseconds: UInt64(d * 1_000_000_000)) }
    }
}

// MARK: - Ağ

enum PKNet {
    static let ua = "DarkTools-PostaKodu/2.0 (leswes2)"
    static let overpassHosts = [
        "https://overpass-api.de/api/interpreter",
        "https://overpass.kumi.systems/api/interpreter"
    ]

    static func retryable(_ e: Error) -> Bool {
        if let pe = e as? PKErr, case .http(let c) = pe {
            return c == 429 || c == 502 || c == 503 || c == 504
        }
        if let u = e as? URLError {
            return u.code == .timedOut || u.code == .networkConnectionLost || u.code == .cannotConnectToHost
        }
        return false
    }

    static func get(_ urlStr: String, ttl: TimeInterval = 0, gate: Bool = false) async throws -> Any {
        if let c = await PKCache.shared.get(urlStr, ttl: ttl),
           let j = try? JSONSerialization.jsonObject(with: c) { return j }
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }
        var last: Error = URLError(.unknown)
        for attempt in 0..<3 {
            if attempt > 0 { try await Task.sleep(nanoseconds: UInt64(attempt) * 1_500_000_000) }
            if gate { await PKNom.shared.wait() }
            var req = URLRequest(url: url)
            req.timeoutInterval = 25
            req.setValue(ua, forHTTPHeaderField: "User-Agent")
            do {
                let (d, resp) = try await URLSession.shared.data(for: req)
                if let h = resp as? HTTPURLResponse, h.statusCode != 200 { throw PKErr.http(h.statusCode) }
                let j = try JSONSerialization.jsonObject(with: d)
                if ttl > 0 { await PKCache.shared.set(urlStr, d) }
                return j
            } catch {
                last = error
                if !retryable(error) { throw error }
            }
        }
        throw last
    }

    private static func postOnce(_ urlStr: String, _ query: String) async throws -> Data {
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 40
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let enc = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        req.httpBody = "data=\(enc)".data(using: .utf8)
        let (d, resp) = try await URLSession.shared.data(for: req)
        if let h = resp as? HTTPURLResponse, h.statusCode != 200 { throw PKErr.http(h.statusCode) }
        return d
    }

    static func overpass(_ query: String, ttl: TimeInterval) async throws -> Any {
        let key = "overpass:" + query
        if let c = await PKCache.shared.get(key, ttl: ttl),
           let j = try? JSONSerialization.jsonObject(with: c) { return j }
        var last: Error = URLError(.unknown)
        for host in overpassHosts {
            for attempt in 0..<2 {
                if attempt > 0 { try await Task.sleep(nanoseconds: 1_500_000_000) }
                do {
                    let d = try await postOnce(host, query)
                    let j = try JSONSerialization.jsonObject(with: d)
                    if let o = j as? [String: Any], let rm = o["remark"] as? String,
                       (o["elements"] as? [Any] ?? []).isEmpty, rm.contains("error") {
                        throw URLError(.timedOut)
                    }
                    if ttl > 0 { await PKCache.shared.set(key, d) }
                    return j
                } catch {
                    last = error
                    if let u = error as? URLError, u.code == .cancelled { throw error }
                    if !retryable(error) { break }
                }
            }
        }
        throw last
    }
}

let pkLabels: [String: String] = [
    "school": "Okul", "university": "Üniversite", "kindergarten": "Anaokulu",
    "library": "Kütüphane", "hospital": "Hastane", "clinic": "Klinik",
    "dentist": "Diş hekimi", "pharmacy": "Eczane", "police": "Karakol",
    "fire_station": "İtfaiye", "place_of_worship": "İbadethane", "bank": "Banka",
    "atm": "ATM", "post_office": "PTT", "fuel": "Akaryakıt",
    "charging_station": "Şarj istasyonu", "restaurant": "Restoran", "cafe": "Kafe",
    "marketplace": "Pazar yeri", "townhall": "Belediye / kamu binası",
    "mall": "AVM", "supermarket": "Market", "convenience": "Bakkal",
    "bakery": "Fırın", "park": "Park", "bus_stop": "Otobüs durağı",
    "station": "Tren / metro istasyonu"
]

// MARK: - Detay modeli (canlı veri)

struct PKDay: Identifiable {
    let id: String
    let tmax: Double
    let tmin: Double
    let rain: Double
    let code: Int
}

struct PKQuake: Identifiable {
    let id: String
    let mag: Double
    let place: String
    let km: Double
    let date: Date
}

struct PKCat: Identifiable {
    let name: String
    let n: Int
    let near: Double?
    var id: String { name }
}

@MainActor
final class PKDetailModel: ObservableObject {
    @Published var weather = "Yükleniyor…"
    @Published var elevation = "Yükleniyor…"
    @Published var forecast: [PKDay] = []
    @Published var forecastState = "Yükleniyor…"
    @Published var air = "Yükleniyor…"
    @Published var quakes: [PKQuake] = []
    @Published var quakeState = "Yükleniyor…"
    @Published var osm = "Yükleniyor…"
    @Published var osmRev = "Yükleniyor…"
    @Published var boundary: PKBoundary? = nil
    @Published var boundaryState = "Yükleniyor…"
    @Published var mahallePop = "Yükleniyor…"
    @Published var ilceNufus = "Yükleniyor…"
    @Published var poi: [PKCat] = []
    @Published var poiState = "Yükleniyor…"
    @Published var poiTotal = 0

    private var token = 0
    private var tasks: [Task<Void, Never>] = []
    private var poiTask: Task<Void, Never>? = nil

    func start(_ r: PKRow) {
        stop()
        weather = "Yükleniyor…"
        elevation = "Yükleniyor…"
        forecast = []
        forecastState = "Yükleniyor…"
        air = "Yükleniyor…"
        quakes = []
        quakeState = "Yükleniyor…"
        osm = "Yükleniyor…"
        osmRev = "Yükleniyor…"
        boundary = nil
        boundaryState = "Yükleniyor…"
        mahallePop = "Yükleniyor…"
        ilceNufus = "Yükleniyor…"
        tasks = [
            Task { await self.loadWeather(r) },
            Task { await self.loadAir(r) },
            Task { await self.loadQuakes(r) },
            Task { await self.loadOSM(r) }
        ]
    }

    func stop() {
        for t in tasks { t.cancel() }
        tasks = []
        poiTask?.cancel()
        poiTask = nil
    }

    private func loadWeather(_ r: PKRow) async {
        do {
            let url = "https://api.open-meteo.com/v1/forecast?latitude=\(r.lat)&longitude=\(r.lon)&current=temperature_2m,relative_humidity_2m,wind_speed_10m,weather_code&daily=temperature_2m_max,temperature_2m_min,precipitation_sum,weather_code&forecast_days=4&timezone=auto"
            let j = try await PKNet.get(url, ttl: 600)
            guard let d = j as? [String: Any] else { throw URLError(.cannotParseResponse) }
            if let e = d["elevation"] as? Double {
                elevation = String(format: "%.0f m", e)
            } else {
                elevation = "veri yok"
            }
            if let c = d["current"] as? [String: Any], let t = c["temperature_2m"] as? Double {
                var s = String(format: "%.1f °C", t)
                if let code = c["weather_code"] as? Int { s = pkWeatherText(code) + " · " + s }
                if let h = c["relative_humidity_2m"] as? Double { s += String(format: " · nem %%%.0f", h) }
                if let w = c["wind_speed_10m"] as? Double { s += String(format: " · rüzgâr %.0f km/s", w) }
                weather = s
            } else {
                weather = "veri yok"
            }
            var days: [PKDay] = []
            if let dl = d["daily"] as? [String: Any], let t = dl["time"] as? [String] {
                let hi = dl["temperature_2m_max"] as? [Any] ?? []
                let lo = dl["temperature_2m_min"] as? [Any] ?? []
                let rn = dl["precipitation_sum"] as? [Any] ?? []
                let wc = dl["weather_code"] as? [Any] ?? []
                for i in t.indices {
                    guard i < hi.count, i < lo.count, let h = hi[i] as? Double, let l = lo[i] as? Double else { continue }
                    let rain = i < rn.count ? (rn[i] as? Double ?? 0) : 0
                    let code = i < wc.count ? (wc[i] as? Int ?? -1) : -1
                    days.append(PKDay(id: t[i], tmax: h, tmin: l, rain: rain, code: code))
                }
            }
            forecast = days
            forecastState = days.isEmpty ? "veri yok" : ""
        } catch {
            weather = "veri yok (\(pkErrText(error)))"
            elevation = "veri yok"
            forecastState = "veri yok (\(pkErrText(error)))"
        }
    }

    private func loadAir(_ r: PKRow) async {
        do {
            let url = "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=\(r.lat)&longitude=\(r.lon)&current=european_aqi,pm10,pm2_5&timezone=auto"
            let j = try await PKNet.get(url, ttl: 900)
            guard let d = j as? [String: Any], let c = d["current"] as? [String: Any],
                  let aqi = c["european_aqi"] as? Double else {
                air = "veri yok (bu nokta için ölçüm modeli yok)"
                return
            }
            var s = String(format: "AQI %.0f (%@)", aqi, pkAQIText(aqi))
            if let p = c["pm2_5"] as? Double { s += String(format: " · PM2.5 %.0f", p) }
            if let p = c["pm10"] as? Double { s += String(format: " · PM10 %.0f", p) }
            air = s + " µg/m³"
        } catch {
            air = "veri yok (\(pkErrText(error)))"
        }
    }

    private func loadQuakes(_ r: PKRow) async {
        do {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            f.timeZone = TimeZone(identifier: "UTC")
            f.locale = Locale(identifier: "en_US_POSIX")
            let start = f.string(from: Date().addingTimeInterval(-365 * 86400))
            let url = "https://earthquake.usgs.gov/fdsnws/event/1/query?format=geojson&latitude=\(r.lat)&longitude=\(r.lon)&maxradiuskm=150&minmagnitude=3&orderby=time&limit=15&starttime=\(start)"
            let j = try await PKNet.get(url, ttl: 3600)
            guard let d = j as? [String: Any], let feats = d["features"] as? [[String: Any]] else {
                throw URLError(.cannotParseResponse)
            }
            var out: [PKQuake] = []
            for ft in feats {
                guard let p = ft["properties"] as? [String: Any], let m = p["mag"] as? Double,
                      let g = ft["geometry"] as? [String: Any], let co = g["coordinates"] as? [Double],
                      co.count >= 2 else { continue }
                let ms = p["time"] as? Double ?? 0
                out.append(PKQuake(id: (ft["id"] as? String) ?? UUID().uuidString,
                                   mag: m,
                                   place: (p["place"] as? String) ?? "?",
                                   km: pkKm(r.lat, r.lon, co[1], co[0]),
                                   date: Date(timeIntervalSince1970: ms / 1000)))
            }
            quakes = out
            quakeState = out.isEmpty ? "Son 1 yılda 150 km içinde M3+ deprem kaydı yok (USGS)." : ""
        } catch {
            quakeState = "veri yok (\(pkErrText(error)))"
        }
    }

    private func loadOSM(_ r: PKRow) async {
        do {
            let url = "https://nominatim.openstreetmap.org/search?postalcode=\(r.kod)&countrycodes=tr&format=jsonv2&limit=5&accept-language=tr"
            let j = try await PKNet.get(url, ttl: 86400, gate: true)
            guard let arr = j as? [[String: Any]] else { throw URLError(.cannotParseResponse) }
            if arr.isEmpty {
                osm = "OSM'de bu posta kodu için kayıt yok."
            } else {
                let first = (arr[0]["display_name"] as? String) ?? "?"
                osm = "\(arr.count) kayıt. İlk kayıt: \(first)"
            }
        } catch {
            osm = "veri yok (\(pkErrText(error)))"
        }
        if Task.isCancelled { return }

        do {
            let url = "https://nominatim.openstreetmap.org/reverse?lat=\(r.lat)&lon=\(r.lon)&format=jsonv2&zoom=16&addressdetails=1&extratags=1&polygon_geojson=1&polygon_threshold=0.0003&accept-language=tr"
            let j = try await PKNet.get(url, ttl: 86400, gate: true)
            guard let d = j as? [String: Any] else { throw URLError(.cannotParseResponse) }
            if let a = d["address"] as? [String: Any] {
                var sub: String? = nil
                for k in ["suburb", "neighbourhood", "quarter", "city_district"] {
                    if let v = a[k] as? String { sub = v; break }
                }
                var parts: [String] = []
                if let s = sub { parts.append("yer: \(s)") }
                if let pc = a["postcode"] as? String {
                    let same = pc.trimmingCharacters(in: .whitespaces) == r.kod
                    parts.append("posta kodu: \(pc) (\(same ? "GeoNames ile uyuşuyor" : "GeoNames'ten farklı"))")
                } else {
                    parts.append("bu noktada OSM posta kodu kaydı yok")
                }
                osmRev = parts.joined(separator: " · ")
            } else {
                osmRev = "OSM'de bu koordinat için adres kaydı yok."
            }
            var rings: [[CLLocationCoordinate2D]] = []
            if let g = d["geojson"] as? [String: Any] { rings = pkRings(g) }
            var area = 0.0
            if rings.isEmpty {
                boundary = nil
                boundaryState = "OSM'de bu nokta için sınır çokgeni yok."
            } else {
                area = pkAreaKm2(rings)
                boundary = PKBoundary(rings: rings, name: (d["name"] as? String) ?? r.mahalle, area: area)
                boundaryState = ""
            }
            var popVal: Double? = nil
            if let ex = d["extratags"] as? [String: Any], let p = ex["population"] as? String {
                popVal = Double(p.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ""))
            }
            if let p = popVal {
                var s = "\(pkNum(p)) (OSM kaydı)"
                if area > 0 { s += " · yoğunluk \(pkNum(p / area)) kişi/km²" }
                mahallePop = s
            } else {
                mahallePop = "veri yok (OSM'de kayıtlı değil)"
            }
        } catch {
            osmRev = "veri yok (\(pkErrText(error)))"
            boundaryState = "veri yok (\(pkErrText(error)))"
            mahallePop = "veri yok (\(pkErrText(error)))"
        }
        if Task.isCancelled { return }
        await loadIlceNufus(r)
    }

    private func loadIlceNufus(_ r: PKRow) async {
        do {
            let q = pkEnc("\(r.ilce), \(r.il)")
            let url = "https://nominatim.openstreetmap.org/search?q=\(q)&countrycodes=tr&format=jsonv2&extratags=1&limit=5&accept-language=tr"
            let j = try await PKNet.get(url, ttl: 604800, gate: true)
            guard let arr = j as? [[String: Any]] else { throw URLError(.cannotParseResponse) }
            let ilF = pkFold(r.il)
            var pick: [String: Any]? = nil
            for e in arr {
                let disp = pkFold((e["display_name"] as? String) ?? "")
                if (e["category"] as? String) == "boundary", (e["type"] as? String) == "administrative", disp.contains(ilF) {
                    pick = e
                    break
                }
            }
            guard let p = pick, let ex = p["extratags"] as? [String: Any] else {
                ilceNufus = "veri yok (OSM'de ilçe kaydı bulunamadı)"
                return
            }
            if let qid = ex["wikidata"] as? String, let s = try? await wikidataPop(qid) {
                ilceNufus = s
                return
            }
            if let pop = ex["population"] as? String,
               let v = Double(pop.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: "")) {
                ilceNufus = "\(pkNum(v)) (OSM kaydı)"
            } else {
                ilceNufus = "veri yok (kayıtlı nüfus değeri yok)"
            }
        } catch {
            ilceNufus = "veri yok (\(pkErrText(error)))"
        }
    }

    private func wikidataPop(_ qid: String) async throws -> String? {
        let url = "https://www.wikidata.org/w/api.php?action=wbgetclaims&entity=\(qid)&property=P1082&format=json"
        let j = try await PKNet.get(url, ttl: 604800)
        guard let d = j as? [String: Any], let cl = d["claims"] as? [String: Any],
              let arr = cl["P1082"] as? [[String: Any]] else { return nil }
        var best: (String, Double)? = nil
        for c in arr {
            guard let ms = c["mainsnak"] as? [String: Any], let dv = ms["datavalue"] as? [String: Any],
                  let v = dv["value"] as? [String: Any], let amt = v["amount"] as? String,
                  let n = Double(amt.replacingOccurrences(of: "+", with: "")) else { continue }
            var t = ""
            if let q = c["qualifiers"] as? [String: Any], let p = q["P585"] as? [[String: Any]],
               let f = p.first, let dd = f["datavalue"] as? [String: Any],
               let vv = dd["value"] as? [String: Any], let tm = vv["time"] as? String {
                t = tm
            }
            if best == nil || t > best!.0 { best = (t, n) }
        }
        guard let b = best else { return nil }
        let year = String(b.0.dropFirst().prefix(4))
        return year.count == 4 ? "\(pkNum(b.1)) (\(year), Wikidata)" : "\(pkNum(b.1)) (Wikidata)"
    }

    func loadPOI(_ r: PKRow, radius: Int) {
        token += 1
        let mine = token
        poiTask?.cancel()
        poiState = "Yükleniyor…"
        poi = []
        poiTotal = 0
        poiTask = Task {
            do {
                let q = """
                [out:json][timeout:25];
                (
                nwr["amenity"~"^(school|university|kindergarten|library|hospital|clinic|dentist|pharmacy|police|fire_station|place_of_worship|bank|atm|post_office|fuel|charging_station|restaurant|cafe|marketplace|townhall)$"](around:\(radius),\(r.lat),\(r.lon));
                nwr["shop"~"^(mall|supermarket|convenience|bakery)$"](around:\(radius),\(r.lat),\(r.lon));
                nwr["leisure"="park"](around:\(radius),\(r.lat),\(r.lon));
                nwr["highway"="bus_stop"](around:\(radius),\(r.lat),\(r.lon));
                nwr["railway"="station"](around:\(radius),\(r.lat),\(r.lon));
                );
                out center tags;
                """
                let j = try await PKNet.overpass(q, ttl: 3600)
                guard let d = j as? [String: Any], let els = d["elements"] as? [[String: Any]] else {
                    throw URLError(.cannotParseResponse)
                }
                var counts: [String: Int] = [:]
                var nearest: [String: Double] = [:]
                for e in els {
                    guard let tags = e["tags"] as? [String: Any] else { continue }
                    var key: String? = nil
                    for k in ["amenity", "shop", "leisure", "highway", "railway"] {
                        if let v = tags[k] as? String, pkLabels[v] != nil { key = v; break }
                    }
                    guard let v = key else { continue }
                    counts[v, default: 0] += 1
                    var la = e["lat"] as? Double
                    var lo = e["lon"] as? Double
                    if la == nil, let c = e["center"] as? [String: Any] {
                        la = c["lat"] as? Double
                        lo = c["lon"] as? Double
                    }
                    if let a = la, let b = lo {
                        let km = pkKm(r.lat, r.lon, a, b)
                        if let old = nearest[v] { nearest[v] = min(old, km) } else { nearest[v] = km }
                    }
                }
                let list = counts
                    .map { PKCat(name: pkLabels[$0.key] ?? $0.key, n: $0.value, near: nearest[$0.key]) }
                    .sorted { $0.n != $1.n ? $0.n > $1.n : $0.name < $1.name }
                if mine == token {
                    poi = list
                    poiTotal = list.reduce(0) { $0 + $1.n }
                    poiState = list.isEmpty ? "Bu yarıçapta OSM kaydı yok." : ""
                }
            } catch {
                if mine == token, (error as? URLError)?.code != .cancelled {
                    poiState = "Overpass'tan veri alınamadı (\(pkErrText(error))). Biraz sonra tekrar dene."
                }
            }
        }
    }

    // Rapor / PDF için anahtar-değer satırları
    func reportLines(_ r: PKRow, ilceInfo: String, sameCode: Int) -> [(String, String)] {
        var l: [(String, String)] = [
            ("Posta kodu", r.kod),
            ("Mahalle / yer", r.mahalle),
            ("İlçe", r.ilce),
            ("İl", r.il),
            ("Koordinat", String(format: "%.5f, %.5f", r.lat, r.lon)),
            ("Bu kodu paylaşan yer", "\(sameCode)"),
            ("İlçe özeti", ilceInfo),
            ("Rakım", elevation),
            ("Hava", weather),
            ("Hava kalitesi", air),
            ("Mahalle nüfusu", mahallePop),
            ("İlçe nüfusu", ilceNufus)
        ]
        if let b = boundary {
            l.append(("Sınır alanı", String(format: "%.2f", b.area) + " km² (\(b.name))"))
        }
        if quakes.isEmpty {
            l.append(("Deprem (150 km, M3+, 1 yıl)", quakeState.isEmpty ? "veri yok" : quakeState))
        } else {
            let mx = quakes.map { $0.mag }.max() ?? 0
            l.append(("Deprem (150 km, M3+, 1 yıl)", "\(quakes.count) kayıt, en büyük M" + String(format: "%.1f", mx)))
        }
        for c in poi {
            var s = "\(c.n)"
            if let n = c.near { s += " · en yakın " + pkKmText(n) }
            l.append((c.name, s))
        }
        return l
    }
}
