// DARK_IP v27.0 - Swift / SwiftUI portu (tek dosya)
// Swift 5 dil modu, iOS 15+. Yalnızca sahibi olduğunuz / yetkili olduğunuz sistemlerde kullanın.
import SwiftUI
import Foundation
import Network
import Security
import CryptoKit
import Darwin

let NONE = "NONE"
let PROXY_NA = "veri yok (proxy modunda kullanılamaz)"
var PROXY_ACTIVE = false
func r2(_ x: Double) -> Double { (x * 100).rounded() / 100 }
func nd(_ d: Double?) -> String { d == nil ? NONE : "\(d!)" }

// MARK: - Konsol
enum LK { case section, kv, plain, header, yellow, green, red }
struct Line: Identifiable {
    let id = UUID()
    var key: String? = nil
    var text: String
    var kind: LK
    var indent = 0
}

final class Console: ObservableObject {
    static let shared = Console()
    @Published var lines: [Line] = []
    private var pending: [Line] = []
    private let lock = NSLock()
    private var scheduled = false
    func add(_ l: Line) {
        lock.lock(); pending.append(l)
        let need = !scheduled; scheduled = true
        lock.unlock()
        if need { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.flush() } }
    }
    func flush() {
        lock.lock(); let p = pending; pending = []; scheduled = false; lock.unlock()
        lines.append(contentsOf: p)
    }
    func clear() { lock.lock(); pending = []; scheduled = false; lock.unlock(); lines = [] }
    var plainText: String {
        lines.map { ($0.key != nil ? String(repeating: " ", count: $0.indent) + $0.key! + ": " : "") + $0.text }.joined(separator: "\n")
    }
}

var DEBUG_MODE = false
func emit(_ t: String, _ k: LK = .plain) { Console.shared.add(Line(text: t, kind: k)) }
func logDebug(_ m: String) {
    if DEBUG_MODE {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        emit("[DEBUG \(f.string(from: Date()))] \(m)", .yellow)
    }
}
func printSection(_ title: String) {
    let bar = String(repeating: "=", count: 50)
    emit(""); emit(bar, .red); emit("  " + title.uppercased(), .red); emit(bar, .red)
}
func fmtVal(_ v: Any?) -> String {
    guard let v = v else { return NONE }
    if let a = v as? [Any] { return a.isEmpty ? NONE : a.map { "\($0)" }.joined(separator: ", ") }
    let s = "\(v)"
    return s.trimmingCharacters(in: .whitespaces).isEmpty ? NONE : s
}
func printKV(_ key: String, _ value: Any?, _ indent: Int = 0) {
    Console.shared.add(Line(key: key, text: fmtVal(value), kind: .kv, indent: indent))
}
func printListLimited(_ key: String, _ items: [String], limit: Int = 15, indent: Int = 0) {
    if items.isEmpty { printKV(key, NONE, indent); return }
    emit(String(repeating: " ", count: indent) + "\(key) (\(items.count) adet):", .header)
    for it in items.prefix(limit) { emit(String(repeating: " ", count: indent + 2) + "- \(it)") }
    if items.count > limit { emit(String(repeating: " ", count: indent + 2) + "... ve \(items.count - limit) adet daha") }
}
func pyBool(_ b: Bool) -> String { b ? "True" : "False" }

// MARK: - Sabitler
let USER_AGENTS = [
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36",
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15",
    "Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0"]
func randomUA() -> String { USER_AGENTS.randomElement()! }

let KNOWN_ANYCAST: Set<String> = ["8.8.8.8", "8.8.4.4", "1.1.1.1", "1.0.0.1", "9.9.9.9", "149.112.112.112",
    "208.67.222.222", "208.67.220.220", "76.76.21.21", "94.140.14.14", "2606:4700:4700::1111", "2606:4700:4700::1001",
    "2001:4860:4860::8888", "2001:4860:4860::8844", "2620:fe::fe", "2620:119:35::35"]
let ANYCAST_ASNS: Set<Int> = [13335, 15169, 20940, 16625, 54113, 19281, 36692, 396982, 8075, 13414, 209242]

let COUNTRY_CAPITALS: [String: String] = [
    "TR": "Ankara", "US": "Washington, D.C.", "GB": "Londra", "DE": "Berlin", "FR": "Paris", "NL": "Amsterdam",
    "RU": "Moskova", "CN": "Pekin", "JP": "Tokyo", "AZ": "Bakü", "IT": "Roma", "ES": "Madrid", "GR": "Atina",
    "BG": "Sofya", "IR": "Tahran", "UA": "Kyiv", "PL": "Varşova", "RO": "Bükreş", "SE": "Stokholm", "CH": "Bern",
    "CA": "Ottawa", "AT": "Viyana", "BE": "Brüksel", "DK": "Kopenhag", "NO": "Oslo", "FI": "Helsinki", "IE": "Dublin",
    "PT": "Lizbon", "CZ": "Prag", "HU": "Budapeşte", "SK": "Bratislava", "RS": "Belgrad", "HR": "Zagreb",
    "LT": "Vilnius", "LV": "Riga", "EE": "Tallinn", "MD": "Kişinev", "BY": "Minsk", "GE": "Tiflis", "AM": "Erivan",
    "KZ": "Astana", "UZ": "Taşkent", "IN": "Yeni Delhi", "PK": "İslamabad", "AE": "Abu Dabi", "SA": "Riyad",
    "IL": "Kudüs", "IQ": "Bağdat", "SY": "Şam", "KR": "Seul", "SG": "Singapur", "HK": "Hong Kong", "TW": "Taipei",
    "TH": "Bangkok", "VN": "Hanoi", "ID": "Cakarta", "MY": "Kuala Lumpur", "PH": "Manila", "AU": "Canberra",
    "NZ": "Wellington", "BR": "Brasilia", "AR": "Buenos Aires", "MX": "Meksiko", "CL": "Santiago", "CO": "Bogota",
    "ZA": "Pretoria", "EG": "Kahire", "NG": "Abuja", "KE": "Nairobi", "MA": "Rabat", "DZ": "Cezayir",
    "LU": "Lüksemburg", "IS": "Reykjavik", "CY": "Lefkoşa", "MT": "Valletta", "AL": "Tiran", "MK": "Üsküp",
    "BA": "Saraybosna", "SI": "Ljubljana", "ME": "Podgorica"]

let CONTINENT_MAP: [String: (String, String)] = [
    "TR": ("Asya / Avrupa", "AS/EU"), "US": ("Kuzey Amerika", "NA"), "GB": ("Avrupa", "EU"), "DE": ("Avrupa", "EU"),
    "FR": ("Avrupa", "EU"), "NL": ("Avrupa", "EU"), "RU": ("Avrupa / Asya", "EU/AS"), "CN": ("Asya", "AS"),
    "JP": ("Asya", "AS"), "AZ": ("Asya", "AS"), "IT": ("Avrupa", "EU"), "ES": ("Avrupa", "EU"),
    "CA": ("Kuzey Amerika", "NA"), "MX": ("Kuzey Amerika", "NA"), "BR": ("Güney Amerika", "SA"),
    "AR": ("Güney Amerika", "SA"), "CL": ("Güney Amerika", "SA"), "CO": ("Güney Amerika", "SA"),
    "IN": ("Asya", "AS"), "KR": ("Asya", "AS"), "SG": ("Asya", "AS"), "HK": ("Asya", "AS"),
    "AU": ("Okyanusya", "OC"), "NZ": ("Okyanusya", "OC"), "ZA": ("Afrika", "AF"), "EG": ("Afrika", "AF"),
    "NG": ("Afrika", "AF"), "KE": ("Afrika", "AF"), "SE": ("Avrupa", "EU"), "CH": ("Avrupa", "EU"),
    "PL": ("Avrupa", "EU"), "RO": ("Avrupa", "EU"), "UA": ("Avrupa", "EU"), "GR": ("Avrupa", "EU"),
    "BG": ("Avrupa", "EU"), "IR": ("Asya", "AS"), "AE": ("Asya", "AS"), "SA": ("Asya", "AS")]

let COMMON_SERVICES: [Int: String] = [
    21: "FTP", 22: "SSH", 23: "TELNET", 25: "SMTP", 53: "DNS", 80: "HTTP", 110: "POP3", 143: "IMAP", 443: "HTTPS",
    465: "SMTPS", 587: "SUBMISSION", 993: "IMAPS", 995: "POP3S", 1433: "MSSQL", 1521: "ORACLE", 2082: "CPANEL",
    2083: "CPANEL-SSL", 3306: "MYSQL", 3389: "RDP", 5432: "POSTGRESQL", 5900: "VNC", 6379: "REDIS",
    8080: "HTTP-ALT", 8443: "HTTPS-ALT", 9200: "ELASTIC", 27017: "MONGODB", 69: "TFTP-TCP", 111: "RPCBIND",
    135: "MSRPC", 139: "NETBIOS-SSN", 389: "LDAP", 445: "SMB", 636: "LDAPS", 873: "RSYNC", 1080: "SOCKS",
    1723: "PPTP", 1883: "MQTT", 2049: "NFS", 2086: "WHM", 2087: "WHM-SSL", 2095: "WEBMAIL", 2096: "WEBMAIL-SSL",
    2375: "DOCKER-API", 2376: "DOCKER-TLS", 3000: "NODE/GRAFANA", 3128: "SQUID-PROXY", 4443: "HTTPS-ALT2",
    5000: "FLASK/UPNP", 5060: "SIP", 5433: "POSTGRES-ALT", 5601: "KIBANA", 5672: "AMQP", 5984: "COUCHDB",
    5985: "WINRM", 5986: "WINRM-SSL", 6443: "KUBE-API", 7001: "WEBLOGIC", 7547: "TR-069", 8000: "HTTP-ALT3",
    8008: "HTTP-ALT4", 8081: "HTTP-ALT5", 8086: "INFLUXDB", 8181: "HTTP-ALT6", 8291: "MIKROTIK", 8883: "MQTTS",
    8888: "HTTP-ALT7", 9000: "PORTAINER/PHP-FPM", 9090: "WEBUI/PROMETHEUS", 9092: "KAFKA", 9443: "HTTPS-ALT3",
    10000: "WEBMIN", 10250: "KUBELET", 11211: "MEMCACHED", 15672: "RABBITMQ-MGMT"]

let HTTP_PROBE_PORTS: Set<Int> = [80, 8080, 2082, 2086, 2095, 3000, 5000, 5601, 8000, 8008, 8081, 8086, 8181,
                                  8888, 9000, 9090, 9200, 10000, 15672, 2375, 5984]
let SSL_PROBE_PORTS: Set<Int> = [443, 8443, 2083, 2087, 2096, 4443, 6443, 9443, 2376]
let WEB_SSL_PORTS: Set<Int> = [443, 8443, 2083, 2087, 2096, 4443, 6443, 9443]
let WEB_PORTS = HTTP_PROBE_PORTS.union(SSL_PROBE_PORTS)

let RISKY_PORTS: [Int: (String, String)] = [
    21: ("Orta", "FTP şifresiz aktarım kullanır"), 23: ("Yüksek", "Telnet şifresiz uzaktan erişim sunar"),
    111: ("Orta", "RPCBIND internete açık olmamalı"), 135: ("Yüksek", "MSRPC internete açık olmamalı"),
    139: ("Yüksek", "NetBIOS internete açık olmamalı"), 445: ("Yüksek", "SMB internete açık olmamalı"),
    1433: ("Orta", "MSSQL veritabanı internete açık"), 1521: ("Orta", "Oracle veritabanı internete açık"),
    1723: ("Orta", "PPTP eski ve zayıf VPN protokolü"), 1883: ("Orta", "MQTT şifresiz olabilir"),
    2049: ("Yüksek", "NFS internete açık olmamalı"), 2375: ("Kritik", "Docker API şifresiz erişim riski"),
    3306: ("Orta", "MySQL veritabanı internete açık"), 3389: ("Yüksek", "RDP internete açık"),
    5432: ("Orta", "PostgreSQL veritabanı internete açık"), 5900: ("Yüksek", "VNC uzaktan masaüstü açık"),
    5984: ("Orta", "CouchDB internete açık"), 5985: ("Yüksek", "WinRM internete açık"),
    6379: ("Yüksek", "Redis; kimlik doğrulama yoksa kritik risk"), 7547: ("Yüksek", "TR-069 yönetim arayüzü açık"),
    8291: ("Yüksek", "MikroTik Winbox açık"), 9200: ("Yüksek", "Elasticsearch internete açık"),
    10250: ("Yüksek", "Kubelet API açık"), 11211: ("Yüksek", "Memcached internete açık (amplifikasyon riski)"),
    27017: ("Yüksek", "MongoDB internete açık")]

let DNSBL_ZONES_V4 = ["zen.spamhaus.org", "bl.spamcop.net", "b.barracudacentral.org", "dnsbl.dronebl.org",
                      "psbl.surriel.com", "all.s5h.net", "dnsbl-1.uceprotect.net"]
let DNSBL_ZONES_V6 = ["zen.spamhaus.org", "all.s5h.net"]
let DKIM_SELECTORS = ["default", "google", "selector1", "selector2", "k1", "k2", "mail", "s1", "s2", "dkim", "smtp", "mandrill"]
let DNS_RCODES: [Int: String] = [0: "NOERROR", 1: "FORMERR", 2: "SERVFAIL", 3: "NXDOMAIN", 4: "NOTIMP", 5: "REFUSED"]
let DNS_TYPE_NUM: [String: Int] = ["A": 1, "NS": 2, "CNAME": 5, "SOA": 6, "PTR": 12, "MX": 15, "TXT": 16,
                                   "AAAA": 28, "DS": 43, "DNSKEY": 48, "CAA": 257]
let DOH_ENDPOINTS = ["https://cloudflare-dns.com/dns-query", "https://dns.google/resolve"]
let DER_OID_NAMES: [String: String] = ["2.5.4.3": "commonName", "2.5.4.10": "organizationName",
    "2.5.4.11": "organizationalUnitName", "2.5.4.6": "countryName", "2.5.4.7": "localityName", "2.5.4.8": "stateOrProvinceName"]

