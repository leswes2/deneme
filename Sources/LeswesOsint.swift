import SwiftUI

// Profilden ek OSINT bilgisi çıkaran yardımcılar (önek: lwsx / LWSX)

struct LWSExtra {
    var links: String = ""
    var email: String = ""
    var company: String = ""
    var extra: String = ""

    var isEmpty: Bool {
        return links.isEmpty && email.isEmpty && company.isEmpty && extra.isEmpty
    }
}

struct LWSXRule {
    let kind: String   // links, email, company, extra, date
    let label: String  // extra/date için başlık, links için önek (örn. https://x.com/)
    let path: String   // JSON yolu, dizi için * kullanılabilir
    init(_ kind: String, _ label: String, _ path: String) {
        self.kind = kind
        self.label = label
        self.path = path
    }
}

private func lwsxBuildRules() -> [String: [LWSXRule]] {
    var d: [String: [LWSXRule]] = [:]

    d["GitHub"] = [
        LWSXRule("links", "", "blog"),
        LWSXRule("links", "https://x.com/", "twitter_username"),
        LWSXRule("company", "", "company"),
        LWSXRule("email", "", "email"),
        LWSXRule("extra", "Repo", "public_repos"),
        LWSXRule("extra", "Gist", "public_gists"),
        LWSXRule("extra", "Takip edilen", "following"),
        LWSXRule("date", "Son güncelleme", "updated_at")
    ]

    d["Dev.to"] = [
        LWSXRule("links", "https://x.com/", "twitter_username"),
        LWSXRule("links", "https://github.com/", "github_username"),
        LWSXRule("links", "", "website_url")
    ]

    d["Reddit"] = [
        LWSXRule("extra", "Toplam karma", "data.total_karma"),
        LWSXRule("extra", "Gönderi karması", "data.link_karma"),
        LWSXRule("extra", "Yorum karması", "data.comment_karma")
    ]

    d["Hacker News"] = [
        LWSXRule("extra", "Karma", "karma")
    ]

    d["Chess.com"] = [
        LWSXRule("extra", "Unvan", "title"),
        LWSXRule("extra", "Durum", "status"),
        LWSXRule("extra", "Ülke", "country"),
        LWSXRule("date", "Son çevrimiçi", "last_online")
    ]

    d["Lichess"] = [
        LWSXRule("links", "", "profile.links"),
        LWSXRule("extra", "Oyun sayısı", "count.all"),
        LWSXRule("extra", "Ülke", "profile.country"),
        LWSXRule("date", "Son görülme", "seenAt")
    ]

    d["Codeforces"] = [
        LWSXRule("company", "", "result.0.organization"),
        LWSXRule("extra", "Rating", "result.0.rating"),
        LWSXRule("extra", "Rütbe", "result.0.rank"),
        LWSXRule("extra", "Şehir", "result.0.city"),
        LWSXRule("extra", "Arkadaş sayısı", "result.0.friendOfCount"),
        LWSXRule("date", "Son çevrimiçi", "result.0.lastOnlineTimeSeconds")
    ]

    d["Keybase"] = [
        LWSXRule("links", "", "them.0.proofs_summary.all.*.service_url"),
        LWSXRule("extra", "PGP parmak izi", "them.0.public_keys.primary.key_fingerprint")
    ]

    d["Gravatar"] = [
        LWSXRule("links", "", "entry.0.accounts.*.url"),
        LWSXRule("links", "", "entry.0.urls.*.value"),
        LWSXRule("email", "", "entry.0.emails.*.value")
    ]

    d["Docker Hub"] = [
        LWSXRule("company", "", "company"),
        LWSXRule("extra", "Tür", "type"),
        LWSXRule("links", "", "profile_url")
    ]

    d["Bluesky"] = [
        LWSXRule("extra", "Takip edilen", "followsCount"),
        LWSXRule("extra", "Gönderi", "postsCount")
    ]

    d["Wattpad"] = [
        LWSXRule("links", "", "website"),
        LWSXRule("links", "https://x.com/", "twitter"),
        LWSXRule("links", "https://facebook.com/", "facebook"),
        LWSXRule("extra", "Hikaye", "numStoriesPublished"),
        LWSXRule("extra", "Takip edilen", "numFollowing"),
        LWSXRule("extra", "Cinsiyet", "gender")
    ]

    d["Discogs"] = [
        LWSXRule("links", "", "home_page"),
        LWSXRule("extra", "Koleksiyon", "num_collection"),
        LWSXRule("extra", "Katkı", "releases_contributed")
    ]

    d["Mixcloud"] = [
        LWSXRule("extra", "Takip edilen", "following_count"),
        LWSXRule("extra", "Yükleme", "cloudcast_count")
    ]

    d["Kitsu"] = [
        LWSXRule("extra", "Doğum günü", "data.0.attributes.birthday"),
        LWSXRule("extra", "Cinsiyet", "data.0.attributes.gender"),
        LWSXRule("extra", "Takip edilen", "data.0.attributes.followingCount"),
        LWSXRule("extra", "Gönderi", "data.0.attributes.postsCount")
    ]

    d["Duolingo"] = [
        LWSXRule("extra", "XP", "users.0.totalXp"),
        LWSXRule("extra", "Seri (gün)", "users.0.streak")
    ]

    d["Codewars"] = [
        LWSXRule("extra", "Honor", "honor"),
        LWSXRule("extra", "Rütbe", "ranks.overall.name"),
        LWSXRule("extra", "Çözülen", "codeChallenges.totalCompleted"),
        LWSXRule("company", "", "clan")
    ]

    d["Minecraft"] = [
        LWSXRule("extra", "Eski adlar", "data.player.meta.name_history.*.name")
    ]

    d["#mastodon"] = [
        LWSXRule("links", "", "fields.*.value"),
        LWSXRule("extra", "Gönderi", "statuses_count"),
        LWSXRule("extra", "Takip edilen", "following_count"),
        LWSXRule("date", "Son gönderi", "last_status_at")
    ]

    d["#lemmy"] = [
        LWSXRule("extra", "Gönderi", "person_view.counts.post_count"),
        LWSXRule("extra", "Yorum", "person_view.counts.comment_count"),
        LWSXRule("extra", "Matrix", "person_view.person.matrix_user_id")
    ]

    d["#wiki"] = [
        LWSXRule("extra", "Düzenleme sayısı", "query.users.0.editcount"),
        LWSXRule("extra", "Gruplar", "query.users.0.groups"),
        LWSXRule("extra", "Cinsiyet", "query.users.0.gender")
    ]

    d["#gitea"] = [
        LWSXRule("links", "", "website"),
        LWSXRule("email", "", "email"),
        LWSXRule("extra", "Takip edilen", "following_count"),
        LWSXRule("extra", "Yıldızlı repo", "starred_repos_count"),
        LWSXRule("date", "Son giriş", "last_login")
    ]

    return d
}

