import SwiftUI

// Ek siteler 8 (önek: lws8). Mevcut isimlerle çakışanlar otomatik elenir.

private func lws8Masto(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Sosyal", "https://" + host + "/@{}",
                   200, "profile:username", 404, "The page you are looking for isn't here.")
}

private func lws8Forum(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/u/{}.json",
                   200, "\"user\":", 404, "",
                   link: "https://" + host + "/u/{}")
}

private func lws8Wiki(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Diğer",
                   "https://" + host + "/w/api.php?action=query&list=users&ususers={}&format=json",
                   200, "\"userid\":", 200, "\"missing\"",
                   link: "https://" + host + "/wiki/User:{}")
}

private func lws8Git(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/api/v4/users?username={}",
                   200, "\"id\":", 200, "[]",
                   link: "https://" + host + "/{}")
}

private func lws8Gitea(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/api/v1/users/{}",
                   200, "\"id\":", 404, "",
                   link: "https://" + host + "/{}")
}

private func lws8Sub(_ name: String, _ cat: String, _ host: String) -> LWSSite {
    return LWSSite(name, cat, "https://{}." + host,
                   200, "", 404, "", bad: "._")
}

private func lws8Path(_ name: String, _ cat: String, _ url: String) -> LWSSite {
    return LWSSite(name, cat, url, 200, "", 404, "")
}

