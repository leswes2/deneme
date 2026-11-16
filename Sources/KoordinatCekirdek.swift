import SwiftUI
import Foundation
import CoreLocation

// MARK: - Koordinat modeli ve girdi çözümleme
struct KOCoord: Codable, Equatable, Hashable {
    var lat: Double
    var lon: Double
    var valid: Bool { lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180 }
    var cl: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
    var key: String { String(format: "%.4f,%.4f", lat, lon) }
    var latS: String { String(format: "%.5f", lat) }
    var lonS: String { String(format: "%.5f", lon) }

    static func parse(_ raw: String) -> KOCoord? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        return fromURL(t) ?? fromDMS(t) ?? fromDecimal(t)
    }

    private static func groups(_ p: String, _ s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var out = [String]()
        for i in 1..<m.numberOfRanges {
            let r = m.range(at: i)
            out.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        return out
    }

    private static func fromURL(_ s: String) -> KOCoord? {
        let low = s.lowercased()
        guard low.contains("http") || low.hasPrefix("geo:") else { return nil }
        let n = #"(-?\d+(?:\.\d+)?)"#
        let pats = ["!3d" + n + "!4d" + n,
                    "@" + n + "," + n,
                    "(?:q|ll|query|center|sll)=" + n + "(?:,|%2C)" + n,
                    "geo:" + n + "," + n]
        for p in pats {
            if let g = groups(p, s), g.count >= 2, let a = Double(g[0]), let b = Double(g[1]) {
                let c = KOCoord(lat: a, lon: b)
                if c.valid { return c }
            }
        }
        return nil
    }

    private static func fromDMS(_ s: String) -> KOCoord? {
        let letters = CharacterSet(charactersIn: "NSEWKGDBnsewkgdb")
        guard s.rangeOfCharacter(from: letters) != nil else { return nil }
        let p = #"(?<!\d)(?<!\d\s)(\d{1,3}(?:[.,]\d+)?)\s*[°º]?\s*(?:(\d{1,2}(?:[.,]\d+)?)\s*['′’]\s*)?(?:(\d{1,2}(?:[.,]\d+)?)\s*(?:["″”]|'')\s*)?([NSEWKGDBnsewkgdb])\b"#
        guard let re = try? NSRegularExpression(pattern: p) else { return nil }
        let ns = s as NSString
        var lat: Double?
        var lon: Double?
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            func g(_ i: Int) -> Double {
                let r = m.range(at: i)
                if r.location == NSNotFound { return 0 }
                return Double(ns.substring(with: r).replacingOccurrences(of: ",", with: ".")) ?? 0
            }
            let v = g(1) + g(2) / 60 + g(3) / 3600
            let h = ns.substring(with: m.range(at: 4)).uppercased()
            if "NK".contains(h) { lat = v }
            else if "SG".contains(h) { lat = -v }
            else if "ED".contains(h) { lon = v }
            else if "WB".contains(h) { lon = -v }
        }
        guard let a = lat, let b = lon else { return nil }
        let c = KOCoord(lat: a, lon: b)
        return c.valid ? c : nil
    }

    private static func fromDecimal(_ raw: String) -> KOCoord? {
        var s = raw
        let commas = s.filter { $0 == "," }.count
        let dots = s.filter { $0 == "." }.count
        if s.contains(";") || (dots == 0 && commas >= 2) {
            s = s.replacingOccurrences(of: ", ", with: " ").replacingOccurrences(of: ",", with: ".")
            s = s.replacingOccurrences(of: ";", with: " ")
        } else {
            s = s.replacingOccurrences(of: ",", with: " ")
        }
        guard let re = try? NSRegularExpression(pattern: #"-?\d+(?:\.\d+)?"#) else { return nil }
        let ns = s as NSString
        let m = re.matches(in: s, range: NSRange(location: 0, length: ns.length))
        guard m.count == 2,
              let a = Double(ns.substring(with: m[0].range)),
              let b = Double(ns.substring(with: m[1].range)) else { return nil }
        let c = KOCoord(lat: a, lon: b)
        return c.valid ? c : nil
    }
}

