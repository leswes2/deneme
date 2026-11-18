import Foundation

// MARK: - Durum ve kart modelleri

enum ADDurum {
    case canli
    case hesaplandi
    case yok(String)
}

struct ADSatir: Identifiable {
    let id = UUID()
    let etiket: String
    let deger: String
}

func ads(_ e: String, _ d: String) -> ADSatir {
    ADSatir(etiket: e, deger: d)
}

struct ADKart: Identifiable {
    let id = UUID()
    let baslik: String
    let ikon: String
    var durum: ADDurum
    var satirlar: [ADSatir]

    var durumMetni: String {
        switch durum {
        case .canli: return "canlı"
        case .hesaplandi: return "hesaplandı"
        case .yok(let s): return "veri yok (\(s))"
        }
    }

    var yokMu: Bool {
        if case .yok = durum { return true }
        return false
    }
}

// MARK: - Yer modeli (Nominatim sonucu)

struct ADYer: Identifiable {
    let id: String
    let osmTur: String
    let osmId: Int64
    let ad: String
    let tamAdres: String
    let lat: Double
    let lon: Double
    let sinif: String
    let tur: String
    let adresTipi: String
    let onem: Double
    let sira: Int
    let adres: [String: String]
    let ek: [String: String]
    let bbox: [Double]?   // güney, kuzey, batı, doğu
    var mesafeKm: Double? = nil

    static func sozluk(_ v: Any?) -> [String: String] {
        guard let m = v as? [String: Any] else { return [:] }
        var out: [String: String] = [:]
        for (k, x) in m {
            if let s = x as? String {
                out[k] = s
            } else if let n = x as? NSNumber {
                out[k] = n.stringValue
            }
        }
        return out
    }

    static func coz(_ d: [String: Any]) -> ADYer? {
        guard let latS = d["lat"] as? String, let lonS = d["lon"] as? String,
              let la = Double(latS), let lo = Double(lonS) else { return nil }
        let tip = (d["osm_type"] as? String) ?? "?"
        let oid = (d["osm_id"] as? NSNumber)?.int64Value ?? 0
        let tam = (d["display_name"] as? String) ?? ""
        var ad = (d["name"] as? String) ?? ""
        if ad.isEmpty {
            ad = tam.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces) ?? tam
        }
        var bb: [Double]? = nil
        if let arr = d["boundingbox"] as? [Any] {
            let v = arr.compactMap { (x: Any) -> Double? in
                if let s = x as? String { return Double(s) }
                if let n = x as? NSNumber { return n.doubleValue }
                return nil
            }
            if v.count == 4 { bb = v }
        }
        let sinif = (d["category"] as? String) ?? (d["class"] as? String) ?? ""
        let tur = (d["type"] as? String) ?? ""
        let at = (d["addresstype"] as? String) ?? ""
        let onem = (d["importance"] as? NSNumber)?.doubleValue ?? 0
        let sira = (d["place_rank"] as? NSNumber)?.intValue ?? 0
        return ADYer(id: "\(tip)\(oid)", osmTur: tip, osmId: oid, ad: ad, tamAdres: tam,
                     lat: la, lon: lo, sinif: sinif, tur: tur, adresTipi: at, onem: onem, sira: sira,
                     adres: sozluk(d["address"]), ek: sozluk(d["extratags"]), bbox: bb)
    }

    // Kapı numarası düzeyi ve bireysel iş yeri sonuçları elenir.
    var uygun: Bool {
        if adres["house_number"] != nil { return false }
        if sinif == "place" && (tur == "house" || tur == "isolated_dwelling") { return false }
        let izinli: Set<String> = ["place", "boundary", "highway", "landuse", "natural",
                                   "leisure", "railway", "public_transport", "waterway", "man_made"]
        if izinli.contains(sinif) { return true }
        if sinif == "amenity" {
            let k: Set<String> = ["school", "kindergarten", "college", "university", "hospital",
                                  "place_of_worship", "police", "fire_station", "townhall",
                                  "library", "bus_station", "community_centre", "courthouse"]
            return k.contains(tur)
        }
        if sinif == "building" {
            let k: Set<String> = ["mosque", "church", "synagogue", "school", "hospital", "public",
                                  "civic", "government", "train_station", "university",
                                  "kindergarten", "stadium"]
            return k.contains(tur)
        }
        return false
    }

    var turEtiketi: String {
        switch adresTipi {
        case "state", "province": return "İl"
        case "county", "district", "city_district": return "İlçe"
        case "city", "town", "municipality": return "Şehir/ilçe"
        case "suburb": return "Semt/mahalle"
        case "neighbourhood", "quarter": return "Mahalle"
        case "village", "hamlet": return "Köy/mahalle"
        case "road": return "Yol (" + tur + ")"
        default: break
        }
        if sinif == "boundary" || sinif == "place" {
            if let k = ek["admin_level"] {
                switch k {
                case "4": return "İl"
                case "6": return "İlçe"
                case "8": return "Belde/mahalle"
                case "9", "10": return "Mahalle"
                default: break
                }
            }
            switch tur {
            case "neighbourhood", "quarter": return "Mahalle"
            case "suburb": return "Semt/mahalle"
            case "city", "town": return "Şehir/ilçe"
            case "village", "hamlet": return "Köy/mahalle"
            case "state", "province": return "İl"
            case "county": return "İlçe"
            case "administrative": return "İdari bölge"
            default: break
            }
        }
        if sinif == "highway" { return "Yol (" + tur + ")" }
        return sinif + "/" + tur
    }

    var altBaslik: String {
        var p: [String] = [turEtiketi]
        var yer: [String] = []
        if let m = adres["suburb"] ?? adres["quarter"] ?? adres["neighbourhood"], m != ad { yer.append(m) }
        if let i = adres["county"] ?? adres["city_district"] ?? adres["town"] ?? adres["city"], i != ad, !yer.contains(i) { yer.append(i) }
        if let il = adres["province"] ?? adres["state"], il != ad, !yer.contains(il) { yer.append(il) }
        if !yer.isEmpty { p.append(yer.joined(separator: ", ")) }
        return p.joined(separator: " · ")
    }

    var osmBaglanti: String {
        "https://www.openstreetmap.org/\(osmTur)/\(osmId)"
    }
}

