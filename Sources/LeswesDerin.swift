import Foundation

// LeswesDerin: bulunan hesabın profil sayfasından ek veri çıkarır.
// Ağ isteği yapmaz. Sadece verilen sayfa metnini çözer. Veri yoksa boş döner.

struct LWDeepResult {
    var uid = ""
    var display = ""
    var bio = ""
    var avatar = ""
    var location = ""
    var created = ""
    var followers = ""
    var company = ""
    var emails: [String] = []
    var phones: [String] = []
    var links: [String] = []
    var extra: [String] = []

    var isEmpty: Bool {
        return uid.isEmpty && display.isEmpty && bio.isEmpty && avatar.isEmpty
            && location.isEmpty && created.isEmpty && followers.isEmpty && company.isEmpty
            && emails.isEmpty && phones.isEmpty && links.isEmpty && extra.isEmpty
    }
}

enum LWDeep {

    // MARK: Ana giriş

    /// html: profil sayfası, pageURL: sayfanın adresi, user: aranan kullanıcı adı,
    /// knownBio: daha önce bulunan bio (içindeki e-posta/telefon için)
    static func analyze(html raw: String, pageURL: String, user: String, knownBio: String) -> LWDeepResult {
        var out = LWDeepResult()
        let html = String(raw.prefix(400_000))
        if html.isEmpty { return out }
        // Giriş / engel / hata sayfasıysa hiçbir şey ekleme (yanlış veri gelmesin)
        if looksLikeWall(html) { return out }

        // 1) Sayfaya gömülü JSON: sadece kullanıcı adı eşleşen profil düğümünden al
        for obj in jsonBlocks(html) {
            if let node = findProfileNode(obj, user) {
                fill(&out, node)
                if !out.isEmpty { break }
            }
        }

        // 2) Sayfadaki bağlantılar (rel="me", sosyal siteler, mailto, tel)
        collectLinks(html, ownHost: hostOf(pageURL), out: &out)

        // 3) Bio içindeki e-posta ve telefon
        let bioText = out.bio + " " + knownBio
        let mailRe = "[A-Za-z0-9._%+-]{1,64}@[A-Za-z0-9.-]{1,120}\\.[A-Za-z]{2,10}"
        for g in matches(bioText, mailRe) {
            let m = g[0]
            if goodEmail(m) && !out.emails.contains(m) { out.emails.append(m) }
        }
        for g in matches(bioText, "\\+\\d[\\d ().-]{8,16}\\d") {
            let p = g[0].trimmingCharacters(in: .whitespaces)
            let digits = p.filter { $0.isNumber }.count
            if digits >= 10 && digits <= 15 && !out.phones.contains(p) { out.phones.append(p) }
        }

        out.emails = Array(out.emails.prefix(5))
        out.phones = Array(out.phones.prefix(5))
        out.links = Array(out.links.prefix(15))
        out.extra = Array(out.extra.prefix(20))
        return out
    }

    // MARK: Engel / giriş sayfası tespiti

    private static func looksLikeWall(_ html: String) -> Bool {
        let head = html.prefix(8000).lowercased()
        guard let r = head.range(of: "<title>"), let e = head.range(of: "</title>") else { return false }
        if r.upperBound > e.lowerBound { return false }
        let title = String(head[r.upperBound..<e.lowerBound])
        let bad = ["log in", "login", "sign in", "sign up", "giriş", "just a moment",
                   "access denied", "403", "404", "not found", "error", "captcha", "blocked"]
        for b in bad {
            if title.contains(b) { return true }
        }
        return false
    }

    // MARK: Düzenli ifade yardımcıları

