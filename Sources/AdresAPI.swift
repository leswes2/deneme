import Foundation

enum ADHata: LocalizedError {
    case ag(String)
    case bicim

    var errorDescription: String? {
        switch self {
        case .ag(let s): return s
        case .bicim: return "yanıt biçimi beklenmedik"
        }
    }
}

// Nominatim: saniyede en fazla 1 istek
actor ADLimiter {
    private var siradaki = Date.distantPast
    func bekle() async {
        let simdi = Date()
        let hedef = max(simdi, siradaki)
        siradaki = hedef.addingTimeInterval(1.1)
        let fark = hedef.timeIntervalSince(simdi)
        if fark > 0 {
            try? await Task.sleep(nanoseconds: UInt64(fark * 1_000_000_000))
        }
    }
}

enum ADAPI {
    private static let ua = "DarkTools-Adres/1.0 (iOS; kisisel kullanim)"
    private static let limit = ADLimiter()

    private static let izinliKarakter: CharacterSet = {
        var c = CharacterSet.alphanumerics
        c.insert(charactersIn: "-._~")
        return c
    }()

    // MARK: Ağ yardımcıları

    static func kodla(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: izinliKarakter) ?? ""
    }

    static func adresUrl(_ taban: String, _ q: [String: String]) -> URL? {
        let govde = q.keys.sorted().map { (k: String) -> String in
            kodla(k) + "=" + kodla(q[k] ?? "")
        }.joined(separator: "&")
        return URL(string: taban + "?" + govde)
    }

    static func jsonAl(_ url: URL, sinirla: Bool = false) async throws -> Any {
        var deneme = 0
        while true {
            if sinirla { await limit.bekle() }
            var r = URLRequest(url: url)
            r.timeoutInterval = 25
            r.setValue(ua, forHTTPHeaderField: "User-Agent")
            r.setValue("tr", forHTTPHeaderField: "Accept-Language")
            let (veri, yanit) = try await URLSession.shared.data(for: r)
            if let h = yanit as? HTTPURLResponse {
                if (h.statusCode == 429 || h.statusCode == 503) && deneme < 2 {
                    deneme += 1
                    try? await Task.sleep(nanoseconds: UInt64(deneme) * 2_000_000_000)
                    continue
                }
                if !(200..<300).contains(h.statusCode) {
                    throw ADHata.ag("HTTP \(h.statusCode)")
                }
            }
            return try JSONSerialization.jsonObject(with: veri)
        }
    }

    static func overpass(_ sorgu: String) async throws -> [String: Any] {
        let uclar = ["https://overpass-api.de/api/interpreter",
                     "https://overpass.kumi.systems/api/interpreter"]
        var son: Error = ADHata.bicim
        for adres in uclar {
            guard let u = URL(string: adres) else { continue }
            var r = URLRequest(url: u)
            r.httpMethod = "POST"
            r.timeoutInterval = 45
            r.setValue(ua, forHTTPHeaderField: "User-Agent")
            r.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
            let enc = sorgu.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            r.httpBody = ("data=" + enc).data(using: .utf8)
            do {
                let (veri, yanit) = try await URLSession.shared.data(for: r)
                if let h = yanit as? HTTPURLResponse, !(200..<300).contains(h.statusCode) {
                    throw ADHata.ag("Overpass HTTP \(h.statusCode)")
                }
                guard let j = try JSONSerialization.jsonObject(with: veri) as? [String: Any] else {
                    throw ADHata.bicim
                }
                if let rm = j["remark"] as? String {
                    let k = rm.lowercased()
                    if k.contains("error") || k.contains("timed out") || k.contains("out of memory") {
                        throw ADHata.ag("Overpass: " + rm)
                    }
                }
                return j
            } catch {
                son = error
            }
        }
        throw son
    }

    static func hataMetni(_ e: Error) -> String {
        if let u = e as? URLError {
            switch u.code {
            case .notConnectedToInternet: return "internet yok"
            case .timedOut: return "zaman aşımı"
            default: return u.localizedDescription
            }
        }
        return e.localizedDescription
    }

    // MARK: Nominatim (bölge ve yer arama)

    static func nominatim(_ q: String, bbox: [Double]?, limit lim: Int) async throws -> [ADYer] {
        var p: [String: String] = [
            "q": q, "format": "jsonv2", "addressdetails": "1", "extratags": "1",
            "limit": String(lim), "accept-language": "tr", "countrycodes": "tr", "dedupe": "1"
        ]
        if let b = bbox, b.count == 4 {
            p["viewbox"] = "\(b[2]),\(b[1]),\(b[3]),\(b[0])"
            p["bounded"] = "1"
        }
        guard let u = adresUrl("https://nominatim.openstreetmap.org/search", p) else { throw ADHata.bicim }
        let j = try await jsonAl(u, sinirla: true)
        guard let dizi = j as? [[String: Any]] else { throw ADHata.bicim }
        return dizi.compactMap { ADYer.coz($0) }
    }

    // İl veya ilçe adı -> bölge adayları
    static func bolgeAra(_ ad: String) async throws -> [ADYer] {
        var sonuc: [ADYer] = []
        var gorulen = Set<String>()
        for v in ADHesap.varyantlar(ad).prefix(2) {
            let r = try await nominatim(v, bbox: nil, limit: 10)
            for y in r where !gorulen.contains(y.id) && (y.sinif == "boundary" || y.sinif == "place") && y.uygun {
                gorulen.insert(y.id)
                sonuc.append(y)
            }
            if !sonuc.isEmpty { break }
        }
        sonuc.sort { $0.onem > $1.onem }
        return sonuc
    }

    // Seçili bölge içinde mahalle / sokak / adres arama
    static func yerAra(_ q: String, bolge: ADYer) async throws -> [ADYer] {
        var toplam: [ADYer] = []
        var gorulen = Set<String>()
        var sonHata: Error? = nil
        for v in ADHesap.varyantlar(q) {
            do {
                let sorgu = bolge.bbox == nil ? v + ", " + bolge.ad : v
                let r = try await nominatim(sorgu, bbox: bolge.bbox, limit: 20)
                for var y in r where y.uygun && !gorulen.contains(y.id) {
                    gorulen.insert(y.id)
                    y.mesafeKm = ADHesap.haversineKm(bolge.lat, bolge.lon, y.lat, y.lon)
                    toplam.append(y)
                }
            } catch {
                sonHata = error
            }
            if toplam.count >= 8 { break }
        }
        // Yedek: kutusuz arama, sonuçları bölge kutusuna göre süz
        if toplam.isEmpty, let bb = bolge.bbox {
            for v in ADHesap.varyantlar(q).prefix(2) {
                do {
                    let r = try await nominatim(v + ", " + bolge.ad, bbox: nil, limit: 20)
                    for var y in r where y.uygun && !gorulen.contains(y.id) && ADHesap.icinde(y.lat, y.lon, bb) {
                        gorulen.insert(y.id)
                        y.mesafeKm = ADHesap.haversineKm(bolge.lat, bolge.lon, y.lat, y.lon)
                        toplam.append(y)
                    }
                } catch {
                    sonHata = error
                }
                if !toplam.isEmpty { break }
            }
        }
        if toplam.isEmpty, let h = sonHata { throw h }
        return toplam
    }

    // MARK: Ayrıntı kartları

    static func detayYukle(_ y: ADYer, bolge: ADYer?) async -> [ADKart] {
        async let hava = havaKarti(y)
        async let kalite = havaKalitesiKarti(y)
        async let wd = wikidataKarti(y)
        async let cevre = cevreKartlari(y)
        let h = await hava
        let k = await kalite
        let w = await wd
        let c = await cevre
        var out: [ADKart] = [kartAdres(y), kartKonum(y, bolge: bolge), kartOSM(y), w]
        out.append(contentsOf: c)
        out.append(h.kart)
        out.append(k)
        out.append(kartGunes(y, ofset: h.ofset))
        return out
    }

    static func kartAdres(_ y: ADYer) -> ADKart {
        var s: [ADSatir] = []
        let sirali: [(String, String)] = [
            ("country", "Ülke"), ("country_code", "Ülke kodu"), ("ISO3166-2-lvl4", "ISO il kodu"),
            ("state", "İl (state)"), ("province", "İl (province)"), ("county", "İlçe (county)"),
            ("city", "Şehir"), ("town", "Kasaba/ilçe"), ("municipality", "Belediye"),
            ("village", "Köy"), ("city_district", "Bölge/ilçe"), ("district", "Bölge"),
            ("suburb", "Semt"), ("quarter", "Mahalle (quarter)"), ("neighbourhood", "Mahalle"),
            ("road", "Cadde/sokak"), ("postcode", "Posta kodu")
        ]
        var kullanilan = Set<String>()
        for (k, e) in sirali {
            if let v = y.adres[k] {
                s.append(ads(e, v))
                kullanilan.insert(k)
            }
        }
        if y.adres["postcode"] == nil {
            s.append(ads("Posta kodu", "veri yok (OSM kaydında posta kodu etiketi yok)"))
        }
        for k in y.adres.keys.sorted() where !kullanilan.contains(k) {
            s.append(ads(k, y.adres[k] ?? ""))
        }
        var h: [String] = []
        func ekle(_ v: String?) {
            if let v = v, !v.isEmpty, h.last != v { h.append(v) }
        }
        ekle(y.adres["country"])
        ekle(y.adres["province"] ?? y.adres["state"])
        ekle(y.adres["county"] ?? y.adres["city_district"] ?? y.adres["town"] ?? y.adres["city"])
        ekle(y.adres["suburb"] ?? y.adres["quarter"] ?? y.adres["neighbourhood"])
        ekle(y.adres["road"])
        s.insert(ads("Hiyerarşi", h.isEmpty ? "veri yok (adres bileşeni dönmedi)" : h.joined(separator: " > ")), at: 0)
        s.insert(ads("Tam adres", y.tamAdres.isEmpty ? "veri yok" : y.tamAdres), at: 0)
        return ADKart(baslik: "Adres bileşenleri ve hiyerarşi", ikon: "mappin.and.ellipse", durum: .canli, satirlar: s)
    }

    static func kartKonum(_ y: ADYer, bolge: ADYer?) -> ADKart {
        var s: [ADSatir] = []
        s.append(ads("Enlem, boylam", ADHesap.fmt(y.lat, 6) + ", " + ADHesap.fmt(y.lon, 6)))
        s.append(ads("DMS", ADHesap.dms(y.lat, "K", "G") + "   " + ADHesap.dms(y.lon, "D", "B")))
        if let b = y.bbox, b.count == 4 {
            s.append(ads("Sınır kutusu (G | K | B | D)", b.map { ADHesap.fmt($0, 5) }.joined(separator: " | ")))
            s.append(ads("Sınır kutusu alanı", "≈ " + ADHesap.fmt(ADHesap.bboxAlanKm2(b), 2) + " km²"))
        } else {
            s.append(ads("Sınır kutusu", "veri yok (kayıtta bbox yok)"))
        }
        s.append(ads("UTM (WGS84)", ADHesap.utm(lat: y.lat, lon: y.lon)))
        s.append(ads("Geohash (9)", ADHesap.geohash(lat: y.lat, lon: y.lon)))
        s.append(ads("Plus Code", ADHesap.plusCode(lat: y.lat, lon: y.lon)))
        if let bo = bolge {
            s.append(ads("Seçili bölge merkezine mesafe", ADHesap.fmt(ADHesap.haversineKm(bo.lat, bo.lon, y.lat, y.lon), 2) + " km"))
        }
        return ADKart(baslik: "Konum (koordinat sistemleri)", ikon: "location", durum: .hesaplandi, satirlar: s)
    }

    static func kartOSM(_ y: ADYer) -> ADKart {
        var s: [ADSatir] = []
        s.append(ads("OSM nesnesi", "\(y.osmTur) \(y.osmId)"))
        s.append(ads("Bağlantı", y.osmBaglanti))
        s.append(ads("Sınıf / tür", y.sinif + " / " + y.tur))
        if !y.adresTipi.isEmpty { s.append(ads("Adres tipi", y.adresTipi)) }
        s.append(ads("Önem puanı", ADHesap.fmt(y.onem, 3)))
        s.append(ads("Yer sırası (place_rank)", String(y.sira)))
        let yasak = ["phone", "email", "fax", "contact", "website", "opening_hours"]
        for k in y.ek.keys.sorted() {
            let kk = k.lowercased()
            if yasak.contains(where: { kk.contains($0) }) { continue }
            s.append(ads(k, y.ek[k] ?? ""))
        }
        if y.ek.isEmpty {
            s.append(ads("Ek etiketler", "veri yok (OSM kaydında ek etiket yok)"))
        }
        return ADKart(baslik: "OpenStreetMap kaydı", ikon: "doc.text", durum: .canli, satirlar: s)
    }

    static func kartGunes(_ y: ADYer, ofset: Int?) -> ADKart {
        let o = ofset ?? 0
        let g = ADHesap.gunes(lat: y.lat, lon: y.lon, tarih: Date(), ofset: o)
        guard let d = g.dogus, let b = g.batis else {
            return ADKart(baslik: "Güneş", ikon: "sun.max", durum: .yok("bu enlemde bugün doğuş/batış oluşmuyor"), satirlar: [])
        }
        let dilim = ofset == nil ? "UTC" : "yerel, UTC" + ADHesap.ofsetMetni(o)
        let sure = b.timeIntervalSince(d)
        let sa = Int(sure) / 3600
        let dk = (Int(sure) % 3600) / 60
        let s: [ADSatir] = [
            ads("Gün doğumu (" + dilim + ")", ADHesap.saat(d, ofset: o)),
            ads("Gün batımı (" + dilim + ")", ADHesap.saat(b, ofset: o)),
            ads("Gündüz süresi", "\(sa) sa \(dk) dk")
        ]
        return ADKart(baslik: "Güneş (NOAA algoritması)", ikon: "sun.max", durum: .hesaplandi, satirlar: s)
    }

    // MARK: Open-Meteo

    static func sayiMetin(_ v: Any?, _ birim: String, _ n: Int = 1) -> String {
        guard let x = v as? NSNumber else { return "veri yok (kaynak değer döndürmedi)" }
        return ADHesap.fmt(x.doubleValue, n) + (birim.isEmpty ? "" : " " + birim)
    }

    static func yonAdi(_ d: Double) -> String {
        let ad = ["K", "KD", "D", "GD", "G", "GB", "B", "KB"]
        let norm = (d.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return ad[Int((norm / 45).rounded()) % 8]
    }

    static func aqiSeviye(_ a: Double) -> String {
        if a <= 20 { return "iyi" }
        if a <= 40 { return "makul" }
        if a <= 60 { return "orta" }
        if a <= 80 { return "kötü" }
        if a <= 100 { return "çok kötü" }
        return "aşırı kötü"
    }

    static func havaKarti(_ y: ADYer) async -> (kart: ADKart, ofset: Int?) {
        do {
            let p: [String: String] = [
                "latitude": String(y.lat), "longitude": String(y.lon), "timezone": "auto",
                "current": "temperature_2m,relative_humidity_2m,apparent_temperature,precipitation,cloud_cover,surface_pressure,wind_speed_10m,wind_direction_10m"
            ]
            guard let u = adresUrl("https://api.open-meteo.com/v1/forecast", p) else { throw ADHata.bicim }
            let j = try await jsonAl(u)
            guard let k = j as? [String: Any], let c = k["current"] as? [String: Any] else { throw ADHata.bicim }
            let ofset = (k["utc_offset_seconds"] as? NSNumber)?.intValue
            var s: [ADSatir] = []
            s.append(ads("Rakım (Open-Meteo yükseklik modeli)", sayiMetin(k["elevation"], "m", 0)))
            s.append(ads("Saat dilimi", (k["timezone"] as? String) ?? "veri yok"))
            s.append(ads("Ölçüm zamanı (yerel)", (c["time"] as? String) ?? "veri yok"))
            s.append(ads("Sıcaklık", sayiMetin(c["temperature_2m"], "°C")))
            s.append(ads("Hissedilen", sayiMetin(c["apparent_temperature"], "°C")))
            s.append(ads("Nem", sayiMetin(c["relative_humidity_2m"], "%", 0)))
            s.append(ads("Yağış", sayiMetin(c["precipitation"], "mm")))
            s.append(ads("Bulutluluk", sayiMetin(c["cloud_cover"], "%", 0)))
            s.append(ads("Basınç", sayiMetin(c["surface_pressure"], "hPa", 0)))
            s.append(ads("Rüzgâr hızı", sayiMetin(c["wind_speed_10m"], "km/sa")))
            var yon = sayiMetin(c["wind_direction_10m"], "°", 0)
            if let d = (c["wind_direction_10m"] as? NSNumber)?.doubleValue { yon += " (" + yonAdi(d) + ")" }
            s.append(ads("Rüzgâr yönü", yon))
            return (ADKart(baslik: "Anlık hava ve rakım", ikon: "cloud.sun", durum: .canli, satirlar: s), ofset)
        } catch {
            return (ADKart(baslik: "Anlık hava ve rakım", ikon: "cloud.sun", durum: .yok(hataMetni(error)), satirlar: []), nil)
        }
    }

    static func havaKalitesiKarti(_ y: ADYer) async -> ADKart {
        do {
            let p: [String: String] = [
                "latitude": String(y.lat), "longitude": String(y.lon), "timezone": "auto",
                "current": "european_aqi,pm10,pm2_5,nitrogen_dioxide,ozone,sulphur_dioxide,carbon_monoxide"
            ]
            guard let u = adresUrl("https://air-quality-api.open-meteo.com/v1/air-quality", p) else { throw ADHata.bicim }
            let j = try await jsonAl(u)
            guard let k = j as? [String: Any], let c = k["current"] as? [String: Any] else { throw ADHata.bicim }
            var aqi = sayiMetin(c["european_aqi"], "", 0)
            if let a = (c["european_aqi"] as? NSNumber)?.doubleValue { aqi += " (" + aqiSeviye(a) + ")" }
            let s: [ADSatir] = [
                ads("Avrupa hava kalitesi indeksi", aqi),
                ads("PM10", sayiMetin(c["pm10"], "µg/m³")),
                ads("PM2.5", sayiMetin(c["pm2_5"], "µg/m³")),
                ads("NO₂", sayiMetin(c["nitrogen_dioxide"], "µg/m³")),
                ads("O₃", sayiMetin(c["ozone"], "µg/m³")),
                ads("SO₂", sayiMetin(c["sulphur_dioxide"], "µg/m³")),
                ads("CO", sayiMetin(c["carbon_monoxide"], "µg/m³", 0))
            ]
            return ADKart(baslik: "Hava kalitesi (model)", ikon: "wind", durum: .canli, satirlar: s)
        } catch {
            return ADKart(baslik: "Hava kalitesi (model)", ikon: "wind", durum: .yok(hataMetni(error)), satirlar: [])
        }
    }

    // MARK: Wikidata

    private struct Talep {
        let deger: String
        let birim: String?
        let zaman: String?
    }

    private static func dilDeger(_ v: Any?, _ diller: [String]) -> String? {
        guard let m = v as? [String: Any] else { return nil }
        for d in diller {
            if let x = m[d] as? [String: Any], let s = x["value"] as? String { return s }
        }
        return nil
    }

    private static func talep(_ claims: [String: Any], _ pk: String) -> Talep? {
        guard let liste = claims[pk] as? [[String: Any]], !liste.isEmpty else { return nil }
        var secilen: [String: Any]? = nil
        var enZaman = ""
        for st in liste {
            var z = ""
            if let q = st["qualifiers"] as? [String: Any],
               let t = q["P585"] as? [[String: Any]],
               let dv = t.first?["datavalue"] as? [String: Any],
               let v = dv["value"] as? [String: Any],
               let ts = v["time"] as? String {
                z = ts
            }
            if secilen == nil || z >= enZaman {
                secilen = st
                enZaman = z
            }
        }
        guard let st = secilen, let ms = st["mainsnak"] as? [String: Any],
              let dv = ms["datavalue"] as? [String: Any] else { return nil }
        let zaman: String? = enZaman.isEmpty ? nil : String(enZaman.dropFirst().prefix(10))
        if let v = dv["value"] as? [String: Any] {
            if let a = v["amount"] as? String {
                let birim = (v["unit"] as? String)?.split(separator: "/").last.map { String($0) }
                return Talep(deger: a.hasPrefix("+") ? String(a.dropFirst()) : a, birim: birim, zaman: zaman)
            }
            if let t = v["time"] as? String {
                return Talep(deger: String(t.dropFirst().prefix(10)), birim: nil, zaman: nil)
            }
        }
        if let metin = dv["value"] as? String {
            return Talep(deger: metin, birim: nil, zaman: nil)
        }
        return nil
    }

    private static func talepMetni(_ t: Talep) -> String {
        let birimler = ["Q712226": "km²", "Q11573": "m", "Q25343": "m²", "Q35852": "ha", "Q828224": "km"]
        var m = t.deger
        if let b = t.birim, b != "1" { m += " " + (birimler[b] ?? "(birim " + b + ")") }
        if let z = t.zaman { m += "  [" + z + "]" }
        return m
    }

    static func wikidataKarti(_ y: ADYer) async -> ADKart {
        let bas = "Wikidata"
        guard let q = y.ek["wikidata"], q.hasPrefix("Q") else {
            return ADKart(baslik: bas, ikon: "books.vertical", durum: .yok("OSM kaydında wikidata etiketi yok"), satirlar: [])
        }
        do {
            let prm: [String: String] = [
                "action": "wbgetentities", "ids": q, "props": "labels|descriptions|claims",
                "languages": "tr|en", "format": "json"
            ]
            guard let u = adresUrl("https://www.wikidata.org/w/api.php", prm) else { throw ADHata.bicim }
            let j = try await jsonAl(u)
            guard let kok = j as? [String: Any],
                  let ent = (kok["entities"] as? [String: Any])?[q] as? [String: Any] else { throw ADHata.bicim }
            var s: [ADSatir] = [ads("Wikidata kimliği", q)]
            if let l = dilDeger(ent["labels"], ["tr", "en"]) { s.append(ads("Etiket", l)) }
            if let d = dilDeger(ent["descriptions"], ["tr", "en"]) { s.append(ads("Açıklama", d)) }
            let claims = (ent["claims"] as? [String: Any]) ?? [:]
            let alanlar: [(String, String)] = [
                ("P1082", "Nüfus"), ("P2046", "Alan"), ("P2044", "Rakım"),
                ("P571", "Kuruluş / ilk kayıt"), ("P281", "Posta kodu (Wikidata)"), ("P856", "Resmî web sitesi")
            ]
            var bulunan = 0
            for (pk, e) in alanlar {
                if let t = talep(claims, pk) {
                    s.append(ads(e, talepMetni(t)))
                    bulunan += 1
                }
            }
            if bulunan == 0 {
                s.append(ads("İstatistikler", "veri yok (Wikidata'da nüfus/alan/rakım kaydı yok)"))
            }
            return ADKart(baslik: bas, ikon: "books.vertical", durum: .canli, satirlar: s)
        } catch {
            return ADKart(baslik: bas, ikon: "books.vertical", durum: .yok(hataMetni(error)), satirlar: [])
        }
    }

    // MARK: Overpass çevre analizi (yalnızca kurum/kategori/sokak düzeyi)

    static func yaricap(_ y: ADYer) -> Int {
        guard let b = y.bbox, b.count == 4 else { return 400 }
        let dLat = (b[1] - b[0]) * 111320
        let dLon = (b[3] - b[2]) * 111320 * cos(y.lat * .pi / 180)
        let yari = max(dLat, dLon) / 2
        return Int(min(max(yari, 250), 900))
    }

    static func cevreKartlari(_ y: ADYer) async -> [ADKart] {
        let b1 = "Çevre: sokaklar ve yollar"
        let b2 = "Çevre: kurumlar ve kategoriler"
        if let b = y.bbox, b.count == 4 {
            let alan = ADHesap.bboxAlanKm2(b)
            if alan > 30 {
                let n = "bölge çok geniş (≈ " + ADHesap.fmt(alan, 1) + " km²); mahalle veya sokak seçin"
                return [ADKart(baslik: "Çevre analizi", ikon: "map", durum: .yok(n), satirlar: [])]
            }
        }
        let r = yaricap(y)
        let la = String(format: "%.6f", y.lat)
        let lo = String(format: "%.6f", y.lon)
        let sorgu = #"""
[out:json][timeout:30];
(
  way(around:\#(r),\#(la),\#(lo))["highway"]["name"];
  node(around:\#(r),\#(la),\#(lo))["highway"="bus_stop"];
  nwr(around:\#(r),\#(la),\#(lo))["amenity"~"^(school|kindergarten|college|university|hospital|clinic|pharmacy|place_of_worship|police|fire_station|townhall|library|bus_station|parking|bank|restaurant|cafe|fuel|post_office|marketplace|community_centre)$"];
  nwr(around:\#(r),\#(la),\#(lo))["leisure"~"^(park|playground|pitch|sports_centre|garden)$"];
  nwr(around:\#(r),\#(la),\#(lo))["railway"~"^(station|tram_stop|subway_entrance|halt)$"];
  nwr(around:\#(r),\#(la),\#(lo))["shop"];
);
out tags 6000;
"""#
        let binaSorgu = "[out:json][timeout:25];nwr(around:\(r),\(la),\(lo))[\"building\"];out count;"

        let yolTuru: [String: String] = [
            "motorway": "Otoyol", "trunk": "Ana arter", "primary": "Birincil yol",
            "secondary": "İkincil yol", "tertiary": "Üçüncül yol", "residential": "Mahalle içi yol",
            "unclassified": "Sınıfsız yol", "living_street": "Yaşam sokağı", "pedestrian": "Yaya yolu",
            "service": "Servis yolu", "footway": "Yaya yolu/kaldırım", "steps": "Merdiven",
            "path": "Patika", "track": "Toprak yol", "cycleway": "Bisiklet yolu"
        ]
        let amenityEtiket: [String: String] = [
            "school": "Okul", "kindergarten": "Anaokulu", "college": "Kolej/yüksekokul",
            "university": "Üniversite", "hospital": "Hastane", "clinic": "Klinik (yalnızca sayı)",
            "pharmacy": "Eczane (yalnızca sayı)", "place_of_worship": "İbadethane",
            "police": "Karakol", "fire_station": "İtfaiye", "townhall": "Belediye/kamu binası",
            "library": "Kütüphane", "bus_station": "Otogar/terminal", "parking": "Otopark (yalnızca sayı)",
            "bank": "Banka (yalnızca sayı)", "restaurant": "Restoran (yalnızca sayı)",
            "cafe": "Kafe (yalnızca sayı)", "fuel": "Akaryakıt (yalnızca sayı)", "post_office": "Postane",
            "marketplace": "Pazar yeri", "community_centre": "Toplum merkezi"
        ]
        let amenityListele: Set<String> = [
            "school", "kindergarten", "college", "university", "hospital", "place_of_worship",
            "police", "fire_station", "townhall", "library", "bus_station", "community_centre"
        ]
        let leisureEtiket: [String: String] = [
            "park": "Park", "playground": "Çocuk parkı", "pitch": "Spor sahası",
            "sports_centre": "Spor merkezi", "garden": "Bahçe"
        ]

        do {
            let j = try await overpass(sorgu)
            let els = (j["elements"] as? [[String: Any]]) ?? []
            if els.isEmpty { throw ADHata.ag("Overpass \(r) m yarıçapta kayıt döndürmedi") }

            var sokaklar: [String: (tur: String, adet: Int)] = [:]
            var sayac: [String: Int] = [:]
            var adlar: [String: Set<String>] = [:]

            func say(_ kat: String, _ ad: String?, listele: Bool) {
                sayac[kat, default: 0] += 1
                if listele, let a = ad, !a.isEmpty { adlar[kat, default: []].insert(a) }
            }

            for e in els {
                guard let ham = e["tags"] as? [String: Any] else { continue }
                let t = ham.compactMapValues { $0 as? String }
                let ad = t["name"]
                if t["highway"] == "bus_stop" {
                    say("Otobüs durağı", ad, listele: true)
                    continue
                }
                if let hw = t["highway"] {
                    if (e["type"] as? String) == "way", let a = ad {
                        let tur = yolTuru[hw] ?? hw
                        var kayit = sokaklar[a] ?? (tur: tur, adet: 0)
                        kayit.adet += 1
                        sokaklar[a] = kayit
                    }
                    continue
                }
                if let am = t["amenity"] {
                    say(amenityEtiket[am] ?? ("Diğer (" + am + ")"), ad, listele: amenityListele.contains(am))
                    continue
                }
                if let le = t["leisure"] {
                    say(leisureEtiket[le] ?? le, ad, listele: le == "park")
                    continue
                }
                if t["railway"] != nil {
                    say("Raylı sistem durağı", ad, listele: true)
                    continue
                }
                if t["shop"] != nil {
                    say("Dükkân/mağaza (yalnızca sayı)", nil, listele: false)
                    continue
                }
            }

            // Sokak kartı
            let sirali = sokaklar.keys.sorted { $0.localizedCompare($1) == .orderedAscending }
            var s1: [ADSatir] = [
                ads("Merkez / yarıçap", la + ", " + lo + " / \(r) m"),
                ads("Benzersiz adlı yol sayısı", String(sirali.count))
            ]
            for a in sirali.prefix(40) {
                if let k = sokaklar[a] { s1.append(ads(a, "\(k.tur), \(k.adet) parça")) }
            }
            if sirali.count > 40 { s1.append(ads("…", "+\(sirali.count - 40) yol daha")) }
            if sirali.isEmpty { s1.append(ads("Yollar", "veri yok (adlı yol etiketi bulunamadı)")) }

            // Kategori kartı
            var s2: [ADSatir] = []
            for k in sayac.keys.sorted() {
                var v = String(sayac[k] ?? 0)
                if let isimler = adlar[k], !isimler.isEmpty {
                    v += " — " + isimler.sorted().prefix(8).joined(separator: ", ")
                    if isimler.count > 8 { v += " …" }
                }
                s2.append(ads(k, v))
            }
            if s2.isEmpty { s2.append(ads("Kategoriler", "veri yok (kategori etiketi bulunamadı)")) }

            try? await Task.sleep(nanoseconds: 1_000_000_000)
            do {
                let jb = try await overpass(binaSorgu)
                let el = (jb["elements"] as? [[String: Any]])?.first
                let tg = el?["tags"] as? [String: Any]
                if let tot = tg?["total"] as? String {
                    s2.append(ads("Bina (yapı) sayısı", tot))
                } else {
                    s2.append(ads("Bina (yapı) sayısı", "veri yok (sayım dönmedi)"))
                }
            } catch {
                s2.append(ads("Bina (yapı) sayısı", "veri yok (" + hataMetni(error) + ")"))
            }

            return [ADKart(baslik: b1, ikon: "arrow.triangle.branch", durum: .canli, satirlar: s1),
                    ADKart(baslik: b2, ikon: "building.2", durum: .canli, satirlar: s2)]
        } catch {
            let n = hataMetni(error)
            return [ADKart(baslik: b1, ikon: "arrow.triangle.branch", durum: .yok(n), satirlar: []),
                    ADKart(baslik: b2, ikon: "building.2", durum: .yok(n), satirlar: [])]
        }
    }
}
