import SwiftUI
import CryptoKit

// MARK: - Modeller (snake_case -> camelCase otomatik)

struct GHProfile: Decodable {
    let login: String?
    let id: Int?
    let nodeId: String?
    let type: String?
    let siteAdmin: Bool?
    let name: String?
    let company: String?
    let blog: String?
    let location: String?
    let email: String?
    let hireable: Bool?
    let bio: String?
    let twitterUsername: String?
    let publicRepos: Int?
    let publicGists: Int?
    let followers: Int?
    let following: Int?
    let createdAt: String?
    let updatedAt: String?
    let avatarUrl: String?
    let gravatarId: String?
    let message: String?
}

struct GHRepo: Decodable {
    struct License: Decodable { let spdxId: String? }
    let name: String
    let htmlUrl: String?
    let language: String?
    let stargazersCount: Int?
    let watchersCount: Int?
    let defaultBranch: String?
    let size: Int?
    let fork: Bool?
    let hasPages: Bool?
    let pushedAt: String?
    let license: License?
}

struct GHLogin: Decodable { let login: String? }
struct GHSub: Decodable { let name: String? }
struct GHGPG: Decodable {
    struct Mail: Decodable { let email: String? }
    let keyId: String?
    let emails: [Mail]?
}
struct GHSearch: Decodable { let totalCount: Int? }

// MARK: - Rapor

struct OSINTSection: Identifiable {
    let id = UUID()
    let title: String
    var rows: [(String, String)]
}

// MARK: - Servis

enum OSINTError: LocalizedError {
    case notFound(String), empty
    var errorDescription: String? {
        switch self {
        case .notFound(let u): return "'\(u)' kullanıcı adlı hedef bulunamadı!"
        case .empty: return "Kullanıcı adı boş bırakılamaz."
        }
    }
}

struct GitHubOSINT {
    private let session: URLSession
    private let decoder: JSONDecoder

