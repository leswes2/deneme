// Sources/AcikDosyaCekirdek.swift
// Açık Dosya Tarayıcı — çekirdek: kategoriler, kelime listesi, sonuç/istatistik modelleri
// ve ADEngine (URLSession tabanlı eş zamanlı tarama motoru). Arayüz için AcikDosyaView.swift.
//
// v2 düzeltmeleri:
//  - Sahte (soft-404) tespiti: 8 farklı biçimde rastgele yol denenir (/x, /x/, /x.php, /x.yml ...),
//    karşılaştırma durum + içerik tipi + <title> + gövde + boyut ile yapılır.
//  - İçerik doğrulama (ADValidator): .git/HEAD "ref:" ile başlamalı, .yml/.env/.sql HTML dönmemeli vb.
//    HTML dönen "dosya" yolları elenir, imzası tutanlar "verified" işaretlenir.
//  - Boyut: 4096 B artık okuma sınırı olduğu için gerçek boyut sanılmaz (lengthKnown).
//
// v3 güçlendirmeleri:
//  - Kelime listesi genişletildi (WordPress, Laravel, Django, Spring Boot, Node.js yolları).
//  - normalize(): host'suz hedef artık tarama başlamadan reddediliyor (önceden her yol tek tek hata veriyordu).
//  - ADWordlist.cleanExtra(): özel yol kutusuna tam URL yapıştırılırsa sadece yol kısmı alınıyor.
//  - retryDelay(): Retry-After başlığı tarih formatında gelirse artık doğru hesaplanıyor.
//  - Tam içerik görüntüleme: fetchFull() + loadFullContent() — 4096 bayt sınırı olmadan,
//    2 MB'a kadar dosyanın tamamını çeker (ayrı istek, taramayı etkilemez).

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
    var validateContent = true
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
            guard let p = cleanExtra(raw) else { continue }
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

    /// Kullanıcı özel yol kutusuna yanlışlıkla tam bir URL yapıştırırsa
    /// (ör. "https://site.com/admin") sadece "/admin" kısmını ayıklar.
    static func cleanExtra(_ raw: String) -> String? {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if t.lowercased().hasPrefix("http://") || t.lowercased().hasPrefix("https://"),
           let comps = URLComponents(string: t) {
            var p = comps.percentEncodedPath
            if p.isEmpty { p = "/" }
            if let q = comps.percentEncodedQuery, !q.isEmpty { p += "?\(q)" }
            t = p
        }
        return t.hasPrefix("/") ? t : "/" + t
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
        "/user/login", "/account/login", "/auth", "/auth/login",
        // Django
        "/admin/login/",
        // Diğer CMS'ler
        "/typo3/", "/umbraco/", "/administrator/index.php"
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
        "/.env.dev", "/.env.old", "/.env.example", "/.env.testing",
        "/config.php", "/config.php.bak",
        "/config.json", "/config.yml", "/config.yaml", "/configuration.php",
        "/settings.php", "/settings.json", "/wp-config.php",
        "/wp-config.php.bak", "/wp-config.php.old", "/wp-config.php.save",
        "/wp-config.php~", "/web.config", "/app.config",
        "/.htaccess", "/.htpasswd", "/application.properties",
        "/config/database.yml", "/config/secrets.yml",
        "/docker-compose.yml", "/docker-compose.yaml", "/docker-compose.override.yml",
        "/Dockerfile", "/.dockerignore",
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
        "/graphql/schema.json", "/.well-known/graphql",
        "/.well-known/security.txt", "/.well-known/openid-configuration",
        "/status", "/health", "/healthz", "/metrics", "/actuator",
        "/actuator/health", "/actuator/env", "/actuator/beans",
        "/actuator/mappings", "/actuator/configprops", "/actuator/heapdump",
        "/actuator/loggers", "/actuator/threaddump",
        "/debug", "/debug/vars",
        // WordPress REST
        "/wp-json/", "/wp-json/wp/v2/users", "/xmlrpc.php"
    ]

    static let upload = [
        "/uploads", "/uploads/", "/upload", "/upload/", "/files",
        "/files/", "/media", "/media/", "/static", "/static/",
        "/assets", "/assets/", "/storage", "/storage/", "/tmp",
        "/tmp/", "/temp", "/temp/", "/cache", "/cache/",
        "/public/uploads", "/data", "/data/", "/attachments",
        // Laravel
        "/storage/logs/", "/storage/framework/", "/bootstrap/cache/",
        // WordPress
        "/wp-content/", "/wp-content/uploads/", "/wp-includes/",
        // Django
        "/static/admin/"
    ]

    static let log = [
        "/log", "/log/", "/logs", "/logs/", "/error.log",
        "/error_log", "/access.log", "/debug.log", "/application.log",
        "/server.log", "/npm-debug.log", "/laravel.log",
        "/storage/logs/laravel.log", "/wp-content/debug.log"
    ]

    static let misc = [
        "/robots.txt", "/sitemap.xml", "/sitemap_index.xml",
        "/crossdomain.xml", "/.DS_Store", "/thumbs.db", "/test",
        "/test.php", "/test.html", "/phpinfo.php", "/info.php",
        "/server-status", "/server-info", "/README.md", "/readme.txt",
        "/CHANGELOG.md", "/LICENSE", "/.well-known/", "/humans.txt",
        "/favicon.ico", "/index.php~", "/web.xml",
        // Laravel
        "/artisan", "/vendor/", "/vendor/composer/installed.json",
        // Node.js
        "/node_modules/", "/yarn.lock", "/pnpm-lock.yaml", "/.yarnrc",
        // Django
        "/__debug__/",
        // Docker/K8s
        "/k8s/", "/kubernetes/", "/helm/"
    ]
}

