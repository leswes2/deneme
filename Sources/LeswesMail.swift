import SwiftUI

// E-posta alan adı analiz motoru (önek: lwsd)

struct LWSDNSFinding: Identifiable {
    let id = UUID()
    let kind: String   // ok, info, warn, bad
    let text: String
    init(_ kind: String, _ text: String) {
        self.kind = kind
        self.text = text
    }
    var icon: String {
        switch kind {
        case "ok": return "✓"
        case "warn": return "⚠︎"
        case "bad": return "✗"
        default: return "ℹ︎"
        }
    }
}

struct LWSDomainReport {
    var domain = ""
    var regDomain = ""
    var failed = false
    var exists = true
    var canReceive = true
    var freeProvider = false
    var disposable = false
    var provider = ""
    var mx: [String] = []
    var spf = ""
    var dmarc = ""
    var dkim: [String] = []
    var ns: [String] = []
    var soa = ""
    var dnssec = ""
    var asn: [String] = []
    var registrar = ""
    var created = ""
    var expires = ""
    var ageDays = -1
    var score = -1
    var scoreNotes: [String] = []
    var findings: [LWSDNSFinding] = []
}

// MARK: - Sözdizimi ve normalizasyon

enum LWSMailSyntax {
    static func check(_ email: String) -> (fatal: [String], notes: [String]) {
        var fatal: [String] = []
        var notes: [String] = []
        let parts = email.split(separator: "@", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 else { return (["Adreste tam olarak bir @ olmalı."], []) }
        let local = parts[0]
        let domain = parts[1]

        if email.count > 254 { fatal.append("Adres 254 karakterden uzun (RFC sınırı).") }
        if local.isEmpty { fatal.append("@ işaretinden önceki kısım boş.") }
        if local.count > 64 { fatal.append("Yerel kısım 64 karakterden uzun (RFC sınırı).") }
        if local.hasPrefix(".") || local.hasSuffix(".") { fatal.append("Yerel kısım nokta ile başlayamaz veya bitemez.") }
        if local.contains("..") { notes.append("Art arda nokta RFC'ye aykırı, çoğu sunucu reddeder.") }
        let okLocal = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789!#$%&'*+/=?^_`{|}~.-")
        if local.unicodeScalars.contains(where: { !okLocal.contains($0) }) {
            fatal.append("Yerel kısımda desteklenmeyen karakter (UTF-8/uluslararası adresler bu araçta desteklenmez).")
        }

        let labels = domain.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        if labels.count < 2 { fatal.append("Alan adı en az iki bölümden oluşmalı.") }
        for l in labels {
            if l.isEmpty { fatal.append("Alan adında boş bölüm (art arda nokta)."); break }
            if l.count > 63 { fatal.append("Alan adı bölümü 63 karakterden uzun."); break }
            if l.hasPrefix("-") || l.hasSuffix("-") { fatal.append("Alan adı bölümü tire ile başlayamaz veya bitemez."); break }
            let bad = l.unicodeScalars.contains(where: {
                !(($0.value >= 97 && $0.value <= 122) || ($0.value >= 48 && $0.value <= 57) || $0 == "-")
            })
            if bad { fatal.append("Alan adında geçersiz karakter."); break }
        }
        if let tld = labels.last, !tld.isEmpty {
            if tld.allSatisfy({ $0.isNumber }) { fatal.append("Üst düzey alan adı sadece rakamdan oluşamaz.") }
            if tld.count < 2 { fatal.append("Üst düzey alan adı en az 2 karakter olmalı.") }
        }
        if domain.contains("xn--") { notes.append("Punycode (IDN) alan adı: görünen ad farklı olabilir, taklit alan adı riskine dikkat.") }
        return (fatal, notes)
    }

    static func normalization(email: String, provider: String) -> [String] {
        var out: [String] = ["Küçük harfe normalize edildi: " + email]
        let parts = email.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2 else { return out }
        let local = parts[0]
        let domain = parts[1]
        if domain == "gmail.com" || domain == "googlemail.com" {
            out.append("Gmail kanonik biçim (nokta, +etiket, googlemail yok sayılır): " + LeswesGmail.canon(email))
        }
        if let plus = local.firstIndex(of: "+") {
            let base = String(local[..<plus]) + "@" + domain
            let supported = ["Google", "Microsoft", "Apple", "Proton", "Fastmail"].contains(where: { provider.contains($0) })
            if supported {
                out.append("+etiket bu sağlayıcıda destekleniyor, etiketsiz biçim: " + base)
            } else {
                out.append("+etiket bu sağlayıcıda desteklenmeyebilir: etiketsiz adres (" + base + ") farklı bir kutu olabilir.")
            }
        }
        return out
    }
}

// MARK: - Alan adı motoru

final class LWSDomain: @unchecked Sendable {

