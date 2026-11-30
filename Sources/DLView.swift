import SwiftUI
import UniformTypeIdentifiers

struct DLPaylasOge: Identifiable {
    let id = UUID()
    let url: URL
}

struct DLPaylasView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct DLHarita: View {
    let cihazlar: [DLCihaz]
    let izinli: Set<String>
    let accent: Color

    var body: some View {
        GeometryReader { g in
            let merkez = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
            let yaricap = min(g.size.width, g.size.height) / 2 - 30
            ZStack {
                ForEach(Array(cihazlar.enumerated()), id: \.element.id) { i, d in
                    let aci = 2 * Double.pi * Double(i) / Double(max(cihazlar.count, 1)) - Double.pi / 2
                    let p = CGPoint(x: merkez.x + yaricap * CGFloat(cos(aci)),
                                    y: merkez.y + yaricap * CGFloat(sin(aci)))
                    Path { yol in
                        yol.move(to: merkez)
                        yol.addLine(to: p)
                    }
                    .stroke(accent.opacity(0.4), lineWidth: 1)
                    Circle()
                        .fill(izinli.contains(d.cihazId) ? Color.green : Color.orange)
                        .frame(width: 14, height: 14)
                        .position(p)
                    Text(d.isim)
                        .font(.caption2)
                        .position(x: p.x, y: p.y + 16)
                }
                Circle()
                    .fill(accent)
                    .frame(width: 20, height: 20)
                    .position(merkez)
                Text("Ben")
                    .font(.caption2.bold())
                    .position(x: merkez.x, y: merkez.y + 18)
            }
        }
        .frame(height: 230)
    }
}

struct DLView: View {
    @ObservedObject private var motor = DLMotor.ortak
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var hedef = "tum"
    @State private var metin = ""
    @State private var sifreAlani = ""
    @State private var ortakNot = ""
    @State private var dosyaSec = false
    @State private var paylas: DLPaylasOge?

    private var bekleyenler: [DLCihaz] {
        var gorulen = Set<String>()
        return motor.cihazlar
            .filter { !motor.izinli.contains($0.cihazId) && !motor.engelli.contains($0.cihazId) }
            .filter { gorulen.insert($0.cihazId).inserted }
    }

    private var izinliCihazlar: [DLCihaz] {
        motor.cihazlar.filter { motor.izinli.contains($0.cihazId) }
    }

    private var izinliBenzersiz: [DLCihaz] {
        var g = Set<String>()
        return izinliCihazlar.filter { g.insert($0.cihazId).inserted }
    }

    private var haritaCihazlari: [DLCihaz] {
        var g = Set<String>()
        return motor.cihazlar.filter { g.insert($0.cihazId).inserted }
    }