    private static func matches(_ text: String, _ pattern: String,
                                _ opts: NSRegularExpression.Options = [.caseInsensitive]) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: opts) else { return [] }
        let ns = text as NSString
        var out: [[String]] = []
        for m in re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) {
            var groups: [String] = []
            for i in 0..<m.numberOfRanges {
                let r = m.range(at: i)
                groups.append(r.location == NSNotFound ? "" : ns.substring(with: r))
            }
            out.append(groups)
        }
        return out
    }

    private static func attr(_ tag: String, _ name: String) -> String {
        let p = "(?<![\\w-])" + name + "\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')"
        guard let g = matches(tag, p).first else { return "" }
        if g.count > 1 && !g[1].isEmpty { return g[1] }
        if g.count > 2 { return g[2] }
        return ""
    }

    private static func unescape(_ s: String) -> String {
        return s.replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func hostOf(_ s: String) -> String {
        var t = s
        if t.hasPrefix("//") { t = "https:" + t }
        guard let u = URL(string: t), let h = u.host else { return "" }
        var host = h.lowercased()
        if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
        return host
    }

    private static func goodEmail(_ m: String) -> Bool {
        let l = m.lowercased()
        if !l.contains("@") { return false }
        let junk = ["noreply", "no-reply", "example.", "sentry", "wixpress", "@2x", ".png", ".jpg", ".gif", ".webp", ".svg"]
        for j in junk {
            if l.contains(j) { return false }
        }
        return true
    }

    // MARK: Gömülü JSON

    private static func jsonBlocks(_ html: String) -> [Any] {
        var out: [Any] = []
        let p = "<script[^>]*type\\s*=\\s*[\"']application/json[\"'][^>]*>(.*?)</script>"
        let found = matches(html, p, [.caseInsensitive, .dotMatchesLineSeparators])
        for g in found.prefix(8) {
            guard g.count > 1, let data = g[1].data(using: .utf8) else { continue }
            if let o = try? JSONSerialization.jsonObject(with: data, options: []) {
                out.append(o)
            }
        }
        return out
    }

    private static let handleKeys: [String] = [
        "username", "login", "handle", "screen_name", "screenName", "uniqueId",
        "slug", "nickname", "userName", "user_name", "permalink"]

    /// Kullanıcı adı aranan isimle birebir eşleşen ilk nesneyi bulur
    private static func findProfileNode(_ root: Any, _ user: String) -> [String: Any]? {
        let u = user.lowercased()
        var queue: [Any] = [root]
        var head = 0
        while head < queue.count && head < 6000 {
            let node = queue[head]
            head += 1
            if let d = node as? [String: Any] {
                for k in handleKeys {
                    if let s = d[k] as? String {
                        let l = s.lowercased()
                        if l == u || l == "@" + u { return d }
                    }
                }
                for (_, c) in d {
                    if c is [String: Any] || c is [Any] { queue.append(c) }
                }
            } else if let a = node as? [Any] {
                for c in a.prefix(30) {
                    if c is [String: Any] || c is [Any] { queue.append(c) }
                }
            }
        }
        return nil
    }

    private static func str(_ d: [String: Any], _ keys: [String]) -> String {
        for k in keys {
            guard let v = d[k] else { continue }
            if let s = v as? String {
                let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { return t }
            } else if let n = v as? NSNumber {
                if CFGetTypeID(n) == CFBooleanGetTypeID() { continue }
                return n.stringValue
            } else if let sub = v as? [String: Any] {
                for sk in ["url", "original", "large", "src", "full"] {
                    if let s = sub[sk] as? String, !s.isEmpty { return s }
                }
            }
        }
        return ""
    }

    private static func flag(_ d: [String: Any], _ keys: [String]) -> Bool {
        for k in keys {
            if let n = d[k] as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID(), n.boolValue {
                return true
            }
        }
        return false
    }

    private static func fmtDate(_ s: String) -> String {
        let chars = Array(s)
        if chars.count >= 10 && chars[4] == "-" && chars[7] == "-" {
            return String(chars[0..<10])
        }
        if chars.count >= 9 && chars.count <= 13 && chars.allSatisfy({ $0.isNumber }), var d = Double(s) {
            if d > 100_000_000_000 { d = d / 1000 }
            if d > 100_000_000 {
                let f = DateFormatter()
                f.dateFormat = "yyyy-MM-dd"
                f.timeZone = TimeZone(identifier: "UTC")
                f.locale = Locale(identifier: "en_US_POSIX")
                return f.string(from: Date(timeIntervalSince1970: d))
            }
        }
        return s
    }

    private static func fill(_ out: inout LWDeepResult, _ d: [String: Any]) {
        let uid = str(d, ["id", "uid", "user_id", "userId", "pk", "did", "uuid"])
        if uid.count <= 80 { out.uid = uid }
        out.display = String(str(d, ["displayName", "display_name", "full_name", "fullName", "fullname", "realName", "real_name", "name"]).prefix(80))
        out.bio = String(str(d, ["bio", "biography", "description", "about", "aboutMe", "summary", "tagline", "headline"]).prefix(300))
        var loc = str(d, ["location", "hometown"])
        if loc.isEmpty {
            let parts = [str(d, ["city"]), str(d, ["region"]), str(d, ["country"])].filter { !$0.isEmpty }
            loc = parts.joined(separator: ", ")
        }
        out.location = String(loc.prefix(80))
        let av = str(d, ["avatar_url", "avatarUrl", "avatar", "profile_image", "profileImage",
                         "profile_image_url", "picture", "photo", "image", "imageUrl", "icon"])
        if av.hasPrefix("http") { out.avatar = av }
        let cr = str(d, ["created_at", "createdAt", "created", "created_time", "joined", "joined_at",
                         "joinedAt", "date_joined", "registered", "registrationDate", "memberSince",
                         "member_since", "createDate"])
        out.created = fmtDate(cr)
        out.followers = str(d, ["followers_count", "followersCount", "followers", "follower_count",
                                "numFollowers", "followerCount"])
        out.company = String(str(d, ["company", "organization", "employer"]).prefix(80))

        let mail = str(d, ["email", "public_email", "publicEmail", "contact_email"])
        if goodEmail(mail) && !out.emails.contains(mail) { out.emails.append(mail) }

        let site = str(d, ["website", "website_url", "websiteUrl", "homepage", "blog", "external_url"])
        if site.hasPrefix("http") && !out.links.contains(site) { out.links.append(site) }

        let labeled: [(String, [String])] = [
            ("Takip edilen", ["following_count", "followingCount", "following", "follows_count"]),
            ("Gönderi", ["posts_count", "postsCount", "post_count", "statuses_count", "num_posts"]),
            ("Doğum günü", ["birthday", "birthdate", "birthDate"]),
            ("Cinsiyet", ["gender"]),
            ("Dil", ["language", "lang", "locale"]),
            ("Meslek / unvan", ["job_title", "jobTitle", "occupation", "profession", "position"])]
        for item in labeled {
            let v = str(d, item.1)
            if !v.isEmpty && v.count <= 100 { out.extra.append(item.0 + ": " + v) }
        }
        if flag(d, ["verified", "is_verified", "isVerified"]) { out.extra.append("Doğrulanmış: Evet") }
        if flag(d, ["is_private", "private", "isPrivate"]) { out.extra.append("Özel hesap: Evet") }

        let socials: [(String, [String])] = [
            ("X / Twitter", ["twitter", "twitter_username", "twitterUsername"]),
            ("Instagram", ["instagram", "instagram_username", "instagramUsername"]),
            ("GitHub", ["github", "github_username", "githubUsername"]),
            ("Facebook", ["facebook", "facebook_username"]),
            ("YouTube", ["youtube", "youtube_username"]),
            ("TikTok", ["tiktok", "tiktok_username"]),
            ("Telegram", ["telegram", "telegram_username"]),
            ("Discord", ["discord", "discord_username"]),
            ("LinkedIn", ["linkedin", "linkedin_username"]),
            ("Snapchat", ["snapchat", "snapchat_username"]),
            ("Twitch", ["twitch", "twitch_username"])]
        for item in socials {
            let v = str(d, item.1)
            if !v.isEmpty && v.count <= 60 { out.extra.append(item.0 + ": " + v) }
        }
    }

    // MARK: Bağlantılar

    private static let socialHosts: [String] = [
        "twitter.com", "x.com", "instagram.com", "facebook.com", "github.com", "gitlab.com",
        "linkedin.com", "youtube.com", "twitch.tv", "tiktok.com", "t.me", "telegram.me",
        "discord.gg", "reddit.com", "steamcommunity.com", "soundcloud.com", "open.spotify.com",
        "patreon.com", "ko-fi.com", "linktr.ee", "medium.com", "behance.net", "dribbble.com",
        "pinterest.com", "snapchat.com", "threads.net", "bsky.app", "keybase.io", "paypal.me",
        "cash.app", "buymeacoffee.com", "wa.me"]

    private static let badPaths: [String] = [
        "/intent/", "/share", "sharer", "/login", "/signup", "/privacy", "/terms",
        "/policy", "/help", "/download", "/about"]

    private static func stripBlocks(_ html: String) -> String {
        var t = html
        for tag in ["footer", "nav", "script", "style"] {
            t = t.replacingOccurrences(of: "(?s)<" + tag + "[\\s>].*?</" + tag + ">", with: " ",
                                       options: [.regularExpression, .caseInsensitive])
        }
        return t
    }

    private static func collectLinks(_ html: String, ownHost: String, out: inout LWDeepResult) {
        let page = stripBlocks(html)
        for g in matches(page, "<a\\s[^>]*>").prefix(600) {
            let tag = g[0]
            let href = unescape(attr(tag, "href")).trimmingCharacters(in: .whitespacesAndNewlines)
            if href.isEmpty || href.count > 300 { continue }
            let low = href.lowercased()

            if low.hasPrefix("mailto:") {
                var m = String(href.dropFirst(7))
                if let q = m.firstIndex(of: "?") { m = String(m[m.startIndex..<q]) }
                m = m.trimmingCharacters(in: .whitespaces)
                if goodEmail(m) && !out.emails.contains(m) { out.emails.append(m) }
                continue
            }
            if low.hasPrefix("tel:") {
                let p = String(href.dropFirst(4)).trimmingCharacters(in: .whitespaces)
                let digits = p.filter { $0.isNumber }.count
                if digits >= 8 && digits <= 15 && !out.phones.contains(p) { out.phones.append(p) }
                continue
            }
            if !(low.hasPrefix("http") || low.hasPrefix("//")) { continue }

            let full = low.hasPrefix("//") ? "https:" + href : href
            let host = hostOf(full)
            if host.isEmpty { continue }
            if !ownHost.isEmpty && (host == ownHost || host.hasSuffix("." + ownHost)) { continue }

            let path = URL(string: full)?.path ?? ""
            let rel = attr(tag, "rel").lowercased()
            let isMe = rel.split(separator: " ").contains("me")

            var ok = isMe
            if !ok {
                for h in socialHosts where host == h || host.hasSuffix("." + h) {
                    if path.count > 1 { ok = true }
                    break
                }
                if ok {
                    for b in badPaths where low.contains(b) {
                        ok = false
                        break
                    }
                }
            }
            if !ok { continue }
            if !out.links.contains(full) { out.links.append(full) }
        }
    }
}