    struct Ans {
        var status = -1
        var ad = false
        var data: [String] = []
        var types: [Int] = []
    }

    static let freeProviderName: [String: String] = [
        "gmail.com": "Google", "googlemail.com": "Google",
        "outlook.com": "Microsoft", "hotmail.com": "Microsoft", "live.com": "Microsoft",
        "msn.com": "Microsoft", "hotmail.com.tr": "Microsoft", "outlook.com.tr": "Microsoft",
        "yahoo.com": "Yahoo", "yahoo.com.tr": "Yahoo", "aol.com": "Yahoo/AOL",
        "icloud.com": "Apple", "me.com": "Apple", "mac.com": "Apple",
        "proton.me": "Proton", "protonmail.com": "Proton", "pm.me": "Proton",
        "yandex.com": "Yandex", "yandex.ru": "Yandex", "mail.ru": "Mail.ru",
        "gmx.com": "GMX", "gmx.net": "GMX", "zoho.com": "Zoho"]

    static let disposableDomains: Set<String> = [
        "mailinator.com", "10minutemail.com", "guerrillamail.com", "guerrillamail.net", "yopmail.com",
        "tempmail.com", "temp-mail.org", "trashmail.com", "sharklasers.com", "getnada.com",
        "dispostable.com", "maildrop.cc", "throwawaymail.com", "mailnesia.com", "fakeinbox.com",
        "mohmal.com", "emailondeck.com", "burnermail.io", "tmpmail.org", "1secmail.com",
        "tempail.com", "mintemail.com", "spamgourmet.com", "mytemp.email", "tempr.email"]

    static let disposableHints: [String] = [
        "mailinator", "guerrillamail", "yopmail", "tempmail", "temp-mail", "10minutemail",
        "trashmail", "mailnesia", "sharklasers", "maildrop", "getnada", "fakeinbox", "1secmail"]

    static let providers: [(String, [String])] = [
        ("Google (Gmail / Workspace)", ["google.com", "googlemail.com", "aspmx"]),
        ("Microsoft (Outlook / 365)", ["protection.outlook.com", "outlook.com", "hotmail.com"]),
        ("Yahoo", ["yahoodns.net", "yahoo.com"]),
        ("Apple iCloud", ["icloud.com", "me.com"]),
        ("Proton", ["protonmail.ch", "proton.me"]),
        ("Zoho", ["zoho.com", "zoho.eu", "zoho.in"]),
        ("Yandex", ["yandex.net", "yandex.ru", "yandex.com"]),
        ("Fastmail", ["messagingengine.com"]),
        ("Cloudflare Email Routing", ["mx.cloudflare.net"]),
        ("ImprovMX", ["improvmx.com"]),
        ("Mail.ru", ["mail.ru"]),
        ("GMX / IONOS", ["gmx.net", "ionos", "kundenserver.de", "1and1"]),
        ("Tuta", ["tutanota", "tuta.com"])]

    static let gateways: [(String, [String])] = [
        ("Mimecast", ["mimecast"]),
        ("Proofpoint", ["pphosted.com", "ppe-hosted.com"]),
        ("Barracuda", ["barracudanetworks.com"]),
        ("Cisco IronPort", ["iphmx.com"]),
        ("Trend Micro", ["trendmicro"]),
        ("Sophos", ["sophos"])]

    static let dkimSelectors: [String] = [
        "default", "google", "selector1", "selector2", "k1", "k2", "k3", "s1", "s2", "mail",
        "dkim", "smtp", "mandrill", "mxvault", "zoho", "protonmail", "protonmail2", "protonmail3",
        "fm1", "fm2", "fm3", "everlytickey1", "cm", "mte1"]

