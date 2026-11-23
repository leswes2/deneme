// Sources/AcikDosyaView.swift
// Açık Dosya Tarayıcı — arayüz. Çekirdek (model + motor) için AcikDosyaCekirdek.swift.

import SwiftUI

// MARK: - Ana Görünüm

struct AcikDosyaView: View {
    let active: Bool

    @StateObject private var engine = ADEngine()
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("glowOn") private var glowOn = false
    @AppStorage("glowLevel") private var glowLevel = 8.0

    @AppStorage("ad_concurrency") private var concurrency = 12
    @AppStorage("ad_timeout") private var timeoutSeconds = 5.0
    @AppStorage("ad_scheme") private var scheme = "https"
    @AppStorage("ad_followRedirects") private var followRedirects = false
    @AppStorage("ad_userAgent") private var userAgent = "Mozilla/5.0 (compatible; DarkTools-Scanner)"

    @State private var target = ""
    @State private var selectedCategories: Set<ADCategory> = Set(ADCategory.allCases)
    @State private var extraPathsText = ""
    @State private var showSettings = false
    @State private var showOnlyHits = true
    @State private var selectedResult: ADResult?

    private var accent: Color { Color(hex: accentHex) }

    private var activePaths: [ADPath] {
        let extra = extraPathsText
            .split(whereSeparator: { $0 == "\n" || $0 == "," })
            .map(String.init)
        return ADWordlist.build(categories: selectedCategories, extra: extra)
    }

    private var visibleResults: [ADResult] {
        let list = showOnlyHits ? engine.results.filter { $0.isHit } : engine.results
        return list.sorted { $0.statusCode == 0 ? false : ($1.statusCode == 0 ? true : $0.statusCode < $1.statusCode) }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                targetBar
                categoryBar
                Divider()
                statsBar
                resultsList
                Divider()
                footerBar
            }
            .navigationTitle("Açık Dosya Tarayıcı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 14) {
                        ShareButton(items: [exportText()])
                            .disabled(engine.results.isEmpty)
                        Button { showSettings = true } label: {
                            Image(systemName: "slider.horizontal.3")
                        }
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .tint(accent)
        .sheet(isPresented: $showSettings) { settingsSheet }
        .sheet(item: $selectedResult) { r in previewSheet(r) }
    }

    // MARK: Hedef Çubuğu

    private var targetBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Picker("", selection: $scheme) {
                    Text("https").tag("https")
                    Text("http").tag("http")
                }
                .pickerStyle(.segmented)
                .frame(width: 130)