// MARK: - Gerçek formüllerle hesaplamalar

enum ADHesap {

    static func fmt(_ v: Double, _ n: Int) -> String {
        String(format: "%.\(n)f", v)
    }

    static func haversineKm(_ la1: Double, _ lo1: Double, _ la2: Double, _ lo2: Double) -> Double {
        let r = 6371.0088
        let p1 = la1 * .pi / 180
        let p2 = la2 * .pi / 180
        let dp = (la2 - la1) * .pi / 180
        let dl = (lo2 - lo1) * .pi / 180
        let a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * r * asin(min(1, sqrt(a)))
    }

    // b = [güney, kuzey, batı, doğu]
    static func bboxAlanKm2(_ b: [Double]) -> Double {
        guard b.count == 4 else { return 0 }
        let ort = (b[0] + b[1]) / 2
        let yuk = haversineKm(b[0], b[2], b[1], b[2])
        let gen = haversineKm(ort, b[2], ort, b[3])
        return yuk * gen
    }

    static func icinde(_ lat: Double, _ lon: Double, _ b: [Double]) -> Bool {
        guard b.count == 4 else { return false }
        let pay = 0.002
        return lat >= b[0] - pay && lat <= b[1] + pay && lon >= b[2] - pay && lon <= b[3] + pay
    }

    static func dms(_ v: Double, _ pozitif: String, _ negatif: String) -> String {
        let h = v >= 0 ? pozitif : negatif
        let a = abs(v)
        let d = Int(a)
        let mf = (a - Double(d)) * 60
        let m = Int(mf)
        let s = (mf - Double(m)) * 60
        return "\(d)° \(m)′ " + fmt(s, 2) + "″ " + h
    }

