import SwiftUI
import MapKit
import UIKit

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

let pkDateFmt: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "tr_TR")
    f.dateFormat = "d MMM yyyy"
    return f
}()

// MARK: - PDF rapor

func pkMakePDF(row: PKRow, lines: [(String, String)]) -> URL? {
    let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    let renderer = UIGraphicsPDFRenderer(bounds: page)
    let tAttr: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 20)]
    let sAttr: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.gray]
    let kAttr: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 11), .foregroundColor: UIColor.darkGray]
    let vAttr: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11)]
    let stamp = pkDateFmt.string(from: Date())
    let note = "Kaynak: GeoNames (CC BY), OpenStreetMap (ODbL), Open-Meteo, USGS, Wikidata. Bulunamayan alanlar uydurulmadan 'veri yok' olarak bırakıldı. Sayılar kayıtlı nesnelerdir, gerçek sayıdan az olabilir. Rapor yalnızca bölge/mahalle düzeyindedir."
    let data = renderer.pdfData { ctx in
        var y: CGFloat = 0
        func newPage() {
            ctx.beginPage()
            ("Posta Kodu Raporu · \(row.kod)" as NSString).draw(at: CGPoint(x: 40, y: 36), withAttributes: tAttr)
            ("\(row.mahalle), \(row.ilce), \(row.il) · \(stamp)" as NSString).draw(at: CGPoint(x: 40, y: 64), withAttributes: sAttr)
            y = 92
        }
        newPage()
        for (k, v) in lines {
            let box = (v as NSString).boundingRect(with: CGSize(width: 320, height: 2000),
                                                   options: .usesLineFragmentOrigin,
                                                   attributes: vAttr, context: nil)
            let h = max(16, ceil(box.height) + 6)
            if y + h > 790 { newPage() }
            (k as NSString).draw(in: CGRect(x: 40, y: y, width: 190, height: h), withAttributes: kAttr)
            (v as NSString).draw(in: CGRect(x: 240, y: y, width: 320, height: h), withAttributes: vAttr)
            y += h
        }
        if y + 60 > 810 { newPage() }
        (note as NSString).draw(in: CGRect(x: 40, y: y + 14, width: 520, height: 60), withAttributes: sAttr)
    }
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("posta_kodu_\(row.kod).pdf")
    do {
        try data.write(to: u)
        return u
    } catch {
        return nil
    }
}

// MARK: - Sınır çokgenli harita (tek mahalle)

struct PKPolyMap: UIViewRepresentable {
    let center: CLLocationCoordinate2D
    let rings: [[CLLocationCoordinate2D]]

