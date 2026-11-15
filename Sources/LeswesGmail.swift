import SwiftUI
import CryptoKit
import UIKit

// Gmail/e-posta OSINT v4: sadece herkese açık kaynaklar (önek: lwsg)

struct LWSGEv: Identifiable {
    let id = UUID()
    let level: Int   // 3 güçlü, 2 orta, 1 zayıf
    let text: String
    var label: String { level >= 3 ? "GÜÇLÜ" : (level == 2 ? "ORTA" : "ZAYIF") }
}

struct LWSGGH: Identifiable {
    let id = UUID()
    var login = ""
    var lines: [String] = []
}

struct LWSGAnalysis {
    var variants: [String] = []
    var isGmail = false
    var domain = ""
    var name = ""
    var tag = ""
    var rules: [String] = []
    var definite = ""
    var probable = ""
}

struct LWSGResult {
    var email = ""
    var variants: [String] = []
    var isGmail = false
    var domain = ""
    var guess = ""
    var nameCandidates: [String] = []
    var verdict = ""
    var verdictKind = 0   // 2 var, 1 yok, 0 belirsiz
    var rules: [String] = []
    var syntaxNotes: [String] = []
    var normalization: [String] = []
    var domainReport: LWSDomainReport? = nil
    var evidence: [LWSGEv] = []
    var warnings: [String] = []
    var display = ""
    var about = ""
    var location = ""
    var avatar = ""
    var gravUser = ""
    var gravUsers: [String] = []
    var gravExtra: [String] = []
    var accounts: [String] = []
    var githubStrong: [String] = []
    var githubWeak: [String] = []
    var ghInfo: [LWSGGH] = []
    var commitNames: [String] = []
    var commitEmails: [String] = []
    var gpgEmails: [String] = []
    var commitRepos: [String] = []
    var pgp: [String] = []
    var pgpInfo: [String] = []
    var web: [String] = []
    var incomplete = false
    var rateLimited = false
}

enum LWSGError: LocalizedError {
    case invalid
    var errorDescription: String? { "Geçerli bir e-posta adresi gir." }
}

final class LeswesGmail: @unchecked Sendable {

    static func clean(_ raw: String) throws -> String {
        let e = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let p = "^[a-z0-9._%+-]+@[a-z0-9.-]+\\.[a-z]{2,}$"
        if e.range(of: p, options: .regularExpression) == nil { throw LWSGError.invalid }
        return e
    }

    private static func sha256(_ s: String) -> String {
        let d = SHA256.hash(data: Data(s.utf8))
        return d.map { String(format: "%02x", $0) }.joined()
    }

    private static func md5(_ s: String) -> String {
        let d = Insecure.MD5.hash(data: Data(s.utf8))
        return d.map { String(format: "%02x", $0) }.joined()
    }

    private static func unique(_ a: [String]) -> [String] {
        var seen = Set<String>(); var out: [String] = []
        for s in a where !seen.contains(s) { seen.insert(s); out.append(s) }
        return out
    }

    /// Posta kutusu eşitliği: Gmail'de nokta, +etiket ve googlemail yok sayılır
    static func canon(_ e: String) -> String {
        let l = e.lowercased()
        let p = l.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard p.count == 2 else { return l }
        if p[1] == "gmail.com" || p[1] == "googlemail.com" {
            let base = p[0].split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? p[0]
            return base.replacingOccurrences(of: ".", with: "") + "@gmail.com"
        }
        return l
    }

    static func sameBox(_ a: String, _ b: String) -> Bool {
        return canon(a) == canon(b)
    }