let TECH_SIGNATURES: [(String, String, String)] = [
    ("WordPress", "body", #"wp-content|wp-includes"#), ("Joomla", "body", #"/media/jui/|Joomla!"#),
    ("Drupal", "body", #"Drupal\.settings|/sites/default/files"#), ("Next.js", "body", #"/_next/static"#),
    ("React", "body", #"data-reactroot|__REACT"#), ("Angular", "body", #"ng-version"#),
    ("Vue.js", "body", #"data-v-[0-9a-f]{6,}|__vue__"#), ("jQuery", "body", #"jquery[.\-]?[\d.]*(min)?\.js"#),
    ("Bootstrap", "body", #"bootstrap(\.min)?\.(css|js)"#), ("Shopify", "body", #"cdn\.shopify\.com"#),
    ("Wix", "body", #"static\.wixstatic\.com"#), ("cPanel", "body", #"cPanel|cpsess"#), ("Plesk", "body", #"Plesk"#),
    ("phpMyAdmin", "body", #"phpMyAdmin"#), ("Grafana", "body", #"grafana-app|Grafana"#),
    ("Kibana", "body", #"kbn-injected-metadata|Kibana"#), ("Laravel", "cookie", #"laravel_session"#),
    ("PHP", "cookie", #"PHPSESSID"#), ("Java (JSP/Servlet)", "cookie", #"JSESSIONID"#),
    ("ASP.NET", "cookie", #"ASP\.NET_SessionId"#), ("Django", "cookie", #"csrftoken"#),
    ("Nginx", "header:server", #"nginx"#), ("Apache", "header:server", #"apache"#),
    ("Microsoft-IIS", "header:server", #"\biis\b|microsoft-iis"#), ("LiteSpeed", "header:server", #"litespeed"#),
    ("Caddy", "header:server", #"caddy"#), ("OpenResty", "header:server", #"openresty"#),
    ("Express", "header:x-powered-by", #"express"#), ("PHP", "header:x-powered-by", #"php"#),
    ("ASP.NET", "header:x-aspnet-version", #"."#)]

// MARK: - API anahtarları (ortam değişkeni veya uygulama ayarı)
let KEY_NAMES = ["ABUSEIPDB_KEY", "VIRUSTOTAL_KEY", "ABUSECH_KEY", "PULSEDIVE_KEY", "GREYNOISE_KEY"]
func apiKey(_ n: String) -> String? {
    if let e = ProcessInfo.processInfo.environment[n], !e.isEmpty { return e }
    if let u = UserDefaults.standard.string(forKey: n), !u.isEmpty { return u }
    return nil
}

// MARK: - Regex yardımcıları
func rxMatches(_ p: String, _ s: String, _ o: NSRegularExpression.Options = [.caseInsensitive]) -> [[String]] {
    guard let re = try? NSRegularExpression(pattern: p, options: o) else { return [] }
    let ns = s as NSString
    return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
        (0..<m.numberOfRanges).map { let r = m.range(at: $0); return r.location == NSNotFound ? "" : ns.substring(with: r) }
    }
}
func rx1(_ p: String, _ s: String, _ o: NSRegularExpression.Options = [.caseInsensitive]) -> [String]? { rxMatches(p, s, o).first }
func rxTest(_ p: String, _ s: String, _ o: NSRegularExpression.Options = [.caseInsensitive]) -> Bool { rx1(p, s, o) != nil }
func rxSub(_ p: String, _ s: String, _ w: String) -> String {
    guard let re = try? NSRegularExpression(pattern: p) else { return s }
    return re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: w)
}
func rxSplit(_ p: String, _ s: String) -> [String] {
    guard let re = try? NSRegularExpression(pattern: p) else { return [s] }
    let ns = s as NSString; var out = [String](); var last = 0
    for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
        out.append(ns.substring(with: NSRange(location: last, length: m.range.location - last)))
        last = m.range.location + m.range.length
    }
    out.append(ns.substring(from: last)); return out
}
let ML: NSRegularExpression.Options = [.caseInsensitive, .anchorsMatchLines]

// MARK: - JSON yardımcıları
func jd(_ a: Any?) -> [String: Any] { a as? [String: Any] ?? [:] }
func ja(_ a: Any?) -> [Any] { a as? [Any] ?? [] }
func js(_ a: Any?, _ d: String = NONE) -> String {
    if let s = a as? String { return s }
    if let n = a as? NSNumber { return n.stringValue }
    return d
}
func ji(_ a: Any?) -> Int? { (a as? NSNumber)?.intValue }
func jb(_ a: Any?) -> Bool { (a as? NSNumber)?.boolValue ?? false }

// MARK: - Eşzamanlılık (ayrı thread'ler; havuz kilitlenmesi olmaz)
final class Fut<T> {
    private var val: T?
    private let g = DispatchGroup()
    init(_ f: @escaping () -> T) {
        g.enter()
        let t = Thread { self.val = f(); self.g.leave() }
        t.stackSize = 1 << 20; t.start()
    }
    func get(_ d: T) -> T { g.wait(); return val ?? d }
}
func parallelMap<T, R>(_ items: [T], workers: Int, _ f: @escaping (T) -> R) -> [R?] {
    var results = [R?](repeating: nil, count: items.count)
    let lock = NSLock(); let g = DispatchGroup(); let sem = DispatchSemaphore(value: max(1, workers))
    for (i, it) in items.enumerated() {
        sem.wait(); g.enter()
        let t = Thread { let r = f(it); lock.lock(); results[i] = r; lock.unlock(); sem.signal(); g.leave() }
        t.stackSize = 1 << 19; t.start()
    }
    g.wait(); return results
}

// MARK: - IP adres yapısı
struct IPAddr {
    let bytes: [UInt8]
    var v6: Bool { bytes.count == 16 }
    var version: Int { v6 ? 6 : 4 }
    init(bytes: [UInt8]) { self.bytes = bytes }
    init?(_ s: String) {
        let t = s.trimmingCharacters(in: .whitespaces)
        var a4 = in_addr(); var a6 = in6_addr()
        if inet_pton(AF_INET, t, &a4) == 1 { bytes = withUnsafeBytes(of: &a4) { Array($0) } }
        else if inet_pton(AF_INET6, t, &a6) == 1 { bytes = withUnsafeBytes(of: &a6) { Array($0) } }
        else { return nil }
    }
    var compressed: String {
        var buf = [CChar](repeating: 0, count: 64)
        bytes.withUnsafeBytes { p in _ = inet_ntop(v6 ? AF_INET6 : AF_INET, p.baseAddress, &buf, 64) }
        return String(cString: buf)
    }
    var exploded: String {
        if !v6 { return compressed }
        return stride(from: 0, to: 16, by: 2).map { String(format: "%02x%02x", bytes[$0], bytes[$0 + 1]) }.joined(separator: ":")
    }
    var reversePointer: String {
        if !v6 { return bytes.reversed().map { String($0) }.joined(separator: ".") + ".in-addr.arpa" }
        let nibbles = bytes.flatMap { [String($0 >> 4, radix: 16), String($0 & 0xf, radix: 16)] }
        return nibbles.reversed().joined(separator: ".") + ".ip6.arpa"
    }
    func inNet(_ cidr: String) -> Bool {
        let p = cidr.split(separator: "/")
        guard p.count == 2, let n = IPAddr(String(p[0])), let l = Int(p[1]), n.bytes.count == bytes.count else { return false }
        return prefixMatch(bytes, n.bytes, l)
    }
    func inAny(_ l: [String]) -> Bool { l.contains { inNet($0) } }
    var isPrivate: Bool {
        v6 ? inAny(["::1/128", "::/128", "::ffff:0:0/96", "64:ff9b:1::/48", "100::/64", "2001::/23", "2001:db8::/32", "2002::/16", "fc00::/7", "fe80::/10"])
           : inAny(["0.0.0.0/8", "10.0.0.0/8", "127.0.0.0/8", "169.254.0.0/16", "172.16.0.0/12", "192.0.0.0/29", "192.0.0.170/31",
                    "192.0.2.0/24", "192.168.0.0/16", "198.18.0.0/15", "198.51.100.0/24", "203.0.113.0/24", "240.0.0.0/4", "255.255.255.255/32"])
    }
    var isGlobal: Bool { !isPrivate && !(!v6 && inNet("100.64.0.0/10")) }
    var isReserved: Bool {
        v6 ? inAny(["::/8", "100::/8", "200::/7", "400::/6", "800::/5", "1000::/4", "4000::/3", "6000::/3", "8000::/3",
                    "a000::/3", "c000::/3", "e000::/4", "f000::/5", "f800::/6", "fe00::/9"]) : inNet("240.0.0.0/4")
    }
    var isLoopback: Bool { v6 ? inNet("::1/128") : inNet("127.0.0.0/8") }
    var isMulticast: Bool { v6 ? inNet("ff00::/8") : inNet("224.0.0.0/4") }
    var isLinkLocal: Bool { v6 ? inNet("fe80::/10") : inNet("169.254.0.0/16") }
    var isSiteLocal: Bool { v6 && inNet("fec0::/10") }
    var ipv4Mapped: String? { v6 && inNet("::ffff:0:0/96") ? IPAddr(bytes: Array(bytes[12..<16])).compressed : nil }
    var sixtofour: String? { v6 && inNet("2002::/16") ? IPAddr(bytes: Array(bytes[2..<6])).compressed : nil }
    var teredo: (String, String)? {
        guard v6, inNet("2001::/32") else { return nil }
        return (IPAddr(bytes: Array(bytes[4..<8])).compressed, IPAddr(bytes: bytes[12..<16].map { ~$0 }).compressed)
    }
}
func prefixMatch(_ a: [UInt8], _ b: [UInt8], _ l: Int) -> Bool {
    var rem = l
    for i in 0..<a.count {
        if rem <= 0 { break }
        let m: UInt8 = rem >= 8 ? 0xFF : UInt8(truncatingIfNeeded: 0xFF << (8 - rem))
        if a[i] & m != b[i] & m { return false }
        rem -= 8
    }
    return true
}
func maskBytes(_ len: Int, _ count: Int) -> [UInt8] {
    (0..<count).map { i in let r = len - i * 8; return r >= 8 ? 0xFF : (r <= 0 ? 0 : UInt8(truncatingIfNeeded: 0xFF << (8 - r))) }
}
func bigDecimal(_ b: [UInt8]) -> String {
    var n = b; var digits = [Character]()
    while n.contains(where: { $0 != 0 }) {
        var rem = 0
        for i in 0..<n.count { let cur = rem * 256 + Int(n[i]); n[i] = UInt8(cur / 10); rem = cur % 10 }
        digits.append(Character(String(rem)))
    }
    return digits.isEmpty ? "0" : String(digits.reversed())
}
func pow2String(_ n: Int) -> String { var b = [UInt8](repeating: 0, count: n / 8 + 1); b[0] = UInt8(1 << (n % 8)); return bigDecimal(b) }
func bigDiffPlus1(_ a: [UInt8], _ b: [UInt8]) -> String {
    var r = [UInt8](repeating: 0, count: a.count); var borrow = 0
    for i in stride(from: a.count - 1, through: 0, by: -1) {
        var v = Int(b[i]) - Int(a[i]) - borrow
        if v < 0 { v += 256; borrow = 1 } else { borrow = 0 }
        r[i] = UInt8(v)
    }
    var c = 1
    for i in stride(from: r.count - 1, through: 0, by: -1) { let v = Int(r[i]) + c; r[i] = UInt8(v & 0xff); c = v >> 8; if c == 0 { break } }
    return bigDecimal(r)
}
func ipStr4(_ v: UInt32) -> String { "\(v >> 24).\((v >> 16) & 255).\((v >> 8) & 255).\(v & 255)" }
func summarizeV4(_ s: UInt32, _ e: UInt32) -> [String] {
    var out = [String](); var cur = UInt64(s); let end = UInt64(e)
    while cur <= end {
        var size: UInt64 = cur == 0 ? (1 << 32) : (cur & (~cur &+ 1))
        while cur + size - 1 > end { size /= 2 }
        out.append("\(ipStr4(UInt32(cur)))/\(32 - Int(log2(Double(size))))"); cur += size
    }
    return out
}
func v4Int(_ o: IPAddr) -> UInt32 { o.bytes.reduce(0) { ($0 << 8) | UInt32($1) } }

func isValidIP(_ s: String?) -> Bool { guard let s = s else { return false }; return IPAddr(s) != nil }
func fmtHost(_ ip: String) -> String { ip.contains(":") ? "[\(ip)]" : ip }

struct CoreIP { var valid = false, pub = false, priv = false, reserved = false, loopback = false, multicast = false, linkLocal = false; var version = NONE }
func coreIPInfo(_ ip: String) -> CoreIP {
    guard let o = IPAddr(ip) else { return CoreIP() }
    return CoreIP(valid: true, pub: o.isGlobal, priv: o.isPrivate, reserved: o.isReserved, loopback: o.isLoopback,
                  multicast: o.isMulticast, linkLocal: o.isLinkLocal, version: "IPv\(o.version)")
}
func extendedIPInfo(_ ip: String) -> [(String, String)] {
    guard let o = IPAddr(ip) else { return [] }
    var i = [(String, String)]()
    i.append(("Sıkıştırılmış Gösterim", o.compressed)); i.append(("Genişletilmiş Gösterim", o.exploded))
    i.append(("Reverse (PTR) İşaretçisi", o.reversePointer)); i.append(("Tamsayı (Decimal) Değeri", bigDecimal(o.bytes)))
    let hx = o.bytes.map { String(format: "%02x", $0) }.joined().drop(while: { $0 == "0" })
    i.append(("Hex Değeri", "0x" + (hx.isEmpty ? "0" : String(hx))))
    if !o.v6 {
        let f = Int(o.bytes[0])
        let cls = f < 128 ? "A" : f < 192 ? "B" : f < 224 ? "C" : f < 240 ? "D (Multicast)" : "E (Deneysel)"
        i.append(("IPv4 Sınıfı (Classful)", cls))
        i.append(("İkili (Binary) Gösterim", o.bytes.map { let s = String($0, radix: 2); return String(repeating: "0", count: 8 - s.count) + s }.joined(separator: ".")))
        let special = [("CGNAT / Paylaşımlı Adres (RFC6598)", "100.64.0.0/10"), ("APIPA / Link-Local", "169.254.0.0/16"),
                       ("TEST-NET-1", "192.0.2.0/24"), ("TEST-NET-2", "198.51.100.0/24"), ("TEST-NET-3", "203.0.113.0/24"), ("Benchmark Ağı", "198.18.0.0/15")]
        for (l, n) in special where o.inNet(n) { i.append(("Özel Aralık Üyeliği", l)) }
    } else {
        let parts = o.exploded.split(separator: ":").map(String.init)
        i.append(("Ağ Öneki (/64)", parts[0..<4].joined(separator: ":") + "::/64"))
        i.append(("Arayüz Tanımlayıcı (Interface ID)", parts[4...].joined(separator: ":")))
        i.append(("EUI-64 İzi (MAC türevi olabilir)", parts[5].hasSuffix("ff") && parts[6].hasPrefix("fe") ? "Evet" : "Hayır"))
        i.append(("Global Unicast (2000::/3)", o.inNet("2000::/3") ? "Evet" : "Hayır"))
        i.append(("Unique Local (ULA, fc00::/7)", o.inNet("fc00::/7") ? "Evet" : "Hayır"))
        i.append(("Site-Local (eski)", o.isSiteLocal ? "Evet" : "Hayır"))
        if let m = o.ipv4Mapped { i.append(("IPv4-Mapped Adres", m)) }
        if let s = o.sixtofour { i.append(("6to4 Gömülü IPv4", s)) }
        if let t = o.teredo { i.append(("Teredo (Sunucu / İstemci)", "\(t.0) / \(t.1)")) }
    }
    return i
}

// MARK: - Alan adı doğrulama (IDNA/punycode dahil)
func punyEncode(_ input: String) -> String {
    let sc = input.unicodeScalars.map { Int($0.value) }
    var out = sc.filter { $0 < 128 }.map { Character(UnicodeScalar($0)!) }
    let b = out.count; var h = b
    if b > 0 { out.append("-") }
    var n = 128, delta = 0, bias = 72
    func digit(_ d: Int) -> Character { Character(UnicodeScalar(d < 26 ? d + 97 : d + 22)!) }
    func adapt(_ dl: Int, _ np: Int, _ first: Bool) -> Int {
        var d = first ? dl / 700 : dl / 2; d += d / np; var k = 0
        while d > 455 { d /= 35; k += 36 }
        return k + 36 * d / (d + 38)
    }
    while h < sc.count {
        let m = sc.filter { $0 >= n }.min()!
        delta += (m - n) * (h + 1); n = m
        for c in sc {
            if c < n { delta += 1 }
            if c == n {
                var q = delta; var k = 36
                while true {
                    let t = k <= bias ? 1 : (k >= bias + 26 ? 26 : k - bias)
                    if q < t { break }
                    out.append(digit(t + (q - t) % (36 - t))); q = (q - t) / (36 - t); k += 36
                }
                out.append(digit(q)); bias = adapt(delta, h + 1, h == b); delta = 0; h += 1
            }
        }
        delta += 1; n += 1
    }
    return String(out)
}
func toAsciiDomain(_ d: String) -> String {
    d.lowercased().split(separator: ".", omittingEmptySubsequences: false).map { l -> String in
        let s = String(l); return s.unicodeScalars.allSatisfy { $0.value < 128 } ? s : "xn--" + punyEncode(s)
    }.joined(separator: ".")
}
let DOMAIN_RE = #"^(?=.{1,253}$)(?:[a-z0-9_](?:[a-z0-9_-]{0,61}[a-z0-9_])?\.)+(?![0-9-]+$)[a-z0-9-]{2,63}$"#
func isValidDomain(_ d: String) -> Bool {
    if d.isEmpty || isValidIP(d) { return false }
    var t = d.trimmingCharacters(in: .whitespaces); while t.hasSuffix(".") { t.removeLast() }
    let a = toAsciiDomain(t)
    return !a.isEmpty && rxTest(DOMAIN_RE, a, [])
}
func normalizeTarget(_ raw: String) -> String {
    var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if t.isEmpty { return "" }
    if let r = t.range(of: "://") { t = String(t[r.upperBound...]) }
    t = t.components(separatedBy: "/")[0].components(separatedBy: "?")[0]
    if t.contains("@") { t = t.components(separatedBy: "@").last! }
    if t.hasPrefix("[") { if let e = t.firstIndex(of: "]") { t = String(t[t.index(after: t.startIndex)..<e]) } }
    else if t.filter({ $0 == ":" }).count == 1 { t = t.components(separatedBy: ":")[0] }
    t = t.trimmingCharacters(in: .whitespaces)
    while t.hasSuffix(".") { t.removeLast() }
    return t.lowercased()
}
func classifyTarget(_ raw: String) -> (String, String) {
    let t = normalizeTarget(raw)
    if t.isEmpty { return ("invalid", "") }
    if isValidIP(t) { return ("ip", t) }
    if isValidDomain(t) { return ("domain", toAsciiDomain(t)) }
    return ("invalid", t)
}

// MARK: - HTTP
struct Resp {
    var success = false, got = false
    var status: Int? = nil
    var type = "ERROR"
    var ms = 0.0
    var json: Any? = nil
    var text = ""
    var raw = Data()
    var error = NONE
    var headers: [String: String] = [:]
    var cookies: [String] = []
    var finalURL = ""
}
final class Fetcher: NSObject, URLSessionDataDelegate {
    let follow: Bool; let maxBytes: Int?; let strict: Bool
    var data = Data(); var response: HTTPURLResponse?; var error: Error?
    let sem = DispatchSemaphore(value: 0)
    init(follow: Bool, maxBytes: Int?, strict: Bool = false) { self.follow = follow; self.maxBytes = maxBytes; self.strict = strict }
    func urlSession(_ s: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if !strict, challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust, let t = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: t))
        } else { completionHandler(.performDefaultHandling, nil) }
    }
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        if follow { completionHandler(request) } else { self.response = response; completionHandler(nil) }
    }
    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        self.response = response as? HTTPURLResponse
        completionHandler(maxBytes == 0 ? .cancel : .allow)
    }
    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive d: Data) {
        data.append(d)
        if let m = maxBytes, data.count >= m { dataTask.cancel() }
    }
    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError e: Error?) { error = e; sem.signal() }
}
func splitCookies(_ s: String?) -> [String] {
    guard let s = s, !s.isEmpty else { return [] }
    return rxSplit(#",\s*(?=[^;,=\s]+=)"#, s)
}

/// Tek bir HTTP isteği. proxy verilmişse yalnızca o proxy üzerinden gider.
/// Proxy modu açıkken proxy'siz çağrılırsa istek yapılmaz (gerçek IP sızmaz).
func reqCore(_ urlStr: String, timeout: Double, method: String, payload: [String: Any]?,
             headers: [String: String], parseJSON: Bool, maxBytes: Int?, follow: Bool, web: Bool, proxy: ProxXSecim?) -> Resp {
    var r = Resp(); let t0 = Date()
    func el() -> Double { r2(Date().timeIntervalSince(t0) * 1000) }
    if PROXY_ACTIVE && proxy == nil { r.type = "NO_PROXY"; r.error = "veri yok (proxy yok)"; return r }
    guard let url = URL(string: urlStr) else { r.error = "bad url"; return r }
    let to = proxy != nil ? timeout + 4 : timeout
    logDebug("HTTP İstem -> \(urlStr)" + (proxy != nil ? " [proxy: \(proxy!.etiket)]" : ""))
    var rq = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: to)
    rq.httpMethod = method; rq.httpShouldHandleCookies = false
    var h = ["User-Agent": randomUA(), "Accept": web ? "text/html,application/xhtml+xml,*/*;q=0.8" : "application/json, text/plain, */*"]
    for (k, v) in headers { h[k] = v }
    if let p = payload, let d = try? JSONSerialization.data(withJSONObject: p) { rq.httpBody = d; h["Content-Type"] = "application/json" }
    for (k, v) in h { rq.setValue(v, forHTTPHeaderField: k) }
    let f = Fetcher(follow: follow, maxBytes: maxBytes, strict: proxy != nil && !web)
    let cfg = URLSessionConfiguration.ephemeral
    cfg.httpCookieStorage = nil; cfg.urlCache = nil; cfg.timeoutIntervalForResource = to + 2
    if let p = proxy { cfg.connectionProxyDictionary = p.sozluk }
    let ses = URLSession(configuration: cfg, delegate: f, delegateQueue: nil)
    let task = ses.dataTask(with: rq); task.resume()
    if f.sem.wait(timeout: .now() + to + 3) == .timedOut {
        task.cancel(); ses.invalidateAndCancel(); r.type = "TIMEOUT"; r.error = "TIMEOUT"; r.ms = el(); return r
    }
    ses.finishTasksAndInvalidate()
    r.ms = el()
    guard let resp = f.response else {
        if let e = f.error { r.type = (e as? URLError)?.code == .timedOut ? "TIMEOUT" : "NETWORK_ERROR"; r.error = e.localizedDescription; logDebug("URLError: \(e.localizedDescription)") }
        return r
    }
    r.got = true; r.status = resp.statusCode; r.finalURL = resp.url?.absoluteString ?? urlStr
    var d = f.data
    if let m = maxBytes, d.count > m { d = d.prefix(m) }
    r.raw = d; r.text = String(decoding: d, as: UTF8.self)
    for (k, v) in resp.allHeaderFields { r.headers["\(k)".lowercased()] = "\(v)" }
    r.cookies = splitCookies(r.headers["set-cookie"])
    if resp.statusCode >= 400 {
        r.type = resp.statusCode == 404 ? "NOT_FOUND" : resp.statusCode == 429 ? "RATE_LIMIT" : [401, 403].contains(resp.statusCode) ? "AUTH_REQUIRED" : "ERROR"
        r.error = "HTTP \(resp.statusCode)"
        if parseJSON { r.json = try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed]) }
        return r
    }
    if parseJSON {
        if let j = try? JSONSerialization.jsonObject(with: d, options: [.fragmentsAllowed]) { r.json = j; r.success = true; r.type = "SUCCESS" }
        else { r.type = "INVALID_JSON" }
    } else { r.success = true; r.type = "SUCCESS" }
    return r
}

func req(_ urlStr: String, timeout: Double = 5, method: String = "GET", payload: [String: Any]? = nil,
         headers: [String: String] = [:], parseJSON: Bool = true, maxBytes: Int? = nil, follow: Bool = true, web: Bool = false) -> Resp {
    if !PROXY_ACTIVE {
        return reqCore(urlStr, timeout: timeout, method: method, payload: payload, headers: headers,
                       parseJSON: parseJSON, maxBytes: maxBytes, follow: follow, web: web, proxy: nil)
    }
    let https = urlStr.lowercased().hasPrefix("https")
    let havuz = ProxXHavuz.paylasilan
    if web {
        // Hedef sitenin kendisini yoklayan istekler: hedef cevap vermeyebilir, bu yüzden proxy öldürülmez; en fazla 2 farklı proxy denenir.
        var son = Resp(); son.type = "NO_PROXY"; son.error = "veri yok (proxy yok)"
        for _ in 0..<2 {
            guard let s = havuz.sec(https: https) else { return son }
            son = reqCore(urlStr, timeout: timeout, method: method, payload: payload, headers: headers,
                          parseJSON: parseJSON, maxBytes: maxBytes, follow: follow, web: web, proxy: s)
            if son.got { return son }
        }
        return son
    }
    let r: Resp? = havuz.calistir(https: https) { (s: ProxXSecim) -> ProxXDeneme<Resp> in
        let x = reqCore(urlStr, timeout: timeout, method: method, payload: payload, headers: headers,
                        parseJSON: parseJSON, maxBytes: maxBytes, follow: follow, web: web, proxy: s)
        if x.type == "TIMEOUT" || x.type == "NETWORK_ERROR" || ProxXHavuz.proxyHatasi(durum: x.status) || (parseJSON && x.type == "INVALID_JSON") {
            return .proxyOldu
        }
        return .tamam(x)
    }
    if let r = r { return r }
    var e = Resp(); e.type = "NO_PROXY"; e.error = "veri yok (çalışan proxy kalmadı)"
    return e
}
func webReq(_ url: String, timeout: Double = 3, maxBytes: Int = 200000) -> Resp {
    req(url, timeout: timeout, parseJSON: false, maxBytes: maxBytes, follow: false, web: true)
}

// MARK: - Murmur3 (favicon hash)
func murmur3(_ data: [UInt8], seed: UInt32 = 0) -> Int32 {
    let c1: UInt32 = 0xcc9e2d51, c2: UInt32 = 0x1b873593
    var h1 = seed; let len = data.count; let end = len & ~3
    var i = 0
    while i < end {
        var k1 = UInt32(data[i]) | UInt32(data[i + 1]) << 8 | UInt32(data[i + 2]) << 16 | UInt32(data[i + 3]) << 24
        k1 = k1 &* c1; k1 = (k1 << 15) | (k1 >> 17); k1 = k1 &* c2
        h1 ^= k1; h1 = (h1 << 13) | (h1 >> 19); h1 = h1 &* 5 &+ 0xe6546b64
        i += 4
    }
    var k1: UInt32 = 0; let tail = len & 3
    if tail == 3 { k1 ^= UInt32(data[end + 2]) << 16 }
    if tail >= 2 { k1 ^= UInt32(data[end + 1]) << 8 }
    if tail >= 1 { k1 ^= UInt32(data[end]); k1 = k1 &* c1; k1 = (k1 << 15) | (k1 >> 17); k1 = k1 &* c2; h1 ^= k1 }
    h1 ^= UInt32(len); h1 ^= h1 >> 16; h1 = h1 &* 0x85ebca6b; h1 ^= h1 >> 13; h1 = h1 &* 0xc2b2ae35; h1 ^= h1 >> 16
    return Int32(bitPattern: h1)
}

// MARK: - DNS (DoH + sistem)
struct DoH { var records = [String](); var ttl = NONE; var status: Int? = nil; var rcode = NONE }
func dohQuery(_ name: String, _ rtype: String) -> DoH {
    var out = DoH()
    if name.isEmpty || name == NONE { return out }
    let want = DNS_TYPE_NUM[rtype]
    let q = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
    for ep in DOH_ENDPOINTS {
        let r = req("\(ep)?name=\(q)&type=\(rtype)", timeout: 3, headers: ["Accept": "application/dns-json"])
        if r.success, let d = r.json as? [String: Any] {
            let st = ji(d["Status"]) ?? 0
            out.status = st; out.rcode = DNS_RCODES[st] ?? "\(st)"
            for a in ja(d["Answer"]) {
                let ans = jd(a)
                if let w = want, ji(ans["type"]) != w { continue }
                if let dv = ans["data"] {
                    var val = "\(dv)"
                    if rtype == "TXT" { val = rxSub(#""\s*""#, val, ""); val = val.trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
                    else if ["NS", "CNAME", "MX", "PTR"].contains(rtype) { while val.hasSuffix(".") { val.removeLast() } }
                    out.records.append(val)
                }
                if let t = ans["TTL"], out.ttl == NONE { out.ttl = "\(t)" }
            }
            return out
        }
    }
    return out
}
func numericHost(_ sa: UnsafePointer<sockaddr>, _ len: socklen_t) -> String {
    var buf = [CChar](repeating: 0, count: 1025)
    return getnameinfo(sa, len, &buf, 1025, nil, 0, NI_NUMERICHOST) == 0 ? String(cString: buf) : ""
}
func withSockaddr<T>(_ ip: String, _ port: Int, _ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T? {
    if ip.contains(":") {
        var a = sockaddr_in6(); a.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size); a.sin6_family = sa_family_t(AF_INET6)
        a.sin6_port = UInt16(port).bigEndian
        guard inet_pton(AF_INET6, ip, &a.sin6_addr) == 1 else { return nil }
        return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_in6>.size)) } }
    }
    var a = sockaddr_in(); a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); a.sin_family = sa_family_t(AF_INET)
    a.sin_port = UInt16(port).bigEndian
    guard inet_pton(AF_INET, ip, &a.sin_addr) == 1 else { return nil }
    return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
}
func sysResolve(_ host: String) -> (v4: [String], v6: [String]) {
    if PROXY_ACTIVE { return ([], []) }   // sistem DNS gerçek IP'yi sızdırır
    var hints = addrinfo(); hints.ai_family = AF_UNSPEC; hints.ai_socktype = SOCK_STREAM
    var res: UnsafeMutablePointer<addrinfo>?
    guard getaddrinfo(host, nil, &hints, &res) == 0, let first = res else { return ([], []) }
    defer { freeaddrinfo(first) }
    var v4 = [String](), v6 = [String](); var p: UnsafeMutablePointer<addrinfo>? = first
    while let ai = p {
        let a = numericHost(ai.pointee.ai_addr, ai.pointee.ai_addrlen)
        if ai.pointee.ai_family == AF_INET { if !v4.contains(a) { v4.append(a) } }
        else if ai.pointee.ai_family == AF_INET6 { if !v6.contains(a) { v6.append(a) } }
        p = ai.pointee.ai_next
    }
    return (v4, v6)
}
func reverseName(_ ip: String) -> String? {
    if PROXY_ACTIVE { return nil }
    let r: String?? = withSockaddr(ip, 0) { (sa, len) -> String? in
        var buf = [CChar](repeating: 0, count: 1025)
        return getnameinfo(sa, len, &buf, 1025, nil, 0, NI_NAMEREQD) == 0 ? String(cString: buf) : nil
    }
    return r ?? nil
}

struct DNSInfo {
    var ptr = NONE, hostname = NONE; var associated = [String](), a = [String](), aaaa = [String](), mx = [String](),
        ns = [String](), txt = [String](), cname = [String](), soa = [String](), caa = [String]()
    var ttl = NONE, rcode = NONE, resMs = NONE
}
func fetchAdvancedDNS(_ ip: String, _ hostname: String?) -> DNSInfo {
    var d = DNSInfo()
    if let h = hostname, h != NONE, h != ip, !isValidIP(h) { d.hostname = h }
    d.rcode = "NOERROR"
    let t0 = Date()
    if let n = reverseName(ip), n != ip, !isValidIP(n) { d.ptr = n }
    if d.ptr == NONE, let o = IPAddr(ip) {
        let p = dohQuery(o.reversePointer, "PTR")
        if let f = p.records.first { d.ptr = f }
    }
    let target = d.hostname != NONE ? d.hostname : d.ptr
    if target != NONE {
        let types = ["A", "AAAA", "MX", "NS", "TXT", "CNAME", "SOA", "CAA"]
        let rs = parallelMap(types, workers: 8) { dohQuery(target, $0) }
        var m = [String: DoH](); for (i, t) in types.enumerated() { m[t] = rs[i] ?? DoH() }
        d.a = m["A"]!.records; d.aaaa = m["AAAA"]!.records; d.mx = m["MX"]!.records; d.ns = m["NS"]!.records
        d.txt = m["TXT"]!.records; d.cname = m["CNAME"]!.records; d.soa = m["SOA"]!.records; d.caa = m["CAA"]!.records
        if m["A"]!.ttl != NONE { d.ttl = m["A"]!.ttl }
        if m["A"]!.rcode != NONE { d.rcode = m["A"]!.rcode }
        d.associated = [target]
    }
    d.resMs = "\(r2(Date().timeIntervalSince(t0) * 1000))"
    return d
}
struct Resolved { var v4 = [String](), v6 = [String](), cname = [String](); var method = NONE }
func resolveDomainAll(_ domain: String) -> Resolved {
    var o = Resolved()
    let s = sysResolve(domain); o.v4 = s.v4; o.v6 = s.v6
    if !s.v4.isEmpty || !s.v6.isEmpty { o.method = "Sistem DNS" }
    for r in dohQuery(domain, "A").records where isValidIP(r) && !o.v4.contains(r) { o.v4.append(r) }
    for r in dohQuery(domain, "AAAA").records where isValidIP(r) && !o.v6.contains(r) { o.v6.append(r) }
    if o.method == NONE && (!o.v4.isEmpty || !o.v6.isEmpty) { o.method = "DNS over HTTPS" }
    o.cname = dohQuery(domain, "CNAME").records
    return o
}

// MARK: - BSD soket yardımcıları
func setTimeouts(_ fd: Int32, _ t: Double) {
    var tv = timeval(tv_sec: Int(t), tv_usec: Int32((t - Double(Int(t))) * 1_000_000))
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
}
func tcpConnect(_ host: String, _ port: Int, timeout: Double, numeric: Bool = true) -> (fd: Int32, err: Int32) {
    if PROXY_ACTIVE { return (-1, EHOSTUNREACH) }   // ham TCP gerçek IP ile çıkar
    var hints = addrinfo(); hints.ai_family = AF_UNSPEC; hints.ai_socktype = SOCK_STREAM
    if numeric { hints.ai_flags = AI_NUMERICHOST }
    var res: UnsafeMutablePointer<addrinfo>?
    if getaddrinfo(host, String(port), &hints, &res) != 0 || res == nil { return (-1, EHOSTUNREACH) }
    defer { freeaddrinfo(res) }
    var lastErr: Int32 = EHOSTUNREACH; var p = res
    while let ai = p {
        let a = ai.pointee
        let fd = socket(a.ai_family, a.ai_socktype, a.ai_protocol)
        if fd < 0 { p = a.ai_next; continue }
        var one: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4)
        let fl = fcntl(fd, F_GETFL); _ = fcntl(fd, F_SETFL, fl | O_NONBLOCK)
        let rc = connect(fd, a.ai_addr, a.ai_addrlen)
        var err: Int32 = rc == 0 ? 0 : errno
        if rc != 0 && err == EINPROGRESS {
            var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            let pr = poll(&pfd, 1, Int32(timeout * 1000))
            if pr == 0 { err = ETIMEDOUT }
            else if pr < 0 { err = errno }
            else { var so: Int32 = 0; var sl = socklen_t(4); getsockopt(fd, SOL_SOCKET, SO_ERROR, &so, &sl); err = so }
        }
        if err == 0 { _ = fcntl(fd, F_SETFL, fl); setTimeouts(fd, timeout); return (fd, 0) }
        lastErr = err; close(fd); p = a.ai_next
    }
    return (-1, lastErr)
}
func sockSend(_ fd: Int32, _ s: String) { let d = Array(s.utf8); _ = d.withUnsafeBytes { send(fd, $0.baseAddress, d.count, 0) } }
func sockRecv(_ fd: Int32, _ n: Int) -> String? {
    var b = [UInt8](repeating: 0, count: n)
    let r = recv(fd, &b, n, 0)
    return r <= 0 ? nil : String(decoding: b[0..<r], as: UTF8.self)
}