let lwsSitesExtra8: [LWSSite] = {
    var l: [LWSSite] = []

    // Mastodon sunucuları
    l.append(lws8Masto("Mastodon (mastodon.cloud)", "mastodon.cloud"))
    l.append(lws8Masto("Mastodon (social.tchncs.de)", "social.tchncs.de"))
    l.append(lws8Masto("Mastodon (norden.social)", "norden.social"))
    l.append(lws8Masto("Mastodon (det.social)", "det.social"))
    l.append(lws8Masto("Mastodon (mstdn.jp)", "mstdn.jp"))
    l.append(lws8Masto("Mastodon (pawoo.net)", "pawoo.net"))
    l.append(lws8Masto("Mastodon (social.coop)", "social.coop"))
    l.append(lws8Masto("Mastodon (toot.community)", "toot.community"))
    l.append(lws8Masto("Mastodon (mastodon.nl)", "mastodon.nl"))
    l.append(lws8Masto("Mastodon (c.im)", "c.im"))
    l.append(lws8Masto("Mastodon (todon.eu)", "todon.eu"))
    l.append(lws8Masto("Mastodon (masto.ai)", "masto.ai"))
    l.append(lws8Masto("Mastodon (mathstodon.xyz)", "mathstodon.xyz"))
    l.append(lws8Masto("Mastodon (journa.host)", "journa.host"))
    l.append(lws8Masto("Mastodon (kolektiva.social)", "kolektiva.social"))

    // Discourse forumları
    l.append(lws8Forum("Haskell Discourse", "discourse.haskell.org"))
    l.append(lws8Forum("OCaml Discuss", "discuss.ocaml.org"))
    l.append(lws8Forum("three.js Forum", "discourse.threejs.org"))
    l.append(lws8Forum("rclone Forum", "forum.rclone.org"))
    l.append(lws8Forum("openHAB Community", "community.openhab.org"))
    l.append(lws8Forum("Manjaro Forum", "forum.manjaro.org"))
    l.append(lws8Forum("Django Forum", "forum.djangoproject.com"))
    l.append(lws8Forum("Hugo Discourse", "discourse.gohugo.io"))
    l.append(lws8Forum("Cursor Forum", "forum.cursor.com"))
    l.append(lws8Forum("EndeavourOS Forum", "forum.endeavouros.com"))
    l.append(lws8Forum("Garuda Forum", "forum.garudalinux.org"))
    l.append(lws8Forum("n8n Community", "community.n8n.io"))
    l.append(lws8Forum("Streamlit Forum", "discuss.streamlit.io"))
    l.append(lws8Forum("HashiCorp Discuss", "discuss.hashicorp.com"))
    l.append(lws8Forum("LXC Forum", "discuss.linuxcontainers.org"))
    l.append(lws8Forum("OpenWrt Forum", "forum.openwrt.org"))
    l.append(lws8Forum("Render Community", "community.render.com"))

    // Wikimedia projeleri
    l.append(lws8Wiki("Wikipedia (CS)", "cs.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (FI)", "fi.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (HU)", "hu.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (EL)", "el.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (HE)", "he.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (ID)", "id.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (VI)", "vi.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (FA)", "fa.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (NO)", "no.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (DA)", "da.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (RO)", "ro.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (BG)", "bg.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (CA)", "ca.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (TH)", "th.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (HI)", "hi.wikipedia.org"))
    l.append(lws8Wiki("Wikipedia (SR)", "sr.wikipedia.org"))
    l.append(lws8Wiki("Simple English Wikipedia", "simple.wikipedia.org"))
    l.append(lws8Wiki("Wikinews (EN)", "en.wikinews.org"))
    l.append(lws8Wiki("Wikiversity (EN)", "en.wikiversity.org"))
    l.append(lws8Wiki("Meta-Wiki", "meta.wikimedia.org"))

    // GitLab ve Gitea sunucuları
    l.append(lws8Git("Xfce GitLab", "gitlab.xfce.org"))
    l.append(lws8Git("Wikimedia GitLab", "gitlab.wikimedia.org"))
    l.append(lws8Git("CERN GitLab", "gitlab.cern.ch"))
    l.append(lws8Git("GitGud", "gitgud.io"))
    l.append(lws8Git("Purism Source", "source.puri.sm"))
    l.append(lws8Git("Eclipse GitLab", "gitlab.eclipse.org"))
    l.append(lws8Gitea("NotABug", "notabug.org"))
    l.append(lws8Gitea("FSFE Git", "git.fsfe.org"))

    // Alt alan adlı siteler
    l.append(lws8Sub("Over-Blog", "Diğer", "over-blog.com"))
    l.append(lws8Sub("Ghost.io", "Diğer", "ghost.io"))
    l.append(lws8Sub("Hatena Blog", "Diğer", "hatenablog.com"))
    l.append(lws8Sub("Beehiiv", "Diğer", "beehiiv.com"))
    l.append(lws8Sub("Squarespace", "Diğer", "squarespace.com"))
    l.append(lws8Sub("Tilda", "Diğer", "tilda.ws"))
    l.append(lws8Sub("Surge.sh", "Yazılım", "surge.sh"))
    l.append(lws8Sub("Fly.dev", "Yazılım", "fly.dev"))
    l.append(lws8Sub("Render (onrender)", "Yazılım", "onrender.com"))
    l.append(lws8Sub("Heroku", "Yazılım", "herokuapp.com"))
    l.append(lws8Sub("GitLab Pages", "Yazılım", "gitlab.io"))
    l.append(lws8Sub("Bitbucket Pages", "Yazılım", "bitbucket.io"))
    l.append(lws8Sub("Neocities (alt alan)", "Diğer", "neocities.org"))
    l.append(lws8Sub("Tumblr (blog)", "Sosyal", "tumblr.com"))
    l.append(lws8Sub("Medium (alt alan)", "Diğer", "medium.com"))
    l.append(lws8Sub("Ning", "Sosyal", "ning.com"))
    l.append(lws8Sub("Skyrock", "Sosyal", "skyrock.com"))
    l.append(lws8Sub("Livedoor Blog", "Diğer", "livedoor.blog"))
    l.append(lws8Sub("Seesaa", "Diğer", "seesaa.net"))
    l.append(lws8Sub("FC2 Blog", "Diğer", "blog.fc2.com"))
    l.append(lws8Sub("Carbonmade", "Diğer", "carbonmade.com"))
    l.append(lws8Sub("Cargo", "Diğer", "cargo.site"))
    l.append(lws8Sub("Format", "Medya", "format.com"))
    l.append(lws8Sub("Pixieset", "Medya", "pixieset.com"))
    l.append(lws8Sub("Zenfolio", "Medya", "zenfolio.com"))
    l.append(lws8Sub("BOOTH", "Diğer", "booth.pm"))
    l.append(lws8Sub("Fanbox", "Diğer", "fanbox.cc"))
    l.append(lws8Sub("Pixnet", "Diğer", "pixnet.net"))
    l.append(lws8Sub("Podomatic", "Medya", "podomatic.com"))
    l.append(lws8Sub("Imgbb", "Medya", "imgbb.com"))

    // Sosyal
    l.append(lws8Path("Steemit", "Sosyal", "https://steemit.com/@{}"))
    l.append(lws8Path("Hive Blog", "Sosyal", "https://hive.blog/@{}"))
    l.append(lws8Path("PeakD", "Sosyal", "https://peakd.com/@{}"))
    l.append(lws8Path("Vero", "Sosyal", "https://vero.co/{}"))
    l.append(lws8Path("Foursquare", "Sosyal", "https://foursquare.com/{}"))
    l.append(lws8Path("Goodreads", "Sosyal", "https://www.goodreads.com/{}"))
    l.append(lws8Path("LibraryThing", "Sosyal", "https://www.librarything.com/profile/{}"))
    l.append(lws8Path("StoryGraph", "Sosyal", "https://app.thestorygraph.com/profile/{}"))
    l.append(lws8Path("RateYourMusic", "Sosyal", "https://rateyourmusic.com/~{}"))
    l.append(lws8Path("We Heart It", "Sosyal", "https://weheartit.com/{}"))
    l.append(lws8Path("Triller", "Sosyal", "https://triller.co/@{}"))
    l.append(lws8Path("ShareChat", "Sosyal", "https://sharechat.com/profile/{}"))
    l.append(lws8Path("Pillowfort", "Sosyal", "https://www.pillowfort.social/{}"))
    l.append(lws8Path("Plurk", "Sosyal", "https://www.plurk.com/{}"))
    l.append(lws8Path("Hubski", "Sosyal", "https://hubski.com/user/{}"))
    l.append(lws8Path("Slashdot", "Sosyal", "https://slashdot.org/~{}"))
    l.append(lws8Path("Couchsurfing", "Sosyal", "https://www.couchsurfing.com/people/{}"))
    l.append(lws8Path("Flipboard", "Sosyal", "https://flipboard.com/@{}"))
    l.append(lws8Path("Crunchbase", "Sosyal", "https://www.crunchbase.com/person/{}"))
    l.append(lws8Path("Instela", "Sosyal", "https://instela.com/{}"))
    l.append(lws8Path("Uludağ Sözlük", "Sosyal", "https://www.uludagsozluk.com/k/{}/"))
    l.append(lws8Path("LiveLib", "Sosyal", "https://www.livelib.ru/reader/{}"))
    l.append(lws8Path("Drive2", "Sosyal", "https://www.drive2.ru/users/{}/"))
    l.append(lws8Path("Zhihu", "Sosyal", "https://www.zhihu.com/people/{}"))
    l.append(lws8Path("Naver Blog", "Sosyal", "https://blog.naver.com/{}"))
    l.append(lws8Path("CSDN", "Sosyal", "https://blog.csdn.net/{}"))
    l.append(lws8Path("Skeb", "Sosyal", "https://skeb.jp/@{}"))
    l.append(lws8Path("Strava", "Sosyal", "https://www.strava.com/athletes/{}"))
    l.append(lws8Path("AllTrails", "Sosyal", "https://www.alltrails.com/members/{}"))
    l.append(lws8Path("MyFitnessPal", "Sosyal", "https://www.myfitnesspal.com/profile/{}"))
    l.append(lws8Path("BoardGameGeek", "Sosyal", "https://boardgamegeek.com/user/{}"))

    // Bağlantı sayfaları
    l.append(lws8Path("Beacons", "Diğer", "https://beacons.ai/{}"))
    l.append(lws8Path("Lnk.bio", "Diğer", "https://lnk.bio/{}"))
    l.append(lws8Path("Campsite.bio", "Diğer", "https://campsite.bio/{}"))
    l.append(lws8Path("Taplink", "Diğer", "https://taplink.cc/{}"))
    l.append(lws8Path("Koji", "Diğer", "https://withkoji.com/@{}"))
    l.append(lws8Path("AllMyLinks", "Diğer", "https://allmylinks.com/{}"))
    l.append(lws8Path("Stan Store", "Diğer", "https://stan.store/{}"))
    l.append(lws8Path("Hoo.be", "Diğer", "https://hoo.be/{}"))
    l.append(lws8Path("Bento", "Diğer", "https://bento.me/{}"))
    l.append(lws8Path("Read.cv", "Diğer", "https://read.cv/{}"))
    l.append(lws8Path("Venmo", "Diğer", "https://account.venmo.com/u/{}"))
    l.append(lws8Path("PayPal.me", "Diğer", "https://www.paypal.me/{}"))

    // Medya
    l.append(lws8Path("Soundgasm", "Medya", "https://soundgasm.net/u/{}"))
    l.append(lws8Path("Audioboom", "Medya", "https://audioboom.com/{}"))
    l.append(lws8Path("Trovo", "Medya", "https://trovo.live/s/{}"))
    l.append(lws8Path("DLive", "Medya", "https://dlive.tv/{}"))
    l.append(lws8Path("Picarto", "Medya", "https://picarto.tv/{}"))
    l.append(lws8Path("Piczel", "Medya", "https://piczel.tv/gallery/{}"))
    l.append(lws8Path("Internet Archive", "Medya", "https://archive.org/details/@{}"))
    l.append(lws8Path("Tapas", "Medya", "https://tapas.io/{}"))
    l.append(lws8Path("Lospec", "Medya", "https://lospec.com/{}"))
    l.append(lws8Path("Pixilart", "Medya", "https://www.pixilart.com/{}"))
    l.append(lws8Path("CGTrader", "Medya", "https://www.cgtrader.com/{}"))
    l.append(lws8Path("Coroflot", "Medya", "https://www.coroflot.com/{}"))
    l.append(lws8Path("99designs", "Medya", "https://99designs.com/profiles/{}"))

    // Oyun
    l.append(lws8Path("PSNProfiles", "Oyun", "https://psnprofiles.com/{}"))
    l.append(lws8Path("TrueAchievements", "Oyun", "https://www.trueachievements.com/gamer/{}"))
    l.append(lws8Path("Exophase", "Oyun", "https://www.exophase.com/user/{}/"))
    l.append(lws8Path("Minecraft Forum", "Oyun", "https://www.minecraftforum.net/members/{}"))

    // Yazılım
    l.append(lws8Path("Hackernoon", "Yazılım", "https://hackernoon.com/u/{}"))
    l.append(lws8Path("OpenUserJS", "Yazılım", "https://openuserjs.org/users/{}"))
    l.append(lws8Path("Libraries.io", "Yazılım", "https://libraries.io/github/{}"))
    l.append(lws8Path("Clojars", "Yazılım", "https://clojars.org/users/{}"))
    l.append(lws8Path("Daily.dev", "Yazılım", "https://app.daily.dev/{}"))
    l.append(lws8Path("Showwcase", "Yazılım", "https://www.showwcase.com/{}"))
    l.append(lws8Path("HackerEarth", "Yazılım", "https://www.hackerearth.com/@{}"))
    l.append(lws8Path("SPOJ", "Yazılım", "https://www.spoj.com/users/{}/"))
    l.append(lws8Path("Kattis", "Yazılım", "https://open.kattis.com/users/{}"))
    l.append(lws8Path("DMOJ", "Yazılım", "https://dmoj.ca/user/{}"))
    l.append(lws8Path("CodeChef", "Yazılım", "https://www.codechef.com/users/{}"))
    l.append(lws8Path("GeeksforGeeks", "Yazılım", "https://auth.geeksforgeeks.org/user/{}"))
    l.append(lws8Path("Edabit", "Yazılım", "https://edabit.com/user/{}"))
    l.append(lws8Path("Frontend Mentor", "Yazılım", "https://www.frontendmentor.io/profile/{}"))
    l.append(lws8Path("StackBlitz", "Yazılım", "https://stackblitz.com/@{}"))

    return l
}()
