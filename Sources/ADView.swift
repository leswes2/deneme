import SwiftUI

// GEOINT sekmesi: mevcut KOGeoHub + Adres sorgu seçici
struct GeoHubSarmal: View {
    @State private var mod = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("Mod", selection: $mod) {
                Text("Koordinat / Posta").tag(0)
                Text("Adres sorgu").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 6)
            ZStack {
                KOGeoHub()
                    .opacity(mod == 0 ? 1 : 0)
                    .allowsHitTesting(mod == 0)
                    .accessibilityHidden(mod != 0)
                ADView()
                    .opacity(mod == 1 ? 1 : 0)
                    .allowsHitTesting(mod == 1)
                    .accessibilityHidden(mod != 1)
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
    }
}

struct ADView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var bolgeMetin = ""
    @State private var bolgeAdaylari: [ADYer] = []
    @State private var bolge: ADYer? = nil
    @State private var bolgeYukleniyor = false
    @State private var bolgeHata: String? = nil
    @State private var yerMetin = ""
    @State private var yerler: [ADYer] = []
    @State private var yerYukleniyor = false
    @State private var yerHata: String? = nil
    @State private var arandi = false
    @State private var siralama = 0
    @State private var secilen: ADYer? = nil

    private var gosterilen: [ADYer] {
        if siralama == 1 {
            return yerler.sorted { (a: ADYer, b: ADYer) -> Bool in
                (a.mesafeKm ?? Double.infinity) < (b.mesafeKm ?? Double.infinity)
            }
        }
        return yerler
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Adres / Bölge Sorgu").font(.title2.bold())
                    Text("Yalnızca bölge, mahalle ve sokak düzeyi. Kişi, ev veya bireysel iş yeri bilgisi çekilmez. Kaynaklar: OpenStreetMap, Overpass, Wikidata, Open-Meteo.")
                        .font(.caption).foregroundColor(.secondary)
                }
                bolgeBolumu(accent)
                if bolge != nil { yerBolumu(accent) }
                sonucBolumu(accent)
            }
            .padding(16)
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .sheet(item: $secilen) { (y: ADYer) in
            ADDetayView(yer: y, bolge: bolge)
        }
    }

    // MARK: Bölümler

    private func etiketBasligi(_ no: String, _ metin: String, _ accent: Color) -> some View {
        HStack(spacing: 8) {
            Text(no)
                .font(.caption.bold())
                .foregroundColor(.white)
                .frame(width: 20, height: 20)
                .background(accent)
                .clipShape(Circle())
            Text(metin).font(.subheadline.weight(.semibold))
        }
    }

    @ViewBuilder private func bolgeBolumu(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            etiketBasligi("1", "Bölge: il veya ilçe", accent)
            if let b = bolge {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(b.ad).font(.headline)
                        Text(b.altBaslik).font(.caption).foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("Değiştir") { bolgeyiSifirla() }
                }
                .padding(12)
                .background(Color(.secondarySystemBackground))
                .cornerRadius(12)
            } else {
                HStack(spacing: 8) {
                    TextField("Örn. Kadıköy veya İstanbul", text: $bolgeMetin)
                        .textFieldStyle(.roundedBorder)
                        .textInputAutocapitalization(.words)
                        .disableAutocorrection(true)
                        .submitLabel(.search)
                        .onSubmit { bolgeAra() }
                    Button { bolgeAra() } label: { Text("Ara") }
                        .buttonStyle(.borderedProminent)
                        .disabled(bolgeYukleniyor)
                }
                Text("İlçe seçmek sonuçları daraltır (önerilir). İl seçersen çok sayıda eşleşme çıkabilir.")
                    .font(.caption2).foregroundColor(.secondary)
                if bolgeYukleniyor {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Bölge aranıyor…").font(.caption).foregroundColor(.secondary)
                    }
                }
                if let h = bolgeHata {
                    Text("veri yok (" + h + ")").font(.caption).foregroundColor(.orange)
                }
                ForEach(bolgeAdaylari) { (b: ADYer) in
                    Button { bolgeSec(b) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.ad).font(.subheadline.weight(.semibold))
                                Text(b.altBaslik).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                        }
                        .padding(10)
                        .background(Color(.secondarySystemBackground))
                        .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private func yerBolumu(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            etiketBasligi("2", "Mahalle adı veya adres (ikisinden biri)", accent)
            HStack(spacing: 8) {
                TextField("Örn. İnönü Mahallesi 410. Sokak", text: $yerMetin)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.words)
                    .disableAutocorrection(true)
                    .submitLabel(.search)
                    .onSubmit { yerAra() }
                Button { yerAra() } label: { Text("Ara") }
                    .buttonStyle(.borderedProminent)
                    .disabled(yerYukleniyor)
            }
            Text("Kısaltmalar anlaşılır: Mah., Sk., Cd., Blv.")
                .font(.caption2).foregroundColor(.secondary)
        }
    }

    @ViewBuilder private func sonucBolumu(_ accent: Color) -> some View {
        if bolge != nil {
            VStack(alignment: .leading, spacing: 8) {
                if yerYukleniyor {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Aranıyor…").font(.caption).foregroundColor(.secondary)
                    }
                }
                if let h = yerHata {
                    Text("veri yok (" + h + ")").font(.caption).foregroundColor(.orange)
                }
                if arandi && yerler.isEmpty && yerHata == nil {
                    Text("veri yok (eşleşme bulunamadı: yazımı değiştirin veya ilçe seçin)")
                        .font(.caption).foregroundColor(.orange)
                }
                if !yerler.isEmpty {
                    HStack {
                        Text("\(yerler.count) sonuç").font(.subheadline.weight(.semibold))
                        Spacer()
                        Picker("Sırala", selection: $siralama) {
                            Text("Eşleşme").tag(0)
                            Text("Mesafe").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 180)
                    }
                    ForEach(gosterilen) { (y: ADYer) in
                        Button { secilen = y } label: {
                            satir(y, accent)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func satir(_ y: ADYer, _ accent: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: y.sinif == "highway" ? "arrow.triangle.branch" : "mappin.circle.fill")
                .foregroundColor(accent)
                .font(.title3)
            VStack(alignment: .leading, spacing: 3) {
                Text(y.ad).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                Text(y.altBaslik).font(.caption).foregroundColor(.secondary).multilineTextAlignment(.leading)
                Text(y.tamAdres).font(.caption2).foregroundColor(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                if let m = y.mesafeKm {
                    Text("Bölge merkezine " + ADHesap.fmt(m, 2) + " km (hesaplandı)")
                        .font(.caption2).foregroundColor(accent)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
    }

    // MARK: Eylemler

    private func klavyeKapat() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func bolgeyiSifirla() {
        bolge = nil
        bolgeAdaylari = []
        yerler = []
        yerMetin = ""
        yerHata = nil
        arandi = false
    }

    private func bolgeSec(_ b: ADYer) {
        klavyeKapat()
        bolge = b
        bolgeAdaylari = []
        bolgeHata = nil
        yerler = []
        yerHata = nil
        arandi = false
    }

    private func bolgeAra() {
        let q = bolgeMetin.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.count < 2 {
            bolgeHata = "en az 2 karakter girin"
            return
        }
        klavyeKapat()
        bolgeYukleniyor = true
        bolgeHata = nil
        bolgeAdaylari = []
        Task { @MainActor in
            do {
                let r = try await ADAPI.bolgeAra(q)
                bolgeAdaylari = r
                if r.isEmpty { bolgeHata = "eşleşen il veya ilçe bulunamadı" }
            } catch {
                bolgeHata = ADAPI.hataMetni(error)
            }
            bolgeYukleniyor = false
        }
    }

    private func yerAra() {
        guard let b = bolge else { return }
        let q = yerMetin.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.count < 3 {
            yerHata = "en az 3 karakter girin"
            return
        }
        klavyeKapat()
        yerYukleniyor = true
        yerHata = nil
        yerler = []
        arandi = false
        Task { @MainActor in
            do {
                let r = try await ADAPI.yerAra(q, bolge: b)
                yerler = r
            } catch {
                yerHata = ADAPI.hataMetni(error)
            }
            arandi = true
            yerYukleniyor = false
        }
    }
}

// MARK: - Ayrıntı ekranı

struct ADDetayView: View {
    let yer: ADYer
    let bolge: ADYer?
    @Environment(\.presentationMode) private var sunum
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var kartlar: [ADKart] = []
    @State private var yukleniyor = true
    @State private var kopyalandi = false

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(yer.ad).font(.headline).lineLimit(2)
                    Text(yer.altBaslik).font(.caption).foregroundColor(.secondary).lineLimit(2)
                }
                Spacer()
                Button("Kapat") { sunum.wrappedValue.dismiss() }
            }
            .padding(14)
            Divider()
            ScrollView {
                VStack(spacing: 12) {
                    eylemSatiri
                    if yukleniyor {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Canlı veriler alınıyor…").font(.caption).foregroundColor(.secondary)
                        }
                    }
                    ForEach(kartlar) { (k: ADKart) in
                        ADKartView(kart: k, accent: accent)
                    }
                }
                .padding(14)
            }
        }
        .task { await yukle() }
    }

    private var eylemSatiri: some View {
        HStack(spacing: 8) {
            Button { Task { await yukle() } } label: {
                Label("Yenile", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            Button { kopyala() } label: {
                Label(kopyalandi ? "Kopyalandı" : "Kopyala", systemImage: "doc.on.doc")
            }
            .buttonStyle(.bordered)
            if let u = URL(string: yer.osmBaglanti) {
                Link(destination: u) {
                    Label("OSM", systemImage: "safari")
                }
                .buttonStyle(.bordered)
            }
            Spacer()
        }
        .font(.footnote)
    }

    @MainActor private func yukle() async {
        yukleniyor = true
        kartlar = [ADAPI.kartAdres(yer), ADAPI.kartKonum(yer, bolge: bolge), ADAPI.kartOSM(yer)]
        let t = await ADAPI.detayYukle(yer, bolge: bolge)
        kartlar = t
        yukleniyor = false
    }

    private func rapor() -> String {
        var s = yer.ad + "\n" + yer.altBaslik + "\n"
        s += "Sorgu zamanı: " + ISO8601DateFormatter().string(from: Date()) + "\n"
        for k in kartlar {
            s += "\n[" + k.baslik + " — " + k.durumMetni + "]\n"
            for r in k.satirlar {
                s += r.etiket + ": " + r.deger + "\n"
            }
        }
        return s
    }

    private func kopyala() {
        UIPasteboard.general.string = rapor()
        kopyalandi = true
    }
}

struct ADKartView: View {
    let kart: ADKart
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: kart.ikon).foregroundColor(accent)
                Text(kart.baslik).font(.subheadline.weight(.semibold))
                Spacer()
                if !kart.yokMu {
                    Text(kart.durumMetni)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(accent.opacity(0.18))
                        .cornerRadius(6)
                }
            }
            if kart.yokMu {
                Text(kart.durumMetni).font(.caption).foregroundColor(.orange)
            }
            ForEach(kart.satirlar) { (r: ADSatir) in
                HStack(alignment: .top, spacing: 8) {
                    Text(r.etiket)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(width: 120, alignment: .leading)
                    Text(r.deger)
                        .font(.system(size: 13))
                        .foregroundColor(r.deger.hasPrefix("veri yok") ? .orange : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .cornerRadius(12)
    }
}