// MARK: - Mesafe / yön
enum KOGeo {
    static let R = 6371008.8
    static func rad(_ d: Double) -> Double { d * .pi / 180 }
    static func deg(_ r: Double) -> Double { r * 180 / .pi }

    static func dist(_ a: KOCoord, _ b: KOCoord) -> Double {
        let p1 = rad(a.lat), p2 = rad(b.lat)
        let dp = p2 - p1, dl = rad(b.lon - a.lon)
        let h = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * R * asin(min(1, sqrt(h)))
    }
    static func bearing(_ a: KOCoord, _ b: KOCoord) -> Double {
        let p1 = rad(a.lat), p2 = rad(b.lat), dl = rad(b.lon - a.lon)
        let y = sin(dl) * cos(p2)
        let x = cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl)
        return (deg(atan2(y, x)) + 360).truncatingRemainder(dividingBy: 360)
    }
    static func dest(_ a: KOCoord, bearing: Double, meters: Double) -> KOCoord {
        let d = meters / R, br = rad(bearing)
        let p1 = rad(a.lat), l1 = rad(a.lon)
        let p2 = asin(sin(p1) * cos(d) + cos(p1) * sin(d) * cos(br))
        let l2 = l1 + atan2(sin(br) * sin(d) * cos(p1), cos(d) - sin(p1) * sin(p2))
        var lo = deg(l2)
        while lo > 180 { lo -= 360 }
        while lo < -180 { lo += 360 }
        return KOCoord(lat: deg(p2), lon: lo)
    }
    static func dirName(_ d: Double) -> String {
        let n = ["K", "KD", "D", "GD", "G", "GB", "B", "KB"]
        let x = (d.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return n[Int((x + 22.5) / 45) % 8]
    }
    static func fmtDist(_ m: Double) -> String {
        m < 1000 ? "\(Int(m.rounded())) m" : String(format: "%.1f km", m / 1000)
    }
}

// MARK: - Biçimlendirme
enum KOFmt {
    static func time(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: d)
    }
    static func decimal(_ c: KOCoord) -> String { String(format: "%.6f, %.6f", c.lat, c.lon) }
    static func dms(_ v: Double, _ pos: String, _ neg: String) -> String {
        let a = abs(v)
        var d = Int(a)
        let mf = (a - Double(d)) * 60
        var m = Int(mf)
        var s = (mf - Double(m)) * 60
        if s >= 59.995 { s = 0; m += 1 }
        if m >= 60 { m = 0; d += 1 }
        return String(format: "%ld°%02ld′%05.2f″ ", d, m, s) + (v >= 0 ? pos : neg)
    }
    static func dms(_ c: KOCoord) -> String {
        dms(c.lat, "K", "G") + "  " + dms(c.lon, "D", "B")
    }
    static func val(_ v: Double?, _ d: Int = 1, _ u: String = "") -> String {
        guard let v = v, v.isFinite else { return "veri yok" }
        return String(format: "%.\(d)f", v) + (u.isEmpty ? "" : " " + u)
    }
    static func ago(_ d: Date) -> String {
        let s = Int(Date().timeIntervalSince(d))
        if s < 90 { return "az önce" }
        if s < 3600 { return "\(s / 60) dk önce" }
        if s < 86400 { return "\(s / 3600) sa önce" }
        return "\(s / 86400) gün önce"
    }
    static func day(_ s: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: String(s.prefix(10))) else { return s }
        let o = DateFormatter()
        o.locale = Locale(identifier: "tr_TR")
        o.dateFormat = "EEE d MMM"
        return o.string(from: d)
    }
}

// MARK: - Koordinat dönüşümleri (hepsi hesaplanır)
struct KOUTM {
    let zone: Int
    let band: Character
    let e: Double
    let n: Double
    var text: String { "\(zone)\(band) " + String(format: "%.0f E  %.0f N", e, n) }
}

