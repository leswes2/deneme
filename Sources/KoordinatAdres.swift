import SwiftUI
import Foundation

// MARK: - Adres modeli (OpenStreetMap Nominatim reverse)
struct KONomRaw: Decodable {
    let address: [String: String]?
    let error: String?
}

struct KOAddrLevel: Codable {
    let zoom: Int
    let fields: [String: String]
}

struct KOAddress: Codable {
    let levels: [KOAddrLevel]
    let errors: [String]

    static let skip: [String] = ["amenity", "shop", "office", "tourism", "leisure", "building", "craft",
                                 "healthcare", "historic", "man_made", "emergency", "aeroway", "railway",
                                 "public_transport", "club", "military", "landuse", "natural"]

    func first(_ keys: [String]) -> String? {
        for k in keys {
            for l in levels {
                if let v = l.fields[k], !v.isEmpty { return v }
            }
        }
        return nil
    }

    var il: String? { first(["province", "state", "city"]) }
    var ilce: String? { first(["city_district", "county", "town", "municipality", "district"]) }
    var mahalle: String? { first(["suburb", "neighbourhood", "quarter", "village", "hamlet"]) }
    var sokak: String? { first(["road", "pedestrian", "footway", "path"]) }
    var kapi: String? { first(["house_number"]) }
    var posta: String? { first(["postcode"]) }
    var ulke: String? { first(["country"]) }

    var tam: String {
        var parts = [String]()
        if let s = sokak {
            if let k = kapi { parts.append(s + " No: " + k) } else { parts.append(s) }
        }
        if let m = mahalle { parts.append(m) }
        if let i = ilce { parts.append(i) }
        let pi = [posta, il].compactMap { $0 }.joined(separator: " ")
        if !pi.isEmpty { parts.append(pi) }
        if let u = ulke { parts.append(u) }
        return parts.isEmpty ? "veri yok (OSM'de adres kaydı yok)" : parts.joined(separator: ", ")
    }

    static func label(_ k: String) -> String {
        let m: [String: String] = [
            "house_number": "Kapı no", "road": "Yol / sokak", "neighbourhood": "Mahalle (neighbourhood)",
            "suburb": "Mahalle / semt (suburb)", "quarter": "Bölge (quarter)",
            "city_district": "İlçe (city_district)", "town": "Kasaba / ilçe (town)", "city": "Şehir (city)",
            "county": "İlçe (county)", "province": "İl (province)", "state": "Bölge / il (state)",
            "state_district": "Alt bölge (state_district)", "postcode": "Posta kodu", "country": "Ülke",
            "country_code": "Ülke kodu", "village": "Köy (village)", "hamlet": "Mezra (hamlet)",
            "municipality": "Belediye", "region": "Bölge (region)", "ISO3166-2-lvl4": "ISO bölge kodu",
            "ISO3166-2-lvl6": "ISO bölge kodu (lvl6)"]
        return m[k] ?? k
    }

    static func zoomTitle(_ z: Int) -> String {
        switch z {
        case 18: return "Zoom 18 · bina / adres düzeyi"
        case 14: return "Zoom 14 · mahalle düzeyi"
        case 10: return "Zoom 10 · il / ilçe düzeyi"
        default: return "Zoom \(z)"
        }
    }
}

// MARK: - Yükleyici (1 istek/sn sınırına uyar: KONet.nominatimGate)
extension KOLoaders {
    static func nomLevel(_ c: KOCoord, _ zoom: Int) async throws -> KOAddrLevel {
        let q = ["format": "jsonv2", "lat": c.latS, "lon": c.lonS, "zoom": String(zoom),
                 "addressdetails": "1", "accept-language": "tr"]
        guard let u = KONet.url("https://nominatim.openstreetmap.org/reverse", q) else { throw KOError.bad }
        let r = try await KONet.json(KONomRaw.self, u, ttl: 86400 * 7, gate: KONet.nominatimGate)
        if let e = r.error { throw KOError.api("OSM'de bu nokta için kayıt yok (\(e))") }
        var f = r.address ?? [:]
        for k in KOAddress.skip { f[k] = nil }
        return KOAddrLevel(zoom: zoom, fields: f)
    }

    static func address(_ c: KOCoord) async throws -> KOAddress {
        async let a = capture { try await nomLevel(c, 18) }
        async let b = capture { try await nomLevel(c, 14) }
        async let d = capture { try await nomLevel(c, 10) }
        let ra = await a
        let rb = await b
        let rd = await d
        let all: [(Int, Result<KOAddrLevel, Error>)] = [(18, ra), (14, rb), (10, rd)]
        var lv = [KOAddrLevel]()
        var er = [String]()
        for (z, r) in all {
            switch r {
            case .success(let l): lv.append(l)
            case .failure(let e): er.append("zoom \(z): " + KOErr.text(e))
            }
        }
        if lv.isEmpty { throw KOError.api(er.joined(separator: " · ")) }
        return KOAddress(levels: lv, errors: er)
    }
}

// MARK: - Kart gövdesi
struct KOAddrBody: View {
    let a: KOAddress

    private func v(_ s: String?, _ why: String) -> String {
        s ?? "veri yok (\(why))"
    }

    var body: some View {
        let ozet = [a.il, a.ilce, a.mahalle].compactMap { $0 }.joined(separator: " · ")
        VStack(alignment: .leading, spacing: 6) {
            Text(ozet.isEmpty ? "veri yok (OSM'de idari bölge kaydı yok)" : ozet).font(.title3).bold()
            KORow("İl", v(a.il, "OSM'de kayıt yok"))
            KORow("İlçe", v(a.ilce, "OSM'de kayıt yok"))
            KORow("Mahalle", v(a.mahalle, "OSM'de kayıt yok"))
            KORow("Sokak / yol", v(a.sokak, "yakında adlı yol kaydı yok"))
            KORow("Kapı no", v(a.kapi, "bu noktada bina adresi kaydı yok"))
            KORow("Posta kodu", v(a.posta, "OSM'de yok, Posta Kodu sekmesine bak"))
            KORow("Ülke", v(a.ulke, "OSM'de kayıt yok"))
            VStack(alignment: .leading, spacing: 2) {
                Text("Tam adres").font(.caption).foregroundColor(.secondary)
                Text(a.tam).font(.footnote).textSelection(.enabled)
            }
            ForEach(a.levels, id: \.zoom) { l in
                VStack(alignment: .leading, spacing: 4) {
                    Text(KOAddress.zoomTitle(l.zoom)).font(.caption).foregroundColor(.secondary).padding(.top, 4)
                    if l.fields.isEmpty {
                        Text("veri yok (bu düzeyde adres alanı dönmedi)").font(.caption2)
                    }
                    ForEach(l.fields.keys.sorted(), id: \.self) { k in
                        KORow(KOAddress.label(k), l.fields[k] ?? "")
                    }
                }
            }
            if !a.errors.isEmpty {
                Text("eksik düzeyler: " + a.errors.joined(separator: " · ")).font(.caption2).foregroundColor(.red)
            }
        }
    }
}
