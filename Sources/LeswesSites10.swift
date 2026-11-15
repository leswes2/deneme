import SwiftUI

// Ek siteler 10 (önek: lws10). Mevcut isimlerle çakışanlar otomatik elenir.

private func lws10Masto(_ host: String) -> LWSSite {
    return LWSSite("Mastodon (" + host + ")", "Sosyal", "https://" + host + "/@{}",
                   200, "profile:username", 404, "The page you are looking for isn't here.")
}

private func lws10Lemmy(_ host: String) -> LWSSite {
    return LWSSite("Lemmy (" + host + ")", "Sosyal", "https://" + host + "/api/v3/user?username={}",
                   200, "\"person_view\"", 0, "couldnt_find",
                   link: "https://" + host + "/u/{}")
}

private func lws10Wiki(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Diğer",
                   "https://" + host + "/w/api.php?action=query&list=users&ususers={}&format=json",
                   200, "\"userid\":", 200, "\"missing\"",
                   link: "https://" + host + "/wiki/User:{}")
}

private func lws10Disc(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/u/{}.json",
                   200, "\"user\":{", 404, "\"errors\"",
                   link: "https://" + host + "/u/{}")
}

private func lws10Git(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/api/v4/users?username={}",
                   200, "\"id\":", 200, "[]",
                   link: "https://" + host + "/{}")
}

private func lws10Gitea(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/api/v1/users/{}",
                   200, "\"id\":", 404, "",
                   link: "https://" + host + "/{}")
}

private func lws10Sub(_ name: String, _ cat: String, _ host: String) -> LWSSite {
    return LWSSite(name, cat, "https://{}." + host,
                   200, "", 404, "", bad: "._")
}

private func lws10Path(_ name: String, _ cat: String, _ url: String) -> LWSSite {
    return LWSSite(name, cat, url, 200, "", 404, "")
}

