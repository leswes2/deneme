// Ortak proxy havuzu: IP ve port sorguları aynı listeyi kullanır.
import Foundation
import SwiftUI

struct ProxXSecim {
    let tur: ProxXTur
    let host: String
    let port: Int

    var adres: String { "\(host):\(port)" }
    var etiket: String { tur.rawValue.lowercased() + "://" + host + ":" + String(port) }

    /// URLSession proxy sözlüğü. HTTP/HTTPS proxy'de iki şema da aynı proxy'ye bağlanır,
    /// yoksa yönlendirmede (http -> https) istek gerçek IP ile gider.
    var sozluk: [AnyHashable: Any] {
        switch tur {
        case .socks5:
            return ["SOCKSEnable": 1, "SOCKSProxy": host, "SOCKSPort": port]
        case .http, .https:
            return ["HTTPEnable": 1, "HTTPProxy": host, "HTTPPort": port,
                    "HTTPSEnable": 1, "HTTPSProxy": host, "HTTPSPort": port]
        }
    }
}

enum ProxXDeneme<T> {
    case tamam(T)
    case proxyOldu
}

private enum ProxXSizinti {
    case temiz(String)
    case sizdiriyor
    case olu(String)
}

final class ProxXHavuz {
    static let paylasilan = ProxXHavuz()
    static let modAnahtari = "proxx_mod_proxy"
    static let listeAnahtari = "proxx_elle_liste"
    static let turAnahtari = "proxx_tur"

    private let kilit = NSLock()
    private var liste: [ProxXSecim] = []
    private var olu = Set<String>()
    private var engelli = Set<String>()
    private var dogrulanan: [String: Date] = [:]
    private var hatalar: [String] = []
    private var sayac = 0

    // Yalnız testKilidi altında kullanılır.
    private let testKilidi = NSLock()
    private var gercekIPler = Set<String>()
    private var ipZamani = Date.distantPast

    private init() { yenidenOku() }

    // MARK: Ayarlar (telefonda saklanır)

    static var proxyModu: Bool {
        get { UserDefaults.standard.bool(forKey: modAnahtari) }
        set { UserDefaults.standard.set(newValue, forKey: modAnahtari) }
    }

    /// Öneksiz satırların türü: "socks5" (varsayılan), "http" veya "https".
    static var turKodu: String {
        get {
            let k = UserDefaults.standard.string(forKey: turAnahtari) ?? "socks5"
            return ["socks5", "http", "https"].contains(k) ? k : "socks5"
        }
        set {
            UserDefaults.standard.set(newValue, forKey: turAnahtari)
            paylasilan.yenidenOku()
        }
    }

    static var secilenTur: ProxXTur {
        switch turKodu {
        case "http": return .http
        case "https": return .https
        default: return .socks5
        }
    }

    static var turEtiketi: String {
        switch turKodu {
        case "http": return "HTTP"
        case "https": return "HTTPS"
        default: return "SOCKS5"
        }
    }

    static var elleListe: String {
        get { UserDefaults.standard.string(forKey: listeAnahtari) ?? "" }
        set {
            UserDefaults.standard.set(newValue, forKey: listeAnahtari)
            paylasilan.yenidenOku()
        }
    }

    /// 407 / 502 / 504 proxy kaynaklı sayılır, proxy havuzdan atılır.
    static func proxyHatasi(durum: Int?) -> Bool {
        guard let d = durum else { return false }
        return d == 407 || d == 502 || d == 504
    }

    // MARK: Liste

