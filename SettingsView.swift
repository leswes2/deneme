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

struct SettingsView: View {
    @EnvironmentObject private var lock: AppLock
    @ObservedObject private var history = ScanHistory.shared
    @AppStorage("themeMode") private var themeMode = 0
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("autoLockSec") private var autoLockSec = 30
    @AppStorage("idleSec") private var idleSec = 300
    @AppStorage("bioEnabled") private var bioEnabled = false
    @AppStorage("historyDays") private var historyDays = 0
    @State private var showWipe = false

    var body: some View {
        NavigationView {
            Form {
                lockSection
                appearanceSection
                historySection
                Section {
                    Button("Tüm verileri sil ve sıfırla") { showWipe = true }.foregroundColor(.red)
                }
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

    private var lockSection: some View {
        Section(header: Text("Kilit"),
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
    private var appearanceSection: some View {
        Section(header: Text("Görünüm")) {
            Picker("Tema", selection: $themeMode) {
                Text("Sistem").tag(0); Text("Açık").tag(1); Text("Koyu").tag(2)
            }.pickerStyle(.segmented)
            HStack(spacing: 12) {
                ForEach(Theme.presets) { p in
                    Circle().fill(Color(hex: p.hex)).frame(width: 26, height: 26)
                        .overlay(Circle().stroke(Color.primary, lineWidth: accentHex.uppercased() == p.hex ? 2 : 0).padding(-4))
                        .onTapGesture { withAnimation(Theme.spring) { accentHex = p.hex }; Haptics.light() }
                        .accessibilityLabel(Text(p.name))
                }
            }.padding(.vertical, 4)
            ColorPicker("Özel renk", selection: customColor, supportsOpacity: false)
        }
    }
    private var historySection: some View {
        Section(header: Text("Geçmiş")) {
            Picker("Geçmişi otomatik sil", selection: $historyDays) {
                Text("Hiçbir zaman").tag(0); Text("7 gün sonra").tag(7); Text("30 gün sonra").tag(30)
            }
            .onChange(of: historyDays) { _ in ScanHistory.shared.prune() }
            NavigationLink("Son taramalar (\(history.items.count))") { HistoryView() }
        }
    }
}
