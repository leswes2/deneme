import SwiftUI

struct TTRow: Identifiable { let id = UUID(); let k: String; let v: String }
struct TTCard: Identifiable { let id = UUID(); let title: String; var rows: [TTRow] }
enum TTError: Error { case blocked(Int), captcha, notFound, parse, net(String) }

func ttS(_ x: Any?) -> String? { if let v = x as? String, !v.isEmpty { return v }; return nil }
func ttN(_ x: Any?) -> Int? {
    if let v = x as? Int { return v }
    if let v = x as? NSNumber { return v.intValue }
    if let v = x as? String { return Int(v) }
    return nil
}
func ttFound(_ p: String, _ t: String) -> [String] {
    guard let re = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) else { return [] }
    let ns = t as NSString
    let m = re.matches(in: t, range: NSRange(location: 0, length: ns.length))
    return Array(Set(m.map { ns.substring(with: $0.range) })).sorted()
}
func ttDate(_ ts: Int?) -> String? {
    guard let ts = ts, ts > 0 else { return nil }
    let f = DateFormatter(); f.dateFormat = "dd.MM.yyyy HH:mm"
    return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
}
func ttYesNo(_ b: Bool?) -> String { b == nil ? "veri yok (alan sayfada yok)" : (b! ? "Evet" : "Hayır") }

enum TTStore {
    static func record(id: String, name: String) -> [String] {
        var d = UserDefaults.standard.dictionary(forKey: "tt_hist") as? [String: [String]] ?? [:]
        var l = d[id] ?? []
        if !l.contains(name) { l.append(name) }
        d[id] = l
        UserDefaults.standard.set(d, forKey: "tt_hist")
        return l
    }
    static func knownName(_ id: String) -> String? {
        let d = UserDefaults.standard.dictionary(forKey: "tt_hist") as? [String: [String]] ?? [:]
        return d[id]?.last
    }
}

enum TTService {
    static let ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.5 Mobile/15E148 Safari/604.1"

    static func html(_ url: String) async throws -> String {
        guard let u = URL(string: url) else { throw TTError.parse }
        var r = URLRequest(url: u)
        r.timeoutInterval = 20
        r.setValue(ua, forHTTPHeaderField: "User-Agent")
        r.setValue("tr-TR,tr;q=0.9,en-US;q=0.8", forHTTPHeaderField: "Accept-Language")
        r.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        r.setValue("https://www.tiktok.com/", forHTTPHeaderField: "Referer")
        do {
            let (d, resp) = try await URLSession.shared.data(for: r)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 404 { throw TTError.notFound }
            if code != 200 { throw TTError.blocked(code) }
            return String(decoding: d, as: UTF8.self)
        } catch let e as TTError { throw e }
        catch { throw TTError.net(error.localizedDescription) }
    }

    static func parse(_ html: String) -> [String: Any]? {
        let p = "<script id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\"[^>]*>(.*?)</script>"
        guard let re = try? NSRegularExpression(pattern: p, options: [.dotMatchesLineSeparators]),
              let m = re.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              let r = Range(m.range(at: 1), in: html),
              let j = try? JSONSerialization.jsonObject(with: Data(html[r].utf8)) as? [String: Any],
              let scope = j["__DEFAULT_SCOPE__"] as? [String: Any]
        else { return nil }
        return scope["webapp.user-detail"] as? [String: Any]
    }

    static func oembed(_ name: String) async -> [TTRow]? {
        guard let u = URL(string: "https://www.tiktok.com/oembed?url=https://www.tiktok.com/@\(name)"),
              let res = try? await URLSession.shared.data(from: u),
              let j = try? JSONSerialization.jsonObject(with: res.0) as? [String: Any],
              let an = ttS(j["author_name"]) else { return nil }
        return [
            TTRow(k: "İsim (oEmbed)", v: an),
            TTRow(k: "Profil", v: ttS(j["author_url"]) ?? "veri yok"),
            TTRow(k: "Başlık", v: ttS(j["title"]) ?? "veri yok"),
            TTRow(k: "Görsel", v: ttS(j["thumbnail_url"]) ?? "veri yok")
        ]
    }

