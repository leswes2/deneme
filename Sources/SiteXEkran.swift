// Sources/SiteXEkran.swift
import SwiftUI
import UIKit

struct SiteXPaylas: Identifiable {
    let id = UUID()
    let url: URL
}

struct SiteXEkran: View {
    var active: Bool = true
    @StateObject private var c = SiteXCekirdek()
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("accent2On") private var accent2On = false
    @AppStorage("accent2Hex") private var accent2Hex = Theme.defaultHex2
    @AppStorage("glowOn") private var glowOn = false
    @AppStorage("glowLevel") private var glowLevel = 8.0

    @State private var giris = ""
    @State private var arama = ""
    @State private var siralama = 0
    @State private var secimModu = false
    @State private var secili: Set<String> = []
    @State private var acik: Set<String> = []
    @State private var seciliSilOnay = false
    @State private var hepsiSilOnay = false
    @State private var cikisOnay = false
    @State private var tokenSilOnay = false
    @State private var tokenSheet = false
    @State private var tokenGirisi = ""
    @State private var paylas: SiteXPaylas? = nil
    @State private var kopyalandi = false

    private let zamanlayici = Timer.publish(every: 4, on: .main, in: .common).autoconnect()

    private var accent: Color { Color(hex: accentHex) }
    private var accent2: Color { Color(hex: accent2On ? accent2Hex : accentHex) }
    private var grad: LinearGradient { Theme.gradient(accentHex, accent2On ? accent2Hex : nil) }
    private var kart: Color { Color(.secondarySystemBackground) }

