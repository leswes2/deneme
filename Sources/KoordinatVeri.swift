import SwiftUI
import Foundation

// MARK: - Zaman yardımcıları
enum KOTime {
    static func utc(_ f: String) -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: "en_US_POSIX")
        d.timeZone = TimeZone(secondsFromGMT: 0)
        d.dateFormat = f
        return d
    }
    static func day(daysAgo n: Int) -> String {
        utc("yyyy-MM-dd").string(from: Date().addingTimeInterval(-Double(n) * 86400))
    }
    static func stamp(_ d: Date) -> String { utc("yyyy-MM-dd'T'HH:mm:ss").string(from: d) }
}

// MARK: - Hava modeli (Open-Meteo)
struct KOWeather: Codable {
    struct Cur: Codable {
        let time: String?
        let temperature_2m: Double?
        let relative_humidity_2m: Double?
        let apparent_temperature: Double?
        let is_day: Double?
        let precipitation: Double?
        let weather_code: Double?
        let cloud_cover: Double?
        let pressure_msl: Double?
        let wind_speed_10m: Double?
        let wind_direction_10m: Double?
        let wind_gusts_10m: Double?
    }
    struct Hr: Codable {
        let time: [String]
        let temperature_2m: [Double?]?
        let apparent_temperature: [Double?]?
        let precipitation_probability: [Double?]?
        let precipitation: [Double?]?
        let weather_code: [Double?]?
        let pressure_msl: [Double?]?
        let cloud_cover: [Double?]?
        let visibility: [Double?]?
        let wind_speed_10m: [Double?]?
        let wind_gusts_10m: [Double?]?
        let uv_index: [Double?]?
    }
    struct Dy: Codable {
        let time: [String]
        let weather_code: [Double?]?
        let temperature_2m_max: [Double?]?
        let temperature_2m_min: [Double?]?
        let sunrise: [String?]?
        let sunset: [String?]?
        let daylight_duration: [Double?]?
        let uv_index_max: [Double?]?
        let precipitation_sum: [Double?]?
        let precipitation_probability_max: [Double?]?
        let wind_speed_10m_max: [Double?]?
    }
    let timezone: String?
    let timezone_abbreviation: String?
    let utc_offset_seconds: Double?
    let elevation: Double?
    let current: Cur?
    let hourly: Hr?
    let daily: Dy?
}

enum KOWx {
    static func at(_ a: [Double?]?, _ i: Int) -> Double? {
        guard let a = a, i >= 0, i < a.count else { return nil }
        return a[i]
    }
    static func s(_ a: [String?]?, _ i: Int) -> String? {
        guard let a = a, i >= 0, i < a.count else { return nil }
        return a[i]
    }
    static func hourIndex(_ w: KOWeather) -> Int {
        guard let h = w.hourly else { return 0 }
        let cur = String((w.current?.time ?? "").prefix(13))
        return h.time.firstIndex(where: { String($0.prefix(13)) >= cur }) ?? 0
    }
    static func text(_ c: Double?) -> String {
        guard let c = c, c.isFinite else { return "veri yok" }
        switch Int(c) {
        case 0: return "açık"
        case 1: return "çoğunlukla açık"
        case 2: return "parçalı bulutlu"
        case 3: return "kapalı"
        case 45, 48: return "sisli"
        case 51, 53, 55: return "çise"
        case 56, 57: return "dondurucu çise"
        case 61: return "hafif yağmur"
        case 63: return "yağmur"
        case 65: return "şiddetli yağmur"
        case 66, 67: return "dondurucu yağmur"
        case 71, 73, 75: return "kar"
        case 77: return "kar taneleri"
        case 80, 81, 82: return "sağanak"
        case 85, 86: return "kar sağanağı"
        case 95: return "gök gürültülü fırtına"
        case 96, 99: return "dolulu fırtına"
        default: return "hava kodu \(Int(c))"
        }
    }
}

// MARK: - Hava kalitesi modeli
struct KOAir: Codable {
    struct Cur: Codable {
        let time: String?
        let european_aqi: Double?
        let us_aqi: Double?
        let pm10: Double?
        let pm2_5: Double?
        let carbon_monoxide: Double?
        let nitrogen_dioxide: Double?
        let sulphur_dioxide: Double?
        let ozone: Double?
        let alder_pollen: Double?
        let birch_pollen: Double?
        let grass_pollen: Double?
        let mugwort_pollen: Double?
        let olive_pollen: Double?
        let ragweed_pollen: Double?
    }
    let current: Cur?
}