    static func cards(detail: [String: Any]) -> [TTCard] {
        let info = detail["userInfo"] as? [String: Any] ?? [:]
        let u = info["user"] as? [String: Any] ?? [:]
        let st = info["stats"] as? [String: Any] ?? [:]
        let no = "veri yok (sayfada yok)"
        var out: [TTCard] = []

        let uid = ttS(u["uniqueId"])
        let id = ttS(u["id"])
        out.append(TTCard(title: "Kimlik", rows: [
            TTRow(k: "Kullanıcı adı", v: uid.map { "@" + $0 } ?? no),
            TTRow(k: "Sayısal ID", v: id ?? no),
            TTRow(k: "secUid", v: ttS(u["secUid"]) ?? no),
            TTRow(k: "Takma ad", v: ttS(u["nickname"]) ?? no),
            TTRow(k: "Bölge", v: ttS(u["region"]) ?? "veri yok (TikTok vermiyor)"),
            TTRow(k: "Dil", v: ttS(u["language"]) ?? "veri yok (TikTok vermiyor)"),
            TTRow(k: "Avatar HD", v: ttS(u["avatarLarger"]) ?? ttS(u["avatarMedium"]) ?? no)
        ]))

        let comm = (u["commerceUserInfo"] as? [String: Any])?["commerceUser"] as? Bool
        let bioLink = (u["bioLink"] as? [String: Any])?["link"] as? String
        out.append(TTCard(title: "Hesap", rows: [
            TTRow(k: "Durum", v: (u["privateAccount"] as? Bool).map { $0 ? "Gizli" : "Açık" } ?? no),
            TTRow(k: "Doğrulanmış", v: ttYesNo(u["verified"] as? Bool)),
            TTRow(k: "Ticari hesap", v: ttYesNo(comm)),
            TTRow(k: "Satıcı", v: ttYesNo(u["ttSeller"] as? Bool)),
            TTRow(k: "Organizasyon", v: ttYesNo(u["isOrganization"] as? Int == 1 ? true : (u["isOrganization"] as? Bool))),
            TTRow(k: "Bio linki", v: bioLink ?? "veri yok (link yok)")
        ]))

        let fo = ttN(st["followerCount"]), fi = ttN(st["followingCount"])
        let he = ttN(st["heartCount"]) ?? ttN(st["heart"]), vi = ttN(st["videoCount"]), fr = ttN(st["friendCount"])
        func f(_ x: Int?) -> String { x.map { String($0) } ?? no }
        var ratio = "veri yok (takipçi 0 ya da yok)"
        if let he = he, let fo = fo, fo > 0 { ratio = String(format: "%.2f (hesaplandı)", Double(he) / Double(fo)) }
        var ff = "veri yok"
        if let fo = fo, let fi = fi, fi > 0 { ff = String(format: "%.2f (hesaplandı)", Double(fo) / Double(fi)) }
        out.append(TTCard(title: "İstatistik", rows: [
            TTRow(k: "Takipçi", v: f(fo)), TTRow(k: "Takip", v: f(fi)),
            TTRow(k: "Beğeni", v: f(he)), TTRow(k: "Video", v: f(vi)),
            TTRow(k: "Arkadaş", v: f(fr)),
            TTRow(k: "Beğeni/Takipçi", v: ratio), TTRow(k: "Takipçi/Takip", v: ff)
        ]))

        let bio = ttS(u["signature"]) ?? ""
        let mails = ttFound("[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}", bio)
        let phones = ttFound("\\+?\\d[\\d\\s().-]{8,}\\d", bio)
        let ments = ttFound("(?<![\\w.])@[A-Z0-9_.]{2,24}", bio)
        let links = ttFound("https?://\\S+|www\\.\\S+", bio)
        func j(_ a: [String]) -> String { a.isEmpty ? "bulunamadı" : a.joined(separator: ", ") }
        out.append(TTCard(title: "Bio", rows: [
            TTRow(k: "Metin", v: bio.isEmpty ? "boş" : bio),
            TTRow(k: "E-posta", v: j(mails)), TTRow(k: "Telefon", v: j(phones)),
            TTRow(k: "Bahsedilen", v: j(ments)), TTRow(k: "Linkler", v: j(links))
        ]))

        var ch: [TTRow] = [
            TTRow(k: "Kullanıcı adı son değişim", v: ttDate(ttN(u["uniqueIdModifyTime"])) ?? "veri yok (değişmemiş ya da yok)"),
            TTRow(k: "Takma ad son değişim", v: ttDate(ttN(u["nickNameModifyTime"])) ?? "veri yok (değişmemiş ya da yok)")
        ]
        if let id = id, let uid = uid {
            let h = TTStore.record(id: id, name: uid)
            ch.append(TTRow(k: "Cihaz kaydı (bu ID)", v: h.map { "@" + $0 }.joined(separator: " → ")))
            if h.count > 1 { ch.append(TTRow(k: "UYARI", v: "Kullanıcı adı değişti: @\(h[h.count - 2]) → @\(uid)")) }
        }
        out.append(TTCard(title: "Değişiklikler", rows: ch))
        return out
    }
}