    var body: some View {
        VStack(spacing: 0) {
            if c.kurulu {
                ana.sheet(isPresented: $tokenSheet) { tokenSayfa }
            } else {
                kurulum
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .onAppear { if active && c.kurulu { Task { await c.yenile(zorla: true) } } }
        .onChange(of: active) { a in if a && c.kurulu { Task { await c.yenile(zorla: true) } } }
        .onReceive(zamanlayici) { _ in
            if active && c.kurulu && !c.islemde && !c.uyandiriliyor { Task { await c.yenile() } }
        }
        .sheet(item: $paylas) { p in ActivityView(items: [p.url]) }
        .confirmationDialog("Seçilen \(secili.count) IP silinsin mi?", isPresented: $seciliSilOnay, titleVisibility: .visible) {
            Button("Sil", role: .destructive) {
                let l = Array(secili)
                Task { await c.sil(ipler: l); secili = []; secimModu = false }
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .confirmationDialog("TÜM loglar silinsin mi? Geri alınamaz.", isPresented: $hepsiSilOnay, titleVisibility: .visible) {
            Button("Hepsini sil", role: .destructive) {
                Task { await c.silHepsi(); secili = []; secimModu = false }
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .confirmationDialog("Kayıtlı adres ve anahtar silinsin mi?", isPresented: $cikisOnay, titleVisibility: .visible) {
            Button("Çıkış yap", role: .destructive) { c.cikis(); secili = []; secimModu = false }
            Button("Vazgeç", role: .cancel) {}
        }
        .confirmationDialog("GitHub token silinsin mi?", isPresented: $tokenSilOnay, titleVisibility: .visible) {
            Button("Token'ı sil", role: .destructive) { c.tokenSil() }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    // MARK: Kurulum
    private var kurulum: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Site").font(.system(size: 26, weight: .bold))
                Text("Adres ve anahtarı tek kutuya şu biçimde yapıştır:")
                    .font(.subheadline).foregroundColor(.secondary)
                Text("adres|anahtar")
                    .font(.system(size: 14, design: .monospaced)).foregroundColor(accent)
                TextField("adres|anahtar", text: $giris)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(kart))
                HStack(spacing: 10) {
                    Button {
                        if let s = UIPasteboard.general.string { giris = s }
                    } label: {
                        Label("Panodan yapıştır", systemImage: "doc.on.clipboard")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .overlay(Capsule().stroke(grad, lineWidth: 1.5))
                            .foregroundColor(accent)
                    }.buttonStyle(.plain)
                    Button {
                        if c.kaydet(giris) {
                            giris = ""
                            Haptics.success()
                            Task { await c.yenile(zorla: true) }
                        } else { Haptics.error() }
                    } label: {
                        Label("Kaydet", systemImage: "checkmark")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .overlay(Capsule().stroke(grad, lineWidth: 1.5))
                            .foregroundColor(accent)
                            .neonGlow(accent, on: glowOn, level: glowLevel)
                    }.buttonStyle(.plain)
                }
                if let h = c.hataMetni {
                    Text(h).font(.footnote).foregroundColor(accent2)
                }
            }
            .padding(16)
        }
    }

    // MARK: GitHub token sayfası
    private var tokenSayfa: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("GitHub token").font(.system(size: 22, weight: .bold))
            Text("Codespace uyuyunca uygulama kendini uyandırsın diye. Token sadece bu telefonda, Keychain'de saklanır.")
                .font(.subheadline).foregroundColor(.secondary)
            SecureField("github_pat_...", text: $tokenGirisi)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(kart))
            HStack(spacing: 10) {
                Button {
                    if let s = UIPasteboard.general.string { tokenGirisi = s }
                } label: {
                    Label("Panodan yapıştır", systemImage: "doc.on.clipboard")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .overlay(Capsule().stroke(grad, lineWidth: 1.5))
                        .foregroundColor(accent)
                }.buttonStyle(.plain)
                Button {
                    if c.tokenKaydet(tokenGirisi) {
                        tokenGirisi = ""
                        tokenSheet = false
                        Haptics.success()
                    } else { Haptics.error() }
                } label: {
                    Label("Kaydet", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .overlay(Capsule().stroke(grad, lineWidth: 1.5))
                        .foregroundColor(accent)
                }.buttonStyle(.plain)
            }
            if let h = c.hataMetni {
                Text(h).font(.footnote).foregroundColor(accent2)
            }
            Spacer()
        }
        .padding(16)
        .background(Color(.systemBackground).ignoresSafeArea())
    }

    // MARK: Ana ekran
    private var ana: some View {
        VStack(spacing: 0) {
            ust
            ScrollView {
                LazyVStack(spacing: 12) {
                    if let h = c.hataMetni { hataBanner(h) }
                    else if c.uyandiriliyor { hataBanner("Uyandırılıyor…") }
                    tunelKart
                    ozetKart
                    filtre
                    listeIcerik
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 16)
            }
            .refreshable { await c.yenile(zorla: true) }
            if secimModu { secimBar }
        }
    }

    private var ust: some View {
        HStack(spacing: 10) {
            Text("Site").font(.system(size: 26, weight: .bold))
            Image(systemName: c.bagli ? "circle.fill" : "circle")
                .font(.system(size: 9))
                .foregroundColor(c.bagli ? accent : .secondary)
                .neonGlow(accent, on: glowOn && c.bagli, level: glowLevel)
            if c.yukleniyor || c.islemde || c.uyandiriliyor { ProgressView().scaleEffect(0.8) }
            Spacer()
            Menu {
                Button { Task { await c.yenile(zorla: true) } } label: { Label("Yenile", systemImage: "arrow.clockwise") }
                if c.tokenVar {
                    Button { Task { await c.uyandir() } } label: { Label("Codespace'i uyandır", systemImage: "power") }
                }
                Button {
                    secimModu.toggle(); if !secimModu { secili = [] }
                } label: { Label(secimModu ? "Seçimi kapat" : "Seç", systemImage: "checkmark.circle") }
                Button { Task { await c.modDegistir("ayri") } } label: {
                    Label("Ayrı dosya (IP başına)", systemImage: c.mod == "ayri" ? "checkmark" : "circle")
                }
                Button { Task { await c.modDegistir("tek") } } label: {
                    Label("Tek dosya (hepsi)", systemImage: c.mod == "tek" ? "checkmark" : "circle")
                }
                Button { indir([]) } label: { Label("Tüm logu indir", systemImage: "square.and.arrow.down") }
                Button { tokenSheet = true } label: {
                    Label(c.tokenVar ? "GitHub token değiştir" : "GitHub token gir", systemImage: "key")
                }
                if c.tokenVar {
                    Button(role: .destructive) { tokenSilOnay = true } label: { Label("GitHub token sil", systemImage: "key.slash") }
                }
                Button(role: .destructive) { hepsiSilOnay = true } label: { Label("Hepsini sil", systemImage: "trash") }
                Button(role: .destructive) { cikisOnay = true } label: { Label("Adres/anahtarı sil", systemImage: "rectangle.portrait.and.arrow.right") }
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 24)).foregroundColor(accent)
            }
        }
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 8)
    }

    private func hataBanner(_ h: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(accent2)
                Text(h).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
            }
            if c.uyandiriliyor {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.8)
                    Text(c.uyandirmaMetni ?? "Uyandırılıyor…").font(.footnote).foregroundColor(.secondary)
                }
            } else {
                HStack(spacing: 18) {
                    Button { Task { await c.yenile(zorla: true) } } label: {
                        Text("Tekrar dene").font(.footnote.weight(.semibold)).foregroundColor(accent)
                    }.buttonStyle(.plain)
                    if c.tokenVar {
                        Button { Task { await c.uyandir() } } label: {
                            Text("Uyandır").font(.footnote.weight(.semibold)).foregroundColor(accent)
                        }.buttonStyle(.plain)
                    } else {
                        Button { tokenSheet = true } label: {
                            Text("Token gir").font(.footnote.weight(.semibold)).foregroundColor(accent)
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(kart))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent2.opacity(0.5), lineWidth: 1))
    }

    private var tunelKart: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: c.tunelAcik ? "antenna.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                    .foregroundColor(c.tunelAcik ? accent : .secondary)
                    .neonGlow(accent, on: glowOn && c.tunelAcik, level: glowLevel)
                Text(c.aciliyor ? "Açılıyor…" : (c.tunelAcik ? "Site açık" : "Site kapalı")).font(.headline)
                Spacer()
                Button {
                    Task { if c.tunelAcik { await c.tunelKapat() } else { await c.tunelAc() } }
                } label: {
                    Text(c.tunelAcik ? "Kapat" : "Aç")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18).padding(.vertical, 8)
                        .overlay(Capsule().stroke(grad, lineWidth: 1.5))
                        .foregroundColor(accent)
                }
                .buttonStyle(.plain)
                .disabled(c.islemde || c.aciliyor || c.uyandiriliyor)
            }
            if let l = c.link, c.tunelAcik {
                HStack(spacing: 12) {
                    Text(l).font(.system(size: 13, design: .monospaced))
                        .lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        UIPasteboard.general.string = l
                        Haptics.success()
                        kopyalandi = true
                        Task {
                            try? await Task.sleep(nanoseconds: 1_500_000_000)
                            kopyalandi = false
                        }
                    } label: {
                        Text(kopyalandi ? "Kopyalandı" : "Kopyala")
                            .font(.footnote.weight(.semibold)).foregroundColor(accent)
                    }.buttonStyle(.plain)
                    ShareButton(item: l) {
                        Image(systemName: "square.and.arrow.up").foregroundColor(accent)
                    }
                }
            }
            if let s = c.sonYenileme {
                Text("Son yenileme: " + String(Stamp.format(s).suffix(8)) + " • Kayıt modu: " + (c.mod == "tek" ? "tek dosya" : "ayrı dosya"))
                    .font(.caption2).foregroundColor(.secondary)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(kart))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(grad.opacity(0.35), lineWidth: 1))
    }

    private var ozetKart: some View {
        let o = c.ozet
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                stat("Ziyaret", o?.toplam ?? 0)
                stat("Benzersiz IP", o?.benzersizIp ?? 0)
                stat("Engellenen", o?.engellenen ?? 0)
            }
            if let k = o?.kaynaklar, !k.isEmpty {
                Text("Kampanya/kaynak: " + k.sorted { $0.value > $1.value }.prefix(6).map { "\($0.key) \($0.value)" }.joined(separator: " • "))
                    .font(.caption).foregroundColor(.secondary)
            }
            if let u = o?.ulkeler, !u.isEmpty {
                Text("Ülkeler: " + u.sorted { $0.value > $1.value }.prefix(6).map { "\($0.key) \($0.value)" }.joined(separator: " • "))
                    .font(.caption).foregroundColor(.secondary)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(kart))
    }

    private func stat(_ baslik: String, _ n: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(n)").font(.system(size: 22, weight: .bold)).foregroundColor(accent)
            Text(baslik).font(.caption2).foregroundColor(.secondary)
        }.frame(maxWidth: .infinity)
    }

    private var filtre: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("IP, ülke, kaynak, UTM ara", text: $arama)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                if !arama.isEmpty {
                    Button { arama = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary) }
                        .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12).fill(kart))
            Picker("Sırala", selection: $siralama) {
                Text("En yeni").tag(0)
                Text("En çok").tag(1)
                Text("Ülke").tag(2)
            }.pickerStyle(.segmented)
        }
    }

    // MARK: Liste
    private var gosterilen: [SiteXKayit] {
        var a = c.kayitlar
        let q = arama.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            a = a.filter { k in
                if k.ip.lowercased().contains(q) { return true }
                if (k.ulke ?? "").lowercased().contains(q) || (k.sehir ?? "").lowercased().contains(q) { return true }
                return k.ziyaretler.contains { z in
                    let alanlar: [String?] = [z.utmSource, z.utmMedium, z.utmCampaign, z.referer, z.ulke]
                    return alanlar.contains { ($0 ?? "").lowercased().contains(q) } || z.kaynak.lowercased().contains(q)
                }
            }
        }
        switch siralama {
        case 1: a.sort { $0.sayi > $1.sayi }
        case 2: a.sort { ($0.ulke ?? "") < ($1.ulke ?? "") }
        default: a.sort { ($0.son ?? "") > ($1.son ?? "") }
        }
        return a
    }

    @ViewBuilder private var listeIcerik: some View {
        let l = gosterilen
        if l.isEmpty {
            Text(c.kayitlar.isEmpty ? "Henüz ziyaret yok." : "Eşleşen kayıt yok.")
                .font(.subheadline).foregroundColor(.secondary)
                .padding(.vertical, 30)
        } else {
            ForEach(l) { k in satir(k) }
        }
    }

    private func yer(_ k: SiteXKayit) -> String {
        [k.ulke, k.sehir, k.isp].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " • ")
    }
    private func sure(_ ms: Double?) -> String? {
        guard let ms = ms else { return nil }
        let s = Int(ms / 1000)
        return s < 60 ? "\(s) sn" : "\(s / 60) dk \(s % 60) sn"
    }
    private func cihazIkon(_ c: String?) -> String {
        switch c ?? "" {
        case "telefon": return "iphone"
        case "tablet": return "ipad"
        case "bilgisayar": return "desktopcomputer"
        default: return "questionmark.circle"
        }
    }

    private func satir(_ k: SiteXKayit) -> some View {
        let sec = secili.contains(k.ip)
        let genis = acik.contains(k.ip)
        let son = k.ziyaretler.last
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                if secimModu {
                    Image(systemName: sec ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20)).foregroundColor(sec ? accent : .secondary)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(k.ip).font(.system(size: 15, weight: .semibold, design: .monospaced))
                        if k.engelliSayi > 0 {
                            Label("\(k.engelliSayi) engelli", systemImage: "hand.raised.fill")
                                .font(.caption2).foregroundColor(accent2)
                        }
                    }
                    let y = yer(k)
                    if !y.isEmpty { Text(y).font(.caption).foregroundColor(.secondary) }
                    if let z = son {
                        HStack(spacing: 6) {
                            Image(systemName: cihazIkon(z.cihaz)).font(.caption)
                            Text(z.kaynak).font(.caption)
                            if let s = sure(z.sureMs) { Text("• " + s).font(.caption) }
                        }.foregroundColor(.secondary)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(k.sayi)×").font(.system(size: 16, weight: .bold)).foregroundColor(accent)
                    if let s = k.son { Text(String(s.prefix(16))).font(.system(size: 10)).foregroundColor(.secondary) }
                }
            }
            if genis && !secimModu {
                Divider()
                ForEach(Array(k.ziyaretler.reversed().prefix(10).enumerated()), id: \.offset) { _, z in
                    ziyaretSatiri(z)
                }
                HStack {
                    Spacer()
                    Button { indir([k.ip]) } label: {
                        Label("İndir", systemImage: "square.and.arrow.down").font(.caption.weight(.semibold)).foregroundColor(accent)
                    }.buttonStyle(.plain)
                    Button {
                        secili = [k.ip]; seciliSilOnay = true
                    } label: {
                        Label("Sil", systemImage: "trash").font(.caption.weight(.semibold)).foregroundColor(accent2)
                    }.buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(kart))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(sec ? accent : Color.clear, lineWidth: 1.5))
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.light()
            if secimModu {
                if sec { secili.remove(k.ip) } else { secili.insert(k.ip) }
            } else {
                if genis { acik.remove(k.ip) } else { acik.insert(k.ip) }
            }
        }
    }

    private func ziyaretSatiri(_ z: SiteXZiyaret) -> some View {
        var parcalar: [String] = []
        if let t = z.zaman { parcalar.append(String(t.prefix(19))) }
        let cihaz = [z.cihaz, z.os, z.tarayici].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "/")
        if !cihaz.isEmpty { parcalar.append(cihaz) }
        parcalar.append("kaynak: " + z.kaynak)
        if let m = z.utmMedium, !m.isEmpty { parcalar.append("medium: " + m) }
        if let cm = z.utmCampaign, !cm.isEmpty { parcalar.append("kampanya: " + cm) }
        if let s = sure(z.sureMs) { parcalar.append("kalma: " + s) }
        if let d = z.dil, !d.isEmpty { parcalar.append("dil: " + d) }
        return HStack(alignment: .top, spacing: 6) {
            Image(systemName: z.engellendi ? "hand.raised.fill" : "eye")
                .font(.caption2).foregroundColor(z.engellendi ? accent2 : .secondary)
            Text(parcalar.joined(separator: " • ")).font(.caption2).foregroundColor(.secondary)
        }
    }

    // MARK: Seçim çubuğu
    private var secimBar: some View {
        HStack(spacing: 14) {
            Text("\(secili.count) seçili").font(.footnote).foregroundColor(.secondary)
            Spacer()
            Button {
                secili = Set(gosterilen.map { $0.ip })
            } label: { Text("Hepsini seç").font(.footnote.weight(.semibold)).foregroundColor(accent) }.buttonStyle(.plain)
            Button { indir(Array(secili)) } label: {
                Image(systemName: "square.and.arrow.down").foregroundColor(secili.isEmpty ? .secondary : accent)
            }.buttonStyle(.plain).disabled(secili.isEmpty)
            Button { seciliSilOnay = true } label: {
                Image(systemName: "trash").foregroundColor(secili.isEmpty ? .secondary : accent2)
            }.buttonStyle(.plain).disabled(secili.isEmpty)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(Divider(), alignment: .top)
    }

    private func indir(_ ipler: [String]) {
        Task {
            if let u = await c.indir(ipler: ipler) { paylas = SiteXPaylas(url: u) }
        }
    }
}
