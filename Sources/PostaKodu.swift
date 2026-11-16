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

// MARK: - Çevrimdışı veri (GeoNames, derleme sırasında gömülür)

final class PKStore: ObservableObject {
    @Published var loaded = false
    @Published var error: String? = nil
    @Published var total = 0
    private var index: [String: [PKRow]] = [:]
    private var all: [PKRow] = []
    private var folded: [String] = []
    private var ilceCodes: [String: Int] = [:]
    private var ilceRows: [String: Int] = [:]

    func load() {
        if loaded { return }
        DispatchQueue.global(qos: .userInitiated).async {
            guard let url = Bundle.main.url(forResource: "tr_postal", withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let rows = try? JSONDecoder().decode([PKRow].self, from: data) else {
                DispatchQueue.main.async {
                    self.error = "Posta kodu verisi uygulamada yok (tr_postal.json). Workflow'daki GeoNames adimini kontrol et."
                }
                return
            }
            if rows.isEmpty {
                DispatchQueue.main.async {
                    self.error = "Posta kodu verisi bos (tr_postal.json). GeoNames adimini kontrol et."
                }
                return
            }
            var idx: [String: [PKRow]] = [:]
            var fold: [String] = []
            var codeSets: [String: Set<String>] = [:]
            var rowCounts: [String: Int] = [:]
            fold.reserveCapacity(rows.count)
            for r in rows {
                idx[r.kod, default: []].append(r)
                fold.append(pkFold(r.mahalle + " " + r.ilce + " " + r.il))
                let k = r.il + "|" + r.ilce
                codeSets[k, default: []].insert(r.kod)
                rowCounts[k, default: 0] += 1
            }
            let sortedIdx = idx.mapValues { list in
                list.sorted { $0.mahalle.localizedCompare($1.mahalle) == .orderedAscending }
            }
            let codeCounts = codeSets.mapValues { $0.count }
            let foldFinal = fold
            DispatchQueue.main.async {
                self.index = sortedIdx
                self.all = rows
                self.folded = foldFinal
                self.ilceCodes = codeCounts
                self.ilceRows = rowCounts
                self.total = rows.count
                self.loaded = true
            }
        }
    }

    func rows(for kod: String) -> [PKRow] {
        index[kod] ?? []
    }

    func search(_ q: String, limit: Int = 300) -> [PKRow] {
        let f = pkFold(q).trimmingCharacters(in: .whitespaces)
        if f.count < 3 { return [] }
        let words = f.split(separator: " ").map(String.init)
        var out: [PKRow] = []
        for i in all.indices {
            let h = folded[i]
            if words.allSatisfy({ h.contains($0) }) {
                out.append(all[i])
                if out.count >= limit { break }
            }
        }
        return out
    }

    func ilceInfo(_ r: PKRow) -> String {
        let k = r.il + "|" + r.ilce
        guard let c = ilceCodes[k], let n = ilceRows[k] else { return "veri yok" }
        return "\(c) posta kodu, \(n) kayıt"
    }
}

func pkParse(_ s: String) -> [String] {
    var out: [String] = []
    for p in s.components(separatedBy: CharacterSet.decimalDigits.inverted) where p.count == 5 && !out.contains(p) {
        out.append(p)
    }
    return out
}

func pkCSV(_ s: String) -> String {
    "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
}

// MARK: - Ağ

enum PKErr: Error { case http(Int) }

func pkErrText(_ e: Error) -> String {
    if let pe = e as? PKErr, case .http(let c) = pe {
        return (c == 429 || c == 504 || c == 503) ? "sunucu meşgul (\(c))" : "sunucu hatası (\(c))"
    }
    if let u = e as? URLError, u.code == .notConnectedToInternet { return "internet yok" }
    if let u = e as? URLError, u.code == .timedOut { return "zaman aşımı" }
    return "yanıt alınamadı"
}

enum PKNet {
    static let ua = "DarkTools-PostaKodu/1.1 (leswes2)"
    static let overpass = [
        "https://overpass-api.de/api/interpreter",
        "https://overpass.kumi.systems/api/interpreter"
    ]