enum KOAirCat {
    static func text(_ v: Double?) -> String {
        guard let v = v else { return "" }
        switch v {
        case ..<20: return " (çok iyi)"
        case ..<40: return " (iyi)"
        case ..<60: return " (orta)"
        case ..<80: return " (kötü)"
        case ..<100: return " (çok kötü)"
        default: return " (aşırı kötü)"
        }
    }
}

// MARK: - Rakım modeli
struct KOElevRaw: Decodable { let elevation: [Double] }

struct KOElevPt: Codable, Identifiable {
    var id: String { dir }
    let dir: String
    let elev: Double
    let diff: Double
    let pct: Double
    let deg: Double
}

struct KOElev: Codable {
    let center: Double
    let ring: [KOElevPt]
}

// MARK: - Deprem modelleri
struct KOQuake: Codable, Identifiable {
    let id: String
    let src: String
    let mag: Double
    let place: String
    let time: Date
    let depth: Double?
    let lat: Double
    let lon: Double
    let dist: Double
    let bearing: Double
}

struct KOQuakeSet: Codable {
    var usgs: [KOQuake]
    var afad: [KOQuake]
    var usgsErr: String?
    var afadErr: String?
    var all: [KOQuake] { (usgs + afad).sorted { $0.time > $1.time } }
}

struct KOUSGS: Decodable {
    struct F: Decodable {
        struct P: Decodable {
            let mag: Double?
            let place: String?
            let time: Double?
            let type: String?
        }
        struct G: Decodable { let coordinates: [Double] }
        let id: String
        let properties: P
        let geometry: G
    }
    let features: [F]
}

struct KOFlex: Decodable {
    let d: Double?
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(Double.self) { d = v }
        else if let s = try? c.decode(String.self) { d = Double(s.replacingOccurrences(of: ",", with: ".")) }
        else { d = nil }
    }
}

struct KOAFAD: Decodable {
    let eventDate: String?
    let location: String?
    let latitude: KOFlex?
    let longitude: KOFlex?
    let depth: KOFlex?
    let magnitude: KOFlex?
    let eventID: KOFlex?
}

// MARK: - Yükleyiciler (gerçek API'ler, anahtarsız)
enum KOLoaders {
    static func capture<T>(_ w: @escaping () async throws -> T) async -> Result<T, Error> {
        do { return .success(try await w()) } catch { return .failure(error) }
    }

    static func weather(_ c: KOCoord) async throws -> KOWeather {
        let cur = "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,cloud_cover,pressure_msl,wind_speed_10m,wind_direction_10m,wind_gusts_10m"
        let hr = "temperature_2m,apparent_temperature,precipitation_probability,precipitation,weather_code,pressure_msl,cloud_cover,visibility,wind_speed_10m,wind_gusts_10m,uv_index"
        let dy = "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,daylight_duration,uv_index_max,precipitation_sum,precipitation_probability_max,wind_speed_10m_max"
        let q = ["latitude": c.latS, "longitude": c.lonS, "timezone": "auto", "forecast_days": "7",
                 "current": cur, "hourly": hr, "daily": dy]
        guard let u = KONet.url("https://api.open-meteo.com/v1/forecast", q) else { throw KOError.bad }
        return try await KONet.json(KOWeather.self, u, ttl: 600)
    }

    static func air(_ c: KOCoord) async throws -> KOAir {
        let cur = "european_aqi,us_aqi,pm10,pm2_5,carbon_monoxide,nitrogen_dioxide,sulphur_dioxide,ozone,alder_pollen,birch_pollen,grass_pollen,mugwort_pollen,olive_pollen,ragweed_pollen"
        let q = ["latitude": c.latS, "longitude": c.lonS, "timezone": "auto", "current": cur]
        guard let u = KONet.url("https://air-quality-api.open-meteo.com/v1/air-quality", q) else { throw KOError.bad }
        return try await KONet.json(KOAir.self, u, ttl: 1800)
    }