// MARK: - TLS (Network.framework)
struct TLSRes { var version = NONE; var cipherRaw: UInt16 = 0; var alpn: String? = nil; var certs = [Data](); var received = "" }
func tlsVersionName(_ v: tls_protocol_version_t) -> String {
    switch v { case .TLSv10: return "TLSv1"; case .TLSv11: return "TLSv1.1"; case .TLSv12: return "TLSv1.2"; case .TLSv13: return "TLSv1.3"; default: return NONE }
}
let CIPHERS: [UInt16: (String, Int)] = [
    0x1301: ("TLS_AES_128_GCM_SHA256", 128), 0x1302: ("TLS_AES_256_GCM_SHA384", 256), 0x1303: ("TLS_CHACHA20_POLY1305_SHA256", 256),
    0xC02B: ("ECDHE-ECDSA-AES128-GCM-SHA256", 128), 0xC02C: ("ECDHE-ECDSA-AES256-GCM-SHA384", 256),
    0xC02F: ("ECDHE-RSA-AES128-GCM-SHA256", 128), 0xC030: ("ECDHE-RSA-AES256-GCM-SHA384", 256),
    0xCCA8: ("ECDHE-RSA-CHACHA20-POLY1305", 256), 0xCCA9: ("ECDHE-ECDSA-CHACHA20-POLY1305", 256),
    0x009C: ("AES128-GCM-SHA256", 128), 0x009D: ("AES256-GCM-SHA384", 256), 0x002F: ("AES128-SHA", 128), 0x0035: ("AES256-SHA", 256),
    0xC013: ("ECDHE-RSA-AES128-SHA", 128), 0xC014: ("ECDHE-RSA-AES256-SHA", 256)]
func tlsSession(_ ip: String, _ port: Int, sni: String?, minV: tls_protocol_version_t = .TLSv10, maxV: tls_protocol_version_t = .TLSv13,
                alpn: [String] = [], send: String? = nil, timeout: Double = 3) -> TLSRes? {
    if PROXY_ACTIVE { return nil }   // doğrudan TLS bağlantısı gerçek IP ile çıkar
    let opts = NWProtocolTLS.Options(); let sp = opts.securityProtocolOptions
    sec_protocol_options_set_peer_authentication_required(sp, false)
    sec_protocol_options_set_verify_block(sp, { _, _, done in done(true) }, DispatchQueue.global())
    sec_protocol_options_set_min_tls_protocol_version(sp, minV)
    sec_protocol_options_set_max_tls_protocol_version(sp, maxV)
    if let s = sni { sec_protocol_options_set_tls_server_name(sp, s) }
    for a in alpn { sec_protocol_options_add_tls_application_protocol(sp, a) }
    guard let np = NWEndpoint.Port(rawValue: UInt16(port)) else { return nil }
    let conn = NWConnection(host: NWEndpoint.Host(ip), port: np, using: NWParameters(tls: opts, tcp: NWProtocolTCP.Options()))
    let sem = DispatchSemaphore(value: 0); let lock = NSLock()
    var result: TLSRes?; var done = false
    func finish(_ r: TLSRes?) { lock.lock(); defer { lock.unlock() }; if !done { done = true; result = r; sem.signal() } }
    conn.stateUpdateHandler = { st in
        switch st {
        case .ready:
            var r = TLSRes()
            if let md = conn.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata {
                let m = md.securityProtocolMetadata
                r.version = tlsVersionName(sec_protocol_metadata_get_negotiated_tls_protocol_version(m))
                r.cipherRaw = sec_protocol_metadata_get_negotiated_tls_ciphersuite(m).rawValue
                if let p = sec_protocol_metadata_get_negotiated_protocol(m) { r.alpn = String(cString: p) }
                _ = sec_protocol_metadata_access_peer_certificate_chain(m) { c in
                    r.certs.append(SecCertificateCopyData(sec_certificate_copy_ref(c).takeRetainedValue()) as Data)
                }
            }
            if let s = send {
                let snapshot = r
                conn.send(content: Data(s.utf8), completion: .contentProcessed { _ in })
                conn.receive(minimumIncompleteLength: 1, maximumLength: 1024) { d, _, _, _ in
                    var rr = snapshot; if let d = d { rr.received = String(decoding: d, as: UTF8.self) }; finish(rr)
                }
            } else { finish(r) }
        case .failed, .cancelled, .waiting: finish(nil)
        default: break
        }
    }
    conn.start(queue: DispatchQueue(label: "dark.tls"))
    _ = sem.wait(timeout: .now() + timeout)
    finish(nil); conn.cancel()
    lock.lock(); defer { lock.unlock() }
    return result
}
func probeTLSVersions(_ ip: String, _ port: Int, _ sni: String?) -> [(String, Bool?)] {
    let vs: [(String, tls_protocol_version_t)] = [("TLSv1.0", .TLSv10), ("TLSv1.1", .TLSv11), ("TLSv1.2", .TLSv12), ("TLSv1.3", .TLSv13)]
    let r = parallelMap(vs, workers: 4) { (l, v) -> (String, Bool?) in (l, tlsSession(ip, port, sni: sni, minV: v, maxV: v, timeout: 2.5) != nil) }
    return r.enumerated().map { $0.element ?? (vs[$0.offset].0, nil) }
}

