// Sources/AcikDosyaCekirdek.swift
// Açık Dosya Tarayıcı — çekirdek: kategoriler, kelime listesi, sonuç/istatistik modelleri
// ve ADEngine (URLSession tabanlı eş zamanlı tarama motoru). Arayüz için AcikDosyaView.swift.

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

// MARK: - Yönlendirme engelleyici delege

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