    init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 10
        session = URLSession(configuration: cfg)
        decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
    }

    private func fetch(_ urlString: String) async -> Data? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        req.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
        return try? await session.data(for: req).0
    }

    private func array<T: Decodable>(_ data: Data?, as: T.Type) -> [T] {
        guard let data, let r = try? decoder.decode([T].self, from: data) else { return [] }
        return r
    }

    // events JSON'unda özyinelemeli olarak author.<key> değerlerini topla
    private func collect(_ obj: Any, key: String, into set: inout Set<String>) {
        if let d = obj as? [String: Any] {
            if let a = d["author"] as? [String: Any], let v = a[key] as? String { set.insert(v) }
            for (_, v) in d { collect(v, key: key, into: &set) }
        } else if let arr = obj as? [Any] {
            for v in arr { collect(v, key: key, into: &set) }
        }
    }

    // ssh-keygen -lf eşleniği: SHA256 + base64 (padding'siz)
    private func fingerprint(_ line: String) -> String? {
        let parts = line.split(separator: " ")
        guard parts.count >= 2, let blob = Data(base64Encoded: String(parts[1])) else { return nil }
        let b64 = Data(SHA256.hash(data: blob)).base64EncodedString().replacingOccurrences(of: "=", with: "")
        return "SHA256:" + b64
    }

    func run(username: String) async throws -> [OSINTSection] {
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !user.isEmpty else { throw OSINTError.empty }
        let base = "https://api.github.com/users/\(user)"

        async let pD = fetch(base)
        async let rD = fetch("\(base)/repos?per_page=100&sort=updated")
        async let oD = fetch("\(base)/orgs")
        async let eD = fetch("\(base)/events?per_page=100")
        async let sD = fetch("\(base)/starred?per_page=100")
        async let kD = fetch("https://github.com/\(user).keys")
        async let gD = fetch("\(base)/gpg_keys")
        async let iD = fetch("https://api.github.com/search/issues?q=author:\(user)")
        async let fwD = fetch("\(base)/followers?per_page=10")
        async let fgD = fetch("\(base)/following?per_page=10")
        async let subD = fetch("\(base)/subscriptions?per_page=10")

        let (profileData, reposData, orgsData, eventsData, starredData) = await (pD, rD, oD, eD, sD)
        let (keysData, gpgData, issuesData, followersData, followingData, subsData) = await (kD, gD, iD, fwD, fgD, subD)

        guard let profileData, let p = try? decoder.decode(GHProfile.self, from: profileData),
              p.message != "Not Found", p.id != nil else {
            throw OSINTError.notFound(user)
        }

        let repos = array(reposData, as: GHRepo.self)
        let orgs = array(orgsData, as: GHLogin.self).compactMap(\.login)
        let starredCount = (try? JSONSerialization.jsonObject(with: starredData ?? Data()) as? [Any])?.count ?? 0
        let gpg = array(gpgData, as: GHGPG.self)
        let followers = array(followersData, as: GHLogin.self).compactMap(\.login)
        let following = array(followingData, as: GHLogin.self).compactMap(\.login)
        let subs = array(subsData, as: GHSub.self).compactMap(\.name)
        let totalIssues = issuesData.flatMap { try? decoder.decode(GHSearch.self, from: $0) }?.totalCount ?? 0

        // Depo analizi
        let publicRepos = p.publicRepos ?? 0
        var forked = 0, original = 0
        if !repos.isEmpty {
            let rawForked = repos.filter { $0.fork == true }.count
            forked = (rawForked * publicRepos) / repos.count
            original = publicRepos - forked
        }
        let langs = repos.compactMap(\.language)
        let primaryLang = Dictionary(grouping: langs, by: { $0 }).max { $0.value.count < $1.value.count }?.key
        let allLangs = Set(langs).sorted().joined(separator: ", ")
        let topRepo = repos.max { ($0.stargazersCount ?? 0) < ($1.stargazersCount ?? 0) }
        let last = repos.first

        // Events
        var commitEmails = Set<String>(), commitNames = Set<String>()
        var recentMsg = "Yakın zamanda commit mesajı yok"
        var lastEventType = "Aktif Etkinlik Yok", eventRepo = "Yok"
        if let eventsData, let json = try? JSONSerialization.jsonObject(with: eventsData) as? [[String: Any]] {
            collect(json, key: "email", into: &commitEmails)
            collect(json, key: "name", into: &commitNames)
            commitEmails = commitEmails.filter { !$0.contains("noreply") }
            if let push = json.first(where: { $0["type"] as? String == "PushEvent" }),
               let payload = push["payload"] as? [String: Any],
               let commits = payload["commits"] as? [[String: Any]],
               let msg = commits.first?["message"] as? String { recentMsg = msg }
            lastEventType = json.first?["type"] as? String ?? lastEventType
            eventRepo = (json.first?["repo"] as? [String: Any])?["name"] as? String ?? "Yok"
        }

        // SSH
        let sshLines = String(data: keysData ?? Data(), encoding: .utf8)?
            .split(separator: "\n").map(String.init).filter { $0.hasPrefix("ssh-") } ?? []
        let keyTypes = Set(sshLines.compactMap { $0.split(separator: " ").first.map(String.init) }).sorted().joined(separator: ", ")
        let fps = sshLines.compactMap(fingerprint).joined(separator: ", ")

        let gpgEmails = Set(gpg.flatMap { $0.emails ?? [] }.compactMap(\.email)).sorted().joined(separator: ", ")
        let gpgKeys = gpg.compactMap(\.keyId).joined(separator: ", ")

        // Hesap yaşı
        var ageText = "Bilinmiyor"
        if let c = p.createdAt, let y = Int(c.prefix(4)) {
            let now = Calendar.current.component(.year, from: Date())
            ageText = "\(now - y) Yıllık Hesap"
        }

        func v(_ s: String?) -> String { (s?.isEmpty == false) ? s! : "Yok" }
        func j(_ a: [String], _ empty: String = "Yok") -> String { a.isEmpty ? empty : a.joined(separator: ", ") }

        return [
            OSINTSection(title: "1. PROFİL VE KİMLİK METAVERİLERİ", rows: [
                ("Kullanıcı Adı", user),
                ("Sayısal ID", p.id.map(String.init) ?? "Yok"),
                ("GraphQL Node ID", v(p.nodeId)),
                ("Hesap Türü", v(p.type)),
                ("GitHub Yönetici Durumu", String(p.siteAdmin ?? false)),
                ("Profil Fotoğrafı URL", v(p.avatarUrl)),
                ("Gravatar / Avatar ID", v(p.gravatarId))
            ]),
            OSINTSection(title: "2. KİŞİSEL VE İLETİŞİM BİLGİLERİ", rows: [
                ("İsim", v(p.name)), ("Biyografi", v(p.bio)), ("Konum", v(p.location)),
                ("Şirket", v(p.company)), ("Profilde Açık E-Posta", v(p.email)),
                ("Commit'lerden Sızan E-Postalar", j(commitEmails.sorted(), "Bulunamadı")),
                ("Commit'lerden Sızan İsimler", j(commitNames.sorted(), "Bulunamadı")),
                ("GPG Anahtar E-Postaları", gpgEmails.isEmpty ? "Bulunamadı" : gpgEmails),
                ("Twitter / X", v(p.twitterUsername)), ("Web Sitesi / Blog", v(p.blog)),
                ("İş Tekliflerine Açıklık", p.hireable.map { String($0) } ?? "Belirtilmemiş")
            ]),
            OSINTSection(title: "3. SOSYAL AĞ VE ETKİLEŞİMLER", rows: [
                ("Takipçi Sayısı", String(p.followers ?? 0)),
                ("Takip Edilen Sayısı", String(p.following ?? 0)),
                ("Örnek Takipçiler", j(followers)),
                ("Örnek Takip Edilenler", j(following)),
                ("Abone Olunan Depolar", j(subs)),
                ("Üye Olunan Organizasyonlar", j(orgs)),
                ("Yıldızlanan Depo Sayısı", String(starredCount))
            ]),
            OSINTSection(title: "4. DEPO VE KOD ANALİZLERİ", rows: [
                ("Toplam Açık Depo", String(publicRepos)),
                ("Tahmini Özgün Depolar", String(original)),
                ("Tahmini Fork Depolar", String(forked)),
                ("Açık Gist Sayısı", String(p.publicGists ?? 0)),
                ("En Çok Yıldız Alan Repo", topRepo.map { "\($0.name) (\($0.stargazersCount ?? 0) Star)" } ?? "Yok"),
                ("Baskın Yazılım Dili", primaryLang ?? "Tespit Edilemedi"),
                ("Tespit Edilen Tüm Diller", allLangs.isEmpty ? "Yok" : allLangs),
                ("Son Güncellenen Depo", last.map { "\($0.name) (\(v($0.htmlUrl)))" } ?? "Yok"),
                ("Depo Boyutu", "\(last?.size ?? 0) KB"),
                ("Varsayılan Branch", v(last?.defaultBranch)),
                ("Depo Yıldız Sayısı", String(last?.stargazersCount ?? 0)),
                ("Depo İzleyici Sayısı", String(last?.watchersCount ?? 0)),
                ("GitHub Pages Etkin mi?", String(last?.hasPages ?? false)),
                ("Son Deponun Lisansı", last?.license?.spdxId ?? "Lisanssız"),
                ("Oluşturulan Toplam Issue / PR", String(totalIssues))
            ]),
            OSINTSection(title: "4.1. SON GÜNCELLENEN DEPOLAR", rows: repos.prefix(5).map {
                ($0.name, "Dil: \($0.language ?? "Bilinmiyor") | Star: \($0.stargazersCount ?? 0) | Branch: \($0.defaultBranch ?? "-")\n\($0.htmlUrl ?? "")")
            }),
            OSINTSection(title: "5. ZAMAN İZLERİ VE AKTİVİTE", rows: [
                ("Hesap Oluşturulma", "\(v(p.createdAt)) (\(ageText))"),
                ("Profil Son Güncelleme", v(p.updatedAt)),
                ("Son Push Tarihi", v(last?.pushedAt)),
                ("Son Etkinlik Türü", lastEventType),
                ("Etkileşim Kurulan Son Repo", eventRepo),
                ("Son Commit Mesajı", recentMsg)
            ]),
            OSINTSection(title: "6. GÜVENLİK VE KRİPTOGRAFİK ANAHTARLAR", rows: [
                ("SSH Anahtar Sayısı", String(sshLines.count)),
                ("SSH Anahtar Türleri", keyTypes.isEmpty ? "Açık SSH Anahtarı Yok" : keyTypes),
                ("SSH Fingerprints", fps.isEmpty ? "Hesaplanamadı" : fps),
                ("GPG Anahtar ID'leri", gpgKeys.isEmpty ? "Açık GPG Anahtarı Yok" : gpgKeys)
            ])
        ]
    }
}

// MARK: - SwiftUI Ekranı

struct DarkGitHubView: View {
    @State private var username = ""
    @State private var loading = false
    @State private var error: String?
    @State private var sections: [OSINTSection] = []

    var body: some View {
        NavigationView {
            List {
                Section {
                    TextField("Hedef GitHub Kullanıcı Adı", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        Task { await scan() }
                    } label: {
                        HStack {
                            Text("Taramayı Başlat")
                            if loading { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(loading)
                    if let error { Text(error).foregroundStyle(.red) }
                }
                ForEach(sections) { s in
                    Section(s.title) {
                        ForEach(Array(s.rows.enumerated()), id: \.offset) { _, row in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.0).font(.caption).foregroundStyle(.red)
                                Text(row.1).font(.footnote).textSelection(.enabled)
                            }
                        }
                    }
                }
            }
            .navigationTitle("GitHub OSINT")
        }
        .navigationViewStyle(.stack)
    }

    private func scan() async {
        loading = true; error = nil; sections = []
        defer { loading = false }
        do { sections = try await GitHubOSINT().run(username: username) }
        catch { self.error = error.localizedDescription }
    }
}
