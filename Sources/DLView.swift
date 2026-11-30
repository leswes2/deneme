import SwiftUI

struct DLView: View {
    @ObservedObject private var motor = DLMotor.ortak
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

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
                ATCard(title: "Cihazlar (\(motor.cihazlar.count))", accent: accent) {
                    if motor.cihazlar.isEmpty {
                        Text("Henüz cihaz bulunamadı").font(.footnote).foregroundColor(.gray)
                    }
                    ForEach(motor.cihazlar) { c in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.isim).font(.subheadline.bold())
                            ATRow(key: "IP", value: c.ip)
                            ATRow(key: "Platform / Rol", value: "\(c.platform) / \(c.rol)")
                            ATRow(key: "ID / Sürüm", value: "\(c.cihazId) / v\(c.surum)")
                        }
                        .padding(.vertical, 4)
                    }
                }
                ATCard(title: "Canlı olaylar", accent: accent) {
                    if motor.olaylar.isEmpty {
                        Text("Olay yok").font(.footnote).foregroundColor(.gray)
                    }
                    ForEach(Array(motor.olaylar.prefix(20).enumerated()), id: \.offset) { _, o in
                        Text(o).font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .onAppear { motor.baslatEgerGerekirse() }
    }
}