    static func get(_ urlStr: String) async throws -> Any {
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 25
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        let (d, resp) = try await URLSession.shared.data(for: req)
        if let h = resp as? HTTPURLResponse, h.statusCode != 200 { throw PKErr.http(h.statusCode) }
        return try JSONSerialization.jsonObject(with: d)
    }

    private static func postOnce(_ urlStr: String, field: String, value: String) async throws -> Any {
        guard let url = URL(string: urlStr) else { throw URLError(.badURL) }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 40
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let enc = value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        req.httpBody = "\(field)=\(enc)".data(using: .utf8)
        let (d, resp) = try await URLSession.shared.data(for: req)
        if let h = resp as? HTTPURLResponse, h.statusCode != 200 { throw PKErr.http(h.statusCode) }
        return try JSONSerialization.jsonObject(with: d)
    }

    static func postForm(_ urls: [String], field: String, value: String) async throws -> Any {
        var last: Error = URLError(.unknown)
        for u in urls {
            do {
                return try await postOnce(u, field: field, value: value)
            } catch {
                last = error
            }
        }
        throw last
    }
}

let pkLabels: [String: String] = [
    "school": "Okul", "university": "Üniversite", "kindergarten": "Anaokulu",
    "library": "Kütüphane", "hospital": "Hastane", "clinic": "Klinik",
    "dentist": "Diş hekimi", "pharmacy": "Eczane", "police": "Karakol",
    "place_of_worship": "İbadethane", "bank": "Banka", "post_office": "PTT",
    "fuel": "Akaryakıt", "restaurant": "Restoran", "cafe": "Kafe",
    "marketplace": "Pazar yeri", "townhall": "Belediye / kamu binası",
    "mall": "AVM", "supermarket": "Market", "park": "Park",
    "bus_stop": "Otobüs durağı", "station": "Tren / metro istasyonu"
]

// MARK: - Detay modeli (canlı veri)

@MainActor
final class PKDetailModel: ObservableObject {
    @Published var weather = "Yükleniyor…"
    @Published var elevation = "Yükleniyor…"
    @Published var osm = "Yükleniyor…"
    @Published var osmRev = "Yükleniyor…"
    @Published var poi: [PKCount] = []
    @Published var poiState = "Yükleniyor…"
    @Published var poiTotal = 0

    private var token = 0
    private static var poiCache: [String: [PKCount]] = [:]

    func loadStatic(_ r: PKRow) {
        Task { await loadWeather(r) }
        Task { await loadOSM(r) }
    }

    private func loadWeather(_ r: PKRow) async {
        do {
            let url = "https://api.open-meteo.com/v1/forecast?latitude=\(r.lat)&longitude=\(r.lon)&current=temperature_2m,relative_humidity_2m,wind_speed_10m"
            let j = try await PKNet.get(url)
            guard let d = j as? [String: Any] else { throw URLError(.cannotParseResponse) }
            if let e = d["elevation"] as? Double {
                elevation = String(format: "%.0f m", e)
            } else {
                elevation = "veri yok"
            }
            if let c = d["current"] as? [String: Any], let t = c["temperature_2m"] as? Double {
                var s = String(format: "%.1f °C", t)
                if let h = c["relative_humidity_2m"] as? Double { s += String(format: " · nem %%%.0f", h) }
                if let w = c["wind_speed_10m"] as? Double { s += String(format: " · rüzgâr %.0f km/s", w) }
                weather = s
            } else {
                weather = "veri yok"
            }
        } catch {
            weather = "veri yok (\(pkErrText(error)))"
            elevation = "veri yok"
        }
    }

