import SwiftUI

@main
struct DarkToolsApp: App {
    @StateObject private var lock = AppLock()
    var body: some Scene {
        WindowGroup { RootView().environmentObject(lock) }
    }
}

struct MainTabs: View {
    @State private var tab = 0
    var body: some View {
        TabView(selection: $tab) {
            DIContentView().fadeIn().tabItem { Label("IP", systemImage: "network") }.tag(0)
            PSContentView().fadeIn().tabItem { Label("Port", systemImage: "scope") }.tag(1)
            ExifView().fadeIn().tabItem { Label("EXIF", systemImage: "photo") }.tag(2)
            QXQueryView().fadeIn().tabItem { Label("Sorgu", systemImage: "magnifyingglass") }.tag(3)
            SettingsView().fadeIn().tabItem { Label("Ayarlar", systemImage: "gearshape") }.tag(4)
        }
        .onChange(of: tab) { _ in
            Haptics.light()
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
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
