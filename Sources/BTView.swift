// Sources/BTView.swift
import SwiftUI

struct BLEView: View {
    let active: Bool
    @StateObject private var tarayici = BTTarayici()
    @State private var csvURL: URL?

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
                    Text(tarayici.ureticiListeDurumu)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Section("Cihazlar (\(tarayici.cihazlar.count))") {
                    if tarayici.cihazlar.isEmpty {
                        Text("veri yok")
                            .foregroundColor(.secondary)
                    }
                    ForEach(tarayici.cihazlar) { c in
                        if c.baglanabilir {
                            NavigationLink(destination: BTDetayView(cihaz: c, tarayici: tarayici)) {
                                BTSatir(c: c, uretici: tarayici.ureticiMetni(c), tarayici: tarayici)
                            }
                        } else {
                            BTSatir(c: c, uretici: tarayici.ureticiMetni(c), tarayici: tarayici)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("BLE")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    if let url = csvURL {
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    } else {
                        Button {
                            csvURL = tarayici.csvDisaAktar()
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onChange(of: active) { yeni in
            if !yeni && tarayici.taramaAcik { tarayici.taramayiDurdur() }
        }
    }
}

private struct BTSatir: View {
    let c: BTCihaz
    let uretici: String
    @ObservedObject var tarayici: BTTarayici

    private var uzaklikMetni: String {
        guard let m = yaklasikUzaklik(rssi: c.rssi) else { return "veri yok" }
        return String(format: "~%.1f m", m)
    }

    private var sonGorulmeMetni: String {
        let fark = Date().timeIntervalSince(c.sonGorulme)
        if fark < 1 { return "şimdi" }
        return String(format: "%.0f sn önce", fark)
    }

    private var yanindaMetni: String? {
        Date().timeIntervalSince(c.ilkGorulme) > 600 ? "10+ dk yanınızda" : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(c.ad ?? "Adsız cihaz")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Button {
                    tarayici.favoriyeEkleCikar(c.id)
                } label: {
                    Image(systemName: tarayici.favoriler.contains(c.id) ? "star.fill" : "star")
                        .foregroundColor(.yellow)
                }
                .buttonStyle(.plain)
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
            if !c.servisTurleri.isEmpty {
                Text("Tip: " + c.servisTurleri.joined(separator: ", "))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            if let y = yanindaMetni {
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
                Label(uzaklikMetni, systemImage: "ruler")
                Label(sonGorulmeMetni, systemImage: "clock")
            }
            .font(.caption)
            .foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct BTDetayView: View {
    let cihaz: BTCihaz
    @ObservedObject var tarayici: BTTarayici

    private func renk(_ k: BTKarakteristik) -> Color {
        if k.durum.hasPrefix("şifreli") { return .red }
        if k.durum.hasPrefix("okunamadı") { return .orange }
        return .secondary
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Text(tarayici.baglantiDurumu.isEmpty ? "veri yok" : tarayici.baglantiDurumu)
                        .foregroundColor(.secondary)
                    Spacer()
                    Button {
                        tarayici.favoriyeEkleCikar(cihaz.id)
                    } label: {
                        Image(systemName: tarayici.favoriler.contains(cihaz.id) ? "star.fill" : "star")
                            .foregroundColor(.yellow)
                    }
                }
                Label(tarayici.ureticiMetni(cihaz), systemImage: "building.2")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                if let uyari = cihaz.izleyiciUyarisi {
                    Label(uyari, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundColor(.red)
                }
                if !cihaz.servisTurleri.isEmpty {
                    Text("Tip: " + cihaz.servisTurleri.joined(separator: ", "))
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
            Section("RSSI Geçmişi") {
                let gecmis = tarayici.rssiGecmisiAl(cihaz.id)
                if gecmis.isEmpty {
                    Text("veri yok")
                        .foregroundColor(.secondary)
                }
                ForEach(Array(gecmis.enumerated().reversed()), id: \.offset) { _, kayit in
                    HStack {
                        Text(kayit.0, style: .time)
                        Spacer()
                        Text("\(kayit.1) dBm")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
            if tarayici.servisler.isEmpty {
                Section {
                    Text("veri yok")
                        .foregroundColor(.secondary)
                }
            }
            ForEach(tarayici.servisler) { s in
                Section("Servis \(s.id.uuidString)") {
                    if s.karakteristikler.isEmpty {
                        Text("veri yok")
                            .foregroundColor(.secondary)
                    }
                    ForEach(s.karakteristikler) { k in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(k.id.uuidString)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            if let deger = k.deger {
                                Text(deger)
                                    .font(.footnote)
                            } else {
                                Text(k.durum.isEmpty ? "veri yok" : k.durum)
                                    .font(.footnote)
                                    .foregroundColor(renk(k))
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .navigationTitle(cihaz.ad ?? "Cihaz")
        .onAppear { tarayici.baglan(cihaz) }
        .onDisappear { tarayici.baglantiyiKes() }
    }
}
