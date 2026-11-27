// Sources/LockViews.swift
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
struct KeyPressStyle: ButtonStyle {
    var accent: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(Circle().fill(accent.opacity(configuration.isPressed ? 0.38 : 0)))
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
struct PrivacyCover: View {
    var body: some View {
        Color.black.ignoresSafeArea()
            .overlay(Image(systemName: "lock.fill").font(.system(size: 30)).foregroundColor(Color.white.opacity(0.45)))
    }
}

// MARK: - Ortak görünüm parçaları
struct LockBackground: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("accent2On") private var accent2On = false
    @AppStorage("accent2Hex") private var accent2Hex = Theme.defaultHex2
    @State private var move = false
    var body: some View {
        let a = Color(hex: accentHex)
        let b = accent2On ? Color(hex: accent2Hex) : a
        return Color.black
            .ignoresSafeArea()
            .overlay(
                ZStack {
                    Circle().fill(a.opacity(0.42))
                        .frame(width: 340, height: 340)
                        .blur(radius: 70)
                        .offset(x: move ? -90 : 80, y: move ? -280 : -200)
                    Circle().fill(b.opacity(accent2On ? 0.36 : 0.22))
                        .frame(width: 320, height: 320)
                        .blur(radius: 70)
                        .offset(x: move ? 100 : -70, y: move ? 300 : 220)
                    Circle().fill(a.opacity(0.14))
                        .frame(width: 220, height: 220)
                        .blur(radius: 60)
                        .offset(x: move ? 60 : -100, y: move ? 20 : -40)
                }
                .allowsHitTesting(false)
            )
            .clipped()
            .ignoresSafeArea()
            .onAppear {
                withAnimation(.easeInOut(duration: 8).repeatForever(autoreverses: true)) { move = true }
            }
    }
}

struct LockGlyph: View {
    var symbol = "lock.fill"
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("accent2On") private var accent2On = false
    @AppStorage("accent2Hex") private var accent2Hex = Theme.defaultHex2
    @AppStorage("glowOn") private var glowOn = false
    @AppStorage("glowLevel") private var glowLevel = 8.0
    @State private var pulse = false
    @State private var rot = 0.0
    var body: some View {
        let accent = Color(hex: accentHex)
        let accent2 = accent2On ? Color(hex: accent2Hex) : accent.opacity(0.15)
        return ZStack {
            Circle()
                .fill(RadialGradient(gradient: Gradient(colors: [accent.opacity(0.5), Color.clear]),
                                     center: .center, startRadius: 4, endRadius: 75))
                .frame(width: 150, height: 150)
                .scaleEffect(pulse ? 1.1 : 0.92)
            Circle()
                .stroke(AngularGradient(gradient: Gradient(colors: [accent, accent2, accent]), center: .center), lineWidth: 2.4)
                .frame(width: 84, height: 84)
                .rotationEffect(.degrees(rot))
            Circle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 74, height: 74)
                .overlay(Circle().stroke(Color.white.opacity(0.12), lineWidth: 1))
            Image(systemName: symbol)
                .font(.system(size: 29, weight: .semibold))
                .foregroundColor(accent)
                .neonGlow(accent, on: glowOn, level: glowLevel)
        }
        .frame(height: 120)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { pulse = true }
            withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { rot = 360 }
        }
    }
}

