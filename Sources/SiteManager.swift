import Foundation
import CryptoKit
import Citadel
import NIOCore
import NIOSSH

struct SiteVisitor: Identifiable, Sendable {
    let id = UUID()
    let date = Date()
    let ip: String
    let agent: String
    let language: String
    let referer: String
    let headers: String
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

    // Kapat'a basılana kadar bağlı kal, koparsa yeniden bağlan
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

            // Sunucunun son mesajı kopma sebebini gösterebilir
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
        // Satır sonu gelmeden linki yarım alma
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
}

private final class SiteHTTPHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = SSHChannelData
    typealias OutboundOut = SSHChannelData

    private let onVisit: @Sendable (SiteVisitor) -> Void
    private var request = ""
    private var answered = false

    init(onVisit: @escaping @Sendable (SiteVisitor) -> Void) {
        self.onVisit = onVisit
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
        let icon = lines.first?.contains("/favicon") == true
        if !icon {
            var ip = firstItem(header("x-forwarded-for", lines))
            if ip.isEmpty { ip = header("x-real-ip", lines) }
            if ip.isEmpty { ip = forwardedFor(header("forwarded", lines)) }

            let names = lines.dropFirst()
                .compactMap { $0.split(separator: ":").first.map(String.init) }
                .joined(separator: ", ")

            onVisit(SiteVisitor(
                ip: ip.isEmpty ? "bilinmiyor" : ip,
                agent: header("user-agent", lines),
                language: header("accept-language", lines),
                referer: header("referer", lines),
                headers: ip.isEmpty ? names : ""
            ))
        }
        respond(context, found: !icon)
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
        let html = """
        <!doctype html><html lang="tr"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <title>Deneme</title></head>
        <body style="background:#000;margin:0;min-height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;font-family:sans-serif">
        <h1 style="color:red">Denemedir</h1>
        <p style="color:#2f7bff">Bilgileriniz kaydedilir</p>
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
}
