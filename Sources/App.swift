// Sources/App.swift
// Site sekmesi kaldirildi
import SwiftUI

@main
struct DarkToolsApp: App {
    @StateObject private var lock = AppLock()
    var body: some Scene {
        WindowGroup { RootView().environmentObject(lock) }
    }
}

struct GXGmailSarmal: View {
    @State private var sekme = 0
    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $sekme) {
                Text("Gmail").tag(0)
                Text("GX").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            ZStack {
                LeswesGmailView()
                    .opacity(sekme == 0 ? 1 : 0)
                    .allowsHitTesting(sekme == 0)
                    .accessibilityHidden(sekme != 0)
                GXView()
                    .opacity(sekme == 1 ? 1 : 0)
                    .allowsHitTesting(sekme == 1)
                    .accessibilityHidden(sekme != 1)
            }
        }
    }
}

struct MainTabs: View {
    @State private var tab = 0
    @State private var kbShown = false
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("accent2On") private var accent2On = false
    @AppStorage("accent2Hex") private var accent2Hex = Theme.defaultHex2
    @AppStorage("glowOn") private var glowOn = false
    @AppStorage("glowLevel") private var glowLevel = 8.0
    private let items: [(String, String)] = [
        ("IP", "network"), ("Port", "scope"), ("EXIF", "photo"),
        ("Sorgu", "magnifyingglass"), ("Notlar", "note.text"), ("Kasa", "lock.shield"),
        ("Araçlar", "wrench.and.screwdriver"), ("OSINT", "magnifyingglass.circle"),
        ("Gmail", "envelope"), ("GEOINT", "location.viewfinder"),
        ("Şifreler", "key.fill"),
        ("Banner", "paintbrush"),
        ("Proxy", "globe"),
        ("Tarayıcı", "doc.text.magnifyingglass"),
        ("Saber", "sparkles"),
        ("Ayarlar", "gearshape")]

    @ViewBuilder private func page<C: View>(_ i: Int, @ViewBuilder _ c: () -> C) -> some View {
        c().opacity(tab == i ? 1 : 0).allowsHitTesting(tab == i).accessibilityHidden(tab != i)
    }
    private func select(_ i: Int) {
        if tab == i { return }
        Haptics.light()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(Theme.spring) { tab = i }
    }
    private var bar: some View {
        let accent = Color(hex: accentHex)
        let grad = Theme.gradient(accentHex, accent2On ? accent2Hex : nil)
        return HStack(spacing: 0) {
            ForEach(0..<items.count, id: \.self) { i in
                let selected = tab == i
                Button { select(i) } label: {
                    VStack(spacing: 3) {
                        Capsule()
                            .fill(selected ? grad : Theme.gradient("00000000", nil))
                            .frame(width: 16, height: 3)
                            .opacity(selected ? 1 : 0)
                            .neonGlow(accent, on: glowOn && selected, level: glowLevel)
                        Image(systemName: items[i].1)
                            .font(.system(size: selected ? 21 : 19))
                            .neonGlow(accent, on: glowOn && selected, level: glowLevel)
                        Text(selected ? items[i].0 : " ")
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize()
                            .frame(height: 12)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .foregroundColor(selected ? accent : .gray)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 2)
        .background(.ultraThinMaterial)
        .overlay(Divider(), alignment: .top)
    }

    var body: some View {
        ZStack {
            page(0) { DIContentView() }
            page(1) { PSContentView() }
            page(2) { ExifView() }
            page(3) { QXQueryView() }
            page(4) { OBNotesRoot() }
            page(5) { VXVaultView() }
            page(6) { ATAraclarView(active: tab == 6) }
            page(7) { OSINTHubView() }
            page(8) { GXGmailSarmal() }
            page(9) { GeoHubSarmal() }
            page(10) { SifXView(active: tab == 10) }
            page(11) { BannerStudyoView() }
            page(12) { ProxXEkran() }
            page(13) { AcikDosyaView(active: tab == 13) }
            page(14) { SBView() }
            page(15) { SettingsView() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !kbShown { bar }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in kbShown = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in kbShown = false }
    }
}

struct RootView: View {
    @EnvironmentObject private var lock: AppLock
    @Environment(\.scenePhase) private var phase
    @AppStorage("themeMode") private var themeMode = 0
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    private var scheme: ColorScheme? { themeMode == 1 ? .light : (themeMode == 2 ? .dark : nil) }

    var body: some View {
        let accent = Color(hex: accentHex)
        ZStack {
            if lock.isSetup {
                MainTabs()
                    .id(lock.sessionID)
                    .allowsHitTesting(!lock.locked)
                    .accessibilityHidden(lock.locked)
            }
            if !lock.isSetup {
                SetupView().transition(.opacity)
            } else if lock.locked {
                LockView().transition(.opacity)
            } else if lock.cover {
                PrivacyCover()
            }
        }
        .animation(Theme.spring, value: lock.locked)
        .animation(Theme.spring, value: lock.isSetup)
        .background(TouchCatcher { lock.touch() })
        .onChange(of: phase) { p in lock.phaseChanged(p) }
        .preferredColorScheme(scheme)
        .accentColor(accent)
        .tint(accent)
    }
}
