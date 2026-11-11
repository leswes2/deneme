import SwiftUI
import Foundation

// MARK: - Modeller
enum QXKind: Int, CaseIterable, Identifiable {
    case dns, rdap, http
    var id: Int { rawValue }
    var title: String {
        switch self { case .dns: return "DNS"; case .rdap: return "Whois"; case .http: return "HTTP" }
    }
    var historyName: String {
        switch self { case .dns: return "DNS"; case .rdap: return "Whois/RDAP"; case .http: return "HTTP Başlık" }
    }
    var placeholder: String {
        switch self {
        case .dns: return "example.com"
        case .rdap: return "example.com veya 8.8.8.8"
        case .http: return "example.com veya example.com:8080"
        }
    }
}
struct QXRow: Identifiable { let id = UUID(); let key: String; let value: String }
struct QXCard: Identifiable { let id = UUID(); let title: String; var rows: [QXRow] }
struct QXError: Error { let text: String }

// MARK: - Yardımcılar
func qxHost(_ s: String) -> String {
    var t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    for p in ["https://", "http://"] where t.hasPrefix(p) { t = String(t.dropFirst(p.count)) }
    if let i = t.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) { t = String(t[..<i]) }
    return t
}
func qxStripPort(_ h: String) -> String {
    if h.filter({ $0 == ":" }).count == 1, let i = h.firstIndex(of: ":") { return String(h[..<i]) }
    return h
}
func qxIsIP(_ s: String) -> Bool {
    var a = in_addr(), b = in6_addr()
    return inet_pton(AF_INET, s, &a) == 1 || inet_pton(AF_INET6, s, &b) == 1
}
func qxFetchJSON(_ url: URL, accept: String = "application/json", timeout: Double = 8) async throws -> Any {
    var req = URLRequest(url: url, timeoutInterval: timeout)
    req.setValue(accept, forHTTPHeaderField: "Accept")
    let (data, resp) = try await URLSession.shared.data(for: req)
    if let h = resp as? HTTPURLResponse {
        if h.statusCode == 404 { throw QXError(text: "Kayıt bulunamadı (404).") }
        if h.statusCode >= 400 { throw QXError(text: "Sunucu hatası: HTTP \(h.statusCode)") }
    }
    return try JSONSerialization.jsonObject(with: data)
}

// MARK: - DNS (DNS-over-HTTPS, dns.google)
func qxDNSType(_ host: String, _ name: String, _ code: Int) async -> QXCard? {
    var c = URLComponents(string: "https://dns.google/resolve")!
    c.queryItems = [URLQueryItem(name: "name", value: host), URLQueryItem(name: "type", value: name)]
    guard let url = c.url, let json = try? await qxFetchJSON(url), let obj = json as? [String: Any],
          let ans = obj["Answer"] as? [[String: Any]] else { return nil }
    var rows = [QXRow]()
    for a in ans {
        guard (a["type"] as? Int) == code, let data = a["data"] as? String else { continue }
        let ttl = (a["TTL"] as? Int).map { "TTL \($0) sn" } ?? ""
        rows.append(QXRow(key: ttl, value: data))
    }
    return rows.isEmpty ? nil : QXCard(title: "\(name) kayıtları (\(rows.count))", rows: rows)
}
func qxDNS(_ host: String) async throws -> [QXCard] {
    if qxIsIP(host) { throw QXError(text: "DNS için alan adı gir. IP için Whois sekmesini kullan.") }
    let types: [(String, Int)] = [("A", 1), ("AAAA", 28), ("CNAME", 5), ("MX", 15), ("NS", 2), ("TXT", 16), ("SOA", 6), ("CAA", 257)]
    var found = [Int: QXCard]()
    await withTaskGroup(of: (Int, QXCard?).self) { g in
        for (idx, t) in types.enumerated() {
            g.addTask { let c = await qxDNSType(host, t.0, t.1); return (idx, c) }
        }
        for await (idx, card) in g { if let c = card { found[idx] = c } }
    }
    let cards = found.keys.sorted().compactMap { found[$0] }
    if cards.isEmpty { throw QXError(text: "Kayıt bulunamadı. Alan adı mevcut olmayabilir.") }
    return cards
}

