// Sources/RAT/RAT_App.swift
// Mevcut App.swift'e DOKUNMADAN: CihazlarView + PollingServisi yaşam döngüsü.
// Uygulama girişine eklenmesi için App.swift içindeki Root/ContentView'e
// .environment(store) + .task { ... } satırları eklenecek (sonraki adım).

import SwiftUI

@MainActor
final class RATBootstrap: ObservableObject {
    static let shared = RATBootstrap()

    let store = CihazStore()
    private var polling: PollingServisi?
    private var basladi = false

    func baslat() {
        guard !basladi else {
            Task { await polling?.yenidenBaslat() }
            return
        }
        basladi = true
        let p = PollingServisi(store: store)
        polling = p
        Task { await p.baslat() }
    }

    func durdur() {
        Task { await polling?.durdur() }
    }
}

// Mevcut giriş ekranına eklenmek üzere hazır sarmalayıcı.
struct RATRoot: View {
    @StateObject private var boot = RATBootstrap.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        CihazlarView()
            .environment(boot.store)
            .onAppear { boot.baslat() }
            .onChange(of: scenePhase) { _, yeni in
                switch yeni {
                case .active: boot.baslat()
                case .background, .inactive: boot.durdur()
                @unknown default: break
                }
            }
    }
}
