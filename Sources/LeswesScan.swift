import SwiftUI

// Tespit kuralları WhatsMyName projesinden (WebBreacher/WhatsMyName, CC BY-SA 4.0) uyarlanmıştır.

let lwsBrand = "LeswesScan"
let lwsMaker = "leswes2"
let lwsCategories = ["Sosyal", "Medya", "Oyun", "Yazılım", "Diğer"]

// MARK: - Modeller

enum LWSState {
    case found, notFound, unknown
}

struct LWSSite {
    let name: String
    let category: String
    let url: String
    let eCode: Int      // profil varsa dönen HTTP kodu
    let e: String       // profil varsa sayfada geçen yazı ("" = herhangi)
    let mCode: Int      // profil yoksa dönen HTTP kodu (0 = fark etmez, sadece m yazısına bak)
    let m: String       // profil yoksa sayfada geçen yazı ("" = herhangi)
    let link: String?
    let post: String?
    let form: Bool
    let ff: Bool
    let bad: String

    init(_ name: String, _ category: String, _ url: String,
         _ eCode: Int, _ e: String, _ mCode: Int, _ m: String,
         link: String? = nil, post: String? = nil, form: Bool = false,
         ff: Bool = false, bad: String = "") {
        self.name = name
        self.category = category
        self.url = url
        self.eCode = eCode
        self.e = e
        self.mCode = mCode
        self.m = m
        self.link = link
        self.post = post
        self.form = form
        self.ff = ff
        self.bad = bad
    }

    /// Türkçe harf gibi karakterleri adres için güvenli hale getirir
    static func encode(_ s: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.insert(charactersIn: "#%[]")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    func apiURL(_ user: String) -> String {
        return url.replacingOccurrences(of: "{}", with: user)
    }

    func postBody(_ user: String) -> String? {
        guard let p = post else { return nil }
        return p.replacingOccurrences(of: "{}", with: user)
    }

    func profileURL(_ user: String) -> String {
        let raw = (link ?? url).replacingOccurrences(of: "{}", with: user)
        return LWSSite.encode(raw)
    }

    /// Adres bir API/JSON ucu gibi görünüyorsa true
    var isAPI: Bool {
        if post != nil { return true }
        let u = url.lowercased()
        let keys = ["/api", "api.", ".json", "xrpc", "oembed", "/v1/", "/v2/",
                    "graphql", "firebaseio", "validate", "autocomplete"]
        for k in keys {
            if u.contains(k) { return true }
        }
        return false
    }
}

struct LWSResult: Identifiable {
    let id = UUID()
    let name: String
    let category: String
    let state: LWSState
    let note: String
    let link: String
    // Profil verileri (bulunamazsa boş kalır)
    var uid: String = ""
    var handle: String = ""
    var display: String = ""
    var bio: String = ""
    var avatar: String = ""
    var followers: String = ""
    var created: String = ""
    var location: String = ""
    // Ek OSINT verileri
    var links: String = ""
    var email: String = ""
    var company: String = ""
    var extra: String = ""

    /// Dolu olan alanlar (başlık, değer)
    var details: [(String, String)] {
        var list: [(String, String)] = []
        if !uid.isEmpty { list.append(("UID / ID", uid)) }
        if !handle.isEmpty { list.append(("Kullanıcı adı", handle)) }
        if !display.isEmpty { list.append(("Görünen ad", display)) }
        if !bio.isEmpty { list.append(("Bio", bio)) }
        if !followers.isEmpty { list.append(("Takipçi", followers)) }
        if !created.isEmpty { list.append(("Kayıt tarihi", created)) }
        if !location.isEmpty { list.append(("Konum", location)) }
        if !email.isEmpty { list.append(("E-posta", email)) }
        if !company.isEmpty { list.append(("Şirket / Kurum", company)) }
        if !links.isEmpty { list.append(("Bağlantılı hesaplar", links)) }
        if !extra.isEmpty { list.append(("Ek bilgi", extra)) }
        if !avatar.isEmpty { list.append(("Avatar", avatar)) }
        return list
    }

