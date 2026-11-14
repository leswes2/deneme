import SwiftUI

private func lwsMasto(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Sosyal", "https://" + host + "/@{}",
                   200, "profile:username", 404,
                   "The page you are looking for isn't here.")
}

private func lwsLemmy(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Sosyal", "https://" + host + "/api/v3/user?username={}",
                   200, "\"person_view\"", 0, "couldnt_find",
                   link: "https://" + host + "/u/{}")
}

private func lwsWiki(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Diğer",
                   "https://" + host + "/w/api.php?action=query&list=users&ususers={}&format=json",
                   200, "\"userid\":", 200, "\"missing\"",
                   link: "https://" + host + "/wiki/User:{}")
}

private func lwsDisc(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/u/{}.json",
                   200, "\"user\":{", 404, "\"errors\"",
                   link: "https://" + host + "/u/{}")
}

let lwsSitesExtra: [LWSSite] = {
    var l: [LWSSite] = []

    l.append(lwsMasto("Mastodon (fosstodon.org)", "fosstodon.org"))
    l.append(lwsMasto("Mastodon (hachyderm.io)", "hachyderm.io"))
    l.append(lwsMasto("Mastodon (mas.to)", "mas.to"))
    l.append(lwsMasto("Mastodon (mastodon.online)", "mastodon.online"))

    l.append(lwsLemmy("Lemmy (lemmy.ml)", "lemmy.ml"))
    l.append(lwsLemmy("Lemmy (beehaw.org)", "beehaw.org"))
    l.append(lwsLemmy("Lemmy (programming.dev)", "programming.dev"))

    l.append(lwsWiki("Wikipedia (TR)", "tr.wikipedia.org"))
    l.append(lwsWiki("Wikipedia (DE)", "de.wikipedia.org"))
    l.append(lwsWiki("Wikipedia (FR)", "fr.wikipedia.org"))
    l.append(lwsWiki("Wikipedia (ES)", "es.wikipedia.org"))
    l.append(lwsWiki("Wikipedia (RU)", "ru.wikipedia.org"))
    l.append(lwsWiki("Wikimedia Commons", "commons.wikimedia.org"))
    l.append(lwsWiki("Wikidata", "www.wikidata.org"))

    l.append(lwsDisc("Discourse Meta", "meta.discourse.org"))
    l.append(lwsDisc("OpenAI Community", "community.openai.com"))
    l.append(lwsDisc("Rust Users Forum", "users.rust-lang.org"))
    l.append(lwsDisc("Hugging Face Forum", "discuss.huggingface.co"))
    l.append(lwsDisc("Arduino Forum", "forum.arduino.cc"))
    l.append(lwsDisc("Home Assistant Forum", "community.home-assistant.io"))
    l.append(lwsDisc("Python Discuss", "discuss.python.org"))
    l.append(lwsDisc("Mozilla Discourse", "discourse.mozilla.org"))
    l.append(lwsDisc("Cloudflare Community", "community.cloudflare.com"))
    l.append(lwsDisc("Ubuntu Discourse", "discourse.ubuntu.com"))
    l.append(lwsDisc("Obsidian Forum", "forum.obsidian.md"))
    l.append(lwsDisc("freeCodeCamp Forum", "forum.freecodecamp.org"))
    l.append(lwsDisc("PyTorch Forum", "discuss.pytorch.org"))
    l.append(lwsDisc("Kubernetes Discuss", "discuss.kubernetes.io"))
    l.append(lwsDisc("NixOS Discourse", "discourse.nixos.org"))
    l.append(lwsDisc("Letsencrypt Forum", "community.letsencrypt.org"))
    l.append(lwsDisc("rclone Forum", "forum.rclone.org"))

    l.append(LWSSite("Gitea.com", "Yazılım", "https://gitea.com/api/v1/users/{}",
                     200, "\"id\":", 404, "user redirect does not exist",
                     link: "https://gitea.com/{}"))

    l.append(LWSSite("Misskey.io", "Sosyal", "https://misskey.io/api/users/show",
                     200, "\"id\":", 404, "NO_SUCH_USER",
                     link: "https://misskey.io/@{}",
                     post: "{\"username\":\"{}\"}"))

    l.append(LWSSite("Shikimori", "Medya", "https://shikimori.one/api/users/{}?is_nickname=1",
                     200, "\"id\":", 404, "",
                     link: "https://shikimori.one/{}"))

    return l
}()
