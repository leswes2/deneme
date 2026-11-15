import SwiftUI

private func lws5Masto(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Sosyal", "https://" + host + "/@{}",
                   200, "profile:username", 404,
                   "The page you are looking for isn't here.")
}

private func lws5Lemmy(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Sosyal", "https://" + host + "/api/v3/user?username={}",
                   200, "\"person_view\"", 0, "couldnt_find",
                   link: "https://" + host + "/u/{}")
}

private func lws5Wiki(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Diğer",
                   "https://" + host + "/w/api.php?action=query&list=users&ususers={}&format=json",
                   200, "\"userid\":", 200, "\"missing\"",
                   link: "https://" + host + "/wiki/User:{}")
}

private func lws5Disc(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/u/{}.json",
                   200, "\"user\":{", 404, "\"errors\"",
                   link: "https://" + host + "/u/{}")
}

private func lws5Gitlab(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/api/v4/users?username={}",
                   200, "\"id\":", 200, "[]",
                   link: "https://" + host + "/{}")
}

private func lws5Gitea(_ name: String, _ host: String) -> LWSSite {
    return LWSSite(name, "Yazılım", "https://" + host + "/api/v1/users/{}",
                   200, "\"id\":", 404, "",
                   link: "https://" + host + "/{}")
}

let lwsSitesExtra5: [LWSSite] = {
    var l: [LWSSite] = []

    let masto: [(String, String)] = [
        ("Mastodon (mastodon.green)", "mastodon.green"),
        ("Mastodon (aus.social)", "aus.social"),
        ("Mastodon (piaille.fr)", "piaille.fr"),
        ("Mastodon (mamot.fr)", "mamot.fr"),
        ("Mastodon (toot.community)", "toot.community"),
        ("Mastodon (ioc.exchange)", "ioc.exchange"),
        ("Mastodon (gamedev.place)", "mastodon.gamedev.place"),
        ("Mastodon (kolektiva.social)", "kolektiva.social"),
        ("Mastodon (tech.lgbt)", "tech.lgbt"),
        ("Mastodon (c.im)", "c.im"),
        ("Mastodon (mastodon.nl)", "mastodon.nl"),
        ("Mastodon (social.vivaldi.net)", "social.vivaldi.net"),
        ("Mastodon (journa.host)", "journa.host"),
        ("Mastodon (masto.ai)", "masto.ai"),
        ("Mastodon (defcon.social)", "defcon.social"),
        ("Mastodon (mastodon.sdf.org)", "mastodon.sdf.org")
    ]
    for h in masto {
        l.append(lws5Masto(h.0, h.1))
    }

    let lemmy: [(String, String)] = [
        ("Lemmy (lemmy.today)", "lemmy.today"),
        ("Lemmy (lemmy.blahaj.zone)", "lemmy.blahaj.zone"),
        ("Lemmy (aussie.zone)", "aussie.zone"),
        ("Lemmy (lemmy.dbzer0.com)", "lemmy.dbzer0.com"),
        ("Lemmy (lemmy.sdf.org)", "lemmy.sdf.org"),
        ("Lemmy (lemmy.eco.br)", "lemmy.eco.br"),
        ("Lemmy (midwest.social)", "midwest.social"),
        ("Lemmy (lemmy.cafe)", "lemmy.cafe"),
        ("Lemmy (reddthat.com)", "reddthat.com"),
        ("Lemmy (startrek.website)", "startrek.website"),
        ("Lemmy (feddit.uk)", "feddit.uk"),
        ("Lemmy (feddit.nl)", "feddit.nl"),
        ("Lemmy (lemmus.org)", "lemmus.org"),
        ("Lemmy (sopuli.xyz)", "sopuli.xyz"),
        ("Lemmy (lemmy.one)", "lemmy.one")
    ]
    for h in lemmy {
        l.append(lws5Lemmy(h.0, h.1))
    }

    let wiki: [(String, String)] = [
        ("Wikipedia (SV)", "sv.wikipedia.org"),
        ("Wikipedia (CS)", "cs.wikipedia.org"),
        ("Wikipedia (KO)", "ko.wikipedia.org"),
        ("Wikipedia (FA)", "fa.wikipedia.org"),
        ("Wikipedia (FI)", "fi.wikipedia.org"),
        ("Wikipedia (HU)", "hu.wikipedia.org"),
        ("Wikipedia (EL)", "el.wikipedia.org"),
        ("Wikipedia (HE)", "he.wikipedia.org"),
        ("Wikipedia (ID)", "id.wikipedia.org"),
        ("Wikipedia (VI)", "vi.wikipedia.org"),
        ("Wikipedia (RO)", "ro.wikipedia.org"),
        ("Wikipedia (BG)", "bg.wikipedia.org"),
        ("Wikipedia (DA)", "da.wikipedia.org"),
        ("Wikipedia (NO)", "no.wikipedia.org"),
        ("Wikipedia (CA)", "ca.wikipedia.org"),
        ("Wikipedia (Simple)", "simple.wikipedia.org"),
        ("MediaWiki.org", "www.mediawiki.org"),
        ("Meta-Wiki", "meta.wikimedia.org")
    ]
    for h in wiki {
        l.append(lws5Wiki(h.0, h.1))
    }

    let disc: [(String, String)] = [
        ("Ember Discuss", "discuss.emberjs.com"),
        ("Bitwarden Community", "community.bitwarden.com"),
        ("GitLab Forum", "forum.gitlab.com"),
        ("Syncthing Forum", "forum.syncthing.net"),
        ("Restic Forum", "forum.restic.net"),
        ("Cursor Forum", "forum.cursor.com"),
        ("Netlify Answers", "answers.netlify.com"),
        ("Streamlit Discuss", "discuss.streamlit.io"),
        ("LLVM Discourse", "discourse.llvm.org"),
        ("CMake Discourse", "discourse.cmake.org"),
        ("Jupyter Discourse", "discourse.jupyter.org"),
        ("TVM Discuss", "discuss.tvm.apache.org"),
        ("Ansible Forum", "forum.ansible.com"),
        ("SciPy Discuss", "discuss.scipy.org"),
        ("Matplotlib Discourse", "discourse.matplotlib.org"),
        ("Pangeo Discourse", "discourse.pangeo.io"),
        ("NumFOCUS Discourse", "discourse.numfocus.org"),
        ("Zettelkasten Forum", "forum.zettelkasten.de"),
        ("Duplicacy Forum", "forum.duplicacy.com"),
        ("DEVONtechnologies Forum", "discourse.devontechnologies.com")
    ]
    for h in disc {
        l.append(lws5Disc(h.0, h.1))
    }

    let gitlab: [(String, String)] = [
        ("GNOME GitLab", "gitlab.gnome.org"),
        ("freedesktop GitLab", "gitlab.freedesktop.org"),
        ("KDE Invent", "invent.kde.org"),
        ("Debian Salsa", "salsa.debian.org"),
        ("Framagit", "framagit.org"),
        ("Arch Linux GitLab", "gitlab.archlinux.org"),
        ("Haskell GitLab", "gitlab.haskell.org"),
        ("Tor Project GitLab", "gitlab.torproject.org"),
        ("Alpine GitLab", "gitlab.alpinelinux.org"),
        ("Xfce GitLab", "gitlab.xfce.org"),
        ("VideoLAN GitLab", "code.videolan.org"),
        ("Wikimedia GitLab", "gitlab.wikimedia.org"),
        ("Redox GitLab", "gitlab.redox-os.org"),
        ("postmarketOS GitLab", "gitlab.postmarketos.org")
    ]
    for h in gitlab {
        l.append(lws5Gitlab(h.0, h.1))
    }

    l.append(lws5Gitea("Disroot Git", "git.disroot.org"))
    l.append(lws5Gitea("Forgejo Code", "code.forgejo.org"))
    l.append(lws5Gitea("Gitea (git.gay)", "git.gay"))

    let plain: [(String, String, String)] = [
        ("Render", "Yazılım", "https://{}.onrender.com"),
        ("Fly.dev", "Yazılım", "https://{}.fly.dev"),
        ("Glitch.me", "Yazılım", "https://{}.glitch.me"),
        ("Surge.sh", "Yazılım", "https://{}.surge.sh"),
        ("GitLab Pages", "Yazılım", "https://{}.gitlab.io"),
        ("Codeberg Pages", "Yazılım", "https://{}.codeberg.page"),
        ("Bitbucket Pages", "Yazılım", "https://{}.bitbucket.io"),
        ("Streamlit App", "Yazılım", "https://{}.streamlit.app"),
        ("Beehiiv", "Diğer", "https://{}.beehiiv.com"),
        ("Notion Site", "Diğer", "https://{}.notion.site"),
        ("Jimdo", "Diğer", "https://{}.jimdofree.com"),
        ("Over-blog", "Diğer", "https://{}.over-blog.com"),
        ("Hatenablog", "Diğer", "https://{}.hatenablog.com"),
        ("FC2 Blog", "Diğer", "https://{}.blog.fc2.com"),
        ("InsaneJournal", "Sosyal", "https://{}.insanejournal.com"),
        ("Diaryland", "Sosyal", "https://{}.diaryland.com"),
        ("Tripod", "Diğer", "https://{}.tripod.com"),
        ("Angelfire", "Diğer", "https://{}.angelfire.com"),
        ("Medium (alt alan)", "Diğer", "https://{}.medium.com")
    ]
    for p in plain {
        let sub = p.2.contains("://{}.")
        l.append(LWSSite(p.0, p.1, p.2, 200, "", 404, "", bad: sub ? "._" : ""))
    }

    return l
}()