    var hasDetails: Bool {
        return !details.isEmpty
    }
}

enum LWSError: LocalizedError {
    case empty, tooLong, invalid
    var errorDescription: String? {
        switch self {
        case .empty: return "Kullanıcı adı boş bırakılamaz."
        case .tooLong: return "Kullanıcı adı en fazla 30 karakter olabilir."
        case .invalid: return "Sadece harf, rakam, nokta, alt çizgi ve tire kullanılabilir."
        }
    }
}

// MARK: - Site listesi

private let lwsSosyal: [LWSSite] = [
    LWSSite("Instagram", "Sosyal", "https://www.instagram.com/{}/",
            200, "Posts - See Instagram photos and videos from", 200, "\"routePath\":null"),
    LWSSite("TikTok", "Sosyal", "https://www.tiktok.com/oembed?url=https://www.tiktok.com/@{}",
            200, "\"author_url\":", 400, "\"code\":400", link: "https://www.tiktok.com/@{}"),
    LWSSite("X (Twitter)", "Sosyal", "https://api.x.com/i/users/username_available.json?username={}",
            200, "\"reason\":\"taken\"", 200, "\"reason\":\"available\"", link: "https://x.com/{}"),
    LWSSite("Facebook", "Sosyal", "https://www.facebook.com/{}/",
            200, "__isProfile", 200, "<title>Facebook</title>"),
    LWSSite("Reddit", "Sosyal", "https://www.reddit.com/user/{}/",
            200, "aria-label=\"Profile information", 200, "Sorry, nobody on Reddit goes by that name."),
    LWSSite("Pinterest", "Sosyal", "https://www.pinterest.com/{}/",
            200, " - Profile | Pinterest", 301, "id=\"home-main-title"),
    LWSSite("Tumblr", "Sosyal", "https://www.tumblr.com/{}",
            200, "\"queryKey\":[\"user-info", 404, "\"status\":404", bad: "."),
    LWSSite("Snapchat", "Sosyal", "https://www.snapchat.com/@{}",
            200, "is on Snapchat!", 200, "NOT_FOUND"),
    LWSSite("Telegram", "Sosyal", "https://t.me/{}",
            200, "tgme_page_title", 200, "noindex, nofollow"),
    LWSSite("VK", "Sosyal", "https://vk.com/{}",
            200, "content=\"profile\"", 404, "404 Not Found", ff: true),
    LWSSite("Mastodon", "Sosyal", "https://mastodon.social/@{}",
            200, "profile:username", 404, "The page you are looking for isn't here."),
    LWSSite("Bluesky", "Sosyal",
            "https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor={}.bsky.social",
            200, "\"handle\":\"", 400, "\"message\":\"Profile not found\"",
            link: "https://bsky.app/profile/{}.bsky.social"),
    LWSSite("Threads", "Sosyal", "https://www.threads.com/@{}",
            200, "\"username\":", 302, "", bad: "."),
    LWSSite("Keybase", "Sosyal", "https://keybase.io/_/api/1.0/user/lookup.json?usernames={}",
            200, "\"id\":", 200, "\"them\":[null]", link: "https://keybase.io/{}"),
    LWSSite("Substack", "Sosyal", "https://substack.com/api/v1/user/{}/public_profile",
            200, "\"id\":", 404, "\"error\":\"profile not found\"", link: "https://substack.com/@{}"),
    LWSSite("Untappd", "Sosyal", "https://untappd.com/user/{}/",
            200, "class=\"cont user_profile\"", 404, "class=\"search_404\""),
    LWSSite("Product Hunt", "Sosyal", "https://www.producthunt.com/@{}",
            200, "s profile on Product Hunt", 404, "Product Hunt - All newest Products"),
    LWSSite("LiveJournal", "Sosyal", "https://{}.livejournal.com",
            200, "<link rel=\"canonical\" href=\"", 404, "<title>Unknown Journal", bad: "."),
    LWSSite("OK.ru", "Sosyal", "https://ok.ru/{}",
            200, "| OK", 404, "class=\"p404_t"),
    LWSSite("Mastodon (mstdn.social)", "Sosyal", "https://mstdn.social/@{}",
            200, "profile:username", 404, "The page you are looking for isn't here."),
    LWSSite("Mastodon (infosec.exchange)", "Sosyal", "https://infosec.exchange/@{}",
            200, "profile:username", 404, "The page you are looking for isn't here."),
    LWSSite("Lemmy (lemmy.world)", "Sosyal", "https://lemmy.world/api/v3/user?username={}",
            200, "\"person_view\"", 0, "couldnt_find", link: "https://lemmy.world/u/{}"),
    LWSSite("Tildes", "Sosyal", "https://tildes.net/user/{}",
            200, "", 404, ""),
    LWSSite("Farcaster", "Sosyal", "https://api.warpcast.com/v2/user-by-username?username={}",
            200, "\"fid\":", 404, "", link: "https://warpcast.com/{}"),
    LWSSite("9GAG", "Sosyal", "https://9gag.com/u/{}",
            200, "", 404, ""),
    LWSSite("Know Your Meme", "Sosyal", "https://knowyourmeme.com/users/{}",
            200, "", 404, ""),
    LWSSite("Habr", "Sosyal", "https://habr.com/en/users/{}/",
            200, "", 404, "")
]

private let lwsMedya: [LWSSite] = [
    LWSSite("YouTube", "Medya", "https://www.youtube.com/@{}",
            200, "canonicalBaseUrl", 404, "<title>404 Not Found</title>"),
    // Twitch: 204 = isim alınmış, 200 = boş. Yön ters çıkarsa kontrol ismi "Belirsiz" der.
    LWSSite("Twitch", "Medya", "https://passport.twitch.tv/usernames/{}",
            204, "", 200, "", link: "https://www.twitch.tv/{}"),
    LWSSite("Vimeo", "Medya", "https://vimeo.com/{}",
            200, "og:type", 404, "VimeUhOh"),
    LWSSite("SoundCloud", "Medya", "https://soundcloud.com/{}",
            200, "\"hydratable\":\"user\"", 404, "<title>SoundCloud - Hear the world’s sounds</title>"),
    LWSSite("Bandcamp", "Medya", "https://bandcamp.com/{}",
            200, " collection | Bandcamp</title>", 404, "<h2>Sorry, that something isn’t here.</h2>"),
    LWSSite("Last.fm", "Medya", "https://www.last.fm/user/{}",
            200, "class=\"header-info\"", 404, "<h1>404 - Page Not Found</h1>"),
    LWSSite("Flickr", "Medya", "https://www.flickr.com/photos/{}/",
            200, "| Flickr", 404, ""),
    LWSSite("Letterboxd", "Medya", "https://letterboxd.com/{}/",
            200, "’s profile on Letterboxd", 404, "Sorry, we can’t find the page you’ve requested."),
    LWSSite("MyAnimeList", "Medya", "https://myanimelist.net/profile/{}",
            200, "Profile - MyAnimeList.net", 404, "<title>404 Not Found"),
    LWSSite("Dailymotion", "Medya", "https://api.dailymotion.com/user/{}?fields=id,username",
            200, "\"id\":", 404, "\"code\":404", link: "https://www.dailymotion.com/user/{}"),
    LWSSite("Mixcloud", "Medya", "https://api.mixcloud.com/{}/",
            200, "\"username\":", 404, "\"error\":", link: "https://www.mixcloud.com/{}/"),
    LWSSite("Discogs", "Medya", "https://api.discogs.com/users/{}",
            200, "\"id\":", 404, "\"message\": \"User does not exist or may have been deleted.\"",
            link: "https://www.discogs.com/user/{}"),
    LWSSite("Trakt", "Medya", "https://trakt.tv/users/{}",
            200, "s profile - Trakt", 404, "The page you were looking for doesn't exist (404) - Trakt.tv"),
    LWSSite("VSCO", "Medya", "https://vsco.co/{}/gallery",
            200, "permaSubdomain", 404, "\"error\":\"site_not_found\"}",
            link: "https://vsco.co/{}", ff: true),
    LWSSite("ArtStation", "Medya", "https://www.artstation.com/api/v2/user_profiles/{}.json",
            200, "\"id\":", 404, "\"message\":\"User with username:", link: "https://www.artstation.com/{}"),
    LWSSite("Unsplash", "Medya", "https://unsplash.com/@{}",
            200, "| Unsplash Photo Community", 404,
            "Hm, the page you were looking for doesn't seem to exist anymore."),
    LWSSite("Rumble", "Medya", "https://rumble.com/user/{}",
            200, "href=https://rumble.com/user/", 404, "404 error, this page does not exist"),
    LWSSite("Spotify", "Medya", "https://open.spotify.com/user/{}",
            200, "content=\"profile\"", 404, "Page not found"),
    LWSSite("Kick", "Medya", "https://kick.com/api/v2/channels/{}",
            200, "\"slug\":", 404, "", link: "https://kick.com/{}"),
    LWSSite("Giphy", "Medya", "https://giphy.com/channel/{}",
            200, "", 404, ""),
    LWSSite("Audiomack", "Medya", "https://audiomack.com/{}",
            200, "", 404, ""),
    LWSSite("ReverbNation", "Medya", "https://www.reverbnation.com/{}",
            200, "", 404, ""),
    LWSSite("Genius", "Medya", "https://genius.com/{}",
            200, "", 404, ""),
    LWSSite("Speaker Deck", "Medya", "https://speakerdeck.com/{}",
            200, "", 404, ""),
    LWSSite("Kitsu", "Medya", "https://kitsu.io/api/edge/users?filter%5Bname%5D={}",
            200, "\"type\":\"users\"", 200, "\"data\":[]", link: "https://kitsu.io/users/{}"),
    LWSSite("AniList", "Medya", "https://graphql.anilist.co/",
            200, "\"User\":{\"id\":", 404, "\"errors\"",
            link: "https://anilist.co/user/{}",
            post: "{\"query\":\"query($n:String){User(name:$n){id}}\",\"variables\":{\"n\":\"{}\"}}")
]

private let lwsOyun: [LWSSite] = [
    LWSSite("Steam", "Oyun", "https://steamcommunity.com/id/{}",
            200, "g_rgProfileData =", 200, "Steam Community :: Error"),
    LWSSite("Roblox", "Oyun",
            "https://auth.roblox.com/v1/usernames/validate?username={}&birthday=2019-12-31T23:00:00.000Z",
            200, "Username is already in use", 200, "Username is valid",
            link: "https://www.roblox.com/search/users?keyword={}"),
    LWSSite("Minecraft", "Oyun", "https://playerdb.co/api/player/minecraft/{}",
            200, "Successfully found player by given ID.", 200, "minecraft.api_failure",
            link: "https://namemc.com/profile/{}"),
    LWSSite("Chess.com", "Oyun", "https://api.chess.com/pub/player/{}",
            200, "\"player_id\":", 404, "\"code\":0", link: "https://www.chess.com/member/{}"),
    LWSSite("Lichess", "Oyun", "https://lichess.org/api/player/autocomplete?term={}&exists=1",
            200, "true", 200, "false", link: "https://lichess.org/@/{}"),
    LWSSite("osu!", "Oyun", "https://osu.ppy.sh/users/{}",
            302, "", 404, "User not found! ;_;"),
    LWSSite("itch.io", "Oyun", "https://itch.io/profile/{}",
            200, "class=\"user_data\"", 404, "class=\"not_found_page page_widget base_widget\""),
    LWSSite("Speedrun.com", "Oyun", "https://www.speedrun.com/user/{}/",
            200, "Runs - ", 404, "<title>speedrun.com"),
    LWSSite("Newgrounds", "Oyun", "https://{}.newgrounds.com/",
            200, "user-header-name", 404, "Whoops, that's a swing and a miss!", bad: "."),
    LWSSite("Kongregate", "Oyun", "https://www.kongregate.com/accounts/{}",
            200, "Member Since", 404, "Sorry, no account with that name was found"),
    LWSSite("Xbox Gamertag", "Oyun", "https://www.xboxgamertag.com/search/{}",
            200, "Games Played", 404, "Gamertag doesn't exist"),
    LWSSite("Game Jolt", "Oyun", "https://gamejolt.com/site-api/web/profile/@{}/",
            200, "created_on", 404, "null,", link: "https://gamejolt.com/@{}"),
    LWSSite("FACEIT", "Oyun", "https://www.faceit.com/api/users/v1/nicknames/{}",
            200, "\"result\":\"OK\"", 404, "\"message\":\"user not found\"",
            link: "https://www.faceit.com/en/players/{}"),
    LWSSite("RuneScape", "Oyun", "https://apps.runescape.com/runemetrics/profile/profile?user={}",
            200, "\"name\":", 200, "\"error\":\"NO_PROFILE\"",
            link: "https://apps.runescape.com/runemetrics/app/overview/player/{}"),
    LWSSite("Warframe Market", "Oyun", "https://api.warframe.market/v1/profile/{}",
            200, "\"profile\":", 404, "\"error\"", link: "https://warframe.market/profile/{}"),
    LWSSite("GameSpot", "Oyun", "https://www.gamespot.com/profile/{}/",
            200, "", 404, ""),
    LWSSite("Backloggd", "Oyun", "https://backloggd.com/u/{}/",
            200, "", 404, "")
]

private let lwsYazilim: [LWSSite] = [
    LWSSite("GitHub", "Yazılım", "https://github.com/{}",
            200, "", 404, ""),
    LWSSite("GitLab", "Yazılım", "https://gitlab.com/api/v4/users?username={}",
            200, "\"id\":", 200, "[]", link: "https://gitlab.com/{}"),
    LWSSite("Docker Hub", "Yazılım", "https://hub.docker.com/v2/users/{}/",
            200, "\"uuid\":", 404, "\"message\":\"User not found\"", link: "https://hub.docker.com/u/{}"),
    LWSSite("PyPI", "Yazılım", "https://pypi.org/user/{}/",
            200, "Profile of", 404, "Page Not Found (404) · PyPI"),
    LWSSite("Dev.to", "Yazılım", "https://dev.to/api/users/by_username?url={}",
            200, "\"id\":", 404, "\"status\":404", link: "https://dev.to/{}"),
    LWSSite("CodePen", "Yazılım", "https://codepen.io/{}",
            200, "property=\"og:url\"", 404, "data-test-id=\"text-404\""),
    LWSSite("Kaggle", "Yazılım", "https://www.kaggle.com/{}",
            200, "property=\"og:username\"", 404,
            "<title>Kaggle: Your Home for Data Science</title>"),
    LWSSite("Scratch", "Yazılım", "https://api.scratch.mit.edu/accounts/checkusername/{}/",
            200, "\"msg\":\"username exists\"", 200, "\"msg\":\"valid username\"",
            link: "https://scratch.mit.edu/users/{}/"),
    LWSSite("Hacker News", "Yazılım", "https://hacker-news.firebaseio.com/v0/user/{}.json?print=pretty",
            200, "\"id\" :", 200, "null", link: "https://news.ycombinator.com/user?id={}"),
    LWSSite("Bitbucket", "Yazılım",
            "https://bitbucket.org/!api/2.0/repositories/{}?page=1&pagelen=25&sort=-updated_on&q=&fields=-values.owner%2C-values.workspace",
            200, "\"full_name\":", 404, "\"message\":\"No workspace with identifier",
            link: "https://bitbucket.org/{}/workspace/repositories/"),
    LWSSite("Codeberg", "Yazılım", "https://codeberg.org/api/v1/users/{}",
            200, "\"id\":", 404, "user redirect does not exist", link: "https://codeberg.org/{}"),
    LWSSite("RubyGems", "Yazılım", "https://rubygems.org/api/v1/profiles/{}.json",
            200, "\"id\":", 404, "\"error\":\"Not Found\"", link: "https://rubygems.org/profiles/{}"),
    LWSSite("npm", "Yazılım", "https://www.npmjs.com/~{}",
            200, "\"id\":", 404, "<h1>not found</h1>"),
    LWSSite("Replit", "Yazılım", "https://replit.com/@{}",
            200, "\"__typename\":\"User\"", 404, "\"statusCode\":404"),
    LWSSite("Codewars", "Yazılım", "https://www.codewars.com/api/v1/users/{}",
            200, "\"id\":", 404, "\"reason\":\"not found\"", link: "https://www.codewars.com/users/{}"),
    LWSSite("Codeforces", "Yazılım", "https://codeforces.com/api/user.info?handles={}",
            200, "\"status\":\"OK\"", 400, "\"status\":\"FAILED\"", link: "https://codeforces.com/profile/{}"),
    LWSSite("LeetCode", "Yazılım", "https://leetcode.com/graphql/",
            200, "\"username\":", 200, "\"matchedUser\":null",
            link: "https://leetcode.com/u/{}/",
            post: "{\"query\":\"query userPublicProfile($username: String!) { matchedUser(username: $username) { username } }\",\"variables\":{\"username\":\"{}\"},\"operationName\":\"userPublicProfile\"}"),
    LWSSite("TryHackMe", "Yazılım", "https://tryhackme.com/api/user/exist/{}",
            200, "\"success\":true", 200, "\"success\":false", link: "https://tryhackme.com/r/p/{}"),
    LWSSite("Codecademy", "Yazılım", "https://www.codecademy.com/profiles/{}",
            200, "\"type\":\"User\"", 200, "\"type\":\"UserNotFound\""),
    LWSSite("Hugging Face", "Yazılım", "https://huggingface.co/{}",
            200, "data-target=\"UserProfile\"", 404, "content=\"404 – Hugging Face\""),
    LWSSite("Trello", "Yazılım", "https://trello.com/1/Members/{}",
            200, "\"id\":", 404, "<h1>Oh no! 404!</h1>", link: "https://trello.com/{}"),
    LWSSite("Lobsters", "Yazılım", "https://lobste.rs/u/{}",
            200, "Joined", 404, "The resource you requested was not found, or the story has been deleted."),
    LWSSite("Gitee", "Yazılım", "https://gitee.com/{}",
            200, "", 404, ""),
    LWSSite("SourceHut", "Yazılım", "https://sr.ht/~{}/",
            200, "", 404, ""),
    LWSSite("Launchpad", "Yazılım", "https://launchpad.net/~{}",
            200, "", 404, ""),
    LWSSite("crates.io", "Yazılım", "https://crates.io/api/v1/users/{}",
            200, "\"login\":", 404, "", link: "https://crates.io/users/{}"),
    LWSSite("NuGet", "Yazılım", "https://www.nuget.org/profiles/{}",
            200, "", 404, ""),
    LWSSite("Hackster", "Yazılım", "https://www.hackster.io/{}",
            200, "", 404, ""),
    LWSSite("Hackaday", "Yazılım", "https://hackaday.io/{}",
            200, "", 404, ""),
    LWSSite("AtCoder", "Yazılım", "https://atcoder.jp/users/{}",
            200, "", 404, ""),
    LWSSite("SourceForge", "Yazılım", "https://sourceforge.net/u/{}/profile",
            200, "", 404, ""),
    LWSSite("Exercism", "Yazılım", "https://exercism.org/profiles/{}",
            200, "", 404, "")
]

private let lwsDiger: [LWSSite] = [
    LWSSite("DeviantArt", "Diğer", "https://www.deviantart.com/{}",
            200, " on DeviantArt</title>", 404, "DeviantArt: 404"),
    LWSSite("Behance", "Diğer", "https://www.behance.net/{}",
            200, "\"entityOwners\":[{\"username", 404, "\"entityOwners\":[]"),
    LWSSite("Dribbble", "Diğer", "https://dribbble.com/{}",
            200, " | Dribbble", 404, "(404)</title>"),
    LWSSite("Medium", "Diğer", "https://medium.com/@{}/about",
            200, "Medium member since", 404, "Out of nothing, something", bad: "."),
    LWSSite("Blogspot", "Diğer", "https://{}.blogspot.com/?hl=en-US",
            200, "_WidgetManager._Init", 404, ">Blog not found<", bad: "."),
    LWSSite("Patreon", "Diğer", "https://www.patreon.com/{}",
            200, "full_name\":", 404, "errorCode\": 404,"),
    LWSSite("Ko-fi", "Diğer", "https://ko-fi.com/{}",
            200, "id=\"profile-header\"", 302, "<title>Object moved</title>"),
    LWSSite("Buy Me a Coffee", "Diğer", "https://app.buymeacoffee.com/api/v1/check_availability",
            200, "\"available\":false", 200, "\"available\":true",
            link: "https://buymeacoffee.com/{}", post: "{\"project_slug\":\"{}\"}"),
    LWSSite("Linktree", "Diğer", "https://linktr.ee/{}",
            200, "\"uuid\":", 404, "\"statusCode\":404"),
    LWSSite("Gravatar", "Diğer", "https://en.gravatar.com/{}.json",
            200, "{\"entry\":", 404, "\"User not found\"", link: "https://en.gravatar.com/{}"),
    LWSSite("Duolingo", "Diğer", "https://www.duolingo.com/2017-06-30/users?username={}&_=1628308619574",
            200, "joinedClassroomIds", 200, "\"users\" : []", link: "https://www.duolingo.com/profile/{}"),
    LWSSite("Wikimedia (global hesap)", "Diğer",
            "https://meta.wikimedia.org/wiki/Special:CentralAuth?target={}",
            200, "id='mw-centralauth-info'", 200, "There is no global account for",
            link: "https://meta.wikimedia.org/wiki/Special:CentralAuth/{}", ff: true),
    LWSSite("Fiverr", "Diğer", "https://www.fiverr.com/validate_username",
            201, "\"errorKeys\":[[\"username\",\"user_taken\"]]", 201, "\"status\":\"success\"",
            link: "https://www.fiverr.com/{}", post: "{\"username\": \"{}\"}"),
    LWSSite("Freelancer", "Diğer",
            "https://www.freelancer.com/api/users/0.1/users?usernames%5B%5D={}&compact=true",
            200, "\"users\":{\"", 200, "\"users\":{}", link: "https://www.freelancer.com/u/{}"),
    LWSSite("Wattpad", "Diğer", "https://www.wattpad.com/api/v3/users/{}",
            200, "\"username\":", 400, "\"error_code\":", link: "https://www.wattpad.com/user/{}"),
    LWSSite("Gumroad", "Diğer", "https://{}.gumroad.com/",
            200, "s profile picture", 404, "Page not found", bad: "."),
    LWSSite("Carrd", "Diğer", "https://{}.carrd.co",
            200, "( Made with Carrd )", 404, "Sorry, the requested page could not be found.", bad: "."),
    LWSSite("Pastebin", "Diğer", "https://pastebin.com/u/{}",
            200, "class=\"user-view\"", 404, "Not Found (#404)"),
    LWSSite("About.me", "Diğer", "https://about.me/{}",
            200, " | about.me", 404, "<title>about.me</title>"),
    LWSSite("Etsy", "Diğer", "https://www.etsy.com/people/{}",
            200, " favorite items - Etsy</title>", 404,
            "Sorry, the member you are looking for does not exist"),
    LWSSite("Calendly", "Diğer", "https://calendly.com/api/booking/profiles/{}",
            200, "\"id\":", 404, "\"message\":\"not found\"", link: "https://calendly.com/{}"),
    LWSSite("Figma", "Diğer", "https://www.figma.com/api/profile/handle/{}",
            200, "\"status\":200", 404, "\"status\":404", link: "https://www.figma.com/@{}"),
    LWSSite("Fandom", "Diğer", "https://www.fandom.com/u/{}",
            200, "| Profile | Fandom", 404, "Not Found"),
    LWSSite("TradingView", "Diğer", "https://www.tradingview.com/u/{}/",
            200, "class=\"js-user-profile\"", 404,
            "class=\"tv-http-error-page__image tv-http-error-page__image--404\""),
    LWSSite("BuzzFeed", "Diğer", "https://www.buzzfeed.com/{}",
            200, " on BuzzFeed</title><meta", 404, "We can't find the page you're looking for"),
    LWSSite("Instructables", "Diğer", "https://www.instructables.com/json-api/showAuthorExists?screenName={}",
            200, "\"exists\": true", 404, "\"error\": \"Sorry, we couldn't find that one!\"",
            link: "https://www.instructables.com/member/{}/"),
    LWSSite("OpenStreetMap", "Diğer", "https://www.openstreetmap.org/user/{}",
            200, "Mapper since:", 404, "does not exist"),
    LWSSite("Wikipedia (EN)", "Diğer",
            "https://en.wikipedia.org/w/api.php?action=query&list=users&ususers={}&format=json",
            200, "\"userid\":", 200, "\"missing\"", link: "https://en.wikipedia.org/wiki/User:{}"),
    LWSSite("WordPress.com", "Diğer", "https://{}.wordpress.com",
            200, "", 404, "", bad: "._"),
    LWSSite("Neocities", "Diğer", "https://neocities.org/site/{}",
            200, "", 404, ""),
    LWSSite("Write.as", "Diğer", "https://write.as/{}",
            200, "", 404, ""),
    LWSSite("Hashnode", "Diğer", "https://{}.hashnode.dev",
            200, "", 404, "", bad: "._"),
    LWSSite("Liberapay", "Diğer", "https://liberapay.com/{}",
            200, "", 404, ""),
    LWSSite("Cash App", "Diğer", "https://cash.app/${}",
            200, "", 404, ""),
    LWSSite("Poshmark", "Diğer", "https://poshmark.com/closet/{}",
            200, "", 404, ""),
    LWSSite("Academia.edu", "Diğer", "https://independent.academia.edu/{}",
            200, "", 404, "")
]

/// Tüm listeler birleşir. Aynı isim iki kez varsa ilki kalır.
let lwsSites: [LWSSite] = {
    var all: [LWSSite] = lwsSosyal
    all += lwsMedya
    all += lwsOyun
    all += lwsYazilim
    all += lwsDiger
    all += lwsSitesExtra
    all += lwsSitesExtra3
    all += lwsSitesExtra4
    all += lwsSitesExtra5
    all += lwsSitesExtra6
    all += lwsSitesExtra7
    all += lwsSitesExtra8
    all += lwsSitesExtra9
    all += lwsSitesExtra10
    var out: [LWSSite] = []
    var seen = Set<String>()
    for s in all {
        if seen.contains(s.name) { continue }
        seen.insert(s.name)
        out.append(s)
    }
    return out
}()

// MARK: - Profil verisi kuralları

/// map: alan -> "yol1|yol2" (JSON yolu, nokta ile; dizi için sayı: data.0.id)
/// Alanlar: uid, handle, display, bio, avatar, followers, created, location
private struct LWSInfo {
    var url: String = ""      // boş = tarama cevabını kullan
    var post: String = ""
    var html: Bool = false
    var map: [String: String] = [:]
}

private func lwsBuildInfoRules() -> [String: LWSInfo] {
    var d: [String: LWSInfo] = [:]

    d["GitHub"] = LWSInfo(url: "https://api.github.com/users/{}", map: [
        "uid": "id", "handle": "login", "display": "name", "bio": "bio",
        "avatar": "avatar_url", "followers": "followers", "created": "created_at", "location": "location"])

    d["Reddit"] = LWSInfo(url: "https://www.reddit.com/user/{}/about.json", map: [
        "uid": "data.id", "handle": "data.name", "display": "data.subreddit.title",
        "bio": "data.subreddit.public_description", "avatar": "data.icon_img", "created": "data.created_utc"])

    d["Chess.com"] = LWSInfo(map: [
        "uid": "player_id", "handle": "username", "display": "name", "avatar": "avatar",
        "followers": "followers", "created": "joined", "location": "location"])

    d["Dev.to"] = LWSInfo(map: [
        "uid": "id", "handle": "username", "display": "name", "bio": "summary",
        "avatar": "profile_image", "created": "joined_at", "location": "location"])

    d["Codeforces"] = LWSInfo(map: [
        "handle": "result.0.handle", "display": "result.0.firstName", "avatar": "result.0.titlePhoto",
        "created": "result.0.registrationTimeSeconds", "location": "result.0.country"])

    d["Keybase"] = LWSInfo(map: [
        "uid": "them.0.id", "handle": "them.0.basics.username", "display": "them.0.profile.full_name",
        "bio": "them.0.profile.bio", "location": "them.0.profile.location", "created": "them.0.basics.ctime"])

    d["Bluesky"] = LWSInfo(map: [
        "uid": "did", "handle": "handle", "display": "displayName", "bio": "description",
        "avatar": "avatar", "followers": "followersCount", "created": "createdAt"])

    d["Lichess"] = LWSInfo(url: "https://lichess.org/api/user/{}", map: [
        "uid": "id", "handle": "username", "display": "profile.firstName", "bio": "profile.bio",
        "location": "profile.location", "created": "createdAt", "followers": "nbFollowers"])

    d["Docker Hub"] = LWSInfo(map: [
        "uid": "id", "handle": "username", "display": "full_name", "location": "location",
        "created": "date_joined", "avatar": "gravatar_url"])

    let giteaMap: [String: String] = [
        "uid": "id", "handle": "login", "display": "full_name", "bio": "description",
        "avatar": "avatar_url", "followers": "followers_count", "created": "created", "location": "location"]
    d["Codeberg"] = LWSInfo(map: giteaMap)
    d["Gitea.com"] = LWSInfo(map: giteaMap)

    d["Hacker News"] = LWSInfo(map: [
        "uid": "id", "handle": "id", "bio": "about", "created": "created"])

    d["Gravatar"] = LWSInfo(map: [
        "uid": "entry.0.id", "handle": "entry.0.preferredUsername", "display": "entry.0.displayName",
        "bio": "entry.0.aboutMe", "avatar": "entry.0.thumbnailUrl", "location": "entry.0.currentLocation"])

    d["Wattpad"] = LWSInfo(map: [
        "handle": "username", "display": "name", "bio": "description", "avatar": "avatar",
        "followers": "numFollowers", "created": "createDate", "location": "location"])

    d["Kitsu"] = LWSInfo(map: [
        "uid": "data.0.id", "handle": "data.0.attributes.slug", "display": "data.0.attributes.name",
        "bio": "data.0.attributes.about", "avatar": "data.0.attributes.avatar.original",
        "followers": "data.0.attributes.followersCount", "created": "data.0.attributes.createdAt",
        "location": "data.0.attributes.location"])

    d["Mixcloud"] = LWSInfo(map: [
        "handle": "username", "display": "name", "bio": "biog", "avatar": "pictures.large",
        "followers": "follower_count", "created": "created_time", "location": "city"])

    d["Discogs"] = LWSInfo(map: [
        "uid": "id", "handle": "username", "display": "name", "bio": "profile",
        "avatar": "avatar_url", "created": "registered", "location": "location"])

    d["Dailymotion"] = LWSInfo(
        url: "https://api.dailymotion.com/user/{}?fields=id,username,screenname,description,avatar_240_url,followers_total,created_time",
        map: ["uid": "id", "handle": "username", "display": "screenname", "bio": "description",
              "avatar": "avatar_240_url", "followers": "followers_total", "created": "created_time"])

    d["Scratch"] = LWSInfo(url: "https://api.scratch.mit.edu/users/{}", map: [
        "uid": "id", "handle": "username", "bio": "profile.bio", "avatar": "profile.images.90x90",
        "created": "history.joined", "location": "profile.country"])

    d["Substack"] = LWSInfo(map: [
        "uid": "id", "handle": "handle", "display": "name", "bio": "bio", "avatar": "photo_url"])

    d["Duolingo"] = LWSInfo(map: [
        "uid": "users.0.id", "handle": "users.0.username", "display": "users.0.name",
        "bio": "users.0.bio", "avatar": "users.0.picture"])

    d["TikTok"] = LWSInfo(map: [
        "handle": "author_unique_id", "display": "author_name"])

    d["Minecraft"] = LWSInfo(map: [
        "uid": "data.player.id", "handle": "data.player.username", "avatar": "data.player.avatar"])

    d["Roblox"] = LWSInfo(
        url: "https://users.roblox.com/v1/usernames/users",
        post: "{\"usernames\":[\"{}\"],\"excludeBannedUsers\":false}",
        map: ["uid": "data.0.id", "handle": "data.0.name", "display": "data.0.displayName"])

    d["AniList"] = LWSInfo(
        url: "https://graphql.anilist.co/",
        post: "{\"query\":\"query($n:String){User(name:$n){id name about avatar{large} createdAt}}\",\"variables\":{\"n\":\"{}\"}}",
        map: ["uid": "data.User.id", "handle": "data.User.name", "bio": "data.User.about",
              "avatar": "data.User.avatar.large", "created": "data.User.createdAt"])

    d["Twitch"] = LWSInfo(url: "https://www.twitch.tv/{}", html: true)

    d["Misskey.io"] = LWSInfo(map: [
        "uid": "id", "handle": "username", "display": "name", "bio": "description",
        "avatar": "avatarUrl", "followers": "followersCount", "created": "createdAt", "location": "location"])

    d["Imgur"] = LWSInfo(map: [
        "uid": "id", "handle": "username", "bio": "bio", "avatar": "avatar_url", "created": "created_at"])

    d["Shikimori"] = LWSInfo(map: [
        "uid": "id", "handle": "nickname", "avatar": "image.x160", "bio": "about"])

    d["Modrinth"] = LWSInfo(map: [
        "uid": "id", "handle": "username", "bio": "bio", "avatar": "avatar_url", "created": "created"])

    d["freeCodeCamp"] = LWSInfo(map: [:])

    return d
}

private let lwsInfoRules: [String: LWSInfo] = lwsBuildInfoRules()

// MARK: - Yönlendirmeleri takip ETME (profil kontrolü için gerekli)

private final class LWSNoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

// MARK: - Tarayıcı kimlikleri

private struct LWSProfile {
    let ua: String
    let hints: [(String, String)]
}

// MARK: - Motor

final class LeswesScan: @unchecked Sendable {

