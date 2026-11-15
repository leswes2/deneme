import SwiftUI

// Ek siteler 6 (önek: lws6). Mevcut isimlerle çakışanlar otomatik elenir.

private func lws6Masto(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Sosyal", "https://" + host + "/@{}",
                   200, "profile:username", 404, "The page you are looking for isn't here.")
}

private func lws6Lemmy(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Sosyal", "https://" + host + "/api/v3/user?username={}",
                   200, "\"person_view\"", 0, "couldnt_find",
                   link: "https://" + host + "/u/{}")
}

private func lws6Forum(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/u/{}.json",
                   200, "\"user\":", 404, "",
                   link: "https://" + host + "/u/{}")
}

private func lws6Git(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/api/v4/users?username={}",
                   200, "\"id\":", 200, "[]",
                   link: "https://" + host + "/{}")
}

private func lws6Wiki(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Diğer",
                   "https://" + host + "/w/api.php?action=query&list=users&ususers={}&format=json",
                   200, "\"userid\":", 200, "\"missing\"",
                   link: "https://" + host + "/wiki/User:{}")
}

private func lws6Sub(_ name: String, _ cat: String, _ host: String) -> LWSSite {
    return LWSSite(name, cat, "https://{}." + host,
                   200, "", 404, "", bad: "._")
}

private func lws6Path(_ name: String, _ cat: String, _ url: String) -> LWSSite {
    return LWSSite(name, cat, url, 200, "", 404, "")
}

