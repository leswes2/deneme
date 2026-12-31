// Sources/SiteManager.swift
import Foundation
import CryptoKit
import Citadel
import NIOCore
import NIOSSH

struct SiteVisitor: Identifiable, Codable, Sendable {
    var id: UUID = UUID()
    var date: Date = Date()
    var ip: String
    var country: String = ""
    var countryCode: String = ""
    var isProxy: Bool = false
    var proxyType: String = ""
    var agent: String
    var language: String
    var referer: String
    var headers: String
    var headerNames: String
    var method: String
    var path: String
    var query: String
    var deviceInfo: String = ""
    var isBot: Bool = false
    var botName: String = ""
    var requestCount: Int = 1
    var lastSeen: Date = Date()
}

private struct SiteTunnelEnded: Error {}

@MainActor
final class SiteManager: ObservableObject {
    static let shared = SiteManager()

    @Published private(set) var running = false
    @Published private(set) var link = ""
    @Published private(set) var status = "Kapalı"
    @Published private(set) var visitors: [SiteVisitor] = []

    private let keepAlive = SiteKeepAlive()
    private var task: Task<Void, Never>?
    private var client: SSHClient?
    private var session = UUID()
    private var output = ""
    private var lastReason = ""
    private var failures = 0
    private let storeKey = "site_visitors_v1"
    private var countryCache: [String: (code: String, proxy: Bool, proxyType: String)] = [:]
    private var blockedIDs: Set<UUID> = []
    private var requestCounts: [UUID: Int] = [:]
    private var lastRequestTime: [UUID: Date] = [:]

    init() {
        load()
    }

    func start() {
        guard !running else { return }
        running = true
        status = "Bağlanıyor…"
        lastReason = ""
        failures = 0
        keepAlive.start()
        let id = UUID()
        session = id
        task = Task { await run(id) }
    }

    func stop() {
        session = UUID()
        task?.cancel()
        task = nil
        let old = client
        client = nil
        Task { try? await old?.close() }
        keepAlive.stop()
        running = false
        link = ""
        output = ""
        status = "Kapalı"
    }