    // Ana kimlikler (masaüstü)
    private static let chromeWin = LWSProfile(
        ua: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
        hints: [
            ("sec-ch-ua", "\"Google Chrome\";v=\"131\", \"Chromium\";v=\"131\", \"Not_A Brand\";v=\"24\""),
            ("sec-ch-ua-mobile", "?0"),
            ("sec-ch-ua-platform", "\"Windows\"")
        ])

    private static let chromeMac = LWSProfile(
        ua: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
        hints: [
            ("sec-ch-ua", "\"Google Chrome\";v=\"131\", \"Chromium\";v=\"131\", \"Not_A Brand\";v=\"24\""),
            ("sec-ch-ua-mobile", "?0"),
            ("sec-ch-ua-platform", "\"macOS\"")
        ])

    private static let edgeWin = LWSProfile(
        ua: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0",
        hints: [
            ("sec-ch-ua", "\"Microsoft Edge\";v=\"131\", \"Chromium\";v=\"131\", \"Not_A Brand\";v=\"24\""),
            ("sec-ch-ua-mobile", "?0"),
            ("sec-ch-ua-platform", "\"Windows\"")
        ])

    private static let safariMac = LWSProfile(
        ua: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15",
        hints: [])

    private static let firefoxLinux = LWSProfile(
        ua: "Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0",
        hints: [])