// MARK: - Sonuç / İstatistik Modelleri

struct ADResult: Identifiable, Hashable {
    let id = UUID()
    let path: String
    let category: ADCategory
    let statusCode: Int
    let contentType: String
    /// Gerçek boyut yalnızca lengthKnown == true ise güvenilirdir.
    /// false ise dosya en az bu kadardır (okuma sınırı 4096 bayt).
    let contentLength: Int
    let preview: String
    let fullURL: String
    var location: String = ""
    /// Sahte cevap: baseline ile eşleşti ya da içerik doğrulaması reddetti.
    var isSoft404: Bool = false
    var title: String = ""
    var bodyHash: Int = 0
    var lengthKnown: Bool = true
    /// İçerik, yola özgü bir imzayı gerçekten taşıyor (ör. .git/HEAD "ref:" ile başlıyor).
    var verified: Bool = false

    var isHit: Bool {
        if isSoft404 { return false }
        return (200..<300).contains(statusCode) ||
               (300..<400).contains(statusCode) ||
               statusCode == 401 || statusCode == 403
    }

    var statusLabel: String {
        statusCode == 0 ? "HATA" : String(statusCode)
    }

    /// Arayüzde boyutu göstermek için: bilinmiyorsa "4096+ B".
    var sizeLabel: String {
        lengthKnown ? "\(contentLength) B" : "\(contentLength)+ B"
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
    let ctype: String
    let title: String
    let length: Int
    let lengthKnown: Bool
    let bodyHash: Int
    let location: String

    static func mainType(_ s: String) -> String {
        guard let first = s.split(separator: ";").first else { return "" }
        return first.trimmingCharacters(in: .whitespaces).lowercased()
    }

    func matches(_ r: ADResult) -> Bool {
        guard r.statusCode == status else { return false }

        // Yönlendirme: hedef adresin yol kısmı dışında aynı olması yeterli.
        if (300..<400).contains(status) {
            let name = r.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !name.isEmpty else { return false }
            return r.location.replacingOccurrences(of: name, with: "§") == location
        }

        // İçerik tipi farklıysa (HTML sahte sayfa vs gerçek text/plain dosya) eşleşmez.
        guard ADBaseline.mainType(r.contentType) == ctype else { return false }

        // İkisinde de <title> varsa karar title'dır (aynı SPA kabuğu = aynı title).
        if !title.isEmpty && !r.title.isEmpty { return title == r.title }

        // Gövde birebir aynıysa sahtedir.
        if bodyHash != 0 && bodyHash == r.bodyHash { return true }

        // Boyut ancak ikisi de gerçek boyutsa karşılaştırılır.
        if lengthKnown && r.lengthKnown {
            return abs(r.contentLength - length) <= max(32, length / 20)
        }
        return false
    }
}

// MARK: - İçerik doğrulama

enum ADVerdict { case reject, unknown, confirmed }

/// 2xx cevabın, istenen yola uygun gerçek bir içerik olup olmadığını kontrol eder.
enum ADValidator {

