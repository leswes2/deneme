// DarkPort.swift — dark_port v5.0.3 Swift/iOS portu (Yapımcı: leswes2)
// Yalnızca sahibi olduğun veya yazılı izin aldığın sistemleri tara.
// Gereksinim: iOS 16+, Swift 5 dil modu. Info.plist: NSLocalNetworkUsageDescription ekle.
import Foundation
import Network
import Security
import SwiftUI
import Darwin

// MARK: - Temel tipler
enum Tone { case normal, bold, header, green, blue, warn, fail, dim, crit }
enum Sev: Int, Comparable {
    case info = 0, low, medium, high, critical
    static func < (a: Sev, b: Sev) -> Bool { a.rawValue < b.rawValue }
    var tr: String { ["BİLGİ", "DÜŞÜK", "ORTA", "YÜKSEK", "KRİTİK"][rawValue] }
    var tone: Tone { [Tone.dim, .blue, .warn, .fail, .crit][rawValue] }
}
struct Finding { var sev: Sev; var id: String; var desc: String; var conf: String; var src: String; var evidence: String? = nil }
struct Extra { var kv: [String: String] = [:]; var findings: [Finding] = []; var raw = "" }
struct Msg: Error { let s: String }
struct Stats { var scanned = 0, open = 0, closed = 0, filtered = 0, uncertain = 0, total = 0 }
struct TLSInfo {
    var version = "", cipher = "", cn = "Bilinmiyor", issuer = "Bilinmiyor", notBefore = "Bilinmiyor", notAfter = "Bilinmiyor", san = "Yok"
    var cipherBits: Int?; var daysLeft: Int?; var selfSigned = false
    var warnings: [String] = []; var findings: [(Sev, String)] = []
    var keyType: String?; var keyBits: Int?; var sigAlg: String?; var protocols: String?
    var http = Data()
}
struct PortResult {
    var port: Int; var status: String; var latency = 0.0; var service = ""; var ssl: TLSInfo?
    var kernel: String?; var cve: String?; var extra = Extra(); var accuracy = ""; var errorType: String?; var findings: [Finding] = []
}
let backportNote = "Not: 'sürüm' tabanlı bulgular banner'a dayanır; Debian/Ubuntu/RHEL gibi dağıtımlar güvenlik yamalarını sürüm numarasını değiştirmeden geri taşır (backport) -> yanlış pozitif olabilir. Kesin doğrulama için paket changelog'u / resmi güvenlik duyurusu kontrol edilmeli."