    // Yedek kimlikler: site engellerse bunlarla tekrar denenir
    private static let firefoxWin = LWSProfile(
        ua: "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:133.0) Gecko/20100101 Firefox/133.0",
        hints: [])

    private static let chromeAndroid = LWSProfile(
        ua: "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36",
        hints: [
            ("sec-ch-ua", "\"Google Chrome\";v=\"131\", \"Chromium\";v=\"131\", \"Not_A Brand\";v=\"24\""),
            ("sec-ch-ua-mobile", "?1"),
            ("sec-ch-ua-platform", "\"Android\"")
        ])

    private static let safariIPhone = LWSProfile(
        ua: "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1",
        hints: [])

    private static let pool: [LWSProfile] = [chromeWin, chromeMac, edgeWin, safariMac]
    private static let fallbackPool: [LWSProfile] = [firefoxWin, chromeAndroid, safariIPhone]

    /// variant 0 = normal kimlik. 1 ve 2 = engellenirse denenen yedek kimlikler.
    /// Aynı site için gerçek ve kontrol isteği aynı variant ile aynı kimliği kullanır.
    private static func profile(for site: LWSSite, variant: Int) -> LWSProfile {
        var sum = 0
        for u in site.name.unicodeScalars {
            sum += Int(u.value)
        }
        if variant == 0 {
            if site.ff { return firefoxLinux }
            return pool[sum % pool.count]
        }
        if variant == 1 && site.ff { return chromeWin }
        return fallbackPool[(sum + variant) % fallbackPool.count]
    }

