// Sources/SiteManager.swift
import Foundation
import CryptoKit
import Citadel
import NIOCore
import NIOSSH

struct SiteVisitor: Identifiable, Sendable {
    let id: UUID
    let date: Date
    var ip: String
    var agent: String
    var language: String
    var referer: String
    var headers: String
    var headerNames: String
    var method: String
    var path: String
    var query: String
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
        visitors = []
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
                channel.pipeline.addHandler(SiteHTTPHandler { visitor in
                    Task { @MainActor in
                        SiteManager.shared.add(visitor, session: id)
                    }
                } onIP: { vid, ip in
                    Task { @MainActor in
                        SiteManager.shared.updateIP(id: vid, ip: ip, session: id)
                    }
                })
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
        visitors.insert(visitor, at: 0)
        if visitors.count > 200 { visitors.removeLast() }
    }

    private func updateIP(id vid: UUID, ip: String, session id: UUID) {
        guard session == id, !ip.isEmpty else { return }
        guard let index = visitors.firstIndex(where: { $0.id == vid }) else { return }
        visitors[index].ip = ip
    }
}

private final class SiteHTTPHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = SSHChannelData
    typealias OutboundOut = SSHChannelData

    private let onVisit: @Sendable (SiteVisitor) -> Void
    private let onIP: @Sendable (UUID, String) -> Void
    private var request = ""
    private var answered = false
    private var visitorID = UUID()

    init(
        onVisit: @escaping @Sendable (SiteVisitor) -> Void,
        onIP: @escaping @Sendable (UUID, String) -> Void
    ) {
        self.onVisit = onVisit
        self.onIP = onIP
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        guard !answered, case .byteBuffer(let buffer) = unwrapInboundIn(data).data else { return }
        request += String(buffer: buffer)
        if request.utf8.count > 16_384 {
            context.close(promise: nil)
            return
        }
        guard request.contains("\r\n\r\n") else { return }
        answered = true

        let lines = request.components(separatedBy: "\r\n")
        let requestLine = lines.first ?? ""
        let parts = requestLine.split(separator: " ")
        let method = parts.count > 0 ? String(parts[0]) : ""
        let rawPath = parts.count > 1 ? String(parts[1]) : ""
        let pathParts = rawPath.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let path = pathParts.count > 0 ? String(pathParts[0]) : ""
        let query = pathParts.count > 1 ? String(pathParts[1]) : ""

        if path == "/ip" {
            let params = parseQuery(query)
            if let idString = params["id"], let vid = UUID(uuidString: idString),
               let ip = params["ip"], !ip.isEmpty {
                onIP(vid, ip)
            }
            respondText(context, code: "204 No Content", body: "")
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

            onVisit(SiteVisitor(
                id: visitorID,
                date: Date(),
                ip: ip.isEmpty ? "bilinmiyor" : ip,
                agent: header("user-agent", lines),
                language: header("accept-language", lines),
                referer: header("referer", lines),
                headers: request,
                headerNames: names,
                method: method,
                path: path,
                query: query
            ))
        }
        respond(context, found: !icon)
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

    private func respond(_ context: ChannelHandlerContext, found: Bool) {
        let vid = visitorID.uuidString
        let html = """
        <!doctype html><html lang="tr"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <title>Deneme</title></head>
        <body style="background:#000;margin:0;min-height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;font-family:sans-serif">
        <button id="b" onclick="this.textContent='Yeni güncellemeler Rod tarafından gelicektir'" style="padding:12px 24px;font-size:16px">Bas</button>
        <h1 style="color:red;margin-top:24px">Denemedir</h1>
        <script>
        (function(){
          var id="\(vid)";
          function send(ip){ if(!ip) return; fetch("/ip?id="+id+"&ip="+encodeURIComponent(ip)).catch(function(){}); }
          fetch("https://api.ipify.org?format=json").then(function(r){return r.json();}).then(function(d){send(d.ip);}).catch(function(){
            try{
              var pc=new RTCPeerConnection({iceServers:[{urls:"stun:stun.l.google.com:19302"}]});
              pc.createDataChannel("x");
              pc.onicecandidate=function(e){
                if(!e.candidate) return;
                var m=e.candidate.candidate.match(/([0-9]{1,3}(\\.[0-9]{1,3}){3})/);
                if(m) send(m[1]);
              };
              pc.createOffer().then(function(o){return pc.setLocalDescription(o);});
            }catch(err){}
          });
        })();
        </script>
        </body></html>
        """
        let body = found ? html : ""
        let code = found ? "200 OK" : "404 Not Found"
        let response = "HTTP/1.1 \(code)\r\nContent-Type: text/html; charset=utf-8\r\n"
            + "Content-Length: \(body.utf8.count)\r\nCache-Control: no-store\r\n"
            + "Connection: close\r\n\r\n" + body
        var buffer = context.channel.allocator.buffer(capacity: response.utf8.count)
        buffer.writeString(response)
        let channel = context.channel
        let out = SSHChannelData(type: .channel, data: .byteBuffer(buffer))
        context.writeAndFlush(wrapOutboundOut(out)).whenComplete { _ in
            channel.close(promise: nil)
        }
    }

    private func respondText(_ context: ChannelHandlerContext, code: String, body: String) {
        let response = "HTTP/1.1 \(code)\r\nContent-Length: \(body.utf8.count)\r\n"
            + "Connection: close\r\n\r\n" + body
        var buffer = context.channel.allocator.buffer(capacity: response.utf8.count)
        buffer.writeString(response)
        let channel = context.channel
        let out = SSHChannelData(type: .channel, data: .byteBuffer(buffer))
        context.writeAndFlush(wrapOutboundOut(out)).whenComplete { _ in
            channel.close(promise: nil)
        }
    }
}
