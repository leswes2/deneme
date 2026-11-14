import SwiftUI

// MARK: - Yardımcılar

private func rbStr(_ v: Any?) -> String? {
    if let s = v as? String { return s }
    if let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.stringValue }
    return nil
}

private func rbInt(_ v: Any?) -> Int? {
    guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
    return n.intValue
}

private func rbBool(_ v: Any?) -> Bool? {
    guard let n = v as? NSNumber, CFGetTypeID(n) == CFBooleanGetTypeID() else { return nil }
    return n.boolValue
}

private func rbList(_ obj: Any?, key: String = "data") -> [[String: Any]] {
    ((obj as? [String: Any])?[key] as? [[String: Any]]) ?? []
}

private let rbAylar = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
                       "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]

private func rbDate(_ s: String?) -> String {
    guard let s = s, !s.isEmpty, !["N/A", "None", "Gizli / Bilinmiyor"].contains(s) else { return "Gizli / Bilinmiyor" }
    let a = ISO8601DateFormatter()
    a.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let b = ISO8601DateFormatter()
    b.formatOptions = [.withInternetDateTime]
    guard let d = a.date(from: s) ?? b.date(from: s) else { return s }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: d)
    func p(_ v: Int?) -> String { String(format: "%02d", v ?? 0) }
    let ay = rbAylar[((c.month ?? 1) - 1) % 12]
    return "\(c.year ?? 0), \(ay), \(p(c.day)) Gün - Saat: \(p(c.hour)):\(p(c.minute)):\(p(c.second))"
}

private func rbTrunc(_ s: String?, _ n: Int) -> String {
    guard let s = s, !s.isEmpty else { return "Yok" }
    let one = s.replacingOccurrences(of: "\n", with: " ")
    return one.count > n ? String(one.prefix(n)) + "…" : one
}

private func rbNone(_ s: String) -> String {
    return ["None", "Yok", "N/A", ""].contains(s) ? "Yok" : s
}

// MARK: - Modeller

struct RBGroup {
    var name: String
    var id: String
    var role: String
    var rank: String
    var members: String
    var owner = "Bilinmiyor"
    var desc = "Yok"
}

struct RBGame {
    var name: String
    var id: String
    var passes: [(String, String)]
}

enum RBError: LocalizedError {
    case empty, notFound(String), network
    var errorDescription: String? {
        switch self {
        case .empty: return "Kullanıcı adı boş bırakılamaz."
        case .notFound(let u): return "'\(u)' adlı kullanıcı bulunamadı."
        case .network: return "Roblox API'ye ulaşılamadı. İnternet bağlantını kontrol et."
        }
    }
}

// MARK: - Servis

final class RobloxOSINT {
    private let session: URLSession
    private let lock = NSLock()
    private var log: [(String, Int)] = []