    static func elevation(_ c: KOCoord) async throws -> KOElev {
        let names = ["K", "KD", "D", "GD", "G", "GB", "B", "KB"]
        var pts = [c]
        for i in 0..<8 { pts.append(KOGeo.dest(c, bearing: Double(i) * 45, meters: 1000)) }
        let q = ["latitude": pts.map { $0.latS }.joined(separator: ","),
                 "longitude": pts.map { $0.lonS }.joined(separator: ",")]
        guard let u = KONet.url("https://api.open-meteo.com/v1/elevation", q) else { throw KOError.bad }
        let r = try await KONet.json(KOElevRaw.self, u, ttl: 86400 * 7)
        guard r.elevation.count == 9 else { throw KOError.decode("eksik rakım verisi") }
        let e0 = r.elevation[0]
        var ring = [KOElevPt]()
        for i in 0..<8 {
            let e = r.elevation[i + 1]
            ring.append(KOElevPt(dir: names[i], elev: e, diff: e - e0, pct: (e - e0) / 10,
                                 deg: KOGeo.deg(atan((e - e0) / 1000))))
        }
        return KOElev(center: e0, ring: ring)
    }

    static func usgs(_ c: KOCoord) async throws -> [KOQuake] {
        let q = ["format": "geojson", "latitude": c.latS, "longitude": c.lonS, "maxradiuskm": "300",
                 "minmagnitude": "2.5", "starttime": KOTime.day(daysAgo: 30), "orderby": "time", "limit": "300"]
        guard let u = KONet.url("https://earthquake.usgs.gov/fdsnws/event/1/query", q) else { throw KOError.bad }
        let r = try await KONet.json(KOUSGS.self, u, ttl: 300)
        var out = [KOQuake]()
        for f in r.features {
            let co = f.geometry.coordinates
            guard let m = f.properties.mag, let t = f.properties.time, co.count >= 2 else { continue }
            if let ty = f.properties.type, ty != "earthquake" { continue }
            let p = KOCoord(lat: co[1], lon: co[0])
            out.append(KOQuake(id: "usgs:" + f.id, src: "USGS", mag: m, place: f.properties.place ?? "",
                               time: Date(timeIntervalSince1970: t / 1000), depth: co.count > 2 ? co[2] : nil,
                               lat: p.lat, lon: p.lon, dist: KOGeo.dist(c, p), bearing: KOGeo.bearing(c, p)))
        }
        return out
    }

    static func afad(_ c: KOCoord) async throws -> [KOQuake] {
        let dLat = 300 / 111.19
        let dLon = min(180.0, 300 / (111.19 * max(0.05, cos(KOGeo.rad(c.lat)))))
        let q = ["start": KOTime.stamp(Date().addingTimeInterval(-30 * 86400)), "end": KOTime.stamp(Date()),
                 "minlat": String(format: "%.4f", max(-90, c.lat - dLat)),
                 "maxlat": String(format: "%.4f", min(90, c.lat + dLat)),
                 "minlon": String(format: "%.4f", max(-180, c.lon - dLon)),
                 "maxlon": String(format: "%.4f", min(180, c.lon + dLon)),
                 "minmag": "2.5", "orderby": "timedesc", "limit": "500", "format": "json"]
        guard let u = KONet.url("https://deprem.afad.gov.tr/apiv2/event/filter", q) else { throw KOError.bad }
        let r = try await KONet.json([KOAFAD].self, u, ttl: 300, key: "afad:" + c.key)
        let fmt = KOTime.utc("yyyy-MM-dd'T'HH:mm:ss")
        var out = [KOQuake]()
        for e in r {
            guard let la = e.latitude?.d, let lo = e.longitude?.d, let m = e.magnitude?.d,
                  let ds = e.eventDate, let t = fmt.date(from: String(ds.prefix(19))) else { continue }
            let p = KOCoord(lat: la, lon: lo)
            let d = KOGeo.dist(c, p)
            if d > 300_000 { continue }
            let id = e.eventID?.d.map { String(Int($0)) } ?? ds
            out.append(KOQuake(id: "afad:" + id, src: "AFAD", mag: m, place: e.location ?? "", time: t,
                               depth: e.depth?.d, lat: la, lon: lo, dist: d, bearing: KOGeo.bearing(c, p)))
        }
        return out
    }