    private func gecikmeMetni(_ c: DLCihaz) -> String {
        if let ms = motor.gecikme[c.id] { return "\(ms) ms" }
        return "ölçülüyor…"
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(spacing: 10) {
                ATCard(title: "Durum — aktif cihaz: \(haritaCihazlari.count)", accent: accent) {
                    ATRow(key: "Tarama", value: motor.durum)
                    ATRow(key: "Yayın", value: motor.yayinDurum)
                    ATRow(key: "Bu cihazın ID'si", value: motor.benimId)
                }

                ATCard(title: "Ağ haritası", accent: accent) {
                    if haritaCihazlari.isEmpty {
                        Text("Henüz cihaz yok").font(.footnote).foregroundColor(.gray)
                    } else {
                        DLHarita(cihazlar: haritaCihazlari, izinli: motor.izinli, accent: accent)
                    }
                }

                ATCard(title: "Yayın rolleri", accent: accent) {
                    ForEach(DLMotor.tumRoller, id: \.self) { rol in
                        Toggle(rol, isOn: Binding(
                            get: { motor.roller.contains(rol) },
                            set: { motor.rolDegistir(rol, $0) }
                        ))
                        .tint(accent)
                    }
                }

                ATCard(title: "Şifreli kanal (ortak şifre)", accent: accent) {
                    ATRow(key: "Şu anki şifre", value: motor.sifre)
                    SecureField("Yeni ortak şifre", text: $sifreAlani)
                        .textFieldStyle(.roundedBorder)
                    Button("Şifreyi kaydet") {
                        motor.sifreKaydet(sifreAlani)
                        sifreAlani = ""
                    }
                    .buttonStyle(.bordered)
                    Text("Tüm cihazlarda aynı olmalı.").font(.caption2).foregroundColor(.gray)
                }

                ATCard(title: "Onay bekleyenler (\(bekleyenler.count))", accent: accent) {
                    if bekleyenler.isEmpty {
                        Text("Bekleyen cihaz yok").font(.footnote).foregroundColor(.gray)
                    }
                    ForEach(bekleyenler) { c in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(c.isim).font(.subheadline.bold())
                            ATRow(key: "ID / Platform", value: "\(c.cihazId) / \(c.platform)")
                            ATRow(key: "IP", value: c.ip)
                            HStack {
                                Button("İzin ver") { motor.izinVer(c.cihazId) }
                                    .buttonStyle(.borderedProminent)
                                    .tint(accent)
                                Button("Reddet") { motor.reddet(c.cihazId) }
                                    .buttonStyle(.bordered)
                                    .tint(.red)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                ATCard(title: "İzinli cihazlar (\(izinliCihazlar.count))", accent: accent) {
                    if izinliCihazlar.isEmpty {
                        Text("İzinli ve çevrimiçi cihaz yok").font(.footnote).foregroundColor(.gray)
                    }
                    ForEach(izinliCihazlar) { c in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.isim).font(.subheadline.bold())
                            ATRow(key: "IP", value: c.ip)
                            ATRow(key: "Platform / Rol", value: "\(c.platform) / \(c.rol)")
                            ATRow(key: "Gecikme", value: gecikmeMetni(c))
                            ATRow(key: "ID / Sürüm", value: "\(c.cihazId) / v\(c.surum)")
                        }
                        .padding(.vertical, 4)
                    }
                }

                ATCard(title: "Mesaj / komut / dosya", accent: accent) {
                    Picker("Hedef", selection: $hedef) {
                        Text("Tümü (grup)").tag("tum")
                        ForEach(izinliBenzersiz) { c in
                            Text(c.isim).tag(c.cihazId)
                        }
                    }
                    .pickerStyle(.menu)
                    TextField("Mesaj yaz", text: $metin)
                        .textFieldStyle(.roundedBorder)
                    HStack {
                        Button("Mesaj") {
                            if !metin.isEmpty {
                                motor.mesajGonder("mesaj", govde: metin, to: hedef)
                                metin = ""
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                        Button("Sinyal") {
                            motor.mesajGonder("sinyal", govde: metin.isEmpty ? "sinyal" : metin, to: hedef)
                        }
                        .buttonStyle(.bordered)
                        Menu("Komut") {
                            Button("Titret") { motor.mesajGonder("komut", govde: "titret", to: hedef) }
                            Button("Uyarı") { motor.mesajGonder("komut", govde: "uyari", to: hedef) }
                            Button("Bilgi iste") { motor.mesajGonder("komut", govde: "bilgi", to: hedef) }
                        }
                        .buttonStyle(.bordered)
                    }
                    Button("Dosya seç ve gönder") { dosyaSec = true }
                        .buttonStyle(.bordered)
                }

                ATCard(title: "Gelen mesajlar", accent: accent) {
                    if !motor.sonSinyal.isEmpty {
                        Text("🔔 \(motor.sonSinyal)").font(.footnote.bold())
                    }
                    if motor.mesajlar.isEmpty {
                        Text("Mesaj yok").font(.footnote).foregroundColor(.gray)
                    }
                    ForEach(Array(motor.mesajlar.prefix(15).enumerated()), id: \.offset) { _, o in
                        Text(o).font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                ATCard(title: "Dosya kuyruğu (\(motor.aktarimlar.count))", accent: accent) {
                    if motor.aktarimlar.isEmpty {
                        Text("Aktarım yok").font(.footnote).foregroundColor(.gray)
                    }
                    ForEach(motor.aktarimlar) { a in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(a.ad) → \(a.hedef)").font(.footnote.bold())
                            ProgressView(value: a.toplam > 0 ? min(Double(a.gonderilen) / Double(a.toplam), 1) : 0)
                                .tint(accent)
                            Text(a.durum).font(.caption2).foregroundColor(.gray)
                        }
                    }
                    if !motor.aktarimlar.isEmpty {
                        Button("Bitenleri temizle") { motor.aktarimTemizle() }
                            .buttonStyle(.bordered)
                    }
                    if !motor.alinanlar.isEmpty {
                        Text("Alınan dosyalar").font(.caption.bold())
                        ForEach(Array(motor.alinanlar.prefix(10).enumerated()), id: \.offset) { _, o in
                            Text(o).font(.system(.caption2, design: .monospaced))
                        }
                    }
                }

                ATCard(title: "Durum senkronizasyonu", accent: accent) {
                    TextField("Ortak not", text: $ortakNot)
                        .textFieldStyle(.roundedBorder)
                    Button("Tüm cihazlara yay") {
                        motor.ayarDegistir("not", ortakNot)
                    }
                    .buttonStyle(.bordered)
                    ATRow(key: "Senkron not", value: motor.ortakAyarlar["not"] ?? "-")
                }

                ATCard(title: "Tarama karşılaştırma", accent: accent) {
                    Text(motor.farkRaporu).font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Önceki taramayla karşılaştır") { motor.taramaKarsilastir() }
                        .buttonStyle(.bordered)
                }

                ATCard(title: "İzin listesi (\(motor.izinli.count)) / Reddedilen (\(motor.engelli.count))", accent: accent) {
                    if motor.izinli.isEmpty && motor.engelli.isEmpty {
                        Text("Liste boş").font(.footnote).foregroundColor(.gray)
                    }
                    ForEach(motor.izinli.sorted(), id: \.self) { id in
                        HStack {
                            Text("✓ \(id)").font(.system(.footnote, design: .monospaced))
                            Spacer()
                            Button("Çıkar") { motor.unut(id) }
                                .buttonStyle(.bordered)
                        }
                    }
                    ForEach(motor.engelli.sorted(), id: \.self) { id in
                        HStack {
                            Text("✗ \(id)").font(.system(.footnote, design: .monospaced))
                            Spacer()
                            Button("Çıkar") { motor.unut(id) }
                                .buttonStyle(.bordered)
                        }
                    }
                }

                ATCard(title: "Geçmiş (olay kaydı)", accent: accent) {
                    if motor.log.isEmpty {
                        Text("Kayıt yok").font(.footnote).foregroundColor(.gray)
                    }
                    ForEach(Array(motor.log.prefix(30).enumerated()), id: \.offset) { _, o in
                        Text(o).font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack {
                        Button("Dışa aktar .txt") {
                            if let u = motor.disaAktar(json: false) { paylas = DLPaylasOge(url: u) }
                        }
                        .buttonStyle(.bordered)
                        Button("Dışa aktar .json") {
                            if let u = motor.disaAktar(json: true) { paylas = DLPaylasOge(url: u) }
                        }
                        .buttonStyle(.bordered)
                    }
                    if !motor.log.isEmpty {
                        Button("Geçmişi temizle") { motor.logTemizle() }
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
        .fileImporter(isPresented: $dosyaSec, allowedContentTypes: [.item], allowsMultipleSelection: true) { sonuc in
            if case .success(let urller) = sonuc {
                motor.dosyaEkle(urller, hedef: hedef)
            }
        }
        .sheet(item: $paylas) { o in
            DLPaylasView(url: o.url)
        }
        .onAppear { motor.baslatEgerGerekirse() }
    }
}
