import Foundation

// LeswesDerinBaglanti: bulunan hesabın profil sayfasını açıp LWDeep ile ek veri ekler.

fileprivate func lwdAddItems(_ base: String, _ items: [String], _ sep: String) -> String {
    var list: [String] = base.isEmpty ? [] : base.components(separatedBy: sep)
    for i in items {
        if i.isEmpty { continue }
        if !list.contains(i) { list.append(i) }
    }
    return list.joined(separator: sep)
}

extension LeswesScan {
    func deepEnrich(_ session: URLSession, _ site: LWSSite, _ user: String, _ res: inout LWSResult) async {
        if Task.isCancelled { return }
        let pageURL = site.profileURL(user)
        let lower = pageURL.lowercased()
        // Arama sayfası gibi kişiye ait olmayan adreslerde çalışma
        if lower.contains("search") || lower.contains("keyword") { return }
        guard let url = URL(string: pageURL) else { return }

        var req = URLRequest(url: url)
        req.timeoutInterval = 9
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.httpShouldHandleCookies = false
        req.setValue("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
                     forHTTPHeaderField: "User-Agent")
        req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                     forHTTPHeaderField: "Accept")
        req.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")

        var html = ""
        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode >= 200, http.statusCode < 300 else {
                return
            }
            html = String(decoding: data.prefix(500_000), as: UTF8.self)
        } catch {
            return
        }
        if html.isEmpty || Task.isCancelled { return }

        let deep = LWDeep.analyze(html: html, pageURL: pageURL, user: user, knownBio: res.bio)
        if deep.isEmpty { return }

        if res.uid.isEmpty { res.uid = deep.uid }
        if res.display.isEmpty && deep.display.lowercased() != user.lowercased() {
            res.display = deep.display
        }
        if res.bio.isEmpty { res.bio = deep.bio }
        if res.avatar.isEmpty { res.avatar = deep.avatar }
        if res.followers.isEmpty { res.followers = deep.followers }
        if res.created.isEmpty { res.created = deep.created }
        if res.location.isEmpty { res.location = deep.location }
        if res.company.isEmpty { res.company = deep.company }

        res.email = lwdAddItems(res.email, deep.emails, ", ")
        res.links = lwdAddItems(res.links, deep.links, "\n")

        var exLines: [String] = res.extra.isEmpty ? [] : res.extra.components(separatedBy: "\n")
        for item in deep.extra {
            let label = item.components(separatedBy: ": ").first ?? item
            if exLines.contains(where: { $0.hasPrefix(label + ": ") }) { continue }
            exLines.append(item)
        }
        for p in deep.phones {
            let line = "Telefon: " + p
            if !exLines.contains(line) { exLines.append(line) }
        }
        res.extra = exLines.joined(separator: "\n")
    }
}
