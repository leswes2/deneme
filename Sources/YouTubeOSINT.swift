import SwiftUI

// NOT: OSINTSection, GitHubOSINT.swift içinde tanımlı; burada yeniden kullanılıyor.

// MARK: - Yardımcılar

private func ytRx(_ pattern: String, _ text: String, ci: Bool = false) -> [String]? {
    guard let re = try? NSRegularExpression(pattern: pattern, options: ci ? [.caseInsensitive] : []) else { return nil }
    let ns = text as NSString
    guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
    return (0..<m.numberOfRanges).map { i in
        let r = m.range(at: i)
        return r.location == NSNotFound ? "" : ns.substring(with: r)
    }
}

private func ytRxAll(_ pattern: String, _ text: String) -> [String] {
    guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
    let ns = text as NSString
    return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { m in
        m.numberOfRanges > 1 && m.range(at: 1).location != NSNotFound ? ns.substring(with: m.range(at: 1)) : nil
    }
}

private func ytFirst(_ patterns: [String], _ text: String, ci: Bool = false) -> String? {
    for p in patterns {
        if let g = ytRx(p, text, ci: ci), g.count > 1 { return g[1] }
    }
    return nil
}

private func ytUnescape(_ s: String) -> String {
    var t = s
    for (a, b) in [("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">")] {
        t = t.replacingOccurrences(of: a, with: b)
    }
    return t
}

private func ytClean(_ s: String?) -> String {
    guard let s, !s.isEmpty else { return "Belirtilmedi / Bulunamadı" }
    var t = ytUnescape(s)
    t = t.replacingOccurrences(of: "\\n", with: " ").replacingOccurrences(of: "\\r", with: " ")
    t = t.replacingOccurrences(of: "\n", with: " ")
    t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    return t.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func ytFind(_ data: Any?, _ key: String, depth: Int = 0) -> [Any] {
    guard let data, depth <= 25 else { return [] }
    var out: [Any] = []
    if let d = data as? [String: Any] {
        for (k, v) in d {
            if k == key { out.append(v) }
            out += ytFind(v, key, depth: depth + 1)
        }
    } else if let a = data as? [Any] {
        for i in a { out += ytFind(i, key, depth: depth + 1) }
    }
    return out
}

private func ytFindAny(_ data: Any?, _ keys: [String]) -> [Any] {
    keys.flatMap { ytFind(data, $0) }
}

private func ytJSONString(_ obj: Any) -> String {
    guard JSONSerialization.isValidJSONObject(obj),
          let d = try? JSONSerialization.data(withJSONObject: obj),
          let s = String(data: d, encoding: .utf8) else { return String(describing: obj) }
    return s
}

private func ytText(_ v: Any?) -> String? {
    if let s = v as? String { return s }
    guard let d = v as? [String: Any] else { return nil }
    if let s = d["simpleText"] as? String, !s.isEmpty { return s }
    if let runs = d["runs"] as? [[String: Any]] {
        let j = runs.compactMap { $0["text"] as? String }.joined()
        if !j.isEmpty { return j }
    }
    if let acc = (d["accessibility"] as? [String: Any])?["accessibilityData"] as? [String: Any],
       let l = acc["label"] as? String { return l }
    if let c = d["content"] as? String, !c.isEmpty { return c }
    return nil
}

private func ytHasDigit(_ s: String) -> Bool { s.contains { $0.isNumber } }

private func ytInitialData(_ html: String) -> Any? {
    let patterns = [#"(?:var\s+ytInitialData|window\["ytInitialData"\])\s*=\s*"#, #"ytInitialData\s*=\s*"#]
    let ns = html as NSString
    for p in patterns {
        guard let re = try? NSRegularExpression(pattern: p),
              let m = re.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)) else { continue }
        let rest = ns.substring(from: m.range.location + m.range.length)
        let bytes = Array(rest.utf8)
        guard bytes.first == UInt8(ascii: "{") else { continue }
        var depth = 0, inStr = false, esc = false
        for (i, b) in bytes.enumerated() {
            if inStr {
                if esc { esc = false }
                else if b == UInt8(ascii: "\\") { esc = true }
                else if b == UInt8(ascii: "\"") { inStr = false }
            } else if b == UInt8(ascii: "\"") { inStr = true }
            else if b == UInt8(ascii: "{") { depth += 1 }
            else if b == UInt8(ascii: "}") {
                depth -= 1
                if depth == 0 {
                    return try? JSONSerialization.jsonObject(with: Data(bytes[0...i]))
                }
            }
        }
    }
    return nil
}

private func ytFormat(_ raw: String?, fallback: String) -> String {
    guard let raw, !raw.isEmpty else { return fallback }
    if let n = Int(raw) {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: n)) ?? raw
    }
    return ytClean(raw)
}

