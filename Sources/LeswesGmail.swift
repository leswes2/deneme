import SwiftUI
import CryptoKit
import UIKit

// Gmail/e-posta OSINT v2: sadece herkese açık kaynaklar (önek: lwsg)

struct LWSGResult {
    var email = ""
    var variants: [String] = []
    var isGmail = false
    var guess = ""
    var verdict = ""
    var evidence: [String] = []
    var display = ""
    var about = ""
    var location = ""
    var avatar = ""
    var accounts: [String] = []
    var githubUsers: [String] = []
    var commitNames: [String] = []
    var commitEmails: [String] = []
    var commitRepos: [String] = []
    var pgp: [String] = []
    var notes: [String] = []
}

enum LWSGError: LocalizedError {
    case invalid
    var errorDescription: String? { "Geçerli bir e-posta adresi gir." }
}

final class LeswesGmail: @unchecked Sendable {

    static func clean(_ raw: String) throws -> String {
        let e = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let p = "^[a-z0-9._%+-]+@[a-z0-9.-]+\\.[a-z]{2,}$"
        if e.range(of: p, options: .regularExpression) == nil { throw LWSGError.invalid }
        return e
    }

    private static func sha256(_ s: String) -> String {
        let d = SHA256.hash(data: Data(s.utf8))
        return d.map { String(format: "%02x", $0) }.joined()
    }

