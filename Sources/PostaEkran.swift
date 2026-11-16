import SwiftUI
import MapKit
import UIKit

enum PKMode: String, CaseIterable, Identifiable {
    case ara = "Ara"
    case gezin = "Gezin"
    case fav = "Favori"
    var id: String { rawValue }
}

struct PKRowLabel: View {
    let r: PKRow
    var withCode = false
    var extra: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(withCode ? "\(r.kod) · \(r.mahalle)" : r.mahalle).font(.headline)
            Text("\(r.ilce), \(r.il)" + (extra.map { " · " + $0 } ?? ""))
                .font(.subheadline).foregroundColor(.secondary)
        }
    }
}

// MARK: - Gezin: il → ilçe → mahalle

struct PKIlceListView: View {
    let il: String
    @ObservedObject var store: PKStore
    @ObservedObject var favs: PKFavs

    var body: some View {
        List {
            ForEach(store.ilceList(il)) { g in
                NavigationLink(destination: PKMahalleListView(il: il, ilce: g.name, store: store, favs: favs)) {
                    HStack {
                        Text(g.name)
                        Spacer()
                        Text("\(g.codes) kod · \(g.rows) kayıt")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
        }
        .navigationTitle(il)
    }
}

struct PKMahalleListView: View {
    let il: String
    let ilce: String
    @ObservedObject var store: PKStore
    @ObservedObject var favs: PKFavs
    @State private var shareItems: [Any] = []
    @State private var showShare = false

    var body: some View {
        let rows = store.mahalleler(il: il, ilce: ilce)
        List {
            Section(header: Text("\(rows.count) kayıt")) {
                ForEach(rows) { r in
                    NavigationLink(destination: PKDetailView(row: r, store: store, favs: favs)) {
                        PKRowLabel(r: r, withCode: true)
                    }
                }
            }
            Section {
                if rows.count <= 200 {
                    NavigationLink("Hepsini haritada göster", destination: PKMapView(title: ilce, rows: rows))
                }
                Button("Dışa aktar (CSV + JSON + GeoJSON)") {
                    let u = pkExport(rows)
                    if !u.isEmpty {
                        shareItems = u
                        showShare = true
                    }
                }
            }
        }
        .navigationTitle(ilce)
        .sheet(isPresented: $showShare) { PKShareSheet(items: shareItems) }
    }
}

// MARK: - Ana ekran

struct PKView: View {
    @StateObject private var store = PKStore()
    @StateObject private var favs = PKFavs()
    @State private var mode: PKMode = .ara
    @State private var input = ""
    @State private var ilFilter = ""
    @State private var codes: [String] = []
    @State private var names: [PKRow] = []
    @State private var near: [PKNear] = []
    @State private var searched = false
    @State private var searching = false
    @State private var runToken = 0
    @State private var shareItems: [Any] = []
    @State private var showShare = false

    private var exportRows: [PKRow] {
        if !codes.isEmpty { return codes.flatMap { store.rows(for: $0) } }
        if !names.isEmpty { return names }
        return near.map { $0.row }
    }

    private var filteredIl: [PKGroup] {
        let f = pkFold(ilFilter).trimmingCharacters(in: .whitespaces)
        if f.isEmpty { return store.ilGroups }
        return store.ilGroups.filter { pkFold($0.name).contains(f) }
    }

    var body: some View {
        NavigationView {
            List {
                Section {
                    Picker("Mod", selection: $mode) {
                        ForEach(PKMode.allCases) { m in Text(m.rawValue).tag(m) }
                    }
                    .pickerStyle(.segmented)
                }
                statusSection
                if store.loaded {
                    if mode == .ara {
                        araContent
                    } else if mode == .gezin {
                        gezinContent
                    } else {
                        favContent
                    }
                }
            }
            .navigationTitle("Posta Kodu")
            .sheet(isPresented: $showShare) { PKShareSheet(items: shareItems) }
        }
        .navigationViewStyle(.stack)
        .onAppear { store.load() }
    }

    // MARK: Durum

    @ViewBuilder private var statusSection: some View {
        if let e = store.error {
            Section { Text(e).font(.footnote).foregroundColor(.red) }
        } else if !store.loaded {
            Section {
                HStack { ProgressView(); Text("Veri yükleniyor…").foregroundColor(.secondary) }
            }
        } else {
            Section {
                Text("\(store.total) kayıt · \(store.codeCount) posta kodu · \(store.ilCount) il · \(store.ilceCount) ilçe (GeoNames, çevrimdışı)")
                    .font(.footnote).foregroundColor(.secondary)
                if store.skipped > 0 {
                    Text("\(store.skipped) bozuk veya yinelenen kayıt atlandı.")
                        .font(.footnote).foregroundColor(.secondary)
                }
            }
        }
    }

    // MARK: Ara

    @ViewBuilder private var araContent: some View {
        Section(header: Text("Posta kodu (birden fazla için boşluk/virgül), mahalle / ilçe / il adı veya koordinat")) {
            TextField("örn. 34510 34513 · Kadıköy · 41.0082, 28.9784", text: $input)
                .disableAutocorrection(true)
                .submitLabel(.search)
                .onSubmit { run() }
            Button("Sorgula") { run() }
                .disabled(searching)
            if searching {
                HStack { ProgressView(); Text("Aranıyor…").foregroundColor(.secondary) }
            }
        }

        if searched && !searching && codes.isEmpty && names.isEmpty && near.isEmpty {
            Section {
                Text("Sonuç yok. 5 haneli posta kodu, en az 3 harflik bir ad veya enlem, boylam gir.")
                    .foregroundColor(.secondary)
            }
        }

        if !searched && !searching && !favs.history.isEmpty {
            Section(header: Text("Geçmiş")) {
                ForEach(favs.history, id: \.self) { h in
                    Button(h) {
                        input = h
                        run()
                    }
                }
                Button("Geçmişi temizle") { favs.clearHistory() }
                    .foregroundColor(.red)
            }
        }

        ForEach(codes, id: \.self) { kod in
            codeSection(kod)
        }

        if !near.isEmpty {
            Section(header: Text("Koordinata en yakın \(near.count) kayıt")) {
                ForEach(near) { n in
                    NavigationLink(destination: PKDetailView(row: n.row, store: store, favs: favs)) {
                        PKRowLabel(r: n.row, withCode: true, extra: pkKmText(n.km))
                    }
                }
                NavigationLink("Hepsini haritada göster", destination: PKMapView(title: "Yakın", rows: near.map { $0.row }))
            }
        }

        if !names.isEmpty {
            Section(header: Text("Ad araması · \(names.count) sonuç")) {
                ForEach(names) { r in
                    NavigationLink(destination: PKDetailView(row: r, store: store, favs: favs)) {
                        PKRowLabel(r: r, withCode: true)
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
                Button("Sonuçları dışa aktar (CSV + JSON + GeoJSON)") { share(exportRows) }
            }
        }
    }

    @ViewBuilder private func codeSection(_ kod: String) -> some View {
        let rows = store.rows(for: kod)
        Section(header: Text("\(kod) · \(rows.count) kayıt")) {
            if rows.isEmpty {
                Text("Veri yok: bu kod GeoNames kaydında bulunamadı.").foregroundColor(.secondary)
            } else {
                ForEach(rows) { r in
                    NavigationLink(destination: PKDetailView(row: r, store: store, favs: favs)) {
                        PKRowLabel(r: r)
                    }
                }
                NavigationLink("Hepsini haritada göster", destination: PKMapView(title: kod, rows: rows))
            }
        }
    }

    // MARK: Gezin

    @ViewBuilder private var gezinContent: some View {
        Section(header: Text("İl seç (\(filteredIl.count))")) {
            TextField("il ara", text: $ilFilter)
                .disableAutocorrection(true)
            ForEach(filteredIl) { g in
                NavigationLink(destination: PKIlceListView(il: g.name, store: store, favs: favs)) {
                    HStack {
                        Text(g.name)
                        Spacer()
                        Text("\(g.codes) kod · \(g.rows) kayıt")
                            .font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    // MARK: Favori

    @ViewBuilder private var favContent: some View {
        if favs.items.isEmpty {
            Section {
                Text("Henüz favori yok. Bir mahalle detayında yıldıza dokun.")
                    .foregroundColor(.secondary)
            }
        } else {
            Section(header: Text("Favoriler · \(favs.items.count)")) {
                ForEach(favs.items) { r in
                    NavigationLink(destination: PKDetailView(row: r, store: store, favs: favs)) {
                        PKRowLabel(r: r, withCode: true)
                    }
                }
                .onDelete { idx in
                    for i in idx.sorted(by: >) {
                        if i < favs.items.count { favs.toggle(favs.items[i]) }
                    }
                }
                NavigationLink("Hepsini haritada göster", destination: PKMapView(title: "Favoriler", rows: favs.items))
                Button("Favorileri dışa aktar") { share(favs.items) }
            }
        }
    }

    // MARK: İşlemler

    private func share(_ rows: [PKRow]) {
        let u = pkExport(rows)
        if u.isEmpty { return }
        shareItems = u
        showShare = true
    }

    private func run() {
        guard store.loaded else { return }
        let q = input
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        runToken += 1
        let mine = runToken
        searched = false
        searching = true
        codes = []
        names = []
        near = []
        Task { @MainActor in
            let c = pkParse(q)
            var n: [PKRow] = []
            var nr: [PKNear] = []
            if c.isEmpty {
                if let co = pkParseCoord(q) {
                    nr = await store.nearest(lat: co.0, lon: co.1, count: 20)
                } else {
                    n = await store.search(q)
                }
            }
            if mine != runToken { return }
            codes = c
            names = n
            near = nr
            searched = true
            searching = false
            if !c.isEmpty || !n.isEmpty || !nr.isEmpty { favs.remember(q) }
        }
    }
}