private let lwsxRules: [String: [LWSXRule]] = lwsxBuildRules()

// MARK: - Yardımcılar

private func lwsxClean(_ s: String, _ maxLen: Int) -> String {
    var t = s
    if t.contains("<") && t.contains(">") {
        t = t.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
    }
    t = t.replacingOccurrences(of: "&amp;", with: "&")
    t = t.replacingOccurrences(of: "&quot;", with: "\"")
    t = t.replacingOccurrences(of: "&#39;", with: "'")
    t = t.replacingOccurrences(of: "\r", with: " ")
    t = t.replacingOccurrences(of: "\n", with: " ")
    while t.contains("  ") {
        t = t.replacingOccurrences(of: "  ", with: " ")
    }
    t = t.trimmingCharacters(in: .whitespacesAndNewlines)
    if t.count > maxLen {
        t = String(t.prefix(maxLen)) + "…"
    }
    return t
}

private func lwsxUnique(_ list: [String], _ limit: Int) -> [String] {
    var seen = Set<String>()
    var out: [String] = []
    for s in list {
        let k = s.lowercased()
        if k.isEmpty || seen.contains(k) { continue }
        seen.insert(k)
        out.append(s)
        if out.count >= limit { break }
    }
    return out
}

private func lwsxDate(_ s: String) -> String {
    let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
    if let d = Double(t) {
        var secs = d
        if secs > 100_000_000_000 { secs = secs / 1000 }
        if secs < 100_000_000 { return t }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date(timeIntervalSince1970: secs))
    }
    let head = String(t.prefix(10))
    if head.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) != nil {
        return head
    }
    return t
}

/// Metindeki http/https adreslerini bulur
func lwsxURLs(_ text: String) -> [String] {
    var out: [String] = []
    guard let re = try? NSRegularExpression(pattern: "https?://[^\\s\"'<>\\)\\]]+", options: [.caseInsensitive]) else {
        return out
    }
    let ns = text as NSString
    let matches = re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
    for m in matches {
        var u = ns.substring(with: m.range)
        while let last = u.last, ".,;:!?".contains(last) {
            u.removeLast()
        }
        if u.count > 8 { out.append(u) }
    }
    return out
}

