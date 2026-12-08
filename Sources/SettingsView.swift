// Sources/SettingsView.swift
import SwiftUI

struct ChangePinView: View {
    @Environment(\.presentationMode) private var pm
    @State private var verified = false
    @State private var old = ""
    @State private var msg = ""
    @State private var shake = 0
    @State private var remaining = 0
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            if verified {
                PinCreateFlow(title: "Yeni PIN") { new in
                    PinStore.setPin(new); Haptics.success(); pm.wrappedValue.dismiss()
                }.transition(.opacity)
            } else {
                oldStep.transition(.opacity)
            }
        }
        .navigationTitle("PIN değiştir")
        .navigationBarTitleDisplayMode(.inline)
        .animation(Theme.spring, value: verified)
        .onReceive(tick) { _ in
            let r = PinStore.remaining()
            if remaining > 0 && r == 0 { msg = "" }
            if r != remaining { remaining = r }
        }
        .onAppear { remaining = PinStore.remaining() }
    }
    private var oldStep: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 20)
            Text("Mevcut PIN").font(.title3.weight(.semibold))
            Text(remaining > 0 ? String(format: "Çok fazla hatalı deneme. %d:%02d sonra tekrar dene.", remaining / 60, remaining % 60) : (msg.isEmpty ? "Önce eski PIN'i gir." : msg))
                .font(.footnote).foregroundColor(remaining > 0 || !msg.isEmpty ? .red : .secondary)
                .multilineTextAlignment(.center).frame(minHeight: 34)
            PinEntry(text: $old, disabled: remaining > 0, shake: shake, submitTitle: "Devam", onSubmit: check)
            Spacer(minLength: 0)
        }
        .padding()
    }
    private func check() {
        guard remaining == 0, old.count >= 4 else { return }
        if PinStore.checkPin(old) {
            PinStore.resetFailures(); old = ""; msg = ""; verified = true
        } else {
            PinStore.registerFailure(); remaining = PinStore.remaining()
            old = ""; msg = "Hatalı PIN"; Haptics.error()
            withAnimation(.linear(duration: 0.35)) { shake += 1 }
        }
    }
}