    static func quakes(_ c: KOCoord) async throws -> KOQuakeSet {
        async let a = capture { try await usgs(c) }
        async let b = capture { try await afad(c) }
        let ra = await a
        let rb = await b
        var s = KOQuakeSet(usgs: [], afad: [], usgsErr: nil, afadErr: nil)
        switch ra {
        case .success(let v): s.usgs = v
        case .failure(let e): s.usgsErr = KOErr.text(e)
        }
        switch rb {
        case .success(let v): s.afad = v
        case .failure(let e): s.afadErr = KOErr.text(e)
        }
        if let x = s.usgsErr, let y = s.afadErr { throw KOError.api("USGS: \(x) · AFAD: \(y)") }
        return s
    }
}

// MARK: - Kart gövdeleri
struct KOWeatherBody: View {
    let w: KOWeather

    private func cell(_ h: KOWeather.Hr, _ k: Int) -> some View {
        VStack(spacing: 2) {
            Text(String(h.time[k].suffix(5))).font(.caption2).foregroundColor(.secondary)
            Text(KOFmt.val(KOWx.at(h.temperature_2m, k), 0, "°")).font(.footnote).bold()
            Text(KOFmt.val(KOWx.at(h.precipitation_probability, k), 0, "%")).font(.caption2)
            Text(KOFmt.val(KOWx.at(h.wind_speed_10m, k), 0, "")).font(.caption2)
        }
    }

    private func dayLine(_ d: KOWeather.Dy, _ k: Int) -> String {
        let lo = KOFmt.val(KOWx.at(d.temperature_2m_min, k), 0, "")
        let hi = KOFmt.val(KOWx.at(d.temperature_2m_max, k), 0, "°")
        let rn = KOFmt.val(KOWx.at(d.precipitation_sum, k), 1, "mm")
        let pp = KOFmt.val(KOWx.at(d.precipitation_probability_max, k), 0, "%")
        let uv = KOFmt.val(KOWx.at(d.uv_index_max, k), 1, "")
        let tx = KOWx.text(KOWx.at(d.weather_code, k))
        return "\(KOFmt.day(d.time[k])): \(lo)/\(hi) · \(tx) · yağış \(rn) (\(pp)) · UV \(uv)"
    }

    var body: some View {
        let c = w.current
        let i = KOWx.hourIndex(w)
        let wd = c?.wind_direction_10m
        let dirS = wd.map { " " + KOGeo.dirName($0) } ?? ""
        let ws = KOFmt.val(c?.wind_speed_10m, 0, "km/sa")
        let wg = KOFmt.val(c?.wind_gusts_10m, 0, "km/sa")
        let wind = ws + dirS + ", hamle " + wg
        let sr = KOWx.s(w.daily?.sunrise, 0).map { String($0.suffix(5)) } ?? "veri yok"
        let ss = KOWx.s(w.daily?.sunset, 0).map { String($0.suffix(5)) } ?? "veri yok"
        let dl = KOWx.at(w.daily?.daylight_duration, 0)
        let dlS = dl.map { "\(Int($0) / 3600) sa \(Int($0) % 3600 / 60) dk" } ?? "veri yok"
        let vis = KOWx.at(w.hourly?.visibility, i).map { $0 / 1000 }
        let uvNow = KOWx.at(w.hourly?.uv_index, i)
        let off = w.utc_offset_seconds.map { String(format: "UTC%+.1f", $0 / 3600) } ?? ""
        let tz = (w.timezone ?? "veri yok") + " " + off
        VStack(alignment: .leading, spacing: 6) {
            Text(KOFmt.val(c?.temperature_2m, 1, "°C") + " · " + KOWx.text(c?.weather_code)).font(.title3).bold()
            KORow("Hissedilen", KOFmt.val(c?.apparent_temperature, 1, "°C"))
            KORow("Nem", KOFmt.val(c?.relative_humidity_2m, 0, "%"))
            KORow("Rüzgâr", wind)
            KORow("Basınç", KOFmt.val(c?.pressure_msl, 0, "hPa"))
            KORow("Bulut", KOFmt.val(c?.cloud_cover, 0, "%"))
            KORow("Yağış (şimdi)", KOFmt.val(c?.precipitation, 1, "mm"))
            KORow("Görüş", KOFmt.val(vis, 1, "km"))
            KORow("UV (bu saat)", KOFmt.val(uvNow, 1, ""))
            KORow("Gün doğumu / batımı", sr + " / " + ss)
            KORow("Gün uzunluğu", dlS)
            KORow("Saat dilimi", tz)
            if let h = w.hourly {
                Text("Önümüzdeki 48 saat (sıcaklık · yağış ihtimali · rüzgâr km/sa)").font(.caption).foregroundColor(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(i..<min(i + 48, h.time.count)), id: \.self) { k in cell(h, k) }
                    }
                }
            }
            if let d = w.daily {
                Text("7 günlük tahmin").font(.caption).foregroundColor(.secondary)
                ForEach(0..<d.time.count, id: \.self) { k in
                    Text(dayLine(d, k)).font(.caption)
                }
            }
        }
    }
}