/// Metindeki e-posta adreslerini bulur
func lwsxEmails(_ text: String) -> [String] {
    var out: [String] = []
    guard let re = try? NSRegularExpression(pattern: "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", options: []) else {
        return out
    }
    let ns = text as NSString
    let matches = re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
    for m in matches {
        let e = ns.substring(with: m.range)
        let low = e.lowercased()
        if low.hasSuffix(".png") || low.hasSuffix(".jpg") || low.hasSuffix(".gif") || low.hasSuffix(".webp") {
            continue
        }
        out.append(e)
    }
    return out
}

private func lwsxLinkFrom(_ raw: String, _ prefix: String) -> [String] {
    let found = lwsxURLs(raw)
    if !found.isEmpty { return found }
    var t = lwsxClean(raw, 200)
    if t.isEmpty { return [] }
    if t.hasPrefix("@") { t.removeFirst() }
    if !prefix.isEmpty { return [prefix + t] }
    if !t.contains(" ") && t.contains(".") { return ["https://" + t] }
    return []
}

/// JSON içinde yol boyunca değerleri toplar (* = dizideki her eleman)
private func lwsxPick(_ root: Any, _ path: String) -> [String] {
    var level: [Any] = [root]
    for part in path.split(separator: ".") {
        let key = String(part)
        var next: [Any] = []
        for node in level {
            if key == "*" {
                if let arr = node as? [Any] {
                    for item in arr.prefix(12) { next.append(item) }
                }
            } else if let arr = node as? [Any] {
                if let i = Int(key), i >= 0, i < arr.count {
                    next.append(arr[i])
                }
            } else if let dict = node as? [String: Any] {
                if let v = dict[key] { next.append(v) }
            }
        }
        level = next
        if level.isEmpty { return [] }
    }
    var out: [String] = []
    for v in level {
        if v is NSNull { continue }
        if let s = v as? String {
            out.append(s)
        } else if let n = v as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { continue }
            let d = n.doubleValue
            if d == d.rounded() {
                out.append(String(n.int64Value))
            } else {
                out.append(String(d))
            }
        } else if let arr = v as? [Any] {
            for item in arr.prefix(12) {
                if let s = item as? String { out.append(s) }
            }
        }
    }
    return out
}

/// Ana fonksiyon: JSON cevabından + bio metinlerinden ek bilgi çıkarır
func lwsxExtra(name: String, url: String, e: String, json: Any?, texts: [String]) -> LWSExtra {
    var key = name
    if url.contains("/@{}") && e == "profile:username" {
        key = "#mastodon"
    } else if url.contains("/api/v3/user?username=") {
        key = "#lemmy"
    } else if url.contains("list=users&ususers={}") {
        key = "#wiki"
    } else if url.contains("/api/v1/users/{}") && name != "crates.io" {
        key = "#gitea"
    }
    let list: [LWSXRule] = lwsxRules[key] ?? []

    var links: [String] = []
    var emails: [String] = []
    var companies: [String] = []
    var extras: [String] = []

    if let obj = json {
        for r in list {
            let vals = lwsxPick(obj, r.path)
            if vals.isEmpty { continue }
            switch r.kind {
            case "links":
                for v in vals {
                    links += lwsxLinkFrom(v, r.label)
                }
            case "email":
                for v in vals {
                    let c = lwsxClean(v, 80)
                    if c.contains("@") { emails.append(c) }
                }
            case "company":
                for v in vals {
                    let c = lwsxClean(v, 60)
                    if !c.isEmpty { companies.append(c) }
                }
            case "extra":
                var cleaned: [String] = []
                for v in vals {
                    var c = lwsxClean(v, 60)
                    if let rg = c.range(of: "/pub/country/") {
                        c = String(c[rg.upperBound...])
                    }
                    cleaned.append(c)
                }
                let parts = lwsxUnique(cleaned, 8)
                if !parts.isEmpty {
                    extras.append(r.label + ": " + parts.joined(separator: ", "))
                }
            case "date":
                if let first = vals.first {
                    let d = lwsxDate(first)
                    if !d.isEmpty { extras.append(r.label + ": " + d) }
                }
            default:
                break
            }
        }
    }

    for t in texts {
        if t.isEmpty { continue }
        links += lwsxURLs(t)
        emails += lwsxEmails(t)
    }

    var out = LWSExtra()
    out.links = lwsxUnique(links, 8).joined(separator: "\n")
    out.email = lwsxUnique(emails, 3).joined(separator: ", ")
    out.company = lwsxUnique(companies, 1).joined(separator: ", ")
    out.extra = extras.joined(separator: "\n")
    return out
}