struct HistoryView: View {
    @ObservedObject private var history = ScanHistory.shared
    var body: some View {
        List {
            if history.items.isEmpty { Text("Kayıt yok").foregroundColor(.secondary) }
            ForEach(history.items) { it in
                VStack(alignment: .leading, spacing: 2) {
                    Text(it.target).font(.system(size: 14, design: .monospaced)).lineLimit(2)
                    Text("\(it.tool) · \(Stamp.format(it.date))").font(.caption).foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle("Son taramalar")
        .navigationBarItems(trailing: Button("Temizle") { history.clear() }.disabled(history.items.isEmpty))
    }
}

// MARK: - Profil logosu ve ek renkler

enum ProfilLogo {
    static let resim: UIImage? = {
        let adlar = ["leswes2logo", "3B0DF9F2-4263-42F1-948D-A810F6C7B9C9"]
        for ad in adlar {
            if let i = UIImage(named: ad) { return i }
            if let p = Bundle.main.path(forResource: ad, ofType: "png"),
               let i = UIImage(contentsOfFile: p) { return i }
        }
        return nil
    }()
}

private struct EkRenk: Identifiable {
    let id = UUID()
    let ad: String
    let hex1: String
    let hex2: String
}

private let ekRenkler: [EkRenk] = [
    EkRenk(ad: "Leswes", hex1: "E10600", hex2: "C8C8C8"),
    EkRenk(ad: "Kan", hex1: "B00020", hex2: "FF3B3B"),
    EkRenk(ad: "Buz", hex1: "7DF9FF", hex2: "FFFFFF"),
    EkRenk(ad: "Altın", hex1: "FFC300", hex2: "FF8C00"),
    EkRenk(ad: "Gül", hex1: "FF4D8D", hex2: "FFB3D1"),
    EkRenk(ad: "Matrix", hex1: "00FF41", hex2: "008F11"),
    EkRenk(ad: "Mor Gece", hex1: "8E2DE2", hex2: "4A00E0"),
    EkRenk(ad: "Çelik", hex1: "9AA5B1", hex2: "5C6B7A"),
    EkRenk(ad: "Yılbaşı", hex1: "C51722", hex2: "1E8E4A"),
    EkRenk(ad: "Okyanus", hex1: "0077B6", hex2: "00B4D8"),
    EkRenk(ad: "Gün Batımı", hex1: "FF5E62", hex2: "FF9966"),
    EkRenk(ad: "Zümrüt", hex1: "00A86B", hex2: "7FFFD4"),
    EkRenk(ad: "Lav", hex1: "FF4500", hex2: "FFD000"),
    EkRenk(ad: "Gece Mavisi", hex1: "1E3A8A", hex2: "60A5FA"),
    EkRenk(ad: "Şeker", hex1: "FF6EC7", hex2: "7873F5"),
    EkRenk(ad: "Turkuaz", hex1: "00CED1", hex2: "20B2AA"),
    EkRenk(ad: "Bakır", hex1: "B87333", hex2: "E8B48A"),
    EkRenk(ad: "Lavanta", hex1: "9D7BEA", hex2: "D8C7FF"),
    EkRenk(ad: "Limon", hex1: "C6FF00", hex2: "FFEA00"),
    EkRenk(ad: "Gümüş", hex1: "C0C0C0", hex2: "F5F5F5")
]

struct SettingsView: View {
    @EnvironmentObject private var lock: AppLock
    @ObservedObject private var history = ScanHistory.shared
    @AppStorage("themeMode") private var themeMode = 0
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("accent2On") private var accent2On = false
    @AppStorage("accent2Hex") private var accent2Hex = Theme.defaultHex2
    @AppStorage("glowOn") private var glowOn = false
    @AppStorage("glowLevel") private var glowLevel = 8.0
    @AppStorage("hapticsOn") private var hapticsOn = true
    @AppStorage("autoLockSec") private var autoLockSec = 30
    @AppStorage("idleSec") private var idleSec = 300
    @AppStorage("bioEnabled") private var bioEnabled = false
    @AppStorage("historyDays") private var historyDays = 0
    @AppStorage("userName") private var userName = ""
    @AppStorage("welcomeFx") private var welcomeFx = 1
    @AppStorage("welcomeDur") private var welcomeDur = 2.5
    @AppStorage("barStyle") private var barStyle = 0
    @State private var showWipe = false

    var body: some View {
        NavigationView {
            Form {
                profileSection
                lockSection
                welcomeSection
                appearanceSection
                barSection
                generalSection
                historySection
                Section {
                    Button("Tüm verileri sil ve sıfırla") { showWipe = true }.foregroundColor(.red)
                }
                infoSection
            }
            .navigationTitle("Ayarlar")
            .alert(isPresented: $showWipe) {
                Alert(title: Text("Tüm veriler silinsin mi?"),
                      message: Text("PIN, kurtarma kodu, ayarlar, geçmiş, API anahtarları ve ekrandaki çıktılar silinir. Geri alınamaz."),
                      primaryButton: .destructive(Text("Sil ve sıfırla")) { lock.wipeAll() },
                      secondaryButton: .cancel(Text("Vazgeç")))
            }
        }
        .navigationViewStyle(.stack)
    }

    private var bioBinding: Binding<Bool> {
        Binding(get: { bioEnabled }, set: { on in
            if on { Biometrics.authenticate(reason: "Biyometrik kilidi etkinleştir") { ok in bioEnabled = ok } }
            else { bioEnabled = false }
        })
    }
    private var customColor: Binding<Color> {
        Binding(get: { Color(hex: accentHex) }, set: { accentHex = $0.hexString })
    }
    private var customColor2: Binding<Color> {
        Binding(get: { Color(hex: accent2Hex) }, set: { accent2Hex = $0.hexString })
    }

    // MARK: Profil

    @ViewBuilder private var profilLogo: some View {
        if let img = ProfilLogo.resim {
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: 64, height: 64)
                .clipShape(Circle())
                .overlay(Circle().stroke(Color(hex: accentHex), lineWidth: 2))
                .neonGlow(Color(hex: accentHex), on: glowOn, level: glowLevel)
        } else {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .frame(width: 64, height: 64)
                .foregroundColor(Color(hex: accentHex))
        }
    }

    private var profileSection: some View {
        Section {
            HStack(spacing: 14) {
                profilLogo
                VStack(alignment: .leading, spacing: 3) {
                    Text(userName.isEmpty ? "leswes2" : userName)
                        .font(.headline)
                    Text("leswes2 · Dark Tools")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Text("Sürüm 1.1.9 alpha")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
            .padding(.vertical, 6)
        }
    }

    private var lockSection: some View {
        Section(header: Label("Kilit", systemImage: "lock.fill"),
                footer: Text(Biometrics.available ? "" : "Bu cihazda / bu ortamda biyometrik doğrulama kullanılamıyor; PIN kullanılır.")) {
            Picker("Otomatik kilit", selection: $autoLockSec) {
                Text("Hemen").tag(0); Text("30 sn").tag(30); Text("1 dk").tag(60); Text("5 dk").tag(300)
            }
            Picker("Hareketsizlik zaman aşımı", selection: $idleSec) {
                Text("Kapalı").tag(0); Text("30 sn").tag(30); Text("1 dk").tag(60); Text("5 dk").tag(300)
            }
            Toggle("Face ID / Touch ID", isOn: bioBinding).disabled(!Biometrics.available)
            NavigationLink("PIN değiştir") { ChangePinView() }
            Button("Şimdi kilitle") { lock.lockNow() }
        }
    }

    private var welcomeSection: some View {
        Section(header: Label("Karşılama", systemImage: "hand.wave.fill"),
                footer: Text("PIN doğru girilince \"Hoşgeldiniz \(userName.isEmpty ? "adın" : userName)\" yazar, sonra ana ekrana geçilir.")) {
            TextField("Kullanıcı adı", text: $userName)
                .autocapitalization(.none)
                .disableAutocorrection(true)
            Picker("Efekt", selection: $welcomeFx) {
                Text("Kapalı").tag(0)
                Text("Yavaş solma").tag(1)
                Text("Büyüyüp solma").tag(2)
                Text("Harf harf belirip solma").tag(3)
                Text("Bulanıklaşıp solma").tag(4)
                Text("Parıltı").tag(5)
            }
            if welcomeFx != 0 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Süre: \(String(format: "%.1f", welcomeDur)) sn")
                    Slider(value: $welcomeDur, in: 1...6, step: 0.5)
                }
            }
        }
    }

    private func swatchRow(selected: String, set: @escaping (String) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Theme.presets) { p in
                    Circle().fill(Color(hex: p.hex)).frame(width: 26, height: 26)
                        .overlay(Circle().stroke(Color.primary, lineWidth: selected.uppercased() == p.hex ? 2 : 0).padding(-4))
                        .onTapGesture { withAnimation(Theme.spring) { set(p.hex) }; Haptics.light() }
                        .accessibilityLabel(Text(p.name))
                }
            }.padding(.vertical, 8).padding(.horizontal, 6)
        }
    }

    private var previewBar: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(Theme.gradient(accentHex, accent2On ? accent2Hex : nil))
            .frame(height: 34)
            .neonGlow(Color(hex: accentHex), on: glowOn, level: glowLevel)
            .padding(.vertical, 6)
    }

    private var neonPairRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(Theme.neonPairs) { n in
                    VStack(spacing: 4) {
                        Circle().fill(Theme.gradient(n.hex1, n.hex2)).frame(width: 34, height: 34)
                            .neonGlow(Color(hex: n.hex1), on: true, level: 6)
                        Text(n.name).font(.caption2).foregroundColor(.secondary)
                    }
                    .onTapGesture {
                        withAnimation(Theme.spring) { accentHex = n.hex1; accent2Hex = n.hex2; accent2On = true }
                        Haptics.light()
                    }
                }
            }.padding(.vertical, 8).padding(.horizontal, 6)
        }
    }

    private var ekRenkRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(ekRenkler) { n in
                    VStack(spacing: 4) {
                        Circle().fill(Theme.gradient(n.hex1, n.hex2)).frame(width: 34, height: 34)
                            .neonGlow(Color(hex: n.hex1), on: true, level: 6)
                        Text(n.ad).font(.caption2).foregroundColor(.secondary)
                    }
                    .onTapGesture {
                        withAnimation(Theme.spring) { accentHex = n.hex1; accent2Hex = n.hex2; accent2On = true }
                        Haptics.light()
                    }
                }
            }.padding(.vertical, 8).padding(.horizontal, 6)
        }
    }

    private var appearanceSection: some View {
        Section(header: Label("Görünüm", systemImage: "paintpalette.fill")) {
            NavigationLink("Uygulama Simgesi") { IconPickerView() }
            Picker("Tema", selection: $themeMode) {
                Text("Sistem").tag(0); Text("Açık").tag(1); Text("Koyu").tag(2)
            }.pickerStyle(.segmented)
            previewBar
            Text("Ana renk").font(.footnote).foregroundColor(.secondary)
            swatchRow(selected: accentHex) { accentHex = $0 }
            ColorPicker("Özel renk", selection: customColor, supportsOpacity: false)
            Toggle("İkinci renk (çift renk)", isOn: $accent2On)
            if accent2On {
                Text("İkinci renk").font(.footnote).foregroundColor(.secondary)
                swatchRow(selected: accent2Hex) { accent2Hex = $0 }
                ColorPicker("İkinci özel renk", selection: customColor2, supportsOpacity: false)
            }
            Text("Neon çiftler").font(.footnote).foregroundColor(.secondary)
            neonPairRow
            Text("Leswes renkleri").font(.footnote).foregroundColor(.secondary)
            ekRenkRow
            Toggle("Neon parlama", isOn: $glowOn)
            if glowOn {
                HStack {
                    Text("Parlama şiddeti")
                    Slider(value: $glowLevel, in: 2...20)
                }
            }
            Button("Renkleri sıfırla") {
                withAnimation(Theme.spring) {
                    accentHex = Theme.defaultHex; accent2Hex = Theme.defaultHex2
                    accent2On = false; glowOn = false; glowLevel = 8.0
                }
                Haptics.light()
            }
        }
    }

    private var barSection: some View {
        Section(header: Label("Alt çubuk", systemImage: "dock.rectangle")) {
            Picker("Stil", selection: $barStyle) {
                Text("Klasik").tag(0)
                Text("Yüzen yuvarlak").tag(1)
                Text("Cam").tag(2)
                Text("Parlayan sekme").tag(3)
                Text("Kapsül vurgu").tag(4)
                Text("İnce çizgi").tag(5)
                Text("Keskin köşeli").tag(6)
                Text("Hap cam").tag(7)
                Text("Kaydırmalı").tag(8)
                Text("Neon çerçeve").tag(9)
                Text("Dolu daire").tag(10)
                Text("Alt nokta").tag(11)
                Text("Saf siyah").tag(12)
                Text("Yüzen kare").tag(13)
                Text("Şeffaf").tag(14)
            }
        }
    }

    private var generalSection: some View {
        Section(header: Label("Genel", systemImage: "slider.horizontal.3")) {
            Toggle("Titreşim", isOn: $hapticsOn)
        }
    }

    private var historySection: some View {
        Section(header: Label("Geçmiş", systemImage: "clock.fill")) {
            Picker("Geçmişi otomatik sil", selection: $historyDays) {
                Text("Hiçbir zaman").tag(0); Text("7 gün sonra").tag(7); Text("30 gün sonra").tag(30)
            }
            .onChange(of: historyDays) { _ in ScanHistory.shared.prune() }
            NavigationLink("Son taramalar (\(history.items.count))") { HistoryView() }
        }
    }

    private var infoSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("Geliştirici: leswes2 (emre)")
                Text("Uygulama sürümü: 1.1.9 alpha")
                Text("Not: Bu uygulama Yardımcı araçlardır")
            }
            .font(.footnote).foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
            .listRowBackground(Color.primary.opacity(0.06))
        }
    }
}