    func yenidenOku() {
        var yeni: [ProxXSecim] = []
        var gorulen = Set<String>()
        var hata: [String] = []
        let varsayilan = ProxXHavuz.secilenTur
        let metin = ProxXHavuz.elleListe
        for parca in metin.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            var s = String(parca).trimmingCharacters(in: .whitespaces)
            if s.isEmpty || s.hasPrefix("#") { continue }
            // Önek varsa satırın türü odur; yoksa seçili tür kullanılır.
            var tur = varsayilan
            if let r = s.range(of: "://") {
                let sema = String(s[s.startIndex..<r.lowerBound]).lowercased()
                switch sema {
                case "socks5": tur = .socks5
                case "http": tur = .http
                case "https": tur = .https
                default:
                    hata.append("\(s): bilinmeyen önek '\(sema)'")
                    continue
                }
                s = String(s[r.upperBound...])
            }
            while s.hasSuffix("/") { s.removeLast() }
            if s.contains("@") {
                hata.append("\(s): kimlik bilgili proxy desteklenmiyor")
                continue
            }
            let p = s.split(separator: ":", omittingEmptySubsequences: false)
            guard p.count == 2, !p[0].isEmpty, let port = Int(p[1]), port > 0, port < 65536 else {
                hata.append("\(s): host:port biçimi hatalı")
                continue
            }
            let host = String(p[0])
            if gorulen.insert("\(tur.rawValue)|\(host):\(port)").inserted {
                yeni.append(ProxXSecim(tur: tur, host: host, port: port))
            }
        }
        kilit.lock()
        liste = yeni
        hatalar = hata
        olu.removeAll()
        engelli.removeAll()
        dogrulanan.removeAll()
        kilit.unlock()
    }

    var hataMetinleri: [String] {
        kilit.lock(); defer { kilit.unlock() }
        return hatalar
    }

    var toplam: Int {
        kilit.lock(); defer { kilit.unlock() }
        return liste.count
    }

    func canliSayisi(https: Bool) -> Int {
        kilit.lock(); defer { kilit.unlock() }
        return liste.filter { !olu.contains(anahtar($0, https: https)) && !engelli.contains($0.etiket) }.count
    }

    private func anahtar(_ s: ProxXSecim, https: Bool) -> String {
        let sema = https ? "s" : "h"
        return s.etiket + "|" + sema
    }

    // MARK: Seçim ve ölü eleme

    /// Yalnız test edilmiş, gerçek IP'yi göstermeyen proxy döner.
    /// nil dönerse çağıran gerçek IP'ye düşmemelidir.
    func sec(https: Bool) -> ProxXSecim? {
        return guvenliSec(https: https, yalnizSocks5: false)
    }

    /// Yalnızca SOCKS5 proxy seçer (port taraması yalnız SOCKS5 üzerinden tünellenir).
    func secSocks5() -> ProxXSecim? {
        return guvenliSec(https: true, yalnizSocks5: true)
    }

    private func guvenliSec(https: Bool, yalnizSocks5: Bool) -> ProxXSecim? {
        // Ana thread'de ağ testi yapılmaz (ekran donar); yalnız önceden doğrulanan verilir.
        if Thread.isMainThread {
            return aday(https: https, yalnizSocks5: yalnizSocks5, yalnizDogrulanan: true)
        }
        testKilidi.lock(); defer { testKilidi.unlock() }
        guard gercekIPyiYenile() else { return nil }
        for _ in 0..<10 {
            if let s = aday(https: https, yalnizSocks5: yalnizSocks5, yalnizDogrulanan: true) { return s }
            guard let s = aday(https: https, yalnizSocks5: yalnizSocks5, yalnizDogrulanan: false) else { return nil }
            switch test(s, https: https) {
            case .temiz(let cikis):
                kilit.lock()
                dogrulanan[anahtar(s, https: https)] = Date()
                kilit.unlock()
                emit("[i] Kullanılan proxy: \(s.etiket) -> çıkış IP: \(cikis)", .yellow)
                return s
            case .sizdiriyor:
                kilit.lock()
                engelli.insert(s.etiket)
                kilit.unlock()
                emit("[!] ENGELLENDİ: \(s.etiket) gerçek IP'ni gösteriyor.", .red)
            case .olu(let neden):
                olduIsaretle(s, https: https)
                emit("[!] Atlandı: \(s.etiket) (\(neden))", .yellow)
            }
        }
        return nil
    }

    private func aday(https: Bool, yalnizSocks5: Bool, yalnizDogrulanan: Bool) -> ProxXSecim? {
        kilit.lock(); defer { kilit.unlock() }
        let uygun = liste.filter { s in
            let k = anahtar(s, https: https)
            if olu.contains(k) || engelli.contains(s.etiket) { return false }
            if yalnizSocks5 && s.tur != .socks5 { return false }
            if yalnizDogrulanan {
                guard let t = dogrulanan[k], Date().timeIntervalSince(t) < 600 else { return false }
            }
            return true
        }
        guard !uygun.isEmpty else { return nil }
        sayac += 1
        return uygun[sayac % uygun.count]
    }

    func olduIsaretle(_ s: ProxXSecim, https: Bool) {
        kilit.lock()
        olu.insert(anahtar(s, https: https))
        dogrulanan[anahtar(s, https: https)] = nil
        kilit.unlock()
    }

    func olulariSifirla() {
        kilit.lock()
        olu.removeAll()
        kilit.unlock()
    }

    // MARK: Gerçek IP ve sızıntı testi

    private func getir(_ adres: String, proxy: ProxXSecim?) -> (metin: String?, hata: String) {
        guard let url = URL(string: adres) else { return (nil, "adres hatalı") }
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 8
        cfg.urlCache = nil
        if let p = proxy { cfg.connectionProxyDictionary = p.sozluk }
        let ses = URLSession(configuration: cfg)
        let bekle = DispatchSemaphore(value: 0)
        var metin: String? = nil
        var hata = "zaman aşımı"
        let is_ = ses.dataTask(with: url) { veri, cevap, sorun in
            if let e = sorun {
                hata = e.localizedDescription
            } else if let h = cevap as? HTTPURLResponse, h.statusCode == 200, let v = veri {
                metin = String(decoding: v, as: UTF8.self)
            } else {
                hata = "geçersiz cevap"
            }
            bekle.signal()
        }
        is_.resume()
        let sonuc = bekle.wait(timeout: .now() + 9)
        ses.invalidateAndCancel()
        if sonuc == .timedOut { return (nil, "zaman aşımı") }
        return (metin, hata)
    }

    /// Gerçek IP'yi proxy'siz öğrenir (60 sn saklar). Öğrenilemezse hiçbir proxy kullanılmaz.
    private func gercekIPyiYenile() -> Bool {
        if !gercekIPler.isEmpty && Date().timeIntervalSince(ipZamani) < 60 { return true }
        var yeni = Set<String>()
        for adres in ["https://api.ipify.org", "https://api64.ipify.org"] {
            if let m = getir(adres, proxy: nil).metin {
                let ip = m.trimmingCharacters(in: .whitespacesAndNewlines)
                if isValidIP(ip) { yeni.insert(ip) }
            }
        }
        if yeni.isEmpty {
            gercekIPler.removeAll()
            emit("[!] Gerçek IP öğrenilemedi; güvenlik için proxy isteği gönderilmedi.", .red)
            return false
        }
        if yeni != gercekIPler {
            kilit.lock()
            dogrulanan.removeAll()
            engelli.removeAll()
            kilit.unlock()
        }
        gercekIPler = yeni
        ipZamani = Date()
        return true
    }

    private func gercekIPGeciyor(_ metin: String) -> Bool {
        return gercekIPler.contains { ip in
            let desen = "(?<![0-9.])" + NSRegularExpression.escapedPattern(for: ip) + "(?![0-9.])"
            return metin.range(of: desen, options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    private func test(_ s: ProxXSecim, https: Bool) -> ProxXSizinti {
        // http testinde proxy'nin eklediği başlıklar (X-Forwarded-For vb.) da görünür.
        let adres = https ? "https://api.ipify.org" : "http://httpbin.org/get"
        let cevap = getir(adres, proxy: s)
        guard let metin = cevap.metin else { return .olu(cevap.hata) }
        if gercekIPGeciyor(metin) { return .sizdiriyor }
        if https {
            let ip = metin.trimmingCharacters(in: .whitespacesAndNewlines)
            return isValidIP(ip) ? .temiz(ip) : .olu("geçersiz cevap")
        }
        guard let veri = metin.data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: veri)) as? [String: Any],
              let cikis = json["origin"] as? String else { return .olu("geçersiz cevap") }
        return .temiz(cikis)
    }

    /// Proxy ölürse sıradakiyle yeniden dener. nil = proxy yok veya hepsi öldü (gerçek IP'ye düşülmez).
    func calistir<T>(https: Bool, azami: Int = 6, _ istek: (ProxXSecim) -> ProxXDeneme<T>) -> T? {
        for _ in 0..<max(1, azami) {
            guard let s = sec(https: https) else { return nil }
            switch istek(s) {
            case .tamam(let v): return v
            case .proxyOldu: olduIsaretle(s, https: https)
            }
        }
        return nil
    }

    func ozet() -> String {
        let t = toplam
        if t == 0 { return "Proxy listesi boş" }
        return "\(t) proxy (https için canlı: \(canliSayisi(https: true)), http için canlı: \(canliSayisi(https: false)))"
    }
}