                TextField("hedef: 10.10.10.5 veya example.com", text: $target)
                    .textFieldStyle(.roundedBorder)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .keyboardType(.URL)
            }

            Button {
                if engine.running {
                    engine.stop()
                } else {
                    engine.start(target: target, scheme: scheme, paths: activePaths,
                                 concurrency: concurrency, timeout: timeoutSeconds,
                                 followRedirects: followRedirects, userAgent: userAgent)
                }
            } label: {
                HStack {
                    Image(systemName: engine.running ? "stop.fill" : "play.fill")
                    Text(engine.running ? "Durdur" : "Taramayı Başlat (\(activePaths.count) yol)")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(engine.running ? .red : accent)
            .disabled(!engine.running && (target.trimmingCharacters(in: .whitespaces).isEmpty || activePaths.isEmpty))
        }
        .padding(.horizontal)
        .padding(.top, 10)
    }

    // MARK: Kategori Çubuğu

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ADCategory.allCases) { cat in
                    let on = selectedCategories.contains(cat)
                    Button {
                        if on { selectedCategories.remove(cat) } else { selectedCategories.insert(cat) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: cat.icon)
                            Text(cat.rawValue)
                        }
                        .font(.caption)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(on ? accent.opacity(0.22) : Color.gray.opacity(0.12))
                        .foregroundColor(on ? accent : .secondary)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 6)
        }
    }

    // MARK: İstatistik Çubuğu

    private var statsBar: some View {
        HStack {
            Label("\(engine.stats.hits)", systemImage: "checkmark.seal.fill")
                .foregroundColor(.green)
            Spacer()
            Text(engine.progressText)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Toggle("Sadece sonuçlar", isOn: $showOnlyHits)
                .toggleStyle(.switch)
                .labelsHidden()
            Text("Sadece sonuçlar")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    // MARK: Sonuç Listesi

    private var resultsList: some View {
        List {
            if visibleResults.isEmpty {
                Text(engine.running ? "Taranıyor..." : "Sonuç yok.")
                    .foregroundColor(.secondary)
                    .listRowSeparator(.hidden)
            }
            ForEach(visibleResults) { r in
                Button { selectedResult = r } label: {
                    resultRow(r)
                }
                .buttonStyle(.plain)
                .listRowSeparator(.visible)
                .modifier(RowFade())
            }
        }
        .listStyle(.plain)
        .modifier(HideTextBackground())
    }

    private func resultRow(_ r: ADResult) -> some View {
        HStack(spacing: 10) {
            Text(r.statusLabel)
                .font(.system(.caption, design: .monospaced).bold())
                .frame(width: 42)
                .padding(.vertical, 3)
                .background(r.statusColor.opacity(0.18))
                .foregroundColor(r.statusColor)
                .clipShape(RoundedRectangle(cornerRadius: 5))

            VStack(alignment: .leading, spacing: 2) {
                Text(r.path)
                    .font(.system(.footnote, design: .monospaced))
                    .lineLimit(1)
                Text("\(r.contentType) • \(r.contentLength) B")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: r.category.icon)
                .foregroundColor(.secondary)
                .font(.caption)
        }
        .padding(.vertical, 2)
    }

    // MARK: Alt Çubuk

    private var footerBar: some View {
        HStack {
            Text("Eş zamanlılık: \(concurrency) • Zaman aşımı: \(String(format: "%.1f", timeoutSeconds))sn")
                .font(.caption2)
                .foregroundColor(.secondary)
            Spacer()
            if engine.running {
                ProgressView()
                    .scaleEffect(0.8)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial)
    }

    // MARK: Ayarlar Sayfası

    private var settingsSheet: some View {
        NavigationView {
            Form {
                Section("Tarama") {
                    Stepper("Eş zamanlılık: \(concurrency)", value: $concurrency, in: 1...40)
                    Stepper("Zaman aşımı: \(String(format: "%.1f", timeoutSeconds)) sn",
                            value: $timeoutSeconds, in: 1...30, step: 0.5)
                    Toggle("Yönlendirmeleri takip et", isOn: $followRedirects)
                }
                Section("İstek") {
                    TextField("User-Agent", text: $userAgent)
                        .font(.caption)
                        .autocapitalization(.none)
                }
                Section("Özel Yollar (virgül veya yeni satır ile)") {
                    TextEditor(text: $extraPathsText)
                        .frame(minHeight: 100)
                        .font(.system(.caption, design: .monospaced))
                }
                Section {
                    Text("Toplam taranacak yol: \(activePaths.count)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("Ayarlar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Tamam") { showSettings = false }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    // MARK: Önizleme Sayfası

    private func previewSheet(_ r: ADResult) -> some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Group {
                        Text("Durum: \(r.statusLabel)").foregroundColor(r.statusColor)
                        Text("URL: \(r.fullURL)")
                        Text("İçerik Türü: \(r.contentType)")
                        Text("Boyut: \(r.contentLength) bayt")
                    }
                    .font(.system(.footnote, design: .monospaced))

                    Divider()

                    Text("Önizleme")
                        .font(.caption).foregroundColor(.secondary)
                    Text(r.preview)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding()
            }
            .navigationTitle(r.path)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Kapat") { selectedResult = nil }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    // MARK: Dışa Aktarım

    private func exportText() -> String {
        var lines = ["Açık Dosya Tarayıcı Sonuçları", "Hedef: \(target)", "Zaman: \(Stamp.now())", ""]
        for r in engine.results.sorted(by: { $0.statusCode < $1.statusCode }) {
            lines.append("[\(r.statusLabel)] \(r.path)  (\(r.contentType), \(r.contentLength)B)")
        }
        return lines.joined(separator: "\n")
    }
}