let lwsSitesExtra6: [LWSSite] = {
    var l: [LWSSite] = []

    // Mastodon sunucuları
    l.append(lws6Masto("Fosstodon", "fosstodon.org"))
    l.append(lws6Masto("Hachyderm", "hachyderm.io"))
    l.append(lws6Masto("Mastodon (mas.to)", "mas.to"))
    l.append(lws6Masto("Mastodon (mastodon.online)", "mastodon.online"))
    l.append(lws6Masto("Mastodon (techhub.social)", "techhub.social"))
    l.append(lws6Masto("Mastodon (chaos.social)", "chaos.social"))
    l.append(lws6Masto("Mastodon (mastodon.world)", "mastodon.world"))
    l.append(lws6Masto("Mastodon (sigmoid.social)", "sigmoid.social"))
    l.append(lws6Masto("Mastodon (ioc.exchange)", "ioc.exchange"))
    l.append(lws6Masto("Mastodon (universeodon.com)", "universeodon.com"))

    // Lemmy sunucuları
    l.append(lws6Lemmy("Lemmy (lemmy.ml)", "lemmy.ml"))
    l.append(lws6Lemmy("Lemmy (sh.itjust.works)", "sh.itjust.works"))
    l.append(lws6Lemmy("Lemmy (feddit.de)", "feddit.de"))
    l.append(lws6Lemmy("Lemmy (lemmy.ca)", "lemmy.ca"))
    l.append(lws6Lemmy("Lemmy (beehaw.org)", "beehaw.org"))
    l.append(lws6Lemmy("Lemmy (lemm.ee)", "lemm.ee"))

    // Discourse forumları
    l.append(lws6Forum("Discourse Meta", "meta.discourse.org"))
    l.append(lws6Forum("Mozilla Discourse", "discourse.mozilla.org"))
    l.append(lws6Forum("Ubuntu Discourse", "discourse.ubuntu.com"))
    l.append(lws6Forum("Rust Users Forum", "users.rust-lang.org"))
    l.append(lws6Forum("Rust Internals", "internals.rust-lang.org"))
    l.append(lws6Forum("Swift Forums", "forums.swift.org"))
    l.append(lws6Forum("Home Assistant Community", "community.home-assistant.io"))
    l.append(lws6Forum("OpenAI Community", "community.openai.com"))
    l.append(lws6Forum("Docker Forums", "forums.docker.com"))
    l.append(lws6Forum("Obsidian Forum", "forum.obsidian.md"))
    l.append(lws6Forum("Cloudflare Community", "community.cloudflare.com"))
    l.append(lws6Forum("Fedora Discussion", "discussion.fedoraproject.org"))

    // GitLab sunucuları
    l.append(lws6Git("GNOME GitLab", "gitlab.gnome.org"))
    l.append(lws6Git("KDE Invent", "invent.kde.org"))
    l.append(lws6Git("Debian Salsa", "salsa.debian.org"))
    l.append(lws6Git("Framagit", "framagit.org"))
    l.append(lws6Git("freedesktop GitLab", "gitlab.freedesktop.org"))
    l.append(lws6Git("Arch GitLab", "gitlab.archlinux.org"))
    l.append(lws6Git("Haskell GitLab", "gitlab.haskell.org"))

    // Wikimedia projeleri
    l.append(lws6Wiki("Wikipedia (DE)", "de.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (FR)", "fr.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (ES)", "es.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (RU)", "ru.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (IT)", "it.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (PT)", "pt.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (TR)", "tr.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (JA)", "ja.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (ZH)", "zh.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (NL)", "nl.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (PL)", "pl.wikipedia.org"))
    l.append(lws6Wiki("Wikipedia (SV)", "sv.wikipedia.org"))
    l.append(lws6Wiki("Wikimedia Commons", "commons.wikimedia.org"))
    l.append(lws6Wiki("Wikidata", "www.wikidata.org"))

    // Alt alan adlı siteler
    l.append(lws6Sub("Podbean", "Medya", "podbean.com"))
    l.append(lws6Sub("SmugMug", "Medya", "smugmug.com"))
    l.append(lws6Sub("Dreamwidth", "Sosyal", "dreamwidth.org"))
    l.append(lws6Sub("Tistory", "Diğer", "tistory.com"))
    l.append(lws6Sub("Weebly", "Diğer", "weebly.com"))
    l.append(lws6Sub("Typepad", "Diğer", "typepad.com"))

    // Sosyal
    l.append(lws6Path("Ask.fm", "Sosyal", "https://ask.fm/{}"))
    l.append(lws6Path("Ello", "Sosyal", "https://ello.co/{}"))
    l.append(lws6Path("Disqus", "Sosyal", "https://disqus.com/by/{}/"))
    l.append(lws6Path("Pikabu", "Sosyal", "https://pikabu.ru/@{}"))
    l.append(lws6Path("V2EX", "Sosyal", "https://www.v2ex.com/member/{}"))
    l.append(lws6Path("Wykop", "Sosyal", "https://www.wykop.pl/ludzie/{}"))
    l.append(lws6Path("Douban", "Sosyal", "https://www.douban.com/people/{}/"))
    l.append(lws6Path("Ekşi Sözlük", "Sosyal", "https://eksisozluk.com/biri/{}"))
    l.append(lws6Path("Micro.blog", "Sosyal", "https://micro.blog/{}"))
    l.append(lws6Path("Peerlist", "Sosyal", "https://peerlist.io/{}"))
    l.append(lws6Path("Solo.to", "Sosyal", "https://solo.to/{}"))
    l.append(lws6Path("Bio.link", "Sosyal", "https://bio.link/{}"))

    // Medya
    l.append(lws6Path("Hearthis.at", "Medya", "https://hearthis.at/{}/"))
    l.append(lws6Path("Freesound", "Medya", "https://freesound.org/people/{}/"))
    l.append(lws6Path("MusicBrainz", "Medya", "https://musicbrainz.org/user/{}"))
    l.append(lws6Path("500px", "Medya", "https://500px.com/p/{}"))
    l.append(lws6Path("Pexels", "Medya", "https://www.pexels.com/@{}"))
    l.append(lws6Path("Issuu", "Medya", "https://issuu.com/{}"))
    l.append(lws6Path("SlideShare", "Medya", "https://www.slideshare.net/{}"))
    l.append(lws6Path("TMDB", "Medya", "https://www.themoviedb.org/u/{}"))
    l.append(lws6Path("Archive of Our Own", "Medya", "https://archiveofourown.org/users/{}"))

    // Oyun
    l.append(lws6Path("GOG", "Oyun", "https://www.gog.com/u/{}"))
    l.append(lws6Path("ModDB", "Oyun", "https://www.moddb.com/members/{}"))
    l.append(lws6Path("IndieDB", "Oyun", "https://www.indiedb.com/members/{}"))
    l.append(lws6Path("Planet Minecraft", "Oyun", "https://www.planetminecraft.com/member/{}/"))
    l.append(lws6Path("GameFAQs", "Oyun", "https://gamefaqs.gamespot.com/community/{}"))
    l.append(lws6Path("Metacritic", "Oyun", "https://www.metacritic.com/user/{}/"))
    l.append(lws6Path("OpenGameArt", "Oyun", "https://opengameart.org/users/{}"))

    // Yazılım
    l.append(LWSSite("HackerRank", "Yazılım",
                     "https://www.hackerrank.com/rest/contests/master/hackers/{}/profile",
                     200, "\"model\":", 404, "",
                     link: "https://www.hackerrank.com/profile/{}"))
    l.append(lws6Path("GitHub Gist", "Yazılım", "https://gist.github.com/{}"))
    l.append(lws6Path("Observable", "Yazılım", "https://observablehq.com/@{}"))
    l.append(lws6Path("CodeSandbox", "Yazılım", "https://codesandbox.io/u/{}"))
    l.append(lws6Path("JSFiddle", "Yazılım", "https://jsfiddle.net/user/{}/"))
    l.append(lws6Path("Packagist", "Yazılım", "https://packagist.org/users/{}/"))
    l.append(lws6Path("MetaCPAN", "Yazılım", "https://metacpan.org/author/{}"))
    l.append(lws6Path("Hex.pm", "Yazılım", "https://hex.pm/users/{}"))
    l.append(lws6Path("Anaconda", "Yazılım", "https://anaconda.org/{}"))
    l.append(lws6Path("OpenHub", "Yazılım", "https://openhub.net/accounts/{}"))
    l.append(lws6Path("Pagure", "Yazılım", "https://pagure.io/user/{}"))
    l.append(lws6Path("WordPress.org Profil", "Yazılım", "https://profiles.wordpress.org/{}/"))
    l.append(lws6Path("Drupal", "Yazılım", "https://www.drupal.org/u/{}"))
    l.append(lws6Path("Root-Me", "Yazılım", "https://www.root-me.org/{}?lang=en"))
    l.append(lws6Path("PentesterLab", "Yazılım", "https://pentesterlab.com/profile/{}"))
    l.append(lws6Path("Bugcrowd", "Yazılım", "https://bugcrowd.com/{}"))
    l.append(lws6Path("HackerOne", "Yazılım", "https://hackerone.com/{}"))
    l.append(lws6Path("Codementor", "Yazılım", "https://www.codementor.io/@{}"))
    l.append(lws6Path("Cults3D", "Yazılım", "https://cults3d.com/en/users/{}"))
    l.append(lws6Path("Sketchfab", "Yazılım", "https://sketchfab.com/{}"))
    l.append(lws6Path("GrabCAD", "Yazılım", "https://grabcad.com/{}"))
    l.append(lws6Path("Arduino Project Hub", "Yazılım", "https://projecthub.arduino.cc/{}"))

    // Diğer
    l.append(lws6Path("Qiita", "Diğer", "https://qiita.com/{}"))
    l.append(lws6Path("Zenn", "Diğer", "https://zenn.dev/{}"))
    l.append(lws6Path("Note.com", "Diğer", "https://note.com/{}"))
    l.append(lws6Path("Hatena", "Diğer", "https://profile.hatena.ne.jp/{}/"))
    l.append(lws6Path("Ameblo", "Diğer", "https://ameblo.jp/{}"))
    l.append(lws6Path("Bionluk", "Diğer", "https://bionluk.com/{}"))
    l.append(lws6Path("Redbubble", "Diğer", "https://www.redbubble.com/people/{}"))
    l.append(lws6Path("Society6", "Diğer", "https://society6.com/{}"))
    l.append(lws6Path("Depop", "Diğer", "https://www.depop.com/{}/"))
    l.append(lws6Path("OpenCollective", "Diğer", "https://opencollective.com/{}"))
    l.append(lws6Path("Memrise", "Diğer", "https://www.memrise.com/user/{}/"))
    l.append(lws6Path("Brilliant", "Diğer", "https://brilliant.org/profile/{}/"))
    l.append(lws6Path("Houzz", "Diğer", "https://www.houzz.com/user/{}"))
    l.append(lws6Path("Planespotters", "Diğer", "https://www.planespotters.net/user/{}"))
    l.append(lws6Path("Ravelry", "Diğer", "https://www.ravelry.com/people/{}"))

    return l
}()