// MARK: - Whois / RDAP (rdap.org)
func qxRDAP(_ host0: String) async throws -> [QXCard] {
    let host = qxStripPort(host0)
    let isIP = qxIsIP(host)
    guard let enc = host.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
          let url = URL(string: "https://rdap.org/" + (isIP ? "ip/" : "domain/") + enc) else { throw QXError(text: "Geçersiz hedef.") }
    let json = try await qxFetchJSON(url, accept: "application/rdap+json, application/json", timeout: 12)
    guard let o = json as? [String: Any] else { throw QXError(text: "Beklenmeyen yanıt.") }
    var rows = [QXRow]()
    func add(_ k: String, _ v: String?) { if let v = v, !v.isEmpty { rows.append(QXRow(key: k, value: v)) } }
    let events = (o["events"] as? [[String: Any]]) ?? []
    func ev(_ names: [String]) -> String? {
        for e in events {
            if let a = e["eventAction"] as? String, names.contains(a), let d = e["eventDate"] as? String { return String(d.prefix(10)) }
        }
        return nil
    }
    func entityName(_ role: String) -> String? {
        for e in (o["entities"] as? [[String: Any]]) ?? [] {
            guard let roles = e["roles"] as? [String], roles.contains(role),
                  let vc = e["vcardArray"] as? [Any], vc.count > 1, let items = vc[1] as? [[Any]] else { continue }
            for it in items where it.count >= 4 {
                if (it[0] as? String) == "fn", let v = it[3] as? String { return v }
            }
        }
        return nil
    }
    var cards = [QXCard]()
    if isIP {
        add("Ağ adı", o["name"] as? String)
        if let s = o["startAddress"] as? String, let e = o["endAddress"] as? String { add("Aralık", "\(s) - \(e)") }
        add("Ülke", o["country"] as? String)
        add("Tür", o["type"] as? String)
        add("Handle", o["handle"] as? String)
        add("Kayıt tarihi", ev(["registration"]))
        add("Son güncelleme", ev(["last changed"]))
    } else {
        add("Alan adı", (o["ldhName"] as? String)?.lowercased())
        add("Durum", (o["status"] as? [String])?.joined(separator: ", "))
        add("Kayıt tarihi", ev(["registration"]))
        add("Son güncelleme", ev(["last changed"]))
        add("Bitiş tarihi", ev(["expiration"]))
        add("Registrar", entityName("registrar"))
        if let ns = (o["nameservers"] as? [[String: Any]])?.compactMap({ ($0["ldhName"] as? String)?.lowercased() }), !ns.isEmpty {
            cards.append(QXCard(title: "Name server (\(ns.count))", rows: ns.map { QXRow(key: "", value: $0) }))
        }
    }
    if !rows.isEmpty { cards.insert(QXCard(title: isIP ? "IP kaydı (RDAP)" : "Alan adı kaydı (RDAP)", rows: rows), at: 0) }
    if cards.isEmpty { throw QXError(text: "Kayıt bulunamadı.") }
    return cards
}

// MARK: - HTTP başlıkları
func qxHTTP(_ target: String) async throws -> [QXCard] {
    let candidates = ["https://" + target, "http://" + target]
    var lastErr: Error = QXError(text: "Bağlantı kurulamadı.")
    for c in candidates {
        guard let url = URL(string: c) else { continue }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("DarkTools/1.0", forHTTPHeaderField: "User-Agent")
        let t0 = Date()
        do {
            let (_, resp) = try await URLSession.shared.bytes(for: req)
            guard let h = resp as? HTTPURLResponse else { continue }
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            var hd = [String: String]()
            for (k, v) in h.allHeaderFields { hd["\(k)".lowercased()] = "\(v)" }
            var summary = [QXRow]()
            summary.append(QXRow(key: "Bağlanılan adres", value: c))
            if let f = h.url?.absoluteString, f != c { summary.append(QXRow(key: "Yönlendirildi", value: f)) }
            summary.append(QXRow(key: "Durum", value: "\(h.statusCode) \(HTTPURLResponse.localizedString(forStatusCode: h.statusCode))"))
            summary.append(QXRow(key: "Süre", value: "\(ms) ms"))
            if let v = hd["server"] { summary.append(QXRow(key: "Sunucu", value: v)) }
            if let v = hd["content-type"] { summary.append(QXRow(key: "İçerik türü", value: v)) }
            if let v = hd["x-powered-by"] { summary.append(QXRow(key: "X-Powered-By", value: v)) }
            var secNames = ["Content-Security-Policy", "X-Frame-Options", "X-Content-Type-Options", "Referrer-Policy", "Permissions-Policy"]
            if c.hasPrefix("https") { secNames.insert("Strict-Transport-Security", at: 0) }
            let sec = secNames.map { n -> QXRow in
                if let v = hd[n.lowercased()] { return QXRow(key: n, value: "✓ " + String(v.prefix(80))) }
                return QXRow(key: n, value: "✗ Yok")
            }
            let all = hd.keys.sorted().map { QXRow(key: $0, value: String((hd[$0] ?? "").prefix(200))) }
            return [QXCard(title: "Özet", rows: summary),
                    QXCard(title: "Güvenlik başlıkları", rows: sec),
                    QXCard(title: "Tüm başlıklar (\(all.count))", rows: all)]
        } catch {
            lastErr = error
            if Task.isCancelled { throw error }
        }
    }
    throw lastErr
}

// MARK: - Görünüm modeli
@MainActor
final class QXModel: ObservableObject {
    @Published var cards = [QXCard]()
    @Published var busy = false
    @Published var error: String?
    @Published var elapsed: Double?
    private var task: Task<Void, Never>?