    private static let blockMarkers: [String] = [
        "<title>just a moment",
        "attention required! | cloudflare",
        "<title>attention required",
        "enable javascript and cookies to continue",
        "checking your browser before accessing",
        "cf-browser-verification",
        "unusual traffic from your computer",
        "<title>access denied",
        "<title>403 forbidden",
        "<title>too many requests",
        "<title>error 1015",
        "verify you are human",
        "captcha-delivery.com",
        "px-captcha",
        "perimeterx",
        "sorry, you have been blocked",
        "ddos protection by",
        "request blocked",
        "_incapsula_resource",
        "please complete the security check",
        "pardon our interruption",
        "<title>robot check",
        "<title>bot verification"
    ]

    private static func isBlockedBody(_ body: String) -> Bool {
        let head = body.prefix(4000).lowercased()
        for marker in blockMarkers {
            if head.contains(marker) { return true }
        }
        return false
    }

    /// Cevap bot koruması / engel gibi görünüyorsa true (yedek kimlikle tekrar denenir)
    private static func looksBlocked(_ r: (Int, String)?) -> Bool {
        guard let r = r else { return false }
        let blockedCodes: [Int] = [401, 403, 406, 418, 429, 451, 503, 999]
        if blockedCodes.contains(r.0) { return true }
        if r.0 > 0 && isBlockedBody(r.1) { return true }
        return false
    }

    static func clean(_ raw: String) throws -> String {
        var u = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if u.hasPrefix("@") { u.removeFirst() }
        if u.isEmpty { throw LWSError.empty }
        if u.count > 30 { throw LWSError.tooLong }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        for sc in u.unicodeScalars {
            if !allowed.contains(sc) { throw LWSError.invalid }
        }
        return u
    }

    /// Kullanıcının ismine yakın uzunlukta (8-15) rastgele kontrol ismi
    private static func randomControl(like user: String) -> String {
        let length = min(max(user.count, 8), 15)
        let chars = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        var s = "lw"
        for _ in 0..<(length - 2) {
            s.append(chars.randomElement() ?? "x")
        }
        return s
    }

    // MARK: Metin eşleştirme (kıvrık tırnak / HTML tırnak farklarını tolere eder)

    private static func norm(_ s: String) -> String {
        return s.replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "&rsquo;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
    }

    private static func has(_ body: String, _ marker: String) -> Bool {
        if marker.isEmpty { return true }
        if body.contains(marker) { return true }
        if marker.contains("'") || marker.contains("’") {
            return norm(body).contains(norm(marker))
        }
        return false
    }

    // MARK: Hata türü

