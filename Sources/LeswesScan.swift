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

    func apiURL(_ user: String) -> String {
        return url.replacingOccurrences(of: "{}", with: user)
    }

    func postBody(_ user: String) -> String? {
        guard let p = post else { return nil }
        return p.replacingOccurrences(of: "{}", with: user)
    }

    func profileURL(_ user: String) -> String {
        return (link ?? url).replacingOccurrences(of: "{}", with: user)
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

// MARK: - Site listesi (138)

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

    // --- Yeni ---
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
    LWSSite("Twitch", "Medya", "https://passport.twitch.tv/usernames/{}",
            200, "", 204, "", link: "https://www.twitch.tv/{}"),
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

    // --- Yeni ---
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

    // --- Yeni ---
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

    // --- Yeni ---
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

    // --- Yeni ---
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

let lwsSites: [LWSSite] = lwsSosyal + lwsMedya + lwsOyun + lwsYazilim + lwsDiger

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

    private static let pool: [LWSProfile] = [chromeWin, chromeMac, edgeWin, safariMac]

    /// Aynı site için gerçek ve kontrol isteği hep aynı kimliği kullanır
    private static func profile(for site: LWSSite) -> LWSProfile {
        if site.ff { return firefoxLinux }
        var sum = 0
        for u in site.name.unicodeScalars {
            sum += Int(u.value)
        }
        return pool[sum % pool.count]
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
        "verify you are human"
    ]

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

    // MARK: İstek

    private func makeRequest(_ site: LWSSite, _ url: URL, _ name: String) -> URLRequest {
        var req = URLRequest(url: url)
        req.timeoutInterval = 9
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.httpShouldHandleCookies = false

        let p = LeswesScan.profile(for: site)
        req.setValue(p.ua, forHTTPHeaderField: "User-Agent")
        req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        for h in p.hints {
            req.setValue(h.1, forHTTPHeaderField: h.0)
        }

        if site.isAPI {
            req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        } else {
            req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
                         forHTTPHeaderField: "Accept")
            req.setValue("1", forHTTPHeaderField: "Upgrade-Insecure-Requests")
            req.setValue("document", forHTTPHeaderField: "Sec-Fetch-Dest")
            req.setValue("navigate", forHTTPHeaderField: "Sec-Fetch-Mode")
            req.setValue("none", forHTTPHeaderField: "Sec-Fetch-Site")
            req.setValue("?1", forHTTPHeaderField: "Sec-Fetch-User")
        }

        if let body = site.postBody(name) {
            req.httpMethod = "POST"
            req.httpBody = body.data(using: .utf8)
            req.setValue(site.form ? "application/x-www-form-urlencoded" : "application/json",
                         forHTTPHeaderField: "Content-Type")
            if let scheme = url.scheme, let host = url.host {
                let origin = scheme + "://" + host
                req.setValue(origin, forHTTPHeaderField: "Origin")
                req.setValue(origin + "/", forHTTPHeaderField: "Referer")
            }
            req.setValue("empty", forHTTPHeaderField: "Sec-Fetch-Dest")
            req.setValue("cors", forHTTPHeaderField: "Sec-Fetch-Mode")
            req.setValue("same-origin", forHTTPHeaderField: "Sec-Fetch-Site")
        }
        return req
    }

    private func fetch(_ session: URLSession, _ site: LWSSite, _ name: String) async -> (Int, String)? {
        guard let url = URL(string: site.apiURL(name)) else { return nil }
        for attempt in 0..<3 {
            if Task.isCancelled { return nil }
            let req = makeRequest(site, url, name)
            do {
                let (data, resp) = try await session.data(for: req)
                let http = resp as? HTTPURLResponse
                let code = http?.statusCode ?? 0
                if (code == 429 || code >= 500) && attempt < 2 {
                    var wait: UInt64 = 1_200_000_000 * UInt64(attempt + 1)
                    if let ra = http?.value(forHTTPHeaderField: "Retry-After"), let secs = Double(ra) {
                        wait = UInt64(min(max(secs, 0.5), 4.0) * 1_000_000_000)
                    }
                    try? await Task.sleep(nanoseconds: wait)
                    continue
                }
                let text = String(decoding: data.prefix(400_000), as: UTF8.self)
                return (code, text)
            } catch {
                if attempt < 2 {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
        }
        return nil
    }

    // MARK: Karar

    private func evaluate(_ site: LWSSite, _ r: (Int, String)?) -> LWSState {
        guard let r = r else { return .unknown }
        let code = r.0
        let body = r.1
        let head = body.prefix(4000).lowercased()
        for marker in LeswesScan.blockMarkers {
            if head.contains(marker) { return .unknown }
        }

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
        if let r = r { return "HTTP \(r.0)" }
        return "bağlantı yok"
    }

    private func unknownResult(_ site: LWSSite, _ link: String, _ note: String) -> LWSResult {
        return LWSResult(name: site.name, category: site.category, state: .unknown, note: note, link: link)
    }

    private func check(_ session: URLSession, _ site: LWSSite, user: String, control: String) async -> LWSResult {
        let link = site.profileURL(user)
        if Task.isCancelled {
            return unknownResult(site, link, "Tarama iptal edildi")
        }
        if !site.bad.isEmpty {
            for ch in user {
                if site.bad.contains(ch) {
                    return unknownResult(site, link, "Bu site bu isimdeki karakteri desteklemiyor")
                }
            }
        }

        async let realFetch = fetch(session, site, user)
        async let ctrlFetch = fetch(session, site, control)
        let (rr, cr) = await (realFetch, ctrlFetch)
        let realState = evaluate(site, rr)
        let ctrlState = evaluate(site, cr)

        if ctrlState == .found {
            return unknownResult(site, link, "Site her isme 'var' diyor, güvenilir sonuç alınamadı")
        }
        if ctrlState == .unknown || realState == .unknown {
            return unknownResult(site, link,
                                 "Site cevap vermedi, engelledi veya beklenmeyen cevap verdi (\(codeNote(rr)) / \(codeNote(cr)))")
        }
        if realState == .found {
            // Çift doğrulama: ikinci kez kontrol et
            try? await Task.sleep(nanoseconds: 400_000_000)
            let secondFetch = await fetch(session, site, user)
            let second = evaluate(site, secondFetch)
            if second != .found {
                return unknownResult(site, link, "Sonuç tutarsız çıktı, tekrar dene")
            }
            return LWSResult(name: site.name, category: site.category, state: .found,
                             note: "Profil bulundu (2 kez doğrulandı)", link: link)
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
        cfg.timeoutIntervalForResource = 20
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
        let limit = 12

        await withTaskGroup(of: LWSResult.self) { group in
            while index < min(limit, sites.count) {
                let s = sites[index]
                index += 1
                group.addTask { return await self.check(session, s, user: user, control: control) }
            }
            for await r in group {
                results.append(r)
                await onResult(r)
                if index < sites.count {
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