    var report: String {
        cards.map { c in "== \(c.title) ==\n" + c.rows.map { ($0.key.isEmpty ? "" : $0.key + ": ") + $0.value }.joined(separator: "\n") }
            .joined(separator: "\n\n")
    }
    func run(_ kind: QXKind, _ raw: String) {
        let host = qxHost(raw)
        guard !host.isEmpty else { error = "Hedef girilmedi."; Haptics.error(); return }
        task?.cancel()
        busy = true; error = nil; cards = []; elapsed = nil
        ScanHistory.shared.add(tool: kind.historyName, target: host)
        let t0 = Date()
        task = Task {
            do {
                let result: [QXCard]
                switch kind {
                case .dns: result = try await qxDNS(qxStripPort(host))
                case .rdap: result = try await qxRDAP(host)
                case .http: result = try await qxHTTP(host)
                }
                if Task.isCancelled { return }
                withAnimation(Theme.spring) { self.cards = result }
                self.elapsed = Date().timeIntervalSince(t0)
                Haptics.success()
            } catch {
                if Task.isCancelled { return }
                self.error = (error as? QXError)?.text ?? error.localizedDescription
                Haptics.error()
            }
            self.busy = false
        }
    }
    func cancel() { task?.cancel(); busy = false }
}

// MARK: - Arayüz
struct QXQueryView: View {
    @StateObject private var m = QXModel()
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @ObservedObject private var hist = ScanHistory.shared
    @State private var kind = QXKind.dns
    @State private var target = ""
    @FocusState private var focused: Bool

    private var recents: [String] {
        let names: Set<String> = ["DNS", "Whois/RDAP", "HTTP Başlık"]
        var seen = Set<String>(); var out = [String]()
        for h in hist.items where names.contains(h.tool) {
            if seen.insert(h.target).inserted { out.append(h.target) }
            if out.count >= 8 { break }
        }
        return out
    }
    private func go() { focused = false; Haptics.light(); m.run(kind, target) }

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 10) {
            Text("Sorgu Araçları").font(.headline).foregroundColor(accent)
            Picker("", selection: $kind) {
                ForEach(QXKind.allCases) { k in Text(k.title).tag(k) }
            }.pickerStyle(.segmented)
            HStack(spacing: 8) {
                TextField(kind.placeholder, text: $target)
                    .textInputAutocapitalization(.never).disableAutocorrection(true)
                    .keyboardType(.URL).submitLabel(.search).focused($focused)
                    .onSubmit { go() }
                    .padding(10).background(Color.gray.opacity(0.18)).cornerRadius(10)
                if !target.isEmpty {
                    Button { target = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.gray) }
                }
                Button { if let s = UIPasteboard.general.string { target = s; Haptics.light() } } label: { Image(systemName: "doc.on.clipboard") }
            }
            if !recents.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(recents, id: \.self) { r in
                            Button { target = r; Haptics.light() } label: {
                                Text(r).font(.caption).padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(accent.opacity(0.18)).cornerRadius(14)
                            }
                        }
                    }
                }
            }
            HStack {
                Button(m.busy ? "İptal" : "Sorgula") {
                    if m.busy { m.cancel() } else { go() }
                }.buttonStyle(.borderedProminent).tint(m.busy ? .red : accent)
                if !m.cards.isEmpty {
                    ShareButton(item: m.report) { Label("Paylaş", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered)
                }
            }
            if m.busy { ProgressView() }
            if let e = m.error { Text(e).font(.footnote).foregroundColor(.red).multilineTextAlignment(.center) }
            if let t = m.elapsed { Text(String(format: "Tamamlandı: %.2f sn", t)).font(.caption2).foregroundColor(.gray) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(m.cards) { card in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(card.title).font(.subheadline.bold()).foregroundColor(accent)
                            ForEach(card.rows) { r in
                                VStack(alignment: .leading, spacing: 1) {
                                    if !r.key.isEmpty { Text(r.key).font(.caption2).foregroundColor(.gray) }
                                    Text(r.value).font(.system(.footnote, design: .monospaced)).fixedSize(horizontal: false, vertical: true)
                                }
                                .contextMenu {
                                    Button { UIPasteboard.general.string = r.value; Haptics.light() } label: { Label("Kopyala", systemImage: "doc.on.doc") }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12).background(Color.gray.opacity(0.15)).cornerRadius(12)
                        .modifier(RowFade())
                    }
                    if m.cards.isEmpty && !m.busy && m.error == nil {
                        Text("Bir hedef yaz ve Sorgula'ya bas. Satıra uzun basarak kopyalayabilirsin.\n\nDNS ve Whois sorguları dns.google ve rdap.org üzerinden yapılır, yazdığın hedef bu servislere gönderilir.")
                            .font(.caption).foregroundColor(.gray).padding(.top, 20)
                    }
                }
            }
        }.padding(10)
    }
}
