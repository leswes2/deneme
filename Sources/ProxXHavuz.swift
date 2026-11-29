// Sources/ProxXHavuz.swift
// Ortak proxy havuzu: IP ve port sorguları aynı listeyi kullanır.
import Foundation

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
        let metin = ProxXHavuz.elleListe
        for parca in metin.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            var s = String(parca).trimmingCharacters(in: .whitespaces)
            if s.isEmpty || s.hasPrefix("#") { continue }
            var tur: ProxXTur = .socks5
            if let r = s.range(of: "://") {
                let sema = String(s[s.startIndex..<r.lowerBound]).lowercased()
                switch sema {
                case "socks5": tur = .socks5; s = String(s[r.upperBound...])
                case "http": tur = .http; s = String(s[r.upperBound...])
                case "https": tur = .https; s = String(s[r.upperBound...])
                default:
                    hata.append("\(s): bilinmeyen önek '\(sema)'")
                    continue
                }
            }
            // Önek yoksa (düz "ip:port") varsayılan olarak SOCKS5 kabul edilir.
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

    /// https isteği için SOCKS5 -> HTTPS -> HTTP, http isteği için HTTP -> HTTPS -> SOCKS5 sırasıyla canlı proxy seçer.
    /// Canlı proxy yoksa nil döner; çağıran gerçek IP'ye düşmemelidir.
    func sec(https: Bool) -> ProxXSecim? {
        kilit.lock(); defer { kilit.unlock() }
        let sira: [ProxXTur] = https ? [.socks5, .https, .http] : [.http, .https, .socks5]
        for tur in sira {
            let aday = liste.filter { $0.tur == tur && !olu.contains(anahtar($0, https: https)) }
            if !aday.isEmpty {
                sayac += 1
                return aday[sayac % aday.count]
            }
        }
        return nil
    }

    /// Yalnızca SOCKS5 proxy seçer (port taraması yalnız SOCKS5 üzerinden tünellenir).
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
        if t == 0 { return "proxy listesi boş" }
        return "\(t) proxy (https için canlı: \(canliSayisi(https: true)), http için canlı: \(canliSayisi(https: false)))"
    }
}
