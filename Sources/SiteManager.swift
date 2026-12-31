import Foundation
import CryptoKit
import Citadel
import NIOCore
import NIOSSH

struct SiteVisitor: Identifiable {
    let id = UUID()
    let date = Date()
    let ip: String
    let agent: String
}

@MainActor
final class SiteManager: ObservableObject {
    static let shared = SiteManager()

    @Published private(set) var running = false
    @Published private(set) var link = ""
    @Published private(set) var status = "Kapalı"
    @Published private(set) var visitors: [SiteVisitor] = []

    private var task: Task<Void, Never>?
    private var client: SSHClient?
    private var session = UUID()
    private var output = ""

    func start() {
        guard !running else { return }
        running = true
        status = "Bağlanıyor…"
        let id = UUID()
        session = id
        task = Task { await run(id) }
    }

    func stop(_ message: String = "Kapalı") {
        session = UUID()
        task?.cancel()
        task = nil
        let old = client
        client = nil
        Task { try? await old?.close() }
        running = false
        link = ""
        output = ""
        visitors = []
        status = message
    }

    private func run(_ id: UUID) async {
        do {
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
                    await self.ended(session: id)
                },
                handleChannel: { channel, _ in
                    channel.pipeline.addHandler(SiteHTTPHandler { ip, agent in
                        Task { @MainActor in
                            SiteManager.shared.add(ip: ip, agent: agent, session: id)
                        }
                    })
                }
            )
            ended(session: id)
        } catch {
            if session == id { stop("Hata: \(error)") }
        }
    }

    private func waiting(session id: UUID) {
        guard session == id else { return }
        status = "Link bekleniyor…"
    }

    private func ended(session id: UUID) {
        guard session == id else { return }
        stop("Bağlantı kapandı")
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
    }

    private func add(ip: String, agent: String, session id: UUID) {
        guard session == id else { return }
        visitors.insert(SiteVisitor(ip: ip, agent: agent), at: 0)
        if visitors.count > 200 { visitors.removeLast() }
    }
}

private final class SiteHTTPHandler: ChannelInboundHandler, @unchecked Sendable {
    typealias InboundIn = SSHChannelData
    typealias OutboundOut = SSHChannelData

    private let onVisit: @Sendable (String, String) -> Void
    private var request = ""
    private var answered = false

    init(onVisit: @escaping @Sendable (String, String) -> Void) {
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
            let forwarded = header("x-forwarded-for", lines)
            let ip = forwarded.split(separator: ",").first.map(String.init) ?? "bilinmiyor"
            onVisit(ip, header("user-agent", lines))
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
