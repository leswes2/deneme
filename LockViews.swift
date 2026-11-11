import SwiftUI

struct ShakeEffect: GeometryEffect {
    var shakes: CGFloat
    var animatableData: CGFloat { get { shakes } set { shakes = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 9 * sin(shakes * .pi * 3), y: 0))
    }
}
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.5 : 1) }
}
struct PrivacyCover: View {
    var body: some View {
        Color(.systemBackground).ignoresSafeArea()
            .overlay(Image(systemName: "lock").font(.system(size: 28)).foregroundColor(.secondary))
    }
}

// MARK: - Tuş takımı + noktalar
struct PinEntry: View {
    @Binding var text: String
    var maxLen = 6
    var minLen = 4
    var disabled = false
    var shake = 0
    var autoSubmit = true
    var bioSymbol: String? = nil
    var onBio: (() -> Void)? = nil
    var submitTitle = "Devam"
    var onSubmit: () -> Void
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    private var dotCount: Int { min(maxLen, max(minLen, text.count)) }

    var body: some View {
        VStack(spacing: 22) {
            dots
            keypad
            submitButton
        }
    }
    private var dots: some View {
        HStack(spacing: 12) {
            ForEach(0..<dotCount, id: \.self) { i in
                Circle().fill(i < text.count ? Color.primary : Color.clear)
                    .overlay(Circle().stroke(Color.primary.opacity(0.55), lineWidth: 1))
                    .frame(width: 12, height: 12)
            }
        }
        .frame(height: 16)
        .modifier(ShakeEffect(shakes: CGFloat(shake)))
    }
    private var keypad: some View {
        VStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: 10) {
                    ForEach(1..<4, id: \.self) { c in key(String(r * 3 + c)) }
                }
            }
            HStack(spacing: 10) {
                bioKey
                key("0")
                Button { if !text.isEmpty { text.removeLast() } } label: {
                    Image(systemName: "delete.left").font(.system(size: 20)).foregroundColor(.primary).frame(maxWidth: .infinity, minHeight: 54)
                }.buttonStyle(PressStyle()).disabled(disabled)
            }
        }
        .frame(maxWidth: 300)
    }
    @ViewBuilder private var bioKey: some View {
        if let s = bioSymbol, let f = onBio {
            Button(action: f) {
                Image(systemName: s).font(.system(size: 22)).foregroundColor(.primary).frame(maxWidth: .infinity, minHeight: 54)
            }.buttonStyle(PressStyle())
        } else {
            Color.clear.frame(maxWidth: .infinity, minHeight: 54)
        }
    }
    private func key(_ d: String) -> some View {
        Button {
            guard text.count < maxLen else { return }
            text.append(d)
            if autoSubmit && text.count == maxLen { onSubmit() }
        } label: {
            Text(d).font(.system(size: 26)).foregroundColor(.primary)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(Color(.secondarySystemFill)).cornerRadius(6)
        }
        .buttonStyle(PressStyle()).disabled(disabled)
    }
    private var submitButton: some View {
        let ok = text.count >= minLen && !disabled
        return Button(action: onSubmit) {
            Text(submitTitle).font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color(hex: accentHex).opacity(ok ? 1 : 0.35)).cornerRadius(6)
        }
        .disabled(!ok).frame(maxWidth: 300)
    }
}