    init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 10
        session = URLSession(configuration: cfg)
    }

    private func record(_ label: String, _ code: Int) {
        lock.lock()
        log.append((label, code))
        lock.unlock()
    }

    /// GET/POST + JSON çözümleme. 429 gelirse bir kez bekleyip yeniden dener.
    private func call(_ label: String?, _ urlString: String, post: [String: Any]? = nil,
                      timeout: TimeInterval = 8) async -> (Int, Any?) {
        guard let url = URL(string: urlString) else { return (0, nil) }
        for attempt in 0..<2 {
            var req = URLRequest(url: url)
            req.timeoutInterval = timeout
            req.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                         forHTTPHeaderField: "User-Agent")
            req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
            if let body = post {
                req.httpMethod = "POST"
                req.httpBody = try? JSONSerialization.data(withJSONObject: body)
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
            guard let result = try? await session.data(for: req) else {
                if let l = label { record(l, 0) }
                return (0, nil)
            }
            let data = result.0
            let code = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
            if code == 429 && attempt == 0 {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                continue
            }
            if let l = label { record(l, code) }
            return (code, try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]))
        }
        return (0, nil)
    }

    // MARK: Parçalar

    private func social(_ uid: Int) async -> (Int, Int, Int) {
        async let a = call("Takipçi sayısı", "https://friends.roblox.com/v1/users/\(uid)/followers/count")
        async let b = call("Takip edilen sayısı", "https://friends.roblox.com/v1/users/\(uid)/followings/count")
        async let c = call("Arkadaş sayısı", "https://friends.roblox.com/v1/users/\(uid)/friends/count")
        let (r1, r2, r3) = await (a, b, c)
        func n(_ r: (Int, Any?)) -> Int {
            return r.0 == 200 ? (rbInt((r.1 as? [String: Any])?["count"]) ?? 0) : 0
        }
        return (n(r1), n(r2), n(r3))
    }

    private func presence(_ uid: Int) async -> (String, String?, String, String, String) {
        let (code, obj) = await call("Canlı durum (presence)", "https://presence.roblox.com/v1/presence/users",
                                     post: ["userIds": [uid]])
        guard code == 200, let p = rbList(obj, key: "userPresences").first else {
            let why = (code == 401 || code == 403) ? "Bilinmiyor (API giriş gerektiriyor)" : "Bilinmiyor"
            return (why, nil, "Website", "Yok", "Yok")
        }
        let types: [Int: String] = [0: "Çevrimdışı (Offline)", 1: "Çevrimiçi (Online)",
                                    2: "Oyunda (In Game)", 3: "Studio'da (In Studio)"]
        let type = types[rbInt(p["userPresenceType"]) ?? -1] ?? "Bilinmiyor"
        return (type, p["lastOnline"] as? String, (p["lastLocation"] as? String) ?? "Website",
                rbStr(p["placeId"]) ?? "Yok", rbStr(p["universeId"]) ?? "Yok")
    }

    private func pastNames(_ uid: Int) async -> [String] {
        let (c, o) = await call("Geçmiş kullanıcı adları",
                                "https://users.roblox.com/v1/users/\(uid)/username-history?limit=100")
        return c == 200 ? rbList(o).compactMap { $0["name"] as? String } : []
    }

    private func friendsList(_ uid: Int) async -> [[String: Any]] {
        let (c, o) = await call("Arkadaş listesi", "https://friends.roblox.com/v1/users/\(uid)/friends")
        return c == 200 ? rbList(o) : []
    }

    private func groups(_ uid: Int) async -> [RBGroup] {
        let (c, o) = await call("Gruplar & roller", "https://groups.roblox.com/v1/users/\(uid)/groups/roles")
        guard c == 200 else { return [] }
        var result: [RBGroup] = []
        for item in rbList(o) {
            let g = item["group"] as? [String: Any] ?? [:]
            let r = item["role"] as? [String: Any] ?? [:]
            result.append(RBGroup(name: rbStr(g["name"]) ?? "Bilinmiyor",
                                  id: rbStr(g["id"]) ?? "N/A",
                                  role: rbStr(r["name"]) ?? "N/A",
                                  rank: rbStr(r["rank"]) ?? "N/A",
                                  members: rbStr(g["memberCount"]) ?? "Bilinmiyor"))
        }
        // Sahip ve açıklama için ayrıntıları paralel çek (ilk 20 grup)
        let firstTwenty = Array(result.enumerated().prefix(20))
        await withTaskGroup(of: (Int, String, String).self) { tg in
            for (i, g) in firstTwenty {
                let gid = g.id
                tg.addTask {
                    let (code, obj) = await self.call(nil, "https://groups.roblox.com/v1/groups/\(gid)", timeout: 5)
                    guard code == 200, let d = obj as? [String: Any] else { return (i, "Bilinmiyor", "Yok") }
                    let owner = d["owner"] as? [String: Any]
                    let name = (owner?["username"] as? String) ?? (owner?["displayName"] as? String) ?? "Bilinmiyor"
                    return (i, name, (d["description"] as? String) ?? "Yok")
                }
            }
            for await (i, owner, desc) in tg {
                result[i].owner = owner
                result[i].desc = desc
            }
        }
        return result
    }

    private func primaryGroup(_ uid: Int) async -> (String, String, String, String)? {
        let (c, o) = await call("Ana grup", "https://groups.roblox.com/v1/users/\(uid)/groups/primary/role")
        guard c == 200, let d = o as? [String: Any], let g = d["group"] as? [String: Any] else { return nil }
        let r = d["role"] as? [String: Any] ?? [:]
        return (rbStr(g["name"]) ?? "Yok", rbStr(g["id"]) ?? "N/A", rbStr(r["name"]) ?? "N/A", rbStr(r["rank"]) ?? "N/A")
    }

    /// Rozetler: sayfalama + ödül tarihi için ayrı uç nokta
    private func badges(_ uid: Int) async -> (String, [(String, String)], String?) {
        var all: [[String: Any]] = []
        var cursor = ""
        var more = false
        for page in 0..<5 {
            let (c, o) = await call(page == 0 ? "Rozetler" : nil,
                                    "https://badges.roblox.com/v1/users/\(uid)/badges?limit=100&sortOrder=Desc&cursor=\(cursor)")
            guard c == 200 else { break }
            all += rbList(o)
            cursor = ((o as? [String: Any])?["nextPageCursor"] as? String) ?? ""
            if cursor.isEmpty { break }
            if page == 4 { more = true }
        }
        let total = all.isEmpty ? "0" : (more ? "\(all.count)+" : "\(all.count)")
        var recent: [(String, String)] = []
        for b in all.prefix(10) {
            recent.append((rbStr(b["name"]) ?? "Bilinmeyen Rozet", rbStr(b["id"]) ?? "N/A"))
        }

        var lastDate: String? = nil
        if let firstId = rbStr(all.first?["id"]) {
            let (c, o) = await call(nil, "https://badges.roblox.com/v1/users/\(uid)/badges/awarded-dates?badgeIds=\(firstId)")
            if c == 200 { lastDate = rbList(o).first?["awardedDate"] as? String }
        }
        return (total, recent, lastDate)
    }

    private func gamePasses(_ universeId: String) async -> [(String, String)] {
        let endpoints = [
            "https://games.roblox.com/v1/games/\(universeId)/game-passes?limit=100&sortOrder=Asc",
            "https://apis.roblox.com/game-passes/v1/universes/\(universeId)/game-passes?passView=Full&pageSize=100"
        ]
        for url in endpoints {
            let (code, obj) = await call(nil, url, timeout: 5)
            guard code == 200 else { continue }
            var list = rbList(obj)
            if list.isEmpty { list = rbList(obj, key: "gamePasses") }
            if list.isEmpty { continue }
            var res: [(String, String)] = []
            for gp in list {
                let info = gp["priceInformation"] as? [String: Any]
                let price = rbInt(gp["price"]) ?? rbInt(info?["defaultPriceInRobux"])
                let priceText = price != nil ? "\(price!) R$" : "Satışta değil / Bilinmiyor"
                res.append((rbStr(gp["name"]) ?? "Bilinmeyen Item", priceText))
            }
            return res
        }
        return []
    }

    private func games(_ uid: Int) async -> [RBGame] {
        let (c, o) = await call("Geliştirilen oyunlar", "https://games.roblox.com/v2/users/\(uid)/games?limit=50&sortOrder=Asc")
        guard c == 200 else { return [] }
        var result: [RBGame] = []
        for g in rbList(o) {
            result.append(RBGame(name: rbStr(g["name"]) ?? "Bilinmeyen Oyun", id: rbStr(g["id"]) ?? "", passes: []))
        }
        let snapshot = Array(result.enumerated())
        await withTaskGroup(of: (Int, [(String, String)]).self) { tg in
            for (i, g) in snapshot where !g.id.isEmpty {
                let gid = g.id
                tg.addTask { return (i, await self.gamePasses(gid)) }
            }
            for await (i, p) in tg { result[i].passes = p }
        }
        return result
    }

    private func favorites(_ uid: Int) async -> [(String, String, String)] {
        let (c, o) = await call("Favori oyunlar", "https://games.roblox.com/v2/users/\(uid)/favorite/games?sortOrder=Asc&limit=10")
        var out: [(String, String, String)] = []
        if c == 200 {
            for g in rbList(o) {
                out.append((rbStr(g["name"]) ?? "Bilinmeyen Oyun", rbStr(g["id"]) ?? "N/A",
                            rbStr(g["placeVisits"]) ?? "Bilinmiyor"))
            }
        }
        if out.isEmpty {
            // Yedek: son rozetlerin verildiği oyunlar
            let (bc, bo) = await call(nil, "https://badges.roblox.com/v1/users/\(uid)/badges?limit=10&sortOrder=Desc")
            if bc == 200 {
                var seen = Set<String>()
                for b in rbList(bo) {
                    guard let u = b["awardingUniverse"] as? [String: Any],
                          let n = u["name"] as? String,
                          seen.insert(n).inserted else { continue }
                    out.append((n, rbStr(u["id"]) ?? "N/A", "Aktivite Bazlı"))
                }
            }
        }
        return out
    }

    private func collectibles(_ uid: Int) async -> (Int, Int, String) {
        var count = 0
        var rap = 0
        var cursor = ""
        for page in 0..<5 {
            let (c, o) = await call(page == 0 ? "Envanter & RAP" : nil,
                                    "https://inventory.roblox.com/v1/users/\(uid)/assets/collectibles?limit=100&sortOrder=Asc&cursor=\(cursor)")
            if c == 403 { return (0, 0, "Gizli (Private)") }
            guard c == 200 else {
                return page == 0 ? (0, 0, "Gizli (Private) / Erişilemiyor") : (count, rap, "Açık (Public)")
            }
            let items = rbList(o)
            count += items.count
            for it in items { rap += rbInt(it["recentAveragePrice"]) ?? 0 }
            cursor = ((o as? [String: Any])?["nextPageCursor"] as? String) ?? ""
            if cursor.isEmpty { break }
        }
        return (count, rap, "Açık (Public)")
    }

    private func premium(_ uid: Int) async -> String {
        let (c, o) = await call("Üyelik / Premium", "https://premiumfeatures.roblox.com/v1/users/\(uid)/validate-membership")
        if c == 200, let b = rbBool(o) { return b ? "Premium Üye" : "Standart Üye" }
        return "Bilinmiyor (API giriş gerektiriyor)"
    }

    private func avatar(_ uid: Int) async -> ([(String, String, String)], [String: Any], String) {
        let (c, o) = await call("Avatar & aksesuarlar", "https://avatar.roblox.com/v1/users/\(uid)/avatar")
        guard c == 200, let d = o as? [String: Any] else { return ([], [:], "N/A") }
        let raw = (d["assets"] as? [[String: Any]]) ?? []
        var items: [(String, String, String)] = []
        for a in raw {
            let t = (a["assetType"] as? [String: Any])?["name"] as? String ?? "Aksesuar / Şapka"
            items.append((t, (a["name"] as? String) ?? "", rbStr(a["id"]) ?? "N/A"))
        }
        // İsmi eksik olanları paralel tamamla
        let snapshot = Array(items.enumerated())
        await withTaskGroup(of: (Int, String).self) { tg in
            for (i, it) in snapshot where it.1.isEmpty && it.2 != "N/A" {
                let aid = it.2
                tg.addTask {
                    let (code, obj) = await self.call(nil, "https://economy.roblox.com/v2/assets/\(aid)/details", timeout: 4)
                    let nm = (obj as? [String: Any])?["Name"] as? String ?? ""
                    return (i, code == 200 ? nm : "")
                }
            }
            for await (i, n) in tg { items[i].1 = n }
        }
        var fixed: [(String, String, String)] = []
        for it in items {
            fixed.append((it.0, it.1.isEmpty ? "Bilinmeyen Eşya" : it.1, it.2))
        }
        return (fixed, (d["scales"] as? [String: Any]) ?? [:], (d["playerAvatarType"] as? String) ?? "N/A")
    }

    private func thumbFetch(_ uid: Int, _ kind: String, _ size: String) async -> String {
        let (c, o) = await call(nil, "https://thumbnails.roblox.com/v1/users/\(kind)?userIds=\(uid)&size=\(size)&format=Png&isCircular=false")
        guard c == 200, let first = rbList(o).first else { return "Yok" }
        if let u = first["imageUrl"] as? String, !u.isEmpty { return u }
        return "Yok (görsel durumu: \(first["state"] as? String ?? "bilinmiyor"))"
    }

    private func thumbs(_ uid: Int) async -> (String, String, String) {
        async let h = thumbFetch(uid, "avatar-headshot", "150x150")
        async let f = thumbFetch(uid, "avatar", "352x352")
        async let b = thumbFetch(uid, "avatar-bust", "150x150")
        return await (h, f, b)
    }

    // MARK: Ana akış

    func run(username raw: String) async throws -> [OSINTSection] {
        let username = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !username.isEmpty else { throw RBError.empty }

        let (code, obj) = await call("Kullanıcı adı çözümleme", "https://users.roblox.com/v1/usernames/users",
                                     post: ["usernames": [username], "excludeBannedUsers": false])
        if code == 0 { throw RBError.network }
        guard let uid = rbInt(rbList(obj).first?["id"]) else { throw RBError.notFound(username) }

        async let detailsT = call("Temel profil", "https://users.roblox.com/v1/users/\(uid)")
        async let socialT = social(uid)
        async let presenceT = presence(uid)
        async let namesT = pastNames(uid)
        async let friendsT = friendsList(uid)
        async let groupsT = groups(uid)
        async let primaryT = primaryGroup(uid)
        async let badgesT = badges(uid)
        async let gamesT = games(uid)
        async let favsT = favorites(uid)
        async let collT = collectibles(uid)
        async let premiumT = premium(uid)
        async let avatarT = avatar(uid)
        async let thumbsT = thumbs(uid)

        let details = (await detailsT).1 as? [String: Any] ?? [:]
        let (followers, following, friendsCount) = await socialT
        let (pType, lastOnline, lastLoc, placeId, universeId) = await presenceT
        let past = await namesT
        let friends = await friendsT
        let grps = await groupsT
        let primary = await primaryT
        let (badgeTotal, recentBadges, lastBadgeDate) = await badgesT
        let gms = await gamesT
        let favs = await favsT
        let (collCount, rap, invPrivacy) = await collT
        let premiumStatus = await premiumT
        let (assets, scales, avatarType) = await avatarT
        let (headshot, fullBody, bust) = await thumbsT

        // Hesap yaşı
        var ageDays = "N/A"
        var ageYears = "N/A"
        let created = details["created"] as? String
        if let c = created, c.count >= 10 {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(secondsFromGMT: 0)
            f.dateFormat = "yyyy-MM-dd"
            if let d = f.date(from: String(c.prefix(10))) {
                let days = Calendar.current.dateComponents([.day], from: d, to: Date()).day ?? 0
                ageDays = "\(days) Gün"
                ageYears = "\((Double(days) / 365.25 * 10).rounded() / 10) Yıl"
            }
        }

        func sc(_ k: String, _ def: String) -> String { return rbStr(scales[k]) ?? def }

        var out: [OSINTSection] = []

        // 1 — Kimlik
        let banned = rbBool(details["isBanned"]) == true ? "Banlı (Banned)" : "Aktif (Clean)"
        let verified = rbBool(details["hasVerifiedBadge"]) == true ? "Doğrulanmış (Mavi Tık)" : "Standart"
        let idRows: [(String, String)] = [
            ("[01] Sorgulanan İsim", username),
            ("[02] Kullanıcı Adı (Roblox)", (details["name"] as? String) ?? "N/A"),
            ("[03] Ekran Adı (Display)", (details["displayName"] as? String) ?? "N/A"),
            ("[04] User ID", String(uid)),
            ("[05] Kayıt Tarihi (UTC)", rbDate(created)),
            ("[06] Hesap Yaşı (Gün)", ageDays),
            ("[07] Hesap Yaşı (Yıl)", ageYears),
            ("[08] Ban Durumu", banned),
            ("[09] Onay Durumu", verified),
            ("[10] Abonelik / Premium", premiumStatus)
        ]
        out.append(OSINTSection(title: "1. KİMLİK & HESAP", rows: idRows))

        var pastRows: [(String, String)] = []
        for n in past { pastRows.append(("•", n)) }
        if pastRows.isEmpty { pastRows = [("Durum", "Kayıtlı geçmiş isim yok.")] }
        out.append(OSINTSection(title: "1. GEÇMİŞ KULLANICI ADLARI (\(past.count))", rows: pastRows))

        // 2 — Canlı durum
        let inGame = pType == "Oyunda (In Game)" ? "Evet" : "Hayır"
        let liveRows: [(String, String)] = [
            ("[11] Canlı Durum", pType),
            ("[12] Son Görülme Tarihi", rbDate(lastOnline)),
            ("[13] Son Rozet Zamanı", rbDate(lastBadgeDate)),
            ("[14] Anlık Oyun Konumu", lastLoc),
            ("[15] Aktif Place ID", rbNone(placeId)),
            ("[16] Aktif Universe ID", rbNone(universeId)),
            ("[17] Oyunda mı?", inGame)
        ]
        out.append(OSINTSection(title: "2. CANLI DURUM", rows: liveRows))

        // 3 — Sosyal & grup
        let socialRows: [(String, String)] = [
            ("[18] Takipçi Sayısı", String(followers)),
            ("[19] Takip Edilen Sayısı", String(following)),
            ("[20] Arkadaş Sayısı", String(friendsCount)),
            ("[21] Ana Grup Adı", primary?.0 ?? "Yok"),
            ("[22] Ana Grup ID", primary?.1 ?? "N/A"),
            ("[23] Ana Grup Rolü", primary?.2 ?? "N/A"),
            ("[24] Ana Grup Rankı", primary?.3 ?? "N/A"),
            ("[25] Toplam Grup Üyeliği", "\(grps.count) Adet")
        ]
        out.append(OSINTSection(title: "3. SOSYAL & GRUP", rows: socialRows))

        var friendRows: [(String, String)] = []
        for f in friends.prefix(10) {
            let fid = rbStr(f["id"]) ?? "?"
            let fdn = rbStr(f["displayName"]) ?? "?"
            friendRows.append((rbStr(f["name"]) ?? "?", "ID: \(fid) | Display: \(fdn)"))
        }
        if friendRows.isEmpty { friendRows = [("Durum", "Arkadaş listesi gizli veya boş.")] }
        out.append(OSINTSection(title: "3. ARKADAŞ LİSTESİ ÖNİZLEME (İlk \(min(10, friends.count)))", rows: friendRows))

        var groupRows: [(String, String)] = []
        for g in grps {
            let line1 = "ID: \(g.id)"
            let line2 = "Rol: \(g.role) (Rank: \(g.rank))"
            let line3 = "Üye: \(g.members) | Sahip: \(g.owner)"
            let line4 = "Açıklama: \(rbTrunc(g.desc, 80))"
            groupRows.append((g.name, [line1, line2, line3, line4].joined(separator: "\n")))
        }
        if groupRows.isEmpty { groupRows = [("Durum", "Üye olunan grup bulunamadı.")] }
        out.append(OSINTSection(title: "3. KATILINAN GRUPLAR (\(grps.count))", rows: groupRows))

        // 4 — Envanter & avatar
        let invRows: [(String, String)] = [
            ("[26] Envanter Gizliliği", invPrivacy),
            ("[27] Limitli Eşya Sayısı", String(collCount)),
            ("[28] Toplam RAP Değeri", "\(rap) R$"),
            ("[29] Avatar Tipi", avatarType),
            ("[30] Giyilen Aksesuar", "\(assets.count) Parça"),
            ("[31] Ölçek - Yükseklik", sc("height", "1.0")),
            ("[32] Ölçek - Genişlik", sc("width", "1.0")),
            ("[33] Ölçek - Kafa", sc("head", "1.0")),
            ("[34] Ölçek - Derinlik", sc("depth", "1.0")),
            ("[35] Ölçek - Oran", sc("proportion", "0.0")),
            ("[36] Ölçek - Gövde Tipi", sc("bodyType", "0.0")),
            ("[37] Kazanılan Rozetler", "\(badgeTotal) Rozet"),
            ("[38] Geliştirilen Oyunlar", "\(gms.count) Adet Mekan")
        ]
        out.append(OSINTSection(title: "4. ENVANTER & AVATAR", rows: invRows))

        var assetRows: [(String, String)] = []
        for a in assets { assetRows.append((a.0, "\(a.1) (Item ID: \(a.2))")) }
        if assetRows.isEmpty { assetRows = [("Durum", "Giyilen özel aksesuar bulunamadı.")] }
        out.append(OSINTSection(title: "4. GİYİLEN EŞYALAR (\(assets.count))", rows: assetRows))

        // 5 — Oyunlar & rozetler
        var favRows: [(String, String)] = []
        for f in favs { favRows.append((f.0, "Universe ID: \(f.1) | Ziyaret: \(f.2)")) }
        if favRows.isEmpty { favRows = [("Durum", "Favori veya son oynanan oyun bulunamadı (Gizli).")] }
        out.append(OSINTSection(title: "5. FAVORİ VE EN ÇOK OYNANAN OYUNLAR", rows: favRows))

        var badgeRows: [(String, String)] = []
        for b in recentBadges { badgeRows.append((b.0, "Rozet ID: \(b.1)")) }
        if badgeRows.isEmpty { badgeRows = [("Durum", "Kazanılmış rozet bulunamadı veya gizli.")] }
        out.append(OSINTSection(title: "5. SON ROZETLER (İlk 10)", rows: badgeRows))

        var gameRows: [(String, String)] = []
        for g in gms {
            gameRows.append((g.name, "Universe ID: \(g.id)"))
            if g.passes.isEmpty { gameRows.append(("  └ Gamepass", "Public gamepass / robuxlu item bulunamadı.")) }
            for p in g.passes { gameRows.append(("  └ \(p.0)", p.1)) }
        }
        if gameRows.isEmpty { gameRows = [("Durum", "Yayınlanmış kamuya açık oyun bulunamadı.")] }
        out.append(OSINTSection(title: "5. OLUŞTURULAN OYUNLAR & GAMEPASS (\(gms.count))", rows: gameRows))

        // 6 — Görsel medya
        var bio = "Yok"
        if let d = details["description"] as? String, !d.isEmpty { bio = d }
        let mediaRows: [(String, String)] = [
            ("[39] Headshot URL", headshot),
            ("[40] Full Avatar URL", fullBody),
            ("[41] Bust Image URL", bust),
            ("[42] Profil Biyografisi", bio)
        ]
        out.append(OSINTSection(title: "6. GÖRSEL MEDYA VE BİYOGRAFİ", rows: mediaRows))

        // 7 — API durumları
        lock.lock()
        let statuses = log.map { "\($0.0): HTTP \($0.1)" }.joined(separator: "\n")
        lock.unlock()
        out.append(OSINTSection(title: "7. API DURUMLARI", rows: [("Uç Noktalar", statuses)]))
        return out
    }
}