// MARK: - Yardımcılar (regex, bayt, biçim)
final class RXStore: @unchecked Sendable {
    var d = [String: NSRegularExpression](); let l = NSLock()
    func get(_ p: String, _ o: NSRegularExpression.Options) -> NSRegularExpression? {
        l.lock(); defer { l.unlock() }
        let k = "\(o.rawValue)|" + p
        if let r = d[k] { return r }
        guard let r = try? NSRegularExpression(pattern: p, options: o) else { return nil }
        d[k] = r; return r
    }
}
let rxStore = RXStore()
let CI: NSRegularExpression.Options = [.caseInsensitive]
func rxAll(_ p: String, _ s: String, _ o: NSRegularExpression.Options = CI) -> [[String]] {
    guard let r = rxStore.get(p, o) else { return [] }
    let ns = s as NSString
    return r.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
        (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }
}
func rxMatch(_ p: String, _ s: String, _ o: NSRegularExpression.Options = CI) -> [String]? {
    guard let r = rxStore.get(p, o) else { return nil }
    let ns = s as NSString
    guard let m = r.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
    return (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
}
func rxTest(_ p: String, _ s: String, _ o: NSRegularExpression.Options = CI) -> Bool { rxMatch(p, s, o) != nil }
func collapse(_ s: String) -> String { s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ") }
func pad(_ s: String, _ n: Int) -> String { s.count >= n ? s : s + String(repeating: " ", count: n - s.count) }
func u8(_ v: Int) -> [UInt8] { [UInt8(v & 0xff)] }
func u16(_ v: Int) -> [UInt8] { [UInt8((v >> 8) & 0xff), UInt8(v & 0xff)] }
func u32(_ v: Int) -> [UInt8] { u16(v >> 16) + u16(v & 0xffff) }
func lbl(_ s: String) -> [UInt8] { [UInt8(s.utf8.count)] + Array(s.utf8) }
func findBytes(_ h: [UInt8], _ n: [UInt8]) -> Int? {
    if n.isEmpty || h.count < n.count { return nil }
    for i in 0...(h.count - n.count) where Array(h[i..<i + n.count]) == n { return i }
    return nil
}
func isIP(_ a: String) -> Bool {
    var v4 = in_addr(), v6 = in6_addr()
    return inet_pton(AF_INET, a, &v4) == 1 || inet_pton(AF_INET6, a, &v6) == 1
}
final class Flag: @unchecked Sendable {
    var v = false; let l = NSLock()
    func once() -> Bool { l.lock(); defer { l.unlock() }; if v { return false }; v = true; return true }
}
/// Bloklayan işi zaman aşımıyla çalıştırır.
func blocking<T: Sendable>(_ timeout: Double, _ work: @escaping @Sendable () -> T?) async -> T? {
    await withCheckedContinuation { (cont: CheckedContinuation<T?, Never>) in
        let f = Flag()
        DispatchQueue.global().async { let r = work(); if f.once() { cont.resume(returning: r) } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { if f.once() { cont.resume(returning: nil) } }
    }
}

// MARK: - Port tabloları
let basePortStr = "21 FTP|22 SSH|23 Telnet|25 SMTP|53 DNS|67 DHCP-Server|68 DHCP-Client|69 TFTP|80 HTTP|88 Kerberos|110 POP3|111 RPCBind|123 NTP|135 MSRPC|139 NetBIOS|143 IMAP|161 SNMP|389 LDAP|443 HTTPS / TLS|445 SMB|465 SMTPS|500 ISAKMP / VPN|514 Syslog|515 LPD|636 LDAPS|993 IMAPS|995 POP3S|1433 MSSQL|1521 Oracle|1900 SSDP / UPnP|2049 NFS|2375 Docker API|2379 etcd|3000 HTTP-Alt / Grafana|3306 MySQL|3389 RDP|5000 HTTP-Alt|5432 PostgreSQL|5601 Kibana|5672 AMQP / RabbitMQ|5900 VNC|5984 CouchDB|6379 Redis|7001 WebLogic|8000 HTTP-Alt|8009 AJP (Tomcat)|8080 HTTP-Proxy|8443 HTTPS-Alt|8983 Apache Solr|9000 SonarQube/Portainer/PHP-FPM|9090 Prometheus|9092 Kafka|9200 Elasticsearch|9300 Elasticsearch-Transport|9999 Jenkins|11211 Memcached|15672 RabbitMQ-Mgmt|27017 MongoDB|50000 SAP"
let extraPortStr = "7 Echo|9 Discard|13 Daytime|20 FTP-Data|79 Finger|81 HTTP-Alt|102 S7comm (Siemens PLC)|113 Ident|119 NNTP|137 NetBIOS-NS|138 NetBIOS-DGM|162 SNMP-Trap|179 BGP|194 IRC|427 SLP|502 Modbus (ICS)|512 rexec|513 rlogin|548 AFP|554 RTSP|587 SMTP-Submission|593 MSRPC-HTTP|623 IPMI / RMCP|631 IPP / CUPS|853 DNS-over-TLS|873 rsync|902 VMware-Auth|990 FTPS|1080 SOCKS Proxy|1099 Java RMI|1194 OpenVPN|1311 Dell OpenManage|1434 MSSQL-Browser|1701 L2TP|1723 PPTP|1812 RADIUS|1883 MQTT|2082 cPanel|2083 cPanel-SSL|2086 WHM|2087 WHM-SSL|2181 ZooKeeper|2222 SSH-Alt|2376 Docker API (TLS)|2380 etcd-Peer|2483 Oracle-DB|2484 Oracle-DB-SSL|3128 Squid Proxy|3268 LDAP-GC|3269 LDAPS-GC|3478 STUN/TURN|3632 distccd|4369 EPMD (Erlang)|4443 HTTPS-Alt|4444 Custom (sık listener/backdoor portu)|4567 Galera / Sinatra|4786 Cisco Smart Install|4848 GlassFish Admin|5001 HTTP-Alt / Synology|5005 JDWP / Debug|5060 SIP|5061 SIP-TLS|5222 XMPP|5269 XMPP-Server|5353 mDNS|5555 ADB (Android Debug Bridge)|5631 pcAnywhere|5666 Nagios NRPE|5800 VNC-HTTP|5901 VNC-1|5985 WinRM|5986 WinRM-SSL|6000 X11|6443 Kubernetes API|6667 IRC|7000 Cassandra / HTTP-Alt|7070 HTTP-Alt|7474 Neo4j|7547 TR-069 (CWMP)|8008 HTTP-Alt|8081 HTTP-Alt|8086 InfluxDB|8088 Hadoop-Yarn / HTTP-Alt|8089 Splunk-Mgmt|8161 ActiveMQ-Web|8500 Consul|8530 WSUS|8531 WSUS-SSL|8649 Ganglia|8728 MikroTik API|8729 MikroTik API-SSL|8834 Nessus|8883 MQTT-TLS|8888 HTTP-Alt / Jupyter|9001 Tor-ORPort / HAProxy|9042 Cassandra CQL|9091 Transmission / Openfire|9100 JetDirect (RAW Print)|9418 Git|9443 HTTPS-Alt|9600 Logstash|10000 Webmin|10050 Zabbix-Agent|10051 Zabbix-Server|10250 Kubelet API|10255 Kubelet (RO)|10443 HTTPS-Alt|16992 Intel AMT|16993 Intel AMT-SSL|18080 HTTP-Alt|20000 DNP3 (ICS)|25565 Minecraft|27018 MongoDB-Shard|28017 MongoDB-HTTP|32400 Plex|37777 Dahua DVR|44818 EtherNet/IP (ICS)|47808 BACnet (ICS)|49152 UPnP / MS-RPC Dynamic|51820 WireGuard|61616 ActiveMQ OpenWire"
let portServices: [Int: String] = {
    var d = [Int: String]()
    for e in (basePortStr + "|" + extraPortStr).split(separator: "|") {
        let p = e.split(separator: " ", maxSplits: 1)
        if p.count == 2, let n = Int(p[0]), d[n] == nil { d[n] = String(p[1]) }
    }
    return d
}()
let tlsPorts: Set<Int> = [443, 465, 636, 993, 995, 8443, 853, 8883, 9443, 4443, 10443, 2376, 5986, 6443, 10250, 2484, 8531, 5061, 990]
let httpsPorts: Set<Int> = [443, 8443, 9443, 4443, 10443, 6443, 10250, 8531]
let httpPorts: Set<Int> = [80, 81, 3000, 5000, 5001, 5601, 7001, 7070, 8000, 8008, 8080, 8081, 8086, 8088, 8089, 8161, 8500, 8834, 8888, 8983, 9000, 9090, 9091, 9200, 9999, 10000, 15672, 18080, 2375, 5984, 7474, 9600, 32400, 28017, 2082, 2086]
let httpProbePaths: [Int: String] = [2375: "/version"]
let bannerFirstPorts: Set<Int> = [21, 22, 25, 110, 143, 587, 2222, 119, 6667, 194]
let serviceProbes: [Int: [UInt8]] = [6379: Array("PING\r\n".utf8), 11211: Array("version\r\n".utf8), 5432: [0, 0, 0, 8, 0x04, 0xD2, 0x16, 0x2F]]
let criticalPorts = [21, 22, 23, 53, 80, 88, 389, 443, 636, 3306, 3389, 5432, 5900, 6379, 8080]
let udpCriticalPorts = [53, 67, 69, 123, 161, 500, 1900, 137, 5353, 11211]
let topPorts: [Int] = Array(Set([7, 9, 13, 21, 22, 23, 25, 26, 37, 53, 79, 80, 81, 88, 106, 110, 111, 113, 119, 135, 139, 143, 144, 179, 199, 389, 427, 443, 444, 445, 465, 513, 514, 515, 543, 544, 548, 554, 587, 631, 646, 873, 990, 993, 995, 1025, 1026, 1027, 1028, 1029, 1110, 1433, 1720, 1723, 1755, 1900, 2000, 2001, 2049, 2121, 2717, 3000, 3128, 3306, 3389, 3986, 4899, 5000, 5009, 5051, 5060, 5101, 5190, 5357, 5432, 5631, 5666, 5800, 5900, 6000, 6001, 6646, 7070, 8000, 8008, 8009, 8080, 8081, 8443, 8888, 9100, 9999, 10000, 32768, 49152, 49153, 49154, 49155, 49156, 49157, 2375, 5555, 6379, 9200, 27017, 11211, 5984, 15672, 5601])).sorted()
let portPresets: [String: [Int]] = [
    "top": topPorts,
    "web": [80, 81, 443, 591, 3000, 5000, 5601, 7001, 8000, 8008, 8080, 8081, 8443, 8888, 9000, 9090, 9200, 9443, 10000, 15672],
    "db": [1433, 1521, 3306, 5432, 5984, 6379, 7474, 8086, 9042, 9200, 11211, 27017, 27018, 28017, 50000],
    "remote": [22, 23, 2222, 3389, 5555, 5900, 5901, 5985, 5986, 6000],
    "infra": [2375, 2376, 2379, 2380, 6443, 8500, 9090, 10250, 10255, 15672, 61616]]
let timingProfiles: [Int: (Int, Double, Double)] = [1: (50, 3.0, 0.5), 2: (200, 2.0, 0.1), 3: (1500, 0.8, 0.0), 4: (2500, 0.6, 0.0), 5: (4000, 0.4, 0.0)]

// MARK: - CVE imzaları (eski regex veritabanı)
let cveSignatures: [(String, String, String, String)] = [
    ("vsftpd", #"vsftpd\s*2\.3\.4"#, "CVE-2011-2523", "Kritik - Arka Kapı (Backdoor Command Execution)"),
    ("proftpd135", #"proftpd\s*1\.3\.5(?![0-9a-z])"#, "CVE-2015-3306", "Kritik - mod_copy Uzaktan Dosya Kopyalama"),
    ("proftpd133", #"proftpd\s*1\.3\.3"#, "CVE-2010-4221", "Yüksek - ProFTPD 1.3.3 Backdoor / Telnet IAC Overflow"),
    ("openssh_old", #"openssh[_-]?([2-6]\.\d|7\.[0-4])"#, "CVE-2016-6210 / CVE-2018-15473", "Orta - Kullanıcı Numaralandırma / Bilgi Sızıntısı"),
    ("openssh_regreshion", #"openssh[_-]?(8\.[5-9]|9\.[0-7])(?!\d)"#, "CVE-2024-6387", "Kritik - regreSSHion Uzaktan Kod Çalıştırma (RCE)"),
    ("exim_old", #"exim\s*4\.(88|89)(?!\.\d)"#, "CVE-2017-16943", "Yüksek - Uzaktan Kod Çalıştırma (RCE)"),
    ("exim_21nails", #"exim\s*4\.(9[0-3]|[0-8]\d|94(?!\.[2-9]))"#, "CVE-2020-28017 (21Nails)", "Kritik - Coklu Uzaktan Kod Calistirma Zinciri"),
    ("samba_old", #"samba\s*3\.0\.(\d|1\d|2[0-4])(?!\d)"#, "CVE-2007-2447", "Kritik - Username Map Script RCE"),
    ("samba_badlock", #"samba\s*(3\.\d+\.\d+|4\.[01]\.\d+|4\.2\.([0-9]|10)(?!\d)|4\.3\.[0-7](?!\d)|4\.4\.[01](?!\d))"#, "CVE-2016-2118 (Badlock)", "Yüksek - SMB/Samba MITM ve Ayrıcalık Yükseltme"),
    ("redis_old", #"redis\s*server\s*v?([0-4]\.|5\.0\.0)"#, "CVE-2022-0543", "Kritik - Lua Sandbox Escape RCE"),
    ("redis_unauth", "redis", "N/A", "Bilgi - Kimlik Doğrulama Kontrolü Önerilir (AUTH eksikse tam erişim riski)"),
    ("openssl_heartbleed", #"openssl[/ _-]?1\.0\.1(?:[a-f])?(?![a-z0-9])"#, "CVE-2014-0160", "Kritik - Heartbleed Bilgi Sızıntısı"),
    ("apache_pathtraversal", #"apache\/2\.4\.(49|50)(?!\d)"#, "CVE-2021-41773 / CVE-2021-42013", "Kritik - Path Traversal & Uzaktan Kod Çalıştırma"),
    ("apache_old", #"apache\/(1\.|2\.[0-2]\.)"#, "Multiple CVE", "Yüksek - Çok Eski Apache Sürümü, Desteklenmiyor"),
    ("nginx_old", #"nginx\/(0\.|1\.[0-9]\.|1\.1[0-3]\.)"#, "Multiple CVE", "Orta - Eski nginx Sürümü, Güncelleme Önerilir"),
    ("iis6", #"microsoft-iis\/6\.0"#, "CVE-2017-7269", "Kritik - IIS 6.0 WebDAV Buffer Overflow RCE"),
    ("mysql_old", #"mysql\D{0,8}5\.[0-5]\."#, "Multiple CVE", "Orta - Eski MySQL Sürümü, Auth Bypass Riskleri"),
    ("mongodb_unauth", "mongodb", "N/A", "Bilgi - Kimlik Doğrulama Kontrolü Önerilir (Varsayılan Açık Erişim Riski)"),
    ("elasticsearch", "elasticsearch", "N/A", "Bilgi - Kimlik Doğrulamasız Erişim Riski (Varsayılan Yapılandırma)"),
    ("jenkins", "jenkins", "CVE-2024-23897", "Yüksek - Jenkins CLI Arbitrary File Read"),
    ("drupal_geddon", #"drupal\s*7\.([0-9]|[1-4]\d|5[0-7])(?!\d)"#, "CVE-2018-7600 (Drupalgeddon2)", "Kritik - Uzaktan Kod Çalıştırma"),
    ("wordpress_generic", "wordpress", "N/A", "Bilgi - Sürüm ve Eklenti Kontrolü Önerilir"),
    ("phpmyadmin", "phpmyadmin", "N/A", "Orta - Yönetim Paneli Dışarıya Açık"),
    ("tomcat_manager", #"tomcat|/manager/html"#, "N/A", "Yüksek - Tomcat Manager Varsayılan Kimlik Riski"),
    ("weblogic", "weblogic", "CVE-2020-14882 / CVE-2019-2725", "Kritik - WebLogic Uzaktan Kod Çalıştırma"),
    ("solr", "solr", "CVE-2019-0193 / CVE-2017-12629", "Yüksek - Apache Solr RCE Geçmişi"),
    ("struts2", #"struts2|apache\s*struts"#, "CVE-2017-5638 (Equifax)", "Kritik - OGNL Injection RCE"),
    ("vnc_noauth", "vnc", "N/A", "Bilgi - Şifresiz VNC Erişimi Riski"),
    ("ftp_generic_anon", "ftp", "N/A", "Bilgi - Anonim FTP Girişi Kontrolü Önerilir"),
    ("memcached_amp", "memcached", "CVE-2018-1000115", "Yüksek - DDoS Amplifikasyon Vektörü, Dışarıya Kapalı Olmalı"),
    ("docker_api", "docker", "N/A", "Kritik - Kimlik Doğrulamasız Docker API, Konteyner Kaçışı / RCE Riski"),
    ("couchdb", "couchdb", "CVE-2017-12635 / CVE-2017-12636", "Kritik - Yetki Yükseltme + RCE (Privilege Escalation Combo)"),
    ("rabbitmq", "rabbitmq", "N/A", "Orta - Varsayılan guest/guest Hesabı Kontrolü Önerilir"),
    ("citrix_netscaler", #"netscaler|citrix\s*(gateway|adc)"#, "CVE-2019-19781 / CVE-2023-3519 / CVE-2023-4966", "Yüksek - Citrix NetScaler Kritik RCE / Oturum Sızıntısı Geçmişi, Sürüm Kontrol Edilmeli"),
    ("fortinet", #"fortigate|fortios|forti\s*web"#, "CVE-2018-13379 / CVE-2022-40684 / CVE-2024-21762", "Yüksek - FortiOS Yetki Atlatma / SSL-VPN RCE Geçmişi, Sürüm Kontrol Edilmeli"),
    ("confluence", "confluence", "CVE-2022-26134 / CVE-2023-22515 / CVE-2023-22527", "Yüksek - Atlassian Confluence RCE / Yetki Atlatma Geçmişi, Sürüm Kontrol Edilmeli"),
    ("pulse_secure", #"pulse\s*secure|ivanti\s*connect"#, "CVE-2019-11510 / CVE-2023-46805", "Yüksek - Pulse/Ivanti VPN Dosya Okuma / Auth Bypass Geçmişi, Sürüm Kontrol Edilmeli"),
    ("vcenter", "vcenter|vsphere", "CVE-2021-21972", "Yüksek - VMware vCenter RCE Geçmişi, Sürüm Kontrol Edilmeli"),
    ("zimbra", "zimbra", "CVE-2022-27925", "Yüksek - Zimbra mboximport RCE Geçmişi, Sürüm Kontrol Edilmeli")]
let supersededSigs: Set<String> = ["jenkins", "couchdb", "memcached_amp", "exim_old", "exim_21nails", "openssh_old", "openssh_regreshion", "openssl_heartbleed", "apache_pathtraversal", "proftpd135", "vsftpd"]

func checkCVEMatch(_ banner: String, verified: Bool) -> String? {
    if banner.isEmpty || !verified { return nil }
    let low = banner.lowercased()
    let m = cveSignatures.filter { rxTest($0.1, low) }.map { "\($0.2) -> \($0.3)" }
    return m.isEmpty ? nil : m.prefix(3).joined(separator: " | ")
}

// MARK: - Sürüm farkındalıklı CVE motoru
func parseVersion(_ t: String) -> [Int]? {
    guard let m = rxMatch(#"(\d+(?:\.\d+)*)(?:p(\d+)|([a-z])(?![a-z]))?"#, t) else { return nil }
    var n = m[1].split(separator: ".").compactMap { Int($0) }
    if !m[2].isEmpty { n.append(Int(m[2]) ?? 0) }
    else if !m[3].isEmpty, let c = m[3].lowercased().unicodeScalars.first { n.append(Int(c.value) - 96) }
    return n
}
func vcmp(_ a: [Int], _ b: [Int]) -> Int {
    let n = max(a.count, b.count)
    let x = a + [Int](repeating: 0, count: n - a.count), y = b + [Int](repeating: 0, count: n - b.count)
    for i in 0..<n { if x[i] < y[i] { return -1 }; if x[i] > y[i] { return 1 } }
    return 0
}
struct VRule { let pat: String; let ranges: [([Int], [Int])]; let fn: (([Int]) -> Bool)?; let cve: String; let sev: Sev; let desc: String }
func R(_ pat: String, _ rng: String, _ cve: String, _ sev: Sev, _ desc: String) -> VRule {
    let rs = rng.split(separator: ";").map { part -> ([Int], [Int]) in
        let ab = part.split(separator: "-")
        func p(_ s: Substring) -> [Int] { s.split(separator: ".").compactMap { Int($0) } }
        return (p(ab[0]), p(ab[1]))
    }
    return VRule(pat: pat, ranges: rs, fn: nil, cve: cve, sev: sev, desc: desc)
}
let rxOpenSSH = #"openssh[_\- ]([0-9][0-9a-z.]*)"#, rxApache = #"apache/([0-9][0-9.]*)"#, rxNginx = #"nginx/([0-9][0-9.]*)"#
let rxProftpd = #"proftpd[ /]?([0-9][0-9a-z.]*)"#, rxExim = #"exim[ /]([0-9][0-9.]*)"#, rxOpenSSL = #"openssl[/ _\-]([0-9][0-9a-z.]*)"#
let rxPHP = #"php/([0-9][0-9.]*)"#, rxTomcat = #"apache tomcat[/ ]?([0-9][0-9.]*)"#, rxIIS = #"microsoft-iis/([0-9][0-9.]*)"#
let cveVersionRules: [VRule] = [
    R(rxOpenSSH, "8.5.1-9.8.1", "CVE-2024-6387", .high, "regreSSHion - glibc tabanlı Linux'ta sinyal yarışı ile uzaktan root RCE (sömürüsü zor, dağıtım yaması olabilir)"),
    R(rxOpenSSH, "0-9.6", "CVE-2023-48795", .medium, "Terrapin - SSH el sıkışma bütünlük saldırısı (ChaCha20-Poly1305 / CBC-EtM)"),
    R(rxOpenSSH, "0-7.8", "CVE-2018-15473", .medium, "Kullanıcı adı numaralandırma (kimlik doğrulama bilgi sızıntısı)"),
    R(rxOpenSSH, "0-7.3", "CVE-2016-6210", .medium, "Zamanlama farkıyla kullanıcı numaralandırma"),
    R(rxApache, "2.4.49-2.4.51", "CVE-2021-41773 / CVE-2021-42013", .critical, "Path Traversal + (mod_cgi ile) Uzaktan Kod Çalıştırma"),
    R(rxApache, "2.4.0-2.4.49", "CVE-2021-40438", .high, "mod_proxy SSRF (mod_proxy etkinse)"),
    R(rxApache, "2.4.0-2.4.52", "CVE-2021-44790", .high, "mod_lua tampon taşması (mod_lua etkinse)"),
    R(rxApache, "2.4.0-2.4.54", "CVE-2022-31813", .high, "mod_proxy X-Forwarded-* başlıklarını atlatma (IP tabanlı erişim kontrolü bypass)"),
    R(rxApache, "2.4.0-2.4.56", "CVE-2023-25690", .high, "mod_proxy HTTP request smuggling"),
    R(rxApache, "2.4.0-2.4.60", "CVE-2024-38475", .high, "mod_rewrite hatalı eşleme - ACL atlatma / dosya okuma"),
    R(rxNginx, "0.6.18-1.20.1", "CVE-2021-23017", .high, "DNS resolver 1 baytlık taşma (resolver direktifi kullanılıyorsa)"),
    R(rxNginx, "0.5.6-1.13.3", "CVE-2017-7529", .high, "Range filtresi tamsayı taşması - bellek bilgi sızıntısı"),
    R(rxNginx, "1.9.5-1.16.1;1.17.0-1.17.3", "CVE-2019-9511 / CVE-2019-9513 / CVE-2019-9516", .high, "HTTP/2 DoS (http2 etkinse)"),
    R(rxNginx, "1.0.7-1.23.2", "CVE-2022-41741 / CVE-2022-41742", .medium, "mp4 modülü bellek bozulması (mp4 modülü etkinse)"),
    R(rxProftpd, "1.3.5-1.3.5.1", "CVE-2015-3306", .critical, "mod_copy: SITE CPFR/CPTO ile kimlik doğrulamasız dosya kopyalama (mod_copy etkinse)"),
    R(rxProftpd, "1.3.5-1.3.5.3", "CVE-2019-12815", .critical, "mod_copy: kimlik doğrulamasız keyfi dosya kopyalama"),
    R(#"vsftpd[ /]?([0-9][0-9.]*)"#, "2.3.4-2.3.5", "CVE-2011-2523", .critical, "Arka kapı: ':)' kullanıcı adıyla 6200/tcp'de root shell (yalnızca zehirlenmiş 2.3.4 paketi)"),
    R(rxExim, "4.87-4.92", "CVE-2019-10149", .critical, "Return of the WIZard - uzaktan komut çalıştırma"),
    R(rxExim, "4.0-4.92.2", "CVE-2019-15846", .critical, "TLS SNI ters eğik çizgi ile root RCE (TLS etkinse)"),
    R(rxExim, "4.0-4.94.2", "CVE-2020-28017 (21Nails)", .critical, "21Nails - 21 zafiyetlik RCE / yetki yükseltme zinciri"),
    R(rxExim, "4.88-4.89.1", "CVE-2017-16943", .critical, "BDAT use-after-free - uzaktan kod çalıştırma"),
    R(rxOpenSSL, "1.0.1-1.0.1.7", "CVE-2014-0160", .critical, "Heartbleed - sunucu belleğinden gizli anahtar/oturum sızıntısı"),
    R(rxOpenSSL, "1.0.1-1.0.1.8", "CVE-2014-0224", .high, "CCS Injection - ortadaki adam (MITM) ile şifreli trafik çözme"),
    R(rxOpenSSL, "0-3.0.0", "EOL", .medium, "Desteği biten OpenSSL (1.x ve öncesi) - güncel zafiyet yamaları alınmıyor"),
    R(rxPHP, "0-5.3.12;5.4.0-5.4.2", "CVE-2012-1823", .critical, "php-cgi sorgu dizesi argüman enjeksiyonu (CGI modunda RCE)"),
    R(rxPHP, "7.1.0-7.1.33;7.2.0-7.2.24;7.3.0-7.3.11", "CVE-2019-11043", .high, "PHP-FPM + nginx path_info RCE (yalnızca hatalı fastcgi_split_path_info yapılandırmasında)"),
    R(rxPHP, "8.1.0-8.1.29;8.2.0-8.2.20;8.3.0-8.3.8", "CVE-2024-4577", .critical, "PHP-CGI argüman enjeksiyonu (yalnızca Windows + CGI)"),
    R(rxPHP, "0-8.2.0", "EOL", .medium, "Desteği biten PHP sürümü (8.1 ve öncesi) - güvenlik yamaları alınmıyor"),
    R(rxTomcat, "6.0.0-7.0.100;8.5.0-8.5.51;9.0.0-9.0.31", "CVE-2020-1938", .critical, "Ghostcat - AJP (8009) üzerinden dosya okuma / RCE (AJP dışarıya açıksa)"),
    R(rxTomcat, "7.0.0-7.0.82;8.5.0-8.5.23;9.0.0-9.0.1", "CVE-2017-12617", .high, "readonly=false iken PUT ile JSP yükleme -> RCE"),
    R(rxIIS, "7.0-8.6", "CVE-2015-1635", .high, "MS15-034 HTTP.sys Range başlığı RCE/DoS (yama durumu banner'dan görülemez)"),
    R(rxIIS, "0-10.0", "EOL", .medium, "Desteği biten Windows Server üzerinde IIS (<10.0)"),
    R(#"miniserv/([0-9][0-9.]*)"#, "1.882-1.921", "CVE-2019-15107", .critical, "Webmin parola sıfırlama modülünde kimlik doğrulamasız uzaktan komut çalıştırma"),
    R(#"mysql\D{0,6}(\d[\d.]*)"#, "5.1.0-5.1.63;5.5.0-5.5.24;5.6.0-5.6.6", "CVE-2012-2122", .high, "memcmp tabanlı kimlik doğrulama atlatma (yalnızca belirli derlemelerde)"),
    R(#"mysql\D{0,6}(\d[\d.]*)"#, "0-8.0.0", "EOL", .medium, "Desteği biten MySQL sürümü (<8.0)"),
    R(#"memcached\D{0,6}(\d[\d.]*)"#, "0-1.5.6", "CVE-2018-1000115", .high, "UDP amplifikasyon DDoS vektörü (UDP etkinse)"),
    R(#"memcached\D{0,6}(\d[\d.]*)"#, "0-1.4.33", "CVE-2016-8704 / CVE-2016-8705 / CVE-2016-8706", .critical, "Binary protokol tamsayı taşmaları - uzaktan kod çalıştırma"),
    R(#"redis\D{0,6}(\d[\d.]*)"#, "0-5.0.13;6.0.0-6.0.15;6.2.0-6.2.5", "CVE-2021-32761", .high, "BITFIELD tamsayı taşması (RCE olasılığı)"),
    R(#"elasticsearch\D{0,8}(\d[\d.]*)"#, "1.3.0-1.3.8;1.4.0-1.4.3", "CVE-2015-1427", .critical, "Groovy sandbox kaçışı - uzaktan kod çalıştırma"),
    R(#"elasticsearch\D{0,8}(\d[\d.]*)"#, "0-1.2.0", "CVE-2014-3120", .critical, "Dinamik script ile uzaktan kod çalıştırma"),
    R(#"docker\D{0,12}(\d[\d.]*)"#, "0-18.9.2", "CVE-2019-5736", .high, "runc kaçışı - konteynerden ana makineye root"),
    R(#"couchdb\D{0,6}(\d[\d.]*)"#, "1.0-1.7.0;2.0-2.1.1", "CVE-2017-12635 / CVE-2017-12636", .critical, "Yetki yükseltme + RCE kombinasyonu"),
    R(#"couchdb\D{0,6}(\d[\d.]*)"#, "0-3.2.2", "CVE-2022-24706", .critical, "Varsayılan Erlang cookie - epmd/dağıtım portu açıksa kimlik doğrulamasız RCE"),
    VRule(pat: #"jenkins[: /]+([0-9][0-9.]*)"#, ranges: [],
          fn: { v in (v.count == 2 && vcmp(v, [2, 442]) < 0) || (v.count >= 3 && vcmp(v, [2, 426, 3]) < 0) },
          cve: "CVE-2024-23897", sev: .critical, desc: "CLI args4j ile keyfi dosya okuma (RCE'ye kadar uzanabilir)")]

func versionRuleFindings(_ text: String) -> [Finding] {
    var out = [Finding]()
    if text.isEmpty { return out }
    for r in cveVersionRules {
        guard let m = rxMatch(r.pat, text), let ver = parseVersion(m[1]) else { continue }
        let hit = r.fn?(ver) ?? r.ranges.contains { vcmp($0.0, ver) <= 0 && vcmp(ver, $0.1) < 0 }
        if hit { out.append(Finding(sev: r.sev, id: r.cve, desc: r.desc, conf: "Orta [sürüm eşleşmesi]", src: "sürüm", evidence: m[1])) }
    }
    return out
}
func signatureFindings(_ text: String) -> [Finding] {
    var out = [Finding]()
    if text.isEmpty { return out }
    let low = text.lowercased()
    let pm: [String: Sev] = ["kritik": .critical, "yüksek": .high, "orta": .medium, "bilgi": .info]
    for (key, pat, cve, desc) in cveSignatures {
        if supersededSigs.contains(key) || !rxTest(pat, low) { continue }
        let parts = desc.components(separatedBy: " - ")
        let rest = parts.count > 1 ? parts.dropFirst().joined(separator: " - ") : desc
        var sev = pm[parts[0].trimmingCharacters(in: .whitespaces).lowercased()] ?? .info
        let hasVer = pat.rangeOfCharacter(from: .decimalDigits) != nil
        let conf: String
        if cve == "N/A" { if sev > .medium { sev = .medium }; conf = "Düşük [genel kontrol önerisi, doğrulanmadı]" }
        else if hasVer { conf = "Orta [sürüm eşleşmesi]" }
        else { conf = "Düşük [ürün adı eşleşmesi, sürüm doğrulanamadı]" }
        out.append(Finding(sev: sev, id: cve, desc: rest, conf: conf, src: "imza"))
    }
    return out
}
let portExposure: [Int: (Sev, String, String)] = [
    21: (.low, "FTP", "FTP kimlik bilgilerini açık metin taşır; SFTP/FTPS tercih edilmeli, anonim erişim kontrol edilmeli"),
    23: (.high, "Telnet", "Şifresiz uzaktan yönetim: parola ve oturum trafiği açık metin akar"),
    111: (.low, "RPCBind", "rpcbind servis haritası sızdırır (rpcinfo); NFS/NIS kontrol edilmeli"),
    135: (.medium, "MSRPC", "MSRPC dışarıya açık: DCOM/RPC saldırı yüzeyi ve bilgi sızıntısı"),
    139: (.medium, "NetBIOS", "NetBIOS/SMB dışarıya açık: null session / paylaşım numaralandırma riski"),
    445: (.high, "SMB", "SMB dışarıya açık: MS17-010 (CVE-2017-0144), SMBGhost (CVE-2020-0796), NTLM relay riski - bu tarayıcı yama durumunu doğrulamaz"),
    512: (.medium, "rexec", "r-servisleri: zayıf kimlik doğrulama, açık metin"),
    513: (.medium, "rlogin", "r-servisleri: zayıf kimlik doğrulama, açık metin"),
    1099: (.high, "Java RMI", "Java RMI registry dışarıya açık: deserialization yoluyla RCE riski"),
    1433: (.medium, "MSSQL", "Veritabanı doğrudan ağa açık: sa hesabı / brute-force riski"),
    1521: (.medium, "Oracle TNS", "Oracle listener dışarıya açık: TNS poisoning / brute-force riski"),
    2049: (.medium, "NFS", "NFS dışarıya açık: showmount ile paylaşımlar ve no_root_squash riski"),
    2181: (.medium, "ZooKeeper", "ZooKeeper varsayılan olarak kimlik doğrulamasız; 4lw komutları bilgi sızdırır"),
    2375: (.high, "Docker API", "Docker API TCP/2375 dışarıya açık: doğrulanırsa ana makine kontrolü ele geçirilebilir"),
    2379: (.medium, "etcd", "etcd istemci portu açık: kimlik doğrulama yoksa tüm anahtar/gizli bilgiler okunabilir"),
    3306: (.medium, "MySQL", "Veritabanı doğrudan ağa açık: brute-force / sürüm zafiyeti riski"),
    3389: (.high, "RDP", "RDP dışarıya açık: BlueKeep (CVE-2019-0708) ve brute-force riski; NLA zorunlu olmalı"),
    4786: (.high, "Cisco Smart Install", "Smart Install (CVE-2018-0171) açık: yama yoksa uzaktan kod çalıştırma / yapılandırma çekme"),
    5432: (.medium, "PostgreSQL", "Veritabanı doğrudan ağa açık: brute-force / pg_hba.conf yanlış yapılandırma riski"),
    5555: (.high, "ADB", "Android Debug Bridge ağa açık: kimlik doğrulamasız shell riski"),
    5900: (.medium, "VNC", "VNC dışarıya açık: zayıf/yok parola ve brute-force riski"),
    5984: (.medium, "CouchDB", "CouchDB dışarıya açık: 'admin party' ve sürüm zafiyetleri kontrol edilmeli"),
    6000: (.high, "X11", "X11 ağa açık: ekran/klavye yakalama riski (xhost +)"),
    6379: (.high, "Redis", "Redis dışarıya açık: AUTH yoksa tam erişim, çoğu zaman RCE zinciri"),
    7001: (.medium, "WebLogic", "WebLogic konsolu dışarıya açık: CVE-2020-14882 ve benzeri RCE geçmişi"),
    7547: (.medium, "TR-069", "TR-069 (CWMP) dışarıya açık: modem/CPE istismar geçmişi (Misfortune Cookie, Mirai)"),
    8009: (.high, "AJP", "AJP13 açık: Tomcat Ghostcat (CVE-2020-1938) ile dosya okuma / RCE riski"),
    9100: (.low, "JetDirect", "RAW yazıcı portu açık: yazıcı işi/ayar manipülasyonu"),
    9200: (.medium, "Elasticsearch", "Elasticsearch dışarıya açık: kimlik doğrulama yoksa tüm indeksler okunabilir"),
    10250: (.medium, "Kubelet", "Kubelet API açık: anonim erişim açıksa pod komut çalıştırma"),
    11211: (.medium, "Memcached", "Memcached dışarıya açık: veri sızıntısı + amplifikasyon riski"),
    16992: (.high, "Intel AMT", "Intel AMT (CVE-2017-5689) kimlik doğrulama atlatma kontrolü gerekir"),
    27017: (.medium, "MongoDB", "MongoDB dışarıya açık: kimlik doğrulama yoksa tüm veritabanları okunabilir"),
    61616: (.high, "ActiveMQ OpenWire", "ActiveMQ OpenWire açık: CVE-2023-46604 (RCE) için sürüm kontrolü şart")]
let udpExposure: [Int: (Sev, String, String)] = [
    67: (.low, "DHCP", "DHCP sunucusu yanıt veriyor"),
    69: (.medium, "TFTP", "TFTP yanıt veriyor: kimlik doğrulamasız dosya aktarımı (yapılandırma/firmware sızıntısı)"),
    123: (.low, "NTP", "NTP yanıt veriyor: monlist/amplifikasyon ve zaman manipülasyonu kontrol edilmeli"),
    137: (.low, "NetBIOS-NS", "NetBIOS isim servisi host/domain adı sızdırır"),
    500: (.info, "IKE", "IKE/ISAKMP yanıt veriyor: VPN uç noktası (Aggressive Mode kontrol edilmeli)"),
    1900: (.medium, "SSDP/UPnP", "UPnP/SSDP dışarıya açık: DDoS amplifikasyonu ve NAT yönetimi riski"),
    5353: (.low, "mDNS", "mDNS yanıt veriyor: yerel ağ bilgisi sızıntısı"),
    11211: (.high, "Memcached UDP", "Memcached UDP açık: büyük çaplı DDoS amplifikasyonu (CVE-2018-1000115)")]

func estimateOS(_ ttl: Int?) -> String {
    guard let ttl = ttl else { return "Bilinmiyor" }
    let initial = [32, 64, 128, 255].first { ttl <= $0 }
    let hop = initial.map { ", ~\($0 - ttl) hop" } ?? ""
    if ttl <= 64 { return "Linux / Unix / macOS (TTL: \(ttl) -> Varsayılan 64\(hop))" }
    if ttl <= 128 { return "Windows Server / Desktop (TTL: \(ttl) -> Varsayılan 128\(hop))" }
    if ttl <= 255 { return "Cisco IOS / Network Router / BSD (TTL: \(ttl) -> Varsayılan 255\(hop))" }
    return "Özel / Uzak Ağ Cihazı (TTL: \(ttl))"
}

// MARK: - TLS zayıflık analizi
let weakTLSProtocols: Set<String> = ["SSLv2", "SSLv3", "TLSv1", "TLSv1.1"]
let weakCipherPatterns: [(String, String)] = [
    ("RC4", "RC4 - kirilabilir akis sifreleme"),
    ("(?<![A-Z0-9])DES(?![A-Z0-9])", "DES - kirilabilir, cok kisa anahtar"),
    ("3DES|DES-CBC3", "3DES - Sweet32 saldirisina acik"),
    ("(?<![A-Z])NULL(?![A-Z])", "NULL sifreleme - veri sifrelenmiyor"),
    ("EXPORT|(?<![A-Z])EXP[-_]", "EXPORT sinifi - kasitli zayiflatilmis sifreleme (FREAK riski)"),
    ("MD5", "MD5 tabanli MAC - collision saldirilarina acik"),
    ("anon|(?<![A-Z])ADH[-_]|AECDH", "Anonim key exchange - MITM korumasi yok")]
func analyzeCipher(_ n: String) -> [String] { weakCipherPatterns.filter { rxTest($0.0, n) }.map { $0.1 } }
let cipherTable: [UInt16: String] = {
    var d = [UInt16: String]()
    let s = "1301 TLS_AES_128_GCM_SHA256|1302 TLS_AES_256_GCM_SHA384|1303 TLS_CHACHA20_POLY1305_SHA256|C02B TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256|C02C TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384|C02F TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256|C030 TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384|CCA8 TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256|CCA9 TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256|009C TLS_RSA_WITH_AES_128_GCM_SHA256|009D TLS_RSA_WITH_AES_256_GCM_SHA384|002F TLS_RSA_WITH_AES_128_CBC_SHA|0035 TLS_RSA_WITH_AES_256_CBC_SHA|003C TLS_RSA_WITH_AES_128_CBC_SHA256|003D TLS_RSA_WITH_AES_256_CBC_SHA256|C013 TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA|C014 TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA|C009 TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA|C00A TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA|000A TLS_RSA_WITH_3DES_EDE_CBC_SHA|C012 TLS_ECDHE_RSA_WITH_3DES_EDE_CBC_SHA|0005 TLS_RSA_WITH_RC4_128_SHA|0004 TLS_RSA_WITH_RC4_128_MD5|C011 TLS_ECDHE_RSA_WITH_RC4_128_SHA|0009 TLS_RSA_WITH_DES_CBC_SHA|0001 TLS_RSA_WITH_NULL_MD5|0002 TLS_RSA_WITH_NULL_SHA|0033 TLS_DHE_RSA_WITH_AES_128_CBC_SHA|0039 TLS_DHE_RSA_WITH_AES_256_CBC_SHA|009E TLS_DHE_RSA_WITH_AES_128_GCM_SHA256|009F TLS_DHE_RSA_WITH_AES_256_GCM_SHA384"
    for e in s.split(separator: "|") { let p = e.split(separator: " "); if p.count == 2, let k = UInt16(p[0], radix: 16) { d[k] = String(p[1]) } }
    return d
}()
func cipherBits(_ n: String) -> Int? {
    if n.contains("3DES") { return 168 }
    if n.contains("NULL") { return 0 }
    if n.contains("_DES_") { return 56 }
    if n.contains("256") || n.contains("CHACHA20") { return 256 }
    if n.contains("128") { return 128 }
    return nil
}
func tlsVerName(_ v: UInt16) -> String {
    switch v { case 0x0300: return "SSLv3"; case 0x0301: return "TLSv1"; case 0x0302: return "TLSv1.1"; case 0x0303: return "TLSv1.2"; case 0x0304: return "TLSv1.3"; default: return String(format: "0x%04X", v) }
}

// MARK: - Minimal X.509 (DER) ayrıştırıcı
struct DErr: Error {}
struct DER { let tag: UInt8; let val: [UInt8]; let raw: [UInt8] }
func derRead(_ d: [UInt8], _ p0: Int) throws -> (UInt8, [UInt8], Int) {
    var p = p0
    guard p + 2 <= d.count else { throw DErr() }
    let tag = d[p]; var len = Int(d[p + 1]); p += 2
    if len & 0x80 != 0 {
        let n = len & 0x7F
        guard n > 0, n <= 4, p + n <= d.count else { throw DErr() }
        len = 0; for i in 0..<n { len = (len << 8) | Int(d[p + i]) }; p += n
    }
    guard p + len <= d.count else { throw DErr() }
    return (tag, Array(d[p..<p + len]), p + len)
}
func derKids(_ d: [UInt8]) throws -> [DER] {
    var out = [DER](), p = 0
    while p < d.count { let s = p; let (t, v, np) = try derRead(d, p); p = np; out.append(DER(tag: t, val: v, raw: Array(d[s..<p]))) }
    return out
}
func derOID(_ b: [UInt8]) -> String {
    guard let f = b.first else { return "" }
    var parts = [Int(f) / 40, Int(f) % 40], val = 0
    for x in b.dropFirst() { val = (val << 7) | Int(x & 0x7F); if x & 0x80 == 0 { parts.append(val); val = 0 } }
    return parts.map(String.init).joined(separator: ".")
}
func derStr(_ tag: UInt8, _ v: [UInt8]) -> String {
    if tag == 0x1E { return String(bytes: v, encoding: .utf16BigEndian) ?? "" }
    if tag == 0x14 { return String(bytes: v, encoding: .isoLatin1) ?? "" }
    return String(decoding: v, as: UTF8.self)
}
func derName(_ v: [UInt8]) -> [String: String] {
    var out = [String: String]()
    guard let rdns = try? derKids(v) else { return out }
    for r in rdns { for atv in (try? derKids(r.val)) ?? [] {
        if let ch = try? derKids(atv.val), ch.count == 2 { let k = derOID(ch[0].val); if out[k] == nil { out[k] = derStr(ch[1].tag, ch[1].val) } } } }
    return out
}
func derTime(_ tag: UInt8, _ v: [UInt8]) throws -> Date {
    var s = String(decoding: v, as: UTF8.self)
    if s.hasSuffix("Z") { s.removeLast() }
    if tag == 0x17 { guard let yy = Int(s.prefix(2)) else { throw DErr() }; s = String(format: "%04d", yy < 50 ? 2000 + yy : 1900 + yy) + s.dropFirst(2) }
    s = String(s.split(separator: ".")[0])
    while s.count < 14 { s += "0" }
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyyMMddHHmmss"
    guard let d = f.date(from: String(s.prefix(14))) else { throw DErr() }
    return d
}
func bitLen(_ b: [UInt8]) -> Int {
    let t = Array(b.drop(while: { $0 == 0 }))
    guard let f = t.first else { return 0 }
    return (t.count - 1) * 8 + (8 - f.leadingZeroBitCount)
}
struct CertInfo { var cn = "Bilinmiyor"; var issuerCN: String?; var issuerOrg: String?; var notBefore = Date(), notAfter = Date(); var san = [String](); var selfSigned = false; var keyType = ""; var keyBits: Int?; var sigAlg = "" }
let sigAlgs: [String: String] = ["1.2.840.113549.1.1.4": "md5WithRSA", "1.2.840.113549.1.1.5": "sha1WithRSA", "1.2.840.113549.1.1.11": "sha256WithRSA", "1.2.840.113549.1.1.12": "sha384WithRSA", "1.2.840.113549.1.1.13": "sha512WithRSA", "1.2.840.113549.1.1.10": "RSASSA-PSS", "1.2.840.10045.4.1": "ecdsa-SHA1", "1.2.840.10045.4.3.2": "ecdsa-SHA256", "1.2.840.10045.4.3.3": "ecdsa-SHA384", "1.2.840.10045.4.3.4": "ecdsa-SHA512", "1.3.101.112": "Ed25519"]
let weakSigAlgs: Set<String> = ["md5WithRSA", "sha1WithRSA", "ecdsa-SHA1"]
let ecCurves: [String: Int] = ["1.2.840.10045.3.1.7": 256, "1.3.132.0.34": 384, "1.3.132.0.35": 521, "1.3.132.0.33": 224, "1.3.132.0.10": 256]
func parseX509(_ der: [UInt8]) -> CertInfo? {
    do {
        let top = try derKids(der)
        let items = try derKids(top[0].val)
        let tbs = try derKids(items[0].val)
        let i = tbs[0].tag == 0xA0 ? 1 : 0
        var c = CertInfo()
        let sigOID = derOID(try derKids(tbs[i + 1].val)[0].val)
        let issuer = derName(tbs[i + 2].val), subject = derName(tbs[i + 4].val)
        let validity = try derKids(tbs[i + 3].val)
        c.notBefore = try derTime(validity[0].tag, validity[0].val)
        c.notAfter = try derTime(validity[1].tag, validity[1].val)
        c.cn = subject["2.5.4.3"] ?? "Bilinmiyor"; c.issuerCN = issuer["2.5.4.3"]; c.issuerOrg = issuer["2.5.4.10"]
        c.selfSigned = tbs[i + 2].raw == tbs[i + 4].raw
        c.sigAlg = sigAlgs[sigOID] ?? sigOID
        let spki = try derKids(tbs[i + 5].val)
        let pkAlg = try derKids(spki[0].val)
        let pkOID = derOID(pkAlg[0].val)
        c.keyType = pkOID
        if pkOID == "1.2.840.113549.1.1.1" {
            c.keyType = "RSA"
            let rsa = try derKids(try derKids(Array(spki[1].val.dropFirst()))[0].val)
            c.keyBits = bitLen(rsa[0].val)
        } else if pkOID == "1.2.840.10045.2.1" {
            c.keyType = "EC"; c.keyBits = pkAlg.count > 1 ? ecCurves[derOID(pkAlg[1].val)] : nil
        } else if pkOID == "1.3.101.112" { c.keyType = "Ed25519"; c.keyBits = 256 }
        for e in tbs.dropFirst(i + 6) where e.tag == 0xA3 {
            for ext in try derKids(try derKids(e.val)[0].val) {
                let parts = try derKids(ext.val)
                guard derOID(parts[0].val) == "2.5.29.17", let last = parts.last else { continue }
                for n in try derKids(try derKids(last.val)[0].val) {
                    if n.tag == 0x82 { c.san.append(String(decoding: n.val, as: UTF8.self)) }
                    else if n.tag == 0x87 {
                        if n.val.count == 4 { c.san.append(n.val.map(String.init).joined(separator: ".")) }
                        else if n.val.count == 16 {
                            var buf = [CChar](repeating: 0, count: 64); var a = in6_addr()
                            withUnsafeMutableBytes(of: &a) { $0.copyBytes(from: n.val) }
                            if inet_ntop(AF_INET6, &a, &buf, 64) != nil { c.san.append(String(cString: buf)) }
                        }
                    }
                }
            }
        }
        return c
    } catch { return nil }
}
func certHostMatches(_ host: String, _ san: [String], _ cn: String) -> Bool? {
    let names = !san.isEmpty ? san : (cn != "Bilinmiyor" ? [cn] : [])
    if names.isEmpty { return nil }
    let h = host.lowercased()
    for n0 in names {
        let n = n0.lowercased()
        if n == h { return true }
        if n.hasPrefix("*."), let dot = h.firstIndex(of: "."), String(h[h.index(after: dot)...]) == String(n.dropFirst(2)) { return true }
    }
    return false
}

// MARK: - ICMP TTL (iOS: yetkisiz SOCK_DGRAM ICMP, yalnız IPv4)
func icmpTTLProbe(_ ip: String, v6: Bool, timeout: Double) -> Int? {
    if v6 { return nil }
    let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)
    if fd < 0 { return nil }
    defer { close(fd) }
    var tv = timeval(tv_sec: Int(timeout), tv_usec: Int32((timeout - floor(timeout)) * 1_000_000))
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
    var addr = sockaddr_in()
    addr.sin_family = sa_family_t(AF_INET); addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else { return nil }
    let payload = Array("dark_port-ttl-probe".utf8)
    var pkt: [UInt8] = [8, 0, 0, 0, 0x44, 0x50, 0, 1] + payload
    if pkt.count % 2 == 1 { pkt.append(0) }
    var s: UInt32 = 0
    for k in stride(from: 0, to: pkt.count, by: 2) { s += UInt32(pkt[k]) << 8 | UInt32(pkt[k + 1]) }
    s = (s >> 16) + (s & 0xFFFF); s += s >> 16
    let cs = ~UInt16(truncatingIfNeeded: s)
    pkt[2] = UInt8(cs >> 8); pkt[3] = UInt8(cs & 0xff)
    let sent = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(fd, pkt, pkt.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
    if sent < 0 { return nil }
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
        var buf = [UInt8](repeating: 0, count: 2048)
        let n = recv(fd, &buf, 2048, 0)
        if n <= 0 { return nil }
        if buf[0] >> 4 == 4 {
            let ihl = Int(buf[0] & 0x0F) * 4
            if n >= ihl + 8, buf[ihl] == 0 { return Int(buf[8]) }
        }
    }
    return nil
}

// MARK: - Hedef genişletme
func expandTargets(_ spec: String, maxHosts: Int = 4096) throws -> [String] {
    var out = [String]()
    let cleaned = spec.split(whereSeparator: { $0 == "\n" }).map { $0.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0] }.joined(separator: ",")
    for tk in cleaned.split(whereSeparator: { $0 == "," || $0.isWhitespace }) {
        let token = String(tk)
        if token.contains("/") {
            let p = token.split(separator: "/")
            var a = in_addr()
            guard p.count == 2, let pre = Int(p[1]), (0...32).contains(pre), inet_pton(AF_INET, String(p[0]), &a) == 1 else { throw Msg(s: "Geçersiz CIDR (yalnız IPv4): \(token)") }
            let num = 1 << (32 - pre)
            if num > maxHosts + 2 { throw Msg(s: "CIDR çok büyük (\(num) adres, limit \(maxHosts)): \(token)") }
            let mask: UInt32 = pre == 0 ? 0 : ~UInt32(0) << UInt32(32 - pre)
            let base = UInt32(bigEndian: a.s_addr) & mask
            let (lo, hi) = num > 2 ? (1, num - 1) : (0, num)
            for k in lo..<hi { let v = base &+ UInt32(k); out.append("\(v >> 24).\((v >> 16) & 255).\((v >> 8) & 255).\(v & 255)") }
            continue
        }
        if let m = rxMatch(#"^(\d{1,3}\.\d{1,3}\.\d{1,3}\.)(\d{1,3})-(\d{1,3})$"#, token), let lo = Int(m[2]), let hi = Int(m[3]) {
            if lo > hi || hi > 255 { throw Msg(s: "Geçersiz aralık: \(token)") }
            for k in lo...hi { out.append("\(m[1])\(k)") }
            continue
        }
        out.append(token)
    }
    var seen = Set<String>(); let uniq = out.filter { seen.insert($0).inserted }
    if uniq.count > maxHosts { throw Msg(s: "Hedef sayısı limiti aşıyor (\(uniq.count) > \(maxHosts))") }
    return uniq
}
func parsePorts(_ str: String) throws -> [Int] {
    var s = Set<Int>()
    for part0 in str.split(separator: ",") {
        let part = part0.trimmingCharacters(in: .whitespaces)
        if part.isEmpty { continue }
        if part.contains("-") {
            let ab = part.split(separator: "-").compactMap { Int($0) }
            guard ab.count == 2, ab[0] <= ab[1], ab[0] >= 1, ab[1] <= 65535 else { throw Msg(s: "Geçersiz aralık (\(part)): Port aralığı 1-65535 arasında olmalıdır.") }
            s.formUnion(ab[0]...ab[1])
        } else {
            guard let p = Int(part), p >= 1, p <= 65535 else { throw Msg(s: "Geçersiz port (\(part)): Port 1-65535 arasında olmalıdır.") }
            s.insert(p)
        }
    }
    return s.sorted()
}
func resolvePortsArg(_ arg: String, udp: Bool) throws -> [Int] {
    let p = arg.lowercased().trimmingCharacters(in: .whitespaces)
    if p == "crit" { return udp ? udpCriticalPorts : criticalPorts }
    if p == "all" { return Array(1...65535) }
    if let pr = portPresets[p] { return (udp && p == "top") ? udpCriticalPorts : pr }
    return try parsePorts(arg)
}
func resolveHost(_ host: String, _ fam: Int32, _ udp: Bool) -> (String, Int32)? {
    var hints = addrinfo(); hints.ai_family = fam; hints.ai_socktype = udp ? SOCK_DGRAM : SOCK_STREAM
    var res: UnsafeMutablePointer<addrinfo>?
    guard getaddrinfo(host, nil, &hints, &res) == 0, let r = res else { return nil }
    defer { freeaddrinfo(res) }
    var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
    guard getnameinfo(r.pointee.ai_addr, r.pointee.ai_addrlen, &buf, socklen_t(buf.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
    return (String(cString: buf), r.pointee.ai_family)
}
func ptrLookup(_ ip: String) -> String? {
    var hints = addrinfo(); hints.ai_flags = AI_NUMERICHOST
    var res: UnsafeMutablePointer<addrinfo>?
    guard getaddrinfo(ip, nil, &hints, &res) == 0, let r = res else { return nil }
    defer { freeaddrinfo(res) }
    var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
    guard getnameinfo(r.pointee.ai_addr, r.pointee.ai_addrlen, &buf, socklen_t(buf.count), nil, 0, NI_NAMEREQD) == 0 else { return nil }
    return String(cString: buf)
}
func maximizeFD() -> Int? {
    var rl = rlimit()
    guard getrlimit(RLIMIT_NOFILE, &rl) == 0 else { return nil }
    var target = rl.rlim_max
    if target == RLIM_INFINITY || target > 10240 { target = 10240 }
    var n = rl; n.rlim_cur = target
    _ = setrlimit(RLIMIT_NOFILE, &n)
    _ = getrlimit(RLIMIT_NOFILE, &rl)
    return rl.rlim_cur == RLIM_INFINITY ? 10240 : Int(min(rl.rlim_cur, 10240))
}
let fdLimit = maximizeFD()

// MARK: - Ağ katmanı (Network.framework)
/// hedefYok: proxy hedefe ulaşamadı / yanıt vermedi (filtreli sayılır, proxy ölü sayılmaz)
enum CState { case ready, refused, timeout, error(Int32), hedefYok }
let tlsQ = DispatchQueue(label: "dp.tls")
func makeTLS(sni: String?, minV: tls_protocol_version_t, maxV: tls_protocol_version_t) -> NWProtocolTLS.Options {
    let o = NWProtocolTLS.Options()
    let so = o.securityProtocolOptions
    sec_protocol_options_set_verify_block(so, { _, _, done in done(true) }, tlsQ)
    if let s = sni { sec_protocol_options_set_tls_server_name(so, s) }
    sec_protocol_options_set_min_tls_protocol_version(so, minV)
    sec_protocol_options_set_max_tls_protocol_version(so, maxV)
    return o
}
final class Conn: @unchecked Sendable {
    let c: NWConnection; let q = DispatchQueue(label: "dp.conn"); let udp: Bool
    let proxyTarget: ProxXSecim?; let realHost: String; let realPort: UInt16
    var buf = Data(); var eof = false; var refused = false
    var waiter: ((Data?) -> Void)?; var tok = 0
    /// SOCKS5 aşaması: 0 = bağlanıyor/selamlaşma, 2 = CONNECT isteği gönderildi, yanıt bekleniyor
    var asama = 0
    init(host: String, port: UInt16, udp: Bool = false, tls: NWProtocolTLS.Options? = nil, proxyTarget: ProxXSecim? = nil) {
        self.udp = udp
        self.proxyTarget = proxyTarget
        self.realHost = host
        self.realPort = port
        let connectHost = proxyTarget?.host ?? host
        let connectPort: UInt16 = proxyTarget != nil ? UInt16(proxyTarget!.port) : port
        let params: NWParameters
        if udp { params = .udp } else { let t = NWProtocolTCP.Options(); t.noDelay = true; params = NWParameters(tls: tls, tcp: t) }
        c = NWConnection(host: NWEndpoint.Host(connectHost), port: NWEndpoint.Port(rawValue: connectPort) ?? 80, using: params)
    }
    static func map(_ e: NWError) -> CState {
        if case .posix(let p) = e { return p == .ECONNREFUSED ? .refused : .error(p.rawValue) }
        return .error(-1)
    }
    func start(_ timeout: Double) async -> CState {
        // Proxy modunda el sıkışma + CONNECT yanıtı için yeterli süre (eski 3 sn çok kısaydı, proxy'ler erken "ölü" sayılıyordu)
        let dl = proxyTarget != nil ? max(timeout * 4, 6.0) : timeout
        return await withCheckedContinuation { (cont: CheckedContinuation<CState, Never>) in
            var done = false
            let fin: (CState) -> Void = { [self] s in
                if done { return }; done = true
                cont.resume(returning: s)
                if case .ready = s { pump() } else { c.cancel() }
            }
            c.stateUpdateHandler = { [self] st in
                switch st {
                case .ready:
                    if proxyTarget != nil {
                        Task {
                            let sonuc = await socks5Handshake(timeout: dl)
                            q.async {
                                switch sonuc {
                                case .tamam: fin(.ready)
                                case .hedefKapali: fin(.refused)
                                case .hedefYok: fin(.hedefYok)
                                case .basarisiz: fin(.error(-10))
                                }
                            }
                        }
                    } else { fin(.ready) }
                case .failed(let e):
                    // Proxy modunda: proxy'ye bağlanamama hedef portun kapalı olması DEĞİLDİR.
                    if proxyTarget != nil { fin(.error(-11)) } else { fin(Conn.map(e)) }
                case .waiting(let e):
                    if case .posix(let p) = e {
                        if proxyTarget != nil {
                            if p == .ECONNREFUSED || p == .ENETUNREACH || p == .EHOSTUNREACH { fin(.error(-11)) }
                        } else if p == .ECONNREFUSED { fin(.refused) }
                        else if p == .ENETUNREACH || p == .EHOSTUNREACH { fin(.error(p.rawValue)) }
                    }
                default: break
                }
            }
            c.start(queue: q)
            q.asyncAfter(deadline: .now() + dl) { [self] in
                // CONNECT isteği gitti ama yanıt gelmediyse: hedef büyük ihtimalle filtreli, proxy sağlam.
                if proxyTarget != nil && asama == 2 { fin(.hedefYok) } else { fin(.timeout) }
            }
        }
    }

    // MARK: SOCKS5 (yalnızca proxyTarget doluyken kullanılır; CONNECT ile ham tünel açar)
    private enum Socks5Durum { case tamam, hedefKapali, hedefYok, basarisiz }
    private func ipv4Bytes(_ s: String) -> [UInt8]? {
        var a = in_addr()
        guard inet_pton(AF_INET, s, &a) == 1 else { return nil }
        return withUnsafeBytes(of: &a.s_addr) { Array($0) }
    }
    private func ipv6Bytes(_ s: String) -> [UInt8]? {
        var a = in6_addr()
        guard inet_pton(AF_INET6, s, &a) == 1 else { return nil }
        return withUnsafeBytes(of: &a) { Array($0) }
    }
    private func rawRecv(_ n: Int, timeout: Double) async -> Data? {
        await withCheckedContinuation { (cont: CheckedContinuation<Data?, Never>) in
            var done = false
            let finish: (Data?) -> Void = { d in if !done { done = true; cont.resume(returning: d) } }
            q.asyncAfter(deadline: .now() + timeout) { finish(nil) }
            func step(_ acc: Data) {
                c.receive(minimumIncompleteLength: 1, maximumLength: max(1, n - acc.count)) { d, _, complete, err in
                    var acc2 = acc
                    if let d = d { acc2.append(d) }
                    if err != nil { finish(nil); return }
                    if acc2.count >= n { finish(acc2.prefix(n)); return }
                    if complete { finish(nil); return }
                    step(acc2)
                }
            }
            step(Data())
        }
    }
    private func socks5Handshake(timeout: Double) async -> Socks5Durum {
        guard await send(Data([0x05, 0x01, 0x00])) else { return .basarisiz }
        guard let g = await rawRecv(2, timeout: timeout), g.count == 2, g[0] == 0x05, g[1] == 0x00 else { return .basarisiz }
        var req: [UInt8] = [0x05, 0x01, 0x00]
        if let ip4 = ipv4Bytes(realHost) {
            req += [0x01] + ip4
        } else if let ip6 = ipv6Bytes(realHost) {
            req += [0x04] + ip6
        } else {
            // Alan adı: yerelde çözülmez, proxy uzaktan çözer (DNS sızıntısı yok)
            let hb = Array(realHost.utf8)
            guard hb.count <= 255 else { return .basarisiz }
            req += [0x03, UInt8(hb.count)] + hb
        }
        req += [UInt8(realPort >> 8), UInt8(realPort & 0xff)]
        guard await send(Data(req)) else { return .basarisiz }
        q.sync { asama = 2 }
        guard let head = await rawRecv(4, timeout: timeout) else { return .hedefYok }
        guard head.count == 4, head[0] == 0x05 else { return .basarisiz }
        let rep = head[1], atyp = head[3]
        let addrLen: Int
        switch atyp {
        case 0x01: addrLen = 4
        case 0x04: addrLen = 16
        case 0x03:
            guard let lb = await rawRecv(1, timeout: timeout), let l = lb.first else { return .basarisiz }
            addrLen = Int(l)
        default: return .basarisiz
        }
        let tail = await rawRecv(addrLen + 2, timeout: timeout)
        switch rep {
        case 0x00: return tail != nil ? .tamam : .basarisiz
        case 0x05: return .hedefKapali
        case 0x02, 0x03, 0x04, 0x06: return .hedefYok
        default: return .basarisiz
        }
    }

    func pump() {
        c.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [self] d, _, complete, err in
            if let d = d, !d.isEmpty { buf.append(d) }
            if let err = err {
                if case .posix(let p) = err, p == .ECONNREFUSED { refused = true }
                eof = true
            } else if complete && !udp { eof = true }
            wake()
            if !eof { pump() }
        }
    }
    func wake() {
        guard let w = waiter else { return }
        if !buf.isEmpty { waiter = nil; let d = buf; buf = Data(); w(d) }
        else if eof { waiter = nil; w(Data()) }
    }
    /// nil = zaman aşımı, boş Data = bağlantı kapandı
    func recv(_ timeout: Double) async -> Data? {
        await withCheckedContinuation { (cont: CheckedContinuation<Data?, Never>) in
            q.async { [self] in
                if !buf.isEmpty { let d = buf; buf = Data(); cont.resume(returning: d); return }
                if eof { cont.resume(returning: Data()); return }
                tok += 1; let t = tok
                waiter = { cont.resume(returning: $0) }
                q.asyncAfter(deadline: .now() + timeout) { [self] in
                    if tok == t, let w = waiter { waiter = nil; w(nil) }
                }
            }
        }
    }
    func recvUntilIdle(_ per: Double, max: Int = 16384) async -> Data {
        var data = Data()
        while let ch = await recv(per), !ch.isEmpty { data.append(ch); if data.count > max { break } }
        return data
    }
    func send(_ d: Data) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            c.send(content: d, completion: .contentProcessed { cont.resume(returning: $0 == nil) })
        }
    }
    func wasRefused() -> Bool { q.sync { refused } }
    func cancel() { c.cancel() }
    func tlsMeta() -> (UInt16, UInt16, [UInt8]?)? {
        guard let m = c.metadata(definition: NWProtocolTLS.definition) as? NWProtocolTLS.Metadata else { return nil }
        let sm = m.securityProtocolMetadata
        let v = sec_protocol_metadata_get_negotiated_tls_protocol_version(sm).rawValue
        let cs = sec_protocol_metadata_get_negotiated_tls_ciphersuite(sm).rawValue
        var der: [UInt8]?
        _ = sec_protocol_metadata_access_peer_certificate_chain(sm) { sc in
            if der == nil { der = [UInt8](SecCertificateCopyData(sec_certificate_copy_ref(sc).takeRetainedValue()) as Data) }
        }
        return (v, cs, der)
    }
}

// MARK: - UDP payload'ları
func snmpDescr(_ d: [UInt8]) -> String {
    var found = [[UInt8]]()
    func walk(_ b: [UInt8]) {
        var p = 0
        while p + 2 <= b.count {
            let tag = b[p]; var ln = Int(b[p + 1]); p += 2
            if ln & 0x80 != 0 {
                let n = ln & 0x7F
                if n == 0 || n > 4 || p + n > b.count { return }
                ln = 0; for i in 0..<n { ln = (ln << 8) | Int(b[p + i]) }; p += n
            }
            if p + ln > b.count { return }
            let v = Array(b[p..<p + ln])
            if tag == 0x04 { found.append(v) } else if [0x30, 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0xA6, 0xA7, 0xA8].contains(tag) { walk(v) }
            p += ln
        }
    }
    walk(d)
    for v in found.reversed() {
        let t = String(decoding: v, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count >= 3, t.lowercased() != "public", v.allSatisfy({ ($0 >= 32 && $0 < 127) || $0 == 10 || $0 == 13 || $0 == 9 }) { return collapse(t) }
    }
    return ""
}
let ikeProbe: [UInt8] = {
    var attrs = [UInt8]()
    for (t, v) in [(1, 5), (2, 2), (3, 1), (4, 2), (11, 1), (12, 28800)] { attrs += u16(0x8000 | t) + u16(v) }
    let transform = u8(0) + u8(0) + u16(8 + attrs.count) + u8(1) + u8(1) + u16(0) + attrs
    let proposal = u8(0) + u8(0) + u16(8 + transform.count) + u8(1) + u8(1) + u8(0) + u8(1) + transform
    let sa = u8(0) + u8(0) + u16(12 + proposal.count) + u32(1) + u32(1) + proposal
    let header: [UInt8] = [0xde, 0xad, 0xbe, 0xef, 0x13, 0x37, 0xca, 0xfe] + [UInt8](repeating: 0, count: 8) + [1, 0x10, 2, 0] + u32(0) + u32(28 + sa.count)
    return header + sa
}()
let udpPayloads: [Int: [UInt8]] = [
    53: [0xaa, 0xaa, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0] + lbl("www") + lbl("google") + lbl("com") + [0, 0, 1, 0, 1],
    67: [1, 1, 6, 0] + [UInt8](repeating: 0, count: 320),
    69: [0, 1] + Array("netascii".utf8) + [0],
    123: [0x1b] + [UInt8](repeating: 0, count: 47),
    161: [0x30, 0x29, 0x02, 0x01, 0x01, 0x04, 0x06] + Array("public".utf8) + [0xa0, 0x1c, 0x02, 0x04, 0x71, 0x34, 0x56, 0x78, 0x02, 0x01, 0x00, 0x02, 0x01, 0x00, 0x30, 0x0e, 0x30, 0x0c, 0x06, 0x08, 0x2b, 0x06, 0x01, 0x02, 0x01, 0x01, 0x01, 0x00, 0x05, 0x00],
    500: ikeProbe,
    1900: Array("M-SEARCH * HTTP/1.1\r\nHost: 239.255.255.250:1900\r\nMan: \"ssdp:discover\"\r\nST: ssdp:all\r\n\r\n".utf8),
    137: [0x80, 0xf0, 0, 0x10, 0, 1, 0, 0, 0, 0, 0, 0, 0x20] + Array("CK".utf8) + [UInt8](repeating: 0x41, count: 30) + [0, 0, 0x21, 0, 1],
    5353: [0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0] + lbl("_services") + lbl("_dns-sd") + lbl("_udp") + lbl("local") + [0, 0, 0x0c, 0, 1],
    11211: [0, 0, 0, 0, 0, 1, 0, 0] + Array("stats\r\n".utf8)]
let dnsVersionBind: [UInt8] = [0xbe, 0xef, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0] + lbl("version") + lbl("bind") + [0, 0, 0x10, 0, 3]

// MARK: - Tarama motoru
@MainActor
final class PortScannerEngine {
    let targetInput: String; var targetIP = ""; let ports: [Int]; let concurrency: Int; let timeout: Double
    let isUDP: Bool; var v6: Bool; let delay: Double; let randomize: Bool; let tlsEnum: Bool; let osDetect: Bool; let autoFamily: Bool
    let proxyMode: Bool
    var stats = Stats(); var latencies = [Double](); var remoteTTL: Int?
    var results = [Int: PortResult](); var seen = Set<Int>()
    var summaryOpen = 0; var summaryCounts: [Sev: Int] = [:]
    var proxyYokLogged = false; var proxyBitti = false
    /// Proxy başına art arda hata sayacı (etiket -> sayı). Eşik aşılınca proxy ölü sayılır.
    var proxyHata = [String: Int]()
    let log: (String, Tone) -> Void; let tick: (Stats) -> Void; let stopped: () -> Bool
    var lastTick = Date.distantPast

    init(target: String, ports: [Int], concurrency: Int, timeout: Double, udp: Bool, v6: Bool, delay: Double, randomize: Bool,
         tlsEnum: Bool, osDetect: Bool, autoFamily: Bool, proxyMode: Bool, log: @escaping (String, Tone) -> Void, tick: @escaping (Stats) -> Void, stopped: @escaping () -> Bool) {
        targetInput = target; self.ports = ports; self.concurrency = concurrency; self.timeout = timeout; isUDP = udp; self.v6 = v6
        self.delay = delay; self.randomize = randomize; self.tlsEnum = tlsEnum; self.osDetect = osDetect; self.autoFamily = autoFamily
        self.proxyMode = proxyMode
        self.log = log; self.tick = tick; self.stopped = stopped; stats.total = ports.count
    }

    func resolve() async -> (Bool, String) {
        if proxyMode {
            // Proxy modunda hedef yerelde ÇÖZÜLMEZ (DNS sızıntısı olmasın) ve PTR sorgusu yapılmaz.
            var a6 = in6_addr()
            if inet_pton(AF_INET6, targetInput, &a6) == 1 { v6 = true }
            targetIP = targetInput
            return (true, "proxy modunda sorgulanmadı (yerel DNS sızıntısı olmasın)")
        }
        let tgt = targetInput, udp = isUDP
        var fams: [Int32] = [v6 ? AF_INET6 : AF_INET]
        if autoFamily { fams.append(v6 ? AF_INET : AF_INET6) }
        for f in fams {
            let r: (String, Int32)? = await blocking(5) { resolveHost(tgt, f, udp) }
            if let r = r {
                targetIP = r.0; v6 = r.1 == AF_INET6
                let ip = r.0
                let name: String? = await blocking(2.0) { ptrLookup(ip) }
                return (true, name ?? "Bilinmiyor")
            }
        }
        return (false, "Bilinmiyor")
    }
    func httpReq(_ path: String = "/") -> Data {
        var h = targetInput
        if h.contains(":") && !h.hasPrefix("[") { h = "[\(h)]" }
        return Data("GET \(path) HTTP/1.1\r\nHost: \(h)\r\nUser-Agent: dark_port/5.0.3\r\nAccept: */*\r\nConnection: close\r\n\r\n".utf8)
    }

    // --- HTTP ayrıştırma
    func parseHTTP(_ data: Data, _ svc0: String, _ scheme: String, tls: Bool = false) -> (String, Extra) {
        var svc = svc0, ex = Extra(); var raw = [String]()
        let text = String(decoding: data, as: UTF8.self)
        var head = text, body = ""
        if let r = text.range(of: "\r\n\r\n") { head = String(text[..<r.lowerBound]); body = String(text[r.upperBound...]) }
        let ML: NSRegularExpression.Options = [.caseInsensitive, .anchorsMatchLines]
        func hd(_ n: String) -> String? { rxMatch("^\(n):\\s*(.+)$", head, ML)?[1].trimmingCharacters(in: .whitespaces) }
        if let m = rxMatch(#"^HTTP\/[\d\.]+\s+(\d{3})\s*(.*)$"#, head, ML) { ex.kv["status_code"] = "\(m[1]) \(m[2])".trimmingCharacters(in: .whitespaces) }
        if let srv = hd("Server") { svc = "\(scheme) (\(srv))"; raw.append("Server: \(srv)") }
        for (h, k) in [("X-Powered-By", "powered_by"), ("X-AspNet-Version", "aspnet"), ("X-Generator", "generator")] {
            if let v = hd(h) { ex.kv[k] = v; raw.append("\(h): \(v)") }
        }
        if let m = rxMatch(#"^X-Jenkins:\s*(\S+)"#, head, ML) { raw.append("X-Jenkins: \(m[1])"); svc += " [Jenkins \(m[1])]" }
        if let v = hd("Content-Type") { ex.kv["content_type"] = v }
        if let v = hd("Location") { ex.kv["redirect"] = v }
        if let m = rxMatch("<title>(.*?)</title>", body, [.caseInsensitive, .dotMatchesLineSeparators]) { ex.kv["title"] = String(collapse(m[1]).prefix(45)) }
        if let m = rxMatch(#"apache tomcat/([\d.]+)"#, body) { raw.append("Apache Tomcat/\(m[1])") }
        let bl = body.lowercased()
        if bl.contains("wp-content") || bl.contains("wordpress") { svc += " [WordPress tespit edildi]" }
        if bl.contains("drupal") { svc += " [Drupal tespit edildi]" }
        if bl.contains("phpmyadmin") || head.lowercased().contains("phpmyadmin") { svc += " [phpMyAdmin tespit edildi]" }
        let is200 = (ex.kv["status_code"] ?? "").hasPrefix("200")
        if bl.contains("you know, for search") {
            let m = rxMatch(#""number"\s*:\s*"([\d.]+)""#, body)
            svc = m != nil ? "Elasticsearch (\(m![1]))" : "Elasticsearch"
            if let m = m { raw.append("Elasticsearch (\(m[1]))") }
            if is200 { ex.findings.append(Finding(sev: .high, id: "ES-NOAUTH", desc: "Elasticsearch REST API kimlik doğrulaması olmadan erişilebilir (küme bilgisi herkese açık)", conf: "Yüksek [doğrulandı]", src: "sonda")) }
        } else if rxTest(#""couchdb"\s*:\s*"welcome""#, bl) {
            let m = rxMatch(#""version"\s*:\s*"([\d.]+)""#, body)
            svc = m != nil ? "CouchDB (\(m![1]))" : "CouchDB"
            if let m = m { raw.append("CouchDB (\(m[1]))") }
        } else if body.contains("\"ApiVersion\"") && body.contains("\"Version\"") {
            let m = rxMatch(#""Version"\s*:\s*"([^"]+)""#, body)
            svc = m != nil ? "Docker API (\(m![1]))" : "Docker API"
            if let m = m { raw.append("Docker API (\(m[1]))") }
            if is200 { ex.findings.append(Finding(sev: .critical, id: "DOCKER-NOAUTH", desc: "Docker Engine API kimlik doğrulaması olmadan erişilebilir: ana makinede root eşdeğeri kontrol", conf: "Yüksek [doğrulandı]", src: "sonda")) }
        } else if (ex.kv["title"] ?? "").lowercased().contains("grafana") { svc += " [Grafana tespit edildi]" }
        else if (ex.kv["title"] ?? "").lowercased().contains("kibana") || rxTest("^kbn-name:", head, ML) { svc += " [Kibana tespit edildi]" }
        let secList = ["Strict-Transport-Security", "Content-Security-Policy", "X-Frame-Options", "X-Content-Type-Options", "X-XSS-Protection", "Referrer-Policy", "Permissions-Policy"]
        let sec = secList.filter { rxTest("^\($0):", head, ML) }
        if !sec.isEmpty {
            ex.kv["security_headers"] = sec.joined(separator: ", ")
            let miss = ["Strict-Transport-Security", "Content-Security-Policy", "X-Frame-Options", "X-Content-Type-Options"].filter { !sec.contains($0) && ($0 != "Strict-Transport-Security" || tls) }
            if !miss.isEmpty { ex.kv["missing_headers"] = miss.joined(separator: ", ") }
        } else { ex.kv["security_headers_missing"] = "Guvenlik basliklari eksik (HSTS/CSP/X-Frame-Options yok)" }
        var ci = [String]()
        for m in rxAll(#"^Set-Cookie:\s*([^=;\s]+)=[^\r\n]*"#, head, ML) {
            let low = m[0].lowercased(); var miss = [String]()
            if !low.contains("httponly") { miss.append("HttpOnly") }
            if tls && !low.contains("secure") { miss.append("Secure") }
            if !miss.isEmpty { ci.append("\(m[1]) (\(miss.joined(separator: "/")) yok)") }
        }
        if !ci.isEmpty { ex.kv["cookie_issues"] = ci.prefix(4).joined(separator: ", ") }
        ex.raw = raw.joined(separator: " | ")
        return (svc, ex)
    }

    func identifyBanner(_ d: Data, _ base: String?, _ svc: String) -> (String, String, String) {
        let b = [UInt8](d)
        if b.count > 7, b[4] == 0x0A, b[3] == 0, (0x30...0x39).contains(b[5]) {
            var ver = String(bytes: b[5...].prefix(while: { $0 != 0 }), encoding: .isoLatin1) ?? ""
            var product = "MySQL"
            if ver.hasPrefix("5.5.5-") { ver = String(ver.dropFirst(6)); product = "MariaDB" } else if ver.lowercased().contains("mariadb") { product = "MariaDB" }
            return ("\(product) (\(ver.prefix(40)))", ver, "mysql")
        }
        if d.starts(with: Array("RFB ".utf8)) {
            let v = String(decoding: b.prefix(11), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return ("VNC (\(v))", v, "vnc")
        }
        if b.first == 0xFF {
            var keep = [UInt8](), i = 0
            while i < b.count {
                if b[i] == 0xFF { i += (i + 1 < b.count && (0xFB...0xFE).contains(b[i + 1])) ? 3 : 2 } else { keep.append(b[i]); i += 1 }
            }
            let txt = collapse(String(decoding: keep, as: UTF8.self))
            return ("Telnet" + (txt.isEmpty ? "" : " (\(txt.prefix(25)))"), txt, "telnet")
        }
        let clean = collapse(String(decoding: d, as: UTF8.self).replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: " "))
        if !clean.isEmpty { return (base != nil ? "\(base!) (\(clean.prefix(25)))" : "Unknown Service (\(clean.prefix(25)))", clean, "text") }
        return (svc, "", "text")
    }
    func vncTypes(_ conn: Conn, _ banner: Data, _ to: Double) async -> [Int]? {
        _ = await conn.send(banner.prefix(12))
        guard let d = await conn.recv(to), !d.isEmpty else { return nil }
        let b = [UInt8](d)
        if banner.starts(with: Array("RFB 003.003".utf8)) { return b.count >= 4 ? [Int(b[3])] : nil }
        let n = Int(b[0])
        return n > 0 ? b.dropFirst().prefix(n).map { Int($0) } : nil
    }
    func runProbe(_ conn: Conn, _ port: Int, _ probe: [UInt8], _ svc0: String, _ slack: Double) async -> (String, Extra, String, Bool) {
        var svc = svc0, ex = Extra(), raw = "", ok = false
        _ = await conn.send(Data(probe))
        guard let d = await conn.recv(0.6 + slack), !d.isEmpty else { return (svc, ex, "", false) }
        let text = String(decoding: d, as: UTF8.self)
        if port == 6379 {
            if text.hasPrefix("+PONG") {
                ok = true; var ver = ""
                _ = await conn.send(Data("INFO server\r\n".utf8))
                let info = await conn.recvUntilIdle(0.5 + slack, max: 4096)
                if let m = rxMatch(#"redis_version:([\w.\-]+)"#, String(decoding: info, as: UTF8.self)) { ver = m[1] }
                svc = ver.isEmpty ? "Redis" : "Redis (\(ver))"; raw = ver.isEmpty ? "" : "Redis (\(ver))"
                ex.findings.append(Finding(sev: .critical, id: "REDIS-NOAUTH", desc: "Redis kimlik doğrulaması olmadan komut kabul ediyor (PING -> +PONG): veri okuma/yazma ve çoğu zaman RCE zinciri", conf: "Yüksek [doğrulandı]", src: "sonda"))
            } else if text.hasPrefix("-NOAUTH") || text.hasPrefix("-DENIED") || text.hasPrefix("-ERR") {
                ok = true
                svc = text.hasPrefix("-NOAUTH") ? "Redis (AUTH gerekli)" : "Redis (korumalı mod)"
                ex.findings.append(Finding(sev: .info, id: "REDIS-AUTH", desc: "Redis kimlik doğrulaması/korumalı mod aktif (iyi) - yine de internete açık olmamalı", conf: "Yüksek [doğrulandı]", src: "sonda"))
            }
        } else if port == 11211 {
            if let m = rxMatch(#"^VERSION\s+([\w.\-]+)"#, text) {
                ok = true; svc = "Memcached (\(m[1]))"; raw = svc
                ex.findings.append(Finding(sev: .high, id: "MEMCACHED-NOAUTH", desc: "Memcached kimlik doğrulaması olmadan yanıt veriyor: veri sızıntısı + (UDP açıksa) DDoS amplifikasyonu", conf: "Yüksek [doğrulandı]", src: "sonda"))
            }
        } else if port == 5432 {
            let f = d.first
            if f == 0x53 || f == 0x4E || f == 0x45 {
                ok = true
                if f == 0x53 { svc = "PostgreSQL (SSL destekli)" }
                else if f == 0x4E {
                    svc = "PostgreSQL (SSL yok)"
                    ex.findings.append(Finding(sev: .low, id: "PG-NOSSL", desc: "PostgreSQL SSL desteklemiyor: istemci trafiği ve parolalar şifresiz taşınır", conf: "Yüksek [doğrulandı]", src: "sonda"))
                } else { svc = "PostgreSQL" }
            }
        }
        return (svc, ex, raw, ok)
    }

    func grabBanner(_ conn: Conn, _ port: Int, _ rtt: Double) async -> (String, Extra, Bool) {
        let base = portServices[port]
        var svc = base ?? "Bilinmeyen Servis (Custom/Ephemeral)"
        var ex = Extra(), verified = false
        let slack = min(2.0, max(0, rtt) / 1000 * 4)
        if tlsPorts.contains(port) { return (svc, ex, false) }
        if httpPorts.contains(port) || svc.uppercased().contains("HTTP") {
            _ = await conn.send(httpReq(httpProbePaths[port] ?? "/"))
            let d = await conn.recvUntilIdle(0.35 + slack)
            if d.starts(with: Array("HTTP/".utf8)) { verified = true; (svc, ex) = parseHTTP(d, svc, "HTTP") }
            else if !d.isEmpty { verified = true; let (s, raw, _) = identifyBanner(d, base, svc); svc = s; ex.raw = raw }
        } else if bannerFirstPorts.contains(port) {
            if let d = await conn.recv(0.45 + slack), !d.isEmpty {
                verified = true
                let clean = collapse(String(decoding: d, as: UTF8.self).replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: " "))
                if !clean.isEmpty {
                    svc = "\(portServices[port] ?? "Servis") (\(clean.prefix(35)))"; ex.raw = clean
                    if clean.hasPrefix("SSH-1.99") { ex.findings = [Finding(sev: .medium, id: "SSH-V1", desc: "SSH protokol 1.99: eski SSHv1 ile uyumluluk açık olabilir (SSHv1 kırık)", conf: "Orta [banner]", src: "sonda")] }
                    else if clean.hasPrefix("SSH-1.") { ex.findings = [Finding(sev: .high, id: "SSH-V1", desc: "Yalnızca SSHv1 konuşuyor: kriptografik olarak kırık protokol", conf: "Yüksek [banner]", src: "sonda")] }
                }
            }
        } else {
            let d = (await conn.recv(0.25 + slack)) ?? Data()
            if !d.isEmpty {
                verified = true
                let (s, raw, kind) = identifyBanner(d, base, svc); svc = s; ex.raw = raw
                if kind == "vnc" {
                    let types = await vncTypes(conn, d, 0.5 + slack)
                    if let t = types, t.contains(1) { ex.findings = [Finding(sev: .critical, id: "VNC-NOAUTH", desc: "VNC kimlik doğrulaması YOK (güvenlik tipi 1: None): ekran/klavye kontrolü açık", conf: "Yüksek [doğrulandı]", src: "sonda")] }
                    else if let t = types { ex.findings = [Finding(sev: .info, id: "VNC-AUTH", desc: "VNC kimlik doğrulaması istiyor (güvenlik tipleri: \(t))", conf: "Yüksek [doğrulandı]", src: "sonda")] }
                }
            } else if let probe = serviceProbes[port] {
                let (s, e, raw, ok) = await runProbe(conn, port, probe, svc, slack)
                svc = s
                if ok { verified = true; ex = e; ex.raw = raw }
            } else if base == nil {
                _ = await conn.send(httpReq("/"))
                let resp = await conn.recvUntilIdle(0.35 + slack)
                if resp.starts(with: Array("HTTP/".utf8)) { verified = true; (svc, ex) = parseHTTP(resp, "HTTP-Alt (Tespit Edildi)", "HTTP") }
            }
        }
        return (svc, ex, verified)
    }

    // --- TLS
    func enumTLS(_ port: Int) async -> [(String, Bool?)] {
        // Proxy modunda doğrudan bağlantı kurulmaz (gerçek IP sızmasın)
        if proxyMode { return [] }
        var out = [(String, Bool?)]()
        let sni: String? = isIP(targetInput) ? nil : targetInput
        let vs: [(String, tls_protocol_version_t)] = [("TLS1.0", .TLSv10), ("TLS1.1", .TLSv11), ("TLS1.2", .TLSv12), ("TLS1.3", .TLSv13)]
        for (name, v) in vs {
            let c = Conn(host: targetIP, port: UInt16(port), tls: makeTLS(sni: sni, minV: v, maxV: v))
            switch await c.start(1.5) {
            case .ready: out.append((name, true))
            case .timeout: out.append((name, nil))
            default: out.append((name, false))
            }
            c.cancel()
        }
        return out
    }
    func checkSSL(_ host: String, _ port: Int, force: Bool) async -> TLSInfo? {
        // Proxy modunda doğrudan TLS bağlantısı kurulmaz (gerçek IP sızmasın)
        guard !proxyMode, tlsPorts.contains(port) || force else { return nil }
        let sni: String? = isIP(host) ? nil : host
        let conn = Conn(host: targetIP, port: UInt16(port), tls: makeTLS(sni: sni, minV: .TLSv10, maxV: .TLSv13))
        guard case .ready = await conn.start(2.5), let meta = conn.tlsMeta() else { conn.cancel(); return nil }
        var info = TLSInfo()
        info.version = tlsVerName(meta.0)
        info.cipher = cipherTable[meta.1] ?? String(format: "0x%04X", meta.1)
        info.cipherBits = cipherBits(info.cipher)
        var hostOK: Bool?
        if let der = meta.2, let c = parseX509(der) {
            info.cn = c.cn; info.issuer = c.issuerOrg ?? c.issuerCN ?? "Bilinmiyor"
            info.san = c.san.isEmpty ? "Yok" : c.san.prefix(4).joined(separator: ", ")
            let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "UTC")
            info.notBefore = f.string(from: c.notBefore); info.notAfter = f.string(from: c.notAfter)
            info.daysLeft = Int(floor(c.notAfter.timeIntervalSinceNow / 86400))
            info.selfSigned = c.selfSigned; info.keyType = c.keyType; info.keyBits = c.keyBits; info.sigAlg = c.sigAlg
            if !isIP(host) { hostOK = certHostMatches(host, c.san, c.cn) }
        }
        func add(_ s: Sev, _ m: String) { info.warnings.append(m); info.findings.append((s, m)) }
        if weakTLSProtocols.contains(info.version) { add(.high, "Zayıf/Eski protokol aktif: \(info.version) (devre dışı bırakılmalı)") }
        for w in analyzeCipher(info.cipher) { add(.medium, w) }
        if let b = info.cipherBits, b < 128 { add(.high, "Zayıf anahtar uzunluğu: \(b) bit (minimum 128 bit önerilir)") }
        if info.selfSigned { add(.medium, "Self-signed (kendinden imzalı) sertifika - güvenilir CA yok") }
        if let d = info.daysLeft {
            if d < 0 { add(.high, "Sertifikanın süresi DOLMUŞ (\(abs(d)) gün önce)") }
            else if d <= 15 { add(.medium, "Sertifika süresi yakında doluyor (\(d) gün kaldı)") }
        }
        if info.keyType == "RSA", let b = info.keyBits, b < 2048 { add(.high, "Sertifika RSA anahtarı kısa: \(b) bit (minimum 2048 önerilir)") }
        else if info.keyType == "EC", let b = info.keyBits, b < 224 { add(.high, "Sertifika EC anahtarı kısa: \(b) bit") }
        if let s = info.sigAlg, weakSigAlgs.contains(s) { add(.medium, "Zayıf sertifika imza algoritması: \(s)") }
        if hostOK == false { add(.low, "Sertifika hostname ile uyuşmuyor (\(host) sertifikanın CN/SAN listesinde yok)") }
        if httpsPorts.contains(port) || force {
            _ = await conn.send(httpReq("/"))
            info.http = await conn.recvUntilIdle(0.6)
        }
        conn.cancel()
        if tlsEnum {
            let prot = await enumTLS(port)
            let mark: (Bool?) -> String = { $0 == true ? "✓" : ($0 == false ? "✗" : "?") }
            info.protocols = prot.map { "\($0.0) \(mark($0.1))" }.joined(separator: " | ")
            let d = Dictionary(uniqueKeysWithValues: prot.map { ($0.0, $0.1) })
            if d["TLS1.0"] == true { add(.medium, "TLS 1.0 destekleniyor (PCI-DSS / modern standartlar için kapatılmalı)") }
            if d["TLS1.1"] == true { add(.medium, "TLS 1.1 destekleniyor (kullanımdan kaldırılmış protokol)") }
            if d["TLS1.3"] == false && d["TLS1.2"] == true { info.findings.append((.info, "TLS 1.3 desteklenmiyor (TLS 1.2 mevcut)")) }
        }
        return info
    }

    // --- Bulgu birleştirme
    func buildFindings(_ port: Int, _ svc: String, _ ex: Extra, _ ssl: TLSInfo?, _ verified: Bool) -> [Finding] {
        var f = ex.findings; let probeF = f
        if let s = ssl { for (sev, m) in s.findings { f.append(Finding(sev: sev, id: "TLS", desc: m, conf: "Yüksek [el sıkışma verisi]", src: "tls")) } }
        if verified {
            let text = "\(svc) \(ex.raw)"
            f += versionRuleFindings(text)
            func toks(_ s: String) -> Set<String> { Set(rxAll(#"CVE-\d{4}-\d{4,7}"#, s, []).map { $0[0] }) }
            var covered = Set<String>(); for x in f { covered.formUnion(toks(x.id)) }
            for x in signatureFindings(text) {
                let t = toks(x.id)
                if !t.isEmpty && t.isSubset(of: covered) { continue }
                if x.id == "N/A" && !probeF.isEmpty { continue }
                f.append(x); covered.formUnion(t)
            }
        }
        if probeF.isEmpty, let r = portExposure[port] { f.append(Finding(sev: r.0, id: r.1, desc: r.2, conf: "Düşük [port açık; zafiyet doğrulanmadı]", src: "port")) }
        var seenK = Set<String>(); var uniq = [Finding]()
        for x in f where seenK.insert(x.id + "|" + x.desc).inserted { uniq.append(x) }
        return uniq.enumerated().sorted { $0.element.sev != $1.element.sev ? $0.element.sev > $1.element.sev : $0.offset < $1.offset }.map { $0.element }
    }

    func analyze(_ conn: Conn, _ port: Int, _ lat: Double) async -> PortResult {
        var r = PortResult(port: port, status: "OPEN"); r.latency = lat
        let (s0, e0, v0) = await grabBanner(conn, port, lat)
        var svc = s0, ex = e0, verified = v0
        let force = !proxyMode && !verified && (portServices[port] == nil || httpPorts.contains(port)) && !tlsPorts.contains(port)
        let ssl = await checkSSL(targetInput, port, force: force)
        if let s = ssl {
            verified = true
            if s.http.starts(with: Array("HTTP/".utf8)) {
                let (s1, h) = parseHTTP(s.http, tlsPorts.contains(port) ? svc : "HTTPS-Alt (Tespit Edildi)", "HTTPS", tls: true)
                svc = s1
                var kv = ex.kv; kv.merge(h.kv) { _, n in n }
                ex = Extra(kv: kv, findings: ex.findings + h.findings, raw: [ex.raw, h.raw].filter { !$0.isEmpty }.joined(separator: " | "))
            } else if svc.hasPrefix("Bilinmeyen") { svc = "TLS Servisi (Bilinmeyen Uygulama)" }
        }
        r.kernel = remoteTTL != nil ? estimateOS(remoteTTL) : "OS tahmini yapılamadı (uzak TTL ölçülemedi: ICMP filtreli / ping yok)"
        r.cve = checkCVEMatch("\(svc) \(ex.raw)", verified: verified)
        r.findings = buildFindings(port, svc, ex, ssl, verified)
        r.service = svc; r.ssl = ssl; r.extra = ex
        r.accuracy = verified ? "Yüksek Güvenilirlik [Doğrulandı]" : "Düşük Güvenilirlik [Yalnızca port numarasından tahmin]"
        return r
    }

    // --- UDP
    func udpFollowup(_ port: Int, _ data: Data) async -> (String?, [Finding]) {
        var fs = [Finding](), desc: String?
        let b = [UInt8](data)
        if port == 161 && b.first == 0x30 {
            let d = String(snmpDescr(b).prefix(60))
            desc = d.isEmpty ? "SNMP (public community yanıt veriyor)" : "SNMP (public community: \(d))"
            fs.append(Finding(sev: .high, id: "SNMP-PUBLIC", desc: "SNMP 'public' community string ile yanıt veriyor: cihaz bilgisi/yapılandırma okunabilir (v1/v2c açık metin)", conf: "Yüksek [doğrulandı]", src: "sonda"))
        } else if port == 53 && b.count >= 12 {
            let ra = b[3] & 0x80, rcode = b[3] & 0x0F, an = Int(b[6]) << 8 | Int(b[7])
            if ra != 0 && rcode == 0 && an > 0 { fs.append(Finding(sev: .medium, id: "DNS-OPEN-RESOLVER", desc: "Açık DNS çözümleyici (recursion): DDoS amplifikasyonu ve cache snooping riski", conf: "Yüksek [doğrulandı]", src: "sonda")) }
            let c2 = Conn(host: targetIP, port: 53, udp: true)
            if case .ready = await c2.start(timeout) {
                _ = await c2.send(Data(dnsVersionBind))
                if let r = await c2.recv(timeout), !r.isEmpty {
                    let rb = [UInt8](r)
                    if let idx = findBytes(rb, [0xc0, 0x0c, 0, 0x10, 0, 3]) {
                        let tpos = idx + 6 + 4 + 2 + 1
                        if tpos <= rb.count, tpos >= 1 {
                            let end = min(rb.count, tpos + Int(rb[tpos - 1]))
                            let txt = String(decoding: rb[tpos..<end], as: UTF8.self)
                            if !txt.isEmpty {
                                desc = "DNS (version.bind: \(txt.prefix(40)))"
                                fs.append(Finding(sev: .low, id: "DNS-VERSION", desc: "DNS sürüm bilgisi ifşa ediliyor (version.bind): \(txt.prefix(40))", conf: "Yüksek [doğrulandı]", src: "sonda", evidence: String(txt.prefix(40))))
                            }
                        }
                    }
                }
            }
            c2.cancel()
        }
        if let rule = udpExposure[port], !fs.contains(where: { $0.src == "sonda" && $0.sev >= rule.0 }) {
            fs.append(Finding(sev: rule.0, id: rule.1, desc: rule.2, conf: "Yüksek [UDP yanıtı alındı]", src: "port"))
        }
        return (desc, fs)
    }
    func probeUDP(_ port: Int) async -> PortResult? {
        if proxyMode { return nil }
        if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1e9)) }
        let payload = Data(udpPayloads[port] ?? [0, 1, 2, 3])
        for attempt in 0..<2 {
            let t0 = Date()
            let c = Conn(host: targetIP, port: UInt16(port), udp: true)
            defer { c.cancel() }
            guard case .ready = await c.start(timeout) else { stats.scanned += 1; stats.uncertain += 1; return nil }
            _ = await c.send(payload)
            let d = await c.recv(timeout)
            if let d = d, !d.isEmpty {
                let lat = Date().timeIntervalSince(t0) * 1000
                latencies.append(lat); stats.scanned += 1; stats.open += 1
                let base = portServices[port] ?? "UDP Servis"
                var r = PortResult(port: port, status: "OPEN"); r.latency = (lat * 100).rounded() / 100
                r.service = "\(base) (Gerçek UDP Yanıtı Alındı)"
                if let (desc, fs) = Optional(await udpFollowup(port, d)) { if let ds = desc { r.service = ds }; r.findings = fs }
                r.accuracy = "Yüksek Güvenilirlik [UDP Yanıt Doğrulandı]"
                return r
            }
            if c.wasRefused() { stats.scanned += 1; stats.closed += 1; return nil }
            if d == nil && attempt == 1 {
                stats.scanned += 1; stats.filtered += 1
                var r = PortResult(port: port, status: "OPEN|FILTERED")
                r.service = "\(portServices[port] ?? "UDP Port") (Yanıt Alınamadı - Açık veya Filtreli olabilir)"
                r.errorType = "Timeout"; r.accuracy = "Belirsiz [yanıt yok, ICMP unreachable da gelmedi]"
                return r
            }
        }
        return nil
    }

    // --- TCP (yeniden deneme motoru)
    func probe(_ port: Int) async -> PortResult? {
        if isUDP { return proxyMode ? nil : await probeUDP(port) }
        if proxyMode { return await probeViaProxy(port) }
        for attempt in 0..<2 {
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1e9)) }
            let t0 = Date()
            let conn = Conn(host: targetIP, port: UInt16(port))
            switch await conn.start(timeout) {
            case .ready:
                let lat = Date().timeIntervalSince(t0) * 1000
                latencies.append(lat); stats.scanned += 1; stats.open += 1
                let r = await analyze(conn, port, lat)
                conn.cancel()
                var rr = r; rr.latency = (lat * 100).rounded() / 100
                return rr
            case .refused:
                stats.scanned += 1; stats.closed += 1
                return PortResult(port: port, status: "CLOSED", errorType: "Connection Refused")
            case .timeout:
                if attempt == 1 { stats.scanned += 1; stats.filtered += 1; return PortResult(port: port, status: "FILTERED", errorType: "Connection Timeout") }
            case .error(let e):
                if attempt == 1 { stats.scanned += 1; stats.uncertain += 1; return PortResult(port: port, status: "UNCERTAIN", errorType: "Network Unreachable / OS Error (\(e))") }
            case .hedefYok:
                break
            }
            conn.cancel()
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return nil
    }

    /// Proxy başarılı yanıt verdi (açık/kapalı/filtreli fark etmez): art arda hata sayacı sıfırlanır.
    func proxyBasarili(_ p: ProxXSecim) { proxyHata[p.etiket] = 0 }
    /// Proxy'ye bağlanamadı / el sıkışma bozuk / selamlaşmada zaman aşımı.
    /// Tek hata proxy'yi öldürmez; art arda 6 hatadan sonra havuzdan atılır ve sıradaki SOCKS5'e geçilir.
    func proxyBasarisiz(_ p: ProxXSecim, _ neden: String) {
        let n = (proxyHata[p.etiket] ?? 0) + 1
        proxyHata[p.etiket] = n
        if n >= 6 {
            proxyHata[p.etiket] = 0
            ProxXHavuz.paylasilan.olduIsaretle(p, https: true)
            log("[!] Proxy ölü işaretlendi (\(p.etiket), \(neden)): sıradaki SOCKS5'e geçiliyor.", .warn)
        }
    }

    /// SOCKS5 proxy üzerinden port denemesi. Gerçek IP ile asla doğrudan bağlanmaz.
    /// - proxy'ye bağlanamama / el sıkışma hatası / selamlaşmada timeout -> bu deneme başarısız, sıradaki proxy ile tekrar denenir
    ///   (art arda 6 hatada proxy ölü sayılır)
    /// - SOCKS5 REP 0x05 -> hedef port KAPALI (birden fazla proxy varsa ikinci proxy ile doğrulanır)
    /// - REP 0x02/0x03/0x04/0x06 veya CONNECT sonrası yanıtsızlık -> hedef FİLTRELİ (proxy ölü sayılmaz)
    /// - Havuz tükenirse: "veri yok (proxy yok)", tarama durur, gerçek IP'ye düşülmez
    func probeViaProxy(_ port: Int, azami: Int = 3) async -> PortResult? {
        var deneme = 0
        var kapaliGorulen = false
        while deneme < azami {
            if proxyBitti { break }
            guard let proxy = ProxXHavuz.paylasilan.secSocks5() else {
                proxyBitti = true
                if !proxyYokLogged {
                    proxyYokLogged = true
                    log("[!] Kullanılabilir SOCKS5 proxy kalmadı: veri yok (proxy yok). Gerçek IP ile hiçbir bağlantı kurulmadı.", .fail)
                }
                break
            }
            deneme += 1
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1e9)) }
            let t0 = Date()
            let conn = Conn(host: targetIP, port: UInt16(port), proxyTarget: proxy)
            switch await conn.start(timeout) {
            case .ready:
                proxyBasarili(proxy)
                let lat = Date().timeIntervalSince(t0) * 1000
                latencies.append(lat); stats.scanned += 1; stats.open += 1
                var r: PortResult
                if tlsPorts.contains(port) {
                    r = PortResult(port: port, status: "OPEN")
                    r.service = "\(portServices[port] ?? "Servis") (proxy modunda TLS detayı yok)"
                    r.accuracy = "Düşük Güvenilirlik [proxy modunda TLS analizi atlandı]"
                    if let rule = portExposure[port] {
                        r.findings = [Finding(sev: rule.0, id: rule.1, desc: rule.2, conf: "Düşük [port açık; zafiyet doğrulanmadı, proxy modu]", src: "port")]
                    }
                } else {
                    r = await analyze(conn, port, lat)
                }
                conn.cancel()
                r.latency = (lat * 100).rounded() / 100
                r.kernel = "OS tahmini yapılamadı (proxy modunda ICMP/TTL kullanılmaz)"
                return r
            case .refused:
                conn.cancel()
                proxyBasarili(proxy)
                // Bazı proxy'ler her şeye "refused" döner: birden fazla proxy varsa kapalı sonucu bir kez daha doğrula.
                if !kapaliGorulen && ProxXHavuz.paylasilan.toplam > 1 { kapaliGorulen = true; continue }
                stats.scanned += 1; stats.closed += 1
                return PortResult(port: port, status: "CLOSED", errorType: "Proxy üzerinden: Connection Refused")
            case .hedefYok:
                conn.cancel()
                proxyBasarili(proxy)
                stats.scanned += 1; stats.filtered += 1
                return PortResult(port: port, status: "FILTERED", errorType: "Proxy üzerinden: hedefe ulaşılamadı / yanıt yok")
            case .timeout:
                conn.cancel()
                proxyBasarisiz(proxy, "zaman aşımı")
            case .error(let e):
                conn.cancel()
                proxyBasarisiz(proxy, "bağlantı/el sıkışma hatası \(e)")
            }
        }
        stats.scanned += 1
        if kapaliGorulen {
            stats.closed += 1
            return PortResult(port: port, status: "CLOSED", errorType: "Proxy üzerinden: Connection Refused")
        }
        stats.uncertain += 1
        return PortResult(port: port, status: "UNCERTAIN", errorType: proxyBitti ? "Proxy yok (havuz boş, gerçek IP'ye düşülmedi)" : "Proxy denemeleri başarısız (gerçek IP'ye düşülmedi)")
    }

    // --- Çıktı
    func handle(_ res: PortResult?) {
        if Date().timeIntervalSince(lastTick) > 0.3 { lastTick = Date(); tick(stats) }
        guard let res = res, res.status == "OPEN" || res.status == "OPEN|FILTERED", !seen.contains(res.port) else { return }
        seen.insert(res.port); results[res.port] = res
        let lat = res.status == "OPEN" ? String(format: "%6.2f ms", res.latency) : "Filtreli"
        let svc = res.service.count > 60 ? String(res.service.prefix(57)) + "..." : res.service
        log("\(pad(String(res.port), 8)) | \(pad(svc, 30)) | \(lat)", .green)
        let ex = res.extra.kv
        func L(_ k: String, _ label: String, _ t: Tone) { if let v = ex[k] { log("    └── \(label): \(v)", t) } }
        L("status_code", "HTTP Status", .warn); L("title", "HTTP Title", .dim); L("redirect", "Yönlendirme (Redirect)", .warn)
        L("content_type", "Content-Type", .dim); L("powered_by", "X-Powered-By", .dim); L("security_headers", "Güvenlik Başlıkları", .green)
        L("missing_headers", "Eksik Başlıklar", .warn); L("cookie_issues", "Çerez Bayrakları", .warn)
        if let m = ex["security_headers_missing"] { log("    └── \(m)", .warn) }
        if let s = res.ssl {
            log("    └── TLS: \(s.version) | Şifre: \(s.cipher) (\(s.cipherBits.map(String.init) ?? "?") bit)", .warn)
            if let p = s.protocols { log("    └── Protokol Desteği: \(p)", .warn) }
            log("    └── Sertifika CN: \(s.cn) | Kuruluş: \(s.issuer)", .warn)
            log("    └── Alternatif Alanlar (SAN): \(s.san)", .warn)
            if let kb = s.keyBits { log("    └── Genel Anahtar: \(s.keyType ?? "?") \(kb) bit | İmza: \(s.sigAlg ?? "?")", .warn) }
            if let d = s.daysLeft { log("    └── Geçerlilik: \(s.notBefore) -> \(s.notAfter) (Kalan: \(d) gün)", .warn) }
            for w in s.warnings { log("    └── TLS ZAYIFLIK: \(w)", .fail) }
        } else if tlsPorts.contains(res.port) { log("    └── TLS analizi yapılamadı (handshake başarısız veya zaman aşımı) - gerçek veri yok", .dim) }
        let fnd = res.findings.filter { $0.src != "tls" }
        for f in fnd.prefix(6) {
            let cid = ["N/A", "TLS", "EOL"].contains(f.id) ? "" : "\(f.id) -> "
            let ev = f.evidence.map { " [\($0)]" } ?? ""
            log("    └── [\(f.sev.tr)] \(cid)\(f.desc)\(ev) (Güven: \(f.conf))", f.sev.tone)
        }
        if fnd.count > 6 { log("    └── ... +\(fnd.count - 6) bulgu daha (özet raporda)", .dim) }
        if let k = res.kernel { log("    └── OS / STACK: \(k)", .dim) }
        if !res.accuracy.isEmpty { log("    └── Servis Güvenilirlik Seviyesi: \(res.accuracy)", .dim) }
    }
    func printSummary() {
        var counts: [Sev: Int] = [.info: 0, .low: 0, .medium: 0, .high: 0, .critical: 0]
        for r in results.values { for f in r.findings { counts[f.sev, default: 0] += 1 } }
        var top = "TEMİZ"
        for s in [Sev.critical, .high, .medium, .low] where counts[s]! > 0 { top = s.tr; break }
        summaryOpen = results.count; summaryCounts = counts
        if results.isEmpty { return }
        log("\nÖZET - Açık Portlar (sıralı)", .bold)
        log("\(pad("PORT", 8)) | \(pad("SERVİS", 34)) | RİSK", .normal)
        log(String(repeating: "-", count: 68), .normal)
        for p in results.keys.sorted() {
            let r = results[p]!
            let svc = r.service.count <= 34 ? r.service : String(r.service.prefix(31)) + "..."
            let worst = r.findings.map { $0.sev }.max()
            let risk = worst != nil ? "\(worst!.tr) (\(r.findings.count) bulgu)" : "-"
            log("\(pad(String(p), 8)) | \(pad(svc, 34)) | \(risk)", worst?.tone ?? .green)
        }
        log(String(repeating: "-", count: 68), .normal)
        log("Bulgular -> Kritik: \(counts[.critical]!) | Yüksek: \(counts[.high]!) | Orta: \(counts[.medium]!) | Düşük: \(counts[.low]!) | Bilgi: \(counts[.info]!)", .bold)
        log("Genel Risk Seviyesi: \(top)", .bold)
        if results.values.contains(where: { $0.findings.contains { $0.src == "sürüm" } }) { log(backportNote, .dim) }
        if !isUDP && stats.total >= 100 && Double(stats.open) > Double(stats.total) * 0.5 {
            log("[!] Portların yarısından fazlası açık görünüyor: hedefin önünde firewall/tarpit olabilir, sonuçlara temkinli yaklaş.", .warn)
        }
    }

    func run() async -> Bool {
        let start = Date()
        if proxyMode && ProxXHavuz.paylasilan.toplam == 0 {
            log("[!] Proxy modu açık ama proxy listesi boş: veri yok (proxy yok). Tarama başlamadı.", .fail)
            return false
        }
        let (ok, ptr) = await resolve()
        if !ok { log("[!] Hedef IP adresi veya hostname çözümlenemedi: \(targetInput)", .fail); return false }
        if osDetect && !proxyMode { let ip = targetIP, v = v6; let t: Int? = await blocking(3.5) { icmpTTLProbe(ip, v6: v, timeout: 1.0) }; remoteTTL = t }
        let scanType = isUDP ? "Gerçek Zamanlı UDP Tarama (\(v6 ? "IPv6" : "IPv4"))" : "TCP Tarama & Derin Servis Analizi (\(v6 ? "IPv6" : "IPv4"))"
        log("\nHedef: \(targetInput) -> IP: \(targetIP) [\(scanType)]", .fail)
        log("Reverse DNS (PTR): \(ptr)", .dim)
        if proxyMode {
            log("Proxy modu aktif: tüm bağlantılar SOCKS5 üzerinden, hedef adı yerelde çözülmüyor, gerçek IP hedefe doğrudan bağlanmıyor. (TLS detayı ve UDP bu modda yok.)", .warn)
        }
        if osDetect {
            if proxyMode { log("Uzak TTL ölçülemedi (proxy modunda ICMP kullanılmaz) - OS tahmini yapılmadı", .dim) }
            else { log(remoteTTL != nil ? "Uzak TTL (ICMP ölçümü): \(estimateOS(remoteTTL)) - yaklaşık tahmin" : "Uzak TTL ölçülemedi (ICMP filtreli veya IPv6/yetki yok) - OS tahmini yapılmadı", .dim) }
        }
        log("\n\(pad("PORT", 8)) | \(pad("SERVİS / DERİN PARMAK İZİ", 30)) | GECİKME", .bold)
        log(String(repeating: "-", count: 68), .normal)
        var plist = ports
        if randomize { plist.shuffle() }
        await withTaskGroup(of: PortResult?.self) { g in
            var idx = 0
            for _ in 0..<min(concurrency, plist.count) { let p = plist[idx]; idx += 1; g.addTask { await self.probe(p) } }
            while let res = await g.next() {
                handle(res)
                if stopped() || proxyBitti { g.cancelAll(); continue }
                if idx < plist.count { let p = plist[idx]; idx += 1; g.addTask { await self.probe(p) } }
            }
        }
        tick(stats)
        if proxyBitti { log("[!] SOCKS5 proxy havuzu tükendi: kalan portlar için veri yok (proxy yok). Tarama durduruldu.", .fail) }
        if stopped() { log("[!] Tarama kullanıcı tarafından durduruldu. Taranan: \(stats.scanned)/\(stats.total) | Açık: \(stats.open)", .warn) }
        log(String(repeating: "-", count: 68), .normal)
        let el = Date().timeIntervalSince(start)
        let mn = latencies.min() ?? 0, mx = latencies.max() ?? 0, av = latencies.isEmpty ? 0 : latencies.reduce(0, +) / Double(latencies.count)
        log(String(format: "Tarama Tamamlandı | Süre: %.2fs", el), .green)
        log("Tarama İstatistikleri -> Açık: \(stats.open) | Kapalı: \(stats.closed) | Filtreli: \(stats.filtered) | Belirsiz: \(stats.uncertain) | Toplam: \(stats.scanned)", .bold)
        log(String(format: "Gecikme İstatistikleri (Latency) -> Min: %.2fms | Max: %.2fms | Ortalama: %.2fms", mn, mx, av), .dim)
        printSummary()
        return true
    }
}

// MARK: - Oturum / UI modeli
struct ScanConfig {
    var target = "", ports = "crit", udp = false, ipv6 = false, timing = 0
    var concurrency = 1500, timeout = 0.8, delay = 0.0
    var randomize = false, noPing = false, noTLSEnum = false, noOS = false
}
struct LogLine: Identifiable { let id: Int; let text: String; let tone: Tone }

@MainActor
final class ScanModel: ObservableObject {
    @Published var lines = [LogLine]()
    @Published var running = false
    @Published var stats = Stats()
    var stop = false; var task: Task<Void, Never>?; var counter = 0
    var report: String { lines.map { $0.text }.joined(separator: "\n") }
    func add(_ t: String, _ tone: Tone = .normal) { counter += 1; lines.append(LogLine(id: counter, text: t, tone: tone)) }

    func start(_ cfg: ScanConfig) {
        guard !running else { return }
        lines = []; stats = Stats(); stop = false; running = true; counter = 0
        task = Task { await self.session(cfg); self.running = false }
    }
    func cancel() { stop = true }

    func hostAlive(_ t: String, _ v6: Bool) async -> Bool {
        let up: Bool = await withTaskGroup(of: Bool.self) { g in
            for p in [80, 443, 22, 445, 3389, 8080, 53] {
                g.addTask {
                    let c = Conn(host: t, port: UInt16(p)); defer { c.cancel() }
                    switch await c.start(0.8) { case .ready, .refused: return true; default: return false }
                }
            }
            var any = false
            for await r in g where r { any = true }
            return any
        }
        if up { return true }
        let r: Int? = await blocking(1.8) { icmpTTLProbe(t, v6: v6, timeout: 0.8) }
        return r != nil
    }

    func session(_ cfg: ScanConfig) async {
        add("dark_port v5.0.3 | Yapımcı: leswes2", .header)
        add("Yalnızca sahibi olduğun veya yazılı izin aldığın sistemleri tara.\n", .dim)
        let proxyAktif = ProxXHavuz.proxyModu
        // Port taraması yalnız SOCKS5 tüneli destekler: HTTP/HTTPS seçiliyse hiç başlama, gerçek IP'ye düşme.
        if proxyAktif && ProxXHavuz.turKodu != "socks5" {
            add("[!] Port taramasında yalnız SOCKS5 desteklenir (seçili tür: \(ProxXHavuz.turEtiketi)). Tarama başlamadı: veri yok (proxy türü uygun değil). Gerçek IP ile bağlantı kurulmadı.", .fail)
            return
        }
        let targets: [String]
        do { targets = try expandTargets(cfg.target) } catch { add("[!] \((error as? Msg)?.s ?? "Hedef hatası")", .fail); return }
        if targets.isEmpty { add("[!] Hedef girilmedi.", .fail); return }
        let ports: [Int]
        do { ports = try resolvePortsArg(cfg.ports, udp: cfg.udp) } catch { add("[!] \((error as? Msg)?.s ?? "Port hatası")", .fail); return }
        if cfg.udp && proxyAktif {
            add("[!] Proxy modunda UDP taraması desteklenmiyor: veri yok (proxy modunda UDP desteklenmez).", .fail)
            return
        }
        let prof = cfg.timing > 0 ? timingProfiles[cfg.timing] : nil
        var conc = prof?.0 ?? cfg.concurrency
        let timeout = prof?.1 ?? cfg.timeout, delay = prof?.2 ?? cfg.delay
        if let lim = fdLimit {
            if conc > lim - 150 {
                add("[!] Uyarı: Dosya tanıtıcı (FD) limiti \(lim), istenen eşzamanlılık \(conc). Eşzamanlılık otomatik düşürüldü.", .warn)
                conc = max(10, lim - 300)
            }
        } else { add("[!] Uyarı: FD limiti okunamadı/yükseltilemedi. Yüksek eşzamanlılıkta bağlantı hataları görebilirsin.", .warn) }
        if proxyAktif && conc > 10 {
            add("[*] Proxy modu: proxy aşırı yüklenip yanlış sonuç vermesin diye eşzamanlılık 10'a düşürüldü.", .dim)
            conc = 10
        }
        if proxyAktif && ports.count > 2000 {
            add("[*] Proxy modunda \(ports.count) port çok uzun sürer (filtreli portlar proxy başına ~6 sn bekler). 'top' veya 'crit' önerilir.", .dim)
        }
        func v6For(_ t: String) -> Bool {
            var a = in6_addr()
            if inet_pton(AF_INET6, t, &a) == 1 { return true }
            return cfg.ipv6
        }
        var scanList = targets
        if targets.count > 1 && !cfg.noPing && !proxyAktif {
            add("[*] \(targets.count) hedef için host keşfi (TCP ping + ICMP)...", .dim)
            let alive: [String] = await withTaskGroup(of: (String, Bool).self) { g in
                var i = 0, out = [String]()
                for _ in 0..<min(64, targets.count) { let t = targets[i]; i += 1; g.addTask { (t, await self.hostAlive(t, v6For(t))) } }
                while let r = await g.next() {
                    if r.1 { out.append(r.0) }
                    if i < targets.count { let t = targets[i]; i += 1; g.addTask { (t, await self.hostAlive(t, v6For(t))) } }
                }
                return targets.filter { out.contains($0) }
            }
            scanList = alive
            add("[*] Canlı host: \(alive.count)/\(targets.count)", .dim)
        } else if targets.count > 1 && proxyAktif {
            add("[*] Proxy modunda host keşfi atlandı (gerçek IP sızdırmamak için); tüm hedefler sırayla taranacak.", .dim)
        }
        var hosts = 0, open = 0
        var agg: [Sev: Int] = [.info: 0, .low: 0, .medium: 0, .high: 0, .critical: 0]
        for t in scanList where !stop {
            let e = PortScannerEngine(target: t, ports: ports, concurrency: conc, timeout: timeout, udp: cfg.udp, v6: v6For(t), delay: delay,
                                      randomize: cfg.randomize, tlsEnum: !cfg.noTLSEnum, osDetect: !cfg.noOS, autoFamily: !cfg.ipv6 && !isIP(t),
                                      proxyMode: proxyAktif,
                                      log: { [weak self] s, tn in self?.add(s, tn) }, tick: { [weak self] s in self?.stats = s }, stopped: { [weak self] in self?.stop ?? true })
            if await e.run() { hosts += 1; open += e.summaryOpen; for (s, c) in e.summaryCounts { agg[s, default: 0] += c } }
            if e.proxyBitti { break }
        }
        if scanList.count > 1 {
            add("\nGENEL ÖZET -> Taranan host: \(hosts) | Toplam açık port: \(open) | Kritik: \(agg[.critical]!) | Yüksek: \(agg[.high]!) | Orta: \(agg[.medium]!) | Düşük: \(agg[.low]!)", .bold)
        }
    }
}

extension Tone {
    var color: Color {
        switch self {
        case .normal: return .primary
        case .bold: return .white
        case .header: return .purple
        case .green: return .green
        case .blue: return .cyan
        case .warn: return .yellow
        case .fail: return .red
        case .dim: return .gray
        case .crit: return .pink
        }
    }
}

struct ContentView: View {
    @StateObject private var m = ScanModel()
    @State private var cfg = ScanConfig()
    @State private var showOpts = false
    var body: some View {
        VStack(spacing: 8) {
            Text("dark_port v5.0.3").font(.headline).foregroundColor(.purple)
            TextEditor(text: $cfg.target).font(.system(.footnote, design: .monospaced)).frame(height: 64)
                .scrollContentBackground(.hidden).background(Color.gray.opacity(0.2)).cornerRadius(8)
                .overlay(alignment: .topLeading) { if cfg.target.isEmpty { Text("Hedef: IP, domain, 10.0.0.0/24, 10.0.0.1-20, virgül/satır ile çoklu (# yorum)").font(.caption).foregroundColor(.gray).padding(8).allowsHitTesting(false) } }
            HStack {
                TextField("Portlar: 80,443 / 1-1000", text: $cfg.ports).textFieldStyle(.roundedBorder).autocapitalization(.none)
                Menu("Preset") { ForEach(["crit", "top", "web", "db", "remote", "infra", "all"], id: \.self) { p in Button(p) { cfg.ports = p } } }
            }
            DisclosureGroup("Seçenekler", isExpanded: $showOpts) {
                Toggle("UDP tarama", isOn: $cfg.udp); Toggle("IPv6 (-6)", isOn: $cfg.ipv6); Toggle("Rastgele port sırası (-r)", isOn: $cfg.randomize)
                Toggle("Host keşfini atla (-Pn)", isOn: $cfg.noPing); Toggle("TLS numaralandırma kapalı", isOn: $cfg.noTLSEnum); Toggle("OS/TTL ölçümü kapalı", isOn: $cfg.noOS)
                Picker("Zamanlama (-T)", selection: $cfg.timing) { Text("Manuel").tag(0); ForEach(1...5, id: \.self) { Text("T\($0)").tag($0) } }
                HStack { Text("Eşzamanlılık"); TextField("", value: $cfg.concurrency, format: .number).keyboardType(.numberPad).textFieldStyle(.roundedBorder) }
                HStack { Text("Timeout sn"); TextField("", value: $cfg.timeout, format: .number).keyboardType(.decimalPad).textFieldStyle(.roundedBorder) }
                HStack { Text("Delay sn"); TextField("", value: $cfg.delay, format: .number).keyboardType(.decimalPad).textFieldStyle(.roundedBorder) }
            }.font(.footnote)
            ProxXAyarKutusu(portEkrani: true)
            HStack {
                Button(m.running ? "Durdur" : "Taramayı Başlat") { m.running ? m.cancel() : m.start(cfg) }
                    .buttonStyle(.borderedProminent).tint(m.running ? .red : .green)
                if !m.lines.isEmpty { ShareLink(item: m.report) { Label("Rapor", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered) }
            }
            if m.running || m.stats.scanned > 0 {
                ProgressView(value: Double(m.stats.scanned), total: Double(max(m.stats.total, 1)))
                Text("\(m.stats.scanned)/\(m.stats.total) | açık: \(m.stats.open) | kapalı: \(m.stats.closed) | filtreli: \(m.stats.filtered) | belirsiz: \(m.stats.uncertain)").font(.caption2).foregroundColor(.gray)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(m.lines) { l in
                            Text(l.text).font(.system(size: 10, design: .monospaced)).foregroundColor(l.tone.color).fixedSize(horizontal: false, vertical: true).id(l.id)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: m.lines.count) { _ in if let last = m.lines.last { proxy.scrollTo(last.id, anchor: .bottom) } }
            }.background(Color.black.opacity(0.4)).cornerRadius(8)
        }.padding(10)
    }
}

@main
struct DarkPortApp: App {
    var body: some Scene { WindowGroup { ContentView().preferredColorScheme(.dark) } }
}