enum KOConv {
    static func utm(_ c: KOCoord) -> KOUTM? {
        guard c.lat >= -80, c.lat <= 84 else { return nil }
        var zone = min(60, Int(floor((c.lon + 180) / 6)) + 1)
        if c.lat >= 56 && c.lat < 64 && c.lon >= 3 && c.lon < 12 { zone = 32 }
        if c.lat >= 72 && c.lat < 84 {
            if c.lon >= 0 && c.lon < 9 { zone = 31 }
            else if c.lon >= 9 && c.lon < 21 { zone = 33 }
            else if c.lon >= 21 && c.lon < 33 { zone = 35 }
            else if c.lon >= 33 && c.lon < 42 { zone = 37 }
        }
        let bands = Array("CDEFGHJKLMNPQRSTUVWX")
        let band = bands[min(19, max(0, Int(floor((c.lat + 80) / 8))))]

        let a = 6378137.0, f = 1 / 298.257223563, k0 = 0.9996
        let e2 = f * (2 - f), e4 = e2 * e2, e6 = e4 * e2
        let ep2 = e2 / (1 - e2)
        let phi = KOGeo.rad(c.lat), lam = KOGeo.rad(c.lon)
        let lam0 = KOGeo.rad(Double(zone) * 6 - 183)
        let s = sin(phi), co = cos(phi), t = tan(phi)
        let N = a / sqrt(1 - e2 * s * s)
        let T = t * t, C = ep2 * co * co, A = (lam - lam0) * co

        let m1 = (1 - e2 / 4 - 3 * e4 / 64 - 5 * e6 / 256) * phi
        let m2 = (3 * e2 / 8 + 3 * e4 / 32 + 45 * e6 / 1024) * sin(2 * phi)
        let m3 = (15 * e4 / 256 + 45 * e6 / 1024) * sin(4 * phi)
        let m4 = (35 * e6 / 3072) * sin(6 * phi)
        let M = a * (m1 - m2 + m3 - m4)

        let x1 = (1 - T + C) * pow(A, 3) / 6
        let x2 = (5 - 18 * T + T * T + 72 * C - 58 * ep2) * pow(A, 5) / 120
        let x = k0 * N * (A + x1 + x2) + 500000

        let y1 = (5 - T + 9 * C + 4 * C * C) * pow(A, 4) / 24
        let y2 = (61 - 58 * T + T * T + 600 * C - 330 * ep2) * pow(A, 6) / 720
        var y = k0 * (M + N * t * (A * A / 2 + y1 + y2))
        if c.lat < 0 { y += 10000000 }
        return KOUTM(zone: zone, band: band, e: x, n: y)
    }

    static func mgrs(_ c: KOCoord) -> String? {
        guard let u = utm(c) else { return nil }
        let sets = ["ABCDEFGH", "JKLMNPQR", "STUVWXYZ"].map { Array($0) }
        let rows = Array("ABCDEFGHJKLMNPQRSTUV")
        let e100 = Int(u.e / 100000), n100 = Int(u.n / 100000)
        let ci = e100 - 1
        guard ci >= 0, ci < 8 else { return nil }
        let col = sets[(u.zone - 1) % 3][ci]
        let ri = (n100 % 20 + (u.zone % 2 == 0 ? 5 : 0)) % 20
        let row = rows[ri]
        let ee = Int(u.e) % 100000, nn = Int(u.n) % 100000
        return "\(u.zone)\(u.band) \(col)\(row) " + String(format: "%05ld %05ld", ee, nn)
    }

    static func geohash(_ c: KOCoord, len: Int = 10) -> String {
        let b32 = Array("0123456789bcdefghjkmnpqrstuvwxyz")
        var latR = (-90.0, 90.0), lonR = (-180.0, 180.0)
        var even = true, bit = 0, ch = 0
        var out = ""
        while out.count < len {
            if even {
                let mid = (lonR.0 + lonR.1) / 2
                if c.lon >= mid { ch = ch * 2 + 1; lonR.0 = mid } else { ch = ch * 2; lonR.1 = mid }
            } else {
                let mid = (latR.0 + latR.1) / 2
                if c.lat >= mid { ch = ch * 2 + 1; latR.0 = mid } else { ch = ch * 2; latR.1 = mid }
            }
            even.toggle()
            bit += 1
            if bit == 5 { out.append(b32[ch]); bit = 0; ch = 0 }
        }
        return out
    }