    /// Gmail kuralları: 6-30 karakter, harf/rakam/nokta, başta-sonda nokta yok, art arda nokta yok
    static func analyze(_ email: String) -> LWSGAnalysis {
        var a = LWSGAnalysis()
        let parts = email.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let local = parts.first ?? ""
        a.domain = parts.count > 1 ? parts[1] : ""
        let pieces = local.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let noPlus = pieces.first ?? local
        a.tag = pieces.count > 1 ? pieces[1] : ""
        a.name = noPlus
        a.isGmail = (a.domain == "gmail.com" || a.domain == "googlemail.com")
        var list: [String] = [email]
        if !a.tag.isEmpty { a.rules.append("+etiket bulundu: \"" + a.tag + "\" (sorguda atılır)") }

        if a.isGmail {
            let dotless = noPlus.replacingOccurrences(of: ".", with: "")
            list.append(noPlus + "@" + a.domain)
            list.append(dotless + "@gmail.com")
            list.append(dotless + "@googlemail.com")

            let okChars = noPlus.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ".") }
            if okChars {
                a.rules.append("✓ Karakterler uygun (harf, rakam, nokta)")
            } else {
                a.rules.append("✗ Gmail'de sadece harf, rakam ve nokta olabilir")
                if a.definite.isEmpty { a.definite = "Gmail adresinde alt çizgi, tire, boşluk veya özel karakter olamaz." }
            }
            if noPlus.hasPrefix(".") || noPlus.hasSuffix(".") {
                a.rules.append("✗ Nokta ile başlayamaz veya bitemez")
                if a.definite.isEmpty { a.definite = "Gmail kullanıcı adı nokta ile başlayamaz veya bitemez." }
            } else {
                a.rules.append("✓ Başta ve sonda nokta yok")
            }
            if noPlus.contains("..") {
                a.rules.append("✗ Art arda nokta var (kayıtta kabul edilmez)")
                if a.probable.isEmpty { a.probable = "art arda nokta kayıtta kabul edilmiyor." }
            }
            let n = dotless.count
            if n > 30 {
                a.rules.append("✗ Uzunluk \(n) (en fazla 30)")
                if a.definite.isEmpty { a.definite = "Gmail kullanıcı adı en fazla 30 karakter olabilir." }
            } else if n < 6 {
                a.rules.append("✗ Uzunluk \(n) (en az 6, eski hesaplarda istisna olabilir)")
                if a.probable.isEmpty { a.probable = "6 karakterden kısa, yeni kayıtta mümkün değil (eski hesap istisnası olabilir)." }
            } else {
                a.rules.append("✓ Uzunluk \(n) (6-30 arası)")
            }
        } else if !a.tag.isEmpty {
            list.append(noPlus + "@" + a.domain)
        }
        a.variants = unique(list)
        return a
    }

    static func candidates(_ name: String) -> [String] {
        var out: [String] = []
        func put(_ s: String) {
            let t = s.lowercased()
            if t.count >= 3, (try? LeswesScan.clean(t)) != nil, !out.contains(t) { out.append(t) }
        }
        put(name)
        put(name.replacingOccurrences(of: ".", with: ""))
        put(name.replacingOccurrences(of: ".", with: "_"))
        put(name.replacingOccurrences(of: ".", with: "-"))
        let stripped = String(name.reversed().drop(while: { $0.isNumber }).reversed())
        let st2 = stripped.trimmingCharacters(in: CharacterSet(charactersIn: "._-"))
        if st2 != name {
            put(st2)
            put(st2.replacingOccurrences(of: ".", with: ""))
        }
        return Array(out.prefix(7))
    }

    static func nameWarnings(_ name: String) -> [String] {
        var w: [String] = []
        let letters = name.filter { $0.isLetter }
        let digits = name.filter { $0.isNumber }
        if letters.count + digits.count <= 7 {
            w.append("Kısa kullanıcı adı: başka kişilerde de aynı ad olabilir, taramada yanlış eşleşme çok olur.")
        }
        if name.count > 0 && (digits.count >= 4 || Double(digits.count) / Double(name.count) > 0.35) {
            w.append("Çok rakamlı ad: tek kullanımlık veya rastgele olabilir, tarama sonuçları güvenilmez.")
        }
        let vowels = letters.lowercased().filter { "aeıioöuüy".contains($0) }
        if letters.count >= 8 && vowels.count * 5 < letters.count {
            w.append("Ünlü harf çok az: rastgele üretilmiş bir ad olabilir.")
        }
        let segs = name.split(separator: ".")
        if segs.count == 2 && digits.isEmpty && segs.allSatisfy({ $0.count >= 3 }) {
            w.append("ad.soyad biçimi: gerçek isim olabilir ama yaygın isimlerde aynı ada sahip çok kişi çıkar.")
        }
        return w
    }

    // MARK: Kullanıcı adı korelasyonu

    static func normName(_ s: String) -> String {
        return s.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func lev(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
            }
            prev = cur
        }
        return prev[b.count]
    }

    static func correlate(_ items: [(String, String)]) -> [String] {
        var out: [String] = []
        for i in 0..<items.count {
            for j in (i + 1)..<items.count {
                let a = items[i]
                let b = items[j]
                if a.0 == b.0 { continue }
                let na = normName(a.1)
                let nb = normName(b.1)
                if na.isEmpty || nb.isEmpty { continue }
                var line = ""
                if na == nb {
                    line = "✓ Aynı ad: \(a.0) = \(a.1) · \(b.0) = \(b.1)"
                    if na.count <= 5 { line += " (kısa ad, tesadüf olabilir)" }
                } else if min(na.count, nb.count) >= 6 && lev(Array(na), Array(nb)) <= 1 {
                    line = "≈ Benzer ad: \(a.0) = \(a.1) · \(b.0) = \(b.1)"
                }
                if !line.isEmpty && !out.contains(line) { out.append(line) }
            }
        }
        return Array(out.prefix(15))
    }

    // MARK: Ağ yardımcıları

    private func getRaw(_ urlString: String, token: String, github: Bool, bearer: String = "") async -> (Int, Data?) {
        guard let url = URL(string: urlString) else { return (-1, nil) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("LeswesGmail", forHTTPHeaderField: "User-Agent")
        if github {
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            if !token.isEmpty { req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        } else if !bearer.isEmpty {
            req.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization")
        }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, data)
        } catch {
            return (-1, nil)
        }
    }

    private func gh(_ path: String, _ token: String) async -> (Int, Any?) {
        let (c, d) = await getRaw("https://api.github.com" + path, token: token, github: true)
        return (c, json(d))
    }

    private func json(_ d: Data?) -> Any? {
        guard let d = d else { return nil }
        return try? JSONSerialization.jsonObject(with: d, options: [])
    }

    private func add(_ list: inout [String], _ v: String?) {
        guard let v = v?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return }
        if !list.contains(v) { list.append(v) }
    }

    private func enc(_ s: String) -> String {
        return s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s
    }

    private func ghNote(_ code: Int, _ what: String, _ r: inout LWSGResult) {
        if code == 200 || code == 404 { return }
        r.incomplete = true
        if code == 403 || code == 429 {
            r.rateLimited = true
            let msg = "GitHub hız sınırı: 1 dakika bekle veya token gir."
            if !r.warnings.contains(msg) { r.warnings.append(msg) }
        } else if code == 422 {
            r.warnings.append("GitHub bu aramayı kabul etmedi (" + what + ").")
        } else if code == -1 {
            r.warnings.append("Bağlantı hatası (" + what + ").")
        } else {
            r.warnings.append("GitHub HTTP \(code) (" + what + ").")
        }
    }

    private static func dateText(_ unix: Double) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date(timeIntervalSince1970: unix))
    }

    private static func pgpAlgo(_ a: Int) -> String {
        switch a {
        case 1, 2, 3: return "RSA"
        case 16: return "ElGamal"
        case 17: return "DSA"
        case 18: return "ECDH"
        case 19: return "ECDSA"
        case 22: return "EdDSA"
        default: return "algo \(a)"
        }
    }

    // MARK: GitHub genişletilmiş analiz

    private func ghExtend(_ login: String, _ token: String, _ email: String, _ r: inout LWSGResult) async {
        var info = LWSGGH()
        info.login = login
        var lines: [String] = []

        let (cp, dp) = await gh("/users/\(login)", token)
        ghNote(cp, "profil", &r)
        if cp == 200, let u = dp as? [String: Any] {
            func put(_ label: String, _ key: String) {
                if let s = u[key] as? String, !s.isEmpty { lines.append(label + ": " + s) }
            }
            put("Ad", "name"); put("Şirket", "company"); put("Web", "blog")
            put("Konum", "location"); put("Bio", "bio")
            if let t = u["twitter_username"] as? String, !t.isEmpty { lines.append("X/Twitter: @" + t) }
            if let c = u["created_at"] as? String { lines.append("Hesap açılışı: " + String(c.prefix(10))) }
            let pr = u["public_repos"] as? Int ?? 0
            let fo = u["followers"] as? Int ?? 0
            let fg = u["following"] as? Int ?? 0
            lines.append("Depo: \(pr) · Takipçi: \(fo) · Takip edilen: \(fg)")
            if let n = u["name"] as? String { add(&r.commitNames, n) }
        }

        let (cr, dr) = await gh("/users/\(login)/repos?per_page=100&sort=pushed&type=owner", token)
        ghNote(cr, "depolar", &r)
        if cr == 200, let arr = dr as? [[String: Any]], !arr.isEmpty {
            var langs: [String: Int] = [:]
            var forks = 0
            var own = 0
            var bestName = ""
            var bestStars = -1
            var lastPush = ""
            for rp in arr {
                if (rp["fork"] as? Bool) == true { forks += 1 } else { own += 1 }
                if let l = rp["language"] as? String { langs[l, default: 0] += 1 }
                let st = rp["stargazers_count"] as? Int ?? 0
                if st > bestStars { bestStars = st; bestName = rp["name"] as? String ?? "" }
                if lastPush.isEmpty, let p = rp["pushed_at"] as? String { lastPush = String(p.prefix(10)) }
            }
            lines.append("Depolar (ilk \(arr.count)): \(own) özgün, \(forks) fork")
            let top = langs.sorted { $0.value > $1.value }.prefix(3).map { "\($0.key) (\($0.value))" }
            if !top.isEmpty { lines.append("Diller: " + top.joined(separator: ", ")) }
            if !lastPush.isEmpty { lines.append("Son push: " + lastPush) }
            if bestStars > 0 { lines.append("En çok yıldızlı: \(bestName) (\(bestStars)★)") }
        }

        let (co, dorg) = await gh("/users/\(login)/orgs", token)
        ghNote(co, "organizasyonlar", &r)
        if co == 200, let arr = dorg as? [[String: Any]], !arr.isEmpty {
            let names = arr.compactMap { $0["login"] as? String }
            lines.append("Herkese açık organizasyonlar: " + names.joined(separator: ", "))
        }

        let (ck, dk) = await gh("/users/\(login)/keys", token)
        ghNote(ck, "SSH anahtarları", &r)
        if ck == 200, let arr = dk as? [[String: Any]], !arr.isEmpty {
            lines.append("Herkese açık SSH anahtarı sayısı: \(arr.count)")
        }

        let (cg, dg) = await gh("/users/\(login)/gpg_keys", token)
        ghNote(cg, "GPG anahtarları", &r)
        if cg == 200, let arr = dg as? [[String: Any]], !arr.isEmpty {
            lines.append("Herkese açık GPG anahtarı sayısı: \(arr.count)")
            for k in arr {
                for e in (k["emails"] as? [[String: Any]]) ?? [] {
                    guard let em = (e["email"] as? String)?.lowercased() else { continue }
                    let verified = (e["verified"] as? Bool) == true
                    if LeswesGmail.sameBox(em, email) {
                        if verified && !r.evidence.contains(where: { $0.text.contains("GPG") && $0.text.contains(login) }) {
                            r.evidence.append(LWSGEv(level: 3, text: "GitHub GPG anahtarında doğrulanmış e-posta eşleşti: " + login))
                        }
                    } else if verified {
                        add(&r.gpgEmails, em)
                    }
                }
            }
        }

        let (ce, de) = await gh("/users/\(login)/events/public?per_page=100", token)
        ghNote(ce, "olay listesi", &r)
        if ce == 200, let arr = de as? [[String: Any]] {
            var hours = [Int](repeating: 0, count: 24)
            var total = 0
            for ev in arr {
                if let ca = ev["created_at"] as? String, ca.count >= 13, let h = Int(ca.dropFirst(11).prefix(2)), h >= 0, h < 24 {
                    hours[h] += 1
                    total += 1
                }
                guard let p = ev["payload"] as? [String: Any],
                      let cs = p["commits"] as? [[String: Any]] else { continue }
                for cm in cs {
                    if let au = cm["author"] as? [String: Any] {
                        add(&r.commitNames, au["name"] as? String)
                        if let e = (au["email"] as? String)?.lowercased(), !e.isEmpty,
                           !LeswesGmail.sameBox(e, email), !r.commitEmails.contains(e) {
                            r.commitEmails.append(e)
                        }
                    }
                }
            }
            if total >= 10 {
                let top = hours.enumerated().filter { $0.element > 0 }
                    .sorted { $0.element > $1.element }.prefix(3)
                    .map { String(format: "%02d:00", $0.offset) }
                lines.append("En aktif saatler (UTC): " + top.joined(separator: ", ") + " (zayıf ipucu, saat dilimi kanıtı değil)")
            }
        }

        info.lines = lines
        r.ghInfo.append(info)
    }

    // MARK: Ana sorgu

    func run(email raw: String, token: String, gravKey: String) async throws -> LWSGResult {
        let email = try LeswesGmail.clean(raw)
        let an = LeswesGmail.analyze(email)
        var r = LWSGResult()
        r.email = email
        r.variants = an.variants
        r.isGmail = an.isGmail
        r.domain = an.domain
        r.guess = an.name
        r.rules = an.rules
        r.nameCandidates = LeswesGmail.candidates(an.name)
        r.warnings += LeswesGmail.nameWarnings(an.name)
        if !an.tag.isEmpty {
            r.warnings.append("+etiket \"" + an.tag + "\" kişinin bu adresle hangi servise kayıt olduğunu gösterebilir.")
        }

        // Sözdizimi
        let syn = LWSMailSyntax.check(email)
        if syn.fatal.isEmpty { r.syntaxNotes.append("✓ Sözdizimi geçerli (RFC sınırları içinde)") }
        for f in syn.fatal { r.syntaxNotes.append("✗ " + f) }
        for n in syn.notes { r.syntaxNotes.append("ℹ︎ " + n) }
        if !syn.fatal.isEmpty {
            r.verdict = "YOK: " + syn.fatal[0]
            r.verdictKind = 1
            return r
        }
        if !an.definite.isEmpty {
            r.verdict = "YOK: " + an.definite
            r.verdictKind = 1
            return r
        }

        // Alan adı analizi
        let rep = await LWSDomain().analyze(an.domain)
        r.domainReport = rep
        r.normalization = LWSMailSyntax.normalization(email: email, provider: rep.provider)
        if !rep.failed {
            if !rep.exists {
                r.verdict = "YOK: " + an.domain + " alan adı mevcut değil."
                r.verdictKind = 1
                return r
            }
            if !rep.canReceive {
                r.verdict = "YOK: " + an.domain + " e-posta almıyor (null MX veya MX/A kaydı yok)."
                r.verdictKind = 1
                return r
            }
            if rep.disposable {
                r.warnings.append("Tek kullanımlık e-posta: iz bulunması beklenmez, kişi bilgisi güvenilmez.")
            }
        } else {
            r.incomplete = true
        }

        // 1) Gravatar (v3 API, olmazsa eski JSON)
        for v in an.variants {
            let level = LeswesGmail.sameBox(v, email) ? 3 : 1
            let sha = LeswesGmail.sha256(v)
            let md = LeswesGmail.md5(v)
            var gotProfile = false

            let (code, data) = await getRaw("https://api.gravatar.com/v3/profiles/\(sha)", token: "", github: false, bearer: gravKey)
            if code == 200, let o = json(data) as? [String: Any] {
                gotProfile = true
                if r.display.isEmpty { r.display = o["display_name"] as? String ?? "" }
                if r.about.isEmpty { r.about = o["description"] as? String ?? "" }
                if r.location.isEmpty { r.location = o["location"] as? String ?? "" }
                if r.avatar.isEmpty { r.avatar = o["avatar_url"] as? String ?? "" }
                if let jt = o["job_title"] as? String, !jt.isEmpty { add(&r.gravExtra, "Meslek: " + jt) }
                if let c = o["company"] as? String, !c.isEmpty { add(&r.gravExtra, "Şirket: " + c) }
                if let p = o["pronouns"] as? String, !p.isEmpty { add(&r.gravExtra, "Zamir: " + p) }
                if let pu = o["profile_url"] as? String, !pu.isEmpty { add(&r.gravExtra, "Profil: " + pu) }
                if let fn = o["first_name"] as? String, let ln = o["last_name"] as? String, !fn.isEmpty || !ln.isEmpty {
                    add(&r.gravExtra, "Ad Soyad: " + fn + " " + ln)
                }
                if let rd = o["registration_date"] as? String { add(&r.gravExtra, "Gravatar kayıt: " + String(rd.prefix(10))) }
                if let n = o["number_verified_accounts"] as? Int { add(&r.gravExtra, "Doğrulanmış hesap sayısı: \(n)") }
                for a in (o["verified_accounts"] as? [[String: Any]]) ?? [] {
                    if (a["is_hidden"] as? Bool) == true { continue }
                    if let u = a["url"] as? String {
                        add(&r.accounts, u)
                        if let last = u.split(separator: "/").last { add(&r.gravUsers, String(last).replacingOccurrences(of: "@", with: "")) }
                    }
                }
                r.evidence.append(LWSGEv(level: level, text: "Gravatar profili: " + v))
            } else if code != 404 {
                if code == 429 {
                    let msg = "Gravatar API hız sınırı: ücretsiz anahtar girersen artar."
                    if !r.warnings.contains(msg) { r.warnings.append(msg) }
                }
                for h in [sha, md] {
                    let (c2, d2) = await getRaw("https://en.gravatar.com/\(h).json", token: "", github: false)
                    if c2 == 200, let d = json(d2) as? [String: Any],
                       let entry = (d["entry"] as? [[String: Any]])?.first {
                        gotProfile = true
                        if r.display.isEmpty { r.display = entry["displayName"] as? String ?? "" }
                        if r.about.isEmpty { r.about = entry["aboutMe"] as? String ?? "" }
                        if r.location.isEmpty { r.location = entry["currentLocation"] as? String ?? "" }
                        if r.avatar.isEmpty { r.avatar = entry["thumbnailUrl"] as? String ?? "" }
                        if r.gravUser.isEmpty { r.gravUser = entry["preferredUsername"] as? String ?? "" }
                        for a in (entry["accounts"] as? [[String: Any]]) ?? [] {
                            add(&r.accounts, a["url"] as? String)
                            add(&r.gravUsers, a["username"] as? String)
                        }
                        for u in (entry["urls"] as? [[String: Any]]) ?? [] { add(&r.accounts, u["value"] as? String) }
                        r.evidence.append(LWSGEv(level: level, text: "Gravatar profili (eski API): " + v))
                        break
                    }
                }
            }
            for h in [sha, md] {
                let (ac, _) = await getRaw("https://gravatar.com/avatar/\(h)?d=404", token: "", github: false)
                if ac == 200 {
                    if r.avatar.isEmpty { r.avatar = "https://gravatar.com/avatar/\(h)?s=200" }
                    if !gotProfile { r.evidence.append(LWSGEv(level: level, text: "Gravatar fotoğrafı: " + v)) }
                    break
                }
            }
        }

        // 2) GitHub: herkese açık e-posta ve commit araması (doğrulamalı)
        let ghVariants = Array(an.variants.prefix(token.isEmpty ? 2 : 3))
        for v in ghVariants {
            if r.rateLimited { break }
            let q = enc(v)

            let (c1, d1) = await gh("/search/users?q=\(q)+in:email", token)
            ghNote(c1, "kullanıcı araması", &r)
            if c1 == 200, let d = d1 as? [String: Any] {
                var logins: [String] = []
                for it in (d["items"] as? [[String: Any]]) ?? [] {
                    if let l = it["login"] as? String { logins.append(l) }
                }
                for login in logins.prefix(3) {
                    if r.githubStrong.contains(login) || r.githubWeak.contains(login) { continue }
                    let (cu, du) = await gh("/users/\(login)", token)
                    ghNote(cu, "profil doğrulama", &r)
                    if cu == 200, let u = du as? [String: Any],
                       let pe = u["email"] as? String, LeswesGmail.sameBox(pe, v) {
                        r.githubStrong.append(login)
                        r.evidence.append(LWSGEv(level: 3, text: "GitHub profilinde herkese açık e-posta birebir eşleşti: " + login))
                    } else {
                        r.githubWeak.append(login)
                        r.evidence.append(LWSGEv(level: 1, text: "GitHub araması \(login) hesabını döndürdü ama profil e-postası birebir aynı değil (kısmi eşleşme)."))
                    }
                }
            }
            if r.rateLimited { break }

            let (c2, d2) = await gh("/search/commits?q=author-email:\(q)&per_page=30", token)
            ghNote(c2, "commit araması", &r)
            if c2 == 200, let d = d2 as? [String: Any] {
                var linked = Set<String>()
                var unlinked = 0
                for it in (d["items"] as? [[String: Any]]) ?? [] {
                    if let commit = it["commit"] as? [String: Any], let au = commit["author"] as? [String: Any] {
                        add(&r.commitNames, au["name"] as? String)
                    }
                    if let au = it["author"] as? [String: Any], let l = au["login"] as? String {
                        linked.insert(l)
                    } else {
                        unlinked += 1
                    }
                    if let repo = it["repository"] as? [String: Any] { add(&r.commitRepos, repo["full_name"] as? String) }
                }
                for l in linked.sorted() where !r.githubStrong.contains(l) {
                    r.githubStrong.append(l)
                    r.evidence.append(LWSGEv(level: 3, text: "Commit e-postası GitHub hesabına bağlı: \(l) (\(v))"))
                }
                if unlinked > 0 {
                    r.evidence.append(LWSGEv(level: 2, text: "Hesaba bağlı olmayan \(unlinked) commit bu e-postayla yazılmış: " + v))
                    let msg = "Commit e-postasını herkes yazabilir: hesaba bağlı olmayan commit tek başına kanıt değildir."
                    if !r.warnings.contains(msg) { r.warnings.append(msg) }
                }
            }
        }

        // 3) Güçlü eşleşen hesaplar için genişletilmiş GitHub analizi
        for u in r.githubStrong.prefix(2) {
            await ghExtend(u, token, email, &r)
        }
        if !r.commitEmails.isEmpty || !r.gpgEmails.isEmpty {
            r.warnings.append("Ek e-postalar sadece ipucu: co-author veya başkasının commit'i olabilir. Doğrulanmış GPG e-postaları daha güvenilirdir.")
        }

        // 4) PGP metaverisi (keys.openpgp.org, sahibi doğrulamışsa)
        var seenFpr = Set<String>()
        for v in an.variants {
            let (c, d) = await getRaw("https://keys.openpgp.org/pks/lookup?op=index&options=mr&search=\(enc(v))", token: "", github: false)
            guard c == 200, let data = d, let text = String(data: data, encoding: .utf8), text.contains("pub:") else { continue }
            let level = LeswesGmail.sameBox(v, email) ? 3 : 1
            var block: [String] = []
            var fpr = ""
            for line in text.split(separator: "\n") {
                let f = line.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
                if f.first == "pub", f.count >= 7 {
                    fpr = f[1]
                    let algo = LeswesGmail.pgpAlgo(Int(f[2]) ?? 0)
                    let bits = f[3]
                    block.append("Parmak izi: " + fpr)
                    block.append("Algoritma: " + algo + " " + bits + " bit")
                    if let ts = Double(f[4]) { block.append("Oluşturma: " + LeswesGmail.dateText(ts)) }
                    if f[6].contains("r") { block.append("⚠︎ Anahtar iptal edilmiş") }
                    if f[6].contains("e") { block.append("⚠︎ Anahtarın süresi dolmuş") }
                    if (algo == "RSA" || algo == "DSA"), let b = Int(bits), b < 2048 {
                        block.append("⚠︎ Anahtar uzunluğu zayıf (<2048)")
                    }
                } else if f.first == "uid", f.count >= 2 {
                    block.append("Kimlik: " + (f[1].removingPercentEncoding ?? f[1]))
                }
            }
            if seenFpr.contains(fpr) { continue }
            seenFpr.insert(fpr)
            r.pgp.append(v)
            r.pgpInfo += block
            r.evidence.append(LWSGEv(level: level, text: "Herkese açık PGP anahtarı (sahibi e-postayı doğrulamış): " + v))
        }

        // 5) GitHub issue/PR ve kod metinlerinde adres geçiyor mu
        if !r.rateLimited {
            let q = enc("\"" + email + "\"")
            let (ci, di) = await gh("/search/issues?q=\(q)&per_page=5", token)
            ghNote(ci, "issue araması", &r)
            if ci == 200, let d = di as? [String: Any] {
                let total = d["total_count"] as? Int ?? 0
                if total > 0 {
                    r.evidence.append(LWSGEv(level: 1, text: "GitHub issue/PR metinlerinde adres geçiyor (\(total) sonuç)."))
                    for it in (d["items"] as? [[String: Any]]) ?? [] { add(&r.web, it["html_url"] as? String) }
                }
            }
            if !token.isEmpty && !r.rateLimited {
                let (cc, dc) = await gh("/search/code?q=\(q)&per_page=5", token)
                ghNote(cc, "kod araması", &r)
                if cc == 200, let d = dc as? [String: Any] {
                    let total = d["total_count"] as? Int ?? 0
                    if total > 0 {
                        r.evidence.append(LWSGEv(level: 1, text: "Herkese açık kodda adres geçiyor (\(total) sonuç)."))
                        for it in (d["items"] as? [[String: Any]]) ?? [] { add(&r.web, it["html_url"] as? String) }
                    }
                }
            } else if token.isEmpty {
                r.warnings.append("GitHub kod araması için token gerekir, atlandı.")
            }
            if !r.web.isEmpty {
                r.warnings.append("Issue/kod sonuçlarında adres başkasının yazısında geçiyor olabilir, tek başına kanıt değildir.")
            }
        }

        if !an.isGmail && an.variants.count > 1 {
            r.warnings.append("Gmail dışında +etiketsiz adres farklı bir posta kutusu olabilir, o adresten gelen kanıtlar ZAYIF sayıldı.")
        }

        // Karar
        let maxLevel = r.evidence.map { $0.level }.max() ?? 0
        if maxLevel >= 3 {
            r.verdict = "VAR: güçlü kanıt, adres doğrulanmış bir herkese açık kayıtla eşleşti."
            r.verdictKind = 2
            if !an.probable.isEmpty { r.warnings.append("Kurala uymamasına rağmen kayıt çıktı: eski bir hesap olabilir.") }
        } else if maxLevel == 2 {
            r.verdict = "MUHTEMEL VAR: orta kanıt, doğrulanmadı."
            r.verdictKind = 2
        } else if maxLevel == 1 {
            r.verdict = "ZAYIF İZ: kanıtlar güvenilir değil, hesabın varlığını göstermez."
            r.verdictKind = 0
        } else if r.incomplete {
            r.verdict = "BELİRSİZ: sorgu eksik kaldı (hız sınırı veya ağ). Biraz bekleyip tekrar dene."
            r.verdictKind = 0
        } else if !an.probable.isEmpty {
            r.verdict = "BÜYÜK İHTİMALLE YOK: " + an.probable
            r.verdictKind = 1
        } else {
            r.verdict = "İZ YOK: herkese açık kayıt bulunamadı. Bu, hesabın olmadığı anlamına gelmez, çoğu gerçek adreste açık iz olmaz."
            r.verdictKind = 0
        }
        return r
    }

    static func searchLinks(_ email: String, _ domain: String) -> [(String, String)] {
        func q(_ s: String) -> String { return s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s }
        let quoted = "\"" + email + "\""
        var out: [(String, String)] = [
            ("Google", "https://www.google.com/search?q=" + q(quoted)),
            ("Bing", "https://www.bing.com/search?q=" + q(quoted)),
            ("DuckDuckGo", "https://duckduckgo.com/?q=" + q(quoted)),
            ("Google · GitHub'da", "https://www.google.com/search?q=" + q(quoted + " site:github.com")),
            ("Google · Stack Overflow", "https://www.google.com/search?q=" + q(quoted + " site:stackoverflow.com")),
            ("Google · LinkedIn", "https://www.google.com/search?q=" + q(quoted + " site:linkedin.com")),
            ("Google · PDF belgeler", "https://www.google.com/search?q=" + q(quoted + " filetype:pdf"))
        ]
        if LWSDomain.freeProviderName[domain] == nil {
            out.append(("Wayback · alan adı arşivi", "https://web.archive.org/web/*/" + domain + "*"))
        }
        return out
    }
}

