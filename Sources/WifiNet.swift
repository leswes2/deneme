import Foundation
import Network
import CFNetwork
import Darwin

final class WFOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false
    func fire() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}

final class WFNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

final class WFBox: @unchecked Sendable {
    private let lock = NSLock()
    private var found = Set<String>()
    private var denied = false
    private var errors = Set<String>()
    func add(_ s: String) { lock.lock(); found.insert(s); lock.unlock() }
    func fail(_ s: String) {
        lock.lock()
        errors.insert(s)
        if s.contains("-65570") || s.lowercased().contains("policydenied") { denied = true }
        lock.unlock()
    }
    func snapshot() -> (Set<String>, Bool, Set<String>) {
        lock.lock(); defer { lock.unlock() }
        return (found, denied, errors)
    }
}

enum WFNet {
    // MARK: Arayüz bilgisi (MTU, bayrak, sayaç, IPv6)
    static func numeric(_ sa: UnsafePointer<sockaddr>) -> String {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
        return String(cString: host)
    }

    static func ifaceRows(_ name: String) -> [WifiRow] {
        var mtu: Int?
        var flags: UInt32 = 0
        var rx: UInt32?
        var tx: UInt32?
        var v6: [String] = []
        var ll4: [String] = []
        var seen = false
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else {
            return [WifiRow(key: "Arayüz", value: "veri yok (okunamadı)")]
        }
        defer { freeifaddrs(head) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = ptr {
            let ifa = cur.pointee
            if String(cString: ifa.ifa_name) == name, let addr = ifa.ifa_addr {
                seen = true
                flags = ifa.ifa_flags
                let fam = Int32(addr.pointee.sa_family)
                if fam == AF_LINK {
                    if let d = ifa.ifa_data {
                        let st = d.assumingMemoryBound(to: if_data.self).pointee
                        mtu = Int(st.ifi_mtu)
                        rx = st.ifi_ibytes
                        tx = st.ifi_obytes
                    }
                } else if fam == AF_INET6 {
                    v6.append(numeric(addr))
                } else if fam == AF_INET {
                    let ip = numeric(addr)
                    if ip.hasPrefix("169.254.") { ll4.append(ip) }
                }
            }
            ptr = ifa.ifa_next
        }
        if !seen { return [WifiRow(key: "Arayüz adı", value: "\(name) — veri yok (arayüz yok/kapalı)")] }
        var fl: [String] = []
        if flags & UInt32(IFF_UP) != 0 { fl.append("UP") }
        if flags & UInt32(IFF_RUNNING) != 0 { fl.append("RUNNING") }
        if flags & UInt32(IFF_BROADCAST) != 0 { fl.append("BROADCAST") }
        if flags & UInt32(IFF_MULTICAST) != 0 { fl.append("MULTICAST") }
        var rows: [WifiRow] = [
            WifiRow(key: "Arayüz adı", value: name),
            WifiRow(key: "Bayraklar", value: fl.isEmpty ? "-" : fl.joined(separator: " ")),
            WifiRow(key: "MTU", value: mtu.map { "\($0)" } ?? "veri yok (okunamadı)")
        ]
        if let rx = rx, let tx = tx {
            let f = ByteCountFormatter()
            f.countStyle = .binary
            rows.append(WifiRow(key: "Alınan / gönderilen (arayüz sayacı, 32 bit)",
                                value: f.string(fromByteCount: Int64(rx)) + " / " + f.string(fromByteCount: Int64(tx))))
        }
        let ll6 = v6.filter { $0.lowercased().hasPrefix("fe80") }
        let gl6 = v6.filter { !$0.lowercased().hasPrefix("fe80") }
        rows.append(WifiRow(key: "IPv6 link-local", value: ll6.isEmpty ? "yok" : ll6.joined(separator: "\n")))
        rows.append(WifiRow(key: "IPv6 (global/ULA)", value: gl6.isEmpty ? "yok" : gl6.joined(separator: "\n")))
        rows.append(WifiRow(key: "IPv4 link-local (169.254)", value: ll4.isEmpty ? "yok" : ll4.joined(separator: ", ")))
        return rows
    }

    // MARK: DNS
    static func resolve(_ host: String) async -> (Double, [String])? {
        await Task.detached { () -> (Double, [String])? in
            var hints = addrinfo()
            hints.ai_socktype = SOCK_STREAM
            var res: UnsafeMutablePointer<addrinfo>?
            let t0 = DispatchTime.now()
            let rc = getaddrinfo(host, nil, &hints, &res)
            let ms = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000
            guard rc == 0, let first = res else { return nil }
            defer { freeaddrinfo(res) }
            var out: [String] = []
            var p: UnsafeMutablePointer<addrinfo>? = first
            while let a = p {
                if let sa = a.pointee.ai_addr {
                    var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(sa, a.pointee.ai_addrlen, &buf, socklen_t(buf.count), nil, 0, NI_NUMERICHOST)
                    out.append(String(cString: buf))
                }
                p = a.pointee.ai_next
            }
            return (ms, Array(out.prefix(4)))
        }.value
    }

    static func dnsRows() async -> [WifiRow] {
        var rows: [WifiRow] = []
        for h in ["www.apple.com", "cloudflare.com"] {
            if let r = await resolve(h) {
                rows.append(WifiRow(key: "\(h) çözümleme", value: String(format: "%.0f ms → ", r.0) + r.1.joined(separator: ", ")))
            } else {
                rows.append(WifiRow(key: "\(h) çözümleme", value: "veri yok (çözümlenemedi)"))
            }
        }
        return rows
    }

    // MARK: Proxy
    static func proxyRows() -> [WifiRow] {
        guard let cf = CFNetworkCopySystemProxySettings()?.takeRetainedValue() else {
            return [WifiRow(key: "Proxy", value: "veri yok (ayarlar okunamadı)")]
        }
        let raw = (cf as NSDictionary) as? [String: Any] ?? [:]
        func on(_ k: String) -> Bool { (raw[k] as? NSNumber)?.intValue == 1 }
        func s(_ k: String) -> String? {
            if let v = raw[k] as? String { return v }
            if let n = raw[k] as? NSNumber { return n.stringValue }
            return nil
        }
        let http = on("HTTPEnable") ? "\(s("HTTPProxy") ?? "?"):\(s("HTTPPort") ?? "?")" : "Kapalı"
        let https = on("HTTPSEnable") ? "\(s("HTTPSProxy") ?? "?"):\(s("HTTPSPort") ?? "?")" : "Kapalı"
        let pac = on("ProxyAutoConfigEnable") ? (s("ProxyAutoConfigURLString") ?? "Açık (URL yok)") : "Kapalı"
        return [
            WifiRow(key: "HTTP proxy", value: http),
            WifiRow(key: "HTTPS proxy", value: https),
            WifiRow(key: "PAC URL", value: pac),
            WifiRow(key: "Otomatik proxy yapılandırması", value: on("ProxyAutoConfigEnable") ? "Açık" : "Kapalı"),
            WifiRow(key: "Otomatik keşif (WPAD)", value: on("ProxyAutoDiscoveryEnable") ? "Açık" : "Kapalı"),
            WifiRow(key: "Not", value: "iOS proxy ayarını sistem geneli verir, ağa özel değil.")
        ]
    }

    // MARK: Captive portal ve internet
    static func captive() async -> [WifiRow] {
        guard let u = URL(string: "https://captive.apple.com/hotspot-detect.html") else {
            return [WifiRow(key: "Captive portal", value: "veri yok (URL)")]
        }
        var r = URLRequest(url: u)
        r.timeoutInterval = 8
        r.cachePolicy = .reloadIgnoringLocalCacheData
        let del = WFNoRedirect()
        let t0 = Date()
        do {
            let (d, resp) = try await URLSession.shared.data(for: r, delegate: del)
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let body = String(decoding: d, as: UTF8.self)
            if code == 200 && body.contains("Success") {
                return [
                    WifiRow(key: "Captive portal", value: "Yok (Apple testi geçti)"),
                    WifiRow(key: "İnternet erişimi", value: "Var"),
                    WifiRow(key: "HTTPS yanıt süresi", value: "\(ms) ms")
                ]
            }
            if (300...399).contains(code) {
                return [
                    WifiRow(key: "Captive portal", value: "Olası (HTTP \(code) yönlendirme)"),
                    WifiRow(key: "İnternet erişimi", value: "Giriş sayfası arkasında olabilir")
                ]
            }
            return [
                WifiRow(key: "Captive portal", value: "Belirsiz (HTTP \(code), beklenen yanıt gelmedi)"),
                WifiRow(key: "İnternet erişimi", value: "Kısmen/belirsiz")
            ]
        } catch {
            let code = (error as? URLError)?.code
            switch code {
            case .some(.notConnectedToInternet), .some(.networkConnectionLost), .some(.dataNotAllowed):
                return [
                    WifiRow(key: "Captive portal", value: "veri yok (bağlantı yok)"),
                    WifiRow(key: "İnternet erişimi", value: "Yok")
                ]
            case .some(.secureConnectionFailed), .some(.serverCertificateUntrusted), .some(.serverCertificateHasBadDate), .some(.serverCertificateHasUnknownRoot):
                return [
                    WifiRow(key: "Captive portal", value: "Olası (TLS araya girilmiş)"),
                    WifiRow(key: "İnternet erişimi", value: "Engelli/filtreli olabilir")
                ]
            case .some(.timedOut):
                return [
                    WifiRow(key: "Captive portal", value: "veri yok (zaman aşımı)"),
                    WifiRow(key: "İnternet erişimi", value: "Belirsiz")
                ]
            default:
                return [
                    WifiRow(key: "Captive portal", value: "veri yok (\(error.localizedDescription))"),
                    WifiRow(key: "İnternet erişimi", value: "Belirsiz")
                ]
            }
        }
    }

    // MARK: Gecikme / jitter / kayıp (TCP bağlantı süresi)
    static func tcp(_ host: String, _ port: UInt16, timeout: Double) async -> Double? {
        await withCheckedContinuation { (c: CheckedContinuation<Double?, Never>) in
            let conn = NWConnection(host: NWEndpoint.Host(host),
                                    port: NWEndpoint.Port(rawValue: port) ?? 443,
                                    using: .tcp)
            let once = WFOnce()
            let q = DispatchQueue(label: "wf.tcp")
            let t0 = DispatchTime.now()
            conn.stateUpdateHandler = { st in
                switch st {
                case .ready:
                    if once.fire() {
                        let ms = Double(DispatchTime.now().uptimeNanoseconds - t0.uptimeNanoseconds) / 1_000_000
                        conn.cancel()
                        c.resume(returning: ms)
                    }
                case .failed, .cancelled:
                    if once.fire() {
                        conn.cancel()
                        c.resume(returning: nil)
                    }
                default:
                    break
                }
            }
            q.asyncAfter(deadline: .now() + timeout) {
                if once.fire() {
                    conn.cancel()
                    c.resume(returning: nil)
                }
            }
            conn.start(queue: q)
        }
    }

    static func quality() async -> [WifiRow] {
        let n = 10
        var s: [Double] = []
        var lost = 0
        for _ in 0..<n {
            if let v = await tcp("1.1.1.1", 443, timeout: 2) { s.append(v) } else { lost += 1 }
            try? await Task.sleep(nanoseconds: 120_000_000)
        }
        let lossRow = WifiRow(key: "Paket kaybı", value: String(format: "%%%.0f (%d/%d deneme başarısız)", Double(lost) / Double(n) * 100, lost, n))
        guard !s.isEmpty else {
            return [
                WifiRow(key: "Gecikme", value: "veri yok (1.1.1.1:443'e bağlanılamadı)"),
                WifiRow(key: "Jitter", value: "veri yok"),
                lossRow
            ]
        }
        let avg = s.reduce(0, +) / Double(s.count)
        var jit = 0.0
        if s.count > 1 {
            var sum = 0.0
            for i in 1..<s.count { sum += abs(s[i] - s[i - 1]) }
            jit = sum / Double(s.count - 1)
        }
        return [
            WifiRow(key: "Gecikme (ort / min / maks)", value: String(format: "%.0f / %.0f / %.0f ms", avg, s.min() ?? 0, s.max() ?? 0)),
            WifiRow(key: "Jitter (hesaplandı)", value: String(format: "%.1f ms", jit)),
            lossRow,
            WifiRow(key: "Yöntem", value: "ICMP yok; TCP bağlantı süresi ölçüldü, aktif ağ üzerinden.")
        ]
    }

    // MARK: Hız
    static func speed() async -> [WifiRow] {
        var rows: [WifiRow] = []
        if let u = URL(string: "https://speed.cloudflare.com/__down?bytes=10000000") {
            var r = URLRequest(url: u)
            r.timeoutInterval = 25
            r.cachePolicy = .reloadIgnoringLocalCacheData
            let t0 = Date()
            do {
                let (d, _) = try await URLSession.shared.data(for: r)
                let sec = max(Date().timeIntervalSince(t0), 0.001)
                let mbps = Double(d.count) * 8 / sec / 1_000_000
                rows.append(WifiRow(key: "İndirme", value: String(format: "%.1f Mbps (%.1f MB, %.1f sn)", mbps, Double(d.count) / 1_000_000, sec)))
            } catch {
                rows.append(WifiRow(key: "İndirme", value: "veri yok (\(error.localizedDescription))"))
            }
        }
        if let u = URL(string: "https://speed.cloudflare.com/__up") {
            var r = URLRequest(url: u)
            r.httpMethod = "POST"
            r.timeoutInterval = 25
            r.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            let body = Data(count: 4_000_000)
            let t0 = Date()
            do {
                _ = try await URLSession.shared.upload(for: r, from: body)
                let sec = max(Date().timeIntervalSince(t0), 0.001)
                let mbps = Double(body.count) * 8 / sec / 1_000_000
                rows.append(WifiRow(key: "Yükleme", value: String(format: "%.1f Mbps (%.1f MB, %.1f sn)", mbps, Double(body.count) / 1_000_000, sec)))
            } catch {
                rows.append(WifiRow(key: "Yükleme", value: "veri yok (\(error.localizedDescription))"))
            }
        }
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        rows.append(WifiRow(key: "Ölçüm zamanı", value: f.string(from: Date())))
        rows.append(WifiRow(key: "Not", value: "Cloudflare uç noktası, bağlantı kurulumu dahil, tek akış. Yaklaşık 14 MB veri kullanır."))
        return rows
    }

    // MARK: Bonjour ve yerel ağ izni
    static func bonjour() async -> [WifiRow] {
        let types = ["_http._tcp", "_airplay._tcp", "_ipp._tcp", "_smb._tcp", "_googlecast._tcp", "_hap._tcp", "_companion-link._tcp", "_spotify-connect._tcp"]
        let box = WFBox()
        let q = DispatchQueue(label: "wf.bonjour")
        var browsers: [NWBrowser] = []
        for t in types {
            let b = NWBrowser(for: .bonjour(type: t, domain: nil), using: NWParameters())
            b.stateUpdateHandler = { st in
                switch st {
                case .waiting(let e), .failed(let e):
                    box.fail("\(e)")
                default:
                    break
                }
            }
            b.browseResultsChangedHandler = { results, _ in
                for r in results {
                    if case let .service(name, type, _, _) = r.endpoint {
                        box.add("\(name) (\(type))")
                    }
                }
            }
            b.start(queue: q)
            browsers.append(b)
        }
        try? await Task.sleep(nanoseconds: 4_000_000_000)
        for b in browsers { b.cancel() }
        let snap = box.snapshot()
        let list = snap.0.sorted()
        var rows: [WifiRow] = []
        if snap.1 {
            rows.append(WifiRow(key: "Yerel ağ izni (çıkarım)", value: "Verilmemiş/reddedilmiş (PolicyDenied)"))
        } else if !list.isEmpty {
            rows.append(WifiRow(key: "Yerel ağ izni (çıkarım)", value: "Verilmiş (cihaz bulundu)"))
        } else if !snap.2.isEmpty {
            rows.append(WifiRow(key: "Yerel ağ izni (çıkarım)", value: "Belirsiz (tarama hatası: \(snap.2.first ?? ""))"))
        } else {
            rows.append(WifiRow(key: "Yerel ağ izni (çıkarım)", value: "Belirsiz (4 sn'de cihaz bulunamadı)"))
        }
        if list.isEmpty {
            rows.append(WifiRow(key: "Bonjour cihazları", value: "veri yok (hiç servis bulunamadı)"))
        } else {
            rows.append(WifiRow(key: "Bonjour servis sayısı", value: "\(list.count)"))
            rows.append(WifiRow(key: "Servisler", value: list.prefix(15).joined(separator: "\n")))
        }
        return rows
    }
}