    static func utm(lat: Double, lon: Double) -> String {
        if lat < -80 || lat > 84 { return "UTM kapsamı dışında" }
        let a = 6378137.0
        let f = 1.0 / 298.257223563
        let k0 = 0.9996
        let e2 = f * (2 - f)
        let e4 = e2 * e2
        let e6 = e4 * e2
        let ep2 = e2 / (1 - e2)
        let bolge = min(60, max(1, Int(floor((lon + 180) / 6)) + 1))
        let lon0 = Double(bolge - 1) * 6 - 180 + 3
        let phi = lat * .pi / 180
        let lam = (lon - lon0) * .pi / 180
        let sinP = sin(phi)
        let cosP = cos(phi)
        let tanP = tan(phi)
        let n = a / sqrt(1 - e2 * sinP * sinP)
        let t = tanP * tanP
        let c = ep2 * cosP * cosP
        let aa = cosP * lam
        let m1: Double = (1 - e2 / 4 - 3 * e4 / 64 - 5 * e6 / 256) * phi
        let m2: Double = (3 * e2 / 8 + 3 * e4 / 32 + 45 * e6 / 1024) * sin(2 * phi)
        let m3: Double = (15 * e4 / 256 + 45 * e6 / 1024) * sin(4 * phi)
        let m4: Double = (35 * e6 / 3072) * sin(6 * phi)
        let m = a * (m1 - m2 + m3 - m4)
        let x1: Double = aa + (1 - t + c) * pow(aa, 3) / 6
        let x2: Double = (5 - 18 * t + t * t + 72 * c - 58 * ep2) * pow(aa, 5) / 120
        let dogu = k0 * n * (x1 + x2) + 500000
        let y1: Double = aa * aa / 2
        let y2: Double = (5 - t + 9 * c + 4 * c * c) * pow(aa, 4) / 24
        let y3: Double = (61 - 58 * t + t * t + 600 * c - 330 * ep2) * pow(aa, 6) / 720
        var kuzey = k0 * (m + n * tanP * (y1 + y2 + y3))
        if lat < 0 { kuzey += 10000000 }
        let bantlar = Array("CDEFGHJKLMNPQRSTUVWX")
        let bi = min(19, max(0, Int(floor((lat + 80) / 8))))
        return "\(bolge)\(bantlar[bi])  \(Int(dogu.rounded())) mE  \(Int(kuzey.rounded())) mN"
    }

    static func geohash(lat: Double, lon: Double, hane: Int = 9) -> String {
        let b32 = Array("0123456789bcdefghjkmnpqrstuvwxyz")
        var latA = -90.0, latB = 90.0
        var lonA = -180.0, lonB = 180.0
        var out = ""
        var bit = 0
        var ch = 0
        var boylamSirasi = true
        while out.count < hane {
            if boylamSirasi {
                let mid = (lonA + lonB) / 2
                if lon >= mid { ch = ch * 2 + 1; lonA = mid } else { ch = ch * 2; lonB = mid }
            } else {
                let mid = (latA + latB) / 2
                if lat >= mid { ch = ch * 2 + 1; latA = mid } else { ch = ch * 2; latB = mid }
            }
            boylamSirasi.toggle()
            bit += 1
            if bit == 5 {
                out.append(b32[ch])
                bit = 0
                ch = 0
            }
        }
        return out
    }

    static func plusCode(lat: Double, lon: Double) -> String {
        let alfabe = Array("23456789CFGHJMPQRVWX")
        var la = Int(floor((min(max(lat, -90), 89.999999) + 90) * 8000))
        var lo = Int(floor((min(max(lon, -180), 179.999999) + 180) * 8000))
        var laH = [Int]()
        var loH = [Int]()
        for _ in 0..<5 {
            laH.insert(la % 20, at: 0)
            la /= 20
            loH.insert(lo % 20, at: 0)
            lo /= 20
        }
        var kod = ""
        for i in 0..<5 {
            kod.append(alfabe[laH[i]])
            kod.append(alfabe[loH[i]])
        }
        return String(kod.prefix(8)) + "+" + String(kod.suffix(2))
    }

