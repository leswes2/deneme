// Sources/AcikDosyaView.swift
// Açık Dosya Tarayıcı — hedefte yaygın dosya/dizin isimlerini (admin, backup, config vb.)
// deneyip açık/erişilebilir olanları tespit eder. SADECE izinli ortamlarda (TryHackMe vb.)
// kullanım içindir.

import SwiftUI
import Foundation
import Combine

// MARK: - Kategoriler

enum ADCategory: String, CaseIterable, Identifiable, Hashable {
    case admin   = "Yönetim Panelleri"
    case backup  = "Yedekler"
    case config  = "Yapılandırma"
    case vcs     = "Sürüm Kontrol"
    case api     = "API / Servis"
    case upload  = "Depolama"
    case log     = "Log Dosyaları"
    case misc    = "Diğer"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .admin:  return "lock.shield"
        case .backup: return "archivebox"
        case .config: return "gearshape"
        case .vcs:    return "chevron.left.slash.chevron.right"
        case .api:    return "point.3.connected.trianglepath.dotted"
        case .upload: return "tray.and.arrow.up"
        case .log:    return "doc.text"
        case .misc:   return "questionmark.folder"
        }
    }
}

struct ADPath: Identifiable, Hashable {
    let id = UUID()
    let path: String
    let category: ADCategory
}

// MARK: - Kelime Listesi

enum ADWordlist {

    static func build(categories: Set<ADCategory>, extra: [String]) -> [ADPath] {
        var out: [ADPath] = []
        func add(_ list: [String], _ cat: ADCategory) {
            guard categories.contains(cat) else { return }
            for p in list { out.append(ADPath(path: p, category: cat)) }
        }
        add(admin, .admin)
        add(backup, .backup)
        add(config, .config)
        add(vcs, .vcs)
        add(api, .api)
        add(upload, .upload)
        add(log, .log)
        add(misc, .misc)
        for raw in extra {
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty else { continue }
            let p = t.hasPrefix("/") ? t : "/" + t
            out.append(ADPath(path: p, category: .misc))
        }
        // Aynı path birden fazla kez girmesin
        var seen = Set<String>()
        return out.filter { seen.insert($0.path).inserted }
    }

    static let admin = [
        "/admin", "/admin/", "/admin.php", "/admin.html", "/administrator",
        "/admin/login", "/admin/login.php", "/admin-login", "/adminarea",
        "/admincp", "/admincp.php", "/admin_area", "/admin_login",
        "/wp-admin", "/wp-admin/", "/wp-login.php", "/cpanel", "/webmail",
        "/phpmyadmin", "/phpMyAdmin", "/pma", "/pma/", "/myadmin",
        "/manager", "/manager/html", "/console", "/console/",
        "/dashboard", "/dashboard/", "/panel", "/panel/", "/controlpanel",
        "/webadmin", "/webadmin/", "/moderator", "/moderator/",
        "/login", "/login.php", "/login.html", "/signin", "/sign-in",
        "/user/login", "/account/login", "/auth", "/auth/login"
    ]

    static let backup = [
        "/backup", "/backup/", "/backups", "/backups/",
        "/backup.zip", "/backup.tar", "/backup.tar.gz", "/backup.tgz",
        "/backup.sql", "/backup.sql.gz", "/backup.old", "/backup.bak",
        "/site-backup.zip", "/site_backup.zip", "/www.zip", "/web.zip",
        "/html.zip", "/database.sql", "/db.sql", "/db_backup.sql",
        "/dump.sql", "/dump.sql.gz", "/old", "/old/", "/old_site",
        "/old_site/", "/site.bak", "/index.php.bak", "/index.html.bak",
        "/full_backup.zip", "/backup_2024.zip", "/backup_2025.zip",
        "/backup_2026.zip", "/.bak", "/tmp/backup.zip"
    ]