// MARK: - Yeni PIN (iki kez)
struct PinCreateFlow: View {
    var title: String
    var onDone: (String) -> Void
    @State private var first = ""
    @State private var input = ""
    @State private var confirming = false
    @State private var msg = ""
    @State private var shake = 0

    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 20)
            Text(confirming ? "PIN'i tekrar gir" : title).font(.title3.weight(.semibold))
            Text(msg.isEmpty ? (confirming ? "Aynı PIN'i yeniden gir." : "4–6 haneli bir PIN seç.") : msg)
                .font(.footnote).foregroundColor(msg.isEmpty ? .secondary : .red)
                .multilineTextAlignment(.center).frame(minHeight: 34)
            PinEntry(text: $input, maxLen: 6, minLen: 4, shake: shake, autoSubmit: confirming && first.count == 6, onSubmit: submit)
            Spacer(minLength: 0)
        }
        .padding()
    }
    private func submit() {
        if !confirming {
            guard input.count >= 4 else { return }
            first = input; input = ""
            withAnimation(Theme.spring) { confirming = true; msg = "" }
        } else if input == first {
            onDone(first)
        } else {
            Haptics.error()
            withAnimation(.linear(duration: 0.35)) { shake += 1 }
            msg = "PIN'ler eşleşmedi. Baştan başla."
            input = ""; first = ""; confirming = false
        }
    }
}

// MARK: - Kurtarma kodu (bir kez gösterilir)
struct RecoveryCodeView: View {
    let code: String
    let onDone: () -> Void
    @State private var saved = false
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    private var grouped: String {
        stride(from: 0, to: code.count, by: 4).map { i in String(code.dropFirst(i).prefix(4)) }.joined(separator: " ")
    }
    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 20)
            Text("Kurtarma kodu").font(.title3.weight(.semibold))
            Text(grouped).font(.system(size: 26, weight: .medium, design: .monospaced))
                .padding(.vertical, 14).padding(.horizontal, 18)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.5), lineWidth: 1))
            Text("PIN'ini unutursan yeni PIN belirlemenin tek yolu bu kod. Bir kez gösterilir; güvenli bir yere yaz. Uygulama yalnızca hash'ini saklar.")
                .font(.footnote).foregroundColor(.secondary).multilineTextAlignment(.center)
            Toggle("Kodu not ettim", isOn: $saved).frame(maxWidth: 300)
            Button(action: onDone) {
                Text("Bitir").font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color(hex: accentHex).opacity(saved ? 1 : 0.35)).cornerRadius(6)
            }
            .disabled(!saved).frame(maxWidth: 300)
            Spacer(minLength: 0)
        }
        .padding()
    }
}

// MARK: - İlk kurulum
struct SetupView: View {
    @EnvironmentObject private var lock: AppLock
    @State private var pin = ""
    @State private var code = ""
    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            if code.isEmpty {
                PinCreateFlow(title: "PIN belirle") { p in pin = p; code = PinStore.newRecoveryCode() }.transition(.opacity)
            } else {
                RecoveryCodeView(code: code) {
                    PinStore.setPin(pin); PinStore.setRecovery(code)
                    lock.finishSetup()
                }.transition(.opacity)
            }
        }
        .animation(Theme.spring, value: code)
    }
}

// MARK: - Kilit ekranı
enum LockMode { case pin, recovery, newPin, showCode }