struct LockTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 26, weight: .bold, design: .rounded)).foregroundColor(.primary)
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
    @AppStorage("accent2On") private var accent2On = false
    @AppStorage("accent2Hex") private var accent2Hex = Theme.defaultHex2

    private var accent: Color { Color(hex: accentHex) }
    private var dotCount: Int { min(maxLen, max(minLen, text.count)) }
    private let keySize: CGFloat = 76

    var body: some View {
        VStack(spacing: 26) {
            dots
            keypad
            submitButton
        }
    }

    private var dots: some View {
        HStack(spacing: dotCount > 8 ? 9 : 15) {
            ForEach(0..<dotCount, id: \.self) { i in
                dot(filled: i < text.count)
            }
        }
        .frame(height: 22)
        .modifier(ShakeEffect(shakes: CGFloat(shake)))
    }

    private func dot(filled: Bool) -> some View {
        Circle()
            .fill(filled ? AnyShapeStyle(Theme.gradient(accentHex, accent2On ? accent2Hex : nil)) : AnyShapeStyle(Color.clear))
            .overlay(Circle().stroke(filled ? accent : Color.primary.opacity(0.4), lineWidth: 1.5))
            .frame(width: 14, height: 14)
            .shadow(color: filled ? accent.opacity(0.85) : Color.clear, radius: 7)
            .scaleEffect(filled ? 1.2 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.55), value: filled)
    }

    private var keypad: some View {
        VStack(spacing: 16) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: 22) {
                    ForEach(1..<4, id: \.self) { c in key(String(r * 3 + c)) }
                }
            }
            HStack(spacing: 22) {
                bioKey
                key("0")
                deleteKey
            }
        }
    }

    private var deleteKey: some View {
        Button {
            if !text.isEmpty { text.removeLast(); Haptics.light() }
        } label: {
            Image(systemName: "delete.left")
                .font(.system(size: 22))
                .foregroundColor(.primary)
                .frame(width: keySize, height: keySize)
        }
        .buttonStyle(PressStyle())
        .disabled(disabled)
    }

    @ViewBuilder private var bioKey: some View {
        if let s = bioSymbol, let f = onBio {
            Button(action: f) {
                Image(systemName: s)
                    .font(.system(size: 27))
                    .foregroundColor(accent)
                    .frame(width: keySize, height: keySize)
            }
            .buttonStyle(PressStyle())
        } else {
            Color.clear.frame(width: keySize, height: keySize)
        }
    }

    private func key(_ d: String) -> some View {
        Button {
            guard text.count < maxLen else { return }
            Haptics.light()
            text.append(d)
            if autoSubmit && text.count == maxLen { onSubmit() }
        } label: {
            Text(d)
                .font(.system(size: 31, weight: .light, design: .rounded))
                .foregroundColor(.primary)
                .frame(width: keySize, height: keySize)
                .background(Circle().fill(Color.primary.opacity(0.09)))
                .overlay(
                    Circle().stroke(
                        LinearGradient(gradient: Gradient(colors: [Color.primary.opacity(0.28), Color.primary.opacity(0.04)]),
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 1)
                )
        }
        .buttonStyle(KeyPressStyle(accent: accent))
        .disabled(disabled)
    }

    private var submitButton: some View {
        let ok = text.count >= minLen && !disabled
        return Button(action: onSubmit) {
            Text(submitTitle)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Capsule().fill(Theme.gradient(accentHex, accent2On ? accent2Hex : nil)).opacity(ok ? 1 : 0.3))
                .shadow(color: accent.opacity(ok ? 0.5 : 0), radius: 12, y: 3)
        }
        .disabled(!ok)
        .frame(maxWidth: 270)
    }
}

// MARK: - Yeni PIN (iki kez)
struct PinCreateFlow: View {
    var title: String
    var onDone: (String) -> Void
    @State private var len = 4
    @State private var first = ""
    @State private var input = ""
    @State private var confirming = false
    @State private var msg = ""
    @State private var shake = 0

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 10)
            LockGlyph(symbol: confirming ? "checkmark.shield.fill" : "lock.shield.fill")
            LockTitle(text: confirming ? "PIN'i tekrar gir" : title)
            if !confirming {
                Picker("", selection: $len) {
                    Text("4 hane").tag(4)
                    Text("6 hane").tag(6)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 220)
                .onChange(of: len) { _ in input = "" }
            }
            Text(msg.isEmpty ? (confirming ? "Aynı PIN'i yeniden gir." : "\(len) haneli bir PIN seç.") : msg)
                .font(.footnote).foregroundColor(msg.isEmpty ? .secondary : .red)
                .multilineTextAlignment(.center).frame(minHeight: 34)
            PinEntry(text: $input, maxLen: len, minLen: len, shake: shake, autoSubmit: true, onSubmit: submit)
            Spacer(minLength: 0)
        }
        .padding()
    }
    private func submit() {
        if !confirming {
            guard input.count >= len else { return }
            first = input; input = ""
            withAnimation(Theme.spring) { confirming = true; msg = "" }
        } else if input == first {
            UserDefaults.standard.set(first.count, forKey: "pinLen")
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

    private var accent: Color { Color(hex: accentHex) }
    private var grouped: String {
        stride(from: 0, to: code.count, by: 4).map { i in String(code.dropFirst(i).prefix(4)) }.joined(separator: " ")
    }
    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 10)
            LockGlyph(symbol: "key.fill")
            LockTitle(text: "Kurtarma kodu")
            Text(grouped)
                .font(.system(size: 24, weight: .semibold, design: .monospaced))
                .foregroundColor(.primary)
                .padding(.vertical, 16).padding(.horizontal, 18)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.primary.opacity(0.07)))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(accent.opacity(0.6), lineWidth: 1.5))
            Text("PIN'ini unutursan yeni PIN belirlemenin tek yolu bu kod. Bir kez gösterilir; güvenli bir yere yaz. Uygulama yalnızca hash'ini saklar.")
                .font(.footnote).foregroundColor(.secondary).multilineTextAlignment(.center)
            Toggle("Kodu not ettim", isOn: $saved)
                .toggleStyle(SwitchToggleStyle(tint: accent))
                .frame(maxWidth: 300)
            Button(action: onDone) {
                Text("Bitir")
                    .font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Capsule().fill(accent.opacity(saved ? 1 : 0.3)))
                    .shadow(color: accent.opacity(saved ? 0.45 : 0), radius: 10, y: 3)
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
            LockBackground()
            if code.isEmpty {
                PinCreateFlow(title: "PIN belirle") { p in pin = p; code = PinStore.newRecoveryCode() }.transition(.opacity)
            } else {
                RecoveryCodeView(code: code) {
                    PinStore.setPin(pin); PinStore.setRecovery(code)
                    lock.finishSetup()
                }.transition(.opacity)
            }
        }
        .environment(\.colorScheme, .dark)
        .animation(Theme.spring, value: code)
    }
}

