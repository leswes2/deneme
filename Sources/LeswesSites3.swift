import SwiftUI

private func lws3Masto(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Sosyal", "https://" + host + "/@{}",
                   200, "profile:username", 404,
                   "The page you are looking for isn't here.")
}

private func lws3Lemmy(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Sosyal", "https://" + host + "/api/v3/user?username={}",
                   200, "\"person_view\"", 0, "couldnt_find",
                   link: "https://" + host + "/u/{}")
}

private func lws3Wiki(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Diğer",
                   "https://" + host + "/w/api.php?action=query&list=users&ususers={}&format=json",
                   200, "\"userid\":", 200, "\"missing\"",
                   link: "https://" + host + "/wiki/User:{}")
}

private func lws3Disc(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/u/{}.json",
                   200, "\"user\":{", 404, "\"errors\"",
                   link: "https://" + host + "/u/{}")
}

let lwsSitesExtra3: [LWSSite] = {
    var l: [LWSSite] = []

    let mastoList: [(String, String)] = [
        ("Mastodon (mastodon.world)", "mastodon.world"),
        ("Mastodon (mstdn.jp)", "mstdn.jp"),
        ("Mastodon (techhub.social)", "techhub.social"),
        ("Mastodon (social.tchncs.de)", "social.tchncs.de"),
        ("Mastodon (universeodon.com)", "universeodon.com"),
        ("Mastodon (mastodon.art)", "mastodon.art"),
        ("Mastodon (sfba.social)", "sfba.social")
    ]
    for h in mastoList {
        l.append(lws3Masto(h.0, h.1))
    }

    let lemmyList: [(String, String)] = [
        ("Lemmy (lemmy.ca)", "lemmy.ca"),
        ("Lemmy (sh.itjust.works)", "sh.itjust.works"),
        ("Lemmy (lemm.ee)", "lemm.ee"),
        ("Lemmy (feddit.de)", "feddit.de"),
        ("Lemmy (lemmy.zip)", "lemmy.zip"),
        ("Lemmy (discuss.tchncs.de)", "discuss.tchncs.de"),
        ("Lemmy (slrpnk.net)", "slrpnk.net"),
        ("Lemmy (lemmygrad.ml)", "lemmygrad.ml")
    ]
    for h in lemmyList {
        l.append(lws3Lemmy(h.0, h.1))
    }

    let wikiList: [(String, String)] = [
        ("Wiktionary (EN)", "en.wiktionary.org"),
        ("Wikibooks (EN)", "en.wikibooks.org"),
        ("Wikiquote (EN)", "en.wikiquote.org"),
        ("Wikisource (EN)", "en.wikisource.org"),
        ("Wikivoyage (EN)", "en.wikivoyage.org"),
        ("Wikispecies", "species.wikimedia.org"),
        ("Wikipedia (IT)", "it.wikipedia.org"),
        ("Wikipedia (JA)", "ja.wikipedia.org"),
        ("Wikipedia (PT)", "pt.wikipedia.org"),
        ("Wikipedia (NL)", "nl.wikipedia.org"),
        ("Wikipedia (PL)", "pl.wikipedia.org"),
        ("Wikipedia (ZH)", "zh.wikipedia.org"),
        ("Wikipedia (UK)", "uk.wikipedia.org"),
        ("Wikipedia (AR)", "ar.wikipedia.org")
    ]
    for h in wikiList {
        l.append(lws3Wiki(h.0, h.1))
    }

    let discList: [(String, String)] = [
        ("Three.js Forum", "discourse.threejs.org"),
        ("Fly.io Community", "community.fly.io"),
        ("Elastic Discuss", "discuss.elastic.co"),
        ("Django Forum", "forum.djangoproject.com"),
        ("Garuda Linux Forum", "forum.garudalinux.org"),
        ("OCaml Discuss", "discuss.ocaml.org"),
        ("Julia Discourse", "discourse.julialang.org"),
        ("HashiCorp Discuss", "discuss.hashicorp.com"),
        ("Manjaro Forum", "forum.manjaro.org"),
        ("EndeavourOS Forum", "forum.endeavouros.com"),
        ("Linux Containers Discuss", "discuss.linuxcontainers.org"),
        ("Grafana Community", "community.grafana.com"),
        ("n8n Community", "community.n8n.io"),
        ("Haskell Discourse", "discourse.haskell.org"),
        ("Rust Internals", "internals.rust-lang.org"),
        ("Homebrew Discussions", "discourse.brew.sh"),
        ("Kotlin Discuss", "discuss.kotlinlang.org"),
        ("Bubble Forum", "forum.bubble.io"),
        ("Sublime Text Forum", "forum.sublimetext.com"),
        ("ROS Discourse", "discourse.ros.org"),
        ("GNOME Discourse", "discourse.gnome.org"),
        ("Snapcraft Forum", "forum.snapcraft.io"),
        ("Nextcloud Help", "help.nextcloud.com"),
        ("OpenWrt Forum", "forum.openwrt.org"),
        ("Processing Discourse", "discourse.processing.org"),
        ("IPFS Discuss", "discuss.ipfs.tech"),
        ("Mattermost Forum", "forum.mattermost.com"),
        ("Logseq Discuss", "discuss.logseq.com"),
        ("Anki Forums", "forums.ankiweb.net"),
        ("Gradle Discuss", "discuss.gradle.org"),
        ("WaniKani Community", "community.wanikani.com")
    ]
    for h in discList {
        l.append(lws3Disc(h.0, h.1))
    }

    // Sadece HTTP koduna dayanan siteler (var = 200, yok = 404)
    let plain: [(String, String, String)] = [
        ("Gab", "Sosyal", "https://gab.com/{}"),
        ("Minds", "Sosyal", "https://www.minds.com/{}/"),
        ("MeWe", "Sosyal", "https://mewe.com/i/{}"),
        ("Quora", "Sosyal", "https://www.quora.com/profile/{}"),
        ("Disqus", "Sosyal", "https://disqus.com/by/{}/"),
        ("Flipboard", "Sosyal", "https://flipboard.com/@{}"),
        ("Foursquare", "Sosyal", "https://foursquare.com/{}"),
        ("Ask.fm", "Sosyal", "https://ask.fm/{}"),
        ("CuriousCat", "Sosyal", "https://curiouscat.live/{}"),
        ("Wykop", "Sosyal", "https://wykop.pl/ludzie/{}"),
        ("Pikabu", "Sosyal", "https://pikabu.ru/@{}"),
        ("Steemit", "Sosyal", "https://steemit.com/@{}"),
        ("Hive Blog", "Sosyal", "https://hive.blog/@{}"),
        ("Odysee", "Sosyal", "https://odysee.com/@{}"),
        ("BitChute", "Sosyal", "https://www.bitchute.com/channel/{}/"),
        ("Gettr", "Sosyal", "https://gettr.com/user/{}"),
        ("Kik", "Sosyal", "https://kik.me/{}"),
        ("Pixelfed", "Sosyal", "https://pixelfed.social/{}"),

        ("Imgur", "Medya", "https://imgur.com/user/{}"),
        ("Smule", "Medya", "https://www.smule.com/{}"),
        ("Audius", "Medya", "https://audius.co/{}"),
        ("Likee", "Medya", "https://likee.video/@{}"),
        ("Pexels", "Medya", "https://www.pexels.com/@{}"),
        ("Pixabay", "Medya", "https://pixabay.com/users/{}/"),
        ("500px", "Medya", "https://500px.com/p/{}"),
        ("Lomography", "Medya", "https://www.lomography.com/homes/{}"),
        ("Internet Archive", "Medya", "https://archive.org/details/@{}"),
        ("MusicBrainz", "Medya", "https://musicbrainz.org/user/{}"),
        ("TMDb", "Medya", "https://www.themoviedb.org/u/{}"),
        ("Anime-Planet", "Medya", "https://www.anime-planet.com/users/{}"),
        ("LibraryThing", "Medya", "https://www.librarything.com/profile/{}"),
        ("AO3", "Medya", "https://archiveofourown.org/users/{}"),
        ("FanFiction.net", "Medya", "https://www.fanfiction.net/~{}"),
        ("Scribd", "Medya", "https://www.scribd.com/{}"),
        ("SlideShare", "Medya", "https://www.slideshare.net/{}"),
        ("Issuu", "Medya", "https://issuu.com/{}"),
        ("Mixlr", "Medya", "https://mixlr.com/{}/"),
        ("HearThis.at", "Medya", "https://hearthis.at/{}/"),

        ("IndieDB", "Oyun", "https://www.indiedb.com/members/{}"),
        ("ModDB", "Oyun", "https://www.moddb.com/members/{}"),
        ("CurseForge", "Oyun", "https://www.curseforge.com/members/{}"),
        ("Thingiverse", "Oyun", "https://www.thingiverse.com/{}/designs"),
        ("GameFAQs", "Oyun", "https://gamefaqs.gamespot.com/community/{}"),
        ("Giant Bomb", "Oyun", "https://www.giantbomb.com/profile/{}/"),
        ("Pokemon Showdown", "Oyun", "https://pokemonshowdown.com/users/{}"),
        ("Lutris", "Oyun", "https://lutris.net/user/{}"),
        ("GOG", "Oyun", "https://www.gog.com/u/{}"),

        ("Glitch", "Yazılım", "https://glitch.com/@{}"),
        ("Observable", "Yazılım", "https://observablehq.com/@{}"),
        ("JSFiddle", "Yazılım", "https://jsfiddle.net/user/{}/"),
        ("CodeSandbox", "Yazılım", "https://codesandbox.io/u/{}"),
        ("HackerRank", "Yazılım", "https://www.hackerrank.com/profile/{}"),
        ("HackerEarth", "Yazılım", "https://www.hackerearth.com/@{}/"),
        ("CodeChef", "Yazılım", "https://www.codechef.com/users/{}"),
        ("SPOJ", "Yazılım", "https://www.spoj.com/users/{}/"),
        ("Root-Me", "Yazılım", "https://www.root-me.org/{}"),
        ("Packagist", "Yazılım", "https://packagist.org/users/{}/"),
        ("Anaconda", "Yazılım", "https://anaconda.org/{}"),
        ("Hex.pm", "Yazılım", "https://hex.pm/users/{}"),
        ("Clojars", "Yazılım", "https://clojars.org/users/{}"),
        ("Open Hub", "Yazılım", "https://openhub.net/accounts/{}"),
        ("GitHub Gist", "Yazılım", "https://gist.github.com/{}"),
        ("Slashdot", "Yazılım", "https://slashdot.org/~{}"),
        ("Indie Hackers", "Yazılım", "https://www.indiehackers.com/{}"),
        ("Wellfound", "Yazılım", "https://wellfound.com/u/{}"),
        ("Arduino Project Hub", "Yazılım", "https://projecthub.arduino.cc/{}"),
        ("Weights & Biases", "Yazılım", "https://wandb.ai/{}"),
        ("Civitai", "Yazılım", "https://civitai.com/user/{}"),
        ("WordPress.org", "Yazılım", "https://profiles.wordpress.org/{}/"),
        ("Drupal", "Yazılım", "https://www.drupal.org/u/{}"),
        ("NotABug", "Yazılım", "https://notabug.org/{}"),
        ("Pling", "Yazılım", "https://www.pling.com/u/{}/"),
        ("MetaCPAN", "Yazılım", "https://metacpan.org/author/{}")
    ]
    for p in plain {
        l.append(LWSSite(p.0, p.1, p.2, 200, "", 404, ""))
    }

    // Alt alan adı kullanan siteler (nokta/alt çizgi desteklemez)
    l.append(LWSSite("Dreamwidth", "Sosyal", "https://{}.dreamwidth.org",
                     200, "", 404, "", bad: "._"))
    l.append(LWSSite("GitHub Pages", "Yazılım", "https://{}.github.io",
                     200, "", 404, "", bad: "._"))

    // JSON cevap veren siteler
    l.append(LWSSite("Modrinth", "Oyun", "https://api.modrinth.com/v2/user/{}",
                     200, "\"id\":", 404, "",
                     link: "https://modrinth.com/user/{}"))
    l.append(LWSSite("TETR.IO", "Oyun", "https://ch.tetr.io/api/users/{}",
                     200, "\"success\":true", 0, "\"success\":false",
                     link: "https://ch.tetr.io/u/{}"))

    return l
}()
