// Sources/BTView.swift
import SwiftUI
import CoreBluetooth
import AudioToolbox

enum BTSekme: String, CaseIterable, Identifiable {
    case cihazlar = "Cihazlar"
    case istatistik = "İstatistik"
    case gunluk = "Günlük"
    case gecmis = "Geçmiş"
    case yazma = "Yazma Günlüğü"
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
    @State private var radarAcik = false
    @State private var oturumA: UUID?
    @State private var oturumB: UUID?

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
                } else if sekme == .gunluk {
                    gunlukBolumu
                } else if sekme == .gecmis {
                    gecmisBolumu
                } else {
                    yazmaGunluguBolumu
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
            Toggle("Radar görünümü", isOn: $radarAcik)
            Toggle("Otomatik bağlan (favoriler)", isOn: $tarayici.otomatikBaglanmaAcik)
            Text("Yalnızca favori işaretlediğin bağlanabilir cihazlara dener. Diğer cihazlara dokunulmaz.")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        if radarAcik {
            Section("Radar") {
                BTRadar(cihazlar: tarayici.filtreliCihazlar, tarayici: tarayici)
                Text("Kırmızı: uyarı · Mavi: yeni · Yeşil: tanıdık. Merkeze yakın = güçlü sinyal. Halkalar: ~-48 / -65 / -83 / -100 dBm")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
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
                .listRowBackground(tarayici.kirmiziUyarilar(c).isEmpty ? nil : Color.red.opacity(0.18))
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
        let kirmizi = tarayici.cihazlar.filter { !tarayici.kirmiziUyarilar($0).isEmpty }.count
        let y = tarayici.yogunluk
        return Group {
            Section("Genel") {
                istatistikSatiri("Toplam cihaz", s.toplam == 0 ? "veri yok (cihaz yok)" : "\(s.toplam)")
                istatistikSatiri("Bağlanabilir", "\(s.baglanabilir)")
                istatistikSatiri("Olası izleyici", "\(s.izleyici)")
                istatistikSatiri("Kırmızı uyarı", "\(kirmizi)")
                istatistikSatiri("Favori", "\(s.favori)")
                istatistikSatiri("Ortalama sinyal", s.ortalamaRSSI.map { String(format: "%.0f dBm", $0) } ?? "veri yok (cihaz yok)")
                istatistikSatiri("En yakın cihaz", s.enYakin.map { tarayici.gorunenAd($0) + " (\(Int($0.rssiYumusak.rounded())) dBm)" } ?? "veri yok (cihaz yok)")
            }
            Section("Ortam yoğunluğu") {
                BTGrafik(degerler: y)
                if let son = y.last, let mn = y.min(), let mx = y.max() {
                    istatistikSatiri("Şu an / en az / en çok", "\(son) / \(mn) / \(mx)")
                }
                Text("10 saniyede bir, son 60 sn içinde görülen cihaz sayısı")
                    .font(.caption2)
                    .foregroundColor(.secondary)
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

    // MARK: Yazma günlüğü sekmesi

    @ViewBuilder
    private var yazmaGunluguBolumu: some View {
        Section {
            Text("Son en fazla 300 yazma işlemi gösterilir.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        Section("Kayıtlar (\(tarayici.yazmaGecmisi.count))") {
            if tarayici.yazmaGecmisi.isEmpty {
                Text("veri yok (henüz yazma yapılmadı)").foregroundColor(.secondary)
            }
            ForEach(tarayici.yazmaGecmisi) { k in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(k.cihazAdi).font(.footnote.weight(.semibold))
                        if k.ciddi {
                            Text("Ciddi")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.red)
                                .cornerRadius(5)
                        }
                    }
                    Text("\(BTTarayici.karakteristikAdi(k.karakteristik)) · \(k.karakteristik.uuidString)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text("Gönderilen: \(k.gonderilenHex)")
                        .font(.caption2)
                    Text("Sonuç: \(k.sonuc)")
                        .font(.caption2)
                        .foregroundColor(k.sonuc.hasPrefix("Hata") ? .red : .secondary)
                    if let d = k.dogrulama {
                        Text("Doğrulama: \(d)")
                            .font(.caption2)
                            .foregroundColor(d.hasPrefix("Doğrulandı") ? .green : .orange)
                    }
                    Text(k.zaman, style: .time)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: Geçmiş sekmesi

    private func oturumEtiketi(_ o: BTOturum) -> String {
        o.baslangic.formatted(date: .abbreviated, time: .shortened) + " · \(o.cihazlar.count) cihaz"
    }

    @ViewBuilder
    private var gecmisBolumu: some View {
        Section {
            Text("Son en fazla 10 oturum saklanır.")
                .font(.caption)
                .foregroundColor(.secondary)
            Button("Geçmişi temizle", role: .destructive) {
                tarayici.gecmisiTemizle()
                oturumA = nil
                oturumB = nil
            }
        }
        Section("Oturumlar (\(tarayici.oturumlar.count))") {
            if tarayici.oturumlar.isEmpty {
                Text("veri yok (kayıtlı oturum yok)").foregroundColor(.secondary)
            }
            ForEach(tarayici.oturumlar) { o in
                VStack(alignment: .leading, spacing: 2) {
                    Text(o.baslangic.formatted(date: .abbreviated, time: .shortened))
                        .font(.footnote.weight(.semibold))
                    Text("Süre: \(max(Int(o.bitis.timeIntervalSince(o.baslangic) / 60), 0)) dk · \(o.cihazlar.count) cihaz · \(o.cihazlar.filter { $0.izleyici }.count) olası izleyici")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        Section("Karşılaştır") {
            Picker("Eski oturum", selection: $oturumA) {
                Text("Seç").tag(UUID?.none)
                ForEach(tarayici.oturumlar) { o in
                    Text(oturumEtiketi(o)).tag(Optional(o.id))
                }
            }
            Picker("Yeni oturum", selection: $oturumB) {
                Text("Seç").tag(UUID?.none)
                ForEach(tarayici.oturumlar) { o in
                    Text(oturumEtiketi(o)).tag(Optional(o.id))
                }
            }
        }
        karsilastirma()
    }

    @ViewBuilder
    private func karsilastirma() -> some View {
        if let a = tarayici.oturumlar.first(where: { $0.id == oturumA }),
           let b = tarayici.oturumlar.first(where: { $0.id == oturumB }) {
            if a.id == b.id {
                Section {
                    Text("veri yok (aynı oturum seçildi)").foregroundColor(.secondary)
                }
            } else {
                let f = tarayici.oturumFarki(eski: a, yeni: b)
                Section("Yeni görülenler (\(f.gelen.count))") {
                    if f.gelen.isEmpty {
                        Text("veri yok (fark yok)").foregroundColor(.secondary)
                    }
                    ForEach(Array(f.gelen.prefix(100))) { oc in
                        oturumCihazSatiri(oc)
                    }
                }
                Section("Artık görünmeyenler (\(f.giden.count))") {
                    if f.giden.isEmpty {
                        Text("veri yok (fark yok)").foregroundColor(.secondary)
                    }
                    ForEach(Array(f.giden.prefix(100))) { oc in
                        oturumCihazSatiri(oc)
                    }
                }
            }
        } else {
            Section {
                Text("veri yok (iki oturum seçilmedi)").foregroundColor(.secondary)
            }
        }
    }

    private func oturumCihazSatiri(_ oc: BTOturumCihaz) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(tarayici.oturumCihazAdi(oc))
                .font(.footnote)
                .foregroundColor(oc.izleyici ? .red : .primary)
            Text("\(oc.id.prefix(8)) · en güçlü \(oc.enGucluRSSI) dBm")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }
}

private struct BTRadar: View {
    let cihazlar: [BTCihaz]
    @ObservedObject var tarayici: BTTarayici

    private func oran(_ c: BTCihaz) -> CGFloat {
        let v = (-c.rssiYumusak - 30) / 70
        return CGFloat(min(max(v, 0.03), 1))
    }

    private func konum(_ c: BTCihaz, _ m: CGPoint, _ yaricap: CGFloat) -> CGPoint {
        let b = c.id.uuid
        let aci = (Double(b.0) * 256 + Double(b.1)) / 65536 * 2 * Double.pi
        let r = oran(c) * max(yaricap - 6, 0)
        return CGPoint(x: m.x + r * CGFloat(cos(aci)), y: m.y + r * CGFloat(sin(aci)))
    }

    private func renk(_ c: BTCihaz) -> Color {
        if !tarayici.kirmiziUyarilar(c).isEmpty { return .red }
        if !tarayici.tanidikMi(c.id) { return .blue }
        return .green
    }

    var body: some View {
        GeometryReader { g in
            let boyut = min(g.size.width, g.size.height)
            let merkez = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
            ZStack {
                ForEach(1...4, id: \.self) { i in
                    Circle()
                        .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                        .frame(width: boyut * CGFloat(i) / 4, height: boyut * CGFloat(i) / 4)
                        .position(merkez)
                }
                Circle()
                    .fill(Color.primary)
                    .frame(width: 6, height: 6)
                    .position(merkez)
                ForEach(cihazlar) { c in
                    Circle()
                        .fill(renk(c))
                        .frame(width: 10, height: 10)
                        .position(konum(c, merkez, boyut / 2))
                }
            }
        }
        .frame(height: 300)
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
        let uyarilar = tarayici.kirmiziUyarilar(c)
        let otomatik = tarayici.otomatikDurum[c.id]
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(tarayici.gorunenAd(c))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(uyarilar.isEmpty ? .primary : .red)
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
            if let od = otomatik {
                Label(od, systemImage: od == "BAĞLANDI" ? "checkmark.circle.fill" : "arrow.triangle.2.circlepath")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(od == "BAĞLANDI" ? .green : .orange)
            }
            ForEach(uyarilar, id: \.self) { u in
                Label(u, systemImage: "exclamationmark.octagon.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.red)
            }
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

private struct BTYazmaAlani: View {
    let servisID: BTServis.ID
    let karakteristikID: CBUUID
    @ObservedObject var tarayici: BTTarayici
    @State private var girdi: String = ""
    @State private var format: BTYazmaFormat = .hex
    @State private var dogrula: Bool = true
    @State private var onayAcik = false

    private var ciddi: Bool { tarayici.karakteristikCiddiMi(karakteristikID) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Format", selection: $format) {
                ForEach(BTYazmaFormat.allCases) { f in Text(f.rawValue).tag(f) }
            }
            .pickerStyle(.segmented)
            TextField(format == .hex ? "Hex (ör. AA 01 FF)" : "Metin", text: $girdi)
                .textFieldStyle(.roundedBorder)
                .autocapitalization(.none)
                .disableAutocorrection(true)
            Toggle("Yazdıktan sonra doğrula (geri oku)", isOn: $dogrula)
                .font(.caption)
            if ciddi {
                Label("Bilinmeyen/özel karakteristik — davranış belirsiz", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(.red)
            }
            let sablonlar = tarayici.uygulanabilirSablonlar(servisID: servisID, karakteristikID: karakteristikID)
            if !sablonlar.isEmpty {
                Text("Bilinen komutlar").font(.caption2).foregroundColor(.secondary)
                ForEach(sablonlar) { s in
                    Button {
                        girdi = s.hex
                        format = .hex
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack {
                                Text(s.ad).font(.caption.weight(.semibold))
                                if s.ciddi {
                                    Text("Ciddi")
                                        .font(.caption2.weight(.bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 4)
                                        .background(Color.red)
                                        .cornerRadius(4)
                                }
                            }
                            Text(s.aciklama).font(.caption2).foregroundColor(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Button("Yaz") {
                onayAcik = true
            }
            .buttonStyle(.borderedProminent)
            .disabled(girdi.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .alert("Bu bilinmeyen cihazı değiştirebilir. Emin misiniz?", isPresented: $onayAcik) {
            Button("Vazgeç", role: .cancel) {}
            Button("Yaz", role: .destructive) {
                tarayici.yaz(servisID: servisID, karakteristikID: karakteristikID, girdi: girdi, format: format, dogrulamaIstenen: dogrula)
            }
        }
    }
}

struct BTDetayView: View {
    let cihaz: BTCihaz
    @ObservedObject var tarayici: BTTarayici
    @State private var etiketMetni: String = ""
    @State private var bulModuAcik = false
    @State private var sonBipZamani = Date.distantPast
    @State private var topluOnayAcik = false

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

    private func bulUyarisiTetikle(_ rssi: Double) {
        let simdi = Date()
        let esik: TimeInterval
        if rssi > -50 { esik = 0.4 }
        else if rssi > -65 { esik = 1.0 }
        else if rssi > -80 { esik = 2.5 }
        else { esik = 5.0 }
        guard simdi.timeIntervalSince(sonBipZamani) >= esik else { return }
        sonBipZamani = simdi
        AudioServicesPlaySystemSound(1057)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    var body: some View {
        let c = guncel
        let gecmis = tarayici.rssiGecmisiAl(c.id).map { $0.1 }
        let uyarilar = tarayici.kirmiziUyarilar(c)
        let gz = tarayici.gizlilikSkoru(c)
        let oncekiOturum = tarayici.gecmisOturumSayisi(c.id)
        let ozet = tarayici.servisOzeti
        List {
            if !uyarilar.isEmpty {
                Section("Uyarılar") {
                    ForEach(uyarilar, id: \.self) { u in
                        Label(u, systemImage: "exclamationmark.octagon.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundColor(.red)
                    }
                }
            }
            Section("Cihaz bulma modu") {
                Toggle("Bul modunu aç", isOn: $bulModuAcik)
                if bulModuAcik {
                    VStack(spacing: 6) {
                        Text("\(Int(c.rssiYumusak.rounded())) dBm")
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                        Text(yaklasikUzaklik(rssi: c.rssiYumusak).map { uzaklikSinifi($0) } ?? "veri yok (RSSI yok)")
                            .font(.title3)
                            .foregroundColor(.secondary)
                        Text("Yaklaştıkça bip/titreşim sıklaşır")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
            }
            .onChange(of: c.rssiYumusak) { _, yeni in
                guard bulModuAcik else { return }
                bulUyarisiTetikle(yeni)
            }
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
                bilgi("Önceki oturumlar", oncekiOturum == 0 ? "görülmedi" : "\(oncekiOturum) oturumda görüldü")
                if !c.servisTurleri.isEmpty {
                    bilgi("Tip", c.servisTurleri.joined(separator: ", "))
                }
                if let uyari = c.izleyiciUyarisi {
                    Label(uyari, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundColor(.red)
                }
            }
            if c.baglanabilir && ozet.acikServis > 0 {
                Section("GATT özeti") {
                    bilgi("Açık servis", "\(ozet.acikServis)")
                    bilgi("Toplam karakteristik", "\(ozet.toplamKarakteristik)")
                    bilgi("Yazılabilir karakteristik", "\(ozet.yazilabilirKarakteristik)")
                    bilgi("Bildirim veren karakteristik", "\(ozet.bildirimliKarakteristik)")
                    if let pil = ozet.pil {
                        bilgi("Pil", pil)
                    }
                    ForEach(Array(ozet.cihazBilgisi.enumerated()), id: \.offset) { _, ci in
                        bilgi(ci.0, ci.1)
                    }
                    if ozet.yazilabilirKarakteristik > 0 {
                        Text("Yazılabilir karakteristik var; bu cihazın GATT'ı kısıtlı olmayabilir.")
                            .font(.caption2)
                            .foregroundColor(.orange)
                    }
                }
            }
            if c.baglanabilir && ozet.yazilabilirKarakteristik > 0 {
                Section("Toplu yazma denemesi") {
                    if tarayici.topluDenemeCalisiyor {
                        Text("Çalışıyor: \(tarayici.topluDenemeIlerleme)")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                    Button("Tüm yazılabilir karakteristiklere test (00) yaz", role: .destructive) {
                        topluOnayAcik = true
                    }
                    .disabled(tarayici.topluDenemeCalisiyor)
                    Text("Her yazılabilir karakteristiğe 0x00 yazar, sonucu Yazma Günlüğü'ne kaydeder. Cihazı değiştirebilir, geri alınamayabilir.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .alert("Tüm yazılabilir karakteristiklere test baytı yazılacak. Bu işlem cihazı değiştirebilir. Emin misiniz?", isPresented: $topluOnayAcik) {
                    Button("Vazgeç", role: .cancel) {}
                    Button("Devam et", role: .destructive) { tarayici.topluYazmaDenemesi() }
                }
            }
            Section("Gizlilik skoru") {
                bilgi("Puan", "\(gz.puan)/100 (\(gz.sinif))")
                ForEach(Array(gz.satirlar.enumerated()), id: \.offset) { _, s in
                    bilgi(s.0, s.1)
                }
                Text("Puan tahminidir; iOS gerçek MAC adresini vermez.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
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
            HStack {
                Text(k.ad)
                    .font(.footnote.weight(.semibold))
                if k.yazilabilir {
                    Text("Yazılabilir")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Color.orange)
                        .cornerRadius(5)
                }
            }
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
            if k.yazilabilir {
                Divider()
                BTYazmaAlani(servisID: servisID, karakteristikID: k.id, tarayici: tarayici)
                if let durum = k.sonYazmaDurumu {
                    Text("Son yazma: \(durum)\(k.sonYazilanHex.map { " (\($0))" } ?? "")")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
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