// MARK: - Karşılama ("Hoşgeldiniz <ad>")
struct WelcomeView: View {
    let name: String
    let fx: Int
    let dur: Double
    var onFinish: () -> Void
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("accent2On") private var accent2On = false
    @AppStorage("accent2Hex") private var accent2Hex = Theme.defaultHex2
    @State private var op = 0.0
    @State private var scale = 1.0
    @State private var blur = 0.0
    @State private var glow = 0.0
    @State private var shown = 0

    private var full: String { name.isEmpty ? "Hoşgeldiniz" : "Hoşgeldiniz\n\(name)" }

    @ViewBuilder private var label: some View {
        if fx == 3 {
            Text(" ")
                .hidden()
                .overlay(letters)
        } else {
            Text(full)
        }
    }
    private var letters: Text {
        Array(full).enumerated().reduce(Text("")) { acc, item in
            acc + Text(String(item.element)).foregroundColor(item.offset < shown ? Color.white : Color.clear)
        }
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        let glowColor = accent2On ? Color(hex: accent2Hex) : accent
        return VStack(spacing: 18) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 44, weight: .semibold))
                .foregroundColor(accent)
                .shadow(color: accent.opacity(0.9), radius: 10 + 14 * glow)
            Group {
                if fx == 3 {
                    letters
                } else {
                    Text(full)
                }
            }
            .font(.system(size: 32, weight: .bold, design: .rounded))
            .foregroundColor(.white)
            .multilineTextAlignment(.center)
            .shadow(color: glowColor.opacity(0.35 + 0.6 * glow), radius: 6 + 22 * glow)
        }
        .padding(.horizontal, 24)
        .scaleEffect(scale)
        .blur(radius: blur)
        .opacity(op)
        .onAppear(perform: run)
    }

    private func after(_ s: Double, _ f: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: f)
    }

    private func run() {
        let d = max(1.0, dur)
        var inT = min(0.6, d * 0.25)
        var outAt = inT + d * 0.2
        var outT = max(0.3, d - outAt)

        if fx == 2 { scale = 0.85 }
        if fx == 4 { blur = 20 }

        if fx == 3 {
            op = 1
            let n = max(1, Array(full).count)
            let revealT = d * 0.45
            for i in 1...n {
                after(revealT * Double(i) / Double(n)) {
                    withAnimation(.easeOut(duration: 0.15)) { shown = i }
                }
            }
            inT = 0
            outAt = d * 0.6
            outT = max(0.3, d * 0.4)
        } else {
            withAnimation(.easeOut(duration: inT)) { op = 1; scale = 1; blur = 0 }
        }
        if fx == 5 {
            withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { glow = 1 }
        }

        after(outAt) {
            withAnimation(.easeInOut(duration: outT)) {
                op = 0
                if fx == 2 { scale = 1.5 }
                if fx == 4 { blur = 24 }
            }
        }
        after(d + 0.05) { onFinish() }
    }
}