    private func loadOSM(_ r: PKRow) async {
        do {
            let url = "https://nominatim.openstreetmap.org/search?postalcode=\(r.kod)&country=tr&format=jsonv2&limit=5"
            let j = try await PKNet.get(url)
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

        try? await Task.sleep(nanoseconds: 1_100_000_000)

        do {
            let url = "https://nominatim.openstreetmap.org/reverse?lat=\(r.lat)&lon=\(r.lon)&format=jsonv2&zoom=16&addressdetails=1&accept-language=tr"
            let j = try await PKNet.get(url)
            guard let d = j as? [String: Any], let a = d["address"] as? [String: Any] else {
                osmRev = "OSM'de bu koordinat için adres kaydı yok."
                return
            }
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
        } catch {
            osmRev = "veri yok (\(pkErrText(error)))"
        }
    }

    func loadPOI(_ r: PKRow, radius: Int) {
        token += 1
        let mine = token
        let key = "\(r.lat),\(r.lon),\(radius)"
        if let c = Self.poiCache[key] {
            poi = c
            poiTotal = c.reduce(0) { $0 + $1.n }
            poiState = c.isEmpty ? "Bu yarıçapta OSM kaydı yok." : ""
            return
        }
        poiState = "Yükleniyor…"
        poi = []
        poiTotal = 0
        Task {
            do {
                let q = """
                [out:json][timeout:25];
                (
                nwr["amenity"~"^(school|university|kindergarten|library|hospital|clinic|dentist|pharmacy|police|place_of_worship|bank|post_office|fuel|restaurant|cafe|marketplace|townhall)$"](around:\(radius),\(r.lat),\(r.lon));
                nwr["shop"~"^(mall|supermarket)$"](around:\(radius),\(r.lat),\(r.lon));
                nwr["leisure"="park"](around:\(radius),\(r.lat),\(r.lon));
                nwr["highway"="bus_stop"](around:\(radius),\(r.lat),\(r.lon));
                nwr["railway"="station"](around:\(radius),\(r.lat),\(r.lon));
                );
                out tags;
                """
                let j = try await PKNet.postForm(PKNet.overpass, field: "data", value: q)
                guard let d = j as? [String: Any], let els = d["elements"] as? [[String: Any]] else {
                    throw URLError(.cannotParseResponse)
                }
                var counts: [String: Int] = [:]
                for e in els {
                    guard let tags = e["tags"] as? [String: Any] else { continue }
                    for k in ["amenity", "shop", "leisure", "highway", "railway"] {
                        if let v = tags[k] as? String, pkLabels[v] != nil {
                            counts[v, default: 0] += 1
                            break
                        }
                    }
                }
                let list = counts
                    .map { PKCount(name: pkLabels[$0.key] ?? $0.key, n: $0.value) }
                    .sorted { $0.n > $1.n }
                Self.poiCache[key] = list
                if mine == token {
                    poi = list
                    poiTotal = list.reduce(0) { $0 + $1.n }
                    poiState = list.isEmpty ? "Bu yarıçapta OSM kaydı yok." : ""
                }
            } catch {
                if mine == token {
                    poiState = "Overpass'tan veri alınamadı (veri yok: \(pkErrText(error))). Biraz sonra tekrar dene."
                }
            }
        }
    }
}

// MARK: - Yardımcı görünümler

struct PKLine: View {
    let k: String
    let v: String
    var body: some View {
        HStack(alignment: .top) {
            Text(k).foregroundColor(.secondary)
            Spacer()
            Text(v).multilineTextAlignment(.trailing)
        }
    }
}

struct PKShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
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

// MARK: - Harita (birden fazla mahalle)

struct PKMapView: View {
    let title: String
    let rows: [PKRow]
    @State private var region: MKCoordinateRegion

    init(title: String, rows: [PKRow]) {
        self.title = title
        self.rows = rows
        _region = State(initialValue: pkRegion(rows))
    }

    var body: some View {
        let pins = rows.map { PKPin(name: $0.mahalle, coord: CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon)) }
        Map(coordinateRegion: $region, annotationItems: pins) { p in
            MapAnnotation(coordinate: p.coord) {
                VStack(spacing: 0) {
                    Image(systemName: "mappin.circle.fill").foregroundColor(.red)
                    Text(p.name).font(.system(size: 9, weight: .medium))
                }
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .navigationTitle(title)
    }
}

// MARK: - Mahalle detayı

struct PKDetailView: View {
    let row: PKRow
    let ilceInfo: String
    let sameCode: Int
    @StateObject private var m = PKDetailModel()
    @State private var radius = 1000
    @State private var region: MKCoordinateRegion