    private func run(_ id: UUID) async {
        while session == id {
            var reason = "Bağlantı koptu"
            do {
                try await connect(id)
            } catch is SiteTunnelEnded {
            } catch {
                reason = "Hata: \(error)"
            }
            guard session == id else { return }

            let lastLine = output
                .split(whereSeparator: \.isNewline)
                .last(where: { $0.contains(where: \.isLetter) })
            if link.isEmpty, let lastLine {
                reason += " (\(lastLine.suffix(150)))"
            }
            lastReason = reason

            let old = client
            client = nil
            try? await old?.close()
            guard session == id else { return }

            link = ""
            output = ""
            failures += 1
            let wait = min(failures * 5, 30)
            status = "\(reason). \(wait) sn sonra yeniden bağlanacak."
            try? await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000_000)
        }
    }

    private func connect(_ id: UUID) async throws {
        let key = Curve25519.Signing.PrivateKey()
        let ssh = try await SSHClient.connect(
            host: "localhost.run",
            port: 22,
            authenticationMethod: .ed25519(username: "dark", privateKey: key),
            hostKeyValidator: .acceptAnything(),
            reconnect: .never
        )
        guard session == id else {
            try? await ssh.close()
            return
        }
        client = ssh

        // Resmi API: createRemotePortForward
        let forward = try await ssh.createRemotePortForward(
            host: "0.0.0.0",
            port: 0
        ) { forwardedChannel, forwardedInfo in
            // Her gelen bağlantı için HTTP handler ekle
            forwardedChannel.pipeline.addHandler(SiteHTTPHandler(
                onVisit: { visitor in
                    Task { @MainActor in
                        SiteManager.shared.add(visitor, session: id)
                    }
                },
                onIP: { vid, ip in
                    Task { @MainActor in
                        SiteManager.shared.updateIP(id: vid, ip: ip, session: id)
                    }
                },
                onInfo: { vid, info in
                    Task { @MainActor in
                        SiteManager.shared.updateInfo(id: vid, info: info, session: id)
                    }
                },
                lookupGeo: { ip in
                    await SiteManager.shared.lookupGeo(ip: ip)
                },
                isBlocked: { vid in
                    await SiteManager.shared.isBlocked(id: vid, session: id)
                },
                isRateLimited: { vid in
                    await SiteManager.shared.isRateLimited(id: vid)
                }
            ))
            return forwardedChannel.eventLoop.makeSucceededVoidFuture()
        }

        // Link'i SSH çıktısından oku
        // createRemotePortForward sonrası oturum açık kalır; PTY ile çıktıyı dinle
        let terminal = SSHChannelRequestEvent.PseudoTerminalRequest(
            wantReply: true,
            term: "xterm",
            terminalCharacterWidth: 200,
            terminalRowHeight: 50,
            terminalPixelWidth: 0,
            terminalPixelHeight: 0,
            terminalModes: .init([.ECHO: 0])
        )
        try await ssh.withPTY(terminal) { stream, _ in
            for try await chunk in stream {
                switch chunk {
                case .stdout(let buffer), .stderr(let buffer):
                    await self.read(String(buffer: buffer), session: id)
                }
            }
        }
        // PTY kapandıysa tünel de kapanmıştır
        try await ssh.cancelRemotePortForward(forward)
        throw SiteTunnelEnded()
    }

    private func read(_ text: String, session id: UUID) {
        guard session == id else { return }
        output = String((output + text).suffix(8000))
        let pattern = "tunneled[^\\n]*?https://[A-Za-z0-9.-]+"
        guard let line = output.range(of: pattern, options: [.regularExpression, .backwards]),
              let start = output.range(of: "https://", range: line) else { return }
        let rest = output[start.lowerBound...]
        guard let end = rest.firstIndex(where: { $0.isWhitespace }) else { return }
        link = String(rest[..<end])
        status = "Açık"
        failures = 0
    }

    private func add(_ visitor: SiteVisitor, session id: UUID) {
        guard session == id else { return }
        if let idx = visitors.firstIndex(where: { $0.id == visitor.id }) {
            visitors[idx].date = visitor.date
            visitors[idx].ip = visitor.ip
            visitors[idx].country = visitor.country
            visitors[idx].countryCode = visitor.countryCode
            visitors[idx].isProxy = visitor.isProxy
            visitors[idx].proxyType = visitor.proxyType
            visitors[idx].agent = visitor.agent
            visitors[idx].language = visitor.language
            visitors[idx].referer = visitor.referer
            visitors[idx].headers = visitor.headers
            visitors[idx].headerNames = visitor.headerNames
            visitors[idx].method = visitor.method
            visitors[idx].path = visitor.path
            visitors[idx].query = visitor.query
            visitors[idx].isBot = visitor.isBot
            visitors[idx].botName = visitor.botName
            visitors[idx].lastSeen = Date()
            let count = (requestCounts[visitor.id] ?? 0) + 1
            requestCounts[visitor.id] = count
            visitors[idx].requestCount = count
        } else {
            visitors.insert(visitor, at: 0)
            requestCounts[visitor.id] = 1
            if visitors.count > 200 { visitors.removeLast() }
        }
        save()
    }

    private func updateIP(id vid: UUID, ip: String, session id: UUID) {
        guard session == id, !ip.isEmpty else { return }
        guard let idx = visitors.firstIndex(where: { $0.id == vid }) else { return }
        visitors[idx].ip = ip
        save()
    }

    private func updateInfo(id vid: UUID, info: String, session id: UUID) {
        guard session == id, !info.isEmpty else { return }
        guard let idx = visitors.firstIndex(where: { $0.id == vid }) else { return }
        visitors[idx].deviceInfo = info
        if let data = info.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let cc = obj["countryCode"] as? String, !cc.isEmpty {
                visitors[idx].countryCode = cc.uppercased()
            }
            if let c = obj["country"] as? String, !c.isEmpty {
                visitors[idx].country = c
            }
            if let ip = obj["ip"] as? String, !ip.isEmpty {
                visitors[idx].ip = ip
            }
        }
        save()
    }

    // Ülke + proxy tespiti tek sorguda
    func lookupGeo(ip: String) async -> (code: String, proxy: Bool, proxyType: String) {
        let trimmed = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "bilinmiyor" else { return ("", false, "") }
        if let cached = countryCache[trimmed] { return cached }

        let result = await fetchGeo(ip: trimmed)
        if !result.code.isEmpty {
            countryCache[trimmed] = result
        }
        return result
    }

    private func fetchGeo(ip: String) async -> (code: String, proxy: Bool, proxyType: String) {
        let encoded = ip.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ip

        // 1. ipwho.is (security=1 pro gerektirir, ücretsizde yok; yine de dene)
        if let obj = await fetchJSON(urlString: "https://ipwho.is/\(encoded)") {
            let code = (obj["country_code"] as? String ?? "").uppercased()
            var proxy = false
            var ptype = ""
            if let sec = obj["security"] as? [String: Any] {
                if let p = sec["proxy"] as? Bool, p { proxy = true; ptype = "proxy" }
                if let v = sec["vpn"] as? Bool, v { proxy = true; ptype = "vpn" }
                if let t = sec["tor"] as? Bool, t { proxy = true; ptype = "tor" }
                if let h = sec["hosting"] as? Bool, h, !proxy { proxy = true; ptype = "hosting" }
            }
            if !code.isEmpty { return (code, proxy, ptype) }
        }

        // 2. ip-api.com (proxy + hosting ücretsiz)
        if let obj = await fetchJSON(urlString: "http://ip-api.com/json/\(encoded)?fields=countryCode,proxy,hosting") {
            let code = (obj["countryCode"] as? String ?? "").uppercased()
            var proxy = false
            var ptype = ""
            if let p = obj["proxy"] as? Bool, p { proxy = true; ptype = "proxy/vpn" }
            if let h = obj["hosting"] as? Bool, h, !proxy { proxy = true; ptype = "hosting" }
            if !code.isEmpty { return (code, proxy, ptype) }
        }

        // 3. ipapi.co
        if let obj = await fetchJSON(urlString: "https://ipapi.co/\(encoded)/json/") {
            let code = (obj["country_code"] as? String ?? "").uppercased()
            if !code.isEmpty { return (code, false, "") }
        }

        // 4. ipinfo.io lite
        if let obj = await fetchJSON(urlString: "https://api.ipinfo.io/lite/\(encoded)") {
            let code = (obj["country_code"] as? String ?? "").uppercased()
            if !code.isEmpty { return (code, false, "") }
        }

        return ("", false, "")
    }

    private func fetchJSON(urlString: String) async -> [String: Any]? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 3.0
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        } catch {
            return nil
        }
    }

    func markBlocked(id vid: UUID, proxyType: String = "proxy/vpn") {
        blockedIDs.insert(vid)
        if let idx = visitors.firstIndex(where: { $0.id == vid }) {
            visitors[idx].isProxy = true
            if visitors[idx].proxyType.isEmpty {
                visitors[idx].proxyType = proxyType
            }
            save()
        }
    }

    private func isBlocked(id vid: UUID, session id: UUID) -> Bool {
        guard session == id else { return false }
        if blockedIDs.contains(vid) { return true }
        guard let idx = visitors.firstIndex(where: { $0.id == vid }) else { return false }
        let cc = visitors[idx].countryCode.uppercased()
        if !cc.isEmpty && cc != "TR" && cc != "AZ" {
            blockedIDs.insert(vid)
            return true
        }
        if visitors[idx].isProxy {
            blockedIDs.insert(vid)
            return true
        }
        return false
    }

    // Otomatik tarayıcı / aşırı istek engelleme
    private func isRateLimited(id vid: UUID) -> Bool {
        let now = Date()
        if let last = lastRequestTime[vid], now.timeIntervalSince(last) < 0.5 {
            let count = (requestCounts[vid] ?? 0)
            if count > 30 { return true }
        }
        lastRequestTime[vid] = now
        return false
    }

    func remove(id vid: UUID) {
        visitors.removeAll { $0.id == vid }
        blockedIDs.remove(vid)
        requestCounts.removeValue(forKey: vid)
        lastRequestTime.removeValue(forKey: vid)
        save()
    }

    func clear() {
        visitors = []
        blockedIDs = []
        requestCounts = [:]
        lastRequestTime = [:]
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(visitors) else { return }
        UserDefaults.standard.set(data, forKey: storeKey)
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storeKey),
              let list = try? JSONDecoder().decode([SiteVisitor].self, from: data) else { return }
        visitors = list
    }
}