    private static let nonHTMLExt: Set<String> = [
        "yml", "yaml", "json", "env", "sql", "zip", "tar", "gz", "tgz", "bak", "old",
        "log", "txt", "xml", "properties", "lock", "conf", "config", "ini", "ico", "md", "db"
    ]
    private static let nonHTMLNames: Set<String> = [
        "dockerfile", "license", "thumbs.db", ".htaccess", ".htpasswd",
        ".gitignore", ".gitattributes", ".npmrc", ".ds_store"
    ]

    static func verdict(path: String, status: Int, contentType: String, data: Data) -> ADVerdict {
        guard (200..<300).contains(status) else { return .unknown }

        let lowerPath = path.lowercased()
        let name = lowerPath.split(separator: "/").last.map(String.init) ?? ""
        let ctype = contentType.lowercased()
        let text = String(decoding: data, as: UTF8.self).lowercased()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let head = String(text.prefix(1024))
        let looksHTML = ctype.contains("text/html") || ctype.contains("xhtml")
            || trimmed.hasPrefix("<!doctype html") || trimmed.hasPrefix("<html")
            || head.contains("<head") || head.contains("<body")

        // 1) Yola özgü kesin imzalar
        switch lowerPath {
        case "/.git/head":
            let hex = trimmed.count == 40 && trimmed.allSatisfy { $0.isHexDigit }
            return (trimmed.hasPrefix("ref:") || hex) ? .confirmed : .reject
        case "/.git/config":
            return text.contains("[core]") ? .confirmed : .reject
        case "/.git/index":
            return data.starts(with: [0x44, 0x49, 0x52, 0x43]) ? .confirmed : .reject
        case "/.svn/wc.db":
            return data.starts(with: Array("SQLite format 3".utf8)) ? .confirmed : .reject
        case "/.hg/hgrc":
            return (text.contains("[paths]") || text.contains("[ui]")) ? .confirmed : .reject
        case "/.ds_store":
            return String(decoding: data.prefix(16), as: UTF8.self).contains("Bud1") ? .confirmed : .reject
        case "/robots.txt":
            if looksHTML { return .reject }
            let ok = text.contains("user-agent") || text.contains("disallow") || text.contains("sitemap")
            return ok ? .confirmed : .unknown
        case "/sitemap.xml", "/sitemap_index.xml":
            if text.contains("<urlset") || text.contains("<sitemapindex") { return .confirmed }
            return looksHTML ? .reject : .unknown
        case "/.well-known/security.txt":
            if text.contains("contact:") { return .confirmed }
            return looksHTML ? .reject : .unknown
        case "/crossdomain.xml":
            if text.contains("<cross-domain-policy") { return .confirmed }
            return looksHTML ? .reject : .unknown
        case "/swagger.json", "/swagger.yaml":
            return (text.contains("swagger") || text.contains("openapi")) ? .confirmed : .reject
        case "/phpinfo.php", "/info.php":
            return (text.contains("phpinfo()") || text.contains("php version")) ? .confirmed : .reject
        case "/server-status":
            return text.contains("apache server status") ? .confirmed : .reject
        case "/server-info":
            return text.contains("apache server information") ? .confirmed : .reject
        case "/actuator/health":
            return text.contains("\"status\"") ? .confirmed : .reject
        case "/actuator/env":
            return (text.contains("propertysources") || text.contains("activeprofiles")) ? .confirmed : .reject
        case "/debug/vars":
            return (text.contains("cmdline") || text.contains("memstats")) ? .confirmed : .reject
        case "/wp-config.php", "/wp-config.php.bak":
            if text.contains("db_name") || text.contains("db_password") { return .confirmed }
        default:
            break
        }

        // 2) .env ailesi: KEY=VALUE satırı aranır
        if lowerPath.hasPrefix("/.env") {
            if looksHTML { return .reject }
            for line in text.split(separator: "\n") {
                let l = line.trimmingCharacters(in: .whitespaces)
                if let eq = l.firstIndex(of: "="), eq != l.startIndex,
                   l[l.startIndex..<eq].allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) {
                    return .confirmed
                }
            }
            return .unknown
        }