// MARK: - Kilit ekranı
enum LockMode { case pin, recovery, newPin, showCode }

struct LockView: View {
    @EnvironmentObject private var lock: AppLock
    @Environment(\.scenePhase) private var phase
    @AppStorage("bioEnabled") private var bioEnabled = false
    @AppStorage("pinLen") private var pinLen = 0
    @AppStorage("userName") private var userName = ""
    @AppStorage("welcomeFx") private var welcomeFx = 1
    @AppStorage("welcomeDur") private var welcomeDur = 2.5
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
    @State private var welcoming = false
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            LockBackground()
            if welcoming {
                WelcomeView(name: userName.trimmingCharacters(in: .whitespacesAndNewlines),
                            fx: welcomeFx, dur: welcomeDur) { lock.unlock() }
                    .transition(.opacity)
            } else {
                content
            }
        }
        .environment(\.colorScheme, .dark)
        .animation(Theme.spring, value: mode)
        .animation(.easeInOut(duration: 0.3), value: welcoming)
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
        .onChange(of: phase) { p in if p == .active && mode == .pin && !welcoming { autoBio(0.3) } }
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
        VStack(spacing: 16) {
            Spacer(minLength: 10)
            LockGlyph(symbol: "lock.fill")
            LockTitle(text: "Kilitli")
            Text(remaining > 0 ? lockText : (msg.isEmpty ? "PIN gir" : msg))
                .font(.footnote).foregroundColor(remaining > 0 || !msg.isEmpty ? .red : .secondary)
                .multilineTextAlignment(.center).frame(minHeight: 34)
            PinEntry(text: $pin, maxLen: pinLen > 0 ? pinLen : 6, minLen: pinLen > 0 ? pinLen : 4,
                     disabled: remaining > 0, shake: shake,
                     bioSymbol: (bioEnabled && bioAvail) ? Biometrics.symbol : nil, onBio: { runBio() }, submitTitle: "Aç", onSubmit: tryPin)
            Button("PIN'imi unuttum") { msg = ""; pin = ""; mode = .recovery }
                .font(.footnote).foregroundColor(.secondary)
            Spacer(minLength: 0)
        }
        .padding()
    }
    private var recoveryView: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 10)
            LockGlyph(symbol: "key.fill")
            LockTitle(text: "Kurtarma kodu")
            Text(remaining > 0 ? lockText : (msg.isEmpty ? "Kurulumda gösterilen 12 haneli kodu gir." : msg))
                .font(.footnote).foregroundColor(remaining > 0 || !msg.isEmpty ? .red : .secondary)
                .multilineTextAlignment(.center).frame(minHeight: 34)
            PinEntry(text: $code, maxLen: 12, minLen: 12, disabled: remaining > 0, shake: shake, submitTitle: "Doğrula", onSubmit: tryCode)
            Button("Kodum yok: tüm verileri sil ve sıfırla") { showWipe = true }.font(.footnote).foregroundColor(.red)
            Button("Geri") { msg = ""; code = ""; mode = .pin }.font(.footnote).foregroundColor(.secondary)
            Spacer(minLength: 0)
        }
        .padding()
    }

    private func grantAccess() {
        guard !welcoming else { return }
        PinStore.resetFailures()
        if welcomeFx == 0 {
            lock.unlock()
        } else {
            welcoming = true
        }
    }
    private func fail(_ message: String) {
        PinStore.registerFailure()
        remaining = PinStore.remaining()
        pin = ""; code = ""; msg = message
        Haptics.error()
        withAnimation(.linear(duration: 0.35)) { shake += 1 }
    }
    private func tryPin() {
        guard remaining == 0, pin.count >= 4, !welcoming else { return }
        if PinStore.checkPin(pin) { pin = ""; grantAccess() } else { fail("Hatalı PIN") }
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
        guard lock.locked, !bioBusy, bioEnabled, !welcoming, mode == .pin else { return }
        bioBusy = true
        Biometrics.authenticate(reason: "Uygulamanın kilidini aç") { ok in
            bioBusy = false
            if ok { grantAccess() }
        }
    }
}
