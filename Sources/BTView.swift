// Sources/BTView.swift
import SwiftUI

enum BTSekme: String, CaseIterable, Identifiable {
    case cihazlar = "Cihazlar"
    case istatistik = "İstatistik"
    case gunluk = "Günlük"
    var id: String { rawValue }
}

struct BTPaylasView: UIViewControllerRepresentable {
    let ogeler: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: ogeler, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct BLEView: View {
    let active: Bool
    @StateObject private var tarayici = BTTarayici()
    @State private var sekme: BTSekme = .cihazlar
    @State private var csvURL: URL?
    @State private var paylasAcik = false
    @State private var hataAcik = false
    @State private var filtreAcik = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Bölüm", selection: $sekme) {
                        ForEach(BTSekme.allCases) { s in
                            Text(s.rawValue).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                if sekme == .cihazlar {
                    cihazlarBolumu
                } else if sekme == .istatistik {
                    istatistikBolumu(tarayici.istatistik)
                } else {
                    gunlukBolumu
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $tarayici.aramaMetni, prompt: "Ad, üretici, UUID ara")
            .navigationTitle("BLE")
            .navigationDestination(for: UUID.self) { id in
                if let c = tarayici.cihazBul(id) {
                    BTDetayView(cihaz: c, tarayici: tarayici)
                } else {
                    Text("veri yok (cihaz listede yok)")
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        tarayici.listeyiTemizle()
                    } label: {
                        Image(systemName: "trash")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        csvURL = tarayici.csvDisaAktar()
                        if csvURL != nil {
                            paylasAcik = true
                        } else {
                            hataAcik = true
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .sheet(isPresented: $paylasAcik) {
                if let u = csvURL {
                    BTPaylasView(ogeler: [u])
                }
            }
            .alert("Dışa aktarma başarısız: veri yok (cihaz yok veya dosya yazılamadı)", isPresented: $hataAcik) {
                Button("Tamam", role: .cancel) {}
            }
        }
        .onChange(of: active) { _, yeni in
            if !yeni && tarayici.taramaAcik { tarayici.taramayiDurdur() }
        }
    }

    // MARK: Cihazlar sekmesi

    @ViewBuilder
    private var cihazlarBolumu: some View {
        Section {
            HStack {
                Text(tarayici.durum)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Button(tarayici.taramaAcik ? "Durdur" : "Tara") {
                    if tarayici.taramaAcik {
                        tarayici.taramayiDurdur()
                    } else {
                        tarayici.taramayaBasla()
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            Text(tarayici.ureticiListeDurumu)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        Section {
            DisclosureGroup("Filtre ve sıralama", isExpanded: $filtreAcik) {
                Toggle("Yalnız bağlanabilir", isOn: $tarayici.sadeceBaglanabilir)
                Toggle("Yalnız olası izleyici", isOn: $tarayici.sadeceIzleyici)
                Toggle("Yalnız favori", isOn: $tarayici.sadeceFavori)
                Picker("Sıralama", selection: $tarayici.siralama) {
                    ForEach(BTSiralama.allCases) { s in
                        Text(s.rawValue).tag(s)
                    }
                }
                VStack(alignment: .leading) {
                    Text("En düşük sinyal: \(Int(tarayici.minRSSI)) dBm")
                        .font(.footnote)
                    Slider(value: $tarayici.minRSSI, in: (-100.0)...(-30.0), step: 5)
                }
            }
        }
        cihazListesi(tarayici.filtreliCihazlar)
    }

    private func cihazListesi(_ liste: [BTCihaz]) -> some View {
        Section(header: Text("Cihazlar (\(liste.count)/\(tarayici.cihazlar.count))")) {
            if tarayici.cihazlar.isEmpty {
                Text("veri yok (tarama başlatılmadı veya cihaz bulunamadı)")
                    .foregroundColor(.secondary)
            } else if liste.isEmpty {
                Text("veri yok (filtreye uyan cihaz yok)")
                    .foregroundColor(.secondary)
            }
            ForEach(liste) { c in
                NavigationLink(value: c.id) {
                    BTSatir(c: c, uretici: tarayici.ureticiMetni(c), tarayici: tarayici)
                }
            }
        }
    }

    // MARK: İstatistik sekmesi

    private func istatistikSatiri(_ a: String, _ b: String) -> some View {
        HStack {
            Text(a)
            Spacer()
            Text(b).foregroundColor(.secondary)
        }
        .font(.subheadline)
    }

    private func istatistikBolumu(_ s: BTIstatistik) -> some View {
        Group {
            Section("Genel") {
                istatistikSatiri("Toplam cihaz", s.toplam == 0 ? "veri yok (cihaz yok)" : "\(s.toplam)")
                istatistikSatiri("Bağlanabilir", "\(s.baglanabilir)")
                istatistikSatiri("Olası izleyici", "\(s.izleyici)")
                istatistikSatiri("Favori", "\(s.favori)")
                istatistikSatiri("Ortalama sinyal", s.ortalamaRSSI.map { String(format: "%.0f dBm", $0) } ?? "veri yok (cihaz yok)")
                istatistikSatiri("En yakın cihaz", s.enYakin.map { tarayici.gorunenAd($0) + " (\(Int($0.rssiYumusak.rounded())) dBm)" } ?? "veri yok (cihaz yok)")
            }
            Section("Üreticiye göre") {
                if s.uretici.isEmpty {
                    Text("veri yok (cihaz yok)").foregroundColor(.secondary)
                }
                ForEach(Array(s.uretici.enumerated()), id: \.offset) { _, u in
                    istatistikSatiri(u.0, "\(u.1)")
                }
            }
        }
    }

    // MARK: Günlük sekmesi

    @ViewBuilder
    private var gunlukBolumu: some View {
        Section {
            Button("Günlüğü temizle") { tarayici.gunluguTemizle() }
        }
        Section("Olaylar") {
            if tarayici.olaylar.isEmpty {
                Text("veri yok (olay yok)").foregroundColor(.secondary)
            }
            ForEach(tarayici.olaylar) { o in
                VStack(alignment: .leading, spacing: 2) {
                    Text(o.metin).font(.footnote)
                    Text(o.zaman, style: .time)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}

private struct BTSatir: View {
    let c: BTCihaz
    let uretici: String
    @ObservedObject var tarayici: BTTarayici

    private var uzaklikMetni: String {
        guard let m = yaklasikUzaklik(rssi: c.rssiYumusak) else { return "veri yok (RSSI yok)" }
        return String(format: "~%.1f m", m) + " (" + uzaklikSinifi(m) + ")"
    }

    private var sonGorulmeMetni: String {
        let fark = Date().timeIntervalSince(c.sonGorulme)
        if fark < 1 { return "şimdi" }
        return String(format: "%.0f sn önce", fark)
    }

    private var sureMetni: String? {
        let dk = Int(Date().timeIntervalSince(c.ilkGorulme) / 60)
        return dk >= 10 ? "\(dk) dk'dır görünüyor" : nil
    }

    var body: some View {
        let etiketler = BTCozumleyici.etiketler(c.advertisementData)
        let ozelEtiket = tarayici.etiketler[c.id]
        let tanidik = tarayici.tanidiklar.contains(c.id)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(tarayici.gorunenAd(c))
                            .font(.system(size: 15, weight: .semibold))
                        if !tanidik {
                            Text("Yeni")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.blue)
                                .cornerRadius(5)
                        }
                    }
                    if ozelEtiket != nil, let orijinal = c.ad {
                        Text(orijinal)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                Spacer()
                Button {
                    tarayici.favoriyeEkleCikar(c.id)
                } label: {
                    Image(systemName: tarayici.favoriler.contains(c.id) ? "star.fill" : "star")
                        .foregroundColor(.yellow)
                }
                .buttonStyle(.borderless)
                if c.baglanabilir {
                    Text("Bağlanabilir")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.18))
                        .cornerRadius(6)
                }
            }
            Label(uretici, systemImage: "building.2")
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
            if let uyari = c.izleyiciUyarisi {
                Label(uyari, systemImage: "exclamationmark.triangle")
                    .font(.caption2)
                    .foregroundColor(.red)
            }
            if !etiketler.isEmpty {
                Label(etiketler.joined(separator: ", "), systemImage: "tag")
                    .font(.caption2)
                    .foregroundColor(.blue)
            }
            if !c.servisTurleri.isEmpty {
                Text("Tip: " + c.servisTurleri.joined(separator: ", "))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            if let y = sureMetni {
                Text(y)
                    .font(.caption2)
                    .foregroundColor(.orange)
            }
            Text(c.id.uuidString)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
            HStack(spacing: 12) {
                Label("\(c.rssi) dBm", systemImage: "antenna.radiowaves.left.and.right")
                Label(sonGorulmeMetni, systemImage: "clock")
                Label("\(c.gorulmeSayisi) paket", systemImage: "number")
            }
            .font(.caption)
            .foregroundColor(.secondary)
            Label(uzaklikMetni, systemImage: "ruler")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
        .contextMenu {
            Button("UUID kopyala") { UIPasteboard.general.string = c.id.uuidString }
            Button(tarayici.favoriler.contains(c.id) ? "Favoriden çıkar" : "Favoriye ekle") {
                tarayici.favoriyeEkleCikar(c.id)
            }
            Button(tanidik ? "Tanıdıktan çıkar" : "Tanıdık işaretle") {
                if tanidik {
                    tarayici.tanidikKaldir(c.id)
                } else {
                    tarayici.tanidikIsaretle(c.id)
                }
            }
        }
    }
}

private struct BTGrafik: View {
    let degerler: [Int]

    var body: some View {
        GeometryReader { g in
            if degerler.count > 1 {
                let mn = Double(degerler.min() ?? -100) - 2
                let mx = Double(degerler.max() ?? -30) + 2
                let aralik = max(mx - mn, 1)
                Path { p in
                    for (i, d) in degerler.enumerated() {
                        let x = g.size.width * CGFloat(i) / CGFloat(degerler.count - 1)
                        let y = g.size.height * (1 - CGFloat((Double(d) - mn) / aralik))
                        if i == 0 {
                            p.move(to: CGPoint(x: x, y: y))
                        } else {
                            p.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                }
                .stroke(Color.green, lineWidth: 2)
            } else {
                Text("veri yok (yetersiz ölçüm)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .frame(height: 80)
    }
}

struct BTDetayView: View {
    let cihaz: BTCihaz
    @ObservedObject var tarayici: BTTarayici
    @State private var etiketMetni: String = ""

    private var guncel: BTCihaz {
        tarayici.cihazlar.first(where: { $0.id == cihaz.id }) ?? cihaz
    }

    private func renk(_ k: BTKarakteristik) -> Color {
        if k.durum.hasPrefix("şifreli") { return .red }
        if k.durum.hasPrefix("okunamadı") || k.durum.hasPrefix("okunamaz") { return .orange }
        return .secondary
    }

    private func bilgi(_ a: String, _ b: String) -> some View {
        HStack(alignment: .top) {
            Text(a)
            Spacer()
            Text(b)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.trailing)
        }
        .font(.footnote)
    }

    private func baglantiMetni(_ c: BTCihaz) -> String {
        if !c.baglanabilir { return "veri yok (cihaz bağlantı kabul etmiyor)" }
        return tarayici.baglantiDurumu.isEmpty ? "veri yok (bağlantı başlamadı)" : tarayici.baglantiDurumu
    }

    var body: some View {
        let c = guncel
        let gecmis = tarayici.rssiGecmisiAl(c.id).map { $0.1 }
        List {
            Section("Bağlantı") {
                HStack {
                    Text(baglantiMetni(c))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button {
                        tarayici.favoriyeEkleCikar(c.id)
                    } label: {
                        Image(systemName: tarayici.favoriler.contains(c.id) ? "star.fill" : "star")
                            .foregroundColor(.yellow)
                    }
                    .buttonStyle(.borderless)
                }
                if c.baglanabilir, let r = tarayici.baglantiRSSI {
                    bilgi("Anlık RSSI (bağlıyken)", "\(r) dBm")
                }
            }
            Section("Etiket") {
                HStack {
                    TextField("Kendi adını yaz (ör. Mutfak sensörü)", text: $etiketMetni)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            tarayici.etiketAyarla(c.id, etiketMetni)
                        }
                    Button("Kaydet") {
                        tarayici.etiketAyarla(c.id, etiketMetni)
                    }
                    .buttonStyle(.bordered)
                }
                if tarayici.etiketler[c.id] != nil {
                    Button("Etiketi kaldır", role: .destructive) {
                        etiketMetni = ""
                        tarayici.etiketAyarla(c.id, "")
                    }
                    .font(.caption)
                }
            }
            Section("Tanıdık") {
                if tarayici.tanidiklar.contains(c.id) {
                    bilgi("Durum", "Tanıdık")
                    Button("Tanıdıktan çıkar", role: .destructive) {
                        tarayici.tanidikKaldir(c.id)
                    }
                    .font(.caption)
                } else {
                    bilgi("Durum", "Yeni (tanıdık değil)")
                    Button("Tanıdık işaretle") {
                        tarayici.tanidikIsaretle(c.id)
                    }
                    .buttonStyle(.bordered)
                }
            }
            Section("Cihaz bilgisi") {
                bilgi("Ad", c.ad ?? "veri yok (reklamda ad yok)")
                bilgi("Üretici", tarayici.ureticiMetni(c))
                bilgi("Kimlik", c.id.uuidString)
                bilgi("Sinyal", "\(c.rssi) dBm (yumuşatılmış \(Int(c.rssiYumusak.rounded())) dBm)")
                bilgi("Tahmini uzaklık", yaklasikUzaklik(rssi: c.rssiYumusak).map { String(format: "~%.1f m (%@)", $0, uzaklikSinifi($0)) } ?? "veri yok (RSSI yok)")
                bilgi("TX gücü", c.txGucu.map { "\($0) dBm" } ?? "veri yok (reklamda yok)")
                bilgi("İlk görülme", c.ilkGorulme.formatted(date: .omitted, time: .standard))
                bilgi("Görülen paket", "\(c.gorulmeSayisi)")
                if !c.servisTurleri.isEmpty {
                    bilgi("Tip", c.servisTurleri.joined(separator: ", "))
                }
                if let uyari = c.izleyiciUyarisi {
                    Label(uyari, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundColor(.red)
                }
            }
            BTCozumBolumu(reklam: c.advertisementData)
            Section("Ham reklam verisi") {
                ForEach(Array(tarayici.reklamSatirlari(c).enumerated()), id: \.offset) { _, satir in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(satir.0)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text(satir.1)
                            .font(.footnote)
                    }
                    .contextMenu {
                        Button("Kopyala") { UIPasteboard.general.string = satir.1 }
                    }
                }
            }
            Section("RSSI grafiği (son \(gecmis.count) ölçüm)") {
                BTGrafik(degerler: gecmis)
                if let mn = gecmis.min(), let mx = gecmis.max() {
                    bilgi("En düşük / en yüksek", "\(mn) / \(mx) dBm")
                }
            }
            if c.baglanabilir {
                servisBolumleri
            }
        }
        .navigationTitle(tarayici.gorunenAd(c))
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if c.baglanabilir {
                    Menu {
                        Button("Değerleri yenile") { tarayici.degerleriYenile() }
                        Button("Yeniden bağlan") { tarayici.baglan(c) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
        .onAppear {
            tarayici.acikDetayID = cihaz.id
            etiketMetni = tarayici.etiketler[cihaz.id] ?? ""
            if guncel.baglanabilir { tarayici.baglan(guncel) }
        }
        .onDisappear {
            tarayici.acikDetayID = nil
            tarayici.baglantiyiKes()
        }
    }

    @ViewBuilder
    private var servisBolumleri: some View {
        if tarayici.servisler.isEmpty {
            Section("Servisler") {
                Text("veri yok (servis henüz okunmadı veya cihaz servis vermedi)")
                    .foregroundColor(.secondary)
            }
        }
        ForEach(tarayici.servisler) { s in
            Section(header: Text("\(s.ad) · \(s.id.uuidString)")) {
                if s.karakteristikler.isEmpty {
                    Text("veri yok (karakteristik aranıyor veya yok)")
                        .foregroundColor(.secondary)
                }
                ForEach(s.karakteristikler) { k in
                    karakteristikSatiri(s.id, k)
                }
            }
        }
    }

    private func karakteristikSatiri(_ servisID: BTServis.ID, _ k: BTKarakteristik) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(k.ad)
                .font(.footnote.weight(.semibold))
            Text(k.id.uuidString)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text("Özellikler: \(k.ozellikler)")
                .font(.caption2)
                .foregroundColor(.secondary)
            if let deger = k.deger {
                Text(deger)
                    .font(.footnote)
                if let g = k.guncelleme {
                    Text(g, style: .time)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            } else {
                Text(k.durum.isEmpty ? "veri yok" : k.durum)
                    .font(.footnote)
                    .foregroundColor(renk(k))
            }
            if k.bildirimli {
                Button(k.dinleniyor ? "Dinlemeyi durdur" : "Dinle") {
                    tarayici.dinlemeDegistir(servis: servisID, karakteristik: k.id)
                }
                .font(.caption)
                .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 2)
        .contextMenu {
            if let d = k.deger {
                Button("Değeri kopyala") { UIPasteboard.general.string = d }
            }
            Button("UUID kopyala") { UIPasteboard.general.string = k.id.uuidString }
        }
    }
}
