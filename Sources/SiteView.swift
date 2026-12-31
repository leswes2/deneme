// Sources/SiteView.swift
import SwiftUI
import UIKit

struct SiteView: View {
    @ObservedObject private var site = SiteManager.shared
    @State private var showClear = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button(site.running ? "Kapat" : "Aç") {
                        if site.running { site.stop() } else { site.start() }
                    }
                    Text(site.status).foregroundColor(.secondary)
                }
                if !site.link.isEmpty {
                    Section("Link") {
                        Text(site.link).textSelection(.enabled)
                        Button("Kopyala") { UIPasteboard.general.string = site.link }
                    }
                }
                Section("Ziyaretçiler (\(site.visitors.count))") {
                    if site.visitors.isEmpty {
                        Text("Kayıt yok").foregroundColor(.secondary)
                    } else {
                        Button(role: .destructive) {
                            showClear = true
                        } label: {
                            Text("Tümünü Sil")
                        }
                    }
                    ForEach(site.visitors) { v in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(v.ip).font(.headline).textSelection(.enabled)
                                Spacer()
                                Button(role: .destructive) {
                                    site.remove(id: v.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                            }
                            Text(v.agent).font(.caption)
                            Text("\(v.method) \(v.path)").font(.caption)
                            if !v.language.isEmpty { Text("Dil: \(v.language)").font(.caption) }
                            if !v.referer.isEmpty { Text("Geldiği yer: \(v.referer)").font(.caption) }
                            if !v.deviceInfo.isEmpty {
                                Text(v.deviceInfo).font(.caption2).foregroundColor(.secondary)
                            }
                            Text(v.date, style: .time).font(.caption2).foregroundColor(.secondary)
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                site.remove(id: v.id)
                            } label: {
                                Label("Sil", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Site")
            .confirmationDialog("Tüm ziyaretçiler silinsin mi?", isPresented: $showClear, titleVisibility: .visible) {
                Button("Sil", role: .destructive) { site.clear() }
                Button("Vazgeç", role: .cancel) {}
            }
        }
    }
}