    /// 0 = iptal, -1 zaman aşımı, -2 internet yok, -3 SSL, -4 alan adı yok, -5 diğer
    private static func errorCode(_ error: Error) -> Int {
        if error is CancellationError { return 0 }
        if let e = error as? URLError {
            switch e.code {
            case .cancelled:
                return 0
            case .timedOut:
                return -1
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                return -2
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
                 .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot,
                 .clientCertificateRejected, .clientCertificateRequired:
                return -3
            case .cannotFindHost, .dnsLookupFailed:
                return -4
            default:
                return -5
            }
        }
        return -5
    }

    // MARK: İstek

    private func makeRequest(_ site: LWSSite, _ url: URL, _ postBody: String?, _ api: Bool, _ variant: Int) -> URLRequest {
        var req = URLRequest(url: url)
        req.timeoutInterval = 9
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.httpShouldHandleCookies = false

        let p = LeswesScan.profile(for: site, variant: variant)
        req.setValue(p.ua, forHTTPHeaderField: "User-Agent")
        req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        for h in p.hints {
            req.setValue(h.1, forHTTPHeaderField: h.0)
        }

        let origin: String = {
            if let scheme = url.scheme, let host = url.host {
                return scheme + "://" + host
            }
            return ""
        }()

        if api {
            req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
            if variant > 0 && !origin.isEmpty {
                req.setValue(origin + "/", forHTTPHeaderField: "Referer")
                req.setValue("empty", forHTTPHeaderField: "Sec-Fetch-Dest")
                req.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
                req.setValue("same-origin", forHTTPHeaderField: "Sec-Fetch-Site")
            }
        } else {
            req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
                         forHTTPHeaderField: "Accept")
            req.setValue("1", forHTTPHeaderField: "Upgrade-Insecure-Requests")
            req.setValue("no-cache", forHTTPHeaderField: "Pragma")
            req.setValue("document", forHTTPHeaderField: "Sec-Fetch-Dest")
            req.setValue("navigate", forHTTPHeaderField: "Sec-Fetch-Mode")
            req.setValue("none", forHTTPHeaderField: "Sec-Fetch-Site")
            req.setValue("?1", forHTTPHeaderField: "Sec-Fetch-User")
            if variant > 0 {
                req.setValue("https://www.google.com/", forHTTPHeaderField: "Referer")
                req.setValue("cross-site", forHTTPHeaderField: "Sec-Fetch-Site")
                req.setValue("1", forHTTPHeaderField: "DNT")
            }
        }

        if let body = postBody {
            req.httpMethod = "POST"
            req.httpBody = body.data(using: .utf8)
            req.setValue(site.form ? "application/x-www-form-urlencoded" : "application/json",
                         forHTTPHeaderField: "Content-Type")
            if !origin.isEmpty {
                req.setValue(origin, forHTTPHeaderField: "Origin")
                req.setValue(origin + "/", forHTTPHeaderField: "Referer")
            }
            req.setValue("empty", forHTTPHeaderField: "Sec-Fetch-Dest")
            req.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
            req.setValue("same-origin", forHTTPHeaderField: "Sec-Fetch-Site")
        }
        return req
    }

    /// Dönüş: (HTTP kodu, gövde). Bağlantı hatasında kod eksidir (-1...-5). İptalde nil.
    private func fetchRaw(_ session: URLSession, _ site: LWSSite, _ urlString: String,
                          _ postBody: String?, _ api: Bool, _ attempts: Int, _ variant: Int) async -> (Int, String)? {
        guard let url = URL(string: LWSSite.encode(urlString)) else { return (-5, "") }
        var lastError = -5
        var errorCount = 0
        for attempt in 0..<attempts {
            if Task.isCancelled { return nil }
            let req = makeRequest(site, url, postBody, api, variant)
            do {
                let (data, resp) = try await session.data(for: req)
                let http = resp as? HTTPURLResponse
                let code = http?.statusCode ?? 0
                if (code == 429 || code >= 500) && attempt < attempts - 1 {
                    var wait: UInt64 = 1_200_000_000 * UInt64(attempt + 1)
                    if let ra = http?.value(forHTTPHeaderField: "Retry-After"), let secs = Double(ra) {
                        wait = UInt64(min(max(secs, 0.5), 4.0) * 1_000_000_000)
                    }
                    try? await Task.sleep(nanoseconds: wait)
                    continue
                }
                let text = String(decoding: data.prefix(300_000), as: UTF8.self)
                return (code, text)
            } catch {
                let ec = LeswesScan.errorCode(error)
                if ec == 0 { return nil }
                lastError = ec
                errorCount += 1
                // SSL ve alan adı hatalarında tekrar denemenin faydası yok
                if ec == -3 || ec == -4 || errorCount >= 2 { break }
                if attempt < attempts - 1 {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
        }
        return (lastError, "")
    }

    private func fetch(_ session: URLSession, _ site: LWSSite, _ name: String, _ variant: Int) async -> (Int, String)? {
        return await fetchRaw(session, site, site.apiURL(name), site.postBody(name), site.isAPI, 3, variant)
    }

    // MARK: Karar

    private func evaluate(_ site: LWSSite, _ r: (Int, String)?) -> LWSState {
        guard let r = r else { return .unknown }
        let code = r.0
        let body = r.1
        if code <= 0 { return .unknown }
        if code == 429 { return .unknown }
        if LeswesScan.isBlockedBody(body) { return .unknown }

        // 1) Profil var kuralı
        if code == site.eCode && LeswesScan.has(body, site.e) {
            return .found
        }

        // 2) Profil yok kuralı
        let isRedirectRule = site.mCode >= 300 && site.mCode < 400
        if isRedirectRule {
            let isRedirect = code >= 300 && code < 400
            if isRedirect && (body.isEmpty || LeswesScan.has(body, site.m)) {
                return .notFound
            }
        } else if site.mCode == 0 {
            // HTTP kodu fark etmez, sadece yazıya bak (m boş olamaz)
            if !site.m.isEmpty && LeswesScan.has(body, site.m) {
                return .notFound
            }
        } else if code == site.mCode && LeswesScan.has(body, site.m) {
            return .notFound
        }

        // 3) Hiçbir kurala uymuyor: emin değiliz
        return .unknown
    }

    private func codeNote(_ r: (Int, String)?) -> String {
        guard let r = r else { return "iptal" }
        switch r.0 {
        case -1: return "zaman aşımı"
        case -2: return "internet yok"
        case -3: return "SSL hatası"
        case -4: return "alan adı bulunamadı"
        case -5: return "bağlantı hatası"
        case 0: return "cevap yok"
        case 401, 403: return "HTTP \(r.0) erişim engeli"
        case 429: return "HTTP 429 hız sınırı"
        case 999: return "HTTP 999 bot engeli"
        case 500...599: return "HTTP \(r.0) sunucu hatası"
        case 300..<400: return "HTTP \(r.0) yönlendirme"
        default: return "HTTP \(r.0)"
        }
    }

    private func unknownResult(_ site: LWSSite, _ link: String, _ note: String) -> LWSResult {
        return LWSResult(name: site.name, category: site.category, state: .unknown, note: note, link: link)
    }

    // MARK: Profil verisi çıkarma

    private static let fieldKeys: [String] = ["uid", "handle", "display", "bio", "avatar", "followers", "created", "location"]

    private static let genericKeys: [String: [String]] = [
        "uid": ["id", "uid", "user_id", "userId", "userid", "did", "uuid", "player_id", "fid"],
        "handle": ["username", "login", "handle", "screen_name", "preferredUsername", "nickname", "slug"],
        "display": ["display_name", "displayName", "full_name", "fullName", "fullname", "screenname", "realName", "real_name", "name"],
        "bio": ["bio", "biography", "biog", "description", "about", "aboutMe", "summary", "note"],
        "avatar": ["avatar_url", "avatarUrl", "avatar", "profile_image", "profile_image_url", "picture", "thumbnailUrl", "icon_img", "photo_url"],
        "followers": ["followers_count", "followersCount", "followers", "follower_count", "numFollowers", "followers_total"],
        "created": ["created_at", "createdAt", "created", "created_time", "joined", "joined_at", "date_joined", "registered", "createDate", "published", "registrationTimeSeconds", "created_utc"],
        "location": ["location", "city", "country", "currentLocation"]
    ]

    /// Sitenin adresine bakarak profil verisi kuralını bulur (Mastodon, Lemmy, Vikipedi, Discourse, GitLab, Gitea sunucuları otomatik)
    private static func infoRule(for site: LWSSite) -> LWSInfo? {
        if let r = lwsInfoRules[site.name] { return r }
        let u = site.url
        let probe = u.replacingOccurrences(of: "{}", with: "x")
        var host = ""
        if let parsed = URL(string: probe), let h = parsed.host {
            host = h
        }
        if host.isEmpty { return nil }

        if u.contains("/@{}") && site.e == "profile:username" {
            return LWSInfo(url: "https://" + host + "/api/v1/accounts/lookup?acct={}", map: [
                "uid": "id", "handle": "username", "display": "display_name", "bio": "note",
                "avatar": "avatar", "followers": "followers_count", "created": "created_at"])
        }
        if u.contains("/api/v3/user?username=") {
            return LWSInfo(map: [
                "uid": "person_view.person.id", "handle": "person_view.person.name",
                "display": "person_view.person.display_name", "bio": "person_view.person.bio",
                "avatar": "person_view.person.avatar", "created": "person_view.person.published"])
        }
        if u.contains("list=users&ususers={}") {
            return LWSInfo(
                url: "https://" + host + "/w/api.php?action=query&list=users&ususers={}&usprop=registration&format=json",
                map: ["uid": "query.users.0.userid", "handle": "query.users.0.name",
                      "created": "query.users.0.registration"])
        }
        if u.hasSuffix("/u/{}.json") {
            return LWSInfo(map: [
                "uid": "user.id", "handle": "user.username", "display": "user.name",
                "bio": "user.bio_raw", "created": "user.created_at", "location": "user.location"])
        }
        if u.contains("/api/v4/users?username=") {
            return LWSInfo(map: [
                "uid": "0.id", "handle": "0.username", "display": "0.name", "avatar": "0.avatar_url"])
        }
        if u.contains("/api/v1/users/{}") {
            return LWSInfo(map: [
                "uid": "id", "handle": "login", "display": "full_name", "bio": "description",
                "avatar": "avatar_url", "followers": "followers_count", "created": "created", "location": "location"])
        }
        return nil
    }

    private static func parseJSON(_ text: String) -> Any? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let f = t.first else { return nil }
        if f != "{" && f != "[" { return nil }
        guard let data = t.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data, options: [])
    }

