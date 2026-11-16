import SwiftUI
import Network
import NetworkExtension
import CoreLocation

struct WifiRow: Identifiable {
    let id = UUID()
    let key: String
    let value: String
}

struct WifiSection: Identifiable {
    let id = UUID()
    let title: String
    let rows: [WifiRow]
}

private struct IPWho: Decodable {
    struct Conn: Decodable { let asn: Int?; let org: String?; let isp: String?; let domain: String? }
    struct TZ: Decodable { let id: String?; let utc: String? }
    let success: Bool?
    let ip: String?
    let type: String?
    let continent: String?
    let country: String?
    let region: String?
    let city: String?
    let postal: String?
    let latitude: Double?
    let longitude: Double?
    let connection: Conn?
    let timezone: TZ?
}

private struct Iface {
    let name: String
    let ip: String
    let mask: String?
    let isV6: Bool
}

@MainActor
final class WifiInfoModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var sections: [WifiSection] = []
    @Published var loading = false
    @Published var speedBusy = false

    private var speedRows: [WifiRow] = []
    private var lastSig: String?
    private var changeCount = 0
    private var lastChange: Date?

    private let monitor = NWPathMonitor()
    private let lm = CLLocationManager()

    override init() {
        super.init()
        lm.delegate = self
        monitor.pathUpdateHandler = { [weak self] (p: Network.NWPath) in
            Task { @MainActor in self?.pathChanged(p) }
        }
        monitor.start(queue: DispatchQueue(label: "wifi.info.monitor"))
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {}

    // MARK: Ağ değişimi
    private func gatewayList(_ p: Network.NWPath) -> [String] {
        var out: [String] = []
        for ep in p.gateways {
            var s = "\(ep)"
            if let r = s.range(of: "%") { s = String(s[..<r.lowerBound]) }
            if s.hasSuffix(":0") { s.removeLast(2) }
            if !s.isEmpty && !out.contains(s) { out.append(s) }
        }
        return out
    }

    private func typeName(_ t: NWInterface.InterfaceType) -> String {
        switch t {
        case .wifi: return "Wi-Fi"
        case .cellular: return "Hücresel"
        case .wiredEthernet: return "Ethernet"
        case .loopback: return "Loopback"
        default: return "Diğer"
        }
    }

    private func pathChanged(_ p: Network.NWPath) {
        let sig = "\(p.status)|" + p.availableInterfaces.map { $0.name }.joined(separator: ",") + "|" + gatewayList(p).joined(separator: ",")
        guard let old = lastSig else { lastSig = sig; return }
        if old == sig { return }
        lastSig = sig
        changeCount += 1
        lastChange = Date()
        if !loading { Task { await refresh() } }
    }

    // MARK: Yenile
    func refresh(askLocation: Bool = false) async {
        if loading { return }
        loading = true
        if askLocation && lm.authorizationStatus == .notDetermined {
            lm.requestWhenInUseAuthorization()
            try? await Task.sleep(nanoseconds: 1_500_000_000)
        }
        async let qual = WFNet.quality()
        async let dns = WFNet.dnsRows()
        async let cap = WFNet.captive()
        async let bon = WFNet.bonjour()
        try? await Task.sleep(nanoseconds: 300_000_000)
        let path = monitor.currentPath
        var out: [WifiSection] = []
        out.append(connectionSection())
        out.append(await hotspotSection())
        out.append(localSection())
        let dnsRows = [WifiRow(key: "DNS desteği", value: path.supportsDNS ? "Evet" : "Hayır")] + (await dns)
        out.append(WifiSection(title: "DNS", rows: dnsRows))
        out.append(WifiSection(title: "Proxy", rows: WFNet.proxyRows()))
        out.append(WifiSection(title: "İnternet erişimi", rows: await cap))
        out.append(WifiSection(title: "Kalite (TCP, 1.1.1.1:443)", rows: await qual))
        if !speedRows.isEmpty { out.append(WifiSection(title: "Hız testi", rows: speedRows)) }
        out.append(WifiSection(title: "Bonjour / yerel ağ", rows: await bon))
        out.append(changeSection())
        out.append(await publicSection())
        sections = out
        loading = false
    }

    func runSpeed() async {
        if speedBusy { return }
        speedBusy = true
        speedRows = await WFNet.speed()
        sections.removeAll { $0.title == "Hız testi" }
        let idx = (sections.firstIndex { $0.title.hasPrefix("Kalite") } ?? (sections.count - 1)) + 1
        sections.insert(WifiSection(title: "Hız testi", rows: speedRows), at: max(0, min(idx, sections.count)))
        speedBusy = false
    }

    var reportText: String {
        sections.map { s in
            s.title + "\n" + s.rows.map { "  \($0.key): \($0.value)" }.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    // MARK: Bağlantı
    private func connectionSection() -> WifiSection {
        let p = monitor.currentPath
        var types: [String] = []
        if p.usesInterfaceType(.wifi) { types.append("Wi-Fi") }
        if p.usesInterfaceType(.cellular) { types.append("Hücresel") }
        if p.usesInterfaceType(.wiredEthernet) { types.append("Ethernet") }
        if p.usesInterfaceType(.other) { types.append("Diğer/VPN") }
        let vpn = interfaces().contains { !$0.isV6 && ($0.name.hasPrefix("utun") || $0.name.hasPrefix("ipsec") || $0.name.hasPrefix("ppp")) }
        let ifl = p.availableInterfaces.map { "\($0.name) (\(typeName($0.type)))" }
        return WifiSection(title: "Bağlantı", rows: [
            WifiRow(key: "Durum", value: p.status == .satisfied ? "Bağlı" : "Bağlantı yok"),
            WifiRow(key: "Wi-Fi bağlantı durumu", value: p.usesInterfaceType(.wifi) ? "Wi-Fi üzerinden bağlı" : "Wi-Fi kullanılmıyor"),
            WifiRow(key: "Tür", value: types.isEmpty ? "-" : types.joined(separator: ", ")),
            WifiRow(key: "Kullanılabilir arayüzler", value: ifl.isEmpty ? "-" : ifl.joined(separator: "\n")),
            WifiRow(key: "Pahalı (hotspot/hücresel)", value: p.isExpensive ? "Evet" : "Hayır"),
            WifiRow(key: "Düşük veri modu", value: p.isConstrained ? "Evet" : "Hayır"),
            WifiRow(key: "IPv4 / IPv6", value: "\(p.supportsIPv4 ? "Evet" : "Hayır") / \(p.supportsIPv6 ? "Evet" : "Hayır")"),
            WifiRow(key: "VPN izi", value: vpn ? "Olası (tünel arayüzü var)" : "Görünmüyor")
        ])
    }

    // MARK: SSID / BSSID
    private func hotspotSection() async -> WifiSection {
        let net: NEHotspotNetwork? = await withCheckedContinuation { c in
            NEHotspotNetwork.fetchCurrent { c.resume(returning: $0) }
        }
        guard let n = net else {
            return WifiSection(title: "Wi-Fi ağı", rows: [
                WifiRow(key: "SSID / BSSID", value: "Alınamadı. 'Access WiFi Information' yetkisi ve konum izni gerekir; yetkisiz yan yüklemede (LiveContainer) iOS bunu vermez.")
            ])
        }
        var sec = "Bilinmiyor"
        switch n.securityType.rawValue {
        case 0: sec = "Açık (şifresiz)"
        case 1: sec = "WEP (çok zayıf)"
        case 2: sec = "WPA/WPA2/WPA3 Kişisel"
        case 3: sec = "Kurumsal (802.1X)"
        default: break
        }
        return WifiSection(title: "Wi-Fi ağı", rows: [
            WifiRow(key: "SSID", value: n.ssid),
            WifiRow(key: "BSSID (router MAC)", value: n.bssid),
            WifiRow(key: "Güvenlik", value: sec),
            WifiRow(key: "Sinyal", value: "%\(Int(n.signalStrength * 100))")
        ])
    }

    // MARK: Yerel ağ
    private func localSection() -> WifiSection {
        var rows: [WifiRow] = []
        let ifs = interfaces()
        let gws = gatewayList(monitor.currentPath)
        if let wifi = ifs.first(where: { $0.name == "en0" && !$0.isV6 }) {
            rows.append(WifiRow(key: "Wi-Fi IPv4 (en0)", value: wifi.ip))
            if let mask = wifi.mask, let ip32 = ipv4(wifi.ip), let m32 = ipv4(mask), m32 != 0 {
                let prefix = m32.nonzeroBitCount
                let net = ip32 & m32
                let bcast = net | ~m32
                let hosts = prefix >= 31 ? 0 : (1 << (32 - prefix)) - 2
                rows.append(WifiRow(key: "Alt ağ maskesi", value: "\(mask)  (/\(prefix))"))
                rows.append(WifiRow(key: "CIDR (hesaplandı)", value: "\(str(net))/\(prefix)"))
                rows.append(WifiRow(key: "Ağ adresi", value: str(net)))
                rows.append(WifiRow(key: "Broadcast", value: str(bcast)))
                rows.append(WifiRow(key: "Kullanılabilir cihaz", value: "\(hosts)"))
                if gws.isEmpty {
                    rows.append(WifiRow(key: "Varsayılan ağ geçidi", value: "\(str(net + 1)) (tahmini, hesaplandı)"))
                }
            }
            rows.append(WifiRow(key: "IP sınıfı", value: ipClass(wifi.ip)))
        } else {
            rows.append(WifiRow(key: "Wi-Fi IPv4", value: "Yok (Wi-Fi bağlı değil)"))
        }
        if !gws.isEmpty {
            rows.append(WifiRow(key: "Varsayılan ağ geçidi", value: gws.joined(separator: ", ")))
        }
        rows.append(contentsOf: WFNet.ifaceRows("en0"))
        if let cell = ifs.first(where: { $0.name.hasPrefix("pdp_ip") && !$0.isV6 }) {
            rows.append(WifiRow(key: "Hücresel IP", value: cell.ip))
        }
        return WifiSection(title: "Yerel ağ", rows: rows)
    }

    // MARK: Değişim
    private func changeSection() -> WifiSection {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return WifiSection(title: "Ağ değişimi", rows: [
            WifiRow(key: "Değişim algılama", value: "Açık (NWPathMonitor)"),
            WifiRow(key: "Bu oturumda değişim", value: "\(changeCount)"),
            WifiRow(key: "Son değişim", value: lastChange.map { f.string(from: $0) } ?? "yok")
        ])
    }

    // MARK: Genel IP / OSINT
    private func publicSection() async -> WifiSection {
        guard let url = URL(string: "https://ipwho.is/") else {
            return WifiSection(title: "Genel IP (OSINT)", rows: [])
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        let t0 = Date()
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            let d = try JSONDecoder().decode(IPWho.self, from: data)
            if d.success == false {
                return WifiSection(title: "Genel IP (OSINT)", rows: [WifiRow(key: "Hata", value: "Servis sonuç döndürmedi")])
            }
            var rows: [WifiRow] = []
            func add(_ k: String, _ v: String?) {
                if let v = v, !v.isEmpty { rows.append(WifiRow(key: k, value: v)) }
            }
            add("Genel IP", d.ip)
            add("Tür", d.type)
            add("ISP", d.connection?.isp)
            add("Kuruluş", d.connection?.org)
            if let asn = d.connection?.asn { add("ASN", "AS\(asn)") }
            add("Alan adı", d.connection?.domain)
            add("Ülke", d.country)
            add("Bölge", d.region)
            add("Şehir", d.city)
            add("Posta kodu", d.postal)
            if let la = d.latitude, let lo = d.longitude {
                add("Konum (yaklaşık)", String(format: "%.3f, %.3f", la, lo))
            }
            add("Saat dilimi", d.timezone?.id)
            add("UTC farkı", d.timezone?.utc)
            add("HTTP gecikme", "\(ms) ms")
            add("Not", "Konum ISP seviyesindedir, ev adresi değildir. VPN açıksa VPN'in bilgisi görünür.")
            return WifiSection(title: "Genel IP (OSINT)", rows: rows)
        } catch {
            return WifiSection(title: "Genel IP (OSINT)", rows: [
                WifiRow(key: "Hata", value: error.localizedDescription)
            ])
        }
    }

    // MARK: Yardımcılar
    private func interfaces() -> [Iface] {
        var result: [Iface] = []
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }
        var ptr = first
        while true {
            let ifa = ptr.pointee
            if let addr = ifa.ifa_addr, (ifa.ifa_flags & UInt32(IFF_UP)) != 0 {
                let fam = Int32(addr.pointee.sa_family)
                if fam == AF_INET || fam == AF_INET6 {
                    let name = String(cString: ifa.ifa_name)
                    if name != "lo0" {
                        let ip = numeric(addr)
                        let mask = ifa.ifa_netmask.map { numeric($0) }
                        result.append(Iface(name: name, ip: ip, mask: mask, isV6: fam == AF_INET6))
                    }
                }
            }
            guard let next = ifa.ifa_next else { break }
            ptr = next
        }
        return result
    }

    private func numeric(_ sa: UnsafePointer<sockaddr>) -> String {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
        return String(cString: host)
    }

    private func ipv4(_ s: String) -> UInt32? {
        let p = s.split(separator: ".").compactMap { UInt32($0) }
        guard p.count == 4, p.allSatisfy({ $0 <= 255 }) else { return nil }
        return (p[0] << 24) | (p[1] << 16) | (p[2] << 8) | p[3]
    }

    private func str(_ v: UInt32) -> String {
        "\((v >> 24) & 255).\((v >> 16) & 255).\((v >> 8) & 255).\(v & 255)"
    }

    private func ipClass(_ s: String) -> String {
        let p = s.split(separator: ".").compactMap { Int($0) }
        guard p.count == 4 else { return "-" }
        if p[0] == 10 { return "Özel (10.0.0.0/8)" }
        if p[0] == 172 && (16...31).contains(p[1]) { return "Özel (172.16.0.0/12)" }
        if p[0] == 192 && p[1] == 168 { return "Özel (192.168.0.0/16)" }
        if p[0] == 100 && (64...127).contains(p[1]) { return "CGNAT (100.64.0.0/10)" }
        if p[0] == 169 && p[1] == 254 { return "Link-local (DHCP alınamadı)" }
        return "Genel IP"
    }
}

struct WFWifiView: View {
    @StateObject private var model = WifiInfoModel()
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    Button { Haptics.light(); Task { await model.refresh() } } label: {
                        Label("Yenile", systemImage: "arrow.clockwise")
                    }.buttonStyle(.borderedProminent).tint(accent)
                    Button { Haptics.light(); Task { await model.refresh(askLocation: true) } } label: {
                        Label("SSID dene", systemImage: "wifi")
                    }.buttonStyle(.bordered)
                    Button { Haptics.light(); Task { await model.runSpeed() } } label: {
                        Label(model.speedBusy ? "Ölçülüyor" : "Hız testi", systemImage: "speedometer")
                    }.buttonStyle(.bordered).disabled(model.speedBusy)
                    if !model.sections.isEmpty {
                        ShareButton(item: model.reportText) { Label("Paylaş", systemImage: "square.and.arrow.up") }
                            .buttonStyle(.bordered)
                    }
                }
            }
            .font(.footnote)
            if model.loading || model.speedBusy { ProgressView() }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(model.sections) { sec in
                        ATCard(title: sec.title, accent: accent) {
                            ForEach(sec.rows) { row in ATRow(key: row.key, value: row.value) }
                        }
                    }
                }
            }
        }
        .task { await model.refresh() }
    }
}
