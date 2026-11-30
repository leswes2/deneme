import SwiftUI

struct DLView: View {
    @ObservedObject private var motor = DLMotor.ortak
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    private var bekleyenler: [DLCihaz] {
        var gorulen = Set<String>()
        return motor.cihazlar
            .filter { !motor.izinli.contains($0.cihazId) && !motor.engelli.contains($0.cihazId) }
            .filter { gorulen.insert($0.cihazId).inserted }
    }

    private var izinliCihazlar: [DLCihaz] {
        motor.cihazlar.filter { motor.izinli.contains($0.cihazId) }
    }

    private func gecikmeMetni(_ c: DLCihaz) -> String {
        if let ms = motor.gecikme[c.id] { return "\(ms) ms" }
        return "ölçülüyor…"
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(spacing: 10) {
                ATCard(title: "Durum", accent: accent) {
                    ATRow(key: "Tarama", value: motor.durum)
                    ATRow(key: "Yayın", value: motor.yayinDurum)
                    ATRow(key: "Bu cihazın ID'si", value: motor.benimId)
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

                ATCard(title: "Geçmiş (görünme / kaybolma)", accent: accent) {
                    if motor.log.isEmpty {
                        Text("Kayıt yok").font(.footnote).foregroundColor(.gray)
                    }
                    ForEach(Array(motor.log.prefix(30).enumerated()), id: \.offset) { _, o in
                        Text(o).font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if !motor.log.isEmpty {
                        Button("Geçmişi temizle") { motor.logTemizle() }
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
        .onAppear { motor.baslatEgerGerekirse() }
    }
}