// MARK: - DER (X.509) ayrıştırıcı
struct DErr: Error {}
typealias DN = (tag: UInt8, vs: Int, len: Int)
func el<T>(_ a: [T], _ i: Int) throws -> T { guard i >= 0 && i < a.count else { throw DErr() }; return a[i] }
func derRead(_ d: [UInt8], _ pos: Int) throws -> DN {
    guard pos + 2 <= d.count else { throw DErr() }
    let tag = d[pos]; var p = pos + 1; var ln = Int(d[p]); p += 1
    if ln & 0x80 != 0 {
        let n = ln & 0x7f
        guard n <= 4, p + n <= d.count else { throw DErr() }
        ln = 0; for i in 0..<n { ln = ln << 8 | Int(d[p + i]) }; p += n
    }
    guard p + ln <= d.count else { throw DErr() }
    return (tag, p, ln)
}
func derKids(_ d: [UInt8], _ s: Int, _ l: Int) -> [DN] {
    var out = [DN](); var pos = s; let end = s + l
    while pos < end && pos < d.count { guard let n = try? derRead(d, pos) else { break }; out.append(n); pos = n.vs + n.len }
    return out
}
func derSlice(_ d: [UInt8], _ n: DN) -> [UInt8] { Array(d[n.vs..<(n.vs + n.len)]) }
func derOID(_ raw: [UInt8]) -> String {
    guard let first = raw.first else { return "" }
    var parts = [String(Int(first) / 40), String(Int(first) % 40)]; var val = 0
    for b in raw.dropFirst() { val = (val << 7) | Int(b & 0x7f); if b & 0x80 == 0 { parts.append(String(val)); val = 0 } }
    return parts.joined(separator: ".")
}
func derStr(_ tag: UInt8, _ raw: [UInt8]) -> String {
    if tag == 0x1e { return String(data: Data(raw), encoding: .utf16BigEndian) ?? "" }
    if [0x0c, 0x13, 0x16, 0x1a].contains(tag) { return String(decoding: raw, as: UTF8.self) }
    return String(raw.map { Character(UnicodeScalar($0)) })
}
func derName(_ d: [UInt8], _ s: Int, _ l: Int) -> [String: String] {
    var r = [String: String]()
    for k in derKids(d, s, l) { for k2 in derKids(d, k.vs, k.len) {
        let kids = derKids(d, k2.vs, k2.len)
        if kids.count >= 2 {
            let oid = derOID(derSlice(d, kids[0])); let name = DER_OID_NAMES[oid] ?? oid
            if r[name] == nil { r[name] = derStr(kids[1].tag, derSlice(d, kids[1])) }
        }
    } }
    return r
}
func derTime(_ tag: UInt8, _ raw: [UInt8]) -> Date? {
    let c = Array(String(decoding: raw, as: UTF8.self))
    func n(_ a: Int, _ b: Int) -> Int? { b <= c.count ? Int(String(c[a..<b])) : nil }
    var comp = DateComponents(); comp.timeZone = TimeZone(identifier: "UTC")
    if tag == 0x17 {
        guard let yy = n(0, 2) else { return nil }
        comp.year = yy >= 50 ? 1900 + yy : 2000 + yy
        comp.month = n(2, 4); comp.day = n(4, 6); comp.hour = n(6, 8); comp.minute = n(8, 10); comp.second = n(10, 12)
    } else { comp.year = n(0, 4); comp.month = n(4, 6); comp.day = n(6, 8); comp.hour = n(8, 10); comp.minute = n(10, 12); comp.second = n(12, 14) }
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    return cal.date(from: comp)
}
struct CertInfo { var subject = [String: String](), issuer = [String: String](); var nb: Date?, na: Date?; var sans = [String](); var serial = NONE }
func parseDER(_ der: [UInt8]) -> CertInfo {
    var info = CertInfo()
    do {
        let top = try derRead(der, 0)
        let tbs = try el(derKids(der, top.vs, top.len), 0)
        let kids = derKids(der, tbs.vs, tbs.len)
        let idx = try el(kids, 0).tag == 0xa0 ? 1 : 0
        info.serial = derSlice(der, try el(kids, idx)).map { String(format: "%02x", $0) }.joined()
        let issuer = try el(kids, idx + 2), validity = try el(kids, idx + 3), subject = try el(kids, idx + 4)
        info.issuer = derName(der, issuer.vs, issuer.len); info.subject = derName(der, subject.vs, subject.len)
        let vk = derKids(der, validity.vs, validity.len)
        let v0 = try el(vk, 0), v1 = try el(vk, 1)
        info.nb = derTime(v0.tag, derSlice(der, v0)); info.na = derTime(v1.tag, derSlice(der, v1))
        for k in kids.dropFirst(idx + 5) where k.tag == 0xa3 {
            let extSeq = try el(derKids(der, k.vs, k.len), 0)
            for e in derKids(der, extSeq.vs, extSeq.len) {
                let ek = derKids(der, e.vs, e.len)
                let oid = derOID(derSlice(der, try el(ek, 0)))
                if oid == "2.5.29.17" {
                    let octet = try el(ek, ek.count - 1)
                    let inner = try el(derKids(der, octet.vs, octet.len), 0)
                    for g in derKids(der, inner.vs, inner.len) where g.tag == 0x82 {
                        info.sans.append(String(decoding: derSlice(der, g), as: UTF8.self))
                    }
                }
            }
        }
    } catch { logDebug("DER ayrıştırma hatası") }
    return info
}
func hostMatchesCert(_ host: String, _ names: [String]) -> Bool {
    let h = host.lowercased()
    for n0 in names {
        let n = n0.lowercased()
        if n == h { return true }
        if n.hasPrefix("*."), h.contains("."), h.split(separator: ".", maxSplits: 1).last.map(String.init) == String(n.dropFirst(2)) { return true }
    }
    return false
}
func fmtDate(_ d: Date) -> String {
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC"); f.locale = Locale(identifier: "en_US_POSIX")
    return f.string(from: d)
}
struct SSLInfo {
    var cn = NONE, issuer = NONE, issued = NONE, expiry = NONE, sha256 = NONE, sha1 = NONE
    var sans = [String](); var tls = NONE, cipher = NONE, alpn = NONE
    var daysLeft: Int? = nil, validity: Int? = nil
    var selfSigned = false, wildcard = false
    var serial = NONE, hostMatch = NONE
    var warnings = [String](); var supported = [(String, Bool?)]()
}
func fetchTLS(_ ip: String, _ port: Int, _ hostname: String?) -> SSLInfo? {
    var sni: String? = nil
    if let h = hostname, h != NONE, !isValidIP(h) { sni = h }
    guard let s = tlsSession(ip, port, sni: sni, alpn: ["h2", "http/1.1"]), let leaf = s.certs.first else { logDebug("SSL/TLS Çekme Hatası (\(ip):\(port))"); return nil }
    var x = SSLInfo()
    x.sha256 = SHA256.hash(data: leaf).map { String(format: "%02x", $0) }.joined()
    x.sha1 = Insecure.SHA1.hash(data: leaf).map { String(format: "%02x", $0) }.joined()
    let p = parseDER([UInt8](leaf))
    x.cn = p.subject["commonName"] ?? NONE
    x.issuer = p.issuer["organizationName"] ?? p.issuer["commonName"] ?? NONE
    x.serial = p.serial
    x.issued = p.nb.map(fmtDate) ?? NONE; x.expiry = p.na.map(fmtDate) ?? NONE
    if let na = p.na { x.daysLeft = Int(floor(na.timeIntervalSinceNow / 86400)) }
    if let na = p.na, let nb = p.nb { x.validity = Int(floor(na.timeIntervalSince(nb) / 86400)) }
    x.selfSigned = !p.issuer.isEmpty && p.issuer == p.subject
    x.wildcard = p.sans.contains { $0.hasPrefix("*.") } || x.cn.hasPrefix("*.")
    x.sans = p.sans.isEmpty ? [NONE] : Array(p.sans.prefix(8))
    x.tls = s.version; x.alpn = s.alpn ?? NONE
    if let c = CIPHERS[s.cipherRaw] { x.cipher = "\(c.0) (\(c.1)b)" } else if s.cipherRaw != 0 { x.cipher = String(format: "0x%04X", s.cipherRaw) }
    if let d = x.daysLeft, d < 0 { x.warnings.append("Sertifika SÜRESİ DOLMUŞ") }
    else if let d = x.daysLeft, d < 15 { x.warnings.append("Sertifika \(d) gün içinde dolacak") }
    if x.selfSigned { x.warnings.append("Self-signed (kendinden imzalı) sertifika") }
    if ["TLSv1", "TLSv1.1", "SSLv3"].contains(x.tls) { x.warnings.append("Eski protokol müzakere edildi: \(x.tls)") }
    if let sn = sni {
        let ok = hostMatchesCert(sn, p.sans + [x.cn])
        x.hostMatch = ok ? "Eşleşiyor" : "EŞLEŞMİYOR"
        if !ok { x.warnings.append("Sertifika alan adıyla eşleşmiyor") }
    }
    return x
}

