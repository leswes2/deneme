// Sources/AcikDosyaView.swift
// Açık Dosya Tarayıcı — arayüz. Çekirdek (model + motor) için AcikDosyaCekirdek.swift.
//
// v3: Önizleme sayfasına "Tam içeriği yükle" eklendi — 4096 bayt sınırı olmadan
// (2 MB'a kadar) dosyanın tamamını ayrı bir istekle çeker.

import SwiftUI
import UIKit

// MARK: - Durum Filtresi

enum ADFilter: String, CaseIterable, Identifiable {
    case all = "Hepsi"
    case ok = "2xx"
    case redirect = "3xx"
    case auth = "401/403"
    case other = "Diğer"

    var id: String { rawValue }

    func matches(_ code: Int) -> Bool {
        switch self {
        case .all:      return true
        case .ok:       return (200..<300).contains(code)
        case .redirect: return (300..<400).contains(code)
        case .auth:     return code == 401 || code == 403
        case .other:    return !((200..<400).contains(code) || code == 401 || code == 403)
        }
    }
}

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
    @AppStorage("ad_acceptCerts") private var acceptCerts = true
    @AppStorage("ad_soft404") private var soft404 = true
    @AppStorage("ad_retry429") private var retry429 = true
    @AppStorage("ad_tryExt") private var tryExt = false
    @AppStorage("ad_extList") private var extList = ".bak,.old,~,.zip,.txt"
    @AppStorage("ad_headers") private var headersText = ""
    @AppStorage("ad_exportFormat") private var exportFormat = "txt"

    @State private var target = ""
    @State private var selectedCategories: Set<ADCategory> = Set(ADCategory.allCases)
    @State private var extraPathsText = ""
    @State private var showSettings = false
    @State private var showOnlyHits = true
    @State private var filter: ADFilter = .all
    @State private var selectedResult: ADResult?

    private var accent: Color { Color(hex: accentHex) }

    private var parsedExtensions: [String] {
        guard tryExt else { return [] }
        return extList
            .split(whereSeparator: { $0 == "," || $0 == "\n" || $0 == " " })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { ($0.hasPrefix(".") || $0.hasPrefix("~")) ? $0 : "." + $0 }
    }

    private var activePaths: [ADPath] {
        let extra = extraPathsText
            .split(whereSeparator: { $0 == "\n" || $0 == "," })
            .map(String.init)
        return ADWordlist.build(categories: selectedCategories, extra: extra,
                                extensions: parsedExtensions)
    }

    private var config: ADConfig {
        ADConfig(scheme: scheme, concurrency: concurrency, timeout: timeoutSeconds,
                 followRedirects: followRedirects, userAgent: userAgent,
                 headersText: headersText, acceptInvalidCerts: acceptCerts,
                 detectSoft404: soft404, autoRetry429: retry429)
    }

    private var visibleResults: [ADResult] {
        var list = showOnlyHits ? engine.results.filter { $0.isHit } : engine.results
        list = list.filter { filter.matches($0.statusCode) }
        return list.sorted { a, b in
            let ka = a.statusCode == 0 ? 999 : a.statusCode
            let kb = b.statusCode == 0 ? 999 : b.statusCode
            return ka != kb ? ka < kb : a.path < b.path
        }
    }

    private var exportResults: [ADResult] {
        engine.results.filter { $0.isHit }.sorted {
            $0.statusCode != $1.statusCode ? $0.statusCode < $1.statusCode : $0.path < $1.path
        }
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
                        ShareButton(item: exportText()) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .disabled(exportResults.isEmpty)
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
                    engine.start(target: target, paths: activePaths, config: config)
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

    // MARK: İstatistik + Filtre Çubuğu

    private var statsBar: some View {
        VStack(spacing: 6) {
            HStack {
                Label("\(engine.stats.hits)", systemImage: "checkmark.seal.fill")
                    .foregroundColor(.green)
                Spacer()
                Text(engine.progressText)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Spacer()
                Toggle("Sadece sonuçlar", isOn: $showOnlyHits)
                    .toggleStyle(.switch)
                    .labelsHidden()
                Text("Sadece sonuçlar")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Picker("", selection: $filter) {
                ForEach(ADFilter.allCases) { f in
                    Text(f.rawValue).tag(f)
                }
            }
            .pickerStyle(.segmented)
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
                .contextMenu {
                    Button {
                        UIPasteboard.general.string = r.fullURL
                    } label: {
                        Label("URL'yi kopyala", systemImage: "doc.on.doc")
                    }
                }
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
                Text("\(r.contentType) • \(r.contentLength) B" + (r.isSoft404 ? " • sahte (soft-404)" : ""))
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
                    Toggle("Geçersiz sertifikayı kabul et", isOn: $acceptCerts)
                    Toggle("Sahte (soft-404) sonuçları ele", isOn: $soft404)
                    Toggle("429'da bekle ve tekrar dene", isOn: $retry429)
                }
                Section("Uzantı Denemesi") {
                    Toggle("Her yola uzantı ekle", isOn: $tryExt)
                    if tryExt {
                        TextField(".bak,.old,~,.zip", text: $extList)
                            .font(.caption)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                    }
                }
                Section("İstek") {
                    TextField("User-Agent", text: $userAgent)
                        .font(.caption)
                        .autocapitalization(.none)
                }
                Section("Özel Header / Cookie (her satır: Ad: değer)") {
                    TextEditor(text: $headersText)
                        .frame(minHeight: 70)
                        .font(.system(.caption, design: .monospaced))
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                Section("Özel Yollar (virgül veya yeni satır ile)") {
                    TextEditor(text: $extraPathsText)
                        .frame(minHeight: 100)
                        .font(.system(.caption, design: .monospaced))
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                Section("Dışa Aktarma Biçimi") {
                    Picker("Biçim", selection: $exportFormat) {
                        Text("TXT").tag("txt")
                        Text("CSV").tag("csv")
                        Text("JSON").tag("json")
                    }
                    .pickerStyle(.segmented)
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
                        Text("Boyut: \(r.sizeLabel)")
                        if !r.location.isEmpty { Text("Yönlendirme: \(r.location)") }
                        if r.isSoft404 { Text("Not: Bu sonuç sahte (soft-404) olarak işaretlendi.") }
                        if r.verified {
                            Text("Doğrulandı: İçerik bu yola özgü imzayı taşıyor.")
                                .foregroundColor(.green)
                        }
                    }
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)

                    Divider()

                    HStack {
                        Text(engine.contentText.isEmpty ? "Önizleme (ilk 4096 bayt)" : "Tam İçerik")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        if engine.contentLoading {
                            ProgressView().scaleEffect(0.7)
                        } else if engine.contentText.isEmpty {
                            Button {
                                engine.loadFullContent(for: r, config: config)
                            } label: {
                                Label("Tam içeriği yükle", systemImage: "arrow.down.doc")
                                    .font(.caption)
                            }
                        } else {
                            Button {
                                UIPasteboard.general.string = engine.contentText
                            } label: {
                                Label("İçeriği kopyala", systemImage: "doc.on.doc")
                                    .font(.caption)
                            }
                        }
                    }

                    if !engine.contentError.isEmpty {
                        Text(engine.contentError)
                            .font(.caption)
                            .foregroundColor(.red)
                    } else if !engine.contentText.isEmpty {
                        if engine.contentTruncated {
                            Text("Not: İçerik 2 MB sınırında kesildi.")
                                .font(.caption2)
                                .foregroundColor(.orange)
                        }
                        Text(engine.contentText)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(r.preview)
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding()
            }
            .onAppear { engine.resetContent() }
            .navigationTitle(r.path)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        UIPasteboard.general.string = r.fullURL
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Kapat") { selectedResult = nil }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    // MARK: Dışa Aktarım

    private func exportText() -> String {
        let list = exportResults
        switch exportFormat {
        case "csv":
            return ADExport.csv(results: list)
        case "json":
            return ADExport.json(target: target, time: Stamp.now(), results: list)
        default:
            return ADExport.text(target: target, time: Stamp.now(), results: list)
        }
    }
}