    private static func valueAt(_ root: Any, _ path: String) -> Any? {
        var cur: Any = root
        for part in path.split(separator: ".") {
            let key = String(part)
            if let arr = cur as? [Any] {
                guard let i = Int(key), i >= 0, i < arr.count else { return nil }
                cur = arr[i]
            } else if let dict = cur as? [String: Any] {
                guard let v = dict[key] else { return nil }
                cur = v
            } else {
                return nil
            }
        }
        if cur is NSNull { return nil }
        return cur
    }

    private static func isScalar(_ v: Any) -> Bool {
        return (v is String) || (v is NSNumber)
    }

    /// Genişlik öncelikli arama: en yüzeydeki anahtarı bulur
    private static func findKey(_ root: Any, _ key: String) -> Any? {
        var queue: [Any] = [root]
        var head = 0
        while head < queue.count && head < 3000 {
            let node = queue[head]
            head += 1
            if let dict = node as? [String: Any] {
                if let v = dict[key], isScalar(v) {
                    return v
                }
                for (_, child) in dict {
                    if child is [String: Any] || child is [Any] {
                        queue.append(child)
                    }
                }
            } else if let arr = node as? [Any] {
                for child in arr.prefix(5) {
                    if child is [String: Any] || child is [Any] {
                        queue.append(child)
                    }
                }
            }
        }
        return nil
    }