    /// Gmail varyantları ve geçerlilik kontrolü
    static func analyze(_ email: String) -> (variants: [String], isGmail: Bool, valid: Bool, why: String, name: String) {
        let parts = email.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let local = parts.first ?? ""
        let domain = parts.count > 1 ? parts[1] : ""
        let noPlus = local.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? local
        let isGmail = (domain == "gmail.com" || domain == "googlemail.com")
        var list: [String] = [email]
        var valid = true
        var why = ""
        if isGmail {
            let dotless = noPlus.replacingOccurrences(of: ".", with: "")
            list.append(noPlus + "@" + domain)
            list.append(dotless + "@gmail.com")
            list.append(dotless + "@googlemail.com")
            let okChars = noPlus.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ".") }
            if !okChars {
                valid = false; why = "Gmail adresinde sadece harf, rakam ve nokta olabilir."
            } else if noPlus.hasPrefix(".") || noPlus.hasSuffix(".") || noPlus.contains("..") {
                valid = false; why = "Gmail adresi nokta ile başlayamaz, bitemez ve art arda nokta olamaz."
            } else if dotless.count < 6 || dotless.count > 30 {
                valid = false; why = "Gmail kullanıcı adı 6-30 karakter olmalı (noktalar sayılmaz)."
            }
            return (unique(list), true, valid, why, noPlus)
        }
        if noPlus != local { list.append(noPlus + "@" + domain) }
        return (unique(list), false, true, "", noPlus)
    }

    private static func unique(_ a: [String]) -> [String] {
        var seen = Set<String>(); var out: [String] = []
        for s in a where !seen.contains(s) { seen.insert(s); out.append(s) }
        return out
    }

    private func getRaw(_ urlString: String, token: String, github: Bool) async -> (Int, Data?) {
        guard let url = URL(string: urlString) else { return (-1, nil) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("LeswesGmail", forHTTPHeaderField: "User-Agent")
        if github {
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            if !token.isEmpty { req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, data)
        } catch {
            return (-1, nil)
        }
    }

    private func json(_ d: Data?) -> Any? {
        guard let d = d else { return nil }
        return try? JSONSerialization.jsonObject(with: d, options: [])
    }

    private func add(_ list: inout [String], _ v: String?) {
        guard let v = v?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty else { return }
        if !list.contains(v) { list.append(v) }
    }

    private func ghNote(_ code: Int, _ what: String, _ notes: inout [String]) {
        if code == 200 || code == 404 { return }
        if code == 403 || code == 429 {
            notes.append("GitHub hız sınırı (" + what + "): 1 dakika bekle veya token gir.")
        } else if code == 422 {
            notes.append("GitHub bu aramayı kabul etmedi (" + what + ").")
        } else if code == -1 {
            notes.append("Bağlantı hatası (" + what + ").")
        } else {
            notes.append("GitHub HTTP \(code) (" + what + ").")
        }
    }

    func run(email raw: String, token: String) async throws -> LWSGResult {
        let email = try LeswesGmail.clean(raw)
        let an = LeswesGmail.analyze(email)
        var r = LWSGResult()
        r.email = email
        r.variants = an.variants
        r.isGmail = an.isGmail
        r.guess = an.name

        if an.isGmail && !an.valid {
            r.verdict = "YOK: " + an.why
            r.notes.append("Bu adres Gmail kurallarına uymuyor, sorgu yapılmadı.")
            return r
        }

        // 1) Gravatar profil + avatar
        for v in an.variants {
            let h = LeswesGmail.sha256(v)
            let (code, data) = await getRaw("https://en.gravatar.com/\(h).json", token: "", github: false)
            if code == 200, let d = json(data) as? [String: Any],
               let entry = (d["entry"] as? [[String: Any]])?.first {
                if r.display.isEmpty { r.display = entry["displayName"] as? String ?? "" }
                if r.about.isEmpty { r.about = entry["aboutMe"] as? String ?? "" }
                if r.location.isEmpty { r.location = entry["currentLocation"] as? String ?? "" }
                if r.avatar.isEmpty { r.avatar = entry["thumbnailUrl"] as? String ?? "" }
                for a in (entry["accounts"] as? [[String: Any]]) ?? [] { add(&r.accounts, a["url"] as? String) }
                for u in (entry["urls"] as? [[String: Any]]) ?? [] { add(&r.accounts, u["value"] as? String) }
                r.evidence.append("Gravatar profili: " + v)
            }
            let (ac, _) = await getRaw("https://gravatar.com/avatar/\(h)?d=404", token: "", github: false)
            if ac == 200 {
                if r.avatar.isEmpty { r.avatar = "https://gravatar.com/avatar/\(h)?s=200" }
                r.evidence.append("Gravatar fotoğrafı: " + v)
            }
        }

        // 2) GitHub kullanıcı + commit araması
        for v in an.variants {
            let enc = v.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? v
            let (c1, d1) = await getRaw("https://api.github.com/search/users?q=\(enc)+in:email", token: token, github: true)
            ghNote(c1, "kullanıcı araması", &r.notes)
            if c1 == 200, let d = json(d1) as? [String: Any] {
                for it in (d["items"] as? [[String: Any]]) ?? [] {
                    if let l = it["login"] as? String {
                        add(&r.githubUsers, l)
                        r.evidence.append("GitHub herkese açık e-posta eşleşti: " + l)
                    }
                }
            }
            let (c2, d2) = await getRaw("https://api.github.com/search/commits?q=author-email:\(enc)&per_page=30", token: token, github: true)
            ghNote(c2, "commit araması", &r.notes)
            if c2 == 200, let d = json(d2) as? [String: Any] {
                let items = (d["items"] as? [[String: Any]]) ?? []
                if !items.isEmpty { r.evidence.append("GitHub commit kaydı (\(items.count)+): " + v) }
                for it in items {
                    if let commit = it["commit"] as? [String: Any], let au = commit["author"] as? [String: Any] {
                        add(&r.commitNames, au["name"] as? String)
                    }
                    if let au = it["author"] as? [String: Any] { add(&r.githubUsers, au["login"] as? String) }
                    if let repo = it["repository"] as? [String: Any] { add(&r.commitRepos, repo["full_name"] as? String) }
                }
            }
            if c1 == 403 || c1 == 429 || c2 == 403 || c2 == 429 { break }
        }

        // 3) Bulunan GitHub hesaplarının herkese açık olaylarından commit e-postaları (noreply dahil)
        for u in r.githubUsers.prefix(2) {
            let (c, d) = await getRaw("https://api.github.com/users/\(u)/events/public?per_page=30", token: token, github: true)
            ghNote(c, "olay listesi", &r.notes)
            if c == 200, let arr = json(d) as? [[String: Any]] {
                for ev in arr {
                    guard let p = ev["payload"] as? [String: Any],
                          let cs = p["commits"] as? [[String: Any]] else { continue }
                    for cm in cs {
                        if let au = cm["author"] as? [String: Any] {
                            add(&r.commitEmails, au["email"] as? String)
                            add(&r.commitNames, au["name"] as? String)
                        }
                    }
                }
            }
        }

        // 4) keys.openpgp.org (kişi kendi yayımladıysa)
        for v in an.variants {
            let enc = v.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? v
            let (c, _) = await getRaw("https://keys.openpgp.org/vks/v1/by-email/\(enc)", token: "", github: false)
            if c == 200 {
                r.pgp.append(v)
                r.evidence.append("Herkese açık PGP anahtarı: " + v)
            }
        }

        // Karar
        if !r.evidence.isEmpty {
            r.verdict = "VAR (kanıtlı): bu adres herkese açık kayıtlarda kullanılmış."
        } else if r.notes.contains(where: { $0.contains("hız sınırı") || $0.contains("Bağlantı hatası") }) {
            r.verdict = "İZ YOK ama sorgu eksik kaldı (hız sınırı/ağ). Biraz bekleyip tekrar dene."
        } else {
            r.verdict = "İZ YOK: herkese açık kayıt bulunamadı. Bu, hesabın olmadığı anlamına gelmez."
        }
        return r
    }

    static func searchLinks(_ email: String) -> [(String, String)] {
        let q = ("\"" + email + "\"").addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? email
        return [
            ("Google", "https://www.google.com/search?q=" + q),
            ("Bing", "https://www.bing.com/search?q=" + q),
            ("DuckDuckGo", "https://duckduckgo.com/?q=" + q)
        ]
    }
}