        // 3) Genel kural: dosya gibi görünen yol HTML döndürüyorsa sahtedir
        let isDir = lowerPath.hasSuffix("/")
        let ext = name.contains(".") ? String(name.split(separator: ".").last ?? "") : ""
        let expectsNonHTML = !isDir && (
            nonHTMLExt.contains(ext) || nonHTMLNames.contains(name)
            || lowerPath.hasPrefix("/.git/") || lowerPath.hasPrefix("/.svn/")
            || lowerPath.hasPrefix("/.hg/") || lowerPath.hasPrefix("/cvs/")
        )
        if expectsNonHTML && looksHTML { return .reject }

        // 4) Uzantıya özgü imzalar
        switch ext {
        case "zip":
            if data.starts(with: [0x50, 0x4B]) { return .confirmed }
        case "gz", "tgz":
            if data.starts(with: [0x1F, 0x8B]) { return .confirmed }
        case "sql":
            if text.contains("create table") || text.contains("insert into")
                || text.contains("mysql dump") || text.contains("phpmyadmin") { return .confirmed }
        case "json":
            if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") { return .confirmed }
        default:
            break
        }
        return .unknown
    }
}

// MARK: - Dışa Aktarma

enum ADExport {
    static func text(target: String, time: String, results: [ADResult]) -> String {
        var lines = ["Açık Dosya Tarayıcı Sonuçları", "Hedef: \(target)", "Zaman: \(time)", ""]
        for r in results {
            let mark = r.verified ? " ✓" : ""
            lines.append("[\(r.statusLabel)] \(r.fullURL)  (\(r.contentType), \(r.sizeLabel))\(mark)")
        }
        return lines.joined(separator: "\n")
    }