    func makeCoordinator() -> Coord { Coord() }

    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView()
        m.delegate = context.coordinator
        m.isRotateEnabled = false
        return m
    }

    func updateUIView(_ m: MKMapView, context: Context) {
        let key = "\(center.latitude),\(center.longitude),\(rings.count),\(rings.first?.count ?? 0)"
        if context.coordinator.key == key { return }
        context.coordinator.key = key
        m.removeOverlays(m.overlays)
        m.removeAnnotations(m.annotations)
        let pin = MKPointAnnotation()
        pin.coordinate = center
        m.addAnnotation(pin)
        for r in rings {
            var c = r
            m.addOverlay(MKPolygon(coordinates: &c, count: c.count))
        }
        if var rect = m.overlays.first?.boundingMapRect {
            for o in m.overlays { rect = rect.union(o.boundingMapRect) }
            m.setVisibleMapRect(rect,
                                edgePadding: UIEdgeInsets(top: 30, left: 30, bottom: 30, right: 30),
                                animated: false)
        } else {
            m.setRegion(MKCoordinateRegion(center: center,
                                           span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)),
                        animated: false)
        }
    }

    final class Coord: NSObject, MKMapViewDelegate {
        var key = ""
        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let p = overlay as? MKPolygon {
                let r = MKPolygonRenderer(polygon: p)
                r.fillColor = UIColor.systemRed.withAlphaComponent(0.18)
                r.strokeColor = UIColor.systemRed
                r.lineWidth = 2
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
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
    @ObservedObject var store: PKStore
    @ObservedObject var favs: PKFavs
    @StateObject private var m = PKDetailModel()
    @State private var radius = 1000
    @State private var region: MKCoordinateRegion
    @State private var near: [PKNear] = []
    @State private var nearState = "Yükleniyor…"
    @State private var shareItems: [Any] = []
    @State private var showShare = false

    init(row: PKRow, store: PKStore, favs: PKFavs) {
        self.row = row
        _store = ObservedObject(wrappedValue: store)
        _favs = ObservedObject(wrappedValue: favs)
        _region = State(initialValue: MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: row.lat, longitude: row.lon),
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)))
    }

    private var coord: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: row.lat, longitude: row.lon)
    }

    private var pins: [PKPin] {
        [PKPin(name: row.mahalle, coord: coord)]
    }

    private var identity: some View {
        Section(header: Text("Kimlik (GeoNames, çevrimdışı)")) {
            PKLine(k: "Posta kodu", v: row.kod)
            PKLine(k: "Mahalle / yer", v: row.mahalle)
            PKLine(k: "İlçe", v: row.ilce)
            PKLine(k: "İl", v: row.il)
            PKLine(k: "Koordinat", v: String(format: "%.5f, %.5f", row.lat, row.lon))
            PKLine(k: "Bu kodu paylaşan yer", v: "\(store.sameCode(row))")
            PKLine(k: "İlçe özeti", v: store.ilceInfo(row))
            Button(favs.has(row) ? "Favorilerden çıkar" : "Favorilere ekle") { favs.toggle(row) }
        }
    }

    private var mapSection: some View {
        Section(header: Text("Harita")) {
            if let b = m.boundary {
                PKPolyMap(center: coord, rings: b.rings)
                    .frame(height: 260)
                    .listRowInsets(EdgeInsets())
                PKLine(k: "OSM sınır alanı", v: String(format: "%.2f km² (%@)", b.area, b.name))
            } else {
                Map(coordinateRegion: $region, annotationItems: pins) { p in
                    MapMarker(coordinate: p.coord, tint: .red)
                }
                .frame(height: 220)
                .listRowInsets(EdgeInsets())
                Text(m.boundaryState).font(.footnote).foregroundColor(.secondary)
            }
            Button("Apple Haritalar'da aç") {
                let item = MKMapItem(placemark: MKPlacemark(coordinate: coord))
                item.name = row.mahalle
                item.openInMaps()
            }
            Button("Koordinatı kopyala") {
                UIPasteboard.general.string = String(format: "%.5f, %.5f", row.lat, row.lon)
            }
            Button("Posta kodunu kopyala") {
                UIPasteboard.general.string = row.kod
            }
        }
    }

    private var popSection: some View {
        Section(header: Text("Nüfus (OSM / Wikidata, canlı)")) {
            PKLine(k: "Mahalle", v: m.mahallePop)
            PKLine(k: "İlçe", v: m.ilceNufus)
        }
    }

    private var weatherSection: some View {
        Section(header: Text("Rakım, hava ve hava kalitesi (Open-Meteo, canlı)")) {
            PKLine(k: "Rakım", v: m.elevation)
            PKLine(k: "Şu an", v: m.weather)
            PKLine(k: "Hava kalitesi", v: m.air)
            ForEach(m.forecast) { d in
                PKLine(k: pkDayLabel(d.id),
                       v: pkWeatherText(d.code) + String(format: " · %.0f° / %.0f° · yağış %.1f mm", d.tmax, d.tmin, d.rain))
            }
            if !m.forecastState.isEmpty {
                Text(m.forecastState).font(.footnote).foregroundColor(.secondary)
            }
        }
    }

    private var quakeSection: some View {
        Section(header: Text("Depremler (USGS, 150 km, M3+, son 1 yıl)")) {
            ForEach(Array(m.quakes.prefix(8))) { q in
                PKLine(k: String(format: "M%.1f", q.mag),
                       v: "\(pkDateFmt.string(from: q.date)) · \(pkKmText(q.km)) · \(q.place)")
            }
            if !m.quakeState.isEmpty {
                Text(m.quakeState).font(.footnote).foregroundColor(.secondary)
            }
        }
    }

    private var poiSection: some View {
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
                PKLine(k: c.name, v: c.near.map { "\(c.n) · en yakın \(pkKmText($0))" } ?? "\(c.n)")
            }
            if m.poiTotal > 0 {
                PKLine(k: "Toplam", v: "\(m.poiTotal)")
            }
        }
    }

    private var nearSection: some View {
        Section(header: Text("Yakındaki posta kodları (çevrimdışı)")) {
            if !nearState.isEmpty {
                Text(nearState).foregroundColor(.secondary)
            }
            ForEach(near) { n in
                NavigationLink(destination: PKDetailView(row: n.row, store: store, favs: favs)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(n.row.kod) · \(n.row.mahalle)").font(.headline)
                        Text("\(n.row.ilce), \(n.row.il) · \(pkKmText(n.km))")
                            .font(.subheadline).foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    private var osmSection: some View {
        Section(header: Text("OSM kayıtları (Nominatim, canlı)")) {
            Text(m.osm).font(.footnote)
            Text(m.osmRev).font(.footnote)
        }
    }

    private var actionSection: some View {
        Section(header: Text("Dışa aktar")) {
            Button("PDF rapor oluştur") {
                let lines = m.reportLines(row, ilceInfo: store.ilceInfo(row), sameCode: store.sameCode(row))
                if let u = pkMakePDF(row: row, lines: lines) {
                    shareItems = [u]
                    showShare = true
                }
            }
            Button("Bu kaydı paylaş (CSV + JSON + GeoJSON)") {
                let u = pkExport([row])
                if !u.isEmpty {
                    shareItems = u
                    showShare = true
                }
            }
            Text("Nüfus, hava ve deprem değerleri canlı kaynaklardan gelir; bulunamayan alan 'veri yok' yazar. Sayılar OSM'deki kayıtlı nesnelerdir, gerçek sayıdan az olabilir. Veri: GeoNames (CC BY), OpenStreetMap (ODbL), Open-Meteo, USGS, Wikidata. UAVT kodu ve seçim sonuçları için resmi dosya yok, bilerek boş.")
                .font(.footnote).foregroundColor(.secondary)
        }
    }

    var body: some View {
        List {
            identity
            mapSection
            popSection
            weatherSection
            quakeSection
            poiSection
            nearSection
            osmSection
            actionSection
        }
        .navigationTitle(row.mahalle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { favs.toggle(row) } label: {
                    Image(systemName: favs.has(row) ? "star.fill" : "star")
                }
            }
        }
        .sheet(isPresented: $showShare) { PKShareSheet(items: shareItems) }
        .onAppear {
            m.start(row)
            m.loadPOI(row, radius: radius)
        }
        .onDisappear { m.stop() }
        .task {
            let l = await store.nearby(of: row, count: 10)
            near = l
            nearState = l.isEmpty ? "veri yok" : ""
        }
        .onChange(of: radius) { r in m.loadPOI(row, radius: r) }
    }
}