// MARK: - Ortak arayüz (IP ve port ekranı aynı kutuyu kullanır)

/// Proxy listesi düzenleme ekranı.
struct ProxXListeEkrani: View {
    @Environment(\.presentationMode) var pm
    @State private var metin = ProxXHavuz.elleListe
    @State private var ozet = ProxXHavuz.paylasilan.ozet()
    @State private var hatalar = ProxXHavuz.paylasilan.hataMetinleri
    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Her satıra bir proxy yaz. Önekli satır (socks5://, http://, https://) o türde, öneksiz satır \(ProxXHavuz.turEtiketi) olarak okunur. Kimlik bilgili proxy desteklenmez.")
                    .font(.caption)
                TextEditor(text: $metin)
                    .font(.system(size: 12, design: .monospaced))
                    .autocapitalization(.none).disableAutocorrection(true)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.5)))
                    .onChange(of: metin) { v in
                        ProxXHavuz.elleListe = v
                        ozet = ProxXHavuz.paylasilan.ozet()
                        hatalar = ProxXHavuz.paylasilan.hataMetinleri
                    }
                Text(ozet).font(.caption)
                ForEach(Array(hatalar.enumerated()), id: \.offset) { item in
                    Text(item.element).font(.caption2).foregroundColor(.red)
                }
            }
            .padding()
            .navigationTitle("Proxy Listesi")
            .navigationBarItems(trailing: Button("Kapat") { pm.wrappedValue.dismiss() })
        }
    }
}

/// Proxy modu anahtarı + tür seçici + liste düğmesi.
/// portEkrani true ise HTTP/HTTPS seçilince "yalnız SOCKS5" uyarısı gösterir.
struct ProxXAyarKutusu: View {
    let portEkrani: Bool
    @State private var acik = ProxXHavuz.proxyModu
    @State private var tur = ProxXHavuz.turKodu
    @State private var listeAcik = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Proxy modu", isOn: $acik)
                .onChange(of: acik) { v in ProxXHavuz.proxyModu = v }
            Picker("Proxy türü", selection: $tur) {
                Text("HTTP").tag("http")
                Text("HTTPS").tag("https")
                Text("SOCKS5").tag("socks5")
            }
            .pickerStyle(.segmented)
            .onChange(of: tur) { v in ProxXHavuz.turKodu = v }
            if portEkrani && tur != "socks5" {
                Text("Port taraması yalnız SOCKS5 ile çalışır; türü SOCKS5 seç.")
                    .font(.caption2).foregroundColor(.orange)
            }
            Button("Proxy listesi") { listeAcik = true }
        }
        .font(.footnote)
        .sheet(isPresented: $listeAcik, onDismiss: { tur = ProxXHavuz.turKodu }) { ProxXListeEkrani() }
    }
}