@MainActor final class TTVM: ObservableObject {
    @Published var cards: [TTCard] = []
    @Published var loading = false
    @Published var err: String?
    @Published var stamp = ""

    func msg(_ e: Error) -> String {
        guard let t = e as? TTError else { return e.localizedDescription }
        switch t {
        case .blocked(let c): return "veri yok (TikTok engelledi, kod \(c); biraz sonra dene)"
        case .captcha: return "veri yok (bot doğrulaması istendi)"
        case .notFound: return "veri yok (kullanıcı/ID bulunamadı)"
        case .parse: return "veri yok (sayfa okunamadı)"
        case .net(let s): return "veri yok (bağlantı: \(s))"
        }
    }

    func run(_ raw: String) async {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "@", with: "")
        guard !q.isEmpty else { return }
        loading = true; err = nil; cards = []
        defer { loading = false }
        let isID = q.allSatisfy { $0.isNumber }
        var target = q
        var notes: [TTRow] = []
        if isID, let k = TTStore.knownName(q) {
            target = k
            notes.append(TTRow(k: "ID eşleşmesi", v: "@\(k) (cihaz geçmişinden)"))
        }
        let url = (isID && target == q) ? "https://www.tiktok.com/share/user/\(q)" : "https://www.tiktok.com/@\(target)"
        do {
            let h = try await TTService.html(url)
            guard let d = TTService.parse(h) else {
                let l = h.lowercased()
                throw (l.contains("captcha") || l.contains("verify")) ? TTError.captcha : TTError.parse
            }
            if let sc = ttN(d["statusCode"]), sc != 0 { throw TTError.notFound }
            var c = TTService.cards(detail: d)
            if !notes.isEmpty { c.insert(TTCard(title: "Not", rows: notes), at: 0) }
            cards = c
        } catch {
            err = msg(error)
            if !isID || target != q, let o = await TTService.oembed(target) {
                cards = [TTCard(title: "oEmbed (yedek kaynak)", rows: o)]
            }
        }
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        stamp = "Son güncelleme: " + f.string(from: Date())
    }

    var allText: String {
        cards.map { c in c.title + "\n" + c.rows.map { $0.k + ": " + $0.v }.joined(separator: "\n") }.joined(separator: "\n\n")
    }
}

struct TTView: View {
    @StateObject private var vm = TTVM()
    @State private var input = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("TikTok").font(.largeTitle.bold()).foregroundColor(.white)
                Text("Kullanıcı adı veya sayısal ID").foregroundColor(.gray)
                TextField("@kullanici veya ID", text: $input)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .padding(12).background(Color.white.opacity(0.08)).cornerRadius(10)
                    .foregroundColor(.white)
                    .onSubmit { Task { await vm.run(input) } }
                Button { Task { await vm.run(input) } } label: {
                    Text(vm.loading ? "Sorgulanıyor..." : "Sorgula").bold()
                        .frame(maxWidth: .infinity).padding(12)
                        .background(Color.red.opacity(0.85)).foregroundColor(.white).cornerRadius(10)
                }.disabled(vm.loading)
                if vm.loading { ProgressView().frame(maxWidth: .infinity) }
                if let e = vm.err { Text(e).foregroundColor(.orange).font(.callout) }
                ForEach(vm.cards) { c in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(c.title).font(.headline).foregroundColor(.red)
                        ForEach(c.rows) { r in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.k).font(.caption).foregroundColor(.gray)
                                Text(r.v).font(.callout).foregroundColor(r.k == "UYARI" ? .yellow : .white)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14).background(Color.white.opacity(0.06)).cornerRadius(14)
                }
                if !vm.cards.isEmpty {
                    Button("Tümünü kopyala") { UIPasteboard.general.string = vm.allText }
                        .foregroundColor(.red)
                    Text(vm.stamp).font(.caption).foregroundColor(.gray)
                }
            }
            .padding(16)
        }
        .background(Color(red: 0.05, green: 0.06, blue: 0.09).ignoresSafeArea())
    }
}