    init(row: PKRow, ilceInfo: String, sameCode: Int) {
        self.row = row
        self.ilceInfo = ilceInfo
        self.sameCode = sameCode
        _region = State(initialValue: MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: row.lat, longitude: row.lon),
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)))
    }

    var body: some View {
        let pins = [PKPin(name: row.mahalle, coord: CLLocationCoordinate2D(latitude: row.lat, longitude: row.lon))]
        List {
            Section(header: Text("Kimlik (GeoNames, çevrimdışı)")) {
                PKLine(k: "Posta kodu", v: row.kod)
                PKLine(k: "Mahalle / yer", v: row.mahalle)
                PKLine(k: "İlçe", v: row.ilce)
                PKLine(k: "İl", v: row.il)
                PKLine(k: "Koordinat", v: String(format: "%.5f, %.5f", row.lat, row.lon))
                PKLine(k: "Bu kodu paylaşan yer", v: "\(sameCode)")
                PKLine(k: "İlçe özeti", v: ilceInfo)
            }
            Section(header: Text("Harita")) {
                Map(coordinateRegion: $region, annotationItems: pins) { p in
                    MapMarker(coordinate: p.coord, tint: .red)
                }
                .frame(height: 220)
                .listRowInsets(EdgeInsets())
                Button("Apple Haritalar'da aç") {
                    let item = MKMapItem(placemark: MKPlacemark(
                        coordinate: CLLocationCoordinate2D(latitude: row.lat, longitude: row.lon)))
                    item.name = row.mahalle
                    item.openInMaps()
                }
                Button("Koordinatı kopyala") {
                    UIPasteboard.general.string = String(format: "%.5f, %.5f", row.lat, row.lon)
                }
            }
            Section(header: Text("Rakım ve hava (Open-Meteo, canlı)")) {
                PKLine(k: "Rakım", v: m.elevation)
                PKLine(k: "Şu an", v: m.weather)
            }
            Section(header: Text("Çevre kurumları (OSM / Overpass, canlı)")) {
                Picker("Yarıçap", selection: $radius) {
                    Text("500 m").tag(500)
                    Text("1 km").tag(1000)
                    Text("2 km").tag(2000)
                }
                .pickerStyle(.segmented)
                if !m.poiState.isEmpty {
                    Text(m.poiState).foregroundColor(.secondary)
                }
                ForEach(m.poi) { c in
                    PKLine(k: c.name, v: "\(c.n)")
                }
                if m.poiTotal > 0 {
                    PKLine(k: "Toplam", v: "\(m.poiTotal)")
                }
            }
            Section(header: Text("OSM kayıtları (Nominatim, canlı)")) {
                Text(m.osm).font(.footnote)
                Text(m.osmRev).font(.footnote)
            }
            Section(header: Text("Not")) {
                Text("Nüfus, UAVT kodu ve seçim sonuçları için resmi dosya henüz eklenmedi; bu alanlar bilerek boş bırakıldı. Sayılar OSM'deki kayıtlı nesnelerdir, gerçek sayıdan az olabilir. Veri: GeoNames (CC BY), OpenStreetMap (ODbL), Open-Meteo.")
                    .font(.footnote).foregroundColor(.secondary)
            }
        }
        .navigationTitle(row.mahalle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            m.loadStatic(row)
            m.loadPOI(row, radius: radius)
        }
        .onChange(of: radius) { r in m.loadPOI(row, radius: r) }
    }
}

// MARK: - Ana ekran

struct PKView: View {
    @StateObject private var store = PKStore()
    @State private var input = ""
    @State private var codes: [String] = []
    @State private var names: [PKRow] = []
    @State private var searched = false
    @State private var shareItems: [URL] = []
    @State private var showShare = false