    static func plusCode(_ c: KOCoord) -> String {
        let alpha = Array("23456789CFGHJMPQRVWX")
        let la = min(max(c.lat, -90), 90 - 1e-9)
        var lo = c.lon
        while lo < -180 { lo += 360 }
        while lo >= 180 { lo -= 360 }
        var latV = Int(((la + 90) * 8000).rounded(.down))
        var lonV = Int(((lo + 180) * 8000).rounded(.down))
        var latD = [Int](), lonD = [Int]()
        for _ in 0..<5 {
            latD.insert(latV % 20, at: 0); latV /= 20
            lonD.insert(lonV % 20, at: 0); lonV /= 20
        }
        var s = ""
        for i in 0..<5 {
            s.append(alpha[latD[i]])
            s.append(alpha[lonD[i]])
            if i == 3 { s.append("+") }
        }
        return s
    }

    static func maidenhead(_ c: KOCoord) -> String {
        let lo = min(max(c.lon + 180, 0), 359.999999)
        let la = min(max(c.lat + 90, 0), 179.999999)
        let up = Array("ABCDEFGHIJKLMNOPQR"), low = Array("abcdefghijklmnopqrstuvwx")
        let f1 = up[min(17, Int(lo / 20))], f2 = up[min(17, Int(la / 10))]
        let s1 = Int(lo.truncatingRemainder(dividingBy: 20) / 2)
        let s2 = Int(la.truncatingRemainder(dividingBy: 10))
        let u1 = low[min(23, Int(lo.truncatingRemainder(dividingBy: 2) * 12))]
        let u2 = low[min(23, Int(la.truncatingRemainder(dividingBy: 1) * 24))]
        return "\(f1)\(f2)\(s1)\(s2)\(u1)\(u2)"
    }

    static func rows(_ c: KOCoord) -> [(String, String)] {
        [("Ondalık", KOFmt.decimal(c)),
         ("DMS", KOFmt.dms(c)),
         ("UTM", utm(c)?.text ?? "veri yok (UTM 80°G–84°K dışında tanımsız)"),
         ("MGRS", mgrs(c) ?? "veri yok (kutup bölgesi)"),
         ("Geohash", geohash(c)),
         ("Plus Code", plusCode(c)),
         ("Maidenhead", maidenhead(c))]
    }
}

// MARK: - Önbellek (kart başına TTL, bellek + disk)
func koHash(_ s: String) -> String {
    var h: UInt64 = 5381
    for b in s.utf8 { h = (h &* 33) &+ UInt64(b) }
    return String(h, radix: 16)
}

final class KOCache {
    static let shared = KOCache()
    private var mem: [String: (Data, Date)] = [:]
    private let lock = NSLock()
    private let dir: URL

    init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("KOCache")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        if let fs = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys) {
            for f in fs {
                if let d = (try? f.resourceValues(forKeys: Set(keys)))?.contentModificationDate,
                   Date().timeIntervalSince(d) > 3 * 86400 {
                    try? FileManager.default.removeItem(at: f)
                }
            }
        }
    }
    private func file(_ k: String) -> URL { dir.appendingPathComponent(koHash(k)) }

    func get(_ k: String, ttl: TimeInterval) -> Data? {
        lock.lock(); defer { lock.unlock() }
        if let e = mem[k], Date().timeIntervalSince(e.1) < ttl { return e.0 }
        let u = file(k)
        if let at = try? FileManager.default.attributesOfItem(atPath: u.path),
           let d = at[.modificationDate] as? Date,
           Date().timeIntervalSince(d) < ttl,
           let data = try? Data(contentsOf: u) {
            mem[k] = (data, d)
            return data
        }
        return nil
    }
    func put(_ k: String, _ d: Data) {
        lock.lock(); defer { lock.unlock() }
        mem[k] = (d, Date())
        try? d.write(to: file(k), options: .atomic)
    }
    func clear() {
        lock.lock(); defer { lock.unlock() }
        mem.removeAll()
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
}