// MARK: - Web analizi
func detectTech(_ h: [String: String], _ body: String, _ cookies: [String]) -> [String] {
    var t = [String](); let cb = cookies.joined(separator: " ")
    for (name, w, pat) in TECH_SIGNATURES {
        var found = false
        if w == "body" { found = !body.isEmpty && rxTest(pat, body) }
        else if w == "cookie" { found = !cb.isEmpty && rxTest(pat, cb) }
        else if w.hasPrefix("header:") { found = rxTest(pat, h[String(w.dropFirst(7))] ?? "") }
        if found && !t.contains(name) { t.append(name) }
    }
    return t
}
func detectWAF(_ h: [String: String]) -> String {
    let b = h.map { "\($0.key) \($0.value)" }.joined(separator: " ").lowercased()
    func has(_ s: String...) -> Bool { s.contains { b.contains($0) } }
    if has("cf-ray", "cloudflare") { return "Cloudflare WAF" }
    if has("incap-sess", "x-iinfo") { return "Imperva Incapsula" }
    if has("x-akamai", "akamaighost") { return "Akamai" }
    if has("x-sucuri-id") { return "Sucuri" }
    if has("x-amz-cf-id") { return "AWS CloudFront" }
    if has("x-azure-ref") { return "Azure Front Door" }
    if has("bigip", "x-wa-info") { return "F5 BIG-IP" }
    if has("mod_security", "modsecurity") { return "ModSecurity" }
    if has("fastly") { return "Fastly" }
    return NONE
}
func gradeHeaders(_ h: [String: String]) -> ([String], [String], String) {
    let checks = [("strict-transport-security", "HSTS"), ("content-security-policy", "CSP"), ("x-frame-options", "X-Frame-Options"),
                  ("x-content-type-options", "X-Content-Type"), ("referrer-policy", "Referrer-Policy"), ("permissions-policy", "Permissions-Policy")]
    let present = checks.filter { h[$0.0] != nil }.map { $0.1 }
    let missing = checks.filter { h[$0.0] == nil }.map { $0.1 }
    return (present, missing, String(Array("FFEDCBA")[present.count]))
}
func analyzeCookies(_ cs: [String]) -> [String] {
    cs.map { c in
        let name = c.components(separatedBy: "=")[0].trimmingCharacters(in: .whitespaces); let low = c.lowercased()
        var f = [String]()
        if !rxTest(#";\s*secure\b"#, low) { f.append("Secure yok") }
        if !rxTest(#";\s*httponly\b"#, low) { f.append("HttpOnly yok") }
        if !low.contains("samesite") { f.append("SameSite yok") }
        return "\(name): \(f.isEmpty ? "Güvenli bayraklar tam" : f.joined(separator: ", "))"
    }
}
struct WebData {
    var port = 0, proto = "HTTP", link = NONE, httpStatus = NONE, httpsStatus = NONE, server = NONE, location = NONE
    var httpVersion = "HTTP/1.1", tech = NONE, title = NONE, siteName = NONE, metaDesc = NONE, metaGen = NONE, waf = NONE
    var favicon = NONE, robots = NONE, secTxt = NONE, grade = NONE
    var secHeaders = [NONE], chain = [NONE], missing = [NONE], cookieNotes = [NONE]
    var ssl: SSLInfo? = nil
}
func probeWeb(_ ip: String, _ port: Int, _ hostname: String?, _ domainMode: Bool) -> WebData {
    var w = WebData(); w.port = port
    let isSSL = WEB_SSL_PORTS.contains(port)
    w.proto = isSSL ? "HTTPS" : "HTTP"
    let protos = isSSL ? ["https"] : ([80, 8080, 2082].contains(port) ? ["http"] : ["http", "https"])
    let hostPart = (domainMode && hostname != nil && hostname != NONE) ? hostname! : fmtHost(ip)
    var first: Resp? = nil; var usedProto = protos[0]; var base = "\(usedProto)://\(hostPart):\(port)/"
    for p in protos {
        let u = "\(p)://\(hostPart):\(port)/"; let r = webReq(u)
        if r.got { first = r; usedProto = p; base = u; w.proto = p.uppercased(); break }
    }
    w.link = base
    if let f = first {
        let sc = f.status.map { "\($0)" } ?? NONE
        if usedProto == "https" { w.httpsStatus = sc } else { w.httpStatus = sc }
        let h = f.headers
        w.server = h["server"] ?? NONE; w.location = h["location"] ?? NONE
        var techs = detectTech(h, f.text, f.cookies)
        if let pb = h["x-powered-by"] { techs.insert(pb, at: 0) }
        w.waf = detectWAF(h)
        if w.waf.hasPrefix("Cloudflare") && !techs.contains("Cloudflare") { techs.append("Cloudflare") }
        let (present, missing, grade) = gradeHeaders(h)
        var sec = present; if h["cross-origin-opener-policy"] != nil { sec.append("COOP") }
        if !sec.isEmpty { w.secHeaders = sec }
        w.missing = missing.isEmpty ? ["Eksik başlık yok"] : missing; w.grade = grade
        if !f.cookies.isEmpty { w.cookieNotes = analyzeCookies(f.cookies) }
        let body = f.text
        if let m = rx1(#"<title[^>]*>(.*?)</title>"#, body, [.caseInsensitive, .dotMatchesLineSeparators]) {
            let t = String(rxSub(#"\s+"#, m[1], " ").trimmingCharacters(in: .whitespaces).prefix(60))
            if !t.isEmpty { w.title = t; w.siteName = t }
        }
        if let m = rx1(#"<meta[^>]*property=["']og:title["'][^>]*content=["']([^"']+)["'][^>]*>"#, body), w.siteName == NONE { w.siteName = m[1].trimmingCharacters(in: .whitespaces) }
        if let m = rx1(#"<meta[^>]*name=["']description["'][^>]*content=["']([^"']+)["'][^>]*>"#, body) { w.metaDesc = String(m[1].trimmingCharacters(in: .whitespaces).prefix(100)) }
        if let m = rx1(#"<meta[^>]*name=["']generator["'][^>]*content=["']([^"']+)["'][^>]*>"#, body) {
            let g = m[1].trimmingCharacters(in: .whitespaces); w.metaGen = g; techs.append(g)
        }
        var seen = Set<String>(); let uniq = techs.filter { seen.insert($0).inserted }
        w.tech = uniq.isEmpty ? NONE : uniq.joined(separator: ", ")
        var chain = [String](); var cur = base; var curR = f
        for _ in 0..<4 {
            if let sc = curR.status, [301, 302, 303, 307, 308].contains(sc), let loc = curR.headers["location"] {
                chain.append("\(sc) -> \(loc)")
                cur = URL(string: loc, relativeTo: URL(string: cur))?.absoluteString ?? loc
                curR = webReq(cur, maxBytes: 0)
                if !curR.got { break }
            } else { break }
        }
        if !chain.isEmpty { w.chain = chain }
        let rb = webReq(base + "robots.txt", timeout: 2, maxBytes: 0)
        if rb.status == 200 { w.robots = "Mevcut (200 OK)" } else if rb.status == 403 { w.robots = "Erişim Engelli (403)" } else if rb.status == 404 { w.robots = "Bulunamadı (404)" }
        let st = webReq(base + ".well-known/security.txt", timeout: 2, maxBytes: 0)
        w.secTxt = st.status == 200 ? "Mevcut (200 OK)" : "Bulunamadı"
        let fav = webReq(base + "favicon.ico", timeout: 2)
        if fav.status == 200, !fav.raw.isEmpty, fav.raw.first(where: { !" \t\r\n".utf8.contains($0) }) != UInt8(ascii: "<") {
            let b64 = fav.raw.base64EncodedString(options: [.lineLength76Characters, .endLineWithLineFeed]) + "\n"
            w.favicon = String(murmur3(Array(b64.utf8)))
        }
    }
    if isSSL || usedProto == "https" {
        let sni = (domainMode && hostname != nil) ? hostname : nil
        if var s = fetchTLS(ip, port, sni) {
            if s.cn != NONE && w.siteName == NONE { w.siteName = s.cn }
            if s.alpn == "h2" { w.httpVersion = "HTTP/2 (ALPN h2)" }
            s.supported = probeTLSVersions(ip, port, sni)
            w.ssl = s
        }
    }
    return w
}
func fetchWebIntel(_ ip: String, _ hostname: String?, _ open: [Int], _ domainMode: Bool) -> [WebData] {
    let ports = open.sorted().filter { WEB_PORTS.contains($0) }
    if ports.isEmpty { return [] }
    let rs = parallelMap(ports, workers: 6) { probeWeb(ip, $0, hostname, domainMode) }
    return rs.compactMap { $0 }.filter { $0.httpStatus != NONE || $0.httpsStatus != NONE || $0.ssl != nil }.sorted { $0.port < $1.port }
}

// MARK: - Port tarama
struct PortRes { var port = 0, state = "FILTERED", service = "", version = NONE; var banner: String? = nil; var rtt = NONE }
struct PortScan { var results = [PortRes](), open = [Int](), closed = [Int](), filtered = 0, scanned = 0; var banners = [Int: String]() }
func parseBanner(_ port: Int, _ raw: String?) -> String {
    guard let raw = raw, !raw.isEmpty else { return NONE }
    let clean = raw.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
    if clean.hasPrefix("+PONG") { return "Redis (AUTH YOK!)" }
    if clean.hasPrefix("-NOAUTH") || clean.hasPrefix("-DENIED") { return "Redis (Auth gerekli)" }
    if clean.hasPrefix("VERSION ") && port == 11211 { return "Memcached (\(clean.dropFirst(8).prefix(12)))" }
    if let m = rx1(#"Server:\s*([^\r\n]+)"#, raw) { let v = m[1].trimmingCharacters(in: .whitespaces); return v.isEmpty ? NONE : v }
    if let m = rx1(#"SSH-[\d\.]+-([^\s]+)"#, clean, []) {
        let v = m[1].trimmingCharacters(in: .whitespaces)
        return v.lowercased().hasPrefix("openssh") ? "OpenSSH (\(v))" : (v.isEmpty ? NONE : v)
    }
    if port == 3306, let m = rx1(#"(\d+\.\d+\.\d+[\w\-]*)"#, clean, []) { return "MySQL (\(m[1]))" }
    if port == 5900 && clean.hasPrefix("RFB") { return "VNC (\(clean.prefix(11)))" }
    if let m = rx1(#"^220[\s\-]+([^\r\n]+)"#, clean, []) { let v = m[1].trimmingCharacters(in: .whitespaces); return v.isEmpty ? NONE : v }
    if clean.hasPrefix("220") || clean.hasPrefix("200") || clean.hasPrefix("HTTP/") {
        let parts = clean.split(separator: " ").map(String.init)
        if parts.count > 1 { return parts.prefix(3).joined(separator: " ") }
    }
    return clean.isEmpty ? NONE : String(clean.prefix(25))
}
func grabBanner(_ fd: Int32, _ ip: String, _ port: Int) -> String? {
    if port == 53 { return "DNS Service (UDP/TCP 53)" }
    let rq = "GET / HTTP/1.1\r\nHost: \(fmtHost(ip))\r\nUser-Agent: Mozilla/5.0\r\nConnection: close\r\n\r\n"
    if HTTP_PROBE_PORTS.contains(port) { sockSend(fd, rq); return sockRecv(fd, 1024) }
    if SSL_PROBE_PORTS.contains(port) { return tlsSession(ip, port, sni: nil, send: rq, timeout: 2.5)?.received }
    if port == 6379 { setTimeouts(fd, 1.0); sockSend(fd, "PING\r\n"); return sockRecv(fd, 256) }
    if port == 11211 { setTimeouts(fd, 1.0); sockSend(fd, "version\r\n"); return sockRecv(fd, 256) }
    setTimeouts(fd, 1.0)
    let r = sockRecv(fd, 1024)
    return (r?.isEmpty ?? true) ? nil : r
}
func checkPort(_ ip: String, _ port: Int) -> PortRes {
    var r = PortRes(); r.port = port; r.service = COMMON_SERVICES[port] ?? "UNKNOWN"
    let t0 = Date()
    let c = tcpConnect(ip, port, timeout: 1.5)
    let ms = r2(Date().timeIntervalSince(t0) * 1000)
    if c.fd >= 0 {
        r.state = "OPEN"; r.rtt = "\(ms)"
        r.banner = grabBanner(c.fd, ip, port); close(c.fd)
        r.version = parseBanner(port, r.banner)
    } else if c.err == ECONNREFUSED { r.state = "CLOSED"; r.rtt = "\(ms)" }
    return r
}
func fastPortScan(_ ip: String) -> PortScan {
    var s = PortScan()
    if PROXY_ACTIVE { return s }
    if !isValidIP(ip) { return s }
    let ports = COMMON_SERVICES.keys.sorted()
    let rs = parallelMap(ports, workers: 40) { checkPort(ip, $0) }
    for r in rs.compactMap({ $0 }) {
        s.results.append(r)
        if r.state == "OPEN" { s.open.append(r.port); if let b = r.banner, !b.isEmpty { s.banners[r.port] = b } }
        else if r.state == "CLOSED" { s.closed.append(r.port) } else { s.filtered += 1 }
    }
    s.results.sort { $0.port < $1.port }; s.open.sort(); s.closed.sort(); s.scanned = ports.count
    return s
}
struct Exposed { var port: Int, service: String, severity: String, note: String }
func analyzeExposed(_ rs: [PortRes]) -> [Exposed] {
    var found = [Exposed]()
    for p in rs where p.state == "OPEN" {
        if let (sev0, note0) = RISKY_PORTS[p.port] {
            var sev = sev0, note = note0
            if p.port == 6379 && p.version.contains("AUTH YOK") { sev = "Kritik"; note = "Redis kimlik doğrulaması olmadan yanıt veriyor" }
            found.append(Exposed(port: p.port, service: p.service, severity: sev, note: note))
        }
    }
    let order = ["Kritik": 0, "Yüksek": 1, "Orta": 2, "Düşük": 3]
    return found.sorted { (order[$0.severity] ?? 9, $0.port) < (order[$1.severity] ?? 9, $1.port) }
}

// MARK: - ICMP ping / traceroute (yetkisiz DGRAM ICMP soketi)
func icmpChecksum(_ d: [UInt8]) -> UInt16 {
    var sum: UInt32 = 0; var i = 0
    while i + 1 < d.count { sum += UInt32(d[i]) << 8 | UInt32(d[i + 1]); i += 2 }
    if i < d.count { sum += UInt32(d[i]) << 8 }
    while sum >> 16 != 0 { sum = (sum & 0xffff) + (sum >> 16) }
    return ~UInt16(sum & 0xffff)
}
func echoPacket(_ v6: Bool, _ seq: UInt16) -> [UInt8] {
    var p: [UInt8] = [v6 ? 128 : 8, 0, 0, 0, 0x12, 0x34, UInt8(seq >> 8), UInt8(seq & 0xff)] + [UInt8](repeating: 0x61, count: 32)
    if !v6 { let c = icmpChecksum(p); p[2] = UInt8(c >> 8); p[3] = UInt8(c & 0xff) }
    return p
}
func icmpSocket(_ v6: Bool, _ timeout: Double) -> Int32 {
    if PROXY_ACTIVE { return -1 }   // ICMP gerçek IP ile çıkar
    let fd = socket(v6 ? AF_INET6 : AF_INET, SOCK_DGRAM, v6 ? IPPROTO_ICMPV6 : IPPROTO_ICMP)
    if fd >= 0 { setTimeouts(fd, timeout) }
    return fd
}
func icmpSend(_ fd: Int32, _ ip: String, _ pkt: [UInt8]) {
    _ = withSockaddr(ip, 0) { sa, len in sendto(fd, pkt, pkt.count, 0, sa, len) }
}
func icmpRecv(_ fd: Int32) -> (bytes: [UInt8], from: String)? {
    var buf = [UInt8](repeating: 0, count: 1500); var ss = sockaddr_storage(); var sl = socklen_t(MemoryLayout<sockaddr_storage>.size)
    let n = withUnsafeMutablePointer(to: &ss) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, &buf, 1500, 0, $0, &sl) } }
    if n <= 0 { return nil }
    let from = withUnsafePointer(to: &ss) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { numericHost($0, sl) } }
    return (Array(buf[0..<n]), from)
}
func icmpInfo(_ b: [UInt8], _ v6: Bool) -> (type: Int, ttl: Int?) {
    if v6 { return (Int(b.first ?? 255), nil) }
    guard b.count > 20, b[0] >> 4 == 4 else { return (Int(b.first ?? 255), nil) }
    let ihl = Int(b[0] & 0xf) * 4
    return (ihl < b.count ? Int(b[ihl]) : 255, Int(b[8]))
}
func icmpPing(_ ip: String, count: Int = 3, timeout: Double = 2) -> (lat: [Double], ttl: Int?) {
    let v6 = ip.contains(":"); let fd = icmpSocket(v6, timeout)
    if fd < 0 { return ([], nil) }
    defer { close(fd) }
    var lats = [Double](); var ttl: Int? = nil
    for seq in 1...count {
        let t0 = Date(); icmpSend(fd, ip, echoPacket(v6, UInt16(seq)))
        for _ in 0..<5 {
            guard let r = icmpRecv(fd) else { break }
            let i = icmpInfo(r.bytes, v6)
            if i.type == (v6 ? 129 : 0) { lats.append(r2(Date().timeIntervalSince(t0) * 1000)); if ttl == nil { ttl = i.ttl }; break }
        }
    }
    return (lats, ttl)
}
struct Trace { var hops: Any = NONE; var routers = [NONE] }
func traceroute(_ ip: String) -> Trace {
    let v6 = ip.contains(":"); let fd = icmpSocket(v6, 1.0)
    if fd < 0 { return Trace() }
    defer { close(fd) }
    var lines = [String]()
    for ttl in 1...15 {
        var t = Int32(ttl)
        if v6 { setsockopt(fd, IPPROTO_IPV6, IPV6_UNICAST_HOPS, &t, 4) } else { setsockopt(fd, IPPROTO_IP, IP_TTL, &t, 4) }
        let t0 = Date(); icmpSend(fd, ip, echoPacket(v6, UInt16(ttl)))
        var line = "\(ttl)  *"; var reached = false
        for _ in 0..<5 {
            guard let r = icmpRecv(fd) else { break }
            let ty = icmpInfo(r.bytes, v6).type
            let isReply = ty == (v6 ? 129 : 0), isExceeded = ty == (v6 ? 3 : 11)
            if isReply || isExceeded { line = "\(ttl)  \(r.from)  \(r2(Date().timeIntervalSince(t0) * 1000)) ms"; reached = isReply; break }
        }
        lines.append(line); if reached { break }
    }
    var t = Trace(); t.hops = lines.count; t.routers = lines.isEmpty ? [NONE] : lines
    return t
}
func estimateOS(_ ttl: Int?) -> String {
    guard let t = ttl else { return NONE }
    let (initial, base): (Int, String) = t <= 32 ? (32, "Olası Initial TTL ~32 (Eski Windows / Gömülü Cihaz)")
        : t <= 64 ? (64, "Olası Initial TTL ~64 (Linux / Unix / iOS)")
        : t <= 128 ? (128, "Olası Initial TTL ~128 (Windows)") : (255, "Olası Initial TTL ~255 (Cisco / Appliance)")
    return "\(base) - Hop Farkı: ~\(initial - t)"
}
struct Ping { var alive = false; var lat: Double?, minL: Double?, maxL: Double?; var loss = "100%"; var ttl: Int?; var os = NONE, status = NONE, method = "ICMP Ping" }
func measurePing(_ ip: String, _ open: [Int], _ banners: [Int: String]) -> Ping {
    var p = Ping()
    if PROXY_ACTIVE { return p }
    if !isValidIP(ip) { return p }
    logDebug("Gelişmiş ICMP Ping Taraması Yapılıyor...")
    let r = icmpPing(ip)
    if !r.lat.isEmpty {
        p.alive = true; p.loss = "\(Int(100 - 100 * r.lat.count / 3))%"
        p.lat = r2(r.lat.reduce(0, +) / Double(r.lat.count)); p.minL = r.lat.min(); p.maxL = r.lat.max(); p.ttl = r.ttl
    }
    if !p.alive && !open.isEmpty {
        logDebug("ICMP Kapalı -> TCP Ping/RTT Ölçümü Başlatıldı..."); p.method = "TCP Ack Ping"
        for port in open.prefix(3) {
            let t0 = Date(); let c = tcpConnect(ip, port, timeout: 1.5)
            if c.fd >= 0 { close(c.fd); let v = r2(Date().timeIntervalSince(t0) * 1000); p.lat = v; p.minL = v; p.maxL = v; p.alive = true; p.loss = "0% (TCP)"; break }
        }
    }
    let bt = banners.values.joined(separator: " ").lowercased()
    if rxTest(#"win(32|64)|windows|\biis\b|microsoft"#, bt) { p.os = "Windows Evidence" }
    else if bt.contains("ubuntu") { p.os = "Linux Ubuntu Evidence" }
    else if bt.contains("debian") { p.os = "Linux Debian Evidence" }
    else if bt.contains("alpine") { p.os = "Linux Alpine Evidence" }
    else if rxTest(#"centos|red hat|rhel"#, bt) { p.os = "Linux RHEL/CentOS Evidence" }
    else if bt.contains("freebsd") { p.os = "FreeBSD Evidence" }
    else { p.os = estimateOS(p.ttl) }
    p.status = p.alive ? "Açık / Yanıt Veriyor (\(p.method))" : "Yanıt Yok / ICMP & TCP Engelli"
    return p
}

// MARK: - Coğrafi & tehdit istihbaratı
struct Geo {
    var status = NONE, error = NONE, ip = NONE, country = NONE, countryCode = NONE, continent = "Bilinmiyor", continentCode = "UNK"
    var capital = NONE, region = NONE, city = NONE, district = NONE, zip = NONE, lat = NONE, lon = NONE, timezone = NONE
    var utcDiff = NONE, currency = NONE, isp = NONE, org = NONE, asn = NONE, asname = NONE, reverse = NONE
    var proxy = false, hosting = false, mobile = false
}
func fallbackGeo(_ ip: String, _ reason: String) -> Geo { var g = Geo(); g.status = "LOCAL"; g.ip = ip; g.error = reason; return g }
func fetchPrimaryGeo(_ t: String) -> Geo {
    var g = Geo()
    guard isValidIP(t) else { g.status = "INVALID_IP"; return g }
    let fields = "status,message,query,continent,continentCode,country,countryCode,regionName,city,district,zip,lat,lon,timezone,offset,currency,isp,org,as,asname,reverse,mobile,proxy,hosting"
    let r = req("http://ip-api.com/json/\(t)?fields=\(fields)", timeout: 4)
    if !r.success { g.status = r.type; g.error = r.error; return g }
    let d = jd(r.json)
    if js(d["status"]) == "success" {
        let cc = js(d["countryCode"])
        let fb = CONTINENT_MAP[cc] ?? ("Bilinmiyor", "UNK")
        g.status = "SUCCESS"; g.ip = js(d["query"]); g.country = js(d["country"]); g.countryCode = cc
        g.continent = (d["continent"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fb.0
        g.continentCode = (d["continentCode"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fb.1
        g.capital = COUNTRY_CAPITALS[cc] ?? NONE
        g.region = js(d["regionName"]); g.city = js(d["city"])
        g.district = (d["district"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? NONE
        g.zip = (d["zip"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? NONE
        g.lat = js(d["lat"]); g.lon = js(d["lon"]); g.timezone = js(d["timezone"])
        if let off = d["offset"] as? NSNumber { g.utcDiff = String(format: "UTC %+.1f", off.doubleValue / 3600) } else { g.utcDiff = g.timezone }
        g.currency = (d["currency"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? NONE
        g.isp = js(d["isp"]); g.org = js(d["org"]); g.asn = js(d["as"]); g.asname = js(d["asname"]); g.reverse = js(d["reverse"])
        g.proxy = jb(d["proxy"]); g.hosting = jb(d["hosting"]); g.mobile = jb(d["mobile"])
        return g
    }
    let msg = js(d["message"]); g.error = msg
    g.status = msg.lowercased().contains("range") ? "RESERVED" : "INVALID_IP"
    return g
}
struct Geo2 { var status = "ERROR", country = NONE, region = NONE, city = NONE, zip = NONE, isp = NONE, org = NONE, asn = NONE; var type: String? = nil }
func fetchSecondaryGeo(_ ip: String) -> Geo2 {
    var g = Geo2()
    let r = req("https://ipwho.is/\(ip)", timeout: 4)
    let d = jd(r.json)
    if r.success && jb(d["success"]) {
        let c = jd(d["connection"])
        g.status = "SUCCESS"; g.country = js(d["country"]); g.region = js(d["region"]); g.city = js(d["city"])
        g.zip = (d["postal"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? NONE
        g.isp = js(c["isp"]); g.org = js(c["org"]); g.asn = "AS\(js(c["asn"]))"; g.type = js(c["type"])
    } else { g.status = r.type }
    return g
}
struct Geo3 { var status = "ERROR", country = NONE, region = NONE, city = NONE, currency = NONE, postal = NONE }
func fetchTertiaryGeo(_ ip: String) -> Geo3 {
    var g = Geo3()
    let r = req("https://ipapi.co/\(ip)/json/", timeout: 4)
    if r.success, let d = r.json as? [String: Any], d["error"] == nil {
        g.status = "SUCCESS"; g.country = js(d["country_name"]); g.region = js(d["region"]); g.city = js(d["city"])
        g.currency = js(d["currency"]); g.postal = js(d["postal"])
    } else { g.status = r.type }
    return g
}
struct GreyNoise { var status = "ERROR", noise = false, riot = false, classification = NONE, actor = NONE }
func fetchGreyNoise(_ ip: String) -> GreyNoise {
    var g = GreyNoise()
    var h = [String: String](); if let k = apiKey("GREYNOISE_KEY") { h["key"] = k }
    let r = req("https://api.greynoise.io/v3/community/\(ip)", timeout: 3.5, headers: h)
    if r.success, let d = r.json as? [String: Any], d["noise"] != nil {
        g.status = "FOUND"; g.noise = jb(d["noise"]); g.riot = jb(d["riot"]); g.classification = js(d["classification"])
        g.actor = (d["actor"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? NONE
    } else { g.status = r.type }
    return g
}
struct ThreatFox { var status = "ERROR", has = false; var count: Int? = nil; var malware = [String]() }
func fetchThreatFox(_ ip: String) -> ThreatFox {
    var t = ThreatFox()
    var h = [String: String](); if let k = apiKey("ABUSECH_KEY") { h["Auth-Key"] = k }
    let r = req("https://threatfox-api.abuse.ch/api/v1/", timeout: 3.5, method: "POST",
                payload: ["query": "search_ioc", "search_term": ip, "exact_match": false], headers: h)
    if r.success, let d = r.json as? [String: Any] {
        let q = js(d["query_status"])
        if q == "ok" {
            let iocs = ja(d["data"]).map { jd($0) }.filter { i in
                let s = js(i["ioc"], ""); return s == ip || s.hasPrefix(ip + ":") || s.hasPrefix("[" + ip + "]")
            }
            if !iocs.isEmpty {
                t.status = "SUCCESS"; t.has = true; t.count = iocs.count
                t.malware = Array(Set(iocs.compactMap { ($0["malware_printable"] as? String).flatMap { $0.isEmpty ? nil : $0 } }))
                return t
            }
            t.status = "NOT_FOUND"; t.count = 0; return t
        } else if q == "no_result" { t.status = "NOT_FOUND"; t.count = 0; return t }
    }
    t.status = r.type; return t
}
struct Pulsedive { var status = "ERROR", risk = NONE; var threats = [String]() }
func fetchPulsedive(_ ip: String) -> Pulsedive {
    var p = Pulsedive()
    var u = "https://pulsedive.com/api/info.php?indicator=\(ip.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ip)"
    if let k = apiKey("PULSEDIVE_KEY") { u += "&key=\(k)" }
    let r = req(u, timeout: 3.5)
    if r.success, let d = r.json as? [String: Any], d["risk"] != nil {
        p.status = "SUCCESS"; p.risk = js(d["risk"], "none")
        p.threats = ja(d["threats"]).compactMap { jd($0)["name"] as? String }
    } else { p.status = r.type }
    return p
}
struct OTX { var status = "ERROR"; var pulses: Int? = nil; var flagged = false }
func fetchOTX(_ ip: String) -> OTX {
    var o = OTX()
    let r = req("https://otx.alienvault.com/api/v1/indicators/\(ip.contains(":") ? "IPv6" : "IPv4")/\(ip)/general", timeout: 3.5)
    if r.success, let d = r.json as? [String: Any] {
        let c = ji(jd(d["pulse_info"])["count"]) ?? 0
        o.status = "SUCCESS"; o.pulses = c; o.flagged = c > 0
    } else { o.status = r.type }
    return o
}
struct Tor { var status = "ERROR", isTor = false, isExit = false }
func checkTor(_ ip: String) -> Tor {
    var t = Tor()
    let r = req("https://onionoo.torproject.org/details?search=\(ip.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ip)", timeout: 4)
    if r.success, let d = r.json as? [String: Any] {
        for relay in ja(d["relays"]) {
            let rl = jd(relay); var addrs = [String]()
            for a in ja(rl["or_addresses"]) + ja(rl["exit_addresses"]) {
                let s = "\(a)"
                if s.hasPrefix("[") { if let e = s.firstIndex(of: "]") { addrs.append(String(s[s.index(after: s.startIndex)..<e])) } }
                else if s.filter({ $0 == ":" }).count == 1, let li = s.lastIndex(of: ":") { addrs.append(String(s[..<li])) }
                else { addrs.append(s) }
            }
            if addrs.contains(ip) { t.status = "SUCCESS"; t.isTor = true; t.isExit = ja(rl["flags"]).contains { ($0 as? String) == "Exit" }; return t }
        }
        t.status = "NOT_FOUND"; return t
    }
    t.status = r.type; return t
}
struct InternetDB { var status = "ERROR"; var ports = [Int](), hostnames = [String](), tags = [String](), vulns = [String](), cpes = [String]() }
func fetchInternetDB(_ ip: String) -> InternetDB {
    var o = InternetDB()
    let r = req("https://internetdb.shodan.io/\(ip)", timeout: 4)
    if r.success, let d = r.json as? [String: Any] {
        o.status = "SUCCESS"; o.ports = ja(d["ports"]).compactMap { ji($0) }
        o.hostnames = ja(d["hostnames"]).compactMap { $0 as? String }; o.tags = ja(d["tags"]).compactMap { $0 as? String }
        o.vulns = ja(d["vulns"]).compactMap { $0 as? String }; o.cpes = ja(d["cpes"]).compactMap { $0 as? String }
    } else { o.status = r.type }
    return o
}
struct AbuseIPDB { var status = "AUTH_REQUIRED"; var score: Int? = nil, reports: Int? = nil; var last = NONE, usage = NONE }
func fetchAbuseIPDB(_ ip: String) -> AbuseIPDB {
    var o = AbuseIPDB()
    guard let key = apiKey("ABUSEIPDB_KEY") else { return o }
    let r = req("https://api.abuseipdb.com/api/v2/check?ipAddress=\(ip.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ip)&maxAgeInDays=90",
                timeout: 5, headers: ["Key": key, "Accept": "application/json"])
    if r.success, let d = r.json as? [String: Any] {
        let x = jd(d["data"])
        o.status = "SUCCESS"; o.score = ji(x["abuseConfidenceScore"]); o.reports = ji(x["totalReports"])
        o.last = (x["lastReportedAt"] as? String) ?? NONE; o.usage = (x["usageType"] as? String) ?? NONE
    } else { o.status = r.type }
    return o
}
struct VT { var status = "AUTH_REQUIRED"; var malicious: Int? = nil, suspicious: Int? = nil, harmless: Int? = nil, reputation: Int? = nil }
func fetchVT(_ ip: String) -> VT {
    var o = VT()
    guard let key = apiKey("VIRUSTOTAL_KEY") else { return o }
    let r = req("https://www.virustotal.com/api/v3/ip_addresses/\(ip)", timeout: 6, headers: ["x-apikey": key])
    if r.success, let d = r.json as? [String: Any] {
        let a = jd(jd(d["data"])["attributes"]); let s = jd(a["last_analysis_stats"])
        o.status = "SUCCESS"; o.malicious = ji(s["malicious"]); o.suspicious = ji(s["suspicious"]); o.harmless = ji(s["harmless"]); o.reputation = ji(a["reputation"])
    } else { o.status = r.type }
    return o
}
struct DNSBL { var status = NONE, checked = 0, refused = 0; var listed = [String]() }
func checkDNSBL(_ ip: String) -> DNSBL {
    var o = DNSBL()
    if PROXY_ACTIVE { o.status = PROXY_NA; return o }
    guard let obj = IPAddr(ip) else { o.status = "INVALID_IP"; return o }
    if !obj.isGlobal { o.status = "SKIPPED"; return o }
    let rev: String; let zones: [String]
    if !obj.v6 { rev = obj.bytes.reversed().map { String($0) }.joined(separator: "."); zones = DNSBL_ZONES_V4 }
    else { rev = obj.bytes.flatMap { [String($0 >> 4, radix: 16), String($0 & 0xf, radix: 16)] }.reversed().joined(separator: "."); zones = DNSBL_ZONES_V6 }
    let rs = parallelMap(zones, workers: 8) { z -> (String, String?) in (z, sysResolve("\(rev).\(z)").v4.first) }
    for r in rs.compactMap({ $0 }) {
        o.checked += 1
        if let a = r.1 { if a.hasPrefix("127.255.255.") { o.refused += 1 } else if a.hasPrefix("127.") { o.listed.append("\(r.0) (\(a))") } }
    }
    o.status = o.checked > 0 ? "SUCCESS" : "NETWORK_ERROR"
    return o
}
struct RevIP { var status = "ERROR"; var domains = [String]() }
func fetchReverseIP(_ ip: String) -> RevIP {
    var o = RevIP()
    let r = req("https://api.hackertarget.com/reverseiplookup/?q=\(ip.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ip)", timeout: 6, parseJSON: false, maxBytes: 300000)
    if r.success {
        let txt = r.text.trimmingCharacters(in: .whitespacesAndNewlines); let low = txt.lowercased()
        if txt.isEmpty || low.contains("no records") { o.status = "NOT_FOUND"; return o }
        if low.hasPrefix("error") || low.contains("api count exceeded") { o.status = "RATE_LIMIT"; return o }
        o.status = "SUCCESS"
        o.domains = txt.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.contains(" ") }
    } else { o.status = r.type }
    return o
}
struct BGP { var status = NONE; var announced: Bool? = nil; var prefix = NONE; var asns = [String](); var rpki = NONE, neighbours = NONE; var prefixCount = NONE }
func fetchBGP(_ ip: String) -> BGP {
    var o = BGP()
    let enc = ip.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ip
    let r = req("https://stat.ripe.net/data/prefix-overview/data.json?resource=\(enc)", timeout: 6)
    guard r.success, let top = r.json as? [String: Any] else { o.status = r.type; return o }
    let d = jd(top["data"]); o.status = "SUCCESS"
    o.announced = d["announced"] == nil ? nil : jb(d["announced"]); o.prefix = js(d["resource"])
    let asns = ja(d["asns"]).map { jd($0) }
    o.asns = asns.map { "AS\(js($0["asn"])) (\(js($0["holder"])))" }
    if let first = asns.first.flatMap({ ji($0["asn"]) }) {
        if o.prefix != NONE {
            let pe = o.prefix.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "/:").union(.alphanumerics)) ?? o.prefix
            let r2_ = req("https://stat.ripe.net/data/rpki-validation/data.json?resource=AS\(first)&prefix=\(pe)", timeout: 6)
            if r2_.success { o.rpki = js(jd(jd(r2_.json)["data"])["status"]) }
        }
        let r3 = req("https://stat.ripe.net/data/asn-neighbours/data.json?resource=AS\(first)", timeout: 6)
        if r3.success {
            let nc = jd(jd(jd(r3.json)["data"])["neighbour_counts"])
            o.neighbours = "Upstream(left): \(js(nc["left"])) | Downstream(right): \(js(nc["right"])) | Benzersiz: \(js(nc["unique"]))"
        }
        let r4 = req("https://stat.ripe.net/data/announced-prefixes/data.json?resource=AS\(first)", timeout: 8)
        if r4.success { o.prefixCount = "\(ja(jd(jd(r4.json)["data"])["prefixes"]).count)" }
    }
    return o
}

// MARK: - RDAP / WHOIS
func vcardItems(_ ent: [String: Any]) -> [[Any]] {
    let vc = ja(ent["vcardArray"]); guard vc.count > 1, let items = vc[1] as? [Any] else { return [] }
    return items.compactMap { $0 as? [Any] }
}
func vcardField(_ ent: [String: Any], _ field: String) -> String? {
    for a in vcardItems(ent) where a.count > 3 && (a[0] as? String) == field {
        if let l = a[3] as? [Any] { return l.compactMap { $0 as? String }.filter { !$0.isEmpty }.joined(separator: " ") }
        return "\(a[3])"
    }
    return nil
}
func vcardEmail(_ ents: [Any], _ depth: Int = 0) -> String? {
    if depth > 5 { return nil }
    for e in ents {
        let ent = jd(e)
        for a in vcardItems(ent) where a.count > 3 && (a[0] as? String) == "email" { if let s = a[3] as? String, s.contains("@") { return s } }
        if let f = vcardEmail(ja(ent["entities"]), depth + 1) { return f }
    }
    return nil
}
func vcardEmailRole(_ ents: [Any], _ role: String, _ depth: Int = 0) -> String? {
    if depth > 5 { return nil }
    for e in ents {
        let ent = jd(e)
        if ja(ent["roles"]).map({ "\($0)".lowercased() }).contains(role) {
            for a in vcardItems(ent) where a.count > 3 && (a[0] as? String) == "email" { if let s = a[3] as? String, s.contains("@") { return s } }
        }
        if let f = vcardEmailRole(ja(ent["entities"]), role, depth + 1) { return f }
    }
    return nil
}
func parseRdapEvents(_ events: [Any]) -> (String, String, String) {
    var c = NONE, u = NONE, x = NONE
    for e in events {
        let ev = jd(e); let a = js(ev["eventAction"], "").lowercased(); let d = js(ev["eventDate"])
        if a.contains("registration") || a.contains("created") { c = d }
        else if a.contains("last changed") || a.contains("updated") || a.contains("modified") { u = d }
        else if a.contains("expiration") || a.contains("expired") { x = d }
    }
    return (c, u, x)
}
struct RdapIP {
    var status = "API_ERROR", netName = NONE, cidr = NONE, abuse = NONE, server = NONE, created = NONE, updated = NONE, expiry = NONE
    var allocatedTo = NONE, allocType = NONE, rir = NONE, startIP = NONE, endIP = NONE, total = NONE, country = NONE
}
func getRdapIP(_ ip: String) -> RdapIP {
    var o = RdapIP()
    guard isValidIP(ip) else { o.status = "INVALID_IP"; return o }
    let urls = [("https://rdap.org/ip/\(ip)", "AUTO"), ("https://rdap.arin.net/registry/ip/\(ip)", "ARIN"), ("https://rdap.db.ripe.net/ip/\(ip)", "RIPE NCC"),
                ("https://rdap.apnic.net/ip/\(ip)", "APNIC"), ("https://rdap.lacnic.net/rdap/ip/\(ip)", "LACNIC"), ("https://rdap.afrinic.net/rdap/ip/\(ip)", "AFRINIC")]
    for (url, label) in urls {
        let r = req(url, timeout: 4)
        guard r.success, let d = r.json as? [String: Any], d["name"] != nil || d["handle"] != nil else { continue }
        let blob = (js(d["port43"], "") + " " + r.finalURL).lowercased()
        var rir = label == "AUTO" ? NONE : label
        for (k, n) in [("arin", "ARIN"), ("ripe", "RIPE NCC"), ("apnic", "APNIC"), ("lacnic", "LACNIC"), ("afrinic", "AFRINIC")] where blob.contains(k) { rir = n; break }
        o.status = "SUCCESS"; o.rir = rir; o.server = url
        o.netName = d["name"] != nil ? js(d["name"]) : js(d["handle"])
        let ents = ja(d["entities"]); o.allocatedTo = js(d["handle"])
        for e in ents { if let fn = vcardField(jd(e), "fn"), !fn.isEmpty { o.allocatedTo = fn; break } }
        let st = ja(d["status"]).map { "\($0)" }.joined(separator: " / ")
        o.allocType = (d["type"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (st.isEmpty ? "Tahsis Edilmiş (Allocated)" : st)
        if let c = ja(d["cidr0_cidrs"]).first.map({ jd($0) }) {
            let pfx = (c["v4prefix"] as? String) ?? (c["v6prefix"] as? String)
            if let p = pfx, let l = ji(c["length"]), let a = IPAddr(p) {
                o.cidr = "\(p)/\(l)"
                let m = maskBytes(l, a.bytes.count)
                let start = zip(a.bytes, m).map { $0 & $1 }, end = zip(start, m).map { $0 | ~$1 }
                o.startIP = IPAddr(bytes: start).compressed; o.endIP = IPAddr(bytes: end).compressed
                o.total = pow2String(a.bytes.count * 8 - l)
            }
        }
        if let sa = (d["startAddress"] as? String)?.components(separatedBy: "/")[0], let ea = d["endAddress"] as? String,
           let sao = IPAddr(sa), let eao = IPAddr(ea), sao.bytes.count == eao.bytes.count {
            o.startIP = sao.compressed; o.endIP = eao.compressed; o.total = bigDiffPlus1(sao.bytes, eao.bytes)
            if o.cidr == NONE && !sao.v6 { o.cidr = summarizeV4(v4Int(sao), v4Int(eao)).prefix(3).joined(separator: ", ") }
        }
        o.abuse = vcardEmailRole(ents, "abuse") ?? vcardEmail(ents) ?? NONE
        (o.created, o.updated, o.expiry) = parseRdapEvents(ja(d["events"]))
        o.country = js(d["country"])
        return o
    }
    return o
}
struct RdapDomain { var status = NONE, registrar = NONE, registrant = NONE, created = NONE, updated = NONE, expiry = NONE, dnssec = NONE, abuse = NONE; var statuses = [String](), ns = [String]() }
func getRdapDomain(_ domain: String) -> RdapDomain {
    var o = RdapDomain()
    let r = req("https://rdap.org/domain/\(domain.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? domain)", timeout: 7)
    guard r.success, let d = r.json as? [String: Any] else { o.status = r.type; return o }
    o.status = "SUCCESS"; (o.created, o.updated, o.expiry) = parseRdapEvents(ja(d["events"]))
    o.statuses = ja(d["status"]).map { "\($0)" }
    o.ns = ja(d["nameservers"]).compactMap { (jd($0)["ldhName"] as? String)?.lowercased() }
    o.dnssec = jb(jd(d["secureDNS"])["delegationSigned"]) ? "İmzalı (DNSSEC Aktif)" : "İmzasız (DNSSEC Yok)"
    let ents = ja(d["entities"])
    for e in ents {
        let ent = jd(e); let roles = ja(ent["roles"]).map { "\($0)".lowercased() }
        let fn = vcardField(ent, "fn") ?? vcardField(ent, "org")
        if roles.contains("registrar"), let f = fn { o.registrar = f }
        if roles.contains("registrant"), let f = fn { o.registrant = f }
    }
    o.abuse = vcardEmailRole(ents, "abuse") ?? NONE
    return o
}
func whoisRaw(_ server: String, _ query: String, timeout: Double = 6) -> String {
    if PROXY_ACTIVE { return "" }
    let c = tcpConnect(server, 43, timeout: timeout, numeric: false)
    if c.fd < 0 { logDebug("WHOIS hatası (\(server))"); return "" }
    defer { close(c.fd) }
    sockSend(c.fd, query + "\r\n")
    var all = Data(); var buf = [UInt8](repeating: 0, count: 4096)
    while all.count < 200000 { let n = recv(c.fd, &buf, 4096, 0); if n <= 0 { break }; all.append(contentsOf: buf[0..<n]) }
    return String(decoding: all, as: UTF8.self)
}
func whoisDomain(_ domain: String) -> (server: String, text: String) {
    if PROXY_ACTIVE { return (PROXY_NA, "") }
    let tld = domain.components(separatedBy: ".").last ?? domain
    let iana = whoisRaw("whois.iana.org", tld)
    guard let m = rx1(#"^whois:\s*(\S+)"#, iana, ML), !m[1].isEmpty else { return (NONE, "") }
    let server = m[1]; var text = whoisRaw(server, domain)
    if let m2 = rx1(#"Registrar WHOIS Server:\s*(\S+)"#, text), m2[1].lowercased() != server.lowercased() {
        let extra = whoisRaw(m2[1], domain); if !extra.isEmpty { text += "\n" + extra }
    }
    return (server, text)
}
struct WhoisF { var registrar = NONE, created = NONE, expiry = NONE, updated = NONE, dnssec = NONE, org = NONE, country = NONE; var ns = [String](), statuses = [String]() }
func parseWhois(_ text: String) -> WhoisF {
    var o = WhoisF(); if text.isEmpty { return o }
    func first(_ ps: [String]) -> String {
        for p in ps { if let m = rx1(p, text, ML), !m[1].trimmingCharacters(in: .whitespaces).isEmpty { return m[1].trimmingCharacters(in: .whitespaces) } }
        return NONE
    }
    o.registrar = first([#"^Registrar:\s*(.+)$"#, #"^Sponsoring Registrar:\s*(.+)$"#])
    o.created = first([#"^Creation Date:\s*(.+)$"#, #"^Created on\.*:\s*(.+)$"#, #"^Registered on:\s*(.+)$"#])
    o.expiry = first([#"Registry Expiry Date:\s*(.+)$"#, #"^Expires on\.*:\s*(.+)$"#, #"^Expiry date:\s*(.+)$"#])
    o.updated = first([#"^Updated Date:\s*(.+)$"#, #"^Last updated:\s*(.+)$"#])
    o.dnssec = first([#"^DNSSEC:\s*(.+)$"#])
    o.org = first([#"^Registrant Organi[sz]ation:\s*(.+)$"#]); o.country = first([#"^Registrant Country:\s*(.+)$"#])
    o.ns = Array(Set(rxMatches(#"^Name Server:\s*(\S+)"#, text, ML).map { var s = $0[1].lowercased(); while s.hasSuffix(".") { s.removeLast() }; return s })).sorted()
    o.statuses = Array(Set(rxMatches(#"^Domain Status:\s*(.+)$"#, text, ML).map { String($0[1].trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "") })).sorted()
    return o
}
struct EmailSec { var spf = NONE, spfPolicy = NONE, dmarc = NONE, dmarcPolicy = NONE, mta = NONE, bimi = NONE, grade = NONE; var dkim = [String](), caa = [String]() }
func fetchEmailSec(_ domain: String) -> EmailSec {
    var i = EmailSec()
    for r in dohQuery(domain, "TXT").records where r.lowercased().hasPrefix("v=spf1") { i.spf = r }
    if i.spf != NONE {
        let pm = ["-": "Sert (-all)", "~": "Yumuşak (~all)", "?": "Nötr (?all)", "+": "TEHLİKELİ (+all)"]
        if let m = rx1(#"([~\-\+\?])all"#, i.spf, []) { i.spfPolicy = pm[m[1]] ?? NONE }
        else { i.spfPolicy = i.spf.contains("redirect=") ? "redirect" : NONE }
    }
    for r in dohQuery("_dmarc.\(domain)", "TXT").records where r.uppercased().hasPrefix("V=DMARC1") {
        i.dmarc = r; i.dmarcPolicy = rx1(#"\bp=(\w+)"#, r)?[1].lowercased() ?? NONE
    }
    let ds = parallelMap(DKIM_SELECTORS, workers: 6) { sel -> String? in
        dohQuery("\(sel)._domainkey.\(domain)", "TXT").records.contains { $0.lowercased().contains("v=dkim1") || $0.lowercased().contains("p=") } ? sel : nil
    }
    i.dkim = ds.compactMap { $0 ?? nil }
    if let m = dohQuery("_mta-sts.\(domain)", "TXT").records.first { i.mta = m }
    if let b = dohQuery("default._bimi.\(domain)", "TXT").records.first { i.bimi = b }
    i.caa = dohQuery(domain, "CAA").records
    var score = 0
    if i.spf != NONE { score += 1 }
    if i.spfPolicy.hasPrefix("Sert") || i.spfPolicy.hasPrefix("Yumuşak") { score += 1 }
    if i.dmarc != NONE { score += 1 }
    if ["reject", "quarantine"].contains(i.dmarcPolicy) { score += 1 }
    if !i.dkim.isEmpty { score += 1 }
    i.grade = ["ÇOK ZAYIF", "ZAYIF", "ZAYIF", "ORTA", "İYİ", "ÇOK İYİ"][score]
    return i
}
struct SubInfo { var count = 0; var items = [(String, String?)](); var sources = [String]() }
func enumerateSubdomains(_ domain: String) -> SubInfo {
    var subs = [String: String]()   // "" = bilinmiyor
    var sources = [String]()
    let r = req("https://crt.sh/?q=%25.\(domain)&output=json", timeout: 12, parseJSON: false, maxBytes: 3_000_000)
    if r.success {
        var any = false
        for m in rxMatches(#""name_value":"(.*?)""#, r.text, []) {
            for n0 in m[1].components(separatedBy: "\\n") {
                var n = n0.trimmingCharacters(in: .whitespaces).lowercased()
                if n.hasPrefix("*.") { n = String(n.dropFirst(2)) }
                if n.hasSuffix(domain) && rxTest(#"^[a-z0-9_.\-]+$"#, n, []) { if subs[n] == nil { subs[n] = "" }; any = true }
            }
        }
        if any { sources.append("crt.sh") }
    }
    let ht = req("https://api.hackertarget.com/hostsearch/?q=\(domain)", timeout: 8, parseJSON: false, maxBytes: 500000)
    if ht.success, !ht.text.prefix(20).lowercased().contains("error"), !ht.text.lowercased().contains("exceeded") {
        for line in ht.text.components(separatedBy: .newlines) where line.contains(",") {
            let p = line.split(separator: ",", maxSplits: 1).map(String.init)
            let host = p[0].trimmingCharacters(in: .whitespaces).lowercased()
            if host.hasSuffix(domain) {
                let a = p.count > 1 ? p[1].trimmingCharacters(in: .whitespaces) : ""
                subs[host] = isValidIP(a) ? a : (subs[host] ?? "")
                if !sources.contains("hackertarget") { sources.append("hackertarget") }
            }
        }
    }
    let names = subs.keys.sorted()
    let toRes = Array(names.prefix(25))
    let rs = parallelMap(toRes, workers: 8) { n -> (String, String?) in
        if let a = subs[n], !a.isEmpty { return (n, a) }
        let s = sysResolve(n); return (n, s.v4.first ?? s.v6.first)
    }
    var resolved = [String: String?]()
    for x in rs.compactMap({ $0 }) { resolved[x.0] = x.1 }
    for n in names.dropFirst(25) { resolved[n] = (subs[n] ?? "").isEmpty ? nil : subs[n] }
    return SubInfo(count: names.count, items: names.map { ($0, resolved[$0] ?? nil) }, sources: sources)
}

// MARK: - Risk skoru
struct Risk { var score = 0; var level = ""; var display = ""; var factors = [String]() }
func detectAnycast(_ ip: String, _ asStr: String, _ org: String) -> Bool {
    if KNOWN_ANYCAST.contains(ip) { return true }
    if let m = rx1(#"^AS(\d+)"#, asStr, []), let n = Int(m[1]), ANYCAST_ASNS.contains(n) { return true }
    let o = org.uppercased()
    return ["GOOGLE", "CLOUDFLARE", "AKAMAI", "FASTLY"].contains { o.contains($0) && o.contains("ANYCAST") }
}
func calculateRisk(proxy: Bool, hosting: Bool, tor: Bool, tf: ThreatFox, pdRisk: String, otx: OTX, failures: Int,
                   gn: GreyNoise, idb: InternetDB, bl: DNSBL, ab: AbuseIPDB, vt: VT, exposed: [Exposed]) -> Risk {
    var score = 0; var f = [String]()
    if tor { score += 30; f.append("Ağ Nitelik Kanıtı: IP adresi Tor düğümüdür (+30)") }
    else if proxy { score += 10; f.append("Ağ Nitelik Kanıtı: IP Proxy/VPN olarak işaretlendi (+10)") }
    if hosting { score += 5; f.append("Ağ Nitelik Kanıtı: Veri merkezi / Hosting IP bloğu (+5)") }
    if tf.status == "SUCCESS" && tf.has { score += 45; f.append("ThreatFox Kanıtı: Zararlı IOC kaydı tespit edildi (+45)") }
    if ["high", "critical"].contains(pdRisk) { score += 25; f.append("Pulsedive İntel: Yüksek risk göstergesi [\(pdRisk)] (+25)") }
    if otx.status == "SUCCESS" && otx.flagged { score += 15; f.append("AlienVault OTX İntel: OTX Intelligence üzerinde kayıt tespit edildi (+15)") }
    if gn.classification == "malicious" { score += 20; f.append("GreyNoise İntel: IP 'malicious' olarak sınıflandırıldı (+20)") }
    if idb.status == "SUCCESS" && !idb.vulns.isEmpty { score += 10; f.append("Shodan InternetDB: \(idb.vulns.count) olası CVE eşleşmesi (doğrulanmamış) (+10)") }
    if !bl.listed.isEmpty { let a = min(30, 10 * bl.listed.count); score += a; f.append("DNSBL Kanıtı: \(bl.listed.count) kara listede kayıtlı (+\(a))") }
    if ab.status == "SUCCESS", let s = ab.score {
        if s >= 50 { score += 25; f.append("AbuseIPDB: Güven skoru \(s)/100 (+25)") }
        else if s >= 25 { score += 10; f.append("AbuseIPDB: Güven skoru \(s)/100 (+10)") }
    }
    if vt.status == "SUCCESS", let m = vt.malicious, m > 0 { let a = m >= 3 ? 25 : 10; score += a; f.append("VirusTotal: \(m) motor zararlı işaretledi (+\(a))") }
    if exposed.contains(where: { $0.severity == "Kritik" }) { score += 10; f.append("Port Analizi: Kritik seviyede açık servis tespit edildi (+10)") }
    else if exposed.contains(where: { $0.severity == "Yüksek" }) { score += 5; f.append("Port Analizi: Yüksek riskli açık servis tespit edildi (+5)") }
    score = max(0, min(100, score))
    let level = score >= 70 ? "YÜKSEK RİSK / TEHDİT KANITI" : score >= 35 ? "ORTA RİSK" : failures > 2 ? "VERİ YETERSİZ / SINIRLI ANALİZ"
        : failures > 0 ? "TEHDİT KAYDI BULUNAMADI / KISMİ VERİ" : "TEMİZ / DÜŞÜK TEHDİT BULGUSU"
    return Risk(score: score, level: level, display: "\(score)/100 [Custom Heuristic Risk Score: \(level)]",
                factors: f.isEmpty ? ["Doğrulanmış herhangi bir tehdit kanıtı tespit edilmedi."] : f)
}

// MARK: - Raporlar
func printDomainReport(_ domain: String, _ res: Resolved) {
    printSection("ALAN ADI ÇÖZÜMLEME (DOMAIN → IP)")
    printKV("Hedef Alan Adı", domain); printKV("Çözümleme Yöntemi", res.method)
    printKV("IPv4 Adresleri (A)", res.v4); printKV("IPv6 Adresleri (AAAA)", res.v6); printKV("CNAME Zinciri", res.cname)
    emit("[*] Alan adı istihbaratı toplanıyor (RDAP / WHOIS / DNS / E-posta / Subdomain)...", .yellow)
    let fR = Fut { getRdapDomain(domain) }, fW = Fut { whoisDomain(domain) }, fM = Fut { fetchEmailSec(domain) }, fS = Fut { enumerateSubdomains(domain) }
    let types = ["A", "AAAA", "MX", "NS", "TXT", "CNAME", "SOA", "CAA", "DS"]
    let fD = Fut { parallelMap(types, workers: 9) { dohQuery(domain, $0) } }
    let rdap = fR.get(RdapDomain()); let whois = fW.get((NONE, "")); let mail = fM.get(EmailSec()); let subs = fS.get(SubInfo())
    let dnsRaw = fD.get([])
    var dns = [String: DoH](); for (i, t) in types.enumerated() { dns[t] = i < dnsRaw.count ? (dnsRaw[i] ?? DoH()) : DoH() }
    let wf = parseWhois(whois.text)
    func pick(_ a: String, _ b: String) -> String { a != NONE ? a : b }
    printSection("ALAN ADI KAYIT BİLGİLERİ (RDAP / WHOIS)")
    printKV("RDAP Durumu", rdap.status)
    printKV("Registrar (Kayıt Kuruluşu)", pick(rdap.registrar, wf.registrar))
    printKV("Kayıt Sahibi (Registrant)", pick(rdap.registrant, wf.org))
    printKV("Kayıt Sahibi Ülkesi", wf.country)
    printKV("Oluşturulma Tarihi", pick(rdap.created, wf.created)); printKV("Son Güncelleme", pick(rdap.updated, wf.updated))
    printKV("Bitiş Tarihi", pick(rdap.expiry, wf.expiry))
    printKV("Alan Adı Durumları", rdap.statuses.isEmpty ? wf.statuses : rdap.statuses)
    printKV("Kayıtlı Name Server'lar", rdap.ns.isEmpty ? wf.ns : rdap.ns)
    printKV("DNSSEC", pick(rdap.dnssec, wf.dnssec)); printKV("Abuse E-postası", rdap.abuse); printKV("WHOIS Sunucusu (Port 43)", whois.server)
    printSection("DNS KAYITLARI (DoH - TÜM TİPLER)")
    for t in ["A", "AAAA", "MX", "NS", "TXT", "CNAME", "SOA", "CAA"] {
        let r = dns[t] ?? DoH(); printKV("\(t) Kayıtları (TTL: \(r.ttl))", r.records.isEmpty ? NONE : r.records)
    }
    printKV("DS Kaydı (DNSSEC Zinciri)", (dns["DS"]?.records.isEmpty ?? true) ? "Yok" : "Mevcut (Zincir Aktif)")
    printKV("DNS Yanıt Kodu", dns["A"]?.rcode ?? NONE)
    printSection("E-POSTA GÜVENLİĞİ (SPF / DKIM / DMARC)")
    printKV("SPF Kaydı", mail.spf); printKV("SPF Politikası", mail.spfPolicy); printKV("DMARC Kaydı", mail.dmarc)
    printKV("DMARC Politikası", mail.dmarcPolicy); printKV("Bulunan DKIM Selector'lar", mail.dkim.isEmpty ? NONE : mail.dkim)
    printKV("MTA-STS", mail.mta); printKV("BIMI", mail.bimi); printKV("CAA (Sertifika Yetkilisi Kısıtı)", mail.caa.isEmpty ? NONE : mail.caa)
    printKV("E-posta Güvenlik Değerlendirmesi", mail.grade)
    printSection("ALT ALAN ADLARI (SUBDOMAIN KEŞFİ - PASİF)")
    let cozumsuz = PROXY_ACTIVE ? "veri yok (proxy modunda çözülmedi)" : "çözülemedi"
    printKV("Kaynaklar", subs.sources.isEmpty ? NONE : subs.sources)
    printListLimited("Bulunan Alt Alan Adları", subs.items.map { "\($0.0) -> \($0.1 ?? cozumsuz)" }, limit: 40)
}

func runIPAnalysis(_ target: String, _ domain: String?) {
    guard isValidIP(target) else { emit("[!] HATA: Geçersiz IP adresi: '\(target)'.", .red); return }
    emit("[*] Coğrafi ve ağ verisi alınıyor...", .yellow)
    var g1 = fetchPrimaryGeo(target)
    switch g1.status {
    case "SUCCESS": break
    case "RESERVED":
        emit("[i] Yerel/özel aralıkta bir adres: coğrafi veri yok, ağ analizi sürdürülüyor.", .yellow); g1 = fallbackGeo(target, g1.error)
    case "INVALID_IP": emit("[!] HATA: Hedef IP geçersiz.", .red); return
    default:
        emit("[i] Birincil coğrafi servise erişilemedi (\(g1.status)); yedek kaynaklarla devam ediliyor.", .yellow); g1 = fallbackGeo(target, g1.status)
    }
    let ipAddr = g1.ip != NONE ? g1.ip : target
    let core = coreIPInfo(ipAddr)
    let anycast = detectAnycast(ipAddr, g1.asn, g1.org)

    if PROXY_ACTIVE { emit("[i] Port taraması: \(PROXY_NA)", .yellow) }
    else { emit("[*] Port taraması yapılıyor (\(COMMON_SERVICES.count) port)...", .yellow) }
    let scan = fastPortScan(ipAddr)
    let exposed = analyzeExposed(scan.results)

    emit("[*] Tehdit istihbaratı, DNS, BGP, web ve TLS verileri toplanıyor...", .yellow)
    let hostForDNS: String? = domain ?? g1.reverse
    let webPorts: [Int] = PROXY_ACTIVE ? [80, 443] : scan.open
    let fG2 = Fut { fetchSecondaryGeo(ipAddr) }, fG3 = Fut { fetchTertiaryGeo(ipAddr) }
    let fPing = Fut { measurePing(ipAddr, scan.open, scan.banners) }, fTor = Fut { checkTor(ipAddr) }
    let fGN = Fut { fetchGreyNoise(ipAddr) }, fTF = Fut { fetchThreatFox(ipAddr) }, fPD = Fut { fetchPulsedive(ipAddr) }
    let fOTX = Fut { fetchOTX(ipAddr) }, fRdap = Fut { getRdapIP(ipAddr) }, fDNS = Fut { fetchAdvancedDNS(ipAddr, hostForDNS) }
    let fTR = Fut { traceroute(ipAddr) }, fWeb = Fut { fetchWebIntel(ipAddr, hostForDNS, webPorts, domain != nil) }
    let fIDB = Fut { fetchInternetDB(ipAddr) }, fBGP = Fut { fetchBGP(ipAddr) }, fBL = Fut { checkDNSBL(ipAddr) }
    let fAB = Fut { fetchAbuseIPDB(ipAddr) }, fVT = Fut { fetchVT(ipAddr) }, fRev = Fut { fetchReverseIP(ipAddr) }
    let g2 = fG2.get(Geo2()), g3 = fG3.get(Geo3()), ping = fPing.get(Ping()), tor = fTor.get(Tor())
    let gn = fGN.get(GreyNoise()), tf = fTF.get(ThreatFox()), pd = fPD.get(Pulsedive()), otx = fOTX.get(OTX())
    let rdap = fRdap.get(RdapIP()), dns = fDNS.get(DNSInfo()), tr = fTR.get(Trace()), web = fWeb.get([])
    let idb = fIDB.get(InternetDB()), bgp = fBGP.get(BGP()), bl = fBL.get(DNSBL()), ab = fAB.get(AbuseIPDB()), vt = fVT.get(VT()), rev = fRev.get(RevIP())

    if g1.status == "LOCAL" && g2.status == "SUCCESS" {
        g1.country = g2.country; g1.region = g2.region; g1.city = g2.city; g1.isp = g2.isp; g1.org = g2.org; g1.asn = g2.asn
    }
    let ok = ["SUCCESS", "FOUND", "NOT_FOUND", "AUTH_REQUIRED", "SKIPPED", "RATE_LIMIT"]
    let failures = [g2.status, g3.status, gn.status, tf.status, pd.status, otx.status, rdap.status].filter { !ok.contains($0) }.count
    var authNeeded = [String]()
    if tf.status == "AUTH_REQUIRED" { authNeeded.append("ThreatFox (ABUSECH_KEY)") }
    if pd.status == "AUTH_REQUIRED" { authNeeded.append("Pulsedive (PULSEDIVE_KEY)") }
    if gn.status == "AUTH_REQUIRED" { authNeeded.append("GreyNoise (GREYNOISE_KEY)") }
    if ab.status == "AUTH_REQUIRED" { authNeeded.append("AbuseIPDB (ABUSEIPDB_KEY)") }
    if vt.status == "AUTH_REQUIRED" { authNeeded.append("VirusTotal (VIRUSTOTAL_KEY)") }
    let risk = calculateRisk(proxy: g1.proxy, hosting: g1.hosting, tor: tor.isTor, tf: tf, pdRisk: pd.risk, otx: otx, failures: failures,
                             gn: gn, idb: idb, bl: bl, ab: ab, vt: vt, exposed: exposed)

    let bar = String(repeating: "=", count: 50)
    emit(""); emit(bar, .red); emit("      CYBER THREAT INTELLIGENCE ANALİZ RAPORU    ", .red); emit(bar, .red)
    printKV("Hedef IP Adresi", ipAddr)
    if let d = domain { printKV("İlişkili Alan Adı", d) }

    printSection("Temel IP Bilgileri & Doğrulama")
    printKV("IP Sürümü", core.version); printKV("Geçerlilik Durumu", core.valid ? "Geçerli IP Adresi (Valid)" : NONE)
    printKV("Genel (Public) IP Mi?", core.pub ? "Evet" : "Hayır")
    printKV("Özel (Private) / Yerel IP Mi?", core.priv ? "Evet" : "Hayır (Genel Ağ)")
    printKV("Ayrılmış / Rezerve Edilmiş Mi?", core.reserved ? "Evet" : "Hayır (Genel Kullanıma Açık)")
    printKV("Loopback / Multicast / Link-Local", "Loopback: \(pyBool(core.loopback)) | Multicast: \(pyBool(core.multicast)) | Link-Local: \(pyBool(core.linkLocal))")

    printSection("\(core.version) TEKNİK DETAYLARI")
    for (k, v) in extendedIPInfo(ipAddr) { printKV(k, v) }

    printSection("GEOINT (COĞRAFI İSTIHBARAT) VE ZAMAN BİLGİLERİ")
    printKV("Ülke", g1.country); printKV("Kıta / Kıta Kodu", "\(g1.continent) (\(g1.continentCode))"); printKV("Başkent", g1.capital)
    printKV("Para birimi", g1.currency); printKV("UTC Zaman Farkı", g1.utcDiff); printKV("Zaman Dilimi", g1.timezone)
    printKV("Enlem / Boylam", "\(g1.lat) / \(g1.lon)")

    printSection("ÇOKLU KAYNAK İL / İLÇE KARŞILAŞTIRMASI")
    printKV("İl / İlçe (Kaynak 1)", "\(g1.region) / \(g1.city)"); printKV("İl / İlçe (Kaynak 2)", "\(g2.region) / \(g2.city)")
    printKV("İl / İlçe (Kaynak 3)", "\(g3.region) / \(g3.city)")

    printSection("ISP, HOSTING VE AĞ SINIFLANDIRMASI")
    printKV("ISP Adı", g1.isp)
    printKV("Hosting Sağlayıcısı Doğrulaması", g1.hosting ? "Doğrulanmış Hosting / Datacenter / Cloud" : "Normal Kurumsal / Ev Kullanıcısı")
    printKV("Veri Merkezi / Bulut Sağlayıcısı", g1.org)
    printKV("Anycast Altyapı Durumu", anycast ? "Anycast Şebeke (CDN / Global DNS)" : "Tekil Unicast IP Bloğu")
    printKV("Proxy / VPN Sınıflandırması", g1.proxy ? "Tespit Edildi (Proxy/VPN Aktif)" : "Proxy / VPN İşareti Yok")
    printKV("Tor / Onion Yönlendirici Durumu", tor.isTor ? (tor.isExit ? "Tor Çıkış (Exit) Düğümü" : "Tor Aktif Röle Düğümü") : "Tor Düğümü Değil")
    printKV("RIR Bölgesel Kayıt Kurumu", rdap.rir)
    printKV("Ağ Tipi (Connection Type)", g2.type ?? "Kurumsal / CDN / Veri Merkezi Altyapısı")
    printKV("Mobil Operatör Bilgisi", g1.mobile ? "Mobil Hat / Cellular" : "Sabit Hat / Broadband / Sunucu Altyapısı")
    printKV("Gri Gürültü (GreyNoise) Sınıflandırması", gn.classification)
    printKV("GreyNoise Tarayıcı Durumu", gn.noise ? "İnternet Tarayıcısı / Gürültü Üreticisi" : "Normal / Güvenli Trafik")
    printKV("GreyNoise RIOT (Güvenilir Servis)", gn.riot ? "Evet" : "Hayır")

    printSection("ASN ve BGP AĞ BILGILERI")
    let rpkiMap = ["valid": "Geçerli (ROA Eşleşti)", "invalid": "GEÇERSİZ (ROA Uyuşmazlığı - Olası Hijack/Yanlış Yapılandırma)", "unknown": "Bilinmiyor (ROA Kaydı Yok)"]
    printKV("ASN Numarası", g1.asn); printKV("ASN Kuruluş Adı", g1.asname); printKV("ASN Açıklaması / Organizasyon", g1.org)
    printKV("ASN Kayıt Ülkesi", "\(g1.country) (\(g1.countryCode))"); printKV("ASN Kayıt Kuruluşu (RIR)", rdap.rir)
    printKV("BGP Origin ASN (RIPEstat)", bgp.asns.isEmpty ? NONE : bgp.asns)
    printKV("BGP Tarafından Duyurulan Prefix", bgp.prefix != NONE ? bgp.prefix : rdap.cidr)
    printKV("CIDR Ağ Aralığı", rdap.cidr); printKV("Ağ Başlangıç IP Adresi", rdap.startIP); printKV("Ağ Bitiş IP Adresi", rdap.endIP)
    printKV("Ağdaki Toplam IP Adresi Sayısı", rdap.total)
    printKV("BGP Duyuru Durumu", bgp.status == "SUCCESS" ? ((bgp.announced ?? false) ? "Aktif / Duyuruluyor" : "Duyurulmuyor / Bulunamadı") : "Bilinmiyor (RIPEstat erişilemedi)")
    printKV("RPKI / ROA Doğrulama Durumu", rpkiMap[bgp.rpki] ?? bgp.rpki)
    printKV("ASN Komşuluk (Peering) Sayıları", bgp.neighbours); printKV("ASN'nin Duyurduğu Toplam Prefix", bgp.prefixCount)
    printKV("Ağ Adı (Net Name)", rdap.netName); printKV("Tahsis Edilen Kuruluş", rdap.allocatedTo); printKV("Tahsis Türü", rdap.allocType)
    printKV("Ağ Kayıt / Güncelleme Tarihi", "\(rdap.created) / \(rdap.updated)"); printKV("Abuse İletişim E-postası", rdap.abuse)

    printSection("AĞ PERFORMANSI VE ERIŞIM ANALIZI")
    if PROXY_ACTIVE {
        printKV("Ping / Gecikme / TTL / OS Tahmini / Traceroute / TCP Süresi", PROXY_NA)
    } else {
        let hs = scan.results.first(where: { $0.state == "OPEN" })?.rtt ?? NONE
        printKV("Canlılık Durumu", ping.status); printKV("Ölçüm Yöntemi", ping.method)
        printKV("Ortalama Gecikme (Latency)", ping.lat == nil ? NONE : "\(ping.lat!) ms")
        printKV("Minimum Gecikme", ping.minL == nil ? NONE : "\(ping.minL!) ms")
        printKV("Maksimum Gecikme", ping.maxL == nil ? NONE : "\(ping.maxL!) ms")
        printKV("Paket Kaybı Oranı", ping.loss); printKV("TCP Bağlantı Süresi (Handshake)", hs == NONE ? NONE : "\(hs) ms")
        printKV("IPv6 Bağlantı Testi", core.version == "IPv4" ? "IPv4 Adres Üzerinden Sorgulandı (IPv6 Testi Uygulanmadı)" : (ping.alive ? "IPv6 Bağlantı Doğrulandı" : "IPv6 Adres Yanıt Vermedi"))
        printKV("TTL Değeri", ping.ttl.map { "\($0)" } ?? NONE); printKV("OS Tahmin/Evidence", ping.os)
        printKV("Hop Sayısı (Traceroute)", "\(tr.hops)"); printKV("Her Traceroute Atlamasının Gecikmesi", tr.routers)
    }

    printSection("PORT VE SERVİS ANALİZİ (KOMPAKT GÖRÜNÜM)")
    if PROXY_ACTIVE {
        printKV("Port ve Servis Analizi", PROXY_NA)
    } else {
        emit("PORT   DURUM    SERVİS          SÜRÜM TESPİTİ   RTT", .header)
        emit("----   -----    ------          ------------    -------", .header)
        let active = scan.results.filter { $0.state == "OPEN" }
        func pad(_ s: String, _ n: Int) -> String { s.count >= n ? s : s + String(repeating: " ", count: n - s.count) }
        for p in active {
            emit("\(pad(String(p.port), 6)) \(pad(p.state, 8)) \(pad(String(p.service.prefix(14)), 15)) \(pad(String(p.version.prefix(14)), 15)) \(p.rtt == NONE ? NONE : p.rtt + "ms")")
        }
        if active.isEmpty { emit("Açık (OPEN) port tespit edilemedi.") }
        let closedStr = scan.results.filter { $0.state == "CLOSED" }.map { String($0.port) }.joined(separator: ", ")
        printKV("Kapalı Portlar Ayrı Raporu", closedStr.isEmpty ? NONE : closedStr)
        printKV("Filtrelenen / Engellenen Portlar", "\(scan.filtered) adet port güvenlik duvarı arkasında.")
        printKV("Taranan Port Sayısı", scan.scanned); printKV("Açık Portlar Listesi", scan.open)
    }

    printSection("AÇIK SERVİS RİSK ANALİZİ (SAVUNMA PERSPEKTİFİ)")
    if PROXY_ACTIVE { printKV("Riskli Servis Bulgusu", PROXY_NA) }
    else if exposed.isEmpty { printKV("Riskli Servis Bulgusu", "Taranan portlarda yüksek riskli açık servis tespit edilmedi.") }
    else { for e in exposed { printKV("Port \(e.port) (\(e.service)) [\(e.severity)]", e.note) } }
    if idb.status == "SUCCESS" && !PROXY_ACTIVE {
        let known = Set(idb.ports).subtracting(scan.open).sorted()
        printKV("Shodan InternetDB'de Görülen Fakat Şu An Kapalı/Gizli Portlar", known.isEmpty ? NONE : known)
    }

    printSection("IP ÜZERINDEKI WEB SUNUCUSU VE TLS/SSL İSTIHBARATI")
    if web.isEmpty { printKV("Web / SSL Servis Bilgisi", NONE) }
    for w in web {
        emit(""); emit("[*] Port: \(w.port) (\(w.proto))", .header)
        printKV("  Bağlantı Linki", w.link, 2); printKV("  Site Adı / Başlık", w.siteName, 2); printKV("  Meta Açıklama", w.metaDesc, 2)
        printKV("  Meta Generator", w.metaGen, 2)
        printKV("  HTTP Yönlendirme Zinciri (Location)", w.chain != [NONE] ? w.chain : w.location, 2)
        printKV("  HTTP / HTTPS Durum", "HTTP: \(w.httpStatus) | HTTPS: \(w.httpsStatus)", 2)
        printKV("  HTTP Sürümü", w.httpVersion, 2); printKV("  Sunucu Başlığı (Server)", w.server, 2)
        printKV("  Web Teknolojisi", w.tech, 2); printKV("  WAF Tespiti", w.waf, 2)
        printKV("  HSTS Durumu", w.secHeaders.contains { $0.contains("HSTS") } ? "Mevcut (Güvenli Aktarım Aktif)" : "Bulunamadı", 2)
        printKV("  Robots.txt Durumu", w.robots, 2); printKV("  security.txt Durumu", w.secTxt, 2)
        printKV("  Favicon Hash (MMH3)", w.favicon, 2); printKV("  Güvenlik Başlıkları", w.secHeaders, 2)
        printKV("  Eksik Güvenlik Başlıkları", w.missing, 2); printKV("  Güvenlik Başlığı Notu (A-F)", w.grade, 2)
        printKV("  Çerez (Cookie) Analizi", w.cookieNotes, 2)
        if var s = w.ssl {
            emit("  --- TLS / SSL Sertifika Detayları & Hash Türleri ---", .yellow)
            printKV("  Sertifikayı Veren Kuruluş (Issuer / Kim Vermiş)", s.issuer, 4); printKV("  Common Name (CN)", s.cn, 4)
            printKV("  Sertifikanın Alındığı / Veriliş Tarihi", s.issued, 4); printKV("  Sertifika Bitiş / Son Kullanma Tarihi", s.expiry, 4)
            printKV("  Kalan Gün / Toplam Geçerlilik (Gün)", "\(s.daysLeft.map { "\($0)" } ?? NONE) / \(s.validity.map { "\($0)" } ?? NONE)", 4)
            printKV("  Seri Numarası", s.serial, 4); printKV("  Sertifika SHA-256 Parmak İzi (Fingerprint)", s.sha256, 4)
            printKV("  Sertifika SHA-1 Parmak İzi (Fingerprint)", s.sha1, 4); printKV("  Alternatif Alan Adları (SAN)", s.sans, 4)
            printKV("  Wildcard / Self-Signed", "Wildcard: \(pyBool(s.wildcard)) | Self-Signed: \(pyBool(s.selfSigned))", 4)
            printKV("  Alan Adı Eşleşmesi", s.hostMatch, 4); printKV("  TLS Protokol Sürümü Doğrulaması", s.tls, 4)
            printKV("  ALPN Protokolü", s.alpn, 4); printKV("  Kullandığı Cipher Suite", s.cipher, 4)
            if !s.supported.isEmpty {
                printKV("  Desteklenen TLS Sürümleri (İstemci Desteğine Bağlı)", s.supported.map { "\($0.0): \($0.1 == true ? "DESTEKLİ" : ($0.1 == nil ? "Test Edilemedi" : "Yok"))" }, 4)
                let weak = s.supported.filter { $0.1 == true && ["TLSv1.0", "TLSv1.1"].contains($0.0) }.map { $0.0 }
                if !weak.isEmpty { s.warnings.append("Eski/zayıf TLS sürümleri açık: " + weak.joined(separator: ", ")) }
            }
            printKV("  TLS Uyarıları", s.warnings.isEmpty ? "Uyarı yok" : s.warnings, 4)
        } else if PROXY_ACTIVE && w.proto == "HTTPS" {
            printKV("  TLS / SSL Sertifika Detayları", PROXY_NA, 2)
        }
    }

    printSection("DNS ve Alan Adı Bilgileri")
    printKV("Reverse DNS (PTR) Kaydı", dns.ptr); printKV("Hostname", dns.hostname); printKV("IP ile İlişkilendirilen Alan Adları", dns.associated)
    printKV("DNS A Kaydı", dns.a); printKV("DNS AAAA Kaydı", dns.aaaa); printKV("MX Kayıtları", dns.mx); printKV("NS Kayıtları", dns.ns)
    printKV("TXT Kayıtları", dns.txt); printKV("CNAME Kayıtları", dns.cname); printKV("SOA Kaydı", dns.soa); printKV("CAA Kayıtları", dns.caa)
    printKV("DNS TTL Değeri", dns.ttl); printKV("DNS Yanıt Kodu", dns.rcode); printKV("DNS Çözümleme Süresi", "\(dns.resMs) ms")

    printSection("TEHDIT VE RISK ANALIZI")
    printKV("Custom Risk Skoru", risk.display); printKV("Risk Seviyesi", risk.level); printKV("Risk Faktörleri & Evidence", risk.factors)

    printSection("GELIŞMIŞ TEHDIT VERITABANLARI")
    printKV("ThreatFox IOC Kaydı", tf.has ? "Evet (Zararlı tespit edildi)" : NONE)
    if !tf.malware.isEmpty { printKV("ThreatFox İlişkili Zararlılar", tf.malware) }
    printKV("AlienVault OTX Pulse", otx.flagged ? "\(otx.pulses ?? 0) Adet Kayıt" : NONE)
    printKV("Pulsedive Risk Derecesi", pd.risk)
    if !pd.threats.isEmpty { printKV("Pulsedive Tehditleri", pd.threats) }
    printKV("Shodan InternetDB Durumu", idb.status); printKV("InternetDB Etiketleri (Tags)", idb.tags.isEmpty ? NONE : idb.tags)
    printKV("InternetDB Hostname'leri", idb.hostnames.isEmpty ? NONE : idb.hostnames)
    printKV("InternetDB CPE (Yazılım) Listesi", idb.cpes.isEmpty ? NONE : idb.cpes)
    printKV("InternetDB Olası CVE Listesi (Doğrulanmamış)", idb.vulns.isEmpty ? NONE : Array(idb.vulns.prefix(20)))
    if bl.status == "SUCCESS" {
        printKV("DNSBL Kara Liste Taraması", "\(bl.checked) listede sorgulandı, \(bl.listed.count) listede kayıtlı")
        printKV("DNSBL Kayıtlı Olduğu Listeler", bl.listed.isEmpty ? NONE : bl.listed)
        if bl.refused > 0 { printKV("DNSBL Reddedilen Sorgular", "\(bl.refused) liste bu DNS çözümleyicisinden sorguyu reddetti") }
    } else { printKV("DNSBL Kara Liste Taraması", bl.status) }
    if ab.status == "SUCCESS" {
        printKV("AbuseIPDB Güven Skoru", "\(ab.score.map { "\($0)" } ?? NONE)/100 (\(ab.reports.map { "\($0)" } ?? NONE) rapor)")
        printKV("AbuseIPDB Son Rapor / Kullanım Tipi", "\(ab.last) / \(ab.usage)")
    }
    if vt.status == "SUCCESS" {
        printKV("VirusTotal Analizi", "Zararlı: \(vt.malicious.map { "\($0)" } ?? NONE) | Şüpheli: \(vt.suspicious.map { "\($0)" } ?? NONE) | Temiz: \(vt.harmless.map { "\($0)" } ?? NONE)")
    }
    if !authNeeded.isEmpty { printKV("API Anahtarı Gereken (Atlanan) Kaynaklar", authNeeded) }

    printSection("AYNI IP ÜZERİNDEKİ DİĞER ALAN ADLARI (REVERSE IP)")
    printKV("Reverse IP Durumu", rev.status); printListLimited("Bu IP'yi Kullanan Alan Adları", rev.domains, limit: 25)

    printSection("ŞIKAYET & ABUSE BILDIRIM LINKLERI")
    printKV("AbuseIPDB Sayfası", "https://www.abuseipdb.com/report?ip=\(ipAddr)")
    printKV("RIPE/ARIN Abuse Kaydı", "https://apps.db.ripe.net/db-web-ui/query?searchtext=\(ipAddr)")

    printSection("GOOGLE DORKS OSINT ARAMALARI")
    emit("[*] Hedef IP ve Alan Adı İçin Önerilen Google Dork Sorguları:", .header)
    emit("  - IP Sorgusu:         site:shodan.io \"\(ipAddr)\"")
    emit("  - Netblock Taraması:  intext:\"\(ipAddr)\" filetype:log OR filetype:txt")
    emit("  - Shodan / Censys:    site:censys.io/ipv4/\(ipAddr)")
    if dns.hostname != NONE {
        emit("  - Hostname Dork:      site:\(dns.hostname) intitle:index.of")
        emit("  - Config / Backup:    site:\(dns.hostname) ext:xml OR ext:json OR ext:conf")
    }
    emit("  - Tehdit İstihbarat:  intext:\"\(ipAddr)\" \"malware\" OR \"cve\"")
    if let d = domain {
        emit("  - Belgeler:           site:\(d) filetype:pdf OR filetype:docx OR filetype:xlsx")
        emit("  - Giriş Panelleri:    site:\(d) inurl:login OR inurl:admin OR inurl:panel")
        emit("  - Kod Sızıntısı:      site:github.com \"\(d)\"")
        emit("  - Paste Siteleri:     site:pastebin.com \"\(d)\"")
        emit("  - E-posta Adresleri:  intext:\"@\(d)\" -site:\(d)")
    }

    printSection("OSINT HIZLI BAĞLANTILARI")
    printKV("Shodan", "https://www.shodan.io/host/\(ipAddr)"); printKV("Censys", "https://search.censys.io/hosts/\(ipAddr)")
    printKV("VirusTotal", "https://www.virustotal.com/gui/ip-address/\(ipAddr)"); printKV("AbuseIPDB Kontrol", "https://www.abuseipdb.com/check/\(ipAddr)")
    printKV("GreyNoise Visualizer", "https://viz.greynoise.io/ip/\(ipAddr)")
    printKV("Cisco Talos", "https://talosintelligence.com/reputation_center/lookup?search=\(ipAddr)")
    printKV("BGP.HE.NET", "https://bgp.he.net/ip/\(ipAddr)"); printKV("IPinfo", "https://ipinfo.io/\(ipAddr)")
    if let d = domain {
        printKV("urlscan.io", "https://urlscan.io/search/#\(d)"); printKV("crt.sh Sertifika Şeffaflığı", "https://crt.sh/?q=\(d)")
        printKV("SecurityTrails", "https://securitytrails.com/domain/\(d)/dns"); printKV("DNSDumpster", "https://dnsdumpster.com/")
    }
    emit(bar, .red)
}

func runTool(_ raw: String, all: Bool) {
    let (kind, value) = classifyTarget(raw)
    if kind == "invalid" { emit("[!] HATA: Geçersiz veya boş IP adresi / alan adı girdiniz: '\(raw)'.", .red); return }
    if PROXY_ACTIVE {
        let h = ProxXHavuz.paylasilan
        emit("[*] PROXY MODU açık: \(h.ozet())", .yellow)
        for m in h.hataMetinleri { emit("[!] Proxy listesi uyarısı: \(m)", .yellow) }
        if h.toplam == 0 {
            emit("[!] HATA: veri yok (proxy listesi boş). Analiz başlatılmadı, gerçek IP kullanılmadı.", .red); return
        }
        let c = req("https://api.ipify.org", timeout: 6, parseJSON: false)
        if !c.success {
            emit("[!] HATA: proxy çıkışı doğrulanamadı (\(c.error)). Analiz durduruldu, gerçek IP kullanılmadı.", .red); return
        }
        emit("[i] Proxy çıkış IP'si: \(c.text.trimmingCharacters(in: .whitespacesAndNewlines)) (kendi IP'nle karşılaştır, aynıysa durdur)", .yellow)
        emit("[i] Proxy modunda atlananlar: port tarama, ping/TTL, traceroute, WHOIS, DNSBL, sistem DNS, TLS sürüm testi. Web analizi sadece 80/443.", .yellow)
    }
    if kind == "ip" { runIPAnalysis(value, nil); return }
    emit("[*] Alan adı çözümleniyor: \(value)", .yellow)
    let res = resolveDomainAll(value); let found = res.v4 + res.v6
    if found.isEmpty {
        emit("[!] HATA: '\(value)' alan adı için A/AAAA kaydı bulunamadı veya çözümlenemedi.", .red)
        printDomainReport(value, res); return
    }
    printDomainReport(value, res)
    if !all && found.count > 1 { emit(""); emit("[i] \(found.count) IP bulundu; ilki analiz ediliyor. Hepsi için: Tüm IP'ler anahtarını açın.", .yellow) }
    for ip in (all ? found : [found[0]]) { runIPAnalysis(ip, value) }
}

// MARK: - Arayüz
extension Color {
    static let lightRed = Color(red: 1, green: 0.36, blue: 0.36)
    static let darkRed = Color(red: 0.86, green: 0.2, blue: 0.2)
    static let boldRed = Color(red: 1, green: 0.15, blue: 0.15)
    static let boldYellow = Color(red: 1, green: 0.84, blue: 0.2)
    static let boldGreen = Color(red: 0.3, green: 0.9, blue: 0.4)
}
struct LineView: View {
    let l: Line
    var body: some View {
        Group {
            switch l.kind {
            case .kv:
                (Text(String(repeating: " ", count: l.indent) + (l.key ?? "") + ": ").foregroundColor(.lightRed) + Text(l.text).foregroundColor(.darkRed))
            case .section, .red: Text(l.text).foregroundColor(.boldRed).bold()
            case .header: Text(l.text).foregroundColor(.lightRed)
            case .yellow: Text(l.text).foregroundColor(.boldYellow)
            case .green: Text(l.text).foregroundColor(.boldGreen)
            case .plain: Text(l.text).foregroundColor(.darkRed)
            }
        }
        .font(.system(size: 11, design: .monospaced))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
struct KeysView: View {
    @Environment(\.presentationMode) var pm
    @State var vals: [String: String] = Dictionary(uniqueKeysWithValues: KEY_NAMES.map { ($0, UserDefaults.standard.string(forKey: $0) ?? "") })
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("İsteğe bağlı API anahtarları")) {
                    ForEach(KEY_NAMES, id: \.self) { n in
                        SecureField(n, text: Binding(get: { vals[n] ?? "" }, set: { vals[n] = $0; UserDefaults.standard.set($0, forKey: n) }))
                            .autocapitalization(.none).disableAutocorrection(true)
                    }
                }
            }
            .navigationTitle("API Anahtarları")
            .navigationBarItems(trailing: Button("Kapat") { pm.wrappedValue.dismiss() })
        }
    }
}
struct ProxyListView: View {
    @Environment(\.presentationMode) var pm
    @State var metin = ProxXHavuz.elleListe
    @State var ozet = ProxXHavuz.paylasilan.ozet()
    @State var hatalar = ProxXHavuz.paylasilan.hataMetinleri
    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Her satıra bir proxy yaz: socks5://ip:port, http://ip:port veya https://ip:port. Kimlik bilgili proxy desteklenmez.")
                    .font(.caption)
                TextEditor(text: $metin)
                    .font(.system(size: 12, design: .monospaced))
                    .autocapitalization(.none).disableAutocorrection(true)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.5)))
                    .onChange(of: metin) { v in
                        ProxXHavuz.elleListe = v
                        ozet = ProxXHavuz.paylasilan.ozet()
                        hatalar = ProxXHavuz.paylasilan.hataMetinleri
                    }
                Text(ozet).font(.caption)
                ForEach(Array(hatalar.enumerated()), id: \.offset) { item in
                    Text(item.element).font(.caption2).foregroundColor(.red)
                }
            }
            .padding()
            .navigationTitle("Proxy Listesi")
            .navigationBarItems(trailing: Button("Kapat") { pm.wrappedValue.dismiss() })
        }
    }
}
struct ContentView: View {
    @ObservedObject var con = Console.shared
    @State var target = ""
    @State var all = false
    @State var debug = false
    @State var running = false
    @State var showKeys = false
    @State var proxyOn = ProxXHavuz.proxyModu
    @State var showProxy = false
    var body: some View {
        VStack(spacing: 6) {
            Text("DARK_IP v27.0").font(.headline).foregroundColor(.boldRed)
            HStack {
                TextField("IP / alan adı / URL", text: $target)
                    .textFieldStyle(RoundedBorderTextFieldStyle()).autocapitalization(.none).disableAutocorrection(true)
                    .keyboardType(.URL).onSubmit { start() }
                Button(action: start) { Text(running ? "..." : "Analiz") }
                    .buttonStyle(.borderedProminent).tint(.red).disabled(running)
            }
            HStack {
                Toggle("Tüm IP'ler", isOn: $all).font(.caption)
                Toggle("Debug", isOn: $debug).font(.caption)
            }
            HStack {
                Toggle("Proxy modu", isOn: $proxyOn).font(.caption)
                    .onChange(of: proxyOn) { v in ProxXHavuz.proxyModu = v }
                Button("Proxy listesi") { showProxy = true }.font(.caption).foregroundColor(.lightRed)
            }
            .sheet(isPresented: $showProxy) { ProxyListView() }
            HStack {
                Button("Temizle") { con.clear() }
                Spacer()
                Button("Kopyala") { UIPasteboard.general.string = con.plainText }
                Spacer()
                Button("Anahtarlar") { showKeys = true }
            }.font(.caption).foregroundColor(.lightRed)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(con.lines) { LineView(l: $0).id($0.id) }
                    }.textSelection(.enabled)
                }
                .onChange(of: con.lines.count) { _ in if let last = con.lines.last { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
        }
        .padding(8).background(Color.black.ignoresSafeArea())
        .sheet(isPresented: $showKeys) { KeysView() }
    }
    func start() {
        if running { return }
        let t = target, a = all; DEBUG_MODE = debug
        PROXY_ACTIVE = proxyOn
        running = true; con.clear()
        let th = Thread {
            runTool(t, all: a)
            DispatchQueue.main.async { Console.shared.flush(); running = false }
        }
        th.stackSize = 4 << 20; th.start()
    }
}
@main struct DarkIPApp: App {
    var body: some Scene { WindowGroup { ContentView().preferredColorScheme(.dark) } }
}