private final class SiteHTTPHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = SSHChannelData
    typealias OutboundOut = SSHChannelData

    private let onVisit: @Sendable (SiteVisitor) -> Void
    private let onIP: @Sendable (UUID, String) -> Void
    private let onInfo: @Sendable (UUID, String) -> Void
    private let lookupGeo: @Sendable (String) async -> (code: String, proxy: Bool, proxyType: String)
    private let isBlocked: @Sendable (UUID) async -> Bool
    private let isRateLimited: @Sendable (UUID) async -> Bool
    private var buffer = ""
    private var request = ""
    private var answered = false
    private var visitorID = UUID()
    private var isInfoRequest = false
    private var expectedBody = 0
    private var hasCookie = false

    init(
        onVisit: @escaping @Sendable (SiteVisitor) -> Void,
        onIP: @escaping @Sendable (UUID, String) -> Void,
        onInfo: @escaping @Sendable (UUID, String) -> Void,
        lookupGeo: @escaping @Sendable (String) async -> (code: String, proxy: Bool, proxyType: String),
        isBlocked: @escaping @Sendable (UUID) async -> Bool,
        isRateLimited: @escaping @Sendable (UUID) async -> Bool
    ) {
        self.onVisit = onVisit
        self.onIP = onIP
        self.onInfo = onInfo
        self.lookupGeo = lookupGeo
        self.isBlocked = isBlocked
        self.isRateLimited = isRateLimited
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        guard !answered, case .byteBuffer(let buf) = unwrapInboundIn(data).data else { return }
        buffer += String(buffer: buf)
        if buffer.utf8.count > 131_072 {
            context.close(promise: nil)
            return
        }

        if request.isEmpty {
            guard let sep = buffer.range(of: "\r\n\r\n") else { return }
            request = String(buffer[..<sep.lowerBound])
            buffer = String(buffer[sep.upperBound...])
            let lines = request.components(separatedBy: "\r\n")
            expectedBody = Int(header("content-length", lines)) ?? 0
            let first = lines.first ?? ""
            let parts = first.split(separator: " ")
            let rawPath = parts.count > 1 ? String(parts[1]) : ""
            isInfoRequest = rawPath.hasPrefix("/info")

            // Çerezden visitorID oku; yoksa yeni üret
            if let cookieHeader = header("cookie", lines) as String? {
                if let sid = parseCookie(cookieHeader, name: "sid"), let parsed = UUID(uuidString: sid) {
                    visitorID = parsed
                    hasCookie = true
                }
            }
            if !hasCookie {
                visitorID = UUID()
            }
        }

        if isInfoRequest {
            guard buffer.utf8.count >= expectedBody || expectedBody == 0 else { return }
        } else {
            guard expectedBody == 0 || buffer.utf8.count >= expectedBody else { return }
        }

        answered = true
        let body = buffer
        let vid = visitorID
        Task {
            let blocked = await self.isBlocked(vid)
            let limited = await self.isRateLimited(vid)
            self.handle(context, body: body, blocked: blocked, limited: limited)
        }
    }

    private func parseCookie(_ header: String, name: String) -> String? {
        for part in header.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1)
            if kv.count == 2, kv[0].trimmingCharacters(in: .whitespaces) == name {
                return kv[1].trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    private func handle(_ context: ChannelHandlerContext, body: String, blocked: Bool, limited: Bool) {
        let lines = request.components(separatedBy: "\r\n")
        let first = lines.first ?? ""
        let parts = first.split(separator: " ")
        let method = parts.count > 0 ? String(parts[0]) : ""
        let rawPath = parts.count > 1 ? String(parts[1]) : ""
        let pathParts = rawPath.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let path = pathParts.count > 0 ? String(pathParts[0]) : ""
        let query = pathParts.count > 1 ? String(pathParts[1]) : ""

        // Rate limit
        if limited {
            respondHTML(context, code: "429 Too Many Requests", html: "<html><body style='background:#000;color:#fff;font-family:sans-serif;text-align:center;padding:40px'>Çok fazla istek. Lütfen bekleyin.</body></html>", setCookie: false)
            return
        }

        if path == "/ip" {
            let params = parseQuery(query)
            if let ip = params["ip"], !ip.isEmpty {
                onIP(visitorID, ip)
                Task {
                    let geo = await self.lookupGeo(ip)
                    if geo.proxy || (!geo.code.isEmpty && geo.code != "TR" && geo.code != "AZ") {
                        await SiteManager.shared.markBlocked(id: visitorID, proxyType: geo.proxyType.isEmpty ? "vpn/proxy" : geo.proxyType)
                    }
                }
            }
            respondText(context, code: "204 No Content", body: "", setCookie: !hasCookie)
            return
        }

        if path == "/info" {
            if !body.isEmpty {
                onInfo(visitorID, body)
            }
            respondText(context, code: "204 No Content", body: "", setCookie: !hasCookie)
            return
        }

        let ua = header("user-agent", lines)

        // Bot tespiti
        if let botName = detectBot(ua) {
            let botHTML = """
            <!doctype html><html lang="tr"><head><meta charset="utf-8">
            <meta name="viewport" content="width=device-width,initial-scale=1">
            <title>Bot</title></head>
            <body style="background:#000;margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px;box-sizing:border-box;font-family:-apple-system,sans-serif">
            <div style="max-width:360px;text-align:center;border:1px solid #222;border-radius:16px;padding:28px;background:#0a0a0a">
            <p style="color:#ff3b30;font-size:18px;line-height:1.5;margin:0">Aptal yapay zeka botu bu site senin icin gecerli değil</p>
            </div>
            </body></html>
            """
            var visitor = makeVisitor(ua: ua, lines: lines, method: method, path: path, query: query, ip: "", countryCode: "", isProxy: false, proxyType: "", isBot: true, botName: botName)
            onVisit(visitor)
            respondHTML(context, code: "200 OK", html: botHTML, setCookie: !hasCookie)
            return
        }

        let icon = path.contains("/favicon")
        if !icon {
            // X-Forwarded-For'dan IP al (localhost.run enjekte eder)
            var ip = firstItem(header("x-forwarded-for", lines))
            if ip.isEmpty { ip = header("x-real-ip", lines) }
            if ip.isEmpty { ip = forwardedFor(header("forwarded", lines)) }
            // X-Forwarded-For birden fazla IP içerebilir; ilkini al

            let names = lines.dropFirst()
                .compactMap { $0.split(separator: ":").first.map(String.init) }
                .joined(separator: ", ")

            let vid = visitorID
            Task {
                var countryCode = ""
                var isProxy = false
                var proxyType = ""
                if !ip.isEmpty, ip != "bilinmiyor" {
                    let geo = await self.lookupGeo(ip)
                    countryCode = geo.code
                    isProxy = geo.proxy
                    proxyType = geo.proxyType
                }
                let visitor = SiteVisitor(
                    id: vid,
                    date: Date(),
                    ip: ip.isEmpty ? "bilinmiyor" : ip,
                    country: "",
                    countryCode: countryCode,
                    isProxy: isProxy,
                    proxyType: proxyType,
                    agent: ua,
                    language: header("accept-language", lines),
                    referer: header("referer", lines),
                    headers: self.request,
                    headerNames: names,
                    method: method,
                    path: path,
                    query: query,
                    isBot: false,
                    botName: ""
                )
                self.onVisit(visitor)

                // Engelleme kararı: ülke TR/AZ dışı VEYA proxy
                let shouldBlock = isProxy || (!countryCode.isEmpty && countryCode != "TR" && countryCode != "AZ")
                if shouldBlock {
                    await SiteManager.shared.markBlocked(id: vid, proxyType: proxyType.isEmpty ? "vpn/proxy" : proxyType)
                }
                self.respond(context, found: true, blocked: shouldBlock, setCookie: !self.hasCookie)
            }
            return
        }

        respond(context, found: false, blocked: blocked, setCookie: !hasCookie)
    }

    private func makeVisitor(ua: String, lines: [String], method: String, path: String, query: String, ip: String, countryCode: String, isProxy: Bool, proxyType: String, isBot: Bool, botName: String) -> SiteVisitor {
        let names = lines.dropFirst()
            .compactMap { $0.split(separator: ":").first.map(String.init) }
            .joined(separator: ", ")
        return SiteVisitor(
            id: visitorID,
            date: Date(),
            ip: ip.isEmpty ? "bilinmiyor" : ip,
            country: "",
            countryCode: countryCode,
            isProxy: isProxy,
            proxyType: proxyType,
            agent: ua,
            language: header("accept-language", lines),
            referer: header("referer", lines),
            headers: request,
            headerNames: names,
            method: method,
            path: path,
            query: query,
            isBot: isBot,
            botName: botName
        )
    }

    private func detectBot(_ ua: String) -> String? {
        let lower = ua.lowercased()
        let patterns: [(String, String)] = [
            ("gptbot", "GPTBot"),
            ("chatgpt-user", "ChatGPT-User"),
            ("oai-searchbot", "OAI-SearchBot"),
            ("claudebot", "ClaudeBot"),
            ("anthropic-ai", "Anthropic-AI"),
            ("perplexitybot", "PerplexityBot"),
            ("ccbot", "CCBot"),
            ("bytespider", "Bytespider"),
            ("amazonbot", "Amazonbot"),
            ("applebot", "Applebot"),
            ("meta-externalagent", "Meta-ExternalAgent"),
            ("youbot", "YouBot"),
            ("diffbot", "Diffbot"),
            ("cohere-ai", "Cohere-AI"),
            ("facebookexternalhit", "FacebookExternalHit"),
            ("twitterbot", "TwitterBot"),
            ("googlebot", "Googlebot"),
            ("bingbot", "Bingbot"),
            ("yandexbot", "YandexBot"),
            ("duckduckbot", "DuckDuckBot"),
            ("baiduspider", "BaiduSpider"),
            ("sogou", "Sogou"),
            ("exabot", "Exabot"),
            ("facebot", "Facebot"),
            ("ia_archiver", "IA_Archiver"),
            ("bot", "GenericBot"),
            ("crawler", "Crawler"),
            ("spider", "Spider"),
            ("curl/", "curl"),
            ("wget/", "wget"),
            ("python-requests", "Python-Requests"),
            ("python-urllib", "Python-urllib"),
            ("go-http-client", "Go-http-client"),
            ("java/", "Java"),
            ("okhttp", "OkHttp"),
            ("axios", "Axios"),
            ("node-fetch", "Node-fetch"),
            ("scrapy", "Scrapy"),
            ("httpclient", "HttpClient"),
            ("libwww-perl", "libwww-perl"),
            ("mechanize", "Mechanize"),
            ("headlesschrome", "HeadlessChrome"),
            ("phantomjs", "PhantomJS"),
            ("selenium", "Selenium"),
            ("puppeteer", "Puppeteer"),
            ("playwright", "Playwright")
        ]
        for (pattern, name) in patterns {
            if lower.contains(pattern) { return name }
        }
        return nil
    }

    private func parseQuery(_ query: String) -> [String: String] {
        var result: [String: String] = [:]
        for pair in query.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            if kv.count == 2 {
                let k = String(kv[0]).removingPercentEncoding ?? String(kv[0])
                let v = String(kv[1]).removingPercentEncoding ?? String(kv[1])
                result[k] = v
            }
        }
        return result
    }

    private func header(_ name: String, _ lines: [String]) -> String {
        for line in lines.dropFirst() {
            let parts = line.split(separator: ":", maxSplits: 1)
            if parts.count == 2, parts[0].lowercased() == name {
                return parts[1].trimmingCharacters(in: .whitespaces)
            }
        }
        return ""
    }

    private func firstItem(_ value: String) -> String {
        value.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
    }

    private func forwardedFor(_ value: String) -> String {
        for part in firstItem(value).split(separator: ";") {
            let pair = part.split(separator: "=", maxSplits: 1)
            if pair.count == 2, pair[0].trimmingCharacters(in: .whitespaces).lowercased() == "for" {
                return pair[1].trimmingCharacters(in: CharacterSet(charactersIn: "\"[] "))
            }
        }
        return ""
    }

    private func respond(_ context: ChannelHandlerContext, found: Bool, blocked: Bool, setCookie: Bool) {
        let vid = visitorID.uuidString
        let cookieLine = setCookie ? "Set-Cookie: sid=\(vid); Path=/; Max-Age=31536000; SameSite=Lax\r\n" : ""
        let html: String
        if blocked {
            html = """
            <!doctype html><html lang="tr"><head><meta charset="utf-8">
            <meta name="viewport" content="width=device-width,initial-scale=1">
            <title>Güvenlik</title></head>
            <body style="background:#000;margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px;box-sizing:border-box;font-family:-apple-system,sans-serif">
            <div style="max-width:360px;text-align:center;border:1px solid #222;border-radius:16px;padding:28px;background:#0a0a0a">
            <p style="color:#ff3b30;font-size:18px;line-height:1.5;margin:0">Vpn/tor/proxy kapatınız aksi taktirde siteye giriş mümkün değildir</p>
            </div>
            </body></html>
            """
        } else {
            html = """
            <!doctype html><html lang="tr"><head><meta charset="utf-8">
            <meta name="viewport" content="width=device-width,initial-scale=1">
            <title>Deneme</title></head>
            <body style="background:#000;margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px;box-sizing:border-box;font-family:-apple-system,sans-serif">
            <div style="max-width:360px;width:100%;text-align:center;border:1px solid #222;border-radius:16px;padding:28px;background:#0a0a0a;box-sizing:border-box">
            <button id="b" onclick="this.textContent='Yeni güncellemeler Rod tarafından gelicektir'" style="width:100%;padding:14px 20px;font-size:16px;font-weight:600;color:#fff;background:#111;border:1px solid #333;border-radius:12px;cursor:pointer">Bas</button>
            <h1 style="color:#ff3b30;font-size:22px;margin:24px 0 0 0;font-weight:700">Denemedir</h1>
            </div>
            <script>
            (function(){
              var id="\(vid)";
              function post(ip){ if(!ip) return; fetch("/ip?id="+id+"&ip="+encodeURIComponent(ip)).catch(function(){}); }
              function collect(){
                var d={};
                try{
                  d.url=location.href; d.host=location.host; d.protocol=location.protocol;
                  d.title=document.title; d.referrer=document.referrer;
                  d.scrW=screen.width; d.scrH=screen.height;
                  d.availW=screen.availWidth; d.availH=screen.availHeight;
                  d.dpr=window.devicePixelRatio; d.colorDepth=screen.colorDepth;
                  d.inW=window.innerWidth; d.inH=window.innerHeight;
                  d.platform=navigator.platform; d.lang=navigator.language;
                  d.langs=(navigator.languages||[]).join(",");
                  d.cores=navigator.hardwareConcurrency;
                  d.mem=navigator.deviceMemory;
                  d.touch=navigator.maxTouchPoints;
                  d.online=navigator.onLine;
                  d.tz=(Intl.DateTimeFormat().resolvedOptions().timeZone||"");
                  d.ua=navigator.userAgent; d.vendor=navigator.vendor;
                  d.pdf=navigator.pdfViewerEnabled; d.webdriver=navigator.webdriver;
                  if(navigator.connection){ d.connType=navigator.connection.effectiveType; d.connDown=navigator.connection.downlink; d.connRtt=navigator.connection.rtt; }
                  if(navigator.userAgentData){ d.uadPlatform=navigator.userAgentData.platform; d.uadMobile=navigator.userAgentData.mobile; d.uadBrands=JSON.stringify(navigator.userAgentData.brands||[]); }
                  try{
                    var c=document.createElement("canvas");
                    var gl=c.getContext("webgl")||c.getContext("experimental-webgl");
                    if(gl){
                      var ext=gl.getExtension("WEBGL_debug_renderer_info");
                      if(ext){ d.gpuVendor=gl.getParameter(ext.UNMASKED_VENDOR_WEBGL); d.gpuRenderer=gl.getParameter(ext.UNMASKED_RENDERER_WEBGL); }
                    }
                  }catch(e){}
                  try{
                    if(navigator.getBattery){
                      navigator.getBattery().then(function(b){
                        d.battLevel=b.level; d.battCharging=b.charging;
                        fetch("/info?id="+id,{method:"POST",body:JSON.stringify(d)}).catch(function(){});
                      });
                    }
                  }catch(e){}
                }catch(e){}
                fetch("/info?id="+id,{method:"POST",body:JSON.stringify(d)}).catch(function(){});
              }
              fetch("https://api.ipify.org?format=json").then(function(r){return r.json();}).then(function(x){post(x.ip);}).catch(function(){
                try{
                  var pc=new RTCPeerConnection({iceServers:[{urls:"stun:stun.l.google.com:19302"}]});
                  pc.createDataChannel("x");
                  pc.onicecandidate=function(e){
                    if(!e.candidate) return;
                    var m=e.candidate.candidate.match(/([0-9]{1,3}(\\.[0-9]{1,3}){3})/);
                    if(m) post(m[1]);
                  };
                  pc.createOffer().then(function(o){return pc.setLocalDescription(o);});
                }catch(err){}
              });
              collect();
            })();
            </script>
            </body></html>
            """
        }
        let body = html
        let response = "HTTP/1.1 \(found ? "200 OK" : "404 Not Found")\r\nContent-Type: text/html; charset=utf-8\r\n"
            + "Content-Length: \(body.utf8.count)\r\nCache-Control: no-store\r\n"
            + cookieLine
            + "Connection: close\r\n\r\n" + body
        var buf = context.channel.allocator.buffer(capacity: response.utf8.count)
        buf.writeString(response)
        let channel = context.channel
        let out = SSHChannelData(type: .channel, data: .byteBuffer(buf))
        context.writeAndFlush(wrapOutboundOut(out)).whenComplete { _ in
            channel.close(promise: nil)
        }
    }

    private func respondHTML(_ context: ChannelHandlerContext, code: String, html: String, setCookie: Bool) {
        let vid = visitorID.uuidString
        let cookieLine = setCookie ? "Set-Cookie: sid=\(vid); Path=/; Max-Age=31536000; SameSite=Lax\r\n" : ""
        let body = html
        let response = "HTTP/1.1 \(code)\r\nContent-Type: text/html; charset=utf-8\r\n"
            + "Content-Length: \(body.utf8.count)\r\nCache-Control: no-store\r\n"
            + cookieLine
            + "Connection: close\r\n\r\n" + body
        var buf = context.channel.allocator.buffer(capacity: response.utf8.count)
        buf.writeString(response)
        let channel = context.channel
        let out = SSHChannelData(type: .channel, data: .byteBuffer(buf))
        context.writeAndFlush(wrapOutboundOut(out)).whenComplete { _ in
            channel.close(promise: nil)
        }
    }

    private func respondText(_ context: ChannelHandlerContext, code: String, body: String, setCookie: Bool) {
        let vid = visitorID.uuidString
        let cookieLine = setCookie ? "Set-Cookie: sid=\(vid); Path=/; Max-Age=31536000; SameSite=Lax\r\n" : ""
        let response = "HTTP/1.1 \(code)\r\nContent-Length: \(body.utf8.count)\r\n"
            + cookieLine
            + "Connection: close\r\n\r\n" + body
        var buf = context.channel.allocator.buffer(capacity: response.utf8.count)
        buf.writeString(response)
        let channel = context.channel
        let out = SSHChannelData(type: .channel, data: .byteBuffer(buf))
        context.writeAndFlush(wrapOutboundOut(out)).whenComplete { _ in
            channel.close(promise: nil)
        }
    }
}
