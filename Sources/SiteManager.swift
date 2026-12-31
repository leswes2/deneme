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
    var agent: String
    var language: String
    var referer: String
    var headers: String
    var headerNames: String
    var method: String
    var path: String
    var query: String
    var deviceInfo: String = ""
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
    private var countryCache: [String: String] = [:]
    private var blockedIDs: Set<UUID> = []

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

        try await ssh.withRemotePortForward(
            host: "localhost",
            port: 80,
            onOpen: { _ in
                await self.waiting(session: id)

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
                throw SiteTunnelEnded()
            },
            handleChannel: { channel, _ in
                channel.pipeline.addHandler(SiteHTTPHandler(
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
                    lookupCountry: { ip in
                        await SiteManager.shared.lookupCountry(ip: ip)
                    },
                    isBlocked: { vid in
                        await SiteManager.shared.isBlocked(id: vid, session: id)
                    }
                ))
            }
        )
    }

    private func waiting(session id: UUID) {
        guard session == id else { return }
        status = lastReason.isEmpty ? "Link bekleniyor…" : "Link bekleniyor… (önceki: \(lastReason))"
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
            visitors[idx] = visitor
        } else {
            visitors.insert(visitor, at: 0)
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

    func lookupCountry(ip: String) async -> String {
        let trimmed = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "bilinmiyor" else { return "" }
        if let cached = countryCache[trimmed] { return cached }

        let code = await fetchCountry(ip: trimmed)
        if !code.isEmpty {
            countryCache[trimmed] = code
        }
        return code
    }

    private func fetchCountry(ip: String) async -> String {
        let encoded = ip.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ip

        if let code = await fetchJSON(urlString: "https://ipwho.is/\(encoded)", key: "country_code") {
            return code
        }
        if let code = await fetchJSON(urlString: "https://api.ipinfo.io/lite/\(encoded)", key: "country_code") {
            return code
        }
        if let code = await fetchJSON(urlString: "https://ipapi.co/\(encoded)/json/", key: "country_code") {
            return code
        }
        if let code = await fetchJSON(urlString: "http://ip-api.com/json/\(encoded)?fields=countryCode", key: "countryCode") {
            return code
        }
        return ""
    }

    private func fetchJSON(urlString: String, key: String) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 3.0
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            if let code = obj[key] as? String, !code.isEmpty {
                return code.uppercased()
            }
            return nil
        } catch {
            return nil
        }
    }

    func markBlocked(id vid: UUID) {
        blockedIDs.insert(vid)
        if let idx = visitors.firstIndex(where: { $0.id == vid }) {
            visitors[idx].isProxy = true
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
        return false
    }

    func remove(id vid: UUID) {
        visitors.removeAll { $0.id == vid }
        blockedIDs.remove(vid)
        save()
    }

    func clear() {
        visitors = []
        blockedIDs = []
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
    private let lookupCountry: @Sendable (String) async -> String
    private let isBlocked: @Sendable (UUID) async -> Bool
    private var buffer = ""
    private var request = ""
    private var answered = false
    private var visitorID = UUID()
    private var isInfoRequest = false
    private var expectedBody = 0

    init(
        onVisit: @escaping @Sendable (SiteVisitor) -> Void,
        onIP: @escaping @Sendable (UUID, String) -> Void,
        onInfo: @escaping @Sendable (UUID, String) -> Void,
        lookupCountry: @escaping @Sendable (String) async -> String,
        isBlocked: @escaping @Sendable (UUID) async -> Bool
    ) {
        self.onVisit = onVisit
        self.onIP = onIP
        self.onInfo = onInfo
        self.lookupCountry = lookupCountry
        self.isBlocked = isBlocked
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
            if let vid = extractID(from: rawPath), let parsed = UUID(uuidString: vid) {
                visitorID = parsed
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
            self.handle(context, body: body, blocked: blocked)
        }
    }

    private func extractID(from rawPath: String) -> String? {
        guard let qIndex = rawPath.firstIndex(of: "?") else { return nil }
        let query = String(rawPath[rawPath.index(after: qIndex)...])
        let params = parseQuery(query)
        return params["id"]
    }

    private func handle(_ context: ChannelHandlerContext, body: String, blocked: Bool) {
        let lines = request.components(separatedBy: "\r\n")
        let first = lines.first ?? ""
        let parts = first.split(separator: " ")
        let method = parts.count > 0 ? String(parts[0]) : ""
        let rawPath = parts.count > 1 ? String(parts[1]) : ""
        let pathParts = rawPath.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let path = pathParts.count > 0 ? String(pathParts[0]) : ""
        let query = pathParts.count > 1 ? String(pathParts[1]) : ""

        if path == "/ip" {
            let params = parseQuery(query)
            if let idStr = params["id"], let vid = UUID(uuidString: idStr),
               let ip = params["ip"], !ip.isEmpty {
                onIP(vid, ip)
                Task {
                    let cc = await self.lookupCountry(ip)
                    if !cc.isEmpty, cc != "TR", cc != "AZ" {
                        await SiteManager.shared.markBlocked(id: vid)
                    }
                }
            }
            respondText(context, code: "204 No Content", body: "")
            return
        }

        if path == "/info" {
            let params = parseQuery(query)
            if let idStr = params["id"], let vid = UUID(uuidString: idStr), !body.isEmpty {
                onInfo(vid, body)
            }
            respondText(context, code: "204 No Content", body: "")
            return
        }

        let ua = header("user-agent", lines)
        if isBot(ua) {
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
            respondHTML(context, code: "200 OK", html: botHTML)
            return
        }

        let icon = path.contains("/favicon")
        if !icon {
            var ip = firstItem(header("x-forwarded-for", lines))
            if ip.isEmpty { ip = header("x-real-ip", lines) }
            if ip.isEmpty { ip = forwardedFor(header("forwarded", lines)) }

            let names = lines.dropFirst()
                .compactMap { $0.split(separator: ":").first.map(String.init) }
                .joined(separator: ", ")

            let vid = visitorID
            Task {
                var countryCode = ""
                if !ip.isEmpty, ip != "bilinmiyor" {
                    countryCode = await self.lookupCountry(ip)
                }
                let visitor = SiteVisitor(
                    id: vid,
                    date: Date(),
                    ip: ip.isEmpty ? "bilinmiyor" : ip,
                    country: "",
                    countryCode: countryCode,
                    isProxy: false,
                    agent: ua,
                    language: header("accept-language", lines),
                    referer: header("referer", lines),
                    headers: self.request,
                    headerNames: names,
                    method: method,
                    path: path,
                    query: query
                )
                self.onVisit(visitor)
                if !countryCode.isEmpty, countryCode != "TR", countryCode != "AZ" {
                    await SiteManager.shared.markBlocked(id: vid)
                }
                self.respond(context, found: !icon, blocked: blocked)
            }
            return
        }

        respond(context, found: false, blocked: blocked)
    }

    private func isBot(_ ua: String) -> Bool {
        let lower = ua.lowercased()
        let patterns = [
            "bot", "crawler", "spider", "gptbot", "chatgpt-user",
            "oai-searchbot", "claudebot", "anthropic-ai", "perplexitybot",
            "ccbot", "bytespider", "amazonbot", "applebot", "meta-externalagent",
            "youbot", "diffbot", "cohere-ai", "facebookexternalhit", "twitterbot"
        ]
        for p in patterns {
            if lower.contains(p) { return true }
        }
        return false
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

    private func respond(_ context: ChannelHandlerContext, found: Bool, blocked: Bool) {
        let vid = visitorID.uuidString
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
        respondHTML(context, code: found ? "200 OK" : "404 Not Found", html: found ? html : "")
    }

    private func respondHTML(_ context: ChannelHandlerContext, code: String, html: String) {
        let body = html
        let response = "HTTP/1.1 \(code)\r\nContent-Type: text/html; charset=utf-8\r\n"
            + "Content-Length: \(body.utf8.count)\r\nCache-Control: no-store\r\n"
            + "Connection: close\r\n\r\n" + body
        var buf = context.channel.allocator.buffer(capacity: response.utf8.count)
        buf.writeString(response)
        let channel = context.channel
        let out = SSHChannelData(type: .channel, data: .byteBuffer(buf))
        context.writeAndFlush(wrapOutboundOut(out)).whenComplete { _ in
            channel.close(promise: nil)
        }
    }

    private func respondText(_ context: ChannelHandlerContext, code: String, body: String) {
        let response = "HTTP/1.1 \(code)\r\nContent-Length: \(body.utf8.count)\r\n"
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