    static func csv(results: [ADResult]) -> String {
        func esc(_ s: String) -> String {
            "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var lines = ["status,path,url,category,content_type,length,length_known,verified,location"]
        for r in results {
            lines.append([String(r.statusCode), esc(r.path), esc(r.fullURL), esc(r.category.rawValue),
                          esc(r.contentType), String(r.contentLength), String(r.lengthKnown),
                          String(r.verified), esc(r.location)].joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    static func json(target: String, time: String, results: [ADResult]) -> String {
        let items: [[String: Any]] = results.map {
            ["status": $0.statusCode, "path": $0.path, "url": $0.fullURL,
             "category": $0.category.rawValue, "content_type": $0.contentType,
             "length": $0.contentLength, "length_known": $0.lengthKnown,
             "verified": $0.verified, "location": $0.location]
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

    // Tam içerik görüntüleme (v3)
    @Published var contentLoading = false
    @Published var contentText = ""
    @Published var contentTruncated = false
    @Published var contentError = ""

    private var task: Task<Void, Never>?
    private var runID = UUID()

    func start(target: String, paths: [ADPath], config: ADConfig) {
        guard !running, !paths.isEmpty else { return }
        let base = ADEngine.normalize(target: target, scheme: config.scheme)
        guard !base.isEmpty else {
            progressText = "Geçersiz hedef (host bulunamadı)"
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

    // MARK: Tam içerik görüntüleme (v3)

    func resetContent() {
        contentLoading = false
        contentText = ""
        contentTruncated = false
        contentError = ""
    }

    func loadFullContent(for result: ADResult, config: ADConfig) {
        guard !contentLoading else { return }
        contentLoading = true
        contentText = ""
        contentTruncated = false
        contentError = ""
        Task { [weak self] in
            guard let self else { return }
            let (text, truncated, error) = await ADEngine.fetchFull(url: result.fullURL, config: config)
            self.contentLoading = false
            if !error.isEmpty {
                self.contentError = error
            } else {
                self.contentText = text
                self.contentTruncated = truncated
            }
        }
    }

    /// Tarama sırasında kullanılan 4096 baytlık okuma sınırı olmadan, dosyanın
    /// tamamını (2 MB'a kadar) ayrı bir istekle çeker. Taramayı etkilemez.
    nonisolated static func fetchFull(url: String, config: ADConfig) async -> (text: String, truncated: Bool, error: String) {
        guard let u = URL(string: url) else { return ("", false, "Geçersiz URL") }
        let session = ADEngine.makeSession(config)
        defer { session.finishTasksAndInvalidate() }

        var req = URLRequest(url: u)
        req.httpMethod = "GET"
        req.timeoutInterval = max(config.timeout, 10)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue(config.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("*/*", forHTTPHeaderField: "Accept")
        for (k, v) in config.parsedHeaders() { req.setValue(v, forHTTPHeaderField: k) }

        let cap = 2 * 1024 * 1024 // 2 MB güvenlik sınırı

        do {
            let (bytes, response) = try await session.bytes(for: req)
            guard let http = response as? HTTPURLResponse else {
                return ("", false, "Geçersiz cevap")
            }
            var data = Data()
            var truncated = false
            do {
                for try await b in bytes {
                    data.append(b)
                    if data.count >= cap { truncated = true; break }
                }
            } catch {
                if Task.isCancelled { return ("", false, "İptal edildi") }
                // Bağlantı yarıda kesildiyse elde edilen kısmı yine de göster.
            }
            if data.isEmpty {
                return ("[boş içerik] (HTTP \(http.statusCode))", false, "")
            }
            let ctype = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
            if ctype.contains("image") || ctype.contains("zip") || ctype.contains("octet-stream")
                || ctype.contains("pdf") || ctype.contains("gzip") || data.contains(0) {
                return ("[ikili içerik - \(data.count) bayt, metin olarak gösterilemiyor]", truncated, "")
            }
            let text = String(decoding: data, as: UTF8.self)
            return (text, truncated, "")
        } catch {
            if Task.isCancelled { return ("", false, "İptal edildi") }
            return ("", false, "Hata: \(error.localizedDescription)")
        }
    }

    // MARK: Yardımcılar

    /// Hedefi normalize eder; host bulunamazsa boş döner (tarama başlamadan reddedilir).
    static func normalize(target: String, scheme: String) -> String {
        var t = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "" }
        while t.hasSuffix("/") { t.removeLast() }
        let full: String
        if t.lowercased().hasPrefix("http://") || t.lowercased().hasPrefix("https://") {
            full = t
        } else {
            full = "\(scheme)://\(t)"
        }
        guard let comps = URLComponents(string: full), let host = comps.host, !host.isEmpty else {
            return ""
        }
        return full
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

    /// Retry-After başlığını yorumlar: saniye sayısı olabilir ya da HTTP tarih formatında
    /// gelebilir (ör. "Fri, 07 Nov 2026 00:00:00 GMT"). İkisi de çözülemezse 2 sn varsayılır.
    nonisolated static func retryDelay(from header: String?) -> Double {
        guard let h = header?.trimmingCharacters(in: .whitespaces), !h.isEmpty else { return 2 }
        if let seconds = Double(h) { return max(0, min(seconds, 15)) }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = TimeZone(identifier: "GMT")
        fmt.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let date = fmt.date(from: h) {
            return max(0, min(date.timeIntervalSinceNow, 15))
        }
        return 2
    }

    /// Olmayan yolları FARKLI biçimlerde dener (düz, / ile biten, .php/.txt/.yml/.zip uzantılı,
    /// iç içe, noktalı). 404/410 dışındaki her cevabın imzasını saklar.
    nonisolated static func makeBaselines(base: String, session: URLSession,
                                          config: ADConfig) async -> (list: [ADBaseline], failure: String?) {
        let token = "ad" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)).lowercased()
        let shapes = [
            "/\(token)", "/\(token)/", "/\(token).php", "/\(token).txt",
            "/\(token).yml", "/\(token).zip", "/\(token)/\(token)x", "/.\(token)"
        ]

        let probes = await withTaskGroup(of: ADResult?.self) { group -> [ADResult] in
            for s in shapes {
                group.addTask {
                    await ADEngine.check(base: base, path: ADPath(path: s, category: .misc),
                                         session: session, config: config, baselines: [])
                }
            }
            var out: [ADResult] = []
            for await r in group { if let r { out.append(r) } }
            return out
        }

        var list: [ADBaseline] = []
        var failures = 0
        var lastError = ""
        for r in probes {
            if r.statusCode == 0 {
                failures += 1
                lastError = r.contentType
                continue
            }
            if r.statusCode != 404 && r.statusCode != 410 {
                list.append(ADBaseline(status: r.statusCode,
                                       ctype: ADBaseline.mainType(r.contentType),
                                       title: r.title,
                                       length: r.contentLength,
                                       lengthKnown: r.lengthKnown,
                                       bodyHash: r.bodyHash,
                                       location: r.location.replacingOccurrences(of: token, with: "§")))
            }
        }
        if !probes.isEmpty && failures == probes.count {
            return ([], "Hedefe ulaşılamadı • " + lastError)
        }
        return (list, nil)
    }

    /// nil dönerse istek iptal edilmiştir (listeye eklenmez).
    nonisolated static func check(base: String, path: ADPath, session: URLSession,
                                  config: ADConfig, baselines: [ADBaseline]) async -> ADResult? {
        let rawURL = base + path.path
        let pctEncoded = path.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path.path
        guard let url = URL(string: rawURL) ?? URL(string: base + pctEncoded) else {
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
                    let wait = ADEngine.retryDelay(from: http.value(forHTTPHeaderField: "Retry-After"))
                    try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                    continue
                }

                let ctype = http.value(forHTTPHeaderField: "Content-Type") ?? "-"

                // Boyut: 4096 bayt OKUMA SINIRIDIR, gerçek boyut değil.
                // Gerçek boyut sadece Content-Range / Content-Length'ten ya da
                // gövde sınırdan kısa bittiyse bilinir.
                var total = data.count
                var known = data.count < 4096
                let enc = (http.value(forHTTPHeaderField: "Content-Encoding") ?? "").lowercased()
                let compressed = !enc.isEmpty && enc != "identity"   // sıkıştırılmışsa başlık boyutu yanıltır
                if !compressed {
                    if http.statusCode == 206,
                       let cr = http.value(forHTTPHeaderField: "Content-Range"),
                       let last = cr.split(separator: "/").last,
                       let n = Int(last.trimmingCharacters(in: .whitespaces)) {
                        total = n
                        known = true
                    } else if let cl = http.value(forHTTPHeaderField: "Content-Length"), let n = Int(cl) {
                        total = n
                        known = true
                    }
                }

                var res = ADResult(path: path.path, category: path.category,
                                   statusCode: http.statusCode, contentType: ctype,
                                   contentLength: total,
                                   preview: makePreview(data: data, contentType: ctype),
                                   fullURL: url.absoluteString)
                res.location = http.value(forHTTPHeaderField: "Location") ?? ""
                res.lengthKnown = known
                res.bodyHash = data.isEmpty ? 0 : data.hashValue
                if !data.isEmpty && !data.contains(0) {
                    res.title = extractTitle(String(decoding: data, as: UTF8.self))
                }

                // 1) Rastgele yol cevabıyla aynıysa sahte
                res.isSoft404 = baselines.contains { $0.matches(res) }

                // 2) İçerik, yolun türüne uyuyor mu?
                if !res.isSoft404 && config.validateContent {
                    switch ADValidator.verdict(path: path.path, status: http.statusCode,
                                               contentType: ctype, data: data) {
                    case .reject:    res.isSoft404 = true
                    case .confirmed: res.verified = true
                    case .unknown:   break
                    }
                }
                return res
            } catch {
                if Task.isCancelled || (error as? URLError)?.code == .cancelled { return nil }
                return ADResult(path: path.path, category: path.category, statusCode: 0,
                                contentType: "Hata: \(error.localizedDescription)", contentLength: 0,
                                preview: "", fullURL: url.absoluteString)
            }
        }
    }

    nonisolated static func extractTitle(_ text: String) -> String {
        let lower = text.lowercased()
        guard let open = lower.range(of: "<title"),
              let gt = lower.range(of: ">", range: open.upperBound..<lower.endIndex),
              let close = lower.range(of: "</title>", range: gt.upperBound..<lower.endIndex) else { return "" }
        let t = lower[gt.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
        return String(t.prefix(120))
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
