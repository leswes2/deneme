// Sources/XSSScannerView.swift
import SwiftUI

private struct ManualHeaderEntry: Identifiable {
    let id = UUID()
    var key: String = ""
    var value: String = ""
}

struct XSSScannerView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @StateObject private var scanner = XSSScanner()
    @State private var target: String = ""
    @State private var onlyFindings = true
    @State private var expandedID: UUID? = nil
    @State private var customPayload: String = ""
    @State private var customPayloads: [String] = []

    @State private var testQuery = true
    @State private var testPath = true
    @State private var testHeaders = true
    @State private var testPost = false
    @State private var verifyExecution = false
    @State private var trustSelfSigned = true
    @State private var followRedirects = false
    @State private var showOptions = false
    @State private var showShareSheet = false
    @State private var reportText = ""

    // Yeni seçenekler
    @State private var domTest = false
    @State private var domVerifyLimit = 8
    @State private var storedTest = false
    @State private var storedCheckURL: String = ""
    @State private var manualCookie: String = ""
    @State private var manualHeaderEntries: [ManualHeaderEntry] = []

    var accent: Color { Color(hex: accentHex) }

    var vulnerableCount: Int { scanner.results.filter { $0.status == .vulnerable }.count }
    var encodedCount: Int { scanner.results.filter { $0.status == .encoded }.count }
    var partialCount: Int { scanner.results.filter { $0.status == .partial }.count }
    var confirmedCount: Int { scanner.results.filter { $0.confirmedExecuted }.count }

    var filteredResults: [XSSFinding] {
        onlyFindings ? scanner.results.filter { $0.status != .clean && $0.status != .skipped } : scanner.results
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                ATCard(title: "Oto XSS Tarayıcı", accent: accent) {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("IP / domain / URL (örn: 192.168.1.5 veya http://localhost:3000)", text: $target)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .keyboardType(.URL)

                        Button {
                            withAnimation { showOptions.toggle() }
                        } label: {
                            Label(showOptions ? "Seçenekleri Gizle" : "Gelişmiş Seçenekler", systemImage: "slider.horizontal.3")
                                .font(.caption)
                        }

                        if showOptions {
                            VStack(alignment: .leading, spacing: 4) {
                                Toggle("Query parametreleri", isOn: $testQuery).font(.caption2)
                                Toggle("Path (URL yolu)", isOn: $testPath).font(.caption2)
                                Toggle("HTTP header (UA/Referer/XFF)", isOn: $testHeaders).font(.caption2)
                                Toggle("POST body", isOn: $testPost).font(.caption2)
                                Divider()
                                Toggle("Gerçek tarayıcıda doğrula (WKWebView)", isOn: $verifyExecution).font(.caption2)
                                Toggle("Self-signed sertifikaya güven", isOn: $trustSelfSigned).font(.caption2)
                                Toggle("Yönlendirmeleri takip et", isOn: $followRedirects).font(.caption2)

                                Divider()
                                Toggle("DOM tabanlı XSS (URL fragment, sunucuya gitmez)", isOn: $domTest).font(.caption2)
                                if domTest {
                                    Stepper("DOM test limiti: \(domVerifyLimit)", value: $domVerifyLimit, in: 1...30)
                                        .font(.caption2)
                                    Text("Not: Payload URL fragment (#...) olarak eklenir; sayfanın JS'i location.hash'i güvensiz işliyorsa tetiklenir.")
                                        .font(.caption2).foregroundColor(.gray)
                                }

                                Divider()
                                Toggle("Stored XSS kontrolü", isOn: $storedTest).font(.caption2)
                                if storedTest {
                                    TextField("Kontrol URL'si (payload'ın göründüğü sayfa)", text: $storedCheckURL)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.caption2)
                                        .autocapitalization(.none)
                                        .disableAutocorrection(true)
                                        .keyboardType(.URL)
                                    Text("Not: Ana taramada bulunan ilk 5 farklı zafiyetli payload bu URL'de kalıcı olarak görünüyor mu kontrol edilir.")
                                        .font(.caption2).foregroundColor(.gray)
                                }

                                Divider()
                                TextField("Cookie (opsiyonel, authenticated tarama için)", text: $manualCookie)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.caption2)
                                    .autocapitalization(.none)
                                    .disableAutocorrection(true)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Özel Header'lar").font(.caption2.bold())
                                    ForEach($manualHeaderEntries) { $entry in
                                        HStack {
                                            TextField("Header adı", text: $entry.key)
                                                .textFieldStyle(.roundedBorder).font(.caption2)
                                                .autocapitalization(.none).disableAutocorrection(true)
                                            TextField("Değer", text: $entry.value)
                                                .textFieldStyle(.roundedBorder).font(.caption2)
                                                .autocapitalization(.none).disableAutocorrection(true)
                                            Button {
                                                manualHeaderEntries.removeAll { $0.id == entry.id }
                                            } label: {
                                                Image(systemName: "trash").font(.caption2)
                                            }
                                        }
                                    }
                                    Button {
                                        manualHeaderEntries.append(ManualHeaderEntry())
                                    } label: {
                                        Label("Header Ekle", systemImage: "plus.circle").font(.caption2)
                                    }
                                }
                            }
                            .toggleStyle(.switch)

                            if verifyExecution {
                                Text("Not: Zafiyet/kısmi bulunan ilk 10 sonuç gerçek WKWebView'da açılıp alert/confirm/prompt gerçekten tetikleniyor mu test edilir. Yavaş olabilir.")
                                    .font(.caption2).foregroundColor(.gray)
                            }

                            HStack {
                                TextField("Özel payload ekle (TOKEN kullanabilirsin)", text: $customPayload)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.caption)
                                Button("Ekle") {
                                    guard !customPayload.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                                    customPayloads.append(customPayload)
                                    customPayload = ""
                                }.font(.caption)
                            }
                            if !customPayloads.isEmpty {
                                ForEach(customPayloads, id: \.self) { p in
                                    HStack {
                                        Text(p).font(.caption2).foregroundColor(.gray)
                                        Spacer()
                                        Button {
                                            customPayloads.removeAll { $0 == p }
                                        } label: {
                                            Image(systemName: "trash").font(.caption2)
                                        }
                                    }
                                }
                            }
                        }

                        HStack {
                            Button {
                                Haptics.light()
                                let headerDict = Dictionary(uniqueKeysWithValues: manualHeaderEntries
                                    .filter { !$0.key.trimmingCharacters(in: .whitespaces).isEmpty }
                                    .map { ($0.key, $0.value) })
                                let opts = XSSScanOptions(testQuery: testQuery, testPath: testPath,
                                                           testHeaders: testHeaders, testPost: testPost,
                                                           verifyExecution: verifyExecution,
                                                           trustSelfSigned: trustSelfSigned,
                                                           followRedirects: followRedirects,
                                                           domTest: domTest,
                                                           domVerifyLimit: domVerifyLimit,
                                                           storedTest: storedTest,
                                                           storedCheckURL: storedCheckURL,
                                                           manualCookie: manualCookie,
                                                           manualHeaders: headerDict)
                                scanner.scan(rawInput: target, options: opts, customPayloads: customPayloads)
                            } label: {
                                Label("Taramayı Başlat", systemImage: "bolt.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(accent)
                            .disabled(target.trimmingCharacters(in: .whitespaces).isEmpty || scanner.isScanning)

                            if scanner.isScanning {
                                Button(role: .destructive) { scanner.cancel() } label: {
                                    Image(systemName: "xmark.circle.fill")
                                }
                                .buttonStyle(.bordered)
                            }
                        }

                        if scanner.isScanning || scanner.total > 0 {
                            VStack(alignment: .leading, spacing: 4) {
                                ProgressView(value: Double(scanner.completed), total: Double(max(scanner.total, 1)))
                                    .tint(accent)
                                Text(scanner.statusText).font(.caption2).foregroundColor(.gray)
                            }
                        }
                    }
                }

                if let waf = scanner.wafBanner {
                    ATCard(title: "⚠️ WAF/Filtre Uyarısı", accent: .orange) {
                        Text(waf).font(.caption2).foregroundColor(.orange)
                    }
                }

                if let hr = scanner.headerReport {
                    ATCard(title: "Güvenlik Başlıkları", accent: accent) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(hr.items) { item in
                                HStack(alignment: .top) {
                                    Image(systemName: item.present ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                        .foregroundColor(item.present ? .green : .orange)
                                        .font(.caption2)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.headerName).font(.caption2.bold())
                                        Text(item.risk).font(.caption2).foregroundColor(.gray)
                                    }
                                }
                            }
                        }
                    }
                }

                if !scanner.results.isEmpty {
                    ATCard(title: "Özet", accent: accent) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 14) {
                                summaryBadge("Zafiyet", vulnerableCount, .red)
                                summaryBadge("Filtreli", encodedCount, .orange)
                                summaryBadge("Kısmi", partialCount, .yellow)
                                if confirmedCount > 0 {
                                    summaryBadge("Doğrulandı", confirmedCount, .purple)
                                }
                                Spacer()
                            }
                            HStack {
                                Toggle("Sadece bulgular", isOn: $onlyFindings)
                                    .font(.caption2).toggleStyle(.switch).labelsHidden()
                                Text("Sadece bulgular").font(.caption2).foregroundColor(.gray)
                                Spacer()
                                Button {
                                    reportText = scanner.buildReport()
                                    showShareSheet = true
                                } label: {
                                    Label("Raporu Paylaş", systemImage: "square.and.arrow.up")
                                        .font(.caption2)
                                }
                            }
                        }
                    }

                    LazyVStack(spacing: 8) {
                        ForEach(filteredResults) { finding in
                            findingRow(finding)
                        }
                    }
                }
            }
            .padding(10)
        }
        .sheet(isPresented: $showShareSheet) {
            ActivityShareSheet(items: [reportText])
        }
    }

    @ViewBuilder
    private func summaryBadge(_ label: String, _ count: Int, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(count)").font(.headline).foregroundColor(color)
            Text(label).font(.caption2).foregroundColor(.gray)
        }
    }

    @ViewBuilder
    private func findingRow(_ finding: XSSFinding) -> some View {
        let isExpanded = expandedID == finding.id
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Circle().fill(statusColor(finding.status)).frame(width: 8, height: 8)
                Text(finding.status.rawValue).font(.caption.bold()).foregroundColor(statusColor(finding.status))
                if finding.confirmedExecuted {
                    Image(systemName: "checkmark.seal.fill").foregroundColor(.purple).font(.caption2)
                }
                Spacer()
                Text("[\(finding.method)/\(finding.point.rawValue)] \(finding.category)")
                    .font(.caption2).foregroundColor(.gray)
            }
            Text("Hedef: \(finding.parameter)").font(.caption2).foregroundColor(.gray)

            if isExpanded {
                ATRow(key: "Tam URL", value: finding.testedURL)
                ATRow(key: "Payload", value: finding.payload)
                if !finding.snippet.isEmpty { ATRow(key: "Yanıttaki Bağlam", value: finding.snippet) }
                if let code = finding.httpStatus { Text("HTTP \(code)").font(.caption2).foregroundColor(.gray) }
                if finding.confirmedExecuted {
                    Text("Gerçek tarayıcıda alert/confirm/prompt tetiklendi.")
                        .font(.caption2).foregroundColor(.purple)
                }
            }
        }
        .padding(10)
        .background(Color.gray.opacity(0.12))
        .cornerRadius(10)
        .onTapGesture { withAnimation { expandedID = isExpanded ? nil : finding.id } }
    }

    private func statusColor(_ status: XSSStatus) -> Color {
        switch status {
        case .vulnerable: return .red
        case .encoded: return .orange
        case .partial: return .yellow
        case .clean: return .green
        case .skipped: return .blue
        case .error: return .gray
        }
    }
}

// MARK: - Paylaşım Sayfası (UIActivityViewController sarmalayıcı)

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
