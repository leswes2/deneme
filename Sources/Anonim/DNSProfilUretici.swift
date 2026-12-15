import Foundation

enum DNSSaglayici: String, CaseIterable, Identifiable {
    case adguard, cloudflare, quad9, nextdns

    var id: String { rawValue }

    var ad: String {
        switch self {
        case .adguard: return "AdGuard (varsayılan)"
        case .cloudflare: return "Cloudflare"
        case .quad9: return "Quad9"
        case .nextdns: return "NextDNS"
        }
    }

    var aciklama: String {
        switch self {
        case .adguard: return "Reklam, izleyici ve zararlı alan adlarını engeller."
        case .cloudflare: return "Hızlı ve gizlilik odaklı. Reklam engellemez."
        case .quad9: return "Yalnızca bilinen zararlı alan adlarını engeller. Reklam engellemez."
        case .nextdns: return "Kendi NextDNS hesabının yapılandırma kimliği gerekir."
        }
    }

    var kimlikGerekli: Bool { self == .nextdns }

    var adresler: [String] {
        switch self {
        case .adguard: return ["94.140.14.14", "94.140.15.15"]
        case .cloudflare: return ["1.1.1.1", "1.0.0.1"]
        case .quad9: return ["9.9.9.9", "149.112.112.112"]
        case .nextdns: return []
        }
    }

    func sunucuURL(kimlik: String) -> String {
        switch self {
        case .adguard: return "https://dns.adguard-dns.com/dns-query"
        case .cloudflare: return "https://cloudflare-dns.com/dns-query"
        case .quad9: return "https://dns.quad9.net/dns-query"
        case .nextdns: return "https://dns.nextdns.io/\(kimlik)"
        }
    }
}

enum DNSProfilHata: LocalizedError {
    case gecersizKimlik
    case serilestirme
    case yazma(String)

    var errorDescription: String? {
        switch self {
        case .gecersizKimlik: return "NextDNS kimliği geçersiz. Yalnızca harf ve rakam, 4-32 karakter olmalı."
        case .serilestirme: return "Profil verisi oluşturulamadı."
        case .yazma(let m): return "Dosya yazılamadı: \(m)"
        }
    }
}

enum DNSProfilUretici {
    static func kimlikGecerli(_ s: String) -> Bool {
        guard s.count >= 4, s.count <= 32 else { return false }
        return s.unicodeScalars.allSatisfy { ($0.value < 128) && CharacterSet.alphanumerics.contains($0) }
    }

    static func profilVerisi(saglayici: DNSSaglayici, kimlik: String) throws -> Data {
        if saglayici.kimlikGerekli && !kimlikGecerli(kimlik) {
            throw DNSProfilHata.gecersizKimlik
        }

        var dnsAyar: [String: Any] = [
            "DNSProtocol": "HTTPS",
            "ServerURL": saglayici.sunucuURL(kimlik: kimlik)
        ]
        if !saglayici.adresler.isEmpty {
            dnsAyar["ServerAddresses"] = saglayici.adresler
        }

        let kimlikEki = saglayici.rawValue
        let yuk: [String: Any] = [
            "PayloadType": "com.apple.dnsSettings.managed",
            "PayloadVersion": 1,
            "PayloadIdentifier": "com.dark.tools.dns.\(kimlikEki).payload",
            "PayloadUUID": UUID().uuidString,
            "PayloadDisplayName": "DarkTools DNS \(saglayici.ad)",
            "DNSSettings": dnsAyar
        ]

        let kok: [String: Any] = [
            "PayloadContent": [yuk],
            "PayloadType": "Configuration",
            "PayloadVersion": 1,
            "PayloadIdentifier": "com.dark.tools.dns.\(kimlikEki)",
            "PayloadUUID": UUID().uuidString,
            "PayloadDisplayName": "DarkTools DNS \(saglayici.ad)",
            "PayloadDescription": "Şifreli DNS (DoH) ayarı.",
            "PayloadOrganization": "DarkTools",
            "PayloadRemovalDisallowed": false
        ]

        do {
            return try PropertyListSerialization.data(fromPropertyList: kok, format: .xml, options: 0)
        } catch {
            throw DNSProfilHata.serilestirme
        }
    }

    static func dosyaYaz(saglayici: DNSSaglayici, kimlik: String) throws -> URL {
        let veri = try profilVerisi(saglayici: saglayici, kimlik: kimlik)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("DarkTools-DNS-\(saglayici.rawValue).mobileconfig")
        do {
            try veri.write(to: url, options: .atomic)
        } catch {
            throw DNSProfilHata.yazma(error.localizedDescription)
        }
        return url
    }
}
