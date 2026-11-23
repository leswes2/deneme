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

// MARK: - Tarama Ayarları

struct ADConfig: Sendable {
    var scheme = "https"
    var concurrency = 12
    var timeout = 5.0
    var followRedirects = false
    var userAgent = "Mozilla/5.0 (compatible; DarkTools-Scanner)"
    var headersText = ""
    var acceptInvalidCerts = true
    var detectSoft404 = true
    var autoRetry429 = true

    /// "Ad: değer" satırlarını sözlüğe çevirir.
    func parsedHeaders() -> [String: String] {
        var out: [String: String] = [:]
        for line in headersText.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            guard let idx = line.firstIndex(of: ":") else { continue }
            let name = line[line.startIndex..<idx].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: idx)...].trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { out[name] = value }
        }
        return out
    }
}

// MARK: - Kelime Listesi

enum ADWordlist {

    static func build(categories: Set<ADCategory>, extra: [String],
                      extensions: [String] = []) -> [ADPath] {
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
        if !extensions.isEmpty {
            let originals = out
            for p in originals where !p.path.hasSuffix("/") {
                for e in extensions where !p.path.hasSuffix(e) {
                    out.append(ADPath(path: p.path + e, category: p.category))
                }
            }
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
    var location: String = ""
    var isSoft404: Bool = false

    var isHit: Bool {
        if isSoft404 { return false }
        return (200..<300).contains(statusCode) ||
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
    var soft404 = 0
    var startedAt: Date? = nil
}

/// Olmayan bir yola verilen "sahte" cevabın imzası (soft-404 tespiti).
struct ADBaseline: Sendable {
    let status: Int
    let length: Int
    let location: String

    func matches(_ r: ADResult) -> Bool {
        guard r.statusCode == status else { return false }
        if (300..<400).contains(status) {
            let name = r.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !name.isEmpty else { return false }
            return r.location.replacingOccurrences(of: name, with: "§") == location
        }
        return abs(r.contentLength - length) <= max(32, length / 20)
    }
}

// MARK: - Dışa Aktarma

enum ADExport {
    static func text(target: String, time: String, results: [ADResult]) -> String {
        var lines = ["Açık Dosya Tarayıcı Sonuçları", "Hedef: \(target)", "Zaman: \(time)", ""]
        for r in results {
            lines.append("[\(r.statusLabel)] \(r.fullURL)  (\(r.contentType), \(r.contentLength)B)")
        }
        return lines.joined(separator: "\n")
    }

    static func csv(results: [ADResult]) -> String {
        func esc(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var lines = ["status,path,url,category,content_type,length,location"]
        for r in results {
            lines.append([String(r.statusCode), esc(r.path), esc(r.fullURL), esc(r.category.rawValue),
                          esc(r.contentType), String(r.contentLength), esc(r.location)].joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    static func json(target: String, time: String, results: [ADResult]) -> String {
        let items: [[String: Any]] = results.map {
            ["status": $0.statusCode, "path": $0.path, "url": $0.fullURL,
             "category": $0.category.rawValue, "content_type": $0.contentType,
             "length": $0.contentLength, "location": $0.location]
        }
        let root: [String: Any] = ["target": target, "time": time, "results": items]
        guard let data = try? JSONSerialization.data(withJSONObject: root,
                                                     options: [.prettyPrinted, .sortedKeys]),
              let s = String(data: data, encoding: .utf8) else { return "{}" }
        return s
    }
}

// MARK: - Oturum delegesi (yönlendirme + sertifika)

final class ADSessionDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let followRedirects: Bool
    let acceptInvalidCerts: Bool

    init(followRedirects: Bool, acceptInvalidCerts: Bool) {
        self.followRedirects = followRedirects
        self.acceptInvalidCerts = acceptInvalidCerts
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(followRedirects ? request : nil)
    }

    func urlSession(_ session: URLSession,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if acceptInvalidCerts,
           challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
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
    private var runID = UUID()

    func start(target: String, paths: [ADPath], config: ADConfig) {
        guard !running, !paths.isEmpty else { return }
        let base = ADEngine.normalize(target: target, scheme: config.scheme)
        guard !base.isEmpty else {
            progressText = "Geçersiz hedef"
            return
        }
        let run = UUID()
        runID = run
        results = []
        stats = ADStats(total: paths.count, startedAt: Date())
        running = true
        progressText = "Ön kontrol..."
        ScanHistory.shared.add(tool: "Açık Dosya", target: target)
        Haptics.light()

        task = Task { [weak self] in
            guard let self else { return }
            let session = ADEngine.makeSession(config)
            defer { session.finishTasksAndInvalidate() }

            var baselines: [ADBaseline] = []
            if config.detectSoft404 {
                let probe = await ADEngine.makeBaselines(base: base, session: session, config: config)
                if Task.isCancelled { return }
                if let failure = probe.failure {
                    self.abort(run: run, message: failure)
                    return
                }
                baselines = probe.list
            }
            let found = baselines
            let limit = max(1, min(config.concurrency, 40))

            await withTaskGroup(of: ADResult?.self) { group in
                var next = 0
                while next < paths.count && next < limit {
                    let p = paths[next]
                    next += 1
                    group.addTask {
                        await ADEngine.check(base: base, path: p, session: session,
                                             config: config, baselines: found)
                    }
                }
                for await r in group {
                    if let r { self.ingest(r, run: run) }
                    if Task.isCancelled {
                        group.cancelAll()
                        continue
                    }
                    if next < paths.count {
                        let p = paths[next]
                        next += 1
                        group.addTask {
                            await ADEngine.check(base: base, path: p, session: session,
                                                 config: config, baselines: found)
                        }
                    }
                }
            }
            self.finish(run: run)
        }
    }

    func stop() {
        guard running else { return }
        runID = UUID()
        task?.cancel()
        running = false
        progressText = "Durduruldu: \(stats.checked)/\(stats.total)"
    }

    private func abort(run: UUID, message: String) {
        guard run == runID else { return }
        running = false
        progressText = message
    }

    private func ingest(_ r: ADResult, run: UUID) {
        guard run == runID else { return }
        results.append(r)
        stats.checked += 1
        if r.isHit { stats.hits += 1 }
        if r.isSoft404 { stats.soft404 += 1 }
        if r.statusCode == 0 { stats.errors += 1 }
        progressText = "\(stats.checked)/\(stats.total) • \(stats.hits) sonuç"
    }

    private func finish(run: UUID) {
        guard run == runID, running else { return }
        running = false
        if stats.hits > 0 { Haptics.success() }
        var text = "Tamamlandı: \(stats.checked)/\(stats.total) • \(stats.hits) sonuç"
        if stats.soft404 > 0 { text += " • \(stats.soft404) sahte elendi" }
        progressText = text
    }

    // MARK: Yardımcılar

    static func normalize(target: String, scheme: String) -> String {
        var t = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "" }
        while t.hasSuffix("/") { t.removeLast() }
        if t.lowercased().hasPrefix("http://") || t.lowercased().hasPrefix("https://") {
            return t
        }
        return "\(scheme)://\(t)"
    }

    nonisolated static func makeSession(_ c: ADConfig) -> URLSession {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = c.timeout
        cfg.timeoutIntervalForResource = c.timeout + 2
        cfg.waitsForConnectivity = false
        cfg.httpShouldSetCookies = false
        cfg.httpMaximumConnectionsPerHost = max(c.concurrency, 4)
        let delegate = ADSessionDelegate(followRedirects: c.followRedirects,
                                         acceptInvalidCerts: c.acceptInvalidCerts)
        return URLSession(configuration: cfg, delegate: delegate, delegateQueue: nil)
    }

    /// Rastgele (olmayan) iki yol dener; hâlâ 404 dışı cevap geliyorsa imzasını saklar.
    nonisolated static func makeBaselines(base: String, session: URLSession,
                                          config: ADConfig) async -> (list: [ADBaseline], failure: String?) {
        var list: [ADBaseline] = []
        var failures = 0
        var lastError = ""
        for variant in [false, true] {
            let token = "ad" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)).lowercased()
            let p = ADPath(path: "/" + token + (variant ? "/" : ""), category: .misc)
            guard let r = await check(base: base, path: p, session: session,
                                      config: config, baselines: []) else { continue }
            if r.statusCode == 0 {
                failures += 1
                lastError = r.contentType
                continue
            }
            if r.statusCode != 404 && r.statusCode != 410 {
                list.append(ADBaseline(status: r.statusCode, length: r.contentLength,
                                       location: r.location.replacingOccurrences(of: token, with: "§")))
            }
        }
        if failures >= 2 { return ([], "Hedefe ulaşılamadı • " + lastError) }
        return (list, nil)
    }

    /// nil dönerse istek iptal edilmiştir (listeye eklenmez).
    nonisolated static func check(base: String, path: ADPath, session: URLSession,
                                  config: ADConfig, baselines: [ADBaseline]) async -> ADResult? {
        let rawURL = base + path.path
        let encoded = path.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path.path
        guard let url = URL(string: rawURL) ?? URL(string: base + encoded) else {
            return ADResult(path: path.path, category: path.category, statusCode: 0,
                            contentType: "Hata: geçersiz URL", contentLength: 0,
                            preview: "", fullURL: rawURL)
        }

        var attempt = 0
        while true {
            if Task.isCancelled { return nil }

            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = config.timeout
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.setValue(config.userAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("*/*", forHTTPHeaderField: "Accept")
            req.setValue("bytes=0-4095", forHTTPHeaderField: "Range")
            for (k, v) in config.parsedHeaders() { req.setValue(v, forHTTPHeaderField: k) }

            do {
                let (bytes, response) = try await session.bytes(for: req)
                guard let http = response as? HTTPURLResponse else {
                    return ADResult(path: path.path, category: path.category, statusCode: 0,
                                    contentType: "Hata: geçersiz cevap", contentLength: 0,
                                    preview: "", fullURL: url.absoluteString)
                }

                // Sadece ilk 4096 bayt okunur; dosya tamamen indirilmez.
                var data = Data()
                do {
                    for try await b in bytes {
                        data.append(b)
                        if data.count >= 4096 { break }
                    }
                } catch {
                    if Task.isCancelled { return nil }
                }

                if http.statusCode == 429 && config.autoRetry429 && attempt < 2 {
                    attempt += 1
                    let wait = max(0, min(Double(http.value(forHTTPHeaderField: "Retry-After") ?? "") ?? 2, 10))
                    try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                    continue
                }

                let ctype = http.value(forHTTPHeaderField: "Content-Type") ?? "-"
                var total = data.count
                if http.statusCode == 206,
                   let cr = http.value(forHTTPHeaderField: "Content-Range"),
                   let last = cr.split(separator: "/").last,
                   let n = Int(last.trimmingCharacters(in: .whitespaces)) {
                    total = n
                } else if let cl = http.value(forHTTPHeaderField: "Content-Length"), let n = Int(cl) {
                    total = n
                }

                var res = ADResult(path: path.path, category: path.category,
                                   statusCode: http.statusCode, contentType: ctype,
                                   contentLength: total,
                                   preview: makePreview(data: data, contentType: ctype),
                                   fullURL: url.absoluteString)
                res.location = http.value(forHTTPHeaderField: "Location") ?? ""
                res.isSoft404 = baselines.contains { $0.matches(res) }
                return res
            } catch {
                if Task.isCancelled || (error as? URLError)?.code == .cancelled { return nil }
                return ADResult(path: path.path, category: path.category, statusCode: 0,
                                contentType: "Hata: \(error.localizedDescription)", contentLength: 0,
                                preview: "", fullURL: url.absoluteString)
            }
        }
    }

    nonisolated static func makePreview(data: Data, contentType: String) -> String {
        guard !data.isEmpty else { return "[boş içerik]" }
        let lower = contentType.lowercased()
        if lower.contains("image") || lower.contains("zip") || lower.contains("octet-stream")
            || lower.contains("pdf") || lower.contains("gzip") || data.contains(0) {
            return "[ikili içerik - \(data.count) bayt]"
        }
        // Kesilmiş UTF-8 bozulursa geçersiz baytlar � olarak gösterilir, çökmez.
        let text = String(decoding: data, as: UTF8.self)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "[boş içerik]" }
        return String(trimmed.prefix(400))
    }
}