    static func match(_ host: String, _ pat: String) -> Bool {
        if pat.contains(".") { return host == pat || host.hasSuffix("." + pat) }
        return host.contains(pat)
    }

    static func detect(_ hosts: [String], _ table: [(String, [String])]) -> [String] {
        var out: [String] = []
        for (name, pats) in table {
            for h in hosts {
                if pats.contains(where: { match(h, $0) }) {
                    if !out.contains(name) { out.append(name) }
                }
            }
        }
        return out
    }

    /// Kayıtlı alan adı tahmini (co.uk, com.tr gibi yaygın ikinci seviyeleri tanır, kusursuz değildir)
    static func registrable(_ d: String) -> String {
        let p = d.split(separator: ".").map(String.init)
        if p.count <= 2 { return d }
        let tld = p[p.count - 1]
        let sld = p[p.count - 2]
        let second: Set<String> = ["co", "com", "org", "net", "gov", "edu", "ac", "gen", "web", "biz", "info", "k12", "av", "bel", "name"]
        if tld.count == 2 && second.contains(sld) {
            return p.suffix(3).joined(separator: ".")
        }
        return p.suffix(2).joined(separator: ".")
    }

    static func parseDate(_ s: String) -> Date? {
        let a = ISO8601DateFormatter()
        if let d = a.date(from: s) { return d }
        let b = ISO8601DateFormatter()
        b.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return b.date(from: s)
    }

    // MARK: DNS yardımcıları (Google DNS-over-HTTPS)

    func cleanTXT(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "\" \"", with: "")
        if t.hasPrefix("\"") { t.removeFirst() }
        if t.hasSuffix("\"") { t.removeLast() }
        return t
    }