struct KOAirBody: View {
    let a: KOAir
    var body: some View {
        let c = a.current
        let pol: [(String, Double?)] = [("Kızılağaç", c?.alder_pollen), ("Huş", c?.birch_pollen),
                                        ("Çim", c?.grass_pollen), ("Pelin", c?.mugwort_pollen),
                                        ("Zeytin", c?.olive_pollen), ("Ambrozya", c?.ragweed_pollen)]
        let has = pol.contains { $0.1 != nil }
        let eu = KOFmt.val(c?.european_aqi, 0, "") + KOAirCat.text(c?.european_aqi)
        VStack(alignment: .leading, spacing: 6) {
            KORow("Avrupa AQI", eu)
            KORow("ABD AQI", KOFmt.val(c?.us_aqi, 0, ""))
            KORow("PM2.5", KOFmt.val(c?.pm2_5, 1, "µg/m³"))
            KORow("PM10", KOFmt.val(c?.pm10, 1, "µg/m³"))
            KORow("NO₂", KOFmt.val(c?.nitrogen_dioxide, 1, "µg/m³"))
            KORow("O₃", KOFmt.val(c?.ozone, 1, "µg/m³"))
            KORow("SO₂", KOFmt.val(c?.sulphur_dioxide, 1, "µg/m³"))
            KORow("CO", KOFmt.val(c?.carbon_monoxide, 0, "µg/m³"))
            if has {
                ForEach(0..<pol.count, id: \.self) { i in
                    if let v = pol[i].1 { KORow("Polen: " + pol[i].0, KOFmt.val(v, 0, "tane/m³")) }
                }
            } else {
                KORow("Polen", "veri yok (bu bölge için kaynak yok)")
            }
        }
    }
}

struct KOElevBody: View {
    let e: KOElev

    private func slopeText(_ p: KOElevPt) -> String {
        let d = String(format: "%+.0f", p.diff)
        let s = String(format: "%.1f", abs(p.pct))
        let g = String(format: "%.1f", abs(p.deg))
        return "\(d) m · eğim %\(s) (\(g)°)"
    }

    var body: some View {
        let all = e.ring.map { $0.elev }
        let avg = all.reduce(0, +) / Double(max(1, all.count))
        let lo = all.min() ?? e.center
        let hi = all.max() ?? e.center
        let top = e.ring.max(by: { abs($0.pct) < abs($1.pct) })
        VStack(alignment: .leading, spacing: 6) {
            Text(KOFmt.val(e.center, 0, "m")).font(.title3).bold()
            KORow("Çevre ortalaması (1 km)", KOFmt.val(avg, 0, "m"))
            KORow("Çevre aralığı", KOFmt.val(lo, 0, "m") + " – " + KOFmt.val(hi, 0, "m"))
            if let t = top { KORow("En dik yön: " + t.dir + " (hesaplandı)", slopeText(t)) }
            Text("8 yönde 1 km örnek").font(.caption).foregroundColor(.secondary)
            ForEach(e.ring) { p in KORow(p.dir + " · " + KOFmt.val(p.elev, 0, "m"), slopeText(p)) }
        }
    }
}

struct KOQuakeBody: View {
    let s: KOQuakeSet

    private func line(_ q: KOQuake) -> String {
        let mg = String(format: "%.1f", q.mag)
        let ds = KOGeo.fmtDist(q.dist)
        let dr = KOGeo.dirName(q.bearing)
        let dp = KOFmt.val(q.depth, 0, "km")
        return "M\(mg) · \(ds) \(dr) · derinlik \(dp) · \(KOFmt.ago(q.time)) · \(q.src)"
    }