    private static func dateText(_ d: Double) -> String {
        var s = d
        if s > 100_000_000_000 { s = s / 1000 }
        if s < 100_000_000 { return String(Int64(d)) }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date(timeIntervalSince1970: s))
    }

    private static func text(_ v: Any?, _ field: String) -> String {
        guard let v = v else { return "" }
        if let s = v as? String {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if field == "created" {
                let chars = Array(t)
                if chars.count >= 10 && chars[4] == "-" && chars[7] == "-" && chars[0...3].allSatisfy({ $0.isNumber }) {
                    return String(chars[0..<10])
                }
                if chars.count >= 9 && chars.count <= 13 && chars.allSatisfy({ $0.isNumber }) {
                    if let d = Double(t) { return dateText(d) }
                }
            }
            return t
        }
        if let n = v as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return "" }
            if field == "created" { return dateText(n.doubleValue) }
            let d = n.doubleValue
            if d == d.rounded() { return String(n.int64Value) }
            return String(d)
        }
        return ""
    }

    /// &#064; ve &#x2022; gibi sayısal HTML kodlarını gerçek karaktere çevirir
    private static func decodeNumeric(_ s: String) -> String {
        guard let re = try? NSRegularExpression(pattern: "&#([xX]?)([0-9a-fA-F]+);", options: []) else {
            return s
        }
        let ns = s as NSString
        let matches = re.matches(in: s, options: [], range: NSRange(location: 0, length: ns.length))
        if matches.isEmpty { return s }
        var out = ""
        var last = 0
        for m in matches {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let isHex = ns.substring(with: m.range(at: 1)).count > 0
            let digits = ns.substring(with: m.range(at: 2))
            let code: UInt32? = UInt32(digits, radix: isHex ? 16 : 10)
            if let c = code, let sc = Unicode.Scalar(c) {
                out += String(Character(sc))
            } else {
                out += ns.substring(with: m.range)
            }
            last = m.range.location + m.range.length
        }
        out += ns.substring(from: last)
        return out
    }

    private static func decode(_ s: String) -> String {
        var t = s
        if t.contains("&#") {
            t = decodeNumeric(t)
        }
        t = t.replacingOccurrences(of: "&nbsp;", with: " ")
        t = t.replacingOccurrences(of: "&quot;", with: "\"")
        t = t.replacingOccurrences(of: "&apos;", with: "'")
        t = t.replacingOccurrences(of: "&rsquo;", with: "'")
        t = t.replacingOccurrences(of: "&lsquo;", with: "'")
        t = t.replacingOccurrences(of: "&ldquo;", with: "\"")
        t = t.replacingOccurrences(of: "&rdquo;", with: "\"")
        t = t.replacingOccurrences(of: "&bull;", with: "•")
        t = t.replacingOccurrences(of: "&middot;", with: "·")
        t = t.replacingOccurrences(of: "&ndash;", with: "-")
        t = t.replacingOccurrences(of: "&mdash;", with: "-")
        t = t.replacingOccurrences(of: "&hellip;", with: "...")
        t = t.replacingOccurrences(of: "&lt;", with: "<")
        t = t.replacingOccurrences(of: "&gt;", with: ">")
        t = t.replacingOccurrences(of: "&amp;", with: "&")
        if t.contains("&#") {
            t = decodeNumeric(t)
        }
        return t
    }

    private static func tidy(_ s: String, _ maxLen: Int) -> String {
        var t = decode(s)
        if t.contains("<") && t.contains(">") {
            t = t.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        }
        t = t.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
        while t.contains("  ") {
            t = t.replacingOccurrences(of: "  ", with: " ")
        }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count > maxLen {
            t = String(t.prefix(maxLen)) + "…"
        }
        return t
    }

    private static func meta(_ html: String, _ key: String) -> String {
        let k = NSRegularExpression.escapedPattern(for: key)
        let p1 = "<meta[^>]+(?:property|name)\\s*=\\s*\"" + k + "\"[^>]*?content\\s*=\\s*\"([^\"]*)\""
        let p2 = "<meta[^>]+content\\s*=\\s*\"([^\"]*)\"[^>]*?(?:property|name)\\s*=\\s*\"" + k + "\""
        let ns = html as NSString
        for p in [p1, p2] {
            if let re = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) {
                if let m = re.firstMatch(in: html, options: [], range: NSRange(location: 0, length: ns.length)) {
                    if m.numberOfRanges > 1 {
                        let r = m.range(at: 1)
                        if r.location != NSNotFound {
                            return ns.substring(with: r)
                        }
                    }
                }
            }
        }
        return ""
    }

    /// Düzenli ifadenin ilk grubunu döndürür
    private static func firstMatch(_ text: String, _ pattern: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        if m.numberOfRanges < 2 { return nil }
        let r = m.range(at: 1)
        if r.location == NSNotFound { return nil }
        return ns.substring(with: r)
    }

    private func enrich(_ session: URLSession, _ site: LWSSite, _ user: String,
                        _ base: (Int, String)?, _ variant: Int, _ res: inout LWSResult) async {
        let rule = LeswesScan.infoRule(for: site)
        var body: String = ""
        if let b = base, b.0 > 0 {
            body = b.1
        }

        if let rule = rule, !rule.url.isEmpty {
            let u = rule.url.replacingOccurrences(of: "{}", with: user)
            var p: String? = nil
            if !rule.post.isEmpty {
                p = rule.post.replacingOccurrences(of: "{}", with: user)
            }
            let r = await fetchRaw(session, site, u, p, !rule.html, 2, variant)
            if let r = r {
                if r.0 >= 200 && r.0 < 300 {
                    body = r.1
                }
            }
        }
        if body.isEmpty { return }

        var vals: [String: String] = [:]
        let jsonObj: Any? = LeswesScan.parseJSON(body)
        if let obj = jsonObj {
            if let rule = rule, !rule.map.isEmpty {
                for f in LeswesScan.fieldKeys {
                    guard let paths = rule.map[f] else { continue }
                    for p in paths.split(separator: "|") {
                        let v = LeswesScan.text(LeswesScan.valueAt(obj, String(p)), f)
                        if !v.isEmpty {
                            vals[f] = v
                            break
                        }
                    }
                }
            } else {
                for f in LeswesScan.fieldKeys {
                    let keys = LeswesScan.genericKeys[f] ?? []
                    for k in keys {
                        if let v = LeswesScan.findKey(obj, k) {
                            let t = LeswesScan.text(v, f)
                            if !t.isEmpty {
                                vals[f] = t
                                break
                            }
                        }
                    }
                }
            }
        } else if body.lowercased().contains("<meta") {
            let html = String(body.prefix(200_000))
            var title = LeswesScan.decode(LeswesScan.meta(html, "og:title"))
            if let r = title.range(of: " • ") {
                title = String(title[title.startIndex..<r.lowerBound])
            }
            if !title.isEmpty { vals["display"] = title }
            var desc = LeswesScan.decode(LeswesScan.meta(html, "og:description"))
            if desc.isEmpty { desc = LeswesScan.decode(LeswesScan.meta(html, "description")) }
            if let fol = LeswesScan.firstMatch(desc, "([0-9][0-9.,]*[KkMm]?) Followers") {
                vals["followers"] = fol
                if let r = desc.range(of: " on Instagram: ") {
                    var b = String(desc[r.upperBound...])
                    b = b.trimmingCharacters(in: CharacterSet(charactersIn: "\"“” "))
                    desc = b
                } else if desc.contains("See Instagram photos and videos") {
                    desc = ""
                }
            }
            if !desc.isEmpty { vals["bio"] = desc }
            let img = LeswesScan.meta(html, "og:image")
            if !img.isEmpty { vals["avatar"] = img }
            let pu = LeswesScan.meta(html, "profile:username")
            if !pu.isEmpty { vals["handle"] = pu }
        }

        var uid = LeswesScan.tidy(vals["uid"] ?? "", 80)
        var handle = LeswesScan.tidy(vals["handle"] ?? "", 60)
        var display = LeswesScan.tidy(vals["display"] ?? "", 80)
        let bio = LeswesScan.tidy(vals["bio"] ?? "", 300)
        var avatar = (vals["avatar"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let followers = LeswesScan.tidy(vals["followers"] ?? "", 20)
        let created = LeswesScan.tidy(vals["created"] ?? "", 30)
        let location = LeswesScan.tidy(vals["location"] ?? "", 60)

        // "Ad (@kullanici)" biçimini ayır
        if let r = display.range(of: " (@"), display.hasSuffix(")") {
            let before = String(display[display.startIndex..<r.lowerBound])
            let inner = String(display[r.upperBound...].dropLast())
            if handle.isEmpty { handle = inner }
            display = before
        } else if display.hasPrefix("(@") && display.hasSuffix(")") {
            let inner = String(display.dropFirst(2).dropLast())
            if handle.isEmpty { handle = inner }
            display = ""
        }

        avatar = LeswesScan.decode(avatar)
        if avatar.hasPrefix("//") { avatar = "https:" + avatar }
        if !avatar.hasPrefix("http") { avatar = "" }
        if display.lowercased() == handle.lowercased() { display = "" }
        if display.lowercased() == site.name.lowercased() { display = "" }
        if uid.count > 80 { uid = "" }

        res.uid = uid
        res.handle = handle
        res.display = display
        res.bio = bio
        res.avatar = avatar
        res.followers = followers
        res.created = created
        res.location = location

        // Ek OSINT: bağlantılı hesaplar, e-posta, şirket, ek bilgiler
        let ex = lwsxExtra(name: site.name, url: site.url, e: site.e,
                           json: jsonObj, texts: [bio, display, vals["bio"] ?? ""])
        res.links = ex.links
        res.email = ex.email
        res.company = ex.company
        res.extra = ex.extra
    }

    // MARK: Site kontrolü

    private func check(_ session: URLSession, _ site: LWSSite, user: String, control: String) async -> LWSResult? {
        let link = site.profileURL(user)
        if Task.isCancelled { return nil }
        if !site.bad.isEmpty {
            for ch in user {
                if site.bad.contains(ch) {
                    return unknownResult(site, link, "Bu site bu isimdeki karakteri desteklemiyor")
                }
            }
        }

        var variant = 0
        var rr: (Int, String)? = nil
        var cr: (Int, String)? = nil
        var realState: LWSState = .unknown
        var ctrlState: LWSState = .unknown

        // Engellenirse farklı tarayıcı kimliğiyle en fazla 2 kez daha dene
        while true {
            let v = variant
            async let realFetch = fetch(session, site, user, v)
            async let ctrlFetch = fetch(session, site, control, v)
            let pair = await (realFetch, ctrlFetch)
            if Task.isCancelled { return nil }
            rr = pair.0
            cr = pair.1
            realState = evaluate(site, rr)
            ctrlState = evaluate(site, cr)
            if realState != .unknown && ctrlState != .unknown { break }
            if variant >= 2 { break }
            if !(LeswesScan.looksBlocked(rr) || LeswesScan.looksBlocked(cr)) { break }
            variant += 1
            try? await Task.sleep(nanoseconds: 700_000_000)
            if Task.isCancelled { return nil }
        }
        let used = variant

        if ctrlState == .found {
            return unknownResult(site, link, "Site her isme 'var' diyor, güvenilir sonuç alınamadı")
        }
        if ctrlState == .unknown || realState == .unknown {
            var why = "Beklenmeyen cevap"
            if LeswesScan.looksBlocked(rr) || LeswesScan.looksBlocked(cr) {
                why = "Bot koruması / engel"
            } else if (rr?.0 ?? 0) <= 0 || (cr?.0 ?? 0) <= 0 {
                why = "Bağlantı sorunu"
            }
            return unknownResult(site, link, why + " (" + codeNote(rr) + " / " + codeNote(cr) + ")")
        }
        if realState == .found {
            // Çift doğrulama: ikinci kez kontrol et
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return nil }
            let secondFetch = await fetch(session, site, user, used)
            let second = evaluate(site, secondFetch)
            if second != .found {
                return unknownResult(site, link, "Sonuç tutarsız çıktı, tekrar dene")
            }
            var noteText = "Profil bulundu (2 kez doğrulandı)"
            if used > 0 { noteText += " · yedek kimlikle" }
            var res = LWSResult(name: site.name, category: site.category, state: .found,
                                note: noteText, link: link)
            if !Task.isCancelled {
                await enrich(session, site, user, secondFetch, used, &res)
            }
            return res
        }
        return LWSResult(name: site.name, category: site.category, state: .notFound,
                         note: "Bu isimde profil yok", link: link)
    }

    /// Her site bitince onResult çağrılır. Sonunda sıralı tam liste döner.
    func run(username raw: String, onResult: @escaping @MainActor (LWSResult) -> Void) async throws -> [LWSResult] {
        let user = try LeswesScan.clean(raw)
        let control = LeswesScan.randomControl(like: user)
        let sites = lwsSites

        // Her taramada temiz bir oturum: çerezsiz, önbelleksiz
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 9
        cfg.timeoutIntervalForResource = 35
        cfg.httpMaximumConnectionsPerHost = 4
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.urlCache = nil
        cfg.httpCookieStorage = nil
        cfg.httpShouldSetCookies = false
        cfg.httpCookieAcceptPolicy = .never
        let session = URLSession(configuration: cfg, delegate: LWSNoRedirect(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        var results: [LWSResult] = []
        var index = 0
        let limit = 20

        await withTaskGroup(of: LWSResult?.self) { group in
            while index < min(limit, sites.count) {
                let s = sites[index]
                index += 1
                group.addTask { return await self.check(session, s, user: user, control: control) }
            }
            for await r in group {
                if let r = r {
                    results.append(r)
                    await onResult(r)
                }
                if Task.isCancelled {
                    group.cancelAll()
                } else if index < sites.count {
                    let s = sites[index]
                    index += 1
                    group.addTask { return await self.check(session, s, user: user, control: control) }
                }
            }
        }

        results.sort { a, b in
            let ia = lwsCategories.firstIndex(of: a.category) ?? 99
            let ib = lwsCategories.firstIndex(of: b.category) ?? 99
            if ia != ib { return ia < ib }
            return a.name < b.name
        }
        return results
    }
}
