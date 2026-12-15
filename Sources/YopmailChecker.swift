// Sources/YopmailChecker.swift
import SwiftUI
import Foundation

private let yopUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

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

enum YopDurum: String, Codable { case yesil, kirmizi, notr, hata }

struct YopSonuc: Identifiable, Codable {
    let id: UUID
    let adres: String
    let mailSayisi: Int
    let ozetler: [YopMailOzeti]
    let durum: YopDurum
    let hataTipi: String?
    let hataMesaji: String?
}

// MARK: - Servis (API tabanlı)

actor YopmailService {
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.httpShouldSetCookies = true
        config.httpCookieAcceptPolicy = .always
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        self.session = URLSession(configuration: config)
    }

    // Her adres için yeni oturum kurar (cookie + yp token)
    private func openSession(for mailbox: String) async throws {
        // 1) Ana sayfayı ziyaret et (çerezler ve yp token için)
        let base = URL(string: "https://yopmail.com/en/")!
        var req = URLRequest(url: base)
        req.setValue(yopUserAgent, forHTTPHeaderField: "User-Agent")
        _ = try await session.data(for: req)

        // 2) Login formunu POST et
        let loginURL = URL(string: "https://yopmail.com/en/")!
        var form = URLRequest(url: loginURL)
        form.httpMethod = "POST"
        form.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        form.setValue(yopUserAgent, forHTTPHeaderField: "User-Agent")
        let body = "login=\(mailbox)&domain=yopmail.com"
        form.httpBody = body.data(using: .utf8)
        _ = try await session.data(for: form)

        try? await Task.sleep(nanoseconds: 300_000_000)
    }

    // API: inbox listesi (JSON)
    private func fetchInboxJSON(for mailbox: String) async throws -> [[String: Any]] {
        let url = URL(string: "https://yopmail.com/api/inbox.php?login=\(mailbox)&domain=yopmail.com")!
        var req = URLRequest(url: url)
        req.setValue(yopUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("https://yopmail.com/", forHTTPHeaderField: "Referer")
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "yop", code: (resp as? HTTPURLResponse)?.statusCode ?? -1)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return json
    }

    // API: mail içeriği (HTML)
    private func fetchMailHTML(mailbox: String, mailID: String) async throws -> String {
        let url = URL(string: "https://yopmail.com/en/mail?b=\(mailbox)&id=\(mailID)")!
        var req = URLRequest(url: url)
        req.setValue(yopUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("https://yopmail.com/", forHTTPHeaderField: "Referer")
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "yop", code: (resp as? HTTPURLResponse)?.statusCode ?? -1)
        }
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func stripHTML(_ html: String) -> String {
        var t = html
        t = t.replacingOccurrences(of: "<script[\\s\\S]*?</script>", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "<style[\\s\\S]*?</style>", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "<br[^>]*>", with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "&nbsp;", with: " ")
        t = t.replacingOccurrences(of: "&amp;", with: "&")
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func check(adres: String) async -> YopSonuc {
        let trimmed = adres.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return YopSonuc(id: UUID(), adres: adres, mailSayisi: 0, ozetler: [], durum: .notr, hataTipi: "bos", hataMesaji: nil)
        }
        let user = (trimmed.split(separator: "@").first.map(String.init) ?? trimmed).lowercased()

        do {
            try await openSession(for: user)
            let inbox = try await fetchInboxJSON(for: user)
            if inbox.isEmpty {
                return YopSonuc(id: UUID(), adres: trimmed, mailSayisi: 0, ozetler: [], durum: .notr, hataTipi: nil, hataMesaji: nil)
            }

            var ozetler: [YopMailOzeti] = []
            for (i, item) in inbox.prefix(10).enumerated() {
                guard let mailID = item["id"].map({ "\($0)" }) else { continue }
                if i > 0 { try? await Task.sleep(nanoseconds: 800_000_000) }

                let html = try await fetchMailHTML(mailbox: user, mailID: mailID)
                let body = stripHTML(html)
                let gonderen = (item["from"] as? String) ?? (item["sender"] as? String) ?? "?"
                let konu = (item["subject"] as? String) ?? "(konu yok)"
                let tarih = (item["date"] as? String) ?? (item["timestamp"] as? String) ?? "-"
                let birlesik = gonderen + " " + konu + " " + body
                let lower = birlesik.lowercased()
                var markalar: [String] = []
                if lower.contains("tiktok") { markalar.append("TikTok") }
                if lower.contains("instagram") { markalar.append("Instagram") }
                let kodlar = kodCikar(birlesik)
                let markaVar = !markalar.isEmpty

                ozetler.append(YopMailOzeti(
                    id: UUID(), sira: i + 1,
                    gonderenAd: gonderen, gonderenEmail: gonderen,
                    konu: konu, icerik: body, tarih: tarih,
                    markaVar: markaVar, eslesenMarkalar: markalar, kodlar: kodlar
                ))
            }

            let durum: YopDurum = ozetler.contains { $0.markaVar } ? .yesil : .kirmizi
            return YopSonuc(id: UUID(), adres: trimmed, mailSayisi: inbox.count, ozetler: ozetler, durum: durum, hataTipi: nil, hataMesaji: nil)
        } catch {
            let nsError = error as NSError
            let tip = (nsError.code == 429 || nsError.code == 503) ? "limit" : "ag"
            return YopSonuc(id: UUID(), adres: trimmed, mailSayisi: 0, ozetler: [], durum: .hata, hataTipi: tip, hataMesaji: error.localizedDescription)
        }
    }

    private func kodCikar(_ text: String) -> [String] {
        guard let rx = try? NSRegularExpression(pattern: #"\b\d{4,8}\b"#) else { return [] }
        let ns = text as NSString
        let matches = rx.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var out: [String] = []
        var seen = Set<String>()
        let anahtar = ["kod", "code", "verification", "doğrulama", "confirm", "onay", "pin", "otp", "giriş"]
        for m in matches {
            let s = ns.substring(with: m.range)
            if !seen.insert(s).inserted { continue }
            let ctx = ns.substring(with: NSRange(location: max(0, m.range.location - 80), length: min(160, ns.length - max(0, m.range.location - 80)))).lowercased()
            if anahtar.contains(where: { ctx.contains($0) }) { out.append(s) }
        }
        return out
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

    func duraklatToggle() { duraklatildi.toggle() }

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
    @AppStorage("yopDelayMs") private var delayMs: Double = 2000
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
        if let d = try? enc.encode(vm.sonuclar), let s = String(data: d, encoding: .utf8) { return s }
        return "[]"
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                inputCard(accent)
                if vm.toplam > 0 { progressCard(accent) }
                if !vm.sonuclar.isEmpty { resultsCard(accent) }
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
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.85)))
                                .foregroundColor(.white)
                        }
                        Button {
                            Haptics.light()
                            vm.iptal()
                        } label: {
                            Label("İptal", systemImage: "stop.fill")
                                .frame(maxWidth: .infinity).padding(.vertical, 10)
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
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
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
                    ForEach([500.0, 1000.0, 2000.0, 3000.0], id: \.self) { v in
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
                ProgressView(value: Double(vm.ilerleme), total: Double(max(vm.toplam, 1))).tint(accent)
                HStack {
                    Text("\(vm.ilerleme) / \(vm.toplam)").font(.caption2).foregroundColor(.gray)
                    Spacer()
                    if vm.hataSayisi > 0 { Text("hata: \(vm.hataSayisi)").font(.caption2).foregroundColor(.orange) }
                    if vm.bosSayisi > 0 { Text("boş: \(vm.bosSayisi)").font(.caption2).foregroundColor(.gray) }
                    if yesilSayisi > 0 { Text("✓ \(yesilSayisi)").font(.caption2).foregroundColor(.green) }
                    if kirmiziSayisi > 0 { Text("✗ \(kirmiziSayisi)").font(.caption2).foregroundColor(.red) }
                }
                if vm.calisiyor && !vm.aktifAdres.isEmpty {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.6)
                        Text(vm.aktifAdres).font(.caption2).foregroundColor(.gray).lineLimit(1)
                        if vm.duraklatildi { Text("· duraklatıldı").font(.caption2).foregroundColor(.orange) }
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
                        .font(.footnote).autocorrectionDisabled().textInputAutocapitalization(.never)
                    if !arama.isEmpty {
                        Button { arama = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.gray).font(.caption)
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.08)))

                ShareLink(item: jsonExport) {
                    Label("JSON Dışa Aktar", systemImage: "square.and.arrow.up")
                        .font(.caption).frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 8).fill(accent.opacity(0.15)))
                        .foregroundColor(accent)
                }

                if filtrelenmis.isEmpty {
                    Text("Filtreye uygun sonuç yok").font(.caption).foregroundColor(.gray)
                        .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 8)
                } else {
                    ForEach(filtrelenmis) { s in sonucSatiri(s) }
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
        }.buttonStyle(.plain)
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
                        if eslesme > 0 { Text("· \(eslesme) eşleşme").font(.caption2).foregroundColor(.green) }
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundColor(.gray)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(renk.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(renk.opacity(0.3), lineWidth: 1))
        }.buttonStyle(.plain)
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
                        ForEach(sonuc.ozetler) { ozet in mailKarti(ozet) }
                    }
                }
                .padding(10)
            }
            .navigationTitle(sonuc.adres)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Kapat") { dismiss() } }
                ToolbarItem(placement: .navigationBarLeading) {
                    if !sonuc.ozetler.isEmpty {
                        ShareLink(item: tumIcerik) { Image(systemName: "square.and.arrow.up") }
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
                            Text(m).font(.caption2.bold())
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
                                        Text(k).font(.system(.footnote, design: .monospaced).bold())
                                            .padding(.horizontal, 10).padding(.vertical, 5)
                                            .background(Capsule().fill(Color.green.opacity(0.25)))
                                            .foregroundColor(.green)
                                    }.buttonStyle(.plain)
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
                    Label("İçeriği Kopyala", systemImage: "doc.on.doc").font(.caption)
                }.buttonStyle(.plain).foregroundColor(accent)
            }
        }
    }
}