// MARK: - Ekran

struct LeswesGmailView: View {
    @State private var email = ""
    @State private var token = ""
    @State private var gravKey = ""
    @State private var loading = false
    @State private var error = ""
    @State private var result: LWSGResult? = nil
    @State private var uname = ""
    @State private var scanning = false
    @State private var scanDone = false
    @State private var scanError = ""
    @State private var foundSites: [LWSResult] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Gmail / E-posta Sorgu").font(.title2).bold()
                Text("Sadece herkese açık kaynaklar. Kendi adresin veya izinli adres için kullan.")
                    .font(.footnote).foregroundColor(.secondary)

                TextField("ornek@gmail.com", text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled(true)
                    .padding(10)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(10)

                SecureField("GitHub token (isteğe bağlı, sınırı artırır, kod araması için gerekli)", text: $token)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .padding(10)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(10)

                SecureField("Gravatar API anahtarı (isteğe bağlı, tam profil)", text: $gravKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .padding(10)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(10)

                Button(action: start) {
                    Text(loading ? "Sorgulanıyor…" : "Sorgula")
                        .frame(maxWidth: .infinity).padding(10)
                        .background(Color.green).foregroundColor(.white).cornerRadius(10)
                }
                .disabled(loading)

                if !error.isEmpty { Text(error).foregroundColor(.red) }

                if let r = result {
                    Text(r.verdict)
                        .font(.headline)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(verdictColor(r.verdictKind).opacity(0.25))
                        .cornerRadius(10)

                    if let u = URL(string: r.avatar), !r.avatar.isEmpty {
                        AsyncImage(url: u) { img in
                            img.resizable().scaledToFill()
                        } placeholder: {
                            ProgressView()
                        }
                        .frame(width: 96, height: 96)
                        .clipShape(Circle())
                    }

                    section("Sözdizimi", r.syntaxNotes.joined(separator: "\n"))
                    section("Gmail kural kontrolü", r.rules.joined(separator: "\n"))
                    section("Normalizasyon", r.normalization.joined(separator: "\n"))

                    if !r.evidence.isEmpty {
                        Text("Kanıtlar").font(.caption).foregroundColor(.secondary)
                        ForEach(r.evidence) { e in
                            HStack(alignment: .top, spacing: 6) {
                                Text(e.label).font(.caption2).bold()
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(levelColor(e.level).opacity(0.3))
                                    .cornerRadius(6)
                                Text(e.text).font(.footnote)
                            }
                        }
                    }

                    if !r.warnings.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Yanlış pozitif uyarıları").font(.caption).foregroundColor(.orange)
                            ForEach(Array(r.warnings.enumerated()), id: \.offset) { _, w in
                                Text("• " + w).font(.footnote)
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.orange.opacity(0.12))
                        .cornerRadius(8)
                    }

                    if let rep = r.domainReport {
                        if rep.freeProvider {
                            section("Sağlayıcı", rep.provider)
                        } else {
                            LWSDomainCard(r: rep)
                        }
                    }

                    section("Denenen varyantlar", r.variants.joined(separator: "\n"))
                    section("Gravatar adı", r.display)
                    section("Gravatar konum", r.location)
                    section("Gravatar bio", r.about)
                    section("Gravatar ek bilgi", r.gravExtra.joined(separator: "\n"))
                    section("Bağlı hesaplar / bağlantılar", r.accounts.joined(separator: "\n"))
                    section("GitHub (güçlü eşleşme)", r.githubStrong.map { "https://github.com/" + $0 }.joined(separator: "\n"))
                    section("GitHub (zayıf, doğrulanmadı)", r.githubWeak.map { "https://github.com/" + $0 }.joined(separator: "\n"))
                    ForEach(r.ghInfo) { g in
                        section("GitHub analizi: " + g.login, g.lines.joined(separator: "\n"))
                    }
                    section("Commit'lerde görünen adlar", r.commitNames.joined(separator: ", "))
                    section("Doğrulanmış GPG e-postaları", r.gpgEmails.joined(separator: "\n"))
                    section("Commit e-posta ipuçları", r.commitEmails.joined(separator: "\n"))
                    section("Commit yapılan repolar", r.commitRepos.prefix(10).joined(separator: "\n"))
                    section("PGP anahtar metaverisi", r.pgpInfo.joined(separator: "\n"))
                    section("Herkese açık metin sonuçları", r.web.joined(separator: "\n"))

                    let corr = correlation(r)
                    if !corr.isEmpty { section("Kullanıcı adı korelasyonu", corr.joined(separator: "\n")) }

                    Button("Sonuçları kopyala") { UIPasteboard.general.string = summary(r) }
                        .padding(.top, 4)

                    Text("Web izleri (Safari'de açılır)").font(.headline).padding(.top, 6)
                    ForEach(LeswesGmail.searchLinks(r.email, r.domain), id: \.0) { item in
                        if let url = URL(string: item.1) {
                            Link(item.0, destination: url)
                        }
                    }

                    Divider().padding(.vertical, 6)
                    Text("Kullanıcı adı taraması").font(.headline)
                    Text("Adresten çıkan adaylardan birini seç veya yaz. Bulunan profil, Gravatar/GitHub bilgisiyle eşleşmiyorsa aynı kişi olduğu doğrulanmamıştır.")
                        .font(.footnote).foregroundColor(.secondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(r.nameCandidates, id: \.self) { c in
                                Button(c) { uname = c }
                                    .font(.footnote)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Color.blue.opacity(0.2))
                                    .cornerRadius(14)
                            }
                        }
                    }

