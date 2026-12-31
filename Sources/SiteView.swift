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
        if let o = obj["scrOrient"] as? String {
            var s = "Yön: \(o)"
            if let a = obj["scrAngle"] { s += " (\(a)°)" }
            out.append(s)
        }
        if let vw = obj["vvW"], let vh = obj["vvH"] {
            var s = "Görünür: \(vw)x\(vh)"
            if let sc = obj["vvScale"] { s += " ölçek \(sc)" }
            out.append(s)
        }
        if let gv = obj["gpuVendor"], let gr = obj["gpuRenderer"] {
            out.append("GPU: \(gv) / \(gr)")
        }
        if let glv = obj["glVersion"] as? String {
            var s = "WebGL: \(glv)"
            if let mt = obj["glMaxTex"] { s += " maxTex \(mt)" }
            if let g2 = obj["webgl2"] as? Bool { s += g2 ? " webgl2✓" : " webgl2✗" }
            out.append(s)
        }
        if let c = obj["cores"] { out.append("CPU: \(c) çekirdek") }
        if let m = obj["mem"] { out.append("RAM: ~\(m) GB") }
        if let t = obj["touch"] { out.append("Dokunmatik: \(t)") }
        if let pc = obj["pointerCoarse"] as? Bool, let pf = obj["pointerFine"] as? Bool {
            out.append("İşaretçi: \(pc ? "coarse" : "")\(pc && pf ? "/" : "")\(pf ? "fine" : "")")
        }
        if let l = obj["lang"] as? String {
            var s = "Dil: \(l)"
            if let ls = obj["langs"] as? String, !ls.isEmpty { s += " (\(ls))" }
            out.append(s)
        }
        if let tz = obj["tz"] as? String {
            var s = "Saat dilimi: \(tz)"
            if let off = obj["tzOffset"] { s += " (UTC\(off))" }
            out.append(s)
        }
        if let p = obj["platform"] { out.append("Platform: \(p)") }
        if let v = obj["vendor"] { out.append("Üretici: \(v)") }
        if let uad = obj["uadPlatform"] as? String {
            var s = "UA-CH: \(uad)"
            if let mob = obj["uadMobile"] as? Bool { s += mob ? " mobil" : " masaüstü" }
            out.append(s)
        }
        if let arch = obj["uadArch"] as? String, !arch.isEmpty {
            var s = "Mimari: \(arch)"
            if let bits = obj["uadBits"] { s += " \(bits)bit" }
            out.append(s)
        }
        if let model = obj["uadModel"] as? String, !model.isEmpty {
            out.append("Model: \(model)")
        }
        if let pv = obj["uadPlatformVer"] as? String, !pv.isEmpty {
            out.append("Platform sürümü: \(pv)")
        }
        if let b = obj["battLevel"], let ch = obj["battCharging"] {
            var s = "Pil: %\(Int((b as? Double ?? 0) * 100))"
            if (ch as? Bool ?? false) { s += " (şarj)" }
            if let ct = obj["battChargingTime"] as? Double, ct > 0 { s += " şarj süresi \(Int(ct))sn" }
            if let dt = obj["battDischargingTime"] as? Double, dt > 0 { s += " kalan \(Int(dt))sn" }
            out.append(s)
        }
        if let ct = obj["connType"] as? String {
            var s = "Ağ: \(ct)"
            if let cd = obj["connDown"] { s += " ↓\(cd)Mb" }
            if let cr = obj["connRtt"] { s += " rtt \(cr)ms" }
            if let cs = obj["connSave"] as? Bool { s += cs ? " tasarruf" : "" }
            out.append(s)
        }
        if let codecs = [
            ("codecH264", "H264"), ("codecVP9", "VP9"), ("codecAV1", "AV1")
        ].compactMap({ (k, name) -> String? in
            guard let ok = obj[k] as? Bool, ok else { return nil }
            return name
        }) as [String]?, !codecs.isEmpty {
            out.append("Codec: \(codecs.joined(separator: ", "))")
        }
        if let q = obj["storageQuota"], let u = obj["storageUsage"] {
            out.append("Depolama: kullanılan \(u) / kota \(q)")
        }
        if let a = obj["mediaAudioIn"], let ao = obj["mediaAudioOut"], let v = obj["mediaVideoIn"] {
            out.append("Medya: ses-in \(a), ses-out \(ao), video-in \(v)")
        }
        if let ck = obj["cookie"] as? Bool { out.append("Çerez: \(ck ? "açık" : "kapalı")") }
        if let dnt = obj["dnt"] as? String, !dnt.isEmpty { out.append("DNT: \(dnt)") }
        if let pl = obj["plugins"] { out.append("Eklenti: \(pl)") }
        if let mt = obj["mimeTypes"] { out.append("MIME: \(mt)") }
        if let hl = obj["jsHeapLimit"], let hu = obj["jsHeapUsed"] {
            out.append("JS heap: \(hu) / \(hl)")
        }
        if let pl = obj["pageLoadMs"] { out.append("Sayfa yükleme: \(pl)ms") }
        if let url = obj["url"] { out.append("URL: \(url)") }
        return out.joined(separator: "\n")
    }
}