    var body: some View {
        let all = s.all
        let big = all.max(by: { $0.mag < $1.mag })
        let near = all.min(by: { $0.dist < $1.dist })
        VStack(alignment: .leading, spacing: 6) {
            KORow("USGS", s.usgsErr.map { "veri yok (\($0))" } ?? "\(s.usgs.count) deprem")
            KORow("AFAD", s.afadErr.map { "veri yok (\($0))" } ?? "\(s.afad.count) deprem")
            if all.isEmpty && s.usgsErr == nil && s.afadErr == nil {
                Text("Son 30 günde 300 km içinde M2.5+ kayıt yok.").font(.footnote)
            }
            if let b = big { KORow("En büyük", line(b)) }
            if let n = near { KORow("En yakın", line(n)) }
            ForEach(Array(all.prefix(15))) { q in
                VStack(alignment: .leading, spacing: 0) {
                    Text(line(q)).font(.caption)
                    if !q.place.isEmpty { Text(q.place).font(.caption2).foregroundColor(.secondary) }
                }
            }
        }
    }
}

// MARK: - Ana pano
struct KOView: View {
    @State private var text = ""
    @State private var coord: KOCoord?
    @State private var err: String?
    @State private var stamp: Date?
    @AppStorage("koLast") private var last = ""
    @StateObject private var ad = KOCardModel<KOAddress>()
    @StateObject private var wx = KOCardModel<KOWeather>()
    @StateObject private var aq = KOCardModel<KOAir>()
    @StateObject private var el = KOCardModel<KOElev>()
    @StateObject private var eq = KOCardModel<KOQuakeSet>()

    private func apply() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        guard let c = KOCoord.parse(text) else {
            err = "koordinat anlaşılamadı (örn. 41.0082, 28.9784 · 41°00′29″N 28°58′40″E · harita linki)"
            return
        }
        coord = c
        err = nil
        last = text
        refresh()
    }

    private func refresh() {
        guard let c = coord else { return }
        ad.load { try await KOLoaders.address(c) }
        wx.load { try await KOLoaders.weather(c) }
        aq.load { try await KOLoaders.air(c) }
        el.load { try await KOLoaders.elevation(c) }
        eq.load { try await KOLoaders.quakes(c) }
        stamp = Date()
    }

    private func clear() {
        text = ""; coord = nil; err = nil; stamp = nil
        ad.reset(); wx.reset(); aq.reset(); el.reset(); eq.reset()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                TextField("enlem, boylam (veya harita linki)", text: $text)
                    .keyboardType(.numbersAndPunctuation)
                    .disableAutocorrection(true)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).stroke(Color.gray.opacity(0.5)))
                HStack(spacing: 16) {
                    Button("Yapıştır") { if let s = UIPasteboard.general.string { text = s; apply() } }
                    Button("Uygula") { apply() }
                    Button("Temizle") { clear() }
                    Spacer()
                }
                if let e = err { Text(e).font(.footnote).foregroundColor(.red) }
                if let c = coord {
                    HStack {
                        Text(KOFmt.decimal(c)).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                        Spacer()
                        Button("Yenile") { KOCache.shared.clear(); refresh() }
                    }
                    if let s = stamp {
                        Text("son güncelleme: \(KOFmt.time(s))").font(.caption2).foregroundColor(.secondary)
                    }
                    KOCard(title: "Adres / yer", icon: "mappin.and.ellipse", note: "OSM Nominatim", model: ad) { KOAddrBody(a: $0) }
                    KOCard(title: "Hava", icon: "cloud.sun", note: "Open-Meteo", model: wx) { KOWeatherBody(w: $0) }
                    KOCard(title: "Hava kalitesi", icon: "aqi.medium", note: "Open-Meteo", model: aq) { KOAirBody(a: $0) }
                    KOCard(title: "Rakım ve eğim", icon: "mountain.2", note: "Open-Meteo DEM", model: el) { KOElevBody(e: $0) }
                    KOCard(title: "Depremler", icon: "waveform.path.ecg", note: "30 gün · 300 km · M2.5+", model: eq) { KOQuakeBody(s: $0) }
                    KOConvCard(c: c)
                }
            }
            .padding(12)
        }
        .onAppear {
            if text.isEmpty && !last.isEmpty {
                text = last
                coord = KOCoord.parse(last)
            }
        }
    }
}
