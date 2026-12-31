import SwiftUI
import UIKit

struct SiteView: View {
    @ObservedObject private var site = SiteManager.shared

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
                            Text(v.ip).font(.headline).textSelection(.enabled)
                            Text(v.agent).font(.caption)
                            if !v.language.isEmpty {
                                Text("Dil: \(v.language)").font(.caption)
                            }
                            if !v.referer.isEmpty {
                                Text("Geldiği yer: \(v.referer)").font(.caption)
                            }
                            if !v.headers.isEmpty {
                                Text("Başlıklar: \(v.headers)").font(.caption)
                            }
                            Text(v.date, style: .time)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Site")
        }
    }
}