    func dns(_ name: String, _ type: String) async -> Ans? {
        let q = name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name
        guard let url = URL(string: "https://dns.google/resolve?name=\(q)&type=\(type)") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        for _ in 0..<2 {
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard (resp as? HTTPURLResponse)?.statusCode == 200,
                      let o = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any] else { continue }
                var a = Ans()
                a.status = o["Status"] as? Int ?? -1
                a.ad = o["AD"] as? Bool ?? false
                for x in (o["Answer"] as? [[String: Any]]) ?? [] {
                    if let d = x["data"] as? String {
                        a.data.append(d)
                        a.types.append(x["type"] as? Int ?? 0)
                    }
                }
                return a
            } catch {
                continue
            }
        }
        return nil
    }

    func txt(_ name: String) async -> [String]? {
        guard let a = await dns(name, "TXT") else { return nil }
        var out: [String] = []
        for (i, s) in a.data.enumerated() where a.types[i] == 16 {
            out.append(cleanTXT(s))
        }
        return out
    }

    func resolveHost(_ host: String) async -> (ips: [String], cname: Bool, ok: Bool) {
        guard let a = await dns(host, "A") else { return ([], false, false) }
        var ips: [String] = []
        var cname = false
        for (i, s) in a.data.enumerated() {
            if a.types[i] == 1 { ips.append(s) } else if a.types[i] == 5 { cname = true }
        }
        var ok = !ips.isEmpty
        if !ok, let b = await dns(host, "AAAA"), b.types.contains(28) { ok = true }
        return (ips, cname, ok)
    }

    func asn(_ ip: String) async -> String? {
        let oct = ip.split(separator: ".").map(String.init)
        guard oct.count == 4 else { return nil }
        let rev = oct.reversed().joined(separator: ".")
        guard let a = await dns(rev + ".origin.asn.cymru.com", "TXT"), let first = a.data.first else { return nil }
        let f1 = cleanTXT(first).split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        guard f1.count >= 3 else { return nil }
        let num = f1[0].split(separator: " ").first.map(String.init) ?? f1[0]
        var name = ""
        if let b = await dns("AS" + num + ".asn.cymru.com", "TXT"), let s = b.data.first {
            let p = cleanTXT(s).split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            if p.count >= 5 { name = p[4] }
        }
        return "AS" + num + " " + name + " · " + f1[2] + " · " + f1[1]
    }

    func rdap(_ d: String) async -> [String: Any]? {
        guard let url = URL(string: "https://rdap.org/domain/" + d) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("application/rdap+json", forHTTPHeaderField: "Accept")
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any]
        } catch {
            return nil
        }
    }

    // MARK: Ana analiz

    func analyze(_ d: String) async -> LWSDomainReport {
        var r = LWSDomainReport()
        r.domain = d
        r.regDomain = LWSDomain.registrable(d)
        func f(_ k: String, _ t: String) { r.findings.append(LWSDNSFinding(k, t)) }

        if let p = LWSDomain.freeProviderName[d] {
            r.freeProvider = true
            r.provider = p
            f("info", "Genel/ücretsiz e-posta sağlayıcısı (" + p + "): alan adı analizi kişi hakkında bilgi vermez, atlandı.")
            return r
        }

        if LWSDomain.disposableDomains.contains(d) || LWSDomain.disposableDomains.contains(r.regDomain) {
            r.disposable = true
            f("bad", "Bilinen tek kullanımlık e-posta alan adı.")
        }

        // MX
        guard let mxA = await dns(d, "MX") else {
            r.failed = true
            f("warn", "DNS sorgusu başarısız oldu (ağ veya Google DNS erişimi). Sonuç eksik.")
            return r
        }
        if mxA.status == 3 {
            r.exists = false
            r.canReceive = false
            f("bad", "Alan adı mevcut değil (NXDOMAIN).")
            return r
        }
        if mxA.status != 0 { f("warn", "DNS cevap kodu \(mxA.status): sonuçlar eksik olabilir.") }

        var mxList: [(Int, String)] = []
        for s in mxA.data {
            let p = s.split(separator: " ").map(String.init)
            if p.count >= 2, let pr = Int(p[0]) {
                var h = p[1].lowercased()
                if h.hasSuffix(".") { h.removeLast() }
                mxList.append((pr, h))
            }
        }
        mxList.sort { $0.0 < $1.0 }
        let nullMX = mxList.count == 1 && mxList[0].1.isEmpty
        mxList = mxList.filter { !$0.1.isEmpty }
        let hosts = mxList.map { $0.1 }
        r.mx = mxList.map { "\($0.0) \($0.1)" }

        if nullMX {
            r.canReceive = false
            f("bad", "Null MX (RFC 7505): alan adı bilerek e-posta kabul etmiyor.")
        } else if hosts.isEmpty {
            if let a = await dns(d, "A"), a.types.contains(1) {
                f("warn", "MX kaydı yok, e-posta A kaydına düşer. Bu eski ve nadir bir yapılandırmadır.")
            } else {
                r.canReceive = false
                f("bad", "Ne MX ne A kaydı var: alan adı e-posta alamaz.")
            }
        } else {
            f("ok", "\(hosts.count) MX kaydı bulundu.")
            if hosts.count == 1 { f("info", "Tek MX var, yedek sunucu yok.") }
        }

        var ips: [String] = []
        for h in hosts.prefix(3) {
            let rh = await resolveHost(h)
            if rh.cname { f("bad", "MX (" + h + ") bir CNAME'e işaret ediyor, RFC'ye aykırı.") }
            if !rh.ok { f("bad", "MX sunucusu çözümlenmiyor: " + h) }
            if let first = rh.ips.first, !ips.contains(first) { ips.append(first) }
        }

        // Sağlayıcı
        let mxProv = LWSDomain.detect(hosts, LWSDomain.providers)
        let gw = LWSDomain.detect(hosts, LWSDomain.gateways)
        if !mxProv.isEmpty {
            r.provider = mxProv.joined(separator: ", ")
            if mxProv.count > 1 { f("warn", "MX kayıtları birden fazla sağlayıcıyı gösteriyor: " + r.provider) }
        } else if !gw.isEmpty {
            r.provider = "Güvenlik ağ geçidi: " + gw.joined(separator: ", ") + " (asıl sağlayıcı belirsiz)"
        } else if !hosts.isEmpty {
            r.provider = "Bilinmiyor / kendi sunucusu"
        }
        if !gw.isEmpty && !mxProv.isEmpty { f("info", "Güvenlik ağ geçidi de var: " + gw.joined(separator: ", ")) }
        for h in hosts {
            for hint in LWSDomain.disposableHints where h.contains(hint) {
                r.disposable = true
                f("bad", "MX sunucusu tek kullanımlık e-posta servisine ait görünüyor: " + h)
                break
            }
        }

        // SPF
        func spfFilter(_ a: [String]?) -> [String] {
            return (a ?? []).filter { $0.lowercased().hasPrefix("v=spf1") }
        }
        var spfRecs = spfFilter(await txt(d))
        if spfRecs.isEmpty && d != r.regDomain {
            spfRecs = spfFilter(await txt(r.regDomain))
            if !spfRecs.isEmpty { f("info", "SPF üst alan adından (" + r.regDomain + ") okundu.") }
        }
        var spfIncludes: [String] = []
        var allQ = ""
        if spfRecs.isEmpty {
            f("warn", "SPF kaydı yok: alan adı adına hangi sunucuların gönderebileceği tanımlı değil.")
        } else {
            if spfRecs.count > 1 { f("bad", "Birden fazla SPF kaydı var (PermError): alıcılar hepsini yok sayabilir.") }
            let rec = spfRecs[0]
            r.spf = rec
            var lookups = 0
            for tok in rec.lowercased().split(separator: " ").map(String.init) {
                var t = tok
                var q = "+"
                if let c = t.first, "+-~?".contains(c) { q = String(c); t.removeFirst() }
                if t == "all" { allQ = q + "all"; continue }
                if t.hasPrefix("include:") { spfIncludes.append(String(t.dropFirst(8))); lookups += 1 }
                else if t.hasPrefix("redirect=") { spfIncludes.append(String(t.dropFirst(9))); lookups += 1 }
                else if t == "a" || t.hasPrefix("a:") || t.hasPrefix("a/") || t == "mx" || t.hasPrefix("mx:") || t.hasPrefix("mx/") || t.hasPrefix("exists:") { lookups += 1 }
                else if t == "ptr" || t.hasPrefix("ptr:") {
                    lookups += 1
                    f("warn", "SPF'de ptr kullanılıyor: önerilmeyen ve yavaş bir mekanizma.")
                }
            }
            switch allQ {
            case "-all": f("ok", "SPF sert politika (-all).")
            case "~all": f("info", "SPF yumuşak başarısızlık (~all): yaygın ama -all kadar sıkı değil.")
            case "?all": f("warn", "SPF nötr (?all): fiilen koruma sağlamıyor.")
            case "+all": f("bad", "SPF +all: herkes bu alan adı adına gönderebilir.")
            default:
                if !spfIncludes.isEmpty && rec.lowercased().contains("redirect=") {
                    f("info", "SPF redirect ile başka bir kayda yönleniyor.")
                } else {
                    f("warn", "SPF'de sonlandırıcı all mekanizması yok.")
                }
            }
            if lookups > 10 {
                f("bad", "SPF üst düzey DNS arama sayısı \(lookups) (sınır 10): PermError riski. İç içe include'lar sayılmadı.")
            }
        }
        let spfProv = LWSDomain.detect(spfIncludes, LWSDomain.providers)
        if !mxProv.isEmpty && !spfProv.isEmpty {
            if Set(mxProv).isDisjoint(with: Set(spfProv)) {
                f("warn", "Tutarsızlık: MX (" + mxProv.joined(separator: ", ") + ") ile SPF (" + spfProv.joined(separator: ", ") + ") farklı sağlayıcıyı gösteriyor. Geçiş dönemi, karma yapı veya hata olabilir.")
            } else {
                f("ok", "MX ve SPF aynı sağlayıcıyı gösteriyor.")
            }
        } else if !mxProv.isEmpty && !spfRecs.isEmpty && spfProv.isEmpty {
            f("info", "SPF, MX sağlayıcısını (" + mxProv.joined(separator: ", ") + ") içermiyor: gönderim başka sistemlerden yapılıyor olabilir veya SPF eksik.")
        }

        // DMARC
        func dmFilter(_ a: [String]?) -> [String] {
            return (a ?? []).filter { $0.lowercased().hasPrefix("v=dmarc1") }
        }
        var dm = dmFilter(await txt("_dmarc." + d))
        if dm.isEmpty && d != r.regDomain {
            dm = dmFilter(await txt("_dmarc." + r.regDomain))
            if !dm.isEmpty { f("info", "DMARC üst alan adından (" + r.regDomain + ") okundu.") }
        }
        var dmPolicy = ""
        if dm.isEmpty {
            f("warn", "DMARC kaydı yok: sahte gönderime karşı alıcılara politika verilmemiş.")
        } else {
            if dm.count > 1 { f("bad", "Birden fazla DMARC kaydı var: geçersiz sayılır.") }
            r.dmarc = dm[0]
            var tags: [String: String] = [:]
            for part in dm[0].split(separator: ";") {
                let kv = part.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                if kv.count == 2 { tags[kv[0].lowercased()] = kv[1] }
            }
            dmPolicy = (tags["p"] ?? "").lowercased()
            switch dmPolicy {
            case "reject": f("ok", "DMARC politikası reject: sahte e-postalar reddedilir.")
            case "quarantine": f("ok", "DMARC politikası quarantine: şüpheli e-postalar karantinaya alınır.")
            case "none": f("warn", "DMARC politikası none: sadece izliyor, sahte e-postayı engellemiyor.")
            default: f("bad", "DMARC p etiketi eksik veya geçersiz.")
            }
            if let sp = tags["sp"]?.lowercased(), sp == "none", dmPolicy != "none" {
                f("warn", "DMARC alt alan adı politikası none: alt alan adları korumasız.")
            }
            if tags["rua"] == nil { f("info", "DMARC raporlama adresi (rua) yok.") }
            if let pct = tags["pct"], let n = Int(pct), n < 100 { f("warn", "DMARC politikası e-postaların sadece %\(n) kadarına uygulanıyor.") }
        }

        // DKIM (yaygın selector'lar)
        var dkimFound: [(String, String)] = []
        await withTaskGroup(of: (String, String)?.self) { g in
            for s in LWSDomain.dkimSelectors {
                g.addTask {
                    guard let recs = await self.txt(s + "._domainkey." + d) else { return nil }
                    if let rec = recs.first(where: { $0.contains("p=") || $0.lowercased().contains("v=dkim1") }) {
                        return (s, rec)
                    }
                    return nil
                }
            }
            for await x in g {
                if let x = x { dkimFound.append(x) }
            }
        }
        dkimFound.sort { $0.0 < $1.0 }
        if dkimFound.isEmpty {
            f("info", "Yaygın DKIM selector'larında kayıt bulunamadı. Bu DKIM yok demek değil: selector adı serbesttir.")
        } else {
            for (sel, rec) in dkimFound {
                r.dkim.append(sel)
                var note = "DKIM bulundu (selector: " + sel + ")"
                if let pr = rec.range(of: "p=") {
                    let key = rec[pr.upperBound...].prefix(while: { $0 != ";" && $0 != " " })
                    if key.isEmpty {
                        f("warn", note + ": anahtar boş, iptal edilmiş.")
                        continue
                    } else if key.count < 250 {
                        note += ", anahtar muhtemelen 1024 bit veya kısa (zayıf)"
                        f("warn", note + ".")
                        continue
                    }
                }
                f("ok", note + ".")
            }
        }

        // DNSSEC
        let ds = await dns(r.regDomain, "DS")
        let signed = !(ds?.data.isEmpty ?? true)
        if signed {
            if mxA.status == 2 {
                r.dnssec = "DS var ama çözümleme başarısız"
                f("bad", "DNSSEC DS kaydı var ama yanıt SERVFAIL: zincir bozuk olabilir.")
            } else if mxA.ad {
                r.dnssec = "Etkin ve doğrulandı"
                f("ok", "DNSSEC etkin ve yanıtlar doğrulandı.")
            } else {
                r.dnssec = "DS var, yanıt doğrulanmış görünmüyor"
                f("warn", "DNSSEC DS kaydı var ama yanıt doğrulanmış (AD) görünmüyor.")
            }
        } else {
            r.dnssec = "Yok"
            f("info", "DNSSEC yok (çoğu alan adında yaygındır).")
        }

        // NS ve SOA
        var nsHosts: [String] = []
        if let nsA = await dns(r.regDomain, "NS") {
            for (i, s) in nsA.data.enumerated() where nsA.types[i] == 2 {
                var h = s.lowercased()
                if h.hasSuffix(".") { h.removeLast() }
                nsHosts.append(h)
            }
        }
        r.ns = nsHosts.sorted()
        if nsHosts.isEmpty {
            f("warn", "NS kayıtları alınamadı.")
        } else if nsHosts.count < 2 {
            f("warn", "Tek nameserver var: yedeklilik yok.")
        } else {
            f("ok", "\(nsHosts.count) nameserver var.")
            if Set(nsHosts.map { LWSDomain.registrable($0) }).count == 1 {
                f("info", "Tüm nameserver'lar aynı sağlayıcıda: tek hata noktası olabilir.")
            }
        }
        if let soaA = await dns(r.regDomain, "SOA"), let s = soaA.data.first {
            let p = s.split(separator: " ").map(String.init)
            if p.count >= 3 {
                var prim = p[0].lowercased()
                if prim.hasSuffix(".") { prim.removeLast() }
                var admin = p[1]
                if let dot = admin.firstIndex(of: ".") { admin.replaceSubrange(dot...dot, with: "@") }
                if admin.hasSuffix(".") { admin.removeLast() }
                r.soa = "Birincil: " + prim + "\nYönetici: " + admin + "\nSeri: " + p[2]
                if !nsHosts.isEmpty && !nsHosts.contains(prim) {
                    f("info", "SOA birincil sunucusu (" + prim + ") NS listesinde yok: gizli birincil olabilir.")
                }
            }
        }

        // ASN
        for ip in ips.prefix(2) {
            if let a = await asn(ip), !r.asn.contains(a) { r.asn.append(a) }
        }
        if r.asn.count > 1 { f("info", "MX sunucuları farklı ağlarda (yedeklilik için iyi).") }

        // RDAP: alan adı yaşı
        if let o = await rdap(r.regDomain) {
            var created: Date? = nil
            var expDate: Date? = nil
            for ev in (o["events"] as? [[String: Any]]) ?? [] {
                guard let act = ev["eventAction"] as? String, let ds = ev["eventDate"] as? String else { continue }
                if act == "registration" { r.created = String(ds.prefix(10)); created = LWSDomain.parseDate(ds) }
                if act == "expiration" { r.expires = String(ds.prefix(10)); expDate = LWSDomain.parseDate(ds) }
            }
            for en in (o["entities"] as? [[String: Any]]) ?? [] {
                let roles = (en["roles"] as? [String]) ?? []
                if roles.contains("registrar"), let vc = en["vcardArray"] as? [Any], vc.count > 1,
                   let items = vc[1] as? [[Any]] {
                    for it in items where it.count > 3 {
                        if (it[0] as? String) == "fn", let n = it[3] as? String { r.registrar = n }
                    }
                }
            }
            if (o["status"] as? [String] ?? []).contains(where: { $0.lowercased().contains("hold") }) {
                f("bad", "Alan adı kayıt durumunda hold var (askıya alınmış olabilir).")
            }
            if let c = created {
                r.ageDays = max(0, Int(Date().timeIntervalSince(c) / 86400))
                if r.ageDays < 30 { f("bad", "Alan adı çok yeni (\(r.ageDays) gün): sahte veya geçici olabilir.") }
                else if r.ageDays < 180 { f("warn", "Alan adı yeni (\(r.ageDays) gün).") }
                else if r.ageDays >= 365 * 5 { f("ok", "Alan adı uzun süredir kayıtlı (\(r.ageDays / 365) yıl).") }
                else { f("info", "Alan adı yaşı: \(r.ageDays / 30) ay.") }
            }
            if let e = expDate {
                let left = Int(e.timeIntervalSinceNow / 86400)
                if left < 0 { f("bad", "Alan adının süresi dolmuş görünüyor.") }
                else if left < 30 { f("warn", "Alan adı \(left) gün içinde sona erecek.") }
            }
        } else {
            f("info", "RDAP kaydı alınamadı: alan adı yaşı bilinmiyor (bazı uzantılarda, ör. .tr, RDAP yoktur).")
        }
        if r.regDomain != d { f("info", "Yaş ve NS, tahmin edilen kayıtlı alan adından (" + r.regDomain + ") alındı.") }

        // Güven sinyali (kara liste sorgusu DEĞİL)
        var s = 50
        func adj(_ v: Int, _ why: String) {
            s += v
            r.scoreNotes.append((v >= 0 ? "+" : "") + "\(v) " + why)
        }
        if r.ageDays >= 0 {
            if r.ageDays >= 365 * 5 { adj(15, "alan adı 5+ yıllık") }
            else if r.ageDays >= 365 { adj(8, "alan adı 1+ yıllık") }
            else if r.ageDays < 30 { adj(-25, "alan adı 30 günden yeni") }
            else if r.ageDays < 180 { adj(-10, "alan adı 6 aydan yeni") }
        }
        if !r.canReceive { adj(-20, "e-posta alamıyor") } else if !hosts.isEmpty { adj(5, "geçerli MX var") }
        if allQ == "-all" || allQ == "~all" { adj(5, "SPF tanımlı") }
        else if allQ == "+all" { adj(-15, "SPF +all") }
        else if spfRecs.isEmpty { adj(-5, "SPF yok") }
        if dmPolicy == "reject" || dmPolicy == "quarantine" { adj(8, "DMARC koruyucu politika") }
        else if dmPolicy == "none" { adj(2, "DMARC izleme modunda") }
        else if dm.isEmpty { adj(-5, "DMARC yok") }
        if signed && mxA.ad { adj(3, "DNSSEC doğrulandı") }
        if nsHosts.count >= 2 { adj(3, "birden fazla nameserver") } else if nsHosts.count == 1 { adj(-3, "tek nameserver") }
        if r.disposable { adj(-40, "tek kullanımlık e-posta") }
        r.score = min(100, max(0, s))
        return r
    }

    static func summary(_ r: LWSDomainReport) -> String {
        var s = "Alan adı: " + r.domain + "\n"
        if r.score >= 0 { s += "Güven sinyali: \(r.score)/100\n" }
        if !r.provider.isEmpty { s += "Sağlayıcı: " + r.provider + "\n" }
        if !r.mx.isEmpty { s += "MX: " + r.mx.joined(separator: ", ") + "\n" }
        if !r.created.isEmpty { s += "Kayıt: " + r.created + "\n" }
        for f in r.findings { s += f.icon + " " + f.text + "\n" }
        return s
    }
}