// MARK: - Ağ (yeniden deneme + hız sınırı)
enum KOError: LocalizedError {
    case http(Int), empty, decode(String), bad, api(String)
    var errorDescription: String? {
        switch self {
        case .http(let c): return c == 429 ? "çok sık istek (429)" : "sunucu hatası \(c)"
        case .empty: return "boş yanıt"
        case .decode(let s): return "çözümlenemedi: \(s)"
        case .bad: return "geçersiz adres"
        case .api(let s): return s
        }
    }
}

enum KOErr {
    static func text(_ e: Error) -> String {
        if let u = e as? URLError {
            switch u.code {
            case .notConnectedToInternet: return "internet bağlantısı yok"
            case .timedOut: return "zaman aşımı"
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed: return "sunucuya ulaşılamadı"
            default: return u.localizedDescription
            }
        }
        return e.localizedDescription
    }
}

actor KOGate {
    private var next = Date.distantPast
    private let gap: TimeInterval
    init(gap: TimeInterval) { self.gap = gap }
    func wait() async {
        let now = Date()
        let at = max(now, next)
        next = at.addingTimeInterval(gap)
        let d = at.timeIntervalSince(now)
        if d > 0 { try? await Task.sleep(nanoseconds: UInt64(d * 1_000_000_000)) }
    }
}

enum KONet {
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 20
        c.timeoutIntervalForResource = 40
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()
    static let nominatimGate = KOGate(gap: 1.1)

    static func url(_ base: String, _ q: [String: String]) -> URL? {
        guard var comp = URLComponents(string: base) else { return nil }
        comp.queryItems = q.keys.sorted().map { URLQueryItem(name: $0, value: q[$0]) }
        return comp.url
    }

    static func data(_ url: URL, ttl: TimeInterval, key: String? = nil,
                     headers: [String: String] = [:], method: String = "GET",
                     body: Data? = nil, retries: Int = 2, gate: KOGate? = nil) async throws -> Data {
        let ck = key ?? url.absoluteString
        if ttl > 0, let d = KOCache.shared.get(ck, ttl: ttl) { return d }
        var last: Error = KOError.empty
        for i in 0...retries {
            try Task.checkCancellation()
            if i > 0 {
                let ns = UInt64(pow(2.0, Double(i - 1)) * 700_000_000)
                try await Task.sleep(nanoseconds: ns)
            }
            do {
                if let g = gate { await g.wait() }
                var r = URLRequest(url: url)
                r.httpMethod = method
                r.httpBody = body
                r.setValue("DarkTools/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
                for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
                let (d, resp) = try await session.data(for: r)
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if code == 429 || code >= 500 { last = KOError.http(code); continue }
                guard (200..<300).contains(code) else {
                    if let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                       let why = o["reason"] as? String { throw KOError.api(why) }
                    throw KOError.http(code)
                }
                guard !d.isEmpty else { throw KOError.empty }
                if ttl > 0 { KOCache.shared.put(ck, d) }
                return d
            } catch {
                if error is CancellationError { throw error }
                if let u = error as? URLError, u.code == .cancelled { throw CancellationError() }
                if let e = error as? KOError {
                    switch e {
                    case .http(let c) where c < 500 && c != 429: throw e
                    case .api: throw e
                    default: break
                    }
                }
                last = error
            }
        }
        throw last
    }

    static func json<T: Decodable>(_ type: T.Type, _ url: URL, ttl: TimeInterval, key: String? = nil,
                                   headers: [String: String] = [:], gate: KOGate? = nil) async throws -> T {
        let d = try await data(url, ttl: ttl, key: key, headers: headers, gate: gate)
        do { return try JSONDecoder().decode(T.self, from: d) }
        catch { throw KOError.decode(String(String(describing: error).prefix(80))) }
    }
}

// MARK: - Kart durumu ve kart çerçevesi
enum KOLoad<T> {
    case idle, loading, ok(T, Date), fail(String)
}

final class KOCardModel<T>: ObservableObject {
    @Published var state: KOLoad<T> = .idle
    private var task: Task<Void, Never>?
    private var work: (() async throws -> T)?