    static let config = [
        "/.env", "/.env.local", "/.env.backup", "/.env.production",
        "/.env.dev", "/.env.old", "/config.php", "/config.php.bak",
        "/config.json", "/config.yml", "/config.yaml", "/configuration.php",
        "/settings.php", "/settings.json", "/wp-config.php",
        "/wp-config.php.bak", "/web.config", "/app.config",
        "/.htaccess", "/.htpasswd", "/application.properties",
        "/config/database.yml", "/config/secrets.yml",
        "/docker-compose.yml", "/docker-compose.yaml", "/Dockerfile",
        "/composer.json", "/composer.lock", "/package.json",
        "/package-lock.json", "/.npmrc", "/appsettings.json",
        "/local.settings.json"
    ]

    static let vcs = [
        "/.git/", "/.git/config", "/.git/HEAD", "/.git/index",
        "/.gitignore", "/.gitattributes", "/.svn/", "/.svn/entries",
        "/.svn/wc.db", "/.hg/", "/.hg/hgrc", "/.bzr/",
        "/.github/", "/.github/workflows/", "/.gitlab-ci.yml",
        "/CVS/", "/CVS/Root"
    ]

    static let api = [
        "/api", "/api/", "/api/v1", "/api/v1/", "/api/v2", "/api/v2/",
        "/api/users", "/api/user", "/api/login", "/api/auth",
        "/api/docs", "/api-docs", "/swagger.json", "/swagger.yaml",
        "/swagger-ui.html", "/swagger-ui/", "/graphql", "/graphiql",
        "/.well-known/security.txt", "/.well-known/openid-configuration",
        "/status", "/health", "/healthz", "/metrics", "/actuator",
        "/actuator/health", "/actuator/env", "/debug", "/debug/vars"
    ]

    static let upload = [
        "/uploads", "/uploads/", "/upload", "/upload/", "/files",
        "/files/", "/media", "/media/", "/static", "/static/",
        "/assets", "/assets/", "/storage", "/storage/", "/tmp",
        "/tmp/", "/temp", "/temp/", "/cache", "/cache/",
        "/public/uploads", "/data", "/data/", "/attachments"
    ]

    static let log = [
        "/log", "/log/", "/logs", "/logs/", "/error.log",
        "/error_log", "/access.log", "/debug.log", "/application.log",
        "/server.log", "/npm-debug.log", "/laravel.log",
        "/storage/logs/laravel.log"
    ]

    static let misc = [
        "/robots.txt", "/sitemap.xml", "/sitemap_index.xml",
        "/crossdomain.xml", "/.DS_Store", "/thumbs.db", "/test",
        "/test.php", "/test.html", "/phpinfo.php", "/info.php",
        "/server-status", "/server-info", "/README.md", "/readme.txt",
        "/CHANGELOG.md", "/LICENSE", "/.well-known/", "/humans.txt",
        "/favicon.ico", "/index.php~", "/web.xml"
    ]
}

// MARK: - Sonuç / İstatistik Modelleri

struct ADResult: Identifiable, Hashable {
    let id = UUID()
    let path: String
    let category: ADCategory
    let statusCode: Int
    let contentType: String
    let contentLength: Int
    let preview: String
    let fullURL: String

    var isHit: Bool {
        (200..<300).contains(statusCode) ||
        (300..<400).contains(statusCode) ||
        statusCode == 401 || statusCode == 403
    }

    var statusLabel: String {
        statusCode == 0 ? "HATA" : String(statusCode)
    }

    var statusColor: Color {
        switch statusCode {
        case 200..<300: return .green
        case 300..<400: return .yellow
        case 401, 403:  return .orange
        case 404:       return .gray
        case 0:         return .red
        default:        return .blue
        }
    }
}

struct ADStats {
    var total = 0
    var checked = 0
    var hits = 0
    var errors = 0
    var startedAt: Date? = nil
}

// MARK: - Yönlendirme engelleyici delege (redirect takip edilmek istenmediğinde)

final class ADNoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                     willPerformHTTPRedirection response: HTTPURLResponse,
                     newRequest request: URLRequest,
                     completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

// MARK: - Tarama Motoru

@MainActor
final class ADEngine: ObservableObject {
    @Published var results: [ADResult] = []
    @Published var stats = ADStats()
    @Published var running = false
    @Published var progressText = "Hazır"

    private var task: Task<Void, Never>?