// MARK: - Ekran

struct LeswesGmailView: View {
    @State private var email = ""
    @State private var token = ""
    @State private var loading = false
    @State private var error = ""
    @State private var result: LWSGResult? = nil
    @State private var uname = ""
    @State private var scanning = false
    @State private var scanDone = false
    @State private var scanError = ""
    @State private var foundSites: [LWSResult] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Gmail / E-posta Sorgu").font(.title2).bold()
                Text("Sadece herkese açık kaynaklar. Kendi adresin veya izinli adres için kullan.")
                    .font(.footnote).foregroundColor(.secondary)

                TextField("ornek@gmail.com", text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled(true)
                    .padding(10)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(10)

                SecureField("GitHub token (isteğe bağlı, sınırı artırır)", text: $token)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .padding(10)
                    .background(Color.gray.opacity(0.2))
                    .cornerRadius(10)

                Button(action: start) {
                    Text(loading ? "Sorgulanıyor…" : "Sorgula")
                        .frame(maxWidth: .infinity).padding(10)
                        .background(Color.green).foregroundColor(.white).cornerRadius(10)
                }
                .disabled(loading)

                if !error.isEmpty { Text(error).foregroundColor(.red) }

                if let r = result {
                    Text(r.verdict)
                        .font(.headline)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(verdictColor(r.verdict).opacity(0.25))
                        .cornerRadius(10)

                    if let u = URL(string: r.avatar), !r.avatar.isEmpty {
                        AsyncImage(url: u) { img in
                            img.resizable().scaledToFill()
                        } placeholder: {
                            ProgressView()
                        }
                        .frame(width: 96, height: 96)
                        .clipShape(Circle())
                    }

                    section("Kanıtlar", r.evidence.joined(separator: "\n"))
                    section("Denenen varyantlar", r.variants.joined(separator: "\n"))
                    section("Gravatar adı", r.display)
                    section("Gravatar konum", r.location)
                    section("Gravatar bio", r.about)
                    section("Bağlı hesaplar / bağlantılar", r.accounts.joined(separator: "\n"))
                    section("GitHub hesapları", r.githubUsers.map { "https://github.com/" + $0 }.joined(separator: "\n"))
                    section("Commit'lerde görünen adlar", r.commitNames.joined(separator: ", "))
                    section("Commit e-postaları (noreply dahil)", r.commitEmails.joined(separator: "\n"))
                    section("Commit yapılan repolar", r.commitRepos.prefix(10).joined(separator: "\n"))
                    section("PGP anahtarı bulunan adresler", r.pgp.joined(separator: "\n"))
                    section("Notlar", r.notes.joined(separator: "\n"))

                    Button("Sonuçları kopyala") { UIPasteboard.general.string = summary(r) }
                        .padding(.top, 4)

                    Text("Web izleri (Safari'de açılır)").font(.headline).padding(.top, 6)
                    ForEach(LeswesGmail.searchLinks(r.email), id: \.0) { item in
                        if let url = URL(string: item.1) {
                            Link(item.0 + " ile ara", destination: url)
                        }
                    }

                    Divider().padding(.vertical, 6)
                    Text("Kullanıcı adı taraması").font(.headline)
                    Text("Adresten çıkan ad aday olarak gelir, istersen değiştir. Aynı kişi olduğu garanti değildir.")
                        .font(.footnote).foregroundColor(.secondary)
                    TextField("kullanıcı adı", text: $uname)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .padding(10)
                        .background(Color.gray.opacity(0.2))
                        .cornerRadius(10)
                    Button(action: scan) {
                        Text(scanning ? "Taranıyor…" : "Bu adı sitelerde tara")
                            .frame(maxWidth: .infinity).padding(10)
                            .background(Color.blue).foregroundColor(.white).cornerRadius(10)
                    }
                    .disabled(scanning)

                    if !scanError.isEmpty { Text(scanError).foregroundColor(.red) }
                    if scanDone && foundSites.isEmpty && scanError.isEmpty {
                        Text("Hiçbir sitede doğrulanmış profil bulunamadı.").foregroundColor(.secondary)
                    }
                    ForEach(foundSites) { s in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name + " · " + s.category).bold()
                            if let u = URL(string: s.link) { Link(s.link, destination: u).font(.footnote) }
                            ForEach(Array(s.details.prefix(4).enumerated()), id: \.offset) { _, d in
                                if d.0 != "Avatar" {
                                    Text(d.0 + ": " + d.1).font(.footnote).foregroundColor(.secondary)
                                }
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.gray.opacity(0.12))
                        .cornerRadius(8)
                    }
                }
            }
            .padding()
        }
    }

    private func verdictColor(_ v: String) -> Color {
        if v.hasPrefix("VAR") { return .green }
        if v.hasPrefix("YOK") { return .red }
        return .orange
    }

    @ViewBuilder
    private func section(_ title: String, _ value: String) -> some View {
        if !value.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundColor(.secondary)
                Text(value).textSelection(.enabled)
            }
        }
    }

    private func summary(_ r: LWSGResult) -> String {
        var s = "E-posta: " + r.email + "\n" + r.verdict + "\n"
        if !r.evidence.isEmpty { s += "Kanıtlar:\n" + r.evidence.joined(separator: "\n") + "\n" }
        if !r.display.isEmpty { s += "Ad: " + r.display + "\n" }
        if !r.accounts.isEmpty { s += "Hesaplar:\n" + r.accounts.joined(separator: "\n") + "\n" }
        if !r.githubUsers.isEmpty { s += "GitHub: " + r.githubUsers.joined(separator: ", ") + "\n" }
        if !r.commitNames.isEmpty { s += "Commit adları: " + r.commitNames.joined(separator: ", ") + "\n" }
        if !r.commitEmails.isEmpty { s += "Commit e-postaları: " + r.commitEmails.joined(separator: ", ") + "\n" }
        for f in foundSites { s += f.name + ": " + f.link + "\n" }
        return s
    }

    private func start() {
        error = ""
        result = nil
        foundSites = []
        scanDone = false
        scanError = ""
        loading = true
        let input = email
        let tk = token
        Task {
            do {
                let r = try await LeswesGmail().run(email: input, token: tk)
                await MainActor.run {
                    result = r
                    uname = r.guess
                    loading = false
                }
            } catch {
                await MainActor.run { self.error = error.localizedDescription; loading = false }
            }
        }
    }

    private func scan() {
        scanError = ""
        scanDone = false
        foundSites = []
        scanning = true
        let name = uname
        Task {
            do {
                _ = try await LeswesScan().run(username: name) { r in
                    if r.state == .found { foundSites.append(r) }
                }
                await MainActor.run { scanDone = true; scanning = false }
            } catch {
                await MainActor.run { scanError = error.localizedDescription; scanning = false }
            }
        }
    }
}
