// Sources/App.swift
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
    @State private var loaded: Set<Int> = [0]
    @State private var kbShown = false
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("accent2On") private var accent2On = false
    @AppStorage("accent2Hex") private var accent2Hex = Theme.defaultHex2
    @AppStorage("glowOn") private var glowOn = false
    @AppStorage("glowLevel") private var glowLevel = 8.0
    @AppStorage("barStyle") private var barStyle = 0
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
        ("BLE", "antenna.radiowaves.left.and.right"),
        ("Klavye", "keyboard"),
        ("DDoS", "bolt.horizontal.fill"),
        ("Anonim", "eye.slash"),
        ("Kod", "curlybraces"),
        ("Site", "globe.europe.africa"),
        ("Ayarlar", "gearshape")]

    @ViewBuilder private func page<C: View>(_ i: Int, @ViewBuilder _ c: () -> C) -> some View {
        if loaded.contains(i) {
            c().opacity(tab == i ? 1 : 0).allowsHitTesting(tab == i).accessibilityHidden(tab != i)
        }
    }
    private func select(_ i: Int) {
        if tab == i { return }
        Haptics.light()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        loaded.insert(i)
        tab = i
    }

    @ViewBuilder private func secimIsareti() -> some View {
        let accent = Color(hex: accentHex)
        switch barStyle {
        case 1:
            Circle().fill(accent.opacity(0.2)).frame(width: 32, height: 32)
        case 2:
            RoundedRectangle(cornerRadius: 10).fill(accent.opacity(0.22)).frame(width: 34, height: 28)
        case 3:
            Circle().fill(accent.opacity(0.55)).frame(width: 30, height: 30).blur(radius: 10)
        case 4:
            Capsule().fill(Theme.gradient(accentHex, accent2On ? accent2Hex : nil))
                .frame(width: 36, height: 28)
                .neonGlow(accent, on: glowOn, level: glowLevel)
        case 6:
            Rectangle().fill(accent.opacity(0.18)).frame(width: 36, height: 28)
        case 7:
            Capsule().fill(accent.opacity(0.25)).frame(width: 42, height: 28)
        case 9:
            RoundedRectangle(cornerRadius: 9).stroke(accent, lineWidth: 1.5)
                .frame(width: 36, height: 28)
                .neonGlow(accent, on: true, level: 6)
        case 10:
            Circle().fill(Theme.gradient(accentHex, accent2On ? accent2Hex : nil))
                .frame(width: 32, height: 32)
                .neonGlow(accent, on: glowOn, level: glowLevel)
        case 13:
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(accent.opacity(0.28))
                .frame(width: 32, height: 30)
        case 14:
            Circle().stroke(accent.opacity(0.7), lineWidth: 1).frame(width: 31, height: 31)
        default:
            EmptyView()
        }
    }

    @ViewBuilder private func barItem(_ i: Int) -> some View {
        let accent = Color(hex: accentHex)
        let grad = Theme.gradient(accentHex, accent2On ? accent2Hex : nil)
        let selected = tab == i
        let dolu = selected && (barStyle == 4 || barStyle == 10)
        Button { select(i) } label: {
            VStack(spacing: 2) {
                if barStyle == 0 || barStyle == 5 || barStyle == 8 || barStyle == 12 {
                    Capsule()
                        .fill(selected ? grad : Theme.gradient("00000000", nil))
                        .frame(width: 16, height: 3)
                        .opacity(selected ? 1 : 0)
                        .neonGlow(accent, on: glowOn && selected, level: glowLevel)
                }
                ZStack {
                    if selected {
                        secimIsareti()
                    }
                    Image(systemName: items[i].1)
                        .font(.system(size: selected ? 19 : 17, weight: selected ? .semibold : .regular))
                        .foregroundColor(dolu ? .white : (selected ? accent : .gray))
                        .neonGlow(accent, on: (glowOn || barStyle == 3) && selected && !dolu,
                                  level: barStyle == 3 ? max(glowLevel, 10) : glowLevel)
                }
                .frame(height: 30)
                if barStyle == 11 {
                    Circle()
                        .fill(accent)
                        .frame(width: 5, height: 5)
                        .opacity(selected ? 1 : 0)
                        .frame(height: 11)
                } else {
                    Text(selected ? items[i].0 : " ")
                        .font(.system(size: 9, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .frame(height: 11)
                        .foregroundColor(selected ? accent : .gray)
                }
            }
            .frame(width: 58)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private var barRow: some View {
        HStack(spacing: 0) {
            ForEach(0..<items.count, id: \.self) { i in barItem(i).id(i) }
        }
    }

    private var scrollableBarRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                barRow.padding(.horizontal, 4)
            }
            .onChange(of: tab) { v in
                withAnimation(Theme.spring) { proxy.scrollTo(v, anchor: .center) }
            }
        }
    }

    @ViewBuilder private var bar: some View {
        let accent = Color(hex: accentHex)
        switch barStyle {
        case 1:
            scrollableBarRow
                .padding(.horizontal, 3)
                .padding(.vertical, 3)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(accent.opacity(0.35), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.35), radius: 14, y: 6)
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
        case 2:
            scrollableBarRow
                .background(.ultraThinMaterial)
                .overlay(
                    LinearGradient(gradient: Gradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0.02)]),
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 1),
                    alignment: .top)
        case 3:
            scrollableBarRow
                .background(Color.black.opacity(0.55))
                .background(.ultraThinMaterial)
                .overlay(accent.opacity(0.5).frame(height: 1), alignment: .top)
        case 4:
            scrollableBarRow
                .padding(.vertical, 2)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(0.12), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.25), radius: 10, y: 4)
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
        case 5:
            scrollableBarRow
                .background(.ultraThinMaterial)
                .overlay(
                    LinearGradient(gradient: Gradient(colors: [accent.opacity(0), accent, accent.opacity(0)]),
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(height: 2),
                    alignment: .top)
        case 6:
            scrollableBarRow
                .background(Color.black.opacity(0.7))
                .background(.ultraThinMaterial)
                .overlay(Rectangle().stroke(accent.opacity(0.6), lineWidth: 1))
        case 7:
            scrollableBarRow
                .padding(.vertical, 3)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(accent.opacity(0.5), lineWidth: 1))
                .shadow(color: accent.opacity(0.35), radius: 12, y: 4)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
        case 9:
            scrollableBarRow
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(accent, lineWidth: 1.5))
                .shadow(color: accent.opacity(0.6), radius: 10)
                .padding(.horizontal, 6)
                .padding(.bottom, 4)
        case 10:
            scrollableBarRow
                .background(accent.opacity(0.22))
                .background(.ultraThinMaterial)
        case 12:
            scrollableBarRow
                .background(Color.black)
        case 13:
            scrollableBarRow
                .padding(.vertical, 3)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: Color.black.opacity(0.3), radius: 10, y: 4)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
        case 14:
            scrollableBarRow
        default:
            scrollableBarRow
                .background(.ultraThinMaterial)
                .overlay(Divider(), alignment: .top)
        }
    }

    var body: some View {
        ZStack {
            page(0) { DIContentView() }
            page(1) { PSContentView() }
            page(2) { ExifSarmal() }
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
            page(15) { BLEView(active: tab == 15) }
            page(16) { AnaEkranView() }
            page(17) { ProxDDoSView() }
            page(18) { AnonimView() }
            page(19) { CodeRunnerView() }
            page(20) { SiteView() }
            page(21) { SettingsView() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !kbShown { bar.animation(Theme.spring, value: tab) }
        }
        .animation(Theme.spring, value: barStyle)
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
