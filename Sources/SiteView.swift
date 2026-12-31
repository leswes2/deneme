// Sources/SiteView.swift
import SwiftUI
import UIKit

struct SiteView: View {
    @ObservedObject private var site = SiteManager.shared
    @State private var showClear = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button(site.running ? "Kapat" : "Aç") {
                        if site.running { site.stop() } else { site.start() }
                    }
                    Text(site.status).foregroundColor(.secondary)
                }
                if !site.link.isEmpty {
                    Section("Link") {
                        Text(site.link).textSelection(.enabled)
                        Button("Kopyala") { UIPasteboard.general.string = site.link }
                    }
                }
                Section("Ziyaretçiler (\(site.visitors.count))") {
                    if site.visitors.isEmpty {
                        Text("Kayıt yok").foregroundColor(.secondary)
                    } else {
                        Button(role: .destructive) {
                            showClear = true
                        } label: {
                            Text("Tümünü Sil")
                        }
                    }
                    ForEach(site.visitors) { v in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(v.ip).font(.headline).textSelection(.enabled)
                                if !v.countryCode.isEmpty {
                                    Text(v.countryCode)
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.2))
                                        .cornerRadius(4)
                                }
                                if v.isProxy {
                                    Text("VPN")
                                        .font(.caption2)
                                        .foregroundColor(.red)
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    site.remove(id: v.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                            }
                            Text(v.agent)
                                .font(.caption)
                                .lineLimit(2)
                            Text(v.date, style: .time)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            DisclosureGroup("Detay") {
                                VStack(alignment: .leading, spacing: 4) {
                                    if !v.country.isEmpty { Text("Ülke: \(v.country)").font(.caption) }
                                    if !v.method.isEmpty || !v.path.isEmpty { Text("\(v.method) \(v.path)").font(.caption) }
                                    if !v.query.isEmpty { Text("Query: \(v.query)").font(.caption) }
                                    if !v.language.isEmpty { Text("Dil: \(v.language)").font(.caption) }
                                    if !v.referer.isEmpty { Text("Geldiği yer: \(v.referer)").font(.caption) }
                                    if !v.deviceInfo.isEmpty {
                                        Text(formatInfo(v.deviceInfo)).font(.caption2).foregroundColor(.secondary)
                                    }
                                    if !v.headerNames.isEmpty {
                                        Text("Başlıklar: \(v.headerNames)").font(.caption2).foregroundColor(.secondary)
                                    }
                                }
                            }
                            .font(.caption)
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                site.remove(id: v.id)
                            } label: {
                                Label("Sil", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Site")
            .confirmationDialog("Tüm ziyaretçiler silinsin mi?", isPresented: $showClear, titleVisibility: .visible) {
                Button("Sil", role: .destructive) { site.clear() }
                Button("Vazgeç", role: .cancel) {}
            }
        }
    }

    private func formatInfo(_ json: String) -> String {
        guard let data = json.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return json
        }
        var out: [String] = []
        if let w = obj["scrW"], let h = obj["scrH"] {
            var s = "Ekran: \(w)x\(h)"
            if let d = obj["dpr"] { s += " @\(d)x" }
            if let c = obj["colorDepth"] { s += " (\(c)bit)" }
            out.append(s)
        }
        if let gv = obj["gpuVendor"], let gr = obj["gpuRenderer"] {
            out.append("GPU: \(gv) / \(gr)")
        }
        if let c = obj["cores"] { out.append("CPU: \(c) çekirdek") }
        if let m = obj["mem"] { out.append("RAM: ~\(m) GB") }
        if let t = obj["touch"] { out.append("Dokunmatik: \(t)") }
        if let l = obj["lang"] { out.append("Dil: \(l)") }
        if let tz = obj["tz"] { out.append("Saat dilimi: \(tz)") }
        if let p = obj["platform"] { out.append("Platform: \(p)") }
        if let v = obj["vendor"] { out.append("Üretici: \(v)") }
        if let b = obj["battLevel"], let ch = obj["battCharging"] {
            let pct = Int((b as? Double ?? 0) * 100)
            out.append("Pil: %\(pct) \( (ch as? Bool ?? false) ? "(şarj)" : "")")
        }
        if let ct = obj["connType"] { out.append("Ağ: \(ct)") }
        if let url = obj["url"] { out.append("URL: \(url)") }
        return out.joined(separator: "\n")
    }
}