struct LockView: View {
    @EnvironmentObject private var lock: AppLock
    @Environment(\.scenePhase) private var phase
    @AppStorage("bioEnabled") private var bioEnabled = false
    @State private var mode = LockMode.pin
    @State private var pin = ""
    @State private var code = ""
    @State private var msg = ""
    @State private var shake = 0
    @State private var remaining = 0
    @State private var bioAvail = false
    @State private var bioBusy = false
    @State private var newPin = ""
    @State private var newCode = ""
    @State private var showWipe = false
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            content
        }
        .animation(Theme.spring, value: mode)
        .onReceive(tick) { _ in
            let r = PinStore.remaining()
            if remaining > 0 && r == 0 { msg = "" }
            if r != remaining { remaining = r }
        }
        .onAppear {
            remaining = PinStore.remaining()
            bioAvail = Biometrics.available
            if mode == .pin { autoBio(0.4) }
        }
        .onChange(of: phase) { p in if p == .active && mode == .pin { autoBio(0.3) } }
        .alert(isPresented: $showWipe) {
            Alert(title: Text("Tüm veriler silinsin mi?"),
                  message: Text("PIN, kurtarma kodu, ayarlar, geçmiş ve API anahtarları silinir. Geri alınamaz."),
                  primaryButton: .destructive(Text("Sil ve sıfırla")) { lock.wipeAll() },
                  secondaryButton: .cancel(Text("Vazgeç")))
        }
    }

    @ViewBuilder private var content: some View {
        switch mode {
        case .pin: pinView.transition(.opacity)
        case .recovery: recoveryView.transition(.opacity)
        case .newPin:
            PinCreateFlow(title: "Yeni PIN belirle") { p in
                newPin = p; newCode = PinStore.newRecoveryCode(); mode = .showCode
            }.transition(.opacity)
        case .showCode:
            RecoveryCodeView(code: newCode) {
                PinStore.setPin(newPin); PinStore.setRecovery(newCode)
                lock.unlock()
            }.transition(.opacity)
        }
    }

    private var lockText: String { String(format: "Çok fazla hatalı deneme. %d:%02d sonra tekrar dene.", remaining / 60, remaining % 60) }

    private var pinView: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 20)
            Image(systemName: "lock").font(.system(size: 28))
            Text("Kilitli").font(.title3.weight(.semibold))
            Text(remaining > 0 ? lockText : (msg.isEmpty ? "PIN gir" : msg))
                .font(.footnote).foregroundColor(remaining > 0 || !msg.isEmpty ? .red : .secondary)
                .multilineTextAlignment(.center).frame(minHeight: 34)
            PinEntry(text: $pin, disabled: remaining > 0, shake: shake,
                     bioSymbol: (bioEnabled && bioAvail) ? Biometrics.symbol : nil, onBio: { runBio() }, submitTitle: "Aç", onSubmit: tryPin)
            Button("PIN'imi unuttum") { msg = ""; pin = ""; mode = .recovery }.font(.footnote)
            Spacer(minLength: 0)
        }
        .padding()
    }
    private var recoveryView: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 20)
            Text("Kurtarma kodu").font(.title3.weight(.semibold))
            Text(remaining > 0 ? lockText : (msg.isEmpty ? "Kurulumda gösterilen 12 haneli kodu gir." : msg))
                .font(.footnote).foregroundColor(remaining > 0 || !msg.isEmpty ? .red : .secondary)
                .multilineTextAlignment(.center).frame(minHeight: 34)
            PinEntry(text: $code, maxLen: 12, minLen: 12, disabled: remaining > 0, shake: shake, submitTitle: "Doğrula", onSubmit: tryCode)
            Button("Kodum yok: tüm verileri sil ve sıfırla") { showWipe = true }.font(.footnote).foregroundColor(.red)
            Button("Geri") { msg = ""; code = ""; mode = .pin }.font(.footnote)
            Spacer(minLength: 0)
        }
        .padding()
    }

    private func fail(_ message: String) {
        PinStore.registerFailure()
        remaining = PinStore.remaining()
        pin = ""; code = ""; msg = message
        Haptics.error()
        withAnimation(.linear(duration: 0.35)) { shake += 1 }
    }
    private func tryPin() {
        guard remaining == 0, pin.count >= 4 else { return }
        if PinStore.checkPin(pin) { pin = ""; lock.unlock() } else { fail("Hatalı PIN") }
    }
    private func tryCode() {
        guard remaining == 0, code.count == 12 else { return }
        if PinStore.checkRecovery(code) {
            PinStore.resetFailures(); remaining = 0; code = ""; msg = ""; mode = .newPin
        } else { fail("Kurtarma kodu hatalı") }
    }
    private func autoBio(_ delay: Double) {
        guard bioEnabled, bioAvail else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { runBio() }
    }
    private func runBio() {
        guard lock.locked, !bioBusy, bioEnabled else { return }
        bioBusy = true
        Biometrics.authenticate(reason: "Uygulamanın kilidini aç") { ok in
            bioBusy = false
            if ok { lock.unlock() }
        }
    }
}