    // NOAA güneş algoritması
    static func gunes(lat: Double, lon: Double, tarih: Date, ofset: Int) -> (dogus: Date?, batis: Date?) {
        var takvim = Calendar(identifier: .gregorian)
        takvim.timeZone = TimeZone(secondsFromGMT: 0) ?? TimeZone.current
        let gun0 = takvim.startOfDay(for: tarih.addingTimeInterval(Double(ofset)))
        let jd0 = gun0.timeIntervalSince1970 / 86400.0 + 2440587.5
        let rad = Double.pi / 180.0

        func olay(_ dogus: Bool) -> Date? {
            var dk: Double = (dogus ? 360.0 : 1080.0) - 4.0 * lon
            for _ in 0..<4 {
                let jc: Double = (jd0 + dk / 1440.0 - 2451545.0) / 36525.0
                let l0: Double = (280.46646 + jc * (36000.76983 + jc * 0.0003032)).truncatingRemainder(dividingBy: 360.0)
                let m: Double = 357.52911 + jc * (35999.05029 - 0.0001537 * jc)
                let e: Double = 0.016708634 - jc * (0.000042037 + 0.0000001267 * jc)
                let mr = m * rad
                let c1: Double = sin(mr) * (1.914602 - jc * (0.004817 + 0.000014 * jc))
                let c2: Double = sin(2 * mr) * (0.019993 - 0.000101 * jc) + sin(3 * mr) * 0.000289
                let gercekBoylam = l0 + c1 + c2
                let omega: Double = 125.04 - 1934.136 * jc
                let lambda: Double = gercekBoylam - 0.00569 - 0.00478 * sin(omega * rad)
                let sn: Double = 21.448 - jc * (46.815 + jc * (0.00059 - jc * 0.001813))
                let eps0: Double = 23.0 + (26.0 + sn / 60.0) / 60.0
                let eps: Double = eps0 + 0.00256 * cos(omega * rad)
                let dec: Double = asin(sin(eps * rad) * sin(lambda * rad))
                let yy0 = tan(eps * rad / 2)
                let y = yy0 * yy0
                let l0r = l0 * rad
                let t1: Double = y * sin(2 * l0r) - 2 * e * sin(mr)
                let t2: Double = 4 * e * y * sin(mr) * cos(2 * l0r)
                let t3: Double = 0.5 * y * y * sin(4 * l0r) + 1.25 * e * e * sin(2 * mr)
                let eqt: Double = 4.0 * (t1 + t2 - t3) / rad
                let latr = lat * rad
                let cosH: Double = cos(90.833 * rad) / (cos(latr) * cos(dec)) - tan(latr) * tan(dec)
                if cosH > 1 || cosH < -1 { return nil }
                let ha = acos(cosH) / rad
                let h = dogus ? ha : -ha
                dk = 720.0 - 4.0 * (lon + h) - eqt
            }
            return gun0.addingTimeInterval(dk * 60.0)
        }
        return (olay(true), olay(false))
    }

    static func saat(_ d: Date, ofset: Int) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: ofset)
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    static func ofsetMetni(_ o: Int) -> String {
        let isaret = o >= 0 ? "+" : "-"
        let a = abs(o)
        return isaret + String(format: "%02ld:%02ld", a / 3600, (a % 3600) / 60)
    }

    // "İnönü Mah. 410. Sk." gibi yazımlar için arama varyantları
    static func varyantlar(_ ham: String) -> [String] {
        let temiz = ham.trimmingCharacters(in: .whitespacesAndNewlines)
        if temiz.isEmpty { return [] }
        let tr = Locale(identifier: "tr_TR")
        let kisaltma: [(String, String)] = [
            ("mah.", "Mahallesi"), ("mah", "Mahallesi"),
            ("sk.", "Sokak"), ("sok.", "Sokak"), ("sk", "Sokak"), ("sok", "Sokak"),
            ("cd.", "Caddesi"), ("cad.", "Caddesi"), ("cd", "Caddesi"), ("cad", "Caddesi"),
            ("bulv.", "Bulvarı"), ("blv.", "Bulvarı"), ("blv", "Bulvarı")
        ]
        let parcalar = temiz.split(separator: " ").map { String($0) }
        let genis: [String] = parcalar.map { (p: String) -> String in
            let k = p.lowercased(with: tr)
            for (a, b) in kisaltma where k == a { return b }
            return p
        }
        var liste: [String] = [temiz, genis.joined(separator: " ")]
        let noktasiz: [String] = genis.map { (p: String) -> String in
            if p.hasSuffix("."), Int(p.dropLast()) != nil { return String(p.dropLast()) }
            return p
        }
        liste.append(noktasiz.joined(separator: " "))
        let soy: Set<String> = ["mahallesi", "mahalle", "sokak", "sokağı", "caddesi", "cadde", "bulvarı", "bulvar"]
        let cekirdek = noktasiz.filter { !soy.contains($0.lowercased(with: tr)) }
        if !cekirdek.isEmpty { liste.append(cekirdek.joined(separator: " ")) }
        var gorulen = Set<String>()
        var out: [String] = []
        for s in liste where !s.isEmpty && !gorulen.contains(s) {
            gorulen.insert(s)
            out.append(s)
        }
        return out
    }
}
