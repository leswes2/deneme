// Sources/ProxXHavuz.swift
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

final class ProxXHavuz {
    static let paylasilan = ProxXHavuz()
    static let modAnahtari = "proxx_mod_proxy"
    static let listeAnahtari = "proxx_elle_liste"
    static let turAnahtari = "proxx_tur"

    private let kilit = NSLock()
    private var liste: [ProxXSecim] = []
    private var olu = Set<String>()
    private var hatalar: [String] = []
    private var sayac = 0

    private init() { yenidenOku() }

    // MARK: Ayarlar (telefonda saklanır)

    static var proxyModu: Bool {
        get { UserDefaults.standard.bool(forKey: modAnahtari) }
        set { UserDefaults.standard.set(newValue, forKey: modAnahtari) }
    }

    /// Elle seçilen proxy türü: "socks5" (varsayılan), "http" veya "https".
    /// Listedeki tüm satırlar bu türde yorumlanır; tür tahmin edilmez.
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
        let tur = ProxXHavuz.secilenTur
        let metin = ProxXHavuz.elleListe
        for parca in metin.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            var s = String(parca).trimmingCharacters(in: .whitespaces)
            if s.isEmpty || s.hasPrefix("#") { continue }
            // Tür elle seçilir: önek varsa yalnız atılır, satır seçili türde yorumlanır.
            if let r = s.range(of: "://") {
                let sema = String(s[s.startIndex..<r.lowerBound]).lowercased()
                guard ["socks5", "http", "https"].contains(sema) else {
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
        return liste.filter { !olu.contains(anahtar($0, https: https)) }.count
    }

    private func anahtar(_ s: ProxXSecim, https: Bool) -> String {
        let sema = https ? "s" : "h"
        return s.etiket + "|" + sema
    }

    // MARK: Seçim ve ölü eleme

    /// Yalnızca elle seçilen türden canlı proxy seçer. Başka türe düşülmez.
    /// Canlı proxy yoksa nil döner; çağıran gerçek IP'ye düşmemelidir.
    func sec(https: Bool) -> ProxXSecim? {
        kilit.lock(); defer { kilit.unlock() }
        let tur = ProxXHavuz.secilenTur
        let aday = liste.filter { $0.tur == tur && !olu.contains(anahtar($0, https: https)) }
        guard !aday.isEmpty else { return nil }
        sayac += 1
        return aday[sayac % aday.count]
    }

    /// Yalnızca SOCKS5 proxy seçer (port taraması yalnız SOCKS5 üzerinden tünellenir).
    /// Seçili tür SOCKS5 değilse listede SOCKS5 satırı olmadığı için nil döner.
    func secSocks5() -> ProxXSecim? {
        kilit.lock(); defer { kilit.unlock() }
        let aday = liste.filter { $0.tur == .socks5 && !olu.contains(anahtar($0, https: true)) }
        guard !aday.isEmpty else { return nil }
        sayac += 1
        return aday[sayac % aday.count]
    }

    func olduIsaretle(_ s: ProxXSecim, https: Bool) {
        kilit.lock()
        olu.insert(anahtar(s, https: https))
        kilit.unlock()
    }

    func olulariSifirla() {
        kilit.lock()
        olu.removeAll()
        kilit.unlock()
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
        if t == 0 { return "\(ProxXHavuz.turEtiketi) proxy listesi boş" }
        return "\(t) \(ProxXHavuz.turEtiketi) proxy (https için canlı: \(canliSayisi(https: true)), http için canlı: \(canliSayisi(https: false)))"
    }
}

// MARK: - Ortak arayüz (IP ve port ekranı aynı kutuyu kullanır)

/// Proxy listesi düzenleme ekranı. Satırlar seçili türde yorumlanır.
struct ProxXListeEkrani: View {
    @Environment(\.presentationMode) var pm
    @State private var metin = ProxXHavuz.elleListe
    @State private var ozet = ProxXHavuz.paylasilan.ozet()
    @State private var hatalar = ProxXHavuz.paylasilan.hataMetinleri
    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 8) {
                Text("Seçili tür: \(ProxXHavuz.turEtiketi). Her satıra bir proxy yaz (ip:port). Önek olsa da olmasa da satırlar bu türde okunur. Kimlik bilgili proxy desteklenmez.")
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
                Text("Port taramasında yalnız SOCKS5 desteklenir. HTTP/HTTPS seçiliyken tarama başlamaz.")
                    .font(.caption2).foregroundColor(.orange)
            }
            Button("Proxy listesi") { listeAcik = true }
        }
        .font(.footnote)
        .sheet(isPresented: $listeAcik, onDismiss: { tur = ProxXHavuz.turKodu }) { ProxXListeEkrani() }
    }
}