                    TextField("kullanıcı adı", text: $uname)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .padding(10)
                        .background(Color.gray.opacity(0.2))
                        .cornerRadius(10)
                    Button(action: scan) {
                        Text(scanning ? "Taranıyor…" : "Bu adı sitelerde tara")
                            .frame(maxWidth: .infinity).padding(10)
                            .background(Color.blue).foregroundColor(.white).cornerRadius(10)
                    }
                    .disabled(scanning)

                    if !scanError.isEmpty { Text(scanError).foregroundColor(.red) }
                    if scanDone && foundSites.isEmpty && scanError.isEmpty {
                        Text("Hiçbir sitede doğrulanmış profil bulunamadı.").foregroundColor(.secondary)
                    }
                    ForEach(Array(sortedSites(r).enumerated()), id: \.offset) { _, item in
                        siteCard(item.0, item.1)
                    }
                }
            }
            .padding()
        }
    }

    private func siteCard(_ s: LWSResult, _ crossed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(s.name + " · " + s.category).bold()
                Spacer()
                Text(crossed ? "✓ çapraz doğrulandı" : "doğrulanmadı")
                    .font(.caption2)
                    .foregroundColor(crossed ? .green : .orange)
            }
            if let u = URL(string: s.link) { Link(s.link, destination: u).font(.footnote) }
            ForEach(Array(s.details.prefix(4).enumerated()), id: \.offset) { _, d in
                if d.0 != "Avatar" {
                    Text(d.0 + ": " + d.1).font(.footnote).foregroundColor(.secondary)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.12))
        .cornerRadius(8)
    }

    private func verdictColor(_ k: Int) -> Color {
        if k == 2 { return .green }
        if k == 1 { return .red }
        return .orange
    }

    private func levelColor(_ l: Int) -> Color {
        if l >= 3 { return .green }
        if l == 2 { return .orange }
        return .gray
    }

    @ViewBuilder
    private func section(_ title: String, _ value: String) -> some View {
        if !value.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundColor(.secondary)
                Text(value).textSelection(.enabled)
            }
        }
    }

    private func correlation(_ r: LWSGResult) -> [String] {
        var items: [(String, String)] = [("e-posta", r.guess)]
        if !r.gravUser.isEmpty { items.append(("Gravatar", r.gravUser)) }
        for u in r.gravUsers { items.append(("Gravatar hesabı", u)) }
        for g in r.githubStrong { items.append(("GitHub", g)) }
        for s in foundSites where !s.handle.isEmpty { items.append((s.name, s.handle)) }
        return LeswesGmail.correlate(items)
    }

    /// Bulunan profil, Gravatar/GitHub/e-posta bilgisiyle örtüşüyor mu
    private func cross(_ s: LWSResult, _ r: LWSGResult) -> Bool {
        var hay = s.link.lowercased()
        for d in s.details { hay += " " + d.1.lowercased() }
        var tokens: [String] = r.variants.map { $0.lowercased() }
        for g in r.githubStrong { tokens.append("github.com/" + g.lowercased()) }
        for a in r.accounts {
            var t = a.lowercased()
            for p in ["https://", "http://", "www."] { if t.hasPrefix(p) { t.removeFirst(p.count) } }
            while t.hasSuffix("/") { t.removeLast() }
            if t.count > 6 { tokens.append(t) }
        }
        for t in tokens where !t.isEmpty {
            if hay.contains(t) { return true }
        }
        return false
    }

    private func sortedSites(_ r: LWSGResult) -> [(LWSResult, Bool)] {
        let list = foundSites.map { ($0, cross($0, r)) }
        return list.sorted { $0.1 && !$1.1 }
    }

    private func summary(_ r: LWSGResult) -> String {
        var s = "E-posta: " + r.email + "\n" + r.verdict + "\n"
        if !r.evidence.isEmpty {
            s += "Kanıtlar:\n" + r.evidence.map { "[" + $0.label + "] " + $0.text }.joined(separator: "\n") + "\n"
        }
        if !r.warnings.isEmpty { s += "Uyarılar:\n" + r.warnings.joined(separator: "\n") + "\n" }
        if !r.display.isEmpty { s += "Ad: " + r.display + "\n" }
        if !r.accounts.isEmpty { s += "Hesaplar:\n" + r.accounts.joined(separator: "\n") + "\n" }
        if !r.githubStrong.isEmpty { s += "GitHub (güçlü): " + r.githubStrong.joined(separator: ", ") + "\n" }
        if !r.githubWeak.isEmpty { s += "GitHub (zayıf): " + r.githubWeak.joined(separator: ", ") + "\n" }
        for g in r.ghInfo { s += "GitHub " + g.login + ":\n" + g.lines.joined(separator: "\n") + "\n" }
        if !r.commitNames.isEmpty { s += "Commit adları: " + r.commitNames.joined(separator: ", ") + "\n" }
        if !r.gpgEmails.isEmpty { s += "GPG e-postaları: " + r.gpgEmails.joined(separator: ", ") + "\n" }
        if !r.commitEmails.isEmpty { s += "Ek e-posta ipuçları: " + r.commitEmails.joined(separator: ", ") + "\n" }
        if !r.pgpInfo.isEmpty { s += "PGP:\n" + r.pgpInfo.joined(separator: "\n") + "\n" }
        if let rep = r.domainReport, !rep.freeProvider { s += LWSDomain.summary(rep) }
        for item in sortedSites(r) {
            s += item.0.name + ": " + item.0.link + (item.1 ? " (çapraz doğrulandı)" : " (doğrulanmadı)") + "\n"
        }
        return s
    }

    private func start() {
        error = ""
        result = nil
        foundSites = []
        scanDone = false
        scanError = ""
        loading = true
        let input = email
        let tk = token
        let gk = gravKey
        Task {
            do {
                let r = try await LeswesGmail().run(email: input, token: tk, gravKey: gk)
                await MainActor.run {
                    result = r
                    uname = r.nameCandidates.first ?? r.guess
                    loading = false
                }
            } catch {
                await MainActor.run { self.error = error.localizedDescription; loading = false }
            }
        }
    }

    private func scan() {
        scanError = ""
        scanDone = false
        foundSites = []
        scanning = true
        let name = uname
        Task {
            do {
                _ = try await LeswesScan().run(username: name) { r in
                    if r.state == .found { foundSites.append(r) }
                }
                await MainActor.run { scanDone = true; scanning = false }
            } catch {
                await MainActor.run { scanError = error.localizedDescription; scanning = false }
            }
        }
    }
}
