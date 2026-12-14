// Sources/YopmailChecker.swift
import SwiftUI
import Foundation

// MARK: - Sabitler

private let yopUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
private let yopDelayMail: UInt64 = 800_000_000
private let yopMaxMail = 10

// MARK: - Modeller

struct YopMailOzeti: Identifiable, Codable, Hashable {
    let id: UUID
    let sira: Int
    let gonderenAd: String
    let gonderenEmail: String
    let konu: String
    let icerik: String
    let tarih: String
    let markaVar: Bool
    let eslesenMarkalar: [String]
    let kodlar: [String]
}

enum YopDurum: String, Codable {
    case yesil, kirmizi, notr, hata
}

struct YopSonuc: Identifiable, Codable {
    let id: UUID
    let adres: String
    let mailSayisi: Int
    let ozetler: [YopMailOzeti]
    let durum: YopDurum
    let hataTipi: String?
    let hataMesaji: String?
}

// MARK: - Servis

actor YopmailService {
    private let session: URLSession
    private var homeDone = false
    private var ypToken: String?

    init() {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 90
        self.session = URLSession(configuration: config)
    }

    private func request(_ url: URL) async throws -> (String, Int) {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(yopUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("https://yopmail.com/", forHTTPHeaderField: "Referer")
        req.setValue("tr-TR,tr;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        return (String(data: data, encoding: .utf8) ?? "", status)
    }

    private func fetchWithRetry(_ url: URL, attempts: Int = 3) async throws -> (String, Int) {
        var sonHata: Error?
        for i in 1...attempts {
            if Task.isCancelled { throw CancellationError() }
            do {
                return try await request(url)
            } catch {
                sonHata = error
                if i < attempts {
                    try? await Task.sleep(nanoseconds: UInt64(i) * 1_000_000_000)
                }
            }
        }
        throw sonHata ?? NSError(domain: "yop", code: -1)
    }

    private func ensureHome() async {
        if homeDone { return }
        if let url = URL(string: "https://yopmail.com/en/") {
            if let (html, _) = try? await fetchWithRetry(url, attempts: 2) {
                if let m = regexGroups(html, pattern: #"name="yp"\s+value="([^"]+)""#).first, m.count > 1 {
                    ypToken = m[1]
                } else if let m = regexGroups(html, pattern: #"var\s+yp\s*=\s*['"]([^'"]+)['"]"#).first, m.count > 1 {
                    ypToken = m[1]
                }
                homeDone = true
            }
        }
    }

    private func forceRefreshHome() async {
        homeDone = false
        ypToken = nil
        await ensureHome()
    }

    private func regexGroups(_ text: String, pattern: String) -> [[String]] {
        guard let rx = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [] }
        let ns = text as NSString
        let matches = rx.matches(in: text, range: NSRange(location: 0, length: ns.length))
        return matches.map { m in
            (0..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                if r.location == NSNotFound { return "" }
                return ns.substring(with: r)
            }
        }
    }

    private func stripHTML(_ html: String) -> String {
        var t = html
        t = t.replacingOccurrences(of: "<script[\\s\\S]*?</script>", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "<style[\\s\\S]*?</style>", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "<br[^>]*>", with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "</(p|div|tr|li|h[1-6]|section|article)>", with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let entities: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
            ("&#x27;", "'"), ("&#x2F;", "/"), ("&#47;", "/")
        ]
        for (k, v) in entities {
            t = t.replacingOccurrences(of: k, with: v)
        }
        t = t.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "\n[ \\t]+", with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func eslesenMarkalar(_ text: String) -> [String] {
        let lower = text.lowercased()
        var found: [String] = []
        if lower.contains("tiktok") { found.append("TikTok") }
        if lower.contains("instagram") { found.append("Instagram") }
        return found
    }

    private func kodCikar(_ text: String) -> [String] {
        guard let rx = try? NSRegularExpression(pattern: #"\b\d{4,8}\b"#) else { return [] }
        let ns = text as NSString
        let matches = rx.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var near: [String] = []
        var far: [String] = []
        var seen = Set<String>()
        let anahtar = ["kod", "code", "verification", "doğrulama", "confirm", "onay", "pin", "otp", "giriş"]
        for m in matches {
            let s = ns.substring(with: m.range)
            if !seen.insert(s).inserted { continue }
            let start = max(0, m.range.location - 80)
            let end = min(ns.length, m.range.location + m.range.length + 80)
            let ctx = ns.substring(with: NSRange(location: start, length: end - start)).lowercased()
            if anahtar.contains(where: { ctx.contains($0) }) {
                near.append(s)
            } else {
                far.append(s)
            }
        }
        return near + far
    }

    private func extractCount(_ html: String) -> Int {
        let pats = [
            #"id="nbmail"[^>]*>\(?(\d+)\)?"#,
            #"class="nbmail"[^>]*>\(?(\d+)\)?"#,
            #"nbmail[^>]*>\s*\((\d+)"#
        ]
        for p in pats {
            if let m = regexGroups(html, pattern: p).first, m.count > 1, let n = Int(m[1]) {
                return n
            }
        }
        return 0
    }

    private func extractIDs(_ html: String) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        let pats = [
            #"id="(m\d+)""#,
            #"data-id="(m\d+)""#,
            #"onclick="[^"]*id=(m\d+)"#
        ]
        for p in pats {
            for m in regexGroups(html, pattern: p) {
                if m.count > 1, !seen.contains(m[1]) {
                    seen.insert(m[1])
                    out.append(m[1])
                }
            }
        }
        return out.sorted { a, b in
            (Int(a.dropFirst()) ?? 0) < (Int(b.dropFirst()) ?? 0)
        }
    }

    private func extractBody(_ html: String) -> String {
        var candidate = html
        let anchors = [
            #"id="mailmillieu""#,
            #"class="emailbody""#,
            #"class="mailview""#,
            #"id="mailcontent""#
        ]
        for a in anchors {
            if let range = html.range(of: a, options: .regularExpression) {
                let rest = String(html[range.lowerBound...])
                if let start = rest.firstIndex(of: ">") {
                    candidate = String(rest[rest.index(after: start)...])
                    break
                }
            }
        }
        return stripHTML(candidate)
    }

    private func extractSender(_ html: String) -> (name: String, email: String) {
        let pats = [
            #"class="lm[^"]*"[^>]*title="([^"]+)""#,
            #"class="lms[^"]*"[^>]*title="([^"]+)""#
        ]
        for p in pats {
            if let m = regexGroups(html, pattern: p).first, m.count > 1 {
                let raw = m[1]
                if let emailRange = raw.range(of: #"<([^>]+)>"#, options: .regularExpression) {
                    let email = String(raw[emailRange]).trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
                    let name = String(raw[..<emailRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                    return (name.isEmpty ? email : name, email)
                }
                return (raw, raw)
            }
        }
        for p in [#"class="lm[^"]*"[^>]*>([^<]+)<"#, #"class="lms[^"]*"[^>]*>([^<]+)<"#] {
            if let m = regexGroups(html, pattern: p).first, m.count > 1 {
                let s = m[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { return (s, "") }
            }
        }
        return ("?", "")
    }

    private func extractSubject(_ html: String) -> String {
        let pats = [
            #"class="lmf[^"]*"[^>]*>([^<]+)<"#,
            #"class="subject"[^>]*>([^<]+)<"#,
            #"<title>([^<]+)</title>"#
        ]
        for p in pats {
            if let m = regexGroups(html, pattern: p).first, m.count > 1 {
                let s = m[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty && !s.lowercased().hasPrefix("yopmail") {
                    return s
                }
            }
        }
        return "(konu yok)"
    }

    private func extractDate(_ html: String) -> String {
        let pats = [
            #"class="ld"[^>]*>([^<]+)<"#,
            #"class="date"[^>]*>([^<]+)<"#,
            #"class="dt"[^>]*>([^<]+)<"#
        ]
        for p in pats {
            if let m = regexGroups(html, pattern: p).first, m.count > 1 {
                let s = m[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { return s }
            }
        }
        return "-"
    }

    func check(adres: String) async -> YopSonuc {
        let trimmed = adres.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return YopSonuc(id: UUID(), adres: adres, mailSayisi: 0, ozetler: [], durum: .notr, hataTipi: "bos", hataMesaji: nil)
        }
        let user = (trimmed.split(separator: "@").first.map(String.init) ?? trimmed).lowercased()
        let gecerli = user.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-" }
        if !gecerli || user.isEmpty {
            return YopSonuc(id: UUID(), adres: trimmed, mailSayisi: 0, ozetler: [], durum: .hata, hataTipi: "gecersiz", hataMesaji: "Geçersiz kullanıcı adı")
        }

        await ensureHome()
        try? await Task.sleep(nanoseconds: 250_000_000)

        let inboxURLs = [
            "https://yopmail.com/en/inbox?login=\(user)",
            "https://yopmail.com/en/?login=\(user)"
        ]
        var inboxHTML: String?
        var lastStatus = 0
        for urlStr in inboxURLs {
            if Task.isCancelled {
                return YopSonuc(id: UUID(), adres: trimmed, mailSayisi: 0, ozetler: [], durum: .hata, hataTipi: "iptal", hataMesaji: nil)
            }
            guard let url = URL(string: urlStr) else { continue }
            do {
                let (html, status) = try await fetchWithRetry(url)
                lastStatus = status
                let lower = html.lowercased()
                if lower.contains("captcha") || status == 429 || status == 503 {
                    await forceRefreshHome()
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    continue
                }
                inboxHTML = html
                break
            } catch {
                continue
            }
        }

        guard let html = inboxHTML else {
            let tip = lastStatus == 429 ? "limit" : (lastStatus == 503 ? "servis" : "ag")
            return YopSonuc(id: UUID(), adres: trimmed, mailSayisi: 0, ozetler: [], durum: .hata, hataTipi: tip, hataMesaji: "Inbox alınamadı (HTTP \(lastStatus))")
        }

        let count = extractCount(html)
        let extracted = extractIDs(html)
        let domCount = html.components(separatedBy: "class=\"m\"").count - 1
        let gercekSayi = max(count, extracted.count, domCount)

        if gercekSayi == 0 {
            return YopSonuc(id: UUID(), adres: trimmed, mailSayisi: 0, ozetler: [], durum: .notr, hataTipi: nil, hataMesaji: nil)
        }

        let ids: [String]
        if extracted.isEmpty {
            let n = min(gercekSayi, yopMaxMail)
            ids = (1...n).map { "m\($0)" }
        } else {
            ids = Array(extracted.prefix(yopMaxMail))
        }

        var ozetler: [YopMailOzeti] = []
        for (i, mid) in ids.enumerated() {
            if Task.isCancelled { break }
            if i > 0 {
                try? await Task.sleep(nanoseconds: yopDelayMail)
            }
            guard let mailURL = URL(string: "https://yopmail.com/en/mail?b=\(user)&id=\(mid)") else { continue }
            guard let (mailHTML, _) = try? await fetchWithRetry(mailURL, attempts: 2) else { continue }

            let (gAd, gEmail) = extractSender(mailHTML)
            let konu = extractSubject(mailHTML)
            let tarih = extractDate(mailHTML)
            let body = extractBody(mailHTML)
            let birlesik = gAd + " " + gEmail + " " + konu + " " + body
            let markalar = eslesenMarkalar(birlesik)
            let kodlar = kodCikar(birlesik)
            let markaVar = !markalar.isEmpty

            ozetler.append(YopMailOzeti(
                id: UUID(), sira: i + 1,
                gonderenAd: gAd, gonderenEmail: gEmail,
                konu: konu, icerik: body, tarih: tarih,
                markaVar: markaVar, eslesenMarkalar: markalar, kodlar: kodlar
            ))
        }

        let durum: YopDurum
        if ozetler.isEmpty {
            durum = gercekSayi > 0 ? .kirmizi : .notr
        } else {
            durum = ozetler.contains { $0.markaVar } ? .yesil : .kirmizi
        }

        return YopSonuc(id: UUID(), adres: trimmed, mailSayisi: gercekSayi, ozetler: ozetler, durum: durum, hataTipi: nil, hataMesaji: nil)
    }
}

// MARK: - ViewModel

final class YopViewModel: ObservableObject {
    static let shared = YopViewModel()

    @Published var wordlist = ""
    @Published var sonuclar: [YopSonuc] = []
    @Published var calisiyor = false
    @Published var duraklatildi = false
    @Published var ilerleme = 0
    @Published var toplam = 0
    @Published var hataSayisi = 0
    @Published var bosSayisi = 0
    @Published var aktifAdres = ""

    private var scanTask: Task<Void, Never>?
    private var servis = YopmailService()

    func basla(delayMs: Double) {
        guard !calisiyor else { return }
        let satirlar = wordlist.split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var seen = Set<String>()
        let tekil = satirlar.filter { seen.insert($0.lowercased()).inserted }
        guard !tekil.isEmpty else { return }

        calisiyor = true
        duraklatildi = false
        toplam = tekil.count
        ilerleme = 0
        sonuclar = []
        hataSayisi = 0
        bosSayisi = 0
        aktifAdres = ""

        servis = YopmailService()
        let serv = servis

        scanTask = Task { [weak self] in
            for (i, adres) in tekil.enumerated() {
                if Task.isCancelled { break }

                while await MainActor.run(body: { self?.duraklatildi ?? false }) {
                    if Task.isCancelled { break }
                    try? await Task.sleep(nanoseconds: 200_000_000)
                }
                if Task.isCancelled { break }

                if i > 0 {
                    let ns = UInt64(delayMs * 1_000_000)
                    try? await Task.sleep(nanoseconds: ns)
                }

                await MainActor.run { self?.aktifAdres = adres }
                let s = await serv.check(adres: adres)
                await MainActor.run {
                    guard let self = self else { return }
                    self.ilerleme = i + 1
                    switch s.durum {
                    case .yesil, .kirmizi: self.sonuclar.append(s)
                    case .hata: self.hataSayisi += 1
                    case .notr: self.bosSayisi += 1
                    }
                }
            }
            await MainActor.run {
                self?.calisiyor = false
                self?.aktifAdres = ""
                self?.scanTask = nil
            }
        }
    }

    func iptal() {
        scanTask?.cancel()
        scanTask = nil
        calisiyor = false
        duraklatildi = false
        aktifAdres = ""
    }

    func duraklatToggle() {
        duraklatildi.toggle()
    }

    func temizle() {
        sonuclar = []
        hataSayisi = 0
        bosSayisi = 0
        ilerleme = 0
        toplam = 0
    }
}

// MARK: - Ana View

struct YopmailCheckerView: View {
    @ObservedObject private var vm = YopViewModel.shared
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("yopDelayMs") private var delayMs: Double = 1200
    @State private var secili: YopSonuc?
    @State private var filtre = 0
    @State private var arama = ""

    private var yesilSayisi: Int { vm.sonuclar.filter { $0.durum == .yesil }.count }
    private var kirmiziSayisi: Int { vm.sonuclar.filter { $0.durum == .kirmizi }.count }

    private var filtrelenmis: [YopSonuc] {
        var r = vm.sonuclar
        if filtre == 1 { r = r.filter { $0.durum == .yesil } }
        if filtre == 2 { r = r.filter { $0.durum == .kirmizi } }
        if !arama.isEmpty {
            let q = arama.lowercased()
            r = r.filter { s in
                s.adres.lowercased().contains(q) ||
                s.ozetler.contains { o in
                    o.gonderenAd.lowercased().contains(q) ||
                    o.gonderenEmail.lowercased().contains(q) ||
                    o.konu.lowercased().contains(q) ||
                    o.icerik.lowercased().contains(q)
                }
            }
        }
        return r
    }

    private var jsonExport: String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let d = try? enc.encode(vm.sonuclar), let s = String(data: d, encoding: .utf8) {
            return s
        }
        return "[]"
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                inputCard(accent)
                if vm.toplam > 0 {
                    progressCard(accent)
                }
                if !vm.sonuclar.isEmpty {
                    resultsCard(accent)
                }
            }
            .padding(10)
        }
        .sheet(item: $secili) { s in
            YopDetayView(sonuc: s, accent: accent)
        }
    }

    @ViewBuilder
    private func inputCard(_ accent: Color) -> some View {
        ATCard(title: "YOPMAIL CHECKER", accent: accent) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Wordlist").font(.caption).foregroundColor(.gray)
                    Spacer()
                    let satir = vm.wordlist.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
                    Text("\(satir) satır").font(.caption2).foregroundColor(.gray)
                }
                TextEditor(text: $vm.wordlist)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(minHeight: 100, maxHeight: 160)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.25), lineWidth: 1))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .disabled(vm.calisiyor)

                if vm.calisiyor {
                    HStack(spacing: 8) {
                        Button {
                            Haptics.light()
                            vm.duraklatToggle()
                        } label: {
                            Label(vm.duraklatildi ? "Devam Et" : "Duraklat",
                                  systemImage: vm.duraklatildi ? "play.fill" : "pause.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.85)))
                                .foregroundColor(.white)
                        }
                        Button {
                            Haptics.light()
                            vm.iptal()
                        } label: {
                            Label("İptal", systemImage: "stop.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.85)))
                                .foregroundColor(.white)
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        Button {
                            Haptics.light()
                            vm.basla(delayMs: delayMs)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.fill")
                                Text("Başlat")
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(accent.opacity(0.9)))
                            .foregroundColor(.white)
                        }
                        .disabled(vm.wordlist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button {
                            Haptics.light()
                            vm.temizle()
                        } label: {
                            Image(systemName: "trash")
                                .padding(.vertical, 10).padding(.horizontal, 14)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.15)))
                        }
                        .disabled(vm.sonuclar.isEmpty && vm.toplam == 0)
                    }
                }

                HStack(spacing: 6) {
                    Text("Adres arası bekleme").font(.caption2).foregroundColor(.gray)
                    Spacer()
                    ForEach([500.0, 800.0, 1200.0, 2000.0], id: \.self) { v in
                        Button {
                            delayMs = v
                            Haptics.light()
                        } label: {
                            Text("\(Int(v))ms")
                                .font(.caption2.bold())
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(delayMs == v ? accent.opacity(0.85) : Color.gray.opacity(0.15)))
                                .foregroundColor(delayMs == v ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                        .disabled(vm.calisiyor)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func progressCard(_ accent: Color) -> some View {
        ATCard(title: "İLERLEME", accent: accent) {
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: Double(vm.ilerleme), total: Double(max(vm.toplam, 1)))
                    .tint(accent)
                HStack {
                    Text("\(vm.ilerleme) / \(vm.toplam)").font(.caption2).foregroundColor(.gray)
                    Spacer()
                    if vm.hataSayisi > 0 {
                        Text("hata: \(vm.hataSayisi)").font(.caption2).foregroundColor(.orange)
                    }
                    if vm.bosSayisi > 0 {
                        Text("boş: \(vm.bosSayisi)").font(.caption2).foregroundColor(.gray)
                    }
                    if yesilSayisi > 0 {
                        Text("✓ \(yesilSayisi)").font(.caption2).foregroundColor(.green)
                    }
                    if kirmiziSayisi > 0 {
                        Text("✗ \(kirmiziSayisi)").font(.caption2).foregroundColor(.red)
                    }
                }
                if vm.calisiyor && !vm.aktifAdres.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.6)
                        Text(vm.aktifAdres).font(.caption2).foregroundColor(.gray).lineLimit(1)
                        if vm.duraklatildi {
                            Text("· duraklatıldı").font(.caption2).foregroundColor(.orange)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func resultsCard(_ accent: Color) -> some View {
        ATCard(title: "SONUÇLAR (\(filtrelenmis.count))", accent: accent) {
            VStack(alignment: .leading, spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filtreChip("Tümü", sayi: vm.sonuclar.count, idx: 0, renk: accent)
                        filtreChip("Yeşil", sayi: yesilSayisi, idx: 1, renk: .green)
                        filtreChip("Kırmızı", sayi: kirmiziSayisi, idx: 2, renk: .red)
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundColor(.gray).font(.caption)
                    TextField("Ara (adres, gönderen, konu, içerik)", text: $arama)
                        .font(.footnote)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    if !arama.isEmpty {
                        Button {
                            arama = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.gray).font(.caption)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.08)))

                ShareLink(item: jsonExport) {
                    Label("JSON Dışa Aktar", systemImage: "square.and.arrow.up")
                        .font(.caption)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(accent.opacity(0.15)))
                        .foregroundColor(accent)
                }

                if filtrelenmis.isEmpty {
                    Text("Filtreye uygun sonuç yok").font(.caption).foregroundColor(.gray)
                        .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 8)
                } else {
                    ForEach(filtrelenmis) { s in
                        sonucSatiri(s)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func filtreChip(_ ad: String, sayi: Int, idx: Int, renk: Color) -> some View {
        let sec = filtre == idx
        Button {
            filtre = idx
            Haptics.light()
        } label: {
            HStack(spacing: 4) {
                Text(ad).font(.caption.bold())
                Text("(\(sayi))").font(.caption2)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Capsule().fill(sec ? renk.opacity(0.85) : Color.gray.opacity(0.15)))
            .foregroundColor(sec ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func sonucSatiri(_ s: YopSonuc) -> some View {
        let renk: Color = s.durum == .yesil ? .green : .red
        let eslesme = s.ozetler.filter { $0.markaVar }.count
        Button {
            Haptics.light()
            secili = s
        } label: {
            HStack(spacing: 10) {
                Circle().fill(renk).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.adres).font(.system(.footnote, design: .monospaced)).foregroundColor(.primary)
                    HStack(spacing: 6) {
                        Text("\(s.mailSayisi) mail").font(.caption2).foregroundColor(.gray)
                        if eslesme > 0 {
                            Text("· \(eslesme) eşleşme").font(.caption2).foregroundColor(.green)
                        }
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundColor(.gray)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(renk.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(renk.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Detay View

struct YopDetayView: View {
    let sonuc: YopSonuc
    let accent: Color
    @Environment(\.dismiss) private var dismiss

    private var tumIcerik: String {
        sonuc.ozetler.map { o in
            "#\(o.sira) \(o.gonderenAd) <\(o.gonderenEmail)>\n\(o.tarih)\n\(o.konu)\n\(o.icerik)"
        }.joined(separator: "\n\n---\n\n")
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 12) {
                    if sonuc.ozetler.isEmpty {
                        ATCard(title: "İÇERİK", accent: accent) {
                            Text("Mesaj içeriği alınamadı").font(.footnote).foregroundColor(.gray)
                        }
                    } else {
                        ForEach(sonuc.ozetler) { ozet in
                            mailKarti(ozet)
                        }
                    }
                }
                .padding(10)
            }
            .navigationTitle(sonuc.adres)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kapat") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    if !sonuc.ozetler.isEmpty {
                        ShareLink(item: tumIcerik) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func mailKarti(_ ozet: YopMailOzeti) -> some View {
        let renk: Color = ozet.markaVar ? .green : accent
        ATCard(title: "#\(ozet.sira) · \(ozet.gonderenAd.isEmpty ? "?" : ozet.gonderenAd)", accent: renk) {
            VStack(alignment: .leading, spacing: 8) {
                if !ozet.gonderenEmail.isEmpty && ozet.gonderenEmail != ozet.gonderenAd {
                    ATRow(key: "Gönderen", value: ozet.gonderenEmail)
                }
                ATRow(key: "Konu", value: ozet.konu)
                ATRow(key: "Tarih", value: ozet.tarih)

                if !ozet.eslesenMarkalar.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(ozet.eslesenMarkalar, id: \.self) { m in
                            Text(m)
                                .font(.caption2.bold())
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(Color.green.opacity(0.2)))
                                .foregroundColor(.green)
                        }
                    }
                }

                if !ozet.kodlar.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Kodlar (kopyalamak için tıkla)").font(.caption2).foregroundColor(.gray)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(ozet.kodlar, id: \.self) { k in
                                    Button {
                                        UIPasteboard.general.string = k
                                        Haptics.light()
                                    } label: {
                                        Text(k)
                                            .font(.system(.footnote, design: .monospaced).bold())
                                            .padding(.horizontal, 10).padding(.vertical, 5)
                                            .background(Capsule().fill(Color.green.opacity(0.25)))
                                            .foregroundColor(.green)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                Divider()

                Text(ozet.icerik.isEmpty ? "(içerik boş)" : ozet.icerik)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    UIPasteboard.general.string = ozet.icerik
                    Haptics.light()
                } label: {
                    Label("İçeriği Kopyala", systemImage: "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundColor(accent)
            }
        }
    }
}