    private var exportRows: [PKRow] {
        if !codes.isEmpty { return codes.flatMap { store.rows(for: $0) } }
        return names
    }

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Posta kodu (birden fazla için boşluk/virgül) veya mahalle / ilçe / il adı")) {
                    TextField("örn. 34510 34513  veya  Kadıköy", text: $input)
                        .disableAutocorrection(true)
                        .submitLabel(.search)
                        .onSubmit { run() }
                    Button("Sorgula") { run() }
                        .disabled(!store.loaded)
                    if let e = store.error {
                        Text(e).font(.footnote).foregroundColor(.red)
                    } else if !store.loaded {
                        HStack { ProgressView(); Text("Veri yükleniyor…").foregroundColor(.secondary) }
                    } else {
                        Text("\(store.total) kayıt yüklü (GeoNames, çevrimdışı)")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                }

                if searched && codes.isEmpty && names.isEmpty {
                    Section {
                        Text("Sonuç yok. 5 haneli posta kodu veya en az 3 harflik bir ad gir.")
                            .foregroundColor(.secondary)
                    }
                }

                ForEach(codes, id: \.self) { kod in
                    let rows = store.rows(for: kod)
                    Section(header: Text("\(kod) · \(rows.count) kayıt")) {
                        if rows.isEmpty {
                            Text("Veri yok: bu kod GeoNames kaydında bulunamadı.").foregroundColor(.secondary)
                        } else {
                            ForEach(rows) { r in
                                NavigationLink(destination: PKDetailView(row: r,
                                                                        ilceInfo: store.ilceInfo(r),
                                                                        sameCode: rows.count)) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(r.mahalle).font(.headline)
                                        Text("\(r.ilce), \(r.il)").font(.subheadline).foregroundColor(.secondary)
                                    }
                                }
                            }
                            NavigationLink("Hepsini haritada göster", destination: PKMapView(title: kod, rows: rows))
                        }
                    }
                }

                if !names.isEmpty {
                    Section(header: Text("Ad araması · \(names.count) sonuç")) {
                        ForEach(names) { r in
                            NavigationLink(destination: PKDetailView(row: r,
                                                                    ilceInfo: store.ilceInfo(r),
                                                                    sameCode: store.rows(for: r.kod).count)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(r.kod) · \(r.mahalle)").font(.headline)
                                    Text("\(r.ilce), \(r.il)").font(.subheadline).foregroundColor(.secondary)
                                }
                            }
                        }
                        if names.count >= 300 {
                            Text("İlk 300 sonuç gösteriliyor, aramayı daralt.")
                                .font(.footnote).foregroundColor(.secondary)
                        }
                        if names.count <= 80 {
                            NavigationLink("Hepsini haritada göster", destination: PKMapView(title: "Sonuçlar", rows: names))
                        }
                    }
                }

                if !exportRows.isEmpty {
                    Section {
                        Button("Sonuçları dışa aktar (CSV + JSON)") { export() }
                    }
                }
            }
            .navigationTitle("Posta Kodu")
            .sheet(isPresented: $showShare) { PKShareSheet(items: shareItems) }
        }
        .navigationViewStyle(.stack)
        .onAppear { store.load() }
    }

    private func run() {
        guard store.loaded else { return }
        codes = pkParse(input)
        names = codes.isEmpty ? store.search(input) : []
        searched = true
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func export() {
        let list = exportRows
        if list.isEmpty { return }
        var csv = "kod,mahalle,ilce,il,lat,lon\n"
        var arr: [[String: Any]] = []
        for r in list {
            let cols = [pkCSV(r.kod), pkCSV(r.mahalle), pkCSV(r.ilce), pkCSV(r.il)]
            csv += cols.joined(separator: ",") + ",\(r.lat),\(r.lon)\n"
            arr.append(["kod": r.kod, "mahalle": r.mahalle, "ilce": r.ilce,
                        "il": r.il, "lat": r.lat, "lon": r.lon])
        }
        let dir = FileManager.default.temporaryDirectory
        let c = dir.appendingPathComponent("posta_kodu.csv")
        let j = dir.appendingPathComponent("posta_kodu.json")
        try? csv.write(to: c, atomically: true, encoding: .utf8)
        if let d = try? JSONSerialization.data(withJSONObject: arr, options: [.prettyPrinted]) {
            try? d.write(to: j)
        }
        shareItems = [c, j]
        showShare = true
    }
}