    func start(target: String, scheme: String, paths: [ADPath], concurrency: Int,
               timeout: Double, followRedirects: Bool, userAgent: String) {
        guard !running, !paths.isEmpty else { return }
        let base = ADEngine.normalize(target: target, scheme: scheme)
        guard !base.isEmpty else {
            progressText = "Geçersiz hedef"
            return
        }
        results = []
        stats = ADStats(total: paths.count, checked: 0, hits: 0, errors: 0, startedAt: Date())
        running = true
        progressText = "0/\(paths.count)"
        ScanHistory.shared.add(tool: "Açık Dosya", target: target)
        Haptics.light()

        task = Task { [weak self] in
            guard let self else { return }
            let chunkSize = max(1, min(concurrency, 40))
            var index = 0
            while index < paths.count {
                if Task.isCancelled { break }
                let end = min(index + chunkSize, paths.count)
                let chunk = Array(paths[index..<end])
                await withTaskGroup(of: ADResult?.self) { group in
                    for p in chunk {
                        group.addTask {
                            await ADEngine.check(base: base, path: p, timeout: timeout,
                                                  followRedirects: followRedirects, userAgent: userAgent)
                        }
                    }
                    for await r in group {
                        if let r { self.ingest(r) }
                    }
                }
                index = end
            }
            self.finish()
        }
    }

    func stop() {
        task?.cancel()
        progressText = "Durduruldu: \(stats.checked)/\(stats.total)"
        running = false
    }

    private func ingest(_ r: ADResult) {
        results.append(r)
        stats.checked += 1
        if r.isHit { stats.hits += 1 }
        if r.statusCode == 0 { stats.errors += 1 }
        progressText = "\(stats.checked)/\(stats.total) • \(stats.hits) sonuç"
    }

    private func finish() {
        guard running else { return }
        running = false
        if stats.hits > 0 { Haptics.success() }
        progressText = "Tamamlandı: \(stats.checked)/\(stats.total) • \(stats.hits) sonuç"
    }

    static func normalize(target: String, scheme: String) -> String {
        var t = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "" }
        if t.hasSuffix("/") { t.removeLast() }
        if t.lowercased().hasPrefix("http://") || t.lowercased().hasPrefix("https://") {
            return t
        }
        return "\(scheme)://\(t)"
    }

    static func check(base: String, path: ADPath, timeout: Double,
                       followRedirects: Bool, userAgent: String) async -> ADResult? {
        guard let url = URL(string: base + path.path) else { return nil }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = timeout
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("*/*", forHTTPHeaderField: "Accept")
        req.setValue("bytes=0-4095", forHTTPHeaderField: "Range")

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 2
        config.waitsForConnectivity = false

        let delegate: URLSessionTaskDelegate? = followRedirects ? nil : ADNoRedirectDelegate()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                return ADResult(path: path.path, category: path.category, statusCode: 0,
                                 contentType: "-", contentLength: data.count,
                                 preview: "", fullURL: url.absoluteString)
            }
            let ctype = http.value(forHTTPHeaderField: "Content-Type") ?? "-"
            let clenHeader = http.value(forHTTPHeaderField: "Content-Length")
            let clen = clenHeader.flatMap(Int.init) ?? data.count
            let preview = ADEngine.makePreview(data: data, contentType: ctype)
            return ADResult(path: path.path, category: path.category, statusCode: http.statusCode,
                             contentType: ctype, contentLength: clen, preview: preview,
                             fullURL: url.absoluteString)
        } catch {
            return ADResult(path: path.path, category: path.category, statusCode: 0,
                             contentType: "Hata: \(error.localizedDescription)", contentLength: 0,
                             preview: "", fullURL: url.absoluteString)
        }
    }

    static func makePreview(data: Data, contentType: String) -> String {
        guard !data.isEmpty else { return "[boş içerik]" }
        let lower = contentType.lowercased()
        if lower.contains("image") || lower.contains("zip") || lower.contains("octet-stream")
            || lower.contains("pdf") || lower.contains("gzip") {
            return "[ikili içerik - \(data.count) bayt]"
        }
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "[boş içerik]" }
        return String(trimmed.prefix(400))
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