// MARK: - Kart

struct LWSDomainCard: View {
    let r: LWSDomainReport

    private var label: String {
        if r.score >= 70 { return "yüksek" }
        if r.score >= 45 { return "orta" }
        return "düşük"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Alan adı analizi: " + r.domain).font(.headline)
            if r.score >= 0 {
                Text("Güven sinyali: \(r.score)/100 (" + label + ")").font(.subheadline).bold()
                Text("Kara liste sorgusu değildir; sadece DNS, yaş ve yapılandırma sinyallerine dayanır.")
                    .font(.caption2).foregroundColor(.secondary)
            }
            row("Sağlayıcı", r.provider)
            row("MX", r.mx.joined(separator: "\n"))
            row("Nameserver", r.ns.joined(separator: "\n"))
            row("SOA", r.soa)
            row("Ağ (ASN)", r.asn.joined(separator: "\n"))
            row("DNSSEC", r.dnssec)
            row("DKIM selector", r.dkim.joined(separator: ", "))
            row("SPF", r.spf)
            row("DMARC", r.dmarc)
            row("Kayıt tarihi", r.created)
            row("Bitiş tarihi", r.expires)
            row("Kayıt firması", r.registrar)
            row("Puan ayrıntısı", r.scoreNotes.joined(separator: "\n"))
            ForEach(r.findings) { f in
                HStack(alignment: .top, spacing: 6) {
                    Text(f.icon)
                    Text(f.text).font(.footnote)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.12))
        .cornerRadius(10)
    }

    @ViewBuilder
    private func row(_ t: String, _ v: String) -> some View {
        if !v.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                Text(t).font(.caption).foregroundColor(.secondary)
                Text(v).font(.footnote).textSelection(.enabled)
            }
        }
    }
}
