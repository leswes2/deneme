// Sources/BTView.swift
import SwiftUI

struct BLEView: View {
    let active: Bool
    @StateObject private var tarayici = BTTarayici()

    var body: some View {
        NavigationView {
            List {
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
                }
                Section("Cihazlar (\(tarayici.cihazlar.count))") {
                    if tarayici.cihazlar.isEmpty {
                        Text("veri yok")
                            .foregroundColor(.secondary)
                    }
                    ForEach(tarayici.cihazlar) { c in
                        BTSatir(c: c)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("BLE")
        }
        .navigationViewStyle(.stack)
        .onChange(of: active) { yeni in
            if !yeni && tarayici.taramaAcik { tarayici.taramayiDurdur() }
        }
    }
}

private struct BTSatir: View {
    let c: BTCihaz

    private var uzaklikMetni: String {
        guard let m = yaklasikUzaklik(rssi: c.rssi) else { return "veri yok" }
        return String(format: "~%.1f m", m)
    }

    private var sonGorulmeMetni: String {
        let fark = Date().timeIntervalSince(c.sonGorulme)
        if fark < 1 { return "şimdi" }
        return String(format: "%.0f sn önce", fark)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(c.ad ?? "Adsız cihaz")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                if c.baglanabilir {
                    Text("Bağlanabilir")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.18))
                        .cornerRadius(6)
                }
            }
            Text(c.id.uuidString)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
            HStack(spacing: 12) {
                Label("\(c.rssi) dBm", systemImage: "antenna.radiowaves.left.and.right")
                Label(uzaklikMetni, systemImage: "ruler")
                Label(sonGorulmeMetni, systemImage: "clock")
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}
