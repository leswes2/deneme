import SwiftUI

// Ek siteler 7 (önek: lws7). Mevcut isimlerle çakışanlar otomatik elenir.

private func lws7Masto(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Sosyal", "https://" + host + "/@{}",
                   200, "profile:username", 404, "The page you are looking for isn't here.")
}

private func lws7Forum(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/u/{}.json",
                   200, "\"user\":", 404, "",
                   link: "https://" + host + "/u/{}")
}

private func lws7Wiki(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Diğer",
                   "https://" + host + "/w/api.php?action=query&list=users&ususers={}&format=json",
                   200, "\"userid\":", 200, "\"missing\"",
                   link: "https://" + host + "/wiki/User:{}")
}

private func lws7Gitea(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/api/v1/users/{}",
                   200, "\"id\":", 404, "",
                   link: "https://" + host + "/{}")
}

private func lws7Sub(_ name: String, _ cat: String, _ host: String) -> LWSSite {
    return LWSSite(name, cat, "https://{}." + host,
                   200, "", 404, "", bad: "._")
}

private func lws7Path(_ name: String, _ cat: String, _ url: String) -> LWSSite {
    return LWSSite(name, cat, url, 200, "", 404, "")
}

let lwsSitesExtra7: [LWSSite] = {
    var l: [LWSSite] = []

    // Mastodon sunucuları
    l.append(lws7Masto("Mastodon (mastodon.art)", "mastodon.art"))
    l.append(lws7Masto("Mastodon (mstdn.party)", "mstdn.party"))
    l.append(lws7Masto("Mastodon (social.vivaldi.net)", "social.vivaldi.net"))
    l.append(lws7Masto("Mastodon (tech.lgbt)", "tech.lgbt"))
    l.append(lws7Masto("Mastodon (mamot.fr)", "mamot.fr"))
    l.append(lws7Masto("Mastodon (piaille.fr)", "piaille.fr"))
    l.append(lws7Masto("Mastodon (mastodon.green)", "mastodon.green"))
    l.append(lws7Masto("Mastodon (mas.town)", "mas.town"))

    // Discourse forumları
    l.append(lws7Forum("Python Discourse", "discuss.python.org"))
    l.append(lws7Forum("PyTorch Forums", "discuss.pytorch.org"))
    l.append(lws7Forum("Hugging Face Forum", "discuss.huggingface.co"))
    l.append(lws7Forum("NixOS Discourse", "discourse.nixos.org"))
    l.append(lws7Forum("LLVM Discourse", "discourse.llvm.org"))
    l.append(lws7Forum("Julia Discourse", "discourse.julialang.org"))
    l.append(lws7Forum("Kotlin Discussions", "discuss.kotlinlang.org"))
    l.append(lws7Forum("Let's Encrypt Community", "community.letsencrypt.org"))
    l.append(lws7Forum("Fly.io Community", "community.fly.io"))
    l.append(lws7Forum("Elastic Discuss", "discuss.elastic.co"))
    l.append(lws7Forum("Arduino Forum", "forum.arduino.cc"))
    l.append(lws7Forum("freeCodeCamp Forum", "forum.freecodecamp.org"))
    l.append(lws7Forum("Grafana Community", "community.grafana.com"))
    l.append(lws7Forum("WaniKani Community", "community.wanikani.com"))

    // Wikimedia kardeş projeleri
    l.append(lws7Wiki("Wiktionary (EN)", "en.wiktionary.org"))
    l.append(lws7Wiki("Wikibooks (EN)", "en.wikibooks.org"))
    l.append(lws7Wiki("Wikisource (EN)", "en.wikisource.org"))
    l.append(lws7Wiki("Wikivoyage (EN)", "en.wikivoyage.org"))
    l.append(lws7Wiki("Wikiquote (EN)", "en.wikiquote.org"))
    l.append(lws7Wiki("MediaWiki.org", "www.mediawiki.org"))
    l.append(lws7Wiki("Wikimedia Species", "species.wikimedia.org"))
    l.append(lws7Wiki("Wikipedia (KO)", "ko.wikipedia.org"))
    l.append(lws7Wiki("Wikipedia (AR)", "ar.wikipedia.org"))
    l.append(lws7Wiki("Wikipedia (UK)", "uk.wikipedia.org"))

    // Gitea / Forgejo sunucuları
    l.append(lws7Gitea("Disroot Git", "git.disroot.org"))
    l.append(lws7Gitea("Forgejo (code.forgejo.org)", "code.forgejo.org"))

    // Alt alan adlı siteler
    l.append(lws7Sub("Bear Blog", "Diğer", "bearblog.dev"))
    l.append(lws7Sub("Mataroa", "Diğer", "mataroa.blog"))
    l.append(lws7Sub("GitHub Pages", "Yazılım", "github.io"))
    l.append(lws7Sub("Netlify", "Yazılım", "netlify.app"))
    l.append(lws7Sub("Vercel", "Yazılım", "vercel.app"))
    l.append(lws7Sub("Cloudflare Pages", "Yazılım", "pages.dev"))
    l.append(lws7Sub("Glitch", "Yazılım", "glitch.me"))
    l.append(lws7Sub("Webflow", "Diğer", "webflow.io"))
    l.append(lws7Sub("Strikingly", "Diğer", "mystrikingly.com"))
    l.append(lws7Sub("Jimdo", "Diğer", "jimdosite.com"))
    l.append(lws7Sub("Notion Sites", "Diğer", "notion.site"))
    l.append(lws7Sub("Substack Yayını", "Diğer", "substack.com"))
    l.append(lws7Sub("Bandcamp (alt alan)", "Medya", "bandcamp.com"))
    l.append(lws7Sub("itch.io (alt alan)", "Oyun", "itch.io"))

    // Sosyal
    l.append(lws7Path("Gab", "Sosyal", "https://gab.com/{}"))
    l.append(lws7Path("Minds", "Sosyal", "https://www.minds.com/{}/"))
    l.append(lws7Path("MeWe", "Sosyal", "https://mewe.com/i/{}"))
    l.append(lws7Path("Quora", "Sosyal", "https://www.quora.com/profile/{}"))
    l.append(lws7Path("Imgur", "Sosyal", "https://imgur.com/user/{}"))
    l.append(lws7Path("Likee", "Sosyal", "https://likee.video/@{}"))
    l.append(lws7Path("Clubhouse", "Sosyal", "https://www.clubhouse.com/@{}"))
    l.append(lws7Path("Hive Social", "Sosyal", "https://hivesocial.app/{}"))
    l.append(lws7Path("Gettr", "Sosyal", "https://gettr.com/user/{}"))

    // Medya
    l.append(lws7Path("Odysee", "Medya", "https://odysee.com/@{}"))
    l.append(lws7Path("BitChute", "Medya", "https://www.bitchute.com/channel/{}/"))
    l.append(lws7Path("Audius", "Medya", "https://audius.co/{}"))
    l.append(lws7Path("BandLab", "Medya", "https://www.bandlab.com/{}"))
    l.append(lws7Path("Smule", "Medya", "https://www.smule.com/{}"))
    l.append(lws7Path("Mixlr", "Medya", "https://mixlr.com/{}/"))
    l.append(lws7Path("Wikiloc", "Medya", "https://www.wikiloc.com/wikiloc/user.do?name={}"))
    l.append(lws7Path("Scribd", "Medya", "https://www.scribd.com/{}"))
    l.append(lws7Path("Slides.com", "Medya", "https://slides.com/{}"))

    // Oyun
    l.append(LWSSite("TETR.IO", "Oyun", "https://ch.tetr.io/api/users/{}",
                     200, "\"success\":true", 0, "\"success\":false",
                     link: "https://ch.tetr.io/u/{}"))
    l.append(lws7Path("Pokémon Showdown", "Oyun", "https://pokemonshowdown.com/users/{}"))
    l.append(lws7Path("Armor Games", "Oyun", "https://armorgames.com/user/{}"))
    l.append(lws7Path("Wowhead", "Oyun", "https://www.wowhead.com/user={}"))
    l.append(lws7Path("Nexus Mods", "Oyun", "https://www.nexusmods.com/profile/{}"))
    l.append(lws7Path("Curseforge", "Oyun", "https://www.curseforge.com/members/{}/projects"))
    l.append(lws7Path("SpigotMC", "Oyun", "https://www.spigotmc.org/members/{}/"))

    // Yazılım ve üretici
    l.append(lws7Path("Thingiverse", "Yazılım", "https://www.thingiverse.com/{}/designs"))
    l.append(lws7Path("Printables", "Yazılım", "https://www.printables.com/@{}"))
    l.append(lws7Path("MyMiniFactory", "Yazılım", "https://www.myminifactory.com/users/{}"))
    l.append(lws7Path("Treehouse", "Yazılım", "https://teamtreehouse.com/{}"))
    l.append(lws7Path("Glitch Profil", "Yazılım", "https://glitch.com/@{}"))
    l.append(lws7Path("Wokwi", "Yazılım", "https://wokwi.com/makers/{}"))
    l.append(lws7Path("Tinkercad", "Yazılım", "https://www.tinkercad.com/users/{}"))
    l.append(lws7Path("Fosshub", "Yazılım", "https://www.fosshub.com/{}"))
    l.append(lws7Path("Giters", "Yazılım", "https://giters.com/{}"))

    // Diğer
    l.append(lws7Path("Mastodon Kullanıcı Rehberi", "Diğer", "https://fedi.directory/@{}"))
    l.append(lws7Path("Indie Hackers", "Diğer", "https://www.indiehackers.com/{}"))
    l.append(lws7Path("Wellfound", "Diğer", "https://wellfound.com/u/{}"))
    l.append(lws7Path("Contra", "Diğer", "https://contra.com/{}"))
    l.append(lws7Path("Bonanza", "Diğer", "https://www.bonanza.com/users/{}/profile"))
    l.append(lws7Path("Hubpages", "Diğer", "https://hubpages.com/@{}"))
    l.append(lws7Path("Fanfiction.net", "Diğer", "https://www.fanfiction.net/u/{}"))
    l.append(lws7Path("Wattpad Alt", "Diğer", "https://www.wattpad.com/@{}"))
    l.append(lws7Path("Itaku", "Diğer", "https://itaku.ee/profile/{}"))
    l.append(lws7Path("Weasyl", "Diğer", "https://www.weasyl.com/~{}"))

    return l
}()