let lwsSitesExtra10: [LWSSite] = {
    var l: [LWSSite] = []

    // Mastodon sunucuları
    let masto: [String] = [
        "mstdn.science", "ecoevo.social", "scholar.social", "sciences.social",
        "fediscience.org", "qoto.org", "mastodon.top", "mastodon.lol",
        "tooting.ch", "social.cologne", "troet.cafe", "nrw.social",
        "bonn.social", "muenchen.social", "berlin.social", "ruhr.social",
        "social.anoxinon.de", "cyberplace.social", "mastodon.nz", "mastodon.me.uk",
        "sunny.garden", "snabelen.no", "social.bund.de", "fedibird.com",
        "kind.social", "mastodon.bida.im"
    ]
    for h in masto {
        l.append(lws10Masto(h))
    }

    // Lemmy sunucuları
    let lemmy: [String] = [
        "lemmy.nz", "feddit.it", "feddit.dk", "feddit.cl", "feddit.org",
        "lemmings.world", "jlai.lu", "ttrpg.network", "monero.town",
        "lemmy.kde.social", "lemy.lol", "discuss.online", "mander.xyz",
        "lemmy.tedomum.net", "lemmy.pussthecat.org"
    ]
    for h in lemmy {
        l.append(lws10Lemmy(h))
    }

    // Vikipedi dilleri
    let wp: [String] = [
        "la", "eo", "cy", "ga", "oc", "nn", "ml", "te", "kn", "mr", "gu", "pa",
        "ne", "si", "my", "km", "lo", "mn", "uz", "tg", "ky", "tt", "sw", "ceb",
        "war", "jv", "su", "tl", "ku", "ckb", "fy", "lb", "br", "gd", "mt", "sco",
        "ast", "an", "nds", "sh", "io", "vo", "zh-min-nan"
    ]
    for c in wp {
        l.append(lws10Wiki("Wikipedia (" + c.uppercased() + ")", c + ".wikipedia.org"))
    }

    // Diğer Wikimedia ve MediaWiki siteleri
    l.append(lws10Wiki("Wiktionary (TR)", "tr.wiktionary.org"))
    l.append(lws10Wiki("Wiktionary (DE)", "de.wiktionary.org"))
    l.append(lws10Wiki("Wiktionary (FR)", "fr.wiktionary.org"))
    l.append(lws10Wiki("Wiktionary (RU)", "ru.wiktionary.org"))
    l.append(lws10Wiki("Wiktionary (ES)", "es.wiktionary.org"))
    l.append(lws10Wiki("Wikibooks (DE)", "de.wikibooks.org"))
    l.append(lws10Wiki("Wikibooks (FR)", "fr.wikibooks.org"))
    l.append(lws10Wiki("Wikisource (FR)", "fr.wikisource.org"))
    l.append(lws10Wiki("Wikisource (DE)", "de.wikisource.org"))
    l.append(lws10Wiki("Bulbapedia", "bulbapedia.bulbagarden.net"))
    l.append(lws10Wiki("RationalWiki", "rationalwiki.org"))
    l.append(lws10Wiki("Wikitech", "wikitech.wikimedia.org"))
    l.append(lws10Wiki("OpenStreetMap Wiki", "wiki.openstreetmap.org"))
    l.append(lws10Wiki("Wikifunctions", "www.wikifunctions.org"))
    l.append(lws10Wiki("Wikimedia Incubator", "incubator.wikimedia.org"))
    l.append(lws10Wiki("Wikimedia Foundation Wiki", "foundation.wikimedia.org"))
    l.append(lws10Wiki("Test Wikipedia", "test.wikipedia.org"))

    // Discourse forumları
    l.append(lws10Disc("Node-RED Forum", "discourse.nodered.org"))
    l.append(lws10Disc("Pi-hole Discourse", "discourse.pi-hole.net"))
    l.append(lws10Disc("Ray Discuss", "discuss.ray.io"))
    l.append(lws10Disc("Doom Emacs Discourse", "discourse.doomemacs.org"))
    l.append(lws10Disc("SonarSource Community", "community.sonarsource.com"))
    l.append(lws10Disc("Erlang Forums", "erlangforums.com"))
    l.append(lws10Disc("Elixir Forum", "elixirforum.com"))
    l.append(lws10Disc("PlatformIO Community", "community.platformio.org"))
    l.append(lws10Disc("PureScript Discourse", "discourse.purescript.org"))
    l.append(lws10Disc("Elm Discourse", "discourse.elm-lang.org"))
    l.append(lws10Disc("Crystal Forum", "forum.crystal-lang.org"))
    l.append(lws10Disc("Rails Discuss", "discuss.rubyonrails.org"))
    l.append(lws10Disc("SDL Discourse", "discourse.libsdl.org"))
    l.append(lws10Disc("Metabase Discourse", "community.metabase.com"))
    l.append(lws10Disc("Dgraph Discuss", "discuss.dgraph.io"))
    l.append(lws10Disc("Ethereum Research", "ethresear.ch"))
    l.append(lws10Disc("Ethereum Magicians", "ethereum-magicians.org"))
    l.append(lws10Disc("DFINITY Forum", "forum.dfinity.org"))
    l.append(lws10Disc("Zcash Forum", "forum.zcashcommunity.com"))
    l.append(lws10Disc("Maker Forum", "forum.makerdao.com"))
    l.append(lws10Disc("Uniswap Governance", "gov.uniswap.org"))
    l.append(lws10Disc("Celo Forum", "forum.celo.org"))
    l.append(lws10Disc("Blender Artists", "blenderartists.org"))
    l.append(lws10Disc("Blender Devtalk", "devtalk.blender.org"))
    l.append(lws10Disc("Unity Discussions", "discussions.unity.com"))
    l.append(lws10Disc("Roblox DevForum", "devforum.roblox.com"))
    l.append(lws10Disc("SitePoint Community", "community.sitepoint.com"))
    l.append(lws10Disc("OpenCV Forum", "forum.opencv.org"))

    // GitLab ve Gitea sunucuları
    l.append(lws10Git("Collabora GitLab", "gitlab.collabora.com"))
    l.append(lws10Git("Apertis GitLab", "gitlab.apertis.org"))
    l.append(lws10Git("JiHu GitLab", "jihulab.com"))
    l.append(lws10Git("OW2 GitLab", "gitlab.ow2.org"))
    l.append(lws10Git("OpenCoDE GitLab", "gitlab.opencode.de"))
    l.append(lws10Git("IN2P3 GitLab", "gitlab.in2p3.fr"))
    l.append(lws10Git("LRZ GitLab", "gitlab.lrz.de"))
    l.append(lws10Git("Pasteur GitLab", "gitlab.pasteur.fr"))
    l.append(lws10Git("HZDR GitLab", "gitlab.hzdr.de"))
    l.append(lws10Git("DESY GitLab", "gitlab.desy.de"))
    l.append(lws10Git("Drupal Code", "git.drupalcode.org"))
    l.append(lws10Git("WineHQ GitLab", "gitlab.winehq.org"))
    l.append(lws10Git("Kitware GitLab", "gitlab.kitware.com"))
    l.append(lws10Git("Cloudron Git", "git.cloudron.io"))
    l.append(lws10Git("Pleroma Git", "git.pleroma.social"))
    l.append(lws10Gitea("Blender Projects", "projects.blender.org"))
    l.append(lws10Gitea("Mastodont Git", "git.mastodont.cat"))
    l.append(lws10Gitea("Immae Git", "git.immae.eu"))
    l.append(lws10Gitea("Lain Faith Git", "git.lain.faith"))

    // Alt alan adlı siteler
    l.append(lws10Sub("uCoz", "Diğer", "ucoz.com"))
    l.append(lws10Sub("Narod", "Diğer", "narod.ru"))
    l.append(lws10Sub("PythonAnywhere", "Yazılım", "pythonanywhere.com"))
    l.append(lws10Sub("Deno Deploy", "Yazılım", "deno.dev"))
    l.append(lws10Sub("Firebase Hosting (web.app)", "Yazılım", "web.app"))
    l.append(lws10Sub("Firebase Hosting (firebaseapp)", "Yazılım", "firebaseapp.com"))
    l.append(lws10Sub("Azure Websites", "Yazılım", "azurewebsites.net"))
    l.append(lws10Sub("Google App Engine", "Yazılım", "appspot.com"))
    l.append(lws10Sub("Railway", "Yazılım", "railway.app"))
    l.append(lws10Sub("Koyeb", "Yazılım", "koyeb.app"))
    l.append(lws10Sub("Cloudflare Workers", "Yazılım", "workers.dev"))
    l.append(lws10Sub("Shopify Mağaza", "Diğer", "myshopify.com"))
    l.append(lws10Sub("Big Cartel", "Diğer", "bigcartel.com"))
    l.append(lws10Sub("Storenvy", "Diğer", "storenvy.com"))
    l.append(lws10Sub("Adobe Portfolio", "Medya", "myportfolio.com"))
    l.append(lws10Sub("Exposure", "Medya", "exposure.co"))
    l.append(lws10Sub("Blog.hu", "Diğer", "blog.hu"))
    l.append(lws10Sub("Wikidot", "Diğer", "wikidot.com"))
    l.append(lws10Sub("SimpleSite", "Diğer", "simplesite.com"))
    l.append(lws10Sub("Yola", "Diğer", "yolasite.com"))
    l.append(lws10Sub("Atlassian Cloud", "Yazılım", "atlassian.net"))
    l.append(lws10Sub("Bubble Apps", "Yazılım", "bubbleapps.io"))
    l.append(lws10Sub("Framer Website", "Diğer", "framer.website"))
    l.append(lws10Sub("Super.so", "Diğer", "super.site"))
    l.append(lws10Sub("Exblog", "Diğer", "exblog.jp"))
    l.append(lws10Sub("Jugem", "Diğer", "jugem.jp"))
    l.append(lws10Sub("Cocolog", "Diğer", "cocolog-nifty.com"))
    l.append(lws10Sub("Sakura Hosting", "Diğer", "sakura.ne.jp"))
    l.append(lws10Sub("BookLikes", "Sosyal", "booklikes.com"))
    l.append(lws10Sub("TinyLetter", "Diğer", "tinyletter.com"))
    l.append(lws10Sub("Lofter", "Sosyal", "lofter.com"))
    l.append(lws10Sub("Diary.ru", "Sosyal", "diary.ru"))

    // JSON cevap veren siteler
    l.append(LWSSite("Lishogi", "Oyun", "https://lishogi.org/api/user/{}",
                     200, "\"id\":", 404, "",
                     link: "https://lishogi.org/@/{}"))
    l.append(LWSSite("Manifold Markets", "Sosyal", "https://api.manifold.markets/v0/user/{}",
                     200, "\"username\":", 404, "",
                     link: "https://manifold.markets/{}"))
    l.append(LWSSite("iNaturalist", "Diğer", "https://www.inaturalist.org/people/{}.json",
                     200, "\"login\":", 404, "",
                     link: "https://www.inaturalist.org/people/{}"))

    // Sosyal
    l.append(lws10Path("Raddle", "Sosyal", "https://raddle.me/user/{}"))
    l.append(lws10Path("Saidit", "Sosyal", "https://saidit.net/user/{}/"))
    l.append(lws10Path("Pinboard", "Sosyal", "https://pinboard.in/u:{}"))
    l.append(lws10Path("Diigo", "Sosyal", "https://www.diigo.com/user/{}"))
    l.append(lws10Path("Everything2", "Sosyal", "https://everything2.com/user/{}"))
    l.append(lws10Path("SubscribeStar", "Sosyal", "https://www.subscribestar.com/{}"))
    l.append(lws10Path("Linkpop", "Sosyal", "https://linkpop.com/{}"))
    l.append(lws10Path("Shorby", "Sosyal", "https://shor.by/{}"))
    l.append(lws10Path("Bio.site", "Sosyal", "https://bio.site/{}"))
    l.append(lws10Path("Tap.bio", "Sosyal", "https://tap.bio/@{}"))
    l.append(lws10Path("Direct.me", "Sosyal", "https://direct.me/{}"))
    l.append(lws10Path("HeyLink", "Sosyal", "https://heylink.me/{}"))
    l.append(lws10Path("Flowpage", "Sosyal", "https://flowpage.com/{}"))
    l.append(lws10Path("Komi", "Sosyal", "https://komi.io/{}"))
    l.append(lws10Path("Snipfeed", "Sosyal", "https://snipfeed.co/{}"))
    l.append(lws10Path("OkCupid", "Sosyal", "https://www.okcupid.com/profile/{}"))
    l.append(lws10Path("NGL", "Sosyal", "https://ngl.link/{}"))
    l.append(lws10Path("Discord.bio", "Sosyal", "https://discord.bio/p/{}"))
    l.append(lws10Path("Guilded", "Sosyal", "https://www.guilded.gg/u/{}"))
    l.append(lws10Path("Vivaldi Forum", "Sosyal", "https://forum.vivaldi.net/user/{}"))
    l.append(lws10Path("NodeBB Community", "Sosyal", "https://community.nodebb.org/user/{}"))
    l.append(lws10Path("Qt Forum", "Sosyal", "https://forum.qt.io/user/{}"))
    l.append(lws10Path("BookBub", "Sosyal", "https://www.bookbub.com/profile/{}"))
    l.append(lws10Path("Allpoetry", "Sosyal", "https://allpoetry.com/{}"))
    l.append(lws10Path("Hello Poetry", "Sosyal", "https://hellopoetry.com/{}/"))
    l.append(lws10Path("FictionPress", "Sosyal", "https://www.fictionpress.com/~{}"))
    l.append(lws10Path("Quotev", "Sosyal", "https://www.quotev.com/{}"))
    l.append(lws10Path("Inkitt", "Sosyal", "https://www.inkitt.com/{}"))
    l.append(lws10Path("MyDramaList", "Sosyal", "https://mydramalist.com/profile/{}"))
    l.append(lws10Path("Annict", "Sosyal", "https://annict.com/@{}"))
    l.append(lws10Path("Serializd", "Sosyal", "https://www.serializd.com/user/{}"))
    l.append(lws10Path("Mirror.xyz", "Sosyal", "https://mirror.xyz/{}"))
    l.append(lws10Path("Paragraph", "Sosyal", "https://paragraph.xyz/@{}"))
    l.append(lws10Path("Buttondown", "Sosyal", "https://buttondown.com/{}"))
    l.append(lws10Path("StockTwits", "Sosyal", "https://stocktwits.com/{}"))
    l.append(lws10Path("eToro", "Sosyal", "https://www.etoro.com/people/{}"))
    l.append(lws10Path("BookCrossing", "Sosyal", "https://www.bookcrossing.com/mybookshelf/{}"))
    l.append(lws10Path("Forvo", "Sosyal", "https://forvo.com/user/{}/"))
    l.append(lws10Path("Tatoeba", "Sosyal", "https://tatoeba.org/en/user/profile/{}"))
    l.append(lws10Path("Summitpost", "Sosyal", "https://www.summitpost.org/users/{}"))
    l.append(lws10Path("Pixiv Sketch", "Sosyal", "https://sketch.pixiv.net/@{}"))
    l.append(lws10Path("TwitCasting", "Sosyal", "https://twitcasting.tv/{}"))
    l.append(lws10Path("Lit.link", "Sosyal", "https://lit.link/{}"))
    l.append(lws10Path("Peing", "Sosyal", "https://peing.net/ja/{}"))
    l.append(lws10Path("Marshmallow QA", "Sosyal", "https://marshmallow-qa.com/{}"))
    l.append(lws10Path("Toyhouse", "Sosyal", "https://toyhou.se/{}"))
    l.append(lws10Path("Brunch", "Sosyal", "https://brunch.co.kr/@{}"))
    l.append(lws10Path("Velog", "Sosyal", "https://velog.io/@{}"))
    l.append(lws10Path("Author.Today", "Sosyal", "https://author.today/u/{}"))
    l.append(lws10Path("Proza.ru", "Sosyal", "https://proza.ru/avtor/{}"))
    l.append(lws10Path("Stihi.ru", "Sosyal", "https://stihi.ru/avtor/{}"))
    l.append(lws10Path("LiveInternet", "Sosyal", "https://www.liveinternet.ru/users/{}"))
    l.append(lws10Path("Filmweb", "Sosyal", "https://www.filmweb.pl/user/{}"))
    l.append(lws10Path("Chomikuj", "Sosyal", "https://chomikuj.pl/{}"))
    l.append(lws10Path("Taringa", "Sosyal", "https://www.taringa.net/{}"))
    l.append(lws10Path("SensCritique", "Sosyal", "https://www.senscritique.com/{}"))
    l.append(lws10Path("Jeuxvideo.com", "Sosyal", "https://www.jeuxvideo.com/profil/{}?mode=infos"))

    // Medya
    l.append(lws10Path("Songkick", "Medya", "https://www.songkick.com/users/{}"))
    l.append(lws10Path("Musixmatch", "Medya", "https://www.musixmatch.com/profile/{}"))
    l.append(lws10Path("Hype Machine", "Medya", "https://hypem.com/{}"))
    l.append(lws10Path("8tracks", "Medya", "https://8tracks.com/{}"))
    l.append(lws10Path("Spreaker", "Medya", "https://www.spreaker.com/user/{}"))
    l.append(lws10Path("Podchaser", "Medya", "https://www.podchaser.com/users/{}"))
    l.append(lws10Path("Anchor", "Medya", "https://anchor.fm/{}"))
    l.append(lws10Path("BeatStars", "Medya", "https://www.beatstars.com/{}"))
    l.append(lws10Path("Saatchi Art", "Medya", "https://www.saatchiart.com/{}"))
    l.append(lws10Path("Fine Art America", "Medya", "https://fineartamerica.com/profiles/{}"))
    l.append(lws10Path("Cara", "Medya", "https://cara.app/{}"))
    l.append(lws10Path("Pinkbike", "Medya", "https://www.pinkbike.com/u/{}/"))
    l.append(lws10Path("Photo.net", "Medya", "https://photo.net/photos/{}"))
    l.append(lws10Path("GuruShots", "Medya", "https://gurushots.com/{}/photos"))
    l.append(lws10Path("ViewBug", "Medya", "https://www.viewbug.com/member/{}"))
    l.append(lws10Path("YouPic", "Medya", "https://youpic.com/photographer/{}"))
    l.append(lws10Path("Coub", "Medya", "https://coub.com/{}"))

    // Oyun
    l.append(lws10Path("RAWG", "Oyun", "https://rawg.io/@{}"))
    l.append(lws10Path("Grouvee", "Oyun", "https://www.grouvee.com/user/{}/"))
    l.append(lws10Path("SteamGifts", "Oyun", "https://www.steamgifts.com/user/{}"))
    l.append(lws10Path("D&D Beyond", "Oyun", "https://www.dndbeyond.com/members/{}"))
    l.append(lws10Path("Archidekt", "Oyun", "https://archidekt.com/u/{}"))
    l.append(lws10Path("Moxfield", "Oyun", "https://www.moxfield.com/users/{}"))
    l.append(lws10Path("Deckbox", "Oyun", "https://deckbox.org/users/{}"))
    l.append(lws10Path("TappedOut", "Oyun", "https://tappedout.net/users/{}"))
    l.append(lws10Path("RetroAchievements", "Oyun", "https://retroachievements.org/user/{}"))
    l.append(lws10Path("Path of Exile", "Oyun", "https://www.pathofexile.com/account/view-profile/{}"))
    l.append(lws10Path("TrueSteamAchievements", "Oyun", "https://truesteamachievements.com/gamer/{}"))
    l.append(lws10Path("TrueTrophies", "Oyun", "https://www.truetrophies.com/gamer/{}"))

    // Yazılım
    l.append(lws10Path("Zindi", "Yazılım", "https://zindi.africa/users/{}"))
    l.append(lws10Path("AIcrowd", "Yazılım", "https://www.aicrowd.com/participants/{}"))
    l.append(lws10Path("Thangs", "Yazılım", "https://thangs.com/designer/{}"))
    l.append(lws10Path("Userstyles.world", "Yazılım", "https://userstyles.world/user/{}"))
    l.append(lws10Path("GNOME Extensions", "Yazılım", "https://extensions.gnome.org/accounts/profile/{}"))
    l.append(lws10Path("Debian NM", "Yazılım", "https://nm.debian.org/person/{}/"))
    l.append(lws10Path("Fedora Accounts", "Yazılım", "https://accounts.fedoraproject.org/user/{}/"))
    l.append(lws10Path("Gitcoin", "Yazılım", "https://gitcoin.co/{}"))
    l.append(lws10Path("Zotero", "Yazılım", "https://www.zotero.org/{}"))
    l.append(lws10Path("LessWrong", "Yazılım", "https://www.lesswrong.com/users/{}"))
    l.append(lws10Path("EA Forum", "Yazılım", "https://forum.effectivealtruism.org/users/{}"))
    l.append(lws10Path("Alignment Forum", "Yazılım", "https://www.alignmentforum.org/users/{}"))
    l.append(lws10Path("Hypothesis", "Yazılım", "https://hypothes.is/users/{}"))
    l.append(lws10Path("protocols.io", "Yazılım", "https://www.protocols.io/researchers/{}"))
    l.append(lws10Path("Humanities Commons", "Yazılım", "https://hcommons.org/members/{}/"))

    // Diğer
    l.append(lws10Path("OpenSea", "Diğer", "https://opensea.io/{}"))
    l.append(lws10Path("Foundation", "Diğer", "https://foundation.app/@{}"))
    l.append(lws10Path("SuperRare", "Diğer", "https://superrare.com/{}"))
    l.append(lws10Path("BetaList", "Diğer", "https://betalist.com/@{}"))
    l.append(lws10Path("Polywork", "Diğer", "https://www.polywork.com/{}"))
    l.append(lws10Path("Cal.com", "Diğer", "https://cal.com/{}"))
    l.append(lws10Path("SavvyCal", "Diğer", "https://savvycal.com/{}"))
    l.append(lws10Path("Malt", "Diğer", "https://www.malt.com/profile/{}"))
    l.append(lws10Path("Guru", "Diğer", "https://www.guru.com/freelancers/{}"))
    l.append(lws10Path("Awwwards", "Diğer", "https://www.awwwards.com/{}/"))

    return l
}()
