// Sources/YopmailChecker.swift
import SwiftUI
import Foundation

// MARK: - Modeller

struct YopMailOzeti: Identifiable {
    let id = UUID()
    let sira: Int
    let gonderen: String
    let konu: String
    let icerik: String
    let markaVar: Bool
}

enum YopDurum: Equatable {
    case yesil
    case kirmizi
    case notr
    case hata
}

struct YopSonuc: Identifiable {
    let id = UUID()
    let adres: String
    let mailSayisi: Int
    let ozetler: [YopMailOzeti]
    let durum: YopDurum
    let hata: String?
    let engellendi: Bool
}

// MARK: - Servis

actor YopmailService {
    private let session: URLSession
    private var homeDone = false
    private let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    init() {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 90
        self.session = URLSession(configuration: config)
    }

    private func request(_ url: URL, method: String = "GET", form: [String: String]? = nil) async throws -> (String, Int) {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("https://yopmail.com/", forHTTPHeaderField: "Referer")
        req.setValue("tr-TR,tr;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        if let form = form {
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            let body = form.map { k, v in
                let e = v.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? v
                return "\(k)=\(e)"
            }.joined(separator: "&")
            req.httpBody = body.data(using: .utf8)
        }
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        return (String(data: data, encoding: .utf8) ?? "", status)
    }

    private func ensureHome() async {
        if homeDone { return }
        if let url = URL(string: "https://yopmail.com/en/") {
            _ = try? await request(url)
            homeDone = true
        }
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
        t = t.replacingOccurrences(of: "</(p|div|tr|li|h[1-6])>", with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "&nbsp;", with: " ")
        t = t.replacingOccurrences(of: "&amp;", with: "&")
        t = t.replacingOccurrences(of: "&lt;", with: "<")
        t = t.replacingOccurrences(of: "&gt;", with: ">")
        t = t.replacingOccurrences(of: "&quot;", with: "\"")
        t = t.replacingOccurrences(of: "&#39;", with: "'")
        t = t.replacingOccurrences(of: "&apos;", with: "'")
        t = t.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func hasMarka(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("tiktok") || lower.contains("instagram")
    }

    private func extractCount(_ html: String) -> Int {
        let pats = [
            #"id="nbmail"[^>]*>\s*\(?\s*(\d+)"#,
            #"nbmail[^>]*>\((\d+)"#,
            #"class="nbmail"[^>]*>\((\d+)"#
        ]
        for p in pats {
            if let m = regexGroups(html, pattern: p).first, m.count > 1, let n = Int(m[1]) {
                return n
            }
        }
        return 0
    }

    private func extractIDs(_ html: String) -> [String] {
        let pat = #"id="(m\d+)""#
        var seen = Set<String>()
        var out: [String] = []
        for m in regexGroups(html, pattern: pat) {
            if m.count > 1, !seen.contains(m[1]) {
                seen.insert(m[1])
                out.append(m[1])
            }
        }
        return out
    }

    private func extractSender(_ html: String) -> String? {
        let pats = [
            #"class="lm"[^>]*>([^<]+)<"#,
            #"class="lms"[^>]*>([^<]+)<"#,
            #"class="from"[^>]*>([^<]+)<"#,
            #"class="sender"[^>]*>([^<]+)<"#
        ]
        for p in pats {
            if let m = regexGroups(html, pattern: p).first, m.count > 1 {
                let s = m[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { return s }
            }
        }
        return nil
    }

    private func extractSubject(_ html: String) -> String? {
        let pats = [
            #"class="lmf"[^>]*>([^<]+)<"#,
            #"class="subject"[^>]*>([^<]+)<"#,
            #"<title>([^<]+)</title>"#
        ]
        for p in pats {
            if let m = regexGroups(html, pattern: p).first, m.count > 1 {
                let s = m[1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty && s.lowercased() != "yopmail" { return s }
            }
        }
        return nil
    }

    func check(adres: String) async -> YopSonuc {
        let trimmed = adres.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return YopSonuc(adres: adres, mailSayisi: 0, ozetler: [], durum: .notr, hata: "boş", engellendi: false)
        }
        let user = (trimmed.split(separator: "@").first.map(String.init) ?? trimmed).lowercased()

        await ensureHome()
        try? await Task.sleep(nanoseconds: 250_000_000)

        guard let inboxURL = URL(string: "https://yopmail.com/en/inbox?login=\(user)") else {
            return YopSonuc(adres: trimmed, mailSayisi: 0, ozetler: [], durum: .hata, hata: "url", engellendi: false)
        }

        do {
            let (inboxHTML, status) = try await request(inboxURL)
            let lowered = inboxHTML.lowercased()
            if lowered.contains("captcha") || status == 429 || status == 503 {
                return YopSonuc(adres: trimmed, mailSayisi: 0, ozetler: [], durum: .hata, hata: "captcha/limit", engellendi: true)
            }

            let count = extractCount(inboxHTML)
            let extracted = extractIDs(inboxHTML)

            if count == 0 && extracted.isEmpty {
                return YopSonuc(adres: trimmed, mailSayisi: 0, ozetler: [], durum: .notr, hata: nil, engellendi: false)
            }

            let ids: [String]
            if extracted.isEmpty {
                let n = max(min(count, 10), 1)
                ids = (1...n).map { "m\($0)" }
            } else {
                ids = Array(extracted.prefix(10))
            }

            var ozetler: [YopMailOzeti] = []
            for (i, mid) in ids.enumerated() {
                if i > 0 {
                    try? await Task.sleep(nanoseconds: 800_000_000)
                }
                guard let mailURL = URL(string: "https://yopmail.com/en/mail?b=\(user)&id=\(mid)") else { continue }
                guard let (mailHTML, _) = try? await request(mailURL) else { continue }

                let stripped = stripHTML(mailHTML)
                let gonderen = extractSender(mailHTML) ?? "?"
                let konu = extractSubject(mailHTML) ?? "(konu yok)"
                let marka = hasMarka(gonderen + " " + konu + " " + stripped)
                let icerik = stripped.count > 4000 ? String(stripped.prefix(4000)) + "…" : stripped

                ozetler.append(YopMailOzeti(sira: i + 1, gonderen: gonderen, konu: konu, icerik: icerik, markaVar: marka))
            }

            let durum: YopDurum
            if ozetler.isEmpty {
                durum = count > 0 ? .kirmizi : .notr
            } else {
                durum = ozetler.contains { $0.markaVar } ? .yesil : .kirmizi
            }

            return YopSonuc(adres: trimmed, mailSayisi: max(count, ozetler.count), ozetler: ozetler, durum: durum, hata: nil, engellendi: false)
        } catch {
            return YopSonuc(adres: trimmed, mailSayisi: 0, ozetler: [], durum: .hata, hata: error.localizedDescription, engellendi: false)
        }
    }
}

// MARK: - View

struct YopmailCheckerView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var wordlist = ""
    @State private var sonuclar: [YopSonuc] = []
    @State private var hataSayisi = 0
    @State private var bosSayisi = 0
    @State private var calisiyor = false
    @State private var ilerleme = 0
    @State private var toplam = 0
    @State private var secili: YopSonuc?

    private let servis = YopmailService()

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ATCard(title: "YOPMAIL CHECKER", accent: accent) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Wordlist (her satır bir adres)").font(.caption).foregroundColor(.gray)
                        TextEditor(text: $wordlist)
                            .font(.system(.footnote, design: .monospaced))
                            .frame(minHeight: 100, maxHeight: 160)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.08)))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.25), lineWidth: 1))
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)

                        HStack(spacing: 10) {
                            Button {
                                Task { await basla() }
                            } label: {
                                HStack(spacing: 6) {
                                    if calisiyor {
                                        ProgressView().scaleEffect(0.7).tint(.white)
                                    } else {
                                        Image(systemName: "play.fill")
                                    }
                                    Text(calisiyor ? "Taranıyor" : "Başlat")
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(accent.opacity(calisiyor ? 0.4 : 0.9)))
                                .foregroundColor(.white)
                            }
                            .disabled(calisiyor)

                            Button {
                                sonuclar = []
                                hataSayisi = 0
                                bosSayisi = 0
                                ilerleme = 0
                                toplam = 0
                                Haptics.light()
                            } label: {
                                Image(systemName: "trash")
                                    .padding(.vertical, 10).padding(.horizontal, 14)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.gray.opacity(0.15)))
                            }
                            .disabled(calisiyor)
                        }

                        if toplam > 0 {
                            ProgressView(value: Double(ilerleme), total: Double(toplam)).tint(accent)
                            HStack {
                                Text("\(ilerleme) / \(toplam)").font(.caption2).foregroundColor(.gray)
                                Spacer()
                                if hataSayisi > 0 { Text("hata: \(hataSayisi)").font(.caption2).foregroundColor(.orange) }
                                if bosSayisi > 0 { Text("boş: \(bosSayisi)").font(.caption2).foregroundColor(.gray) }
                            }
                        }
                    }
                }

                if !sonuclar.isEmpty {
                    ATCard(title: "SONUÇLAR (\(sonuclar.count))", accent: accent) {
                        VStack(spacing: 6) {
                            ForEach(sonuclar) { s in
                                sonucSatiri(s)
                            }
                        }
                    }
                }
            }
            .padding(10)
        }
        .sheet(item: $secili) { s in
            YopDetayView(sonuc: s, accent: accent)
        }
    }

    @ViewBuilder
    private func sonucSatiri(_ s: YopSonuc) -> some View {
        let renk: Color = s.durum == .yesil ? .green : .red
        Button {
            Haptics.light()
            secili = s
        } label: {
            HStack(spacing: 10) {
                Circle().fill(renk).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.adres).font(.system(.footnote, design: .monospaced)).foregroundColor(.primary)
                    Text("\(s.mailSayisi) mail").font(.caption2).foregroundColor(.gray)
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

    private func basla() async {
        let satirlar = wordlist.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var seen = Set<String>()
        let tekil = satirlar.filter { seen.insert($0.lowercased()).inserted }
        guard !tekil.isEmpty else { return }

        await MainActor.run {
            calisiyor = true
            toplam = tekil.count
            ilerleme = 0
            sonuclar = []
            hataSayisi = 0
            bosSayisi = 0
        }

        for (i, adres) in tekil.enumerated() {
            if i > 0 {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
            }
            let s = await servis.check(adres: adres)
            await MainActor.run {
                ilerleme = i + 1
                switch s.durum {
                case .yesil, .kirmizi:
                    sonuclar.append(s)
                case .hata:
                    hataSayisi += 1
                case .notr:
                    bosSayisi += 1
                }
            }
        }

        await MainActor.run { calisiyor = false }
    }
}

struct YopDetayView: View {
    let sonuc: YopSonuc
    let accent: Color
    @Environment(\.dismiss) private var dismiss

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
                            ATCard(title: "#\(ozet.sira) · \(ozet.gonderen)", accent: ozet.markaVar ? .green : accent) {
                                VStack(alignment: .leading, spacing: 6) {
                                    ATRow(key: "Konu", value: ozet.konu)
                                    Divider()
                                    Text(ozet.icerik.isEmpty ? "(içerik boş)" : ozet.icerik)
                                        .font(.system(.footnote, design: .monospaced))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if ozet.markaVar {
                                        HStack(spacing: 4) {
                                            Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                                            Text("TikTok/Instagram tespit edildi").font(.caption2).foregroundColor(.green)
                                        }
                                    }
                                }
                            }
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
            }
        }
    }
}
