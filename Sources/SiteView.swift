import SwiftUI
import UIKit

struct SiteView: View {
    @ObservedObject private var site = SiteManager.shared
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button(site.running ? "Kapat" : "Aç") {
                        if site.running { site.stop() } else { site.start() }
                    }
                    Text(site.status)
                        .foregroundColor(.secondary)
                }
                if !site.link.isEmpty {
                    Section("Link") {
                        Text(site.link)
                            .textSelection(.enabled)
                        Button("Kopyala") { UIPasteboard.general.string = site.link }
                    }
                }
                Section("Ziyaretçiler (\(site.visitors.count))") {
                    ForEach(site.visitors) { v in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(v.ip).font(.headline)
                            Text(v.agent).font(.caption)
                            Text(v.date, style: .time)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Site")
        }
        .onChange(of: phase) { p in
            if p == .background && site.running {
                site.stop("Arka plana geçildi, kapatıldı")
            }
        }
    }
}