    func load(_ w: @escaping () async throws -> T) {
        work = w
        reload()
    }

    func reload() {
        guard let w = work else { return }
        task?.cancel()
        state = .loading
        task = Task { [weak self] in
            do {
                let v = try await w()
                if Task.isCancelled { return }
                await MainActor.run { self?.state = .ok(v, Date()) }
            } catch is CancellationError {
            } catch {
                if Task.isCancelled { return }
                let m = KOErr.text(error)
                await MainActor.run { self?.state = .fail(m) }
            }
        }
    }

    func reset() {
        task?.cancel()
        work = nil
        state = .idle
    }
}

struct KOCard<T, V: View>: View {
    let title: String
    let icon: String
    let note: String
    @ObservedObject var model: KOCardModel<T>
    let content: (T) -> V

    init(title: String, icon: String, note: String = "", model: KOCardModel<T>,
         @ViewBuilder content: @escaping (T) -> V) {
        self.title = title
        self.icon = icon
        self.note = note
        self._model = ObservedObject(wrappedValue: model)
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                Text(title).font(.headline)
                Spacer()
                if !note.isEmpty { Text(note).font(.caption2).foregroundColor(.secondary) }
            }
            switch model.state {
            case .idle:
                Text("bekliyor").font(.footnote).foregroundColor(.secondary)
            case .loading:
                HStack { ProgressView(); Text("yükleniyor…").font(.footnote).foregroundColor(.secondary) }
            case .ok(let v, let t):
                content(v)
                Text("güncelleme: \(KOFmt.time(t))").font(.caption2).foregroundColor(.secondary)
            case .fail(let m):
                Text("veri yok (\(m))").font(.footnote).foregroundColor(.red)
                Button("Yeniden dene") { model.reload() }.font(.footnote)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.gray.opacity(0.15)))
    }
}

struct KORow: View {
    let k: String
    let v: String
    init(_ k: String, _ v: String) { self.k = k; self.v = v }
    var body: some View {
        HStack(alignment: .top) {
            Text(k).font(.caption).foregroundColor(.secondary)
            Spacer()
            Text(v).font(.footnote).multilineTextAlignment(.trailing)
        }
    }
}

struct KOConvCard: View {
    let c: KOCoord
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "arrow.left.arrow.right")
                Text("Koordinat dönüşümleri").font(.headline)
                Spacer()
                Text("hesaplandı").font(.caption2).foregroundColor(.secondary)
            }
            ForEach(KOConv.rows(c), id: \.0) { r in
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.0).font(.caption).foregroundColor(.secondary)
                    Text(r.1).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.gray.opacity(0.15)))
    }
}

// MARK: - GEOINT sekmesi (Koordinat + Posta Kodu)
struct KOGeoHub: View {
    @State private var seg = 0
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    var body: some View {
        VStack(spacing: 0) {
            Text("GEOINT").font(.headline).foregroundColor(Color(hex: accentHex)).padding(.top, 8)
            Picker("", selection: $seg) {
                Text("Koordinat").tag(0)
                Text("Posta Kodu").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12).padding(.vertical, 8)
            ZStack {
                KOView().opacity(seg == 0 ? 1 : 0).allowsHitTesting(seg == 0)
                PKView().opacity(seg == 1 ? 1 : 0).allowsHitTesting(seg == 1)
            }
        }
        .background(Color(UIColor.systemBackground).ignoresSafeArea())
    }
}
