// Sources/DarkVuln.swift
// Adim 2: CVE / CPE / EOL eslestirme (NVD API 2.0 anahtarsiz + endoflife.date v1).
// Orijinal DARK_IP koduna dokunmaz; merge.py ile runIPAnalysis'e baglanir.
import Foundation

struct DSProd {
    let name: String
    let cands: [(String, String)]
    let pattern: String
    let exclude: String?
}

struct DSFound {
    var part = "a"
    var name: String
    var cands: [(String, String)]
    var version: String
    var sources: [String] = []
}

struct DSCVE {
    var id: String
    var score: Double?
    var sev: String
    var cv: String
    var verified: Bool
}

enum DSTok { case n(Int), a(String) }

enum DSVuln {
    static let maxNVD = 8
    static var lastNVD: Date? = nil

    // NVD CPE sozlugunde dogrulanan vendor:product adlari
    static let table: [DSProd] = [
        DSProd(name: "Apache httpd", cands: [("apache", "http_server")], pattern: #"\bApache/(\d+\.\d+(?:\.\d+)?)"#, exclude: nil),
        DSProd(name: "nginx", cands: [("f5", "nginx"), ("nginx", "nginx")], pattern: #"\bnginx/(\d+\.\d+(?:\.\d+)?)"#, exclude: nil),
        DSProd(name: "OpenSSH", cands: [("openbsd", "openssh")], pattern: #"OpenSSH[_/ ](\d+\.\d+)"#, exclude: nil),
        DSProd(name: "PHP", cands: [("php", "php")], pattern: #"\bPHP/(\d+\.\d+\.\d+)"#, exclude: nil),
        DSProd(name: "MySQL", cands: [("oracle", "mysql")], pattern: #"MySQL \((\d+\.\d+\.\d+)"#, exclude: "MariaDB"),
        DSProd(name: "MariaDB", cands: [("mariadb", "mariadb")], pattern: #"(\d+\.\d+\.\d+)-MariaDB"#, exclude: nil),
        DSProd(name: "OpenSSL", cands: [("openssl", "openssl")], pattern: #"OpenSSL/(\d+\.\d+\.\d+[a-z]?)"#, exclude: nil),
        DSProd(name: "ProFTPD", cands: [("proftpd", "proftpd")], pattern: #"ProFTPD (\d+\.\d+\.\d+[a-z]?)"#, exclude: nil)
    ]

    // endoflife.date'te dogrulanan urun adlari (openssh vb. yok)
    static let eolMap: [String: String] = [
        "apache:http_server": "apache-http-server", "f5:nginx": "nginx", "nginx:nginx": "nginx",
        "php:php": "php", "oracle:mysql": "mysql", "mariadb:mariadb": "mariadb",
        "openssl:openssl": "openssl", "proftpd:proftpd": "proftpd"
    ]

    // MARK: - Surum karsilastirma
    static func tokens(_ s: String) -> [DSTok] {
        var out = [DSTok]()
        var cur = ""
        var isNum = false
        func flush() {
            if cur.isEmpty { return }
            if isNum { out.append(.n(Int(cur) ?? 0)) } else { out.append(.a(cur.lowercased())) }
            cur = ""
        }
        for ch in s {
            if ch.isNumber {
                if !isNum { flush(); isNum = true }
                cur.append(ch)
            } else if ch.isLetter {
                if isNum { flush(); isNum = false }
                cur.append(ch)
            } else {
                flush(); isNum = false
            }
        }
        flush()
        return out
    }

    static func compare(_ x: String, _ y: String) -> Int {
        let a = tokens(x), b = tokens(y)
        for i in 0..<max(a.count, b.count) {
            if i >= a.count {
                if case .n(let q) = b[i] { if q != 0 { return -1 } } else { return -1 }
                continue
            }
            if i >= b.count {
                if case .n(let p) = a[i] { if p != 0 { return 1 } } else { return 1 }
                continue
            }
            switch (a[i], b[i]) {
            case let (.n(p), .n(q)):
                if p != q { return p < q ? -1 : 1 }
            case let (.a(p), .a(q)):
                if p != q { return p < q ? -1 : 1 }
            case (.n, .a):
                return 1
            case (.a, .n):
                return -1
            }
        }
        return 0
    }

    // MARK: - CVE'nin tespit edilen surumu gercekten kapsayip kapsamadigi
    static func matches(_ cve: [String: Any], _ cands: [(String, String)], _ ver: String) -> Bool {
        func walk(_ node: [String: Any]) -> Bool {
            for m in ja(node["cpeMatch"]) {
                let mm = jd(m)
                if !jb(mm["vulnerable"]) { continue }
                let parts = js(mm["criteria"], "").components(separatedBy: ":")
                if parts.count < 6 || parts[0] != "cpe" || parts[1] != "2.3" { continue }
                let vendor = parts[3].lowercased(), prod = parts[4].lowercased()
                var hit = false
                for c in cands where c.0 == vendor && c.1 == prod { hit = true }
                if !hit { continue }
                let cv = parts[5]
                if cv == "-" { continue }
                if cv == "*" {
                    var ok = true
                    if let s = mm["versionStartIncluding"] as? String, compare(ver, s) < 0 { ok = false }
                    if let s = mm["versionStartExcluding"] as? String, compare(ver, s) <= 0 { ok = false }
                    if let e = mm["versionEndIncluding"] as? String, compare(ver, e) > 0 { ok = false }
                    if let e = mm["versionEndExcluding"] as? String, compare(ver, e) >= 0 { ok = false }
                    if ok { return true }
                } else if compare(ver, cv) == 0 {
                    return true
                }
            }
            for ch in ja(node["children"]) { if walk(jd(ch)) { return true } }
            return false
        }
        for conf in ja(cve["configurations"]) {
            for n in ja(jd(conf)["nodes"]) { if walk(jd(n)) { return true } }
        }
        return false
    }

    static func cvss(_ m: [String: Any]) -> (Double, String, String)? {
        let order: [(String, String)] = [("cvssMetricV31", "v3.1"), ("cvssMetricV30", "v3.0"), ("cvssMetricV40", "v4.0"), ("cvssMetricV2", "v2")]
        for (key, label) in order {
            let arr = ja(m[key]).map { jd($0) }
            if arr.isEmpty { continue }
            let e = arr.first(where: { js($0["type"], "") == "Primary" }) ?? arr[0]
            let cd = jd(e["cvssData"])
            if let s = (cd["baseScore"] as? NSNumber)?.doubleValue {
                let sev = (cd["baseSeverity"] as? String) ?? (e["baseSeverity"] as? String) ?? ""
                return (s, sev, label)
            }
        }
        return nil
    }

    // MARK: - Yazilim tespiti
    static func parseCPE(_ s: String) -> (part: String, v: String, p: String, ver: String)? {
        let parts = s.components(separatedBy: ":")
        if s.hasPrefix("cpe:2.3:") {
            if parts.count < 6 { return nil }
            return (parts[2], parts[3], parts[4], parts[5])
        }
        if s.hasPrefix("cpe:/") {
            if parts.count < 5 { return nil }
            return (parts[1].replacingOccurrences(of: "/", with: ""), parts[2], parts[3], parts[4])
        }
        return nil
    }

    static func same(_ a: [(String, String)], _ b: [(String, String)]) -> Bool {
        for x in a { for y in b where x.0 == y.0 && x.1 == y.1 { return true } }
        return false
    }

    static func add(_ out: inout [DSFound], part: String, name: String, cands: [(String, String)], ver: String, src: String) {
        for i in 0..<out.count where out[i].part == part && out[i].version == ver && same(out[i].cands, cands) {
            if !out[i].sources.contains(src) { out[i].sources.append(src) }
            return
        }
        out.append(DSFound(part: part, name: name, cands: cands, version: ver, sources: [src]))
    }

    static func detect(scan: PortScan, web: [WebData], idb: InternetDB) -> [DSFound] {
        var out = [DSFound]()
        var texts = [(String, String)]()
        for r in scan.results where r.state == "OPEN" {
            texts.append(("Port \(r.port) banner", "\(r.version) \(r.banner ?? "")"))
        }
        for w in web { texts.append(("Port \(w.port) web (Server/teknoloji)", "\(w.server) \(w.tech)")) }
        for (src, txt) in texts {
            for p in table {
                if let ex = p.exclude, rx1(ex, txt) != nil { continue }
                if let m = rx1(p.pattern, txt), m.count > 1, !m[1].isEmpty {
                    add(&out, part: "a", name: p.name, cands: p.cands, ver: m[1], src: src)
                }
            }
        }
        let safe = #"^[A-Za-z0-9._\-]+$"#
        for c in idb.cpes {
            guard let p = parseCPE(c) else { continue }
            var ver = p.ver
            if let m = rx1(#"^(\d+(?:\.\d+)*)p\d+$"#, ver, []) { ver = m[1] }
            if ver == "*" || ver == "-" || ver.isEmpty { continue }
            if rx1(#"^[aoh]$"#, p.part, []) == nil { continue }
            if rx1(safe, p.v, []) == nil || rx1(safe, p.p, []) == nil || rx1(safe, ver, []) == nil { continue }
            add(&out, part: p.part, name: "\(p.v) \(p.p)", cands: [(p.v.lowercased(), p.p.lowercased())], ver: ver, src: "InternetDB CPE")
        }
        return out
    }

    // MARK: - NVD
    static func nvdReq(_ cpe: String) -> Resp {
        let url = "https://services.nvd.nist.gov/rest/json/cves/2.0?cpeName=\(cpe)&isVulnerable&resultsPerPage=2000"
        func go() -> Resp {
            if let l = DSVuln.lastNVD {
                let w = 6.5 - Date().timeIntervalSince(l)
                if w > 0 { Thread.sleep(forTimeInterval: w) }
            }
            let r = req(url, timeout: 40)
            DSVuln.lastNVD = Date()
            return r
        }
        var r = go()
        if r.status == 403 || r.status == 429 {
            emit("[i] NVD limit uyarisi (HTTP \(r.status ?? 0)); 31 sn beklenip bir kez daha denenecek.", .yellow)
            Thread.sleep(forTimeInterval: 31)
            r = go()
        }
        return r
    }

    // MARK: - EOL
    static func eolLine(_ f: DSFound) -> String {
        var slug: String? = nil
        for c in f.cands { if let s = eolMap["\(c.0):\(c.1)"] { slug = s; break } }
        guard let sl = slug else { return "veri yok (bu ürün endoflife.date'te doğrulanmadı)" }
        let r = req("https://endoflife.date/api/v1/products/\(sl)/", timeout: 8)
        if !r.success { return "veri yok (endoflife.date erişilemedi: \(r.type))" }
        let rels = ja(jd(jd(r.json)["result"])["releases"]).map { jd($0) }
        let vc = f.version.split(separator: ".").map { String(String($0).prefix(while: { $0.isNumber })) }
        var best: [String: Any]? = nil
        var bestLen = 0
        for rel in rels {
            let rc = js(rel["name"], "").split(separator: ".").map { String($0) }
            if rc.isEmpty || rc.count > vc.count { continue }
            var ok = true
            for i in 0..<rc.count where rc[i] != vc[i] { ok = false }
            if ok && rc.count > bestLen { best = rel; bestLen = rc.count }
        }
        guard let b = best else { return "veri yok (bu sürüm hattı endoflife.date'te bulunamadı)" }
        let latest = js(jd(b["latest"])["name"], "bilinmiyor")
        let eolDate = (b["eolFrom"] as? String) ?? "tarih belirtilmemiş"
        let line = js(b["name"], "?")
        if jb(b["isEol"]) { return "EOL, destek bitti (\(eolDate)) | hat: \(line) | hattın son sürümü: \(latest)" }
        return "Destekleniyor (EOL: \(eolDate)) | hat: \(line) | hattın son sürümü: \(latest)"
    }

    static func fmt(_ c: DSCVE) -> String {
        let s = c.score.map { "\($0) \(c.sev) (\(c.cv))" } ?? "CVSS yok"
        return "\(c.id) | \(s)"
    }

    // MARK: - Rapor
    static func run(scan: PortScan, web: [WebData], idb: InternetDB) {
        printSection("CVE / CPE / EOL EŞLEŞTİRMESİ")
        printKV("Kaynaklar", "NVD CVE API 2.0 (anahtarsız, 5 istek/30 sn limiti) + endoflife.date")
        printKV("Sürümle doğrulanmış", "NVD kaydındaki sürüm/aralık, tespit edilen sürümü kapsıyor")
        printKV("Doğrulanmamış olası", "NVD döndürdü ama sürüm yerelde doğrulanamadı")
        printKV("Uyarı", "Dağıtım yamaları (backport) hesaba katılmaz; 'doğrulanmış' kesin açık demek değildir")
        let found = detect(scan: scan, web: web, idb: idb)
        var allIDs = Set<String>()
        var used = 0
        if found.isEmpty {
            printKV("Tespit Edilen Yazılım / Sürüm", "veri yok (banner, Server başlığı, web teknolojisi ve InternetDB CPE içinde sürüm görünmüyor)")
        }
        for f in found {
            emit("")
            emit("[*] \(f.name) \(f.version)", .header)
            printKV("Tespit Kaynağı", f.sources, 2)
            printKV("CPE Adayları", f.cands.map { "\(f.part):\($0.0):\($0.1)" }, 2)
            printKV("EOL Durumu", eolLine(f), 2)
            if used + f.cands.count > maxNVD {
                printKV("NVD", "sorgulanmadı (anahtarsız limit nedeniyle en fazla \(maxNVD) sorgu)", 2)
                continue
            }
            var merged = [String: DSCVE]()
            var err: String? = nil
            var total = 0
            var got = 0
            for (v, p) in f.cands {
                used += 1
                emit("[*] NVD sorgulanıyor: \(v):\(p) \(f.version) (\(used)/\(maxNVD))...", .yellow)
                let cpe = "cpe:2.3:\(f.part):\(v):\(p):\(f.version):*:*:*:*:*:*:*"
                let r = nvdReq(cpe)
                guard r.success, let top = r.json as? [String: Any] else { err = "\(r.type): \(r.error)"; continue }
                total += ji(top["totalResults"]) ?? 0
                for item in ja(top["vulnerabilities"]) {
                    let cve = jd(jd(item)["cve"])
                    let id = js(cve["id"], "")
                    if id.isEmpty || js(cve["vulnStatus"], "") == "Rejected" { continue }
                    got += 1
                    let ok = matches(cve, f.cands, f.version)
                    if var ex = merged[id] {
                        if ok { ex.verified = true }
                        merged[id] = ex
                    } else {
                        let sc = cvss(jd(cve["metrics"]))
                        merged[id] = DSCVE(id: id, score: sc?.0, sev: sc?.1 ?? "", cv: sc?.2 ?? "", verified: ok)
                    }
                }
            }
            if let e = err { printKV("NVD Uyarısı", "en az bir sorgu başarısız: \(e)", 2) }
            if merged.isEmpty {
                printKV("NVD Sonucu", err == nil ? "NVD'de bu sürüm için eşleşen kayıt yok" : "veri yok", 2)
                continue
            }
            if total > got { printKV("NVD Notu", "NVD toplam \(total) kayıt bildirdi, \(got) işlendi (sayfa sınırı veya reddedilmiş kayıtlar)", 2) }
            allIDs.formUnion(merged.keys)
            let vv = merged.values.filter { $0.verified }.sorted { ($0.score ?? -1) > ($1.score ?? -1) }
            let uu = merged.values.filter { !$0.verified }.sorted { ($0.score ?? -1) > ($1.score ?? -1) }
            printKV("Sürümle Doğrulanmış CVE", "\(vv.count) adet", 2)
            for c in vv.prefix(10) { emit("  " + fmt(c) + " | sürümle doğrulanmış", .red) }
            if vv.count > 10 { emit("  ... ve \(vv.count - 10) adet daha (en yüksek puanlı 10 gösterildi)") }
            printKV("Doğrulanmamış Olası CVE", "\(uu.count) adet", 2)
            for c in uu.prefix(5) { emit("  " + fmt(c) + " | doğrulanmamış olası", .yellow) }
            if uu.count > 5 { emit("  ... ve \(uu.count - 5) adet daha") }
        }
        emit("")
        if idb.status != "SUCCESS" {
            printKV("InternetDB Olası CVE (doğrulanmamış)", "veri yok (InternetDB: \(idb.status))")
        } else if idb.vulns.isEmpty {
            printKV("InternetDB Olası CVE (doğrulanmamış)", "veri yok")
        } else {
            let extra = idb.vulns.filter { !allIDs.contains($0) }
            if extra.isEmpty { printKV("InternetDB Olası CVE (doğrulanmamış)", "tamamı yukarıdaki NVD sonuçlarında var") }
            else { printListLimited("InternetDB Olası CVE (sürüm doğrulaması YOK)", extra, limit: 20) }
        }
        printKV("Not", "Sürümü görünmeyen yazılımlar sorgulanamaz (veri yok)")
    }
}