// MARK: - Servis

enum YTError: LocalizedError {
    case empty, unreachable
    var errorDescription: String? {
        switch self {
        case .empty: return "Kullanıcı adı boş bırakılamaz."
        case .unreachable: return "Kanala erişilemedi."
        }
    }
}

struct YouTubeOSINT {
    private let session: URLSession
    private static let agents = [
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36",
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/127.0.0.0 Safari/537.36",
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
    ]
    private static let cookies = "GPS=1; YSC=1; PREF=tz=UTC&hl=en; SOCS=CAI; CONSENT=YES+cb"

    init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpShouldSetCookies = false
        cfg.timeoutIntervalForRequest = 12
        session = URLSession(configuration: cfg)
    }

    private func fetch(_ urlString: String) async -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.setValue(Self.agents.randomElement(), forHTTPHeaderField: "User-Agent")
        req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        req.setValue(Self.cookies, forHTTPHeaderField: "Cookie")
        req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        guard let (data, _) = try? await session.data(for: req) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    private func fetchAbout(channelId: String, apiKey: String) async -> Any? {
        guard let url = URL(string: "https://www.youtube.com/youtubei/v1/browse?key=\(apiKey)") else { return nil }
        let payload: [String: Any] = [
            "context": ["client": ["clientName": "WEB", "clientVersion": "2.20240101.00.00", "hl": "en", "gl": "US"]],
            "browseId": channelId,
            "params": "EglhYm91dCUA"
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(Self.agents.randomElement(), forHTTPHeaderField: "User-Agent")
        req.setValue(Self.cookies, forHTTPHeaderField: "Cookie")
        req.timeoutInterval = 8
        guard let (data, _) = try? await session.data(for: req) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    // MARK: Videolar

    private func commentCount(_ vJSON: Any?, _ vHTML: String) -> String {
        for panel in ytFind(vJSON, "engagementPanelSectionListRenderer") {
            let s = ytJSONString(panel)
            guard s.lowercased().contains("comment") else { continue }
            if let c = ytFirst([#""count":\{"simpleText":"(.*?)"\}"#], s)
                ?? ytFirst([#""label":"([0-9.,KMB]+\s+(?:comments|yorum))"#], s, ci: true) { return c }
        }
        if let c = ytFirst([
            #""commentCount":\{"simpleText":"(.*?)"\}"#,
            #""totalComments":(\d+)"#,
            #""commentCount":"(\d+)""#,
            #"([0-9.,KMB]+)\s+Yorum"#
        ], vHTML, ci: true) { return c }
        return "Açık (Detay Veri Çekildi)"
    }

    private func recentVideos(channelId: String, count: Int, context: String) async -> [[(String, String)]] {
        guard channelId != "Bulunamadı" else { return [] }
        var ids: [String] = []
        func add(_ id: String?) { if let id, !id.isEmpty, !ids.contains(id) { ids.append(id) } }

        if let yt = ytInitialData(context) {
            var items = ytFind(yt, "gridVideoRenderer")
            if items.isEmpty { items = ytFind(yt, "videoRenderer") }
            if items.isEmpty { items = ytFind(yt, "richItemRenderer") }
            for item in items {
                guard let d = item as? [String: Any] else { continue }
                let obj = ((d["content"] as? [String: Any])?["videoRenderer"] as? [String: Any]) ?? d
                add(obj["videoId"] as? String)
                if ids.count >= count { break }
            }
        }
        if ids.count < count {
            for id in ytRxAll(#""videoId":"([a-zA-Z0-9_-]{11})""#, context) {
                add(id); if ids.count >= count { break }
            }
        }
        if ids.count < count, let rss = await fetch("https://www.youtube.com/feeds/videos.xml?channel_id=\(channelId)") {
            for id in ytRxAll(#"<yt:videoId>(.*?)</yt:videoId>"#, rss) {
                add(id); if ids.count >= count { break }
            }
        }

        var result: [[(String, String)]] = []
        for (idx, id) in ids.prefix(count).enumerated() {
            let url = "https://www.youtube.com/watch?v=\(id)"
            guard let h = await fetch(url) else { continue }
            let vj = ytInitialData(h)

            let title = ytFirst([#"<meta property="og:title" content="(.*?)">"#,
                                 #""title":\{"runs":\[\{"text":"(.*?)"\}"#,
                                 #""title":"(.*?)""#], h)
            let views = ytFirst([#""viewCount":"(\d+)""#, #""viewCountText":\{"simpleText":"(.*?)"\}"#], h)
            let likes = ytFirst([#""likeCount":"(\d+)""#, #""label":"([0-9.,KMB]+\s+likes?)""#], h)
            let category = ytFirst([#""category":"(.*?)""#, #""genre":"(.*?)""#], h)
            let tags = ytRxAll(#"<meta property="og:video:tag" content="(.*?)">"#, h).prefix(7).map { ytClean($0) }
            let family = ytFirst([#""isFamilySafe":(true|false)"#], h) == "true"
            let unlisted = ytFirst([#""isUnlisted":(true|false)"#], h) == "true"
            let captions = (h.contains("captionTracks") || h.contains("hasClosedCaptions\":true"))
                ? "Evet (Alt Yazı Mevcut)" : "Hayır / Otomatik"

            var duration = "Belirtilmedi"
            var sec = 0
            if let d = ytFirst([#""lengthSeconds":"(\d+)""#], h), let s = Int(d) {
                sec = s
                duration = "\(s / 60) dk \(s % 60) sn (\(s) saniye)"
            }
            let isShort = sec > 0 && sec <= 60 && (h.contains("/shorts/") || h.contains("\"isShorts\":true"))
            let cc = ytFirst([#""useCreativeCommons":(true|false)"#], h) == "true"

            result.append([
                ("index", "\(idx + 1)"),
                ("id", id),
                ("title", ytClean(title ?? "Bulunamadı")),
                ("views", ytFormat(views, fallback: "Bulunamadı")),
                ("likes", ytFormat(likes, fallback: "Gizli / Bulunamadı")),
                ("comments", ytClean(commentCount(vj, h))),
                ("duration", duration),
                ("category", ytClean(category ?? "Gaming")),
                ("tags", tags.isEmpty ? "Video Anahtar Kelimesi Yok" : tags.joined(separator: ", ")),
                ("captions", captions),
                ("shorts", isShort ? "Evet (Shorts Formatı)" : "Hayır (Uzun Video)"),
                ("license", cc ? "Creative Commons (Atıf)" : "Standart YouTube Lisansı"),
                ("family", family ? "Evet" : "Hayır"),
                ("unlisted", unlisted ? "Evet (Liste Dışı Video!)" : "Hayır (Herkese Açık)"),
                ("thumb", "https://img.youtube.com/vi/\(id)/maxresdefault.jpg")
            ])
        }
        return result
    }

    // MARK: Ana analiz

    func run(username raw: String) async throws -> [OSINTSection] {
        var username = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !username.isEmpty else { throw YTError.empty }
        username = username.replacingOccurrences(of: "@", with: "")
            .replacingOccurrences(of: "https://www.youtube.com/", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        let base = "https://www.youtube.com/@\(username)"
        var htmlOpt = await fetch("\(base)/about")
        if htmlOpt == nil { htmlOpt = await fetch(base) }
        guard let html = htmlOpt else { throw YTError.unreachable }
        let videosHTML = await fetch("\(base)/videos") ?? html

        let yt = ytInitialData(html)
        let apiKey = ytFirst([#""INNERTUBE_API_KEY":"(.*?)""#], html)

        var channelId = ytFirst([#""channelId":"(UC[a-zA-Z0-9_-]+)""#,
                                 #""externalId":"(UC[a-zA-Z0-9_-]+)""#,
                                 #"https://www\.youtube\.com/channel/(UC[a-zA-Z0-9_-]+)"#], html) ?? "Bulunamadı"
        if channelId == "Bulunamadı" {
            let c = ytFindAny(yt, ["channelId", "externalId"]).compactMap { $0 as? String }
            if let f = c.first, f.hasPrefix("UC") { channelId = f }
        }

        var api: Any?
        if channelId != "Bulunamadı", let apiKey { api = await fetchAbout(channelId: channelId, apiKey: apiKey) }
        let sources: [Any] = [yt, api].compactMap { $0 }

        let title = ytClean((ytFirst([#"<meta property="og:title" content="(.*?)">"#], html) ?? username)
            .replacingOccurrences(of: " - YouTube", with: ""))
        let kg = ytFirst([#""kgMid":"(.*?)""#, #""gmid":"(.*?)""#], html) ?? "Yok / Tespit Edilemedi"

        func validSub(_ t: String) -> Bool {
            let l = t.lowercased()
            guard ["subscriber", "abone"].contains(where: { l.contains($0) }) else { return false }
            let bad = ["video", "view", "görüntüleme", "izlenme", "like", "beğeni", "comment", "yorum"]
            if bad.contains(where: { l.contains($0) }) { return false }
            return ytHasDigit(t)
        }
        func parseSub(_ o: Any?) -> String? {
            guard let t = ytText(o), validSub(t) else { return nil }
            return ytClean(t)
        }
        var subCount = "Gizli / Bulunamadı"
        var found = false
        let headerKeys = ["c4TabbedHeaderRenderer", "pageHeaderRenderer", "channelHeaderRenderer", "aboutChannelViewModel"]
        for src in sources {
            for h in ytFindAny(src, headerKeys) {
                guard let d = h as? [String: Any] else { continue }
                if let o = d["subscriberCountText"] ?? d["subscriberCount"], let c = parseSub(o) {
                    subCount = c; found = true; break
                }
            }
            if found { break }
        }
        if !found {
            outer: for src in sources {
                for st in ytFind(src, "subscriberCountText") {
                    if let c = parseSub(st) { subCount = c; found = true; break outer }
                }
            }
        }
        if !found {
            let pats = [
                #""subscriberCountText":\{"accessibility":\{"accessibilityData":\{"label":"([^"]*?(?:subscriber|abone)[^"]*?)""#,
                #""subscriberCountText":\{"simpleText":"([^"]*?(?:subscriber|abone)[^"]*?)""#,
                #""subscriberCountText":\{"runs":\[\{"text":"([^"]*?)""#,
                #""subscriberCount":\{"simpleText":"([^"]*?(?:subscriber|abone)[^"]*?)""#
            ]
            for p in pats {
                if let m = ytRxAll(p, html).first(where: validSub) { subCount = ytClean(m); break }
            }
        }

        var viewCount = "Bulunamadı", videoCount = "Bulunamadı", joined = "Bulunamadı"
        for src in sources {
            for ab in ytFindAny(src, ["aboutChannelViewModel", "channelAboutFullMetadataRenderer"]) {
                guard let d = ab as? [String: Any] else { continue }
                if viewCount == "Bulunamadı", let t = ytText(d["viewCountText"]), ytHasDigit(t) { viewCount = ytClean(t) }
                if videoCount == "Bulunamadı", let t = ytText(d["videoCountText"]), ytHasDigit(t) { videoCount = ytClean(t) }
                if joined == "Bulunamadı", let t = ytText(d["joinedDateText"]), !t.isEmpty { joined = ytClean(t) }
            }
        }
        if videoCount == "Bulunamadı",
           let c = ytFirst([#""videoCountText":\{"runs":\[\{"text":"([0-9.,\s]+)""#,
                            #""videoCountText":\{"simpleText":"(.*?)""#], html), ytHasDigit(c) {
            videoCount = ytClean(c)
        }
        if joined == "Bulunamadı",
           let j = ytFirst([#"(Joined\s+[A-Za-z]+\s+\d{1,2},\s+\d{4})"#,
                            #"(\d{1,2}\s+[A-Za-z]+\s+\d{4}\s+tarihinde\s+katıldı)"#,
                            #""joinedDateText":\{"runs":\[\{"text":"(.*?)""#,
                            #""joinedDateText":\{"simpleText":"(.*?)""#,
                            #""joinedDateText":\{"content":"(.*?)""#], html, ci: true) {
            joined = ytClean(j)
        }

        var country = "Belirtilmemiş"
        for src in sources {
            if let m = ytFind(src, "channelMetadataRenderer").first as? [String: Any], let c = m["country"] as? String {
                country = ytClean(c); break
            }
            for ab in ytFind(src, "aboutChannelViewModel") {
                if let d = ab as? [String: Any], let c = d["country"] as? String { country = ytClean(c); break }
            }
            if country != "Belirtilmemiş" { break }
        }

        var keywords = "Gizli / Etiket Bulunmuyor"
        if let m = ytFindAny(yt, ["channelMetadataRenderer", "microformatDataRenderer"]).first as? [String: Any],
           let kw = m["keywords"] as? String { keywords = ytClean(kw) }

        var verified = "Hayır / Standart"
        let headers = ytFindAny(yt, ["c4TabbedHeaderRenderer", "pageHeaderRenderer", "channelHeaderRenderer"])
        if headers.contains(where: {
            let s = ytJSONString($0)
            return s.contains("BADGE_STYLE_TYPE_VERIFIED") || s.contains("OFFICIAL_ARTIST_BADGE")
        }) { verified = "Evet (Doğrulanmış Rozetli)" }

        var monetized = "Tespit Edilemedi"
        if let m = ytFind(yt, "channelMetadataRenderer").first as? [String: Any],
           m["isFamilySafe"] != nil, String(describing: m).contains("isMainPage") {
            monetized = "Muhtemel Aktif (Kamuya Açık Ticari Profil)"
        }
        if monetized == "Tespit Edilemedi", html.contains("yt_ad"),
           html.lowercased().contains("commerce") || html.lowercased().contains("sponsor") {
            monetized = "Muhtemel Aktif (Sponsor / Commerce Bileşenleri Var)"
        }

        var avatar = "Bulunamadı"
        if let m = ytFind(yt, "channelMetadataRenderer").first as? [String: Any],
           let th = (m["avatar"] as? [String: Any])?["thumbnails"] as? [[String: Any]],
           let u = th.last?["url"] as? String {
            avatar = u.replacingOccurrences(of: #"=s\d+.*"#, with: "=s2080-c-k-c0x00ffffff-no-rj", options: .regularExpression)
        }
        if avatar == "Bulunamadı", let a = ytFirst([#"<meta property="og:image" content="(.*?)">"#], html) {
            avatar = a.replacingOccurrences(of: #"=s\d+.*"#, with: "=s2080-c-k-c0x00ffffff-no-rj", options: .regularExpression)
        }

        var banner = "Bulunamadı"
        var bannerURL: String?
        for src in sources {
            for obj in ytFindAny(src, ["channelBannerImageRenderer", "imageBannerViewModel", "banner", "mobileBanner"]) {
                if let s = obj as? String, s.hasPrefix("http") { bannerURL = s; break }
                let urls = ytFind(obj, "url").compactMap { $0 as? String }.filter { $0.hasPrefix("http") }
                if let u = urls.last { bannerURL = u; break }
            }
            if bannerURL != nil { break }
        }
        if bannerURL == nil {
            for p in [#""banner":\{"thumbnails":\[(.*?)\]\}"#,
                      #""imageBannerViewModel":\{"image":\{"sources":\[(.*?)\]\}"#,
                      #""channelBannerImageRenderer":\{"image":\{"thumbnails":\[(.*?)\]\}"#] {
                if let seg = ytFirst([p], html) {
                    bannerURL = ytRxAll(#""url":"(https?://[^"]+)""#, seg).last
                    if bannerURL != nil { break }
                }
            }
        }
        if let b = bannerURL {
            banner = b.replacingOccurrences(of: #"=w\d+-h\d+.*"#, with: "=w2120-h351-no-nd-rj", options: .regularExpression)
        }

        var bio = "Bio Bulunmuyor"
        for src in sources {
            if let m = ytFind(src, "channelMetadataRenderer").first as? [String: Any],
               let d = m["description"] as? String, !d.trimmingCharacters(in: .whitespaces).isEmpty {
                bio = ytClean(d); break
            }
            for ab in ytFindAny(src, ["aboutChannelViewModel", "channelAboutFullMetadataRenderer"]) {
                if let d = ab as? [String: Any], let t = ytText(d["description"]),
                   !t.trimmingCharacters(in: .whitespaces).isEmpty { bio = ytClean(t); break }
            }
            if bio != "Bio Bulunmuyor" { break }
        }
        if bio == "Bio Bulunmuyor", let b = ytFirst([#"<meta property="og:description" content="(.*?)">"#], html),
           !b.trimmingCharacters(in: .whitespaces).isEmpty { bio = ytClean(b) }

        let tabs = ytJSONString(ytFind(yt, "tabRenderer") + ytFind(yt, "tabs")).lowercased()
        let shortsTab = (tabs.contains("shorts") || html.contains("/shorts")) ? "Evet (Shorts Yayınlanıyor)" : "Tespit Edilemedi"
        let liveTab = (tabs.contains("live") || html.contains("/streams")) ? "Evet (Canlı Yayın Geçmişi/Sekmesi Aktif)" : "Hayır / Pasif"
        let communityTab = (tabs.contains("community") || html.contains("/community")) ? "Evet (Topluluk Gönderileri Aktif)" : "Tespit Edilemedi"

        let rss = "https://www.youtube.com/feeds/videos.xml?channel_id=\(channelId)"

        var lang = "en-US"
        if let m = ytFind(yt, "channelMetadataRenderer").first as? [String: Any], let l = m["defaultLanguage"] as? String {
            lang = ytClean(l)
        } else if let l = ytFirst([#""defaultLanguage":"(.*?)""#], html) { lang = ytClean(l) }

        let familySafe = ytFirst([#""isFamilySafe":(true|false)"#], html) == "true"
            ? "Evet (Çocuklara / Aileye Uygun)" : "Standart / Yaş Kısıtlı Olabilir"
        let adsense = ytRx(#"pub-\d{16}"#, html)?.first ?? "Gizli / Bulunamadı"
        let gtm = ytRx(#"(GTM-[A-Z0-9]+|UA-\d+-\d+|G-[A-Z0-9]{4,12})"#, html)?.first ?? "Tespit Edilemedi"
        let email = ytRx(#"[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}"#, bio)?.first
            ?? "Açıklamada Doğrudan E-Posta Bulunmuyor"

        let videos = await recentVideos(channelId: channelId, count: 3, context: videosHTML)

        var out: [OSINTSection] = [
            OSINTSection(title: "1. KANAL BİLGİLERİ", rows: [
                ("Channel Name", title), ("Channel Handle", "@\(username)"), ("Channel ID", channelId),
                ("HTTPS Canonical URL", base), ("Google Knowledge Graph", kg), ("Verified Badge", verified),
                ("Monetization Indicator", monetized), ("Subscribers Count", subCount),
                ("Total Channel Views", viewCount), ("Total Uploaded Videos", videoCount),
                ("Channel Creation Date", joined), ("Country / Region", country),
                ("Channel SEO Keywords", keywords), ("Avatar Ultra-HD (2080p)", avatar),
                ("Banner Ultra-HD (2080p)", banner), ("Full Bio / Description", bio),
                ("RSS Feed Vector", rss), ("Shorts Tab State", shortsTab),
                ("Live Stream Active State", liveTab), ("Community Tab State", communityTab),
                ("Default Channel Language", lang), ("Family Safe Rating", familySafe),
                ("Google AdSense Pub ID", adsense), ("Analytics Tracking Code", gtm),
                ("Bio Extracted Contact Email", email)
            ])
        ]

        for v in videos {
            let d = Dictionary(uniqueKeysWithValues: v)
            out.append(OSINTSection(title: "2. VİDEO #\(d["index"] ?? "")", rows: [
                ("Video ID", d["id"] ?? ""), ("Video Title", d["title"] ?? ""),
                ("Real-Time Views", d["views"] ?? ""), ("Real-Time Likes", d["likes"] ?? ""),
                ("Total Comments", d["comments"] ?? ""), ("Video Duration", d["duration"] ?? ""),
                ("Video Category", d["category"] ?? ""), ("Video Tags", d["tags"] ?? ""),
                ("Subtitle / Captions", d["captions"] ?? ""), ("Shorts Format", d["shorts"] ?? ""),
                ("Content License", d["license"] ?? ""), ("Family Safe Flag", d["family"] ?? ""),
                ("Unlisted", d["unlisted"] ?? ""), ("HD Thumbnail URL", d["thumb"] ?? "")
            ]))
        }

        let lens: String
        if avatar.hasPrefix("http"),
           let enc = avatar.addingPercentEncoding(withAllowedCharacters: .alphanumerics) {
            lens = "https://lens.google.com/uploadbyurl?url=\(enc)"
        } else { lens = "Görsel Bulunamadı" }

        out.append(OSINTSection(title: "3. OSINT PIVOT NOKTALARI", rows: [
            ("RSS Feed", rss),
            ("Subtitle Database", "https://filmot.com/channel/\(channelId)"),
            ("SocialBlade Analytics", "https://socialblade.com/youtube/channel/\(channelId)"),
            ("Playboard OSINT", "https://playboard.co/en/channel/\(channelId)"),
            ("Reverse Avatar Image", lens),
            ("Target Google Dork", "site:youtube.com \"\(username)\" OR \"\(title)\"")
        ]))
        return out
    }
}
