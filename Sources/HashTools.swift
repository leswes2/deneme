import SwiftUI
import CryptoKit
import CommonCrypto
import Security

// MARK: - Kurallar (hash / format türleri)

struct HashRule: Identifiable {
    let id = UUID()
    let name: String
    let pattern: String   // girdinin TAMAMIYLA eşleşmesi gereken regex
    let weight: Int       // yaygınlık ağırlığı (1-100)
    let strength: Int     // parola saklama olarak direnç 0-5 (-1 = hash değil)
    let usage: String
    let note: String
}

private func hx(_ n: Int) -> String { "^[A-Fa-f0-9]{\(n)}$" }

private func r(_ name: String, _ pattern: String, _ w: Int, _ s: Int,
               _ usage: String, _ note: String) -> HashRule {
    HashRule(name: name, pattern: pattern, weight: w, strength: s, usage: usage, note: note)
}

enum HashRules {
    static let all: [HashRule] = [
        // --- Hex uzunluğuna göre ---
        r("CRC32", hx(8), 30, 0, "Hata denetimi (checksum)", "Güvenlik amaçlı değil, çakışma çok kolay."),
        r("Adler-32", hx(8), 10, 0, "Checksum (zlib)", "Güvenlik amaçlı değil."),
        r("MySQL 3.23 (OLD_PASSWORD)", hx(16), 35, 0, "Eski MySQL parola özeti", "Çok eski ve kırık."),
        r("MD5", hx(32), 90, 1, "Dosya özeti / eski parola", "Çakışma bulundu, parola için güvensiz."),
        r("NTLM", hx(32), 55, 1, "Windows parola özeti", "MD4(UTF-16LE). Tuzsuz, çok hızlı kırılır."),
        r("MD4", hx(32), 20, 0, "Eski özet", "Tamamen kırık."),
        r("LM Hash", hx(32), 20, 0, "Eski Windows parolası", "14 karaktere kadar, 7+7 bölünür, çok zayıf."),
        r("RIPEMD-128", hx(32), 5, 1, "Nadir özet", "Eski, kısa çıktı."),
        r("MD2", hx(32), 5, 0, "Çok eski özet", "Kullanımdan kalkmış."),
        r("SHA-1", hx(40), 90, 1, "Git, eski sertifika/parola", "Çakışma gösterildi (SHAttered)."),
        r("RIPEMD-160", hx(40), 25, 2, "Bitcoin adresleri", "Parola için hızlı, uygun değil."),
        r("Double SHA-1", hx(40), 10, 1, "sha1(sha1($x))", "Tuzsuz, hızlı."),
        r("SHA-224", hx(56), 40, 2, "SHA-2 ailesi", "Kısaltılmış SHA-256."),
        r("SHA3-224", hx(56), 15, 2, "SHA-3 ailesi", "Hızlı özet, parola için KDF gerekir."),
        r("SHA-256", hx(64), 90, 2, "Genel amaçlı özet, blockchain", "Sağlam özet ama parola için çok hızlı."),
        r("SHA3-256", hx(64), 25, 2, "SHA-3 ailesi", "Güçlü özet."),
        r("Keccak-256", hx(64), 25, 2, "Ethereum", "SHA3-256'dan dolgu farkı var."),
        r("BLAKE2s-256", hx(64), 10, 2, "Modern hızlı özet", "Parola için KDF değil."),
        r("Double SHA-256", hx(64), 20, 2, "Bitcoin blok/işlem kimliği", "sha256(sha256(x))."),
        r("GOST R 34.11-94", hx(64), 5, 2, "Rus standardı", "Nadir."),
        r("SHA-384", hx(96), 50, 2, "SHA-2 ailesi", "Kısaltılmış SHA-512."),
        r("SHA3-384", hx(96), 15, 2, "SHA-3 ailesi", ""),
        r("SHA-512", hx(128), 80, 2, "SHA-2 ailesi", "Uzun özet ama GPU ile hızlı denenir."),
        r("SHA3-512", hx(128), 20, 2, "SHA-3 ailesi", ""),
        r("Whirlpool", hx(128), 15, 2, "ISO standardı özet", "Nadir."),
        r("BLAKE2b-512", hx(128), 15, 2, "Modern hızlı özet", ""),

        // --- Önek / biçime göre ---
        r("bcrypt", #"^\$2[abxy]?\$\d{2}\$[./A-Za-z0-9]{53}$"#, 100, 5, "Parola saklama", "Yavaş ve tuzlu. Çok iyi."),
        r("MD5 Crypt ($1$)", #"^\$1\$[./0-9A-Za-z]{1,8}\$[./0-9A-Za-z]{22}$"#, 100, 2, "Unix/Linux eski /etc/shadow", "Eski, hızlı."),
        r("Apache MD5 ($apr1$)", #"^\$apr1\$[./0-9A-Za-z]{1,8}\$[./0-9A-Za-z]{22}$"#, 100, 2, "Apache .htpasswd", ""),
        r("SHA-256 Crypt ($5$)", #"^\$5\$(rounds=\d+\$)?[./0-9A-Za-z]{1,16}\$[./0-9A-Za-z]{43}$"#, 100, 4, "Linux /etc/shadow", "Tuzlu, çok turlu."),
        r("SHA-512 Crypt ($6$)", #"^\$6\$(rounds=\d+\$)?[./0-9A-Za-z]{1,16}\$[./0-9A-Za-z]{86}$"#, 100, 4, "Linux /etc/shadow", "Tuzlu, çok turlu."),
        r("yescrypt ($y$)", #"^\$y\$[./A-Za-z0-9]+\$[./A-Za-z0-9]+\$[./A-Za-z0-9]{43}$"#, 100, 5, "Yeni Linux /etc/shadow", "Bellek-yoğun modern KDF."),
        r("Cisco Type 8 ($8$)", #"^\$8\$[./A-Za-z0-9]{14}\$[./A-Za-z0-9]{43}$"#, 100, 4, "Cisco cihaz parolası", "PBKDF2-SHA256."),
        r("Cisco Type 9 ($9$)", #"^\$9\$[./A-Za-z0-9]{14}\$[./A-Za-z0-9]{43}$"#, 100, 5, "Cisco cihaz parolası", "scrypt."),
        r("Argon2", #"^\$argon2(id|i|d)\$.+"#, 100, 5, "Modern parola saklama", "Bellek-yoğun, en güncel öneri."),
        r("scrypt", #"^\$(scrypt|7)\$.+"#, 100, 5, "Parola saklama / kripto", "Bellek-yoğun."),
        r("PBKDF2 (passlib)", #"^\$pbkdf2-sha(1|256|512)\$\d+\$.+"#, 100, 4, "Parola saklama", "Tur sayısına bağlı."),
        r("Django PBKDF2", #"^pbkdf2_sha(1|256)\$\d+\$[^$]+\$[A-Za-z0-9+/=]+$"#, 100, 4, "Django parola", ""),
        r("Django SHA-1", #"^sha1\$[A-Za-z0-9]+\$[a-f0-9]{40}$"#, 100, 1, "Eski Django parola", "Tuzlu ama hızlı SHA-1."),
        r("Django bcrypt", #"^bcrypt(_sha256)?\$\$2[abxy]\$\d{2}\$.+"#, 100, 5, "Django parola", "bcrypt tabanlı."),
        r("Django Argon2", #"^argon2\$argon2(id|i|d)\$.+"#, 100, 5, "Django parola", "Argon2 tabanlı."),
        r("PostgreSQL SCRAM-SHA-256", #"^SCRAM-SHA-256\$\d+:[A-Za-z0-9+/=]+\$[A-Za-z0-9+/=]+:[A-Za-z0-9+/=]+$"#, 100, 4, "PostgreSQL 10+ parola", "Tuzlu, turlu."),
        r("phpass (WordPress/phpBB)", #"^\$[PH]\$[./0-9A-Za-z]{31}$"#, 100, 3, "WordPress, phpBB, Joomla eski", "Tuzlu, MD5 tabanlı turlu."),
        r("Drupal 7", #"^\$S\$[./0-9A-Za-z]{52}$"#, 100, 3, "Drupal 7", "SHA-512 tabanlı turlu."),
        r("MySQL 5.x", #"^\*[A-Fa-f0-9]{40}$"#, 100, 1, "MySQL parola", "sha1(sha1(x)), tuzsuz."),
        r("PostgreSQL MD5", #"^md5[a-f0-9]{32}$"#, 90, 1, "PostgreSQL", "md5(parola + kullanıcı)."),
        r("MSSQL 2005", #"^0x0100[A-Fa-f0-9]{48}$"#, 100, 1, "MS SQL Server 2005", "Tuzlu SHA-1."),
        r("Oracle 11g", #"^S:[A-Fa-f0-9]{60}$"#, 100, 1, "Oracle 11g", "Tuzlu SHA-1."),
        r("LDAP SSHA", #"^\{SSHA\}[A-Za-z0-9+/]{27,}={0,2}$"#, 100, 2, "LDAP", "Tuzlu SHA-1 (base64)."),
        r("LDAP SSHA-256", #"^\{SSHA256\}[A-Za-z0-9+/]{43,}={0,2}$"#, 100, 2, "LDAP", "Tuzlu SHA-256 (base64)."),
        r("LDAP SSHA-512", #"^\{SSHA512\}[A-Za-z0-9+/]{86,}={0,2}$"#, 100, 2, "LDAP", "Tuzlu SHA-512 (base64)."),
        r("LDAP SHA", #"^\{SHA\}[A-Za-z0-9+/]{27}=$"#, 100, 1, "LDAP", "Tuzsuz SHA-1 (base64)."),
        r("LDAP MD5", #"^\{MD5\}[A-Za-z0-9+/]{22}==$"#, 100, 1, "LDAP", "Tuzsuz MD5 (base64)."),
        r("Atlassian PBKDF2", #"^\{PKCS5S2\}[A-Za-z0-9+/=]{60,}$"#, 100, 4, "Jira / Confluence", "PBKDF2 tabanlı."),
        r("ASP.NET Identity v3", #"^AQAAAA[A-Za-z0-9+/=]{50,}$"#, 80, 4, "ASP.NET Core parola", "PBKDF2 tabanlı."),
        r("Kerberos 5 TGS-REP", #"^\$krb5tgs\$.+"#, 100, 2, "Windows Kerberos bileti", "Hash değil, şifreli bilet."),
        r("Kerberos 5 AS-REP", #"^\$krb5asrep\$.+"#, 100, 2, "Windows Kerberos yanıtı", "Hash değil, şifreli veri."),
        r("OpenSSL enc (Salted__)", #"^U2FsdGVkX1[A-Za-z0-9+/=]+$"#, 100, -1, "OpenSSL şifreli veri (genelde AES-CBC)", "Hash değil, şifreli veri. İlk 8 bayt 'Salted__', sonraki 8 bayt tuz."),
        r("JWT Token", #"^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*$"#, 95, -1, "Oturum belirteci", "Hash değil, imzalı token. Header/payload base64'tür."),
        r("Unix DES Crypt", #"^[./0-9A-Za-z]{13}$"#, 30, 0, "Çok eski Unix parola", "8 karakter sınırı, kırık."),
        r("MD5:salt (Joomla/vBulletin)", #"^[a-f0-9]{32}:[A-Za-z0-9]{1,32}$"#, 70, 1, "Eski forum/CMS", "md5(parola+salt)."),
        r("SHA-1:salt", #"^[a-f0-9]{40}:[^:\s]{1,64}$"#, 60, 1, "Tuzlu SHA-1", "hash:tuz biçimi."),
        r("SHA-256:salt", #"^[a-f0-9]{64}:[^:\s]{1,64}$"#, 60, 2, "Tuzlu SHA-256", "hash:tuz biçimi."),
        r("MD5 (Base64)", #"^[A-Za-z0-9+/]{22}==$"#, 50, 1, "MD5'in base64 hali", ""),
        r("SHA-1 (Base64)", #"^[A-Za-z0-9+/]{27}=$"#, 50, 1, "SHA-1'in base64 hali", ""),
        r("SHA-256 (Base64)", #"^[A-Za-z0-9+/]{43}=$"#, 50, 2, "SHA-256'nın base64 hali", ""),
        r("SHA-512 (Base64)", #"^[A-Za-z0-9+/]{86}==$"#, 50, 2, "SHA-512'nin base64 hali", ""),

        // --- Hash olmayan ama sık görülen formatlar ---
        r("UUID", #"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"#, 100, -1, "Benzersiz kimlik", "Hash değil, tanımlayıcı."),
        r("Ethereum adresi", #"^0x[a-fA-F0-9]{40}$"#, 100, -1, "Ethereum / EVM cüzdan adresi", "Hash değil, Keccak-256'nın son 20 baytı."),
        r("Bitcoin adresi (Base58)", #"^[13][a-km-zA-HJ-NP-Z1-9]{25,34}$"#, 70, -1, "Bitcoin cüzdan adresi", "Hash değil, Base58Check adres."),
        r("Bitcoin adresi (Bech32)", #"^bc1[ac-hj-np-z02-9]{11,71}$"#, 100, -1, "Bitcoin SegWit adresi", "Hash değil, Bech32 adres.")
    ]
}

// MARK: - Küçük yardımcı tipler

struct HXFail: Error {
    let message: String
    init(_ m: String) { message = m }
}

struct HXKV: Identifiable {
    let id = UUID()
    let key: String
    let value: String
    init(_ k: String, _ v: String) {
        key = k
        value = v
    }
}

struct HXAutoItem: Identifiable {
    let id = UUID()
    let name: String
    let value: String
}

// MARK: - Analiz

struct HashMatch: Identifiable {
    let id = UUID()
    let rule: HashRule
    let confidence: Int
}

struct HashAnalysis {
    let length: Int
    let charset: String
    let entropy: Double
    let bits: Int?
    let salted: Bool
    let matches: [HashMatch]
}

enum HashAnalyzer {
    static func analyze(_ raw: String) -> HashAnalysis? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        let found = HashRules.all
            .filter { s.range(of: $0.pattern, options: .regularExpression) != nil }
            .sorted { $0.weight > $1.weight }
        let total = max(1, found.reduce(0) { $0 + $1.weight })
        let matches = found.map { HashMatch(rule: $0, confidence: min(100, max(1, $0.weight * 100 / total))) }

        var freq = [Character: Int]()
        for c in s { freq[c, default: 0] += 1 }
        let n = Double(s.count)
        var e = 0.0
        for v in freq.values {
            let p = Double(v) / n
            e -= p * log2(p)
        }

        let isHex = s.range(of: "^[0-9a-fA-F]+$", options: .regularExpression) != nil
        let isB64 = s.range(of: "^[A-Za-z0-9+/]+={0,2}$", options: .regularExpression) != nil
        var charset = "Karışık / özel karakterli"
        if isHex {
            if s == s.lowercased() && s == s.uppercased() { charset = "Hex (yalnız rakam)" }
            else if s == s.lowercased() { charset = "Hex (küçük harf)" }
            else if s == s.uppercased() { charset = "Hex (BÜYÜK harf)" }
            else { charset = "Hex (karışık harf)" }
        } else if isB64 {
            charset = "Base64 benzeri"
        } else if s.hasPrefix("$") {
            charset = "Önekli (crypt formatı)"
        }

        let salted = s.hasPrefix("$") || s.contains(":") || s.hasPrefix("{SSHA")
            || s.hasPrefix("pbkdf2_") || s.hasPrefix("0x0100") || s.hasPrefix("S:")

        return HashAnalysis(length: s.count, charset: charset, entropy: e,
                            bits: isHex ? s.count * 4 : nil, salted: salted, matches: matches)
    }

    /// Basit parola gücü tahmini: karakter setinden entropi hesaplar, birkaç saldırı
    /// senaryosu için kaba bir "kırılma süresi" verir. Kesin değildir, fikir verir.
    static func passwordStrength(_ s: String) -> (bits: Double, label: String, guesses: [(String, String)])? {
        guard !s.isEmpty else { return nil }
        var pool = 0
        if s.contains(where: { $0.isLowercase }) { pool += 26 }
        if s.contains(where: { $0.isUppercase }) { pool += 26 }
        if s.contains(where: { $0.isNumber }) { pool += 10 }
        if s.contains(where: { !$0.isLetter && !$0.isNumber && !$0.isWhitespace }) { pool += 33 }
        if pool == 0 { pool = 1 }
        let bits = Double(s.count) * log2(Double(pool))
        let combos = pow(2.0, bits)

        func fmt(_ seconds: Double) -> String {
            if seconds < 1 { return "1 saniyeden az" }
            let units: [(Double, String)] = [
                (31_536_000_000, "yüzyıl"), (31_536_000, "yıl"), (2_592_000, "ay"),
                (86_400, "gün"), (3_600, "saat"), (60, "dakika"), (1, "saniye")
            ]
            for (unit, name) in units where seconds >= unit {
                let v = seconds / unit
                return v > 1_000_000 ? "milyonlarca \(name)" : String(format: "%.1f %@", v, name)
            }
            return "1 saniyeden az"
        }

        let scenarios: [(String, Double)] = [
            ("Çevrimiçi, yavaş (10 deneme/sn)", 10),
            ("Çevrimdışı, hızlı hash (10 milyar/sn, GPU)", 10_000_000_000),
            ("bcrypt/Argon2 ile korunmuşsa (10 bin/sn)", 10_000)
        ]
        let guesses = scenarios.map { (name, rate) -> (String, String) in
            (name, fmt(combos / 2 / rate))
        }

        let label: String
        switch bits {
        case ..<28: label = "Çok zayıf"
        case 28..<36: label = "Zayıf"
        case 36..<60: label = "Orta"
        case 60..<80: label = "Güçlü"
        default: label = "Çok güçlü"
        }
        return (bits, label, guesses)
    }

    static func strengthLabel(_ s: Int) -> String {
        switch s {
        case ..<0: return ""
        case 0: return "Çok kırık / anında çözülür"
        case 1: return "Zayıf: GPU ile saniyeler-dakikalar"
        case 2: return "Orta-zayıf: hızlı algoritma, parola için uygun değil"
        case 3: return "Orta: turlu ve tuzlu"
        case 4: return "Güçlü: yavaş KDF"
        default: return "Çok güçlü: modern yavaş / bellek-yoğun KDF"
        }
    }

    static func stars(_ s: Int) -> String {
        if s < 0 { return "" }
        return String(repeating: "★", count: s) + String(repeating: "☆", count: 5 - s)
    }
}

// MARK: - Kodlama araçları

enum HXCodec: String, CaseIterable {
    case base64 = "Base64"
    case base64url = "Base64 URL"
    case base32 = "Base32"
    case hex = "Hex"
    case binary = "İkili (binary)"
    case url = "URL"
    case rot13 = "ROT13"
    case rot47 = "ROT47"
    case atbash = "Atbash"
    case caesar = "Sezar"
    case reverse = "Ters çevir"
    case morse = "Mors"
}

enum HXEnc {
    static func hex(_ b: [UInt8]) -> String {
        return b.map { String(format: "%02x", $0) }.joined()
    }

    static func hexToBytes(_ s: String) -> [UInt8]? {
        let c = Array(s.filter { !$0.isWhitespace })
        if c.isEmpty || c.count % 2 != 0 { return nil }
        var out: [UInt8] = []
        var i = 0
        while i < c.count {
            guard let h = c[i].hexDigitValue, let l = c[i + 1].hexDigitValue else { return nil }
            out.append(UInt8(h * 16 + l))
            i += 2
        }
        return out
    }

    static func fromB64(_ s: String) -> [UInt8]? {
        var t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        t = t.filter { !$0.isWhitespace }
        if t.isEmpty { return nil }
        while t.count % 4 != 0 { t += "=" }
        guard let d = Data(base64Encoded: t) else { return nil }
        return [UInt8](d)
    }

    /// Hex veya Base64 metni bayta çevirir
    static func anyBytes(_ s: String) -> [UInt8]? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        if t.count >= 32 && t.count % 2 == 0 && t.range(of: "^[0-9a-fA-F]+$", options: .regularExpression) != nil {
            if let b = hexToBytes(t) { return b }
        }
        return fromB64(t)
    }

    // Base32
    private static let b32: [Character] = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")

    static func base32Encode(_ b: [UInt8]) -> String {
        var out = ""
        var buffer = 0
        var bits = 0
        for byte in b {
            buffer = (buffer << 8) | Int(byte)
            bits += 8
            while bits >= 5 {
                out.append(b32[(buffer >> (bits - 5)) & 31])
                bits -= 5
            }
            buffer &= (1 << bits) - 1
        }
        if bits > 0 {
            out.append(b32[(buffer << (5 - bits)) & 31])
        }
        while out.count % 8 != 0 { out.append("=") }
        return out
    }

    static func base32Decode(_ s: String) -> [UInt8]? {
        var buffer = 0
        var bits = 0
        var out: [UInt8] = []
        for ch in s.uppercased() where ch != "=" && !ch.isWhitespace {
            guard let idx = b32.firstIndex(of: ch) else { return nil }
            buffer = (buffer << 5) | idx
            bits += 5
            if bits >= 8 {
                out.append(UInt8((buffer >> (bits - 8)) & 255))
                bits -= 8
                buffer &= (1 << bits) - 1
            }
        }
        return out.isEmpty ? nil : out
    }

    static func rotate(_ t: String, _ n: Int) -> String {
        let shift = ((n % 26) + 26) % 26
        var out = ""
        for sc in t.unicodeScalars {
            let v = Int(sc.value)
            if v >= 65 && v <= 90 {
                out.unicodeScalars.append(Unicode.Scalar(UInt8((v - 65 + shift) % 26 + 65)))
            } else if v >= 97 && v <= 122 {
                out.unicodeScalars.append(Unicode.Scalar(UInt8((v - 97 + shift) % 26 + 97)))
            } else {
                out.unicodeScalars.append(sc)
            }
        }
        return out
    }

    static func rot47(_ t: String) -> String {
        var out = ""
        for sc in t.unicodeScalars {
            let v = Int(sc.value)
            if v >= 33 && v <= 126 {
                out.unicodeScalars.append(Unicode.Scalar(UInt8(33 + (v - 33 + 47) % 94)))
            } else {
                out.unicodeScalars.append(sc)
            }
        }
        return out
    }

    static func atbash(_ t: String) -> String {
        var out = ""
        for sc in t.unicodeScalars {
            let v = Int(sc.value)
            if v >= 65 && v <= 90 {
                out.unicodeScalars.append(Unicode.Scalar(UInt8(155 - v)))
            } else if v >= 97 && v <= 122 {
                out.unicodeScalars.append(Unicode.Scalar(UInt8(219 - v)))
            } else {
                out.unicodeScalars.append(sc)
            }
        }
        return out
    }

    private static func bin8(_ b: UInt8) -> String {
        let s = String(b, radix: 2)
        return String(repeating: "0", count: max(0, 8 - s.count)) + s
    }

    private static let morseTable: [Character: String] = [
        "A": ".-", "B": "-...", "C": "-.-.", "D": "-..", "E": ".", "F": "..-.", "G": "--.",
        "H": "....", "I": "..", "J": ".---", "K": "-.-", "L": ".-..", "M": "--", "N": "-.",
        "O": "---", "P": ".--.", "Q": "--.-", "R": ".-.", "S": "...", "T": "-", "U": "..-",
        "V": "...-", "W": ".--", "X": "-..-", "Y": "-.--", "Z": "--..",
        "0": "-----", "1": ".----", "2": "..---", "3": "...--", "4": "....-",
        "5": ".....", "6": "-....", "7": "--...", "8": "---..", "9": "----.",
        ".": ".-.-.-", ",": "--..--", "?": "..--..", "!": "-.-.--"
    ]

    private static let morseReverse: [String: Character] = {
        var d: [String: Character] = [:]
        for (k, v) in morseTable { d[v] = k }
        return d
    }()

    private static func utf8(_ b: [UInt8]) -> String? {
        return String(bytes: b, encoding: .utf8)
    }

    /// nil = bu kodlama bu metne uygulanamadı
    static func apply(_ c: HXCodec, encode: Bool, _ t: String, shift: Int) -> String? {
        switch c {
        case .base64:
            if encode { return Data(t.utf8).base64EncodedString() }
            guard let b = fromB64(t) else { return nil }
            return utf8(b)
        case .base64url:
            if encode {
                return Data(t.utf8).base64EncodedString()
                    .replacingOccurrences(of: "+", with: "-")
                    .replacingOccurrences(of: "/", with: "_")
                    .replacingOccurrences(of: "=", with: "")
            }
            guard let b = fromB64(t) else { return nil }
            return utf8(b)
        case .base32:
            if encode { return base32Encode(Array(t.utf8)) }
            guard let b = base32Decode(t) else { return nil }
            return utf8(b)
        case .hex:
            if encode { return hex(Array(t.utf8)) }
            var s = t.replacingOccurrences(of: "0x", with: "").replacingOccurrences(of: "\\x", with: "")
            s = s.filter { !$0.isWhitespace && $0 != ":" }
            guard let b = hexToBytes(s) else { return nil }
            return utf8(b)
        case .binary:
            if encode {
                var parts: [String] = []
                for b in t.utf8 { parts.append(bin8(b)) }
                return parts.joined(separator: " ")
            }
            let bits = t.filter { !$0.isWhitespace }
            if bits.isEmpty || bits.count % 8 != 0 { return nil }
            if !bits.allSatisfy({ $0 == "0" || $0 == "1" }) { return nil }
            let chars = Array(bits)
            var bytes: [UInt8] = []
            var i = 0
            while i < chars.count {
                let chunk = String(chars[i..<(i + 8)])
                guard let v = UInt8(chunk, radix: 2) else { return nil }
                bytes.append(v)
                i += 8
            }
            return utf8(bytes)
        case .url:
            if encode {
                var allowed = CharacterSet.alphanumerics
                allowed.insert(charactersIn: "-._~")
                return t.addingPercentEncoding(withAllowedCharacters: allowed)
            }
            return t.removingPercentEncoding
        case .rot13:
            return rotate(t, 13)
        case .rot47:
            return rot47(t)
        case .atbash:
            return atbash(t)
        case .caesar:
            if encode { return rotate(t, shift == 0 ? 3 : shift) }
            if shift == 0 {
                var lines: [String] = []
                for n in 1...25 {
                    lines.append("\(n): " + rotate(t, 26 - n))
                }
                return lines.joined(separator: "\n")
            }
            return rotate(t, 26 - shift)
        case .reverse:
            return String(t.reversed())
        case .morse:
            if encode {
                var words: [String] = []
                for w in t.uppercased().components(separatedBy: " ") {
                    let letters: [String] = w.compactMap { morseTable[$0] }
                    words.append(letters.joined(separator: " "))
                }
                return words.joined(separator: " / ")
            }
            let allowed = CharacterSet(charactersIn: ".-/ \n")
            for sc in t.unicodeScalars {
                if !allowed.contains(sc) { return nil }
            }
            var out: [String] = []
            for w in t.components(separatedBy: "/") {
                let letters: [Character] = w.split(separator: " ").compactMap { morseReverse[String($0)] }
                out.append(String(letters))
            }
            let res = out.joined(separator: " ").trimmingCharacters(in: .whitespaces)
            return res.isEmpty ? nil : res
        }
    }

    // MARK: Otomatik çözme

    private static func printable(_ s: String) -> Bool {
        if s.isEmpty { return false }
        var good = 0
        for c in s {
            if c.isLetter || c.isNumber || c.isPunctuation || c.isSymbol || c.isWhitespace { good += 1 }
        }
        return Double(good) / Double(s.count) >= 0.92
    }

    private static func wordScore(_ s: String) -> Int {
        let l = s.lowercased()
        let words = [" the ", " and ", "flag", "ctf", "password", "http", "www.", " bir ", " ve ",
                     "sifre", "şifre", "merhaba", "hello", "secret"]
        var n = 0
        for w in words where l.contains(w) { n += 1 }
        return n
    }

    static func autoDecode(_ text: String) -> [HXAutoItem] {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return [] }
        var out: [HXAutoItem] = []
        var seen = Set<String>()
        let structural: [HXCodec] = [.base64, .base32, .hex, .binary, .url, .morse]
        let substitution: [HXCodec] = [.rot13, .rot47, .atbash, .reverse]

        func good(_ s: String?, _ original: String) -> String? {
            guard let s = s else { return nil }
            if s.isEmpty || s == original || !printable(s) { return nil }
            return s
        }

        var level1: [(String, String)] = []
        for c in structural {
            if c == .url && !t.contains("%") { continue }
            if let res = good(apply(c, encode: false, t, shift: 0), t) {
                if !seen.contains(res) {
                    seen.insert(res)
                    out.append(HXAutoItem(name: c.rawValue, value: res))
                    level1.append((c.rawValue, res))
                }
            }
        }
        for c in substitution {
            if let res = apply(c, encode: false, t, shift: 0), wordScore(res) > 0, wordScore(t) == 0 {
                if !seen.contains(res) {
                    seen.insert(res)
                    out.append(HXAutoItem(name: c.rawValue, value: res))
                }
            }
        }
        for item in level1 {
            for c in structural {
                if c == .url && !item.1.contains("%") { continue }
                if let res = good(apply(c, encode: false, item.1, shift: 0), item.1) {
                    if !seen.contains(res) {
                        seen.insert(res)
                        out.append(HXAutoItem(name: item.0 + " → " + c.rawValue, value: res))
                    }
                }
            }
            for c in substitution {
                if let res = apply(c, encode: false, item.1, shift: 0), wordScore(res) > 0, wordScore(item.1) == 0 {
                    if !seen.contains(res) {
                        seen.insert(res)
                        out.append(HXAutoItem(name: item.0 + " → " + c.rawValue, value: res))
                    }
                }
            }
        }
        return Array(out.prefix(12))
    }
}

// MARK: - JWT

enum HXJWT {
    static func decode(_ s: String) -> [HXKV] {
        let parts = s.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: ".")
        if parts.count != 3 { return [] }
        var out: [HXKV] = []
        let labels = ["Header", "Payload"]
        for i in 0..<2 {
            if let b = HXEnc.fromB64(parts[i]), let str = String(bytes: b, encoding: .utf8) {
                out.append(HXKV(labels[i], str))
                if i == 1 {
                    if let obj = try? JSONSerialization.jsonObject(with: Data(b), options: []),
                       let dict = obj as? [String: Any] {
                        let names = [("iat", "Verilme zamanı"), ("nbf", "Geçerlilik başlangıcı"), ("exp", "Son kullanma")]
                        for item in names {
                            if let n = dict[item.0] as? Double {
                                let f = DateFormatter()
                                f.dateFormat = "yyyy-MM-dd HH:mm 'UTC'"
                                f.timeZone = TimeZone(identifier: "UTC")
                                f.locale = Locale(identifier: "en_US_POSIX")
                                out.append(HXKV(item.1, f.string(from: Date(timeIntervalSince1970: n))))
                            }
                        }
                    }
                }
            }
        }
        out.append(HXKV("İmza", parts[2].isEmpty ? "Yok (alg: none olabilir, tehlikeli)" : "\(parts[2].count) karakter (doğrulanmadı)"))
        return out
    }
}

// MARK: - Şifreli veri ipuçları (tahmin)

enum HXCipherHint {
    static func decodeBytes(_ s: String) -> (bytes: [UInt8], kind: String)? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count >= 16 && t.count % 2 == 0 && t.range(of: "^[0-9a-fA-F]+$", options: .regularExpression) != nil {
            if let b = HXEnc.hexToBytes(t) { return (b, "Hex") }
        }
        if t.count >= 12 && t.range(of: "^[A-Za-z0-9+/_=-]+$", options: .regularExpression) != nil {
            if let b = HXEnc.fromB64(t) { return (b, "Base64") }
        }
        return nil
    }

    static func byteEntropy(_ b: [UInt8]) -> Double {
        if b.isEmpty { return 0 }
        var counts = [Int](repeating: 0, count: 256)
        for x in b { counts[Int(x)] += 1 }
        var e = 0.0
        let n = Double(b.count)
        for c in counts where c > 0 {
            let p = Double(c) / n
            e -= p * log2(p)
        }
        return e
    }

    static func hints(_ s: String, hashMatched: Bool) -> [String] {
        guard let d = decodeBytes(s) else { return [] }
        let b = d.bytes
        let n = b.count
        if hashMatched && n <= 64 { return [] }
        var out: [String] = []
        out.append("\(d.kind) olarak çözüldü: \(n) bayt")

        if n >= 16 && Array(b.prefix(8)) == Array("Salted__".utf8) {
            out.append("OpenSSL 'Salted__' başlığı: openssl enc ile şifrelenmiş (genelde AES-CBC), 8 bayt tuz var")
        }
        if n >= 16 && n % 16 == 0 {
            out.append("16 baytın katı: AES (CBC / ECB) olası")
        } else if n >= 8 && n % 8 == 0 {
            out.append("8 baytın katı: DES / 3DES / Blowfish olası")
        }
        if n >= 28 {
            out.append("AES-GCM veya ChaCha20-Poly1305 olabilir (12 bayt nonce + veri + 16 bayt etiket)")
        }
        if n == 128 || n == 256 || n == 384 || n == 512 {
            out.append("\(n * 8) bit RSA şifreli blok ya da imza olabilir")
        }
        if n >= 32 && n % 16 == 0 {
            var seen = Set<[UInt8]>()
            var dup = false
            var i = 0
            while i + 16 <= n {
                let blk = Array(b[i..<(i + 16)])
                if seen.contains(blk) {
                    dup = true
                    break
                }
                seen.insert(blk)
                i += 16
            }
            if dup { out.append("Tekrarlayan 16 baytlık bloklar var: ECB modu çok olası (zayıf)") }
        }
        let e = byteEntropy(b)
        out.append(String(format: "Bayt entropisi: %.2f / 8.00", e))
        if n >= 64 && e > 7.5 {
            out.append("Rastgele / şifreli veri gibi görünüyor")
        } else if n >= 32 && e < 5 {
            out.append("Düşük entropi: şifreli değil, kodlanmış düz veri olabilir")
        }
        out.append("Bunlar tahmindir, kesin değildir.")
        return out
    }
}

// MARK: - PEM analizi

enum HXPem {
    static func label(_ t: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: "-----BEGIN ([A-Z0-9 ]+)-----", options: []) else { return nil }
        let ns = t as NSString
        guard let m = re.firstMatch(in: t, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        if m.numberOfRanges < 2 { return nil }
        let rg = m.range(at: 1)
        if rg.location == NSNotFound { return nil }
        return ns.substring(with: rg)
    }

    static func der(_ t: String) -> [UInt8]? {
        var b64 = ""
        for line in t.components(separatedBy: CharacterSet.newlines) {
            let l = line.trimmingCharacters(in: .whitespaces)
            if l.isEmpty || l.hasPrefix("-----") || l.contains(":") { continue }
            b64 += l
        }
        return HXEnc.fromB64(b64)
    }

    static func friendly(_ l: String) -> String {
        switch l {
        case "RSA PRIVATE KEY": return "RSA gizli anahtar (PKCS#1)"
        case "RSA PUBLIC KEY": return "RSA açık anahtar (PKCS#1)"
        case "PUBLIC KEY": return "Açık anahtar (X.509 SPKI)"
        case "PRIVATE KEY": return "Gizli anahtar (PKCS#8)"
        case "ENCRYPTED PRIVATE KEY": return "Parola korumalı gizli anahtar (PKCS#8)"
        case "EC PRIVATE KEY": return "EC gizli anahtar (SEC1)"
        case "OPENSSH PRIVATE KEY": return "OpenSSH gizli anahtar"
        case "CERTIFICATE": return "X.509 sertifika"
        case "CERTIFICATE REQUEST": return "Sertifika isteği (CSR)"
        case "PGP PUBLIC KEY BLOCK": return "PGP açık anahtar"
        case "PGP PRIVATE KEY BLOCK": return "PGP gizli anahtar"
        case "PGP MESSAGE": return "PGP şifreli mesaj"
        default: return l
        }
    }

    static func describe(_ text: String) -> [HXKV] {
        var rows: [HXKV] = []
        guard let lab = label(text) else {
            return [HXKV("Durum", "PEM başlığı okunamadı")]
        }
        rows.append(HXKV("Tür", friendly(lab)))
        if text.contains("ENCRYPTED") {
            rows.append(HXKV("Parola koruması", "Var: önce parola ile açılmalı"))
        }
        guard let d = der(text) else {
            rows.append(HXKV("Durum", "Base64 gövde okunamadı"))
            return rows
        }
        rows.append(HXKV("DER boyutu", "\(d.count) bayt"))
        rows.append(HXKV("SHA-256 parmak izi", HXEnc.hex(Array(SHA256.hash(data: Data(d))))))

        let isPriv = (lab == "RSA PRIVATE KEY" || lab == "PRIVATE KEY")
        let isRSAType = isPriv || lab == "RSA PUBLIC KEY" || lab == "PUBLIC KEY"
        if isRSAType {
            if let key = try? HXRSA.importKey(text, wantPrivate: isPriv) {
                let bits = SecKeyGetBlockSize(key) * 8
                rows.append(HXKV("Algoritma", "RSA"))
                rows.append(HXKV("Anahtar boyutu", "\(bits) bit"))
                if bits < 2048 {
                    rows.append(HXKV("Güvenlik", "Zayıf: 2048 bit altı artık önerilmez"))
                } else if bits < 3072 {
                    rows.append(HXKV("Güvenlik", "Kabul edilebilir"))
                } else {
                    rows.append(HXKV("Güvenlik", "Güçlü"))
                }
            } else if lab == "PUBLIC KEY" || lab == "PRIVATE KEY" {
                rows.append(HXKV("Algoritma", "RSA değil: EC veya Ed25519 olabilir"))
            }
        }
        if isPriv {
            rows.append(HXKV("Dikkat", "Bu gizli bir anahtar, kimseyle paylaşma"))
        }
        if lab == "CERTIFICATE" {
            if let cert = SecCertificateCreateWithData(nil, Data(d) as CFData) {
                if let s = SecCertificateCopySubjectSummary(cert) {
                    rows.append(HXKV("Konu", s as String))
                }
                if let k = SecCertificateCopyKey(cert),
                   let ad = SecKeyCopyAttributes(k) as? [String: Any],
                   let bits = ad[kSecAttrKeySizeInBits as String] as? Int {
                    rows.append(HXKV("Açık anahtar boyutu", "\(bits) bit"))
                }
            }
        }
        return rows
    }
}

// MARK: - Çekirdek şifreleme

enum HXCrypto {
    static func randomBytes(_ n: Int) -> [UInt8] {
        var b = [UInt8](repeating: 0, count: n)
        _ = SecRandomCopyBytes(kSecRandomDefault, n, &b)
        return b
    }

    static func cc(encrypt: Bool, ecb: Bool, key: [UInt8], iv: [UInt8], data: [UInt8]) -> [UInt8]? {
        let cap = data.count + 16
        var out = [UInt8](repeating: 0, count: cap)
        var moved = 0
        var options = CCOptions(kCCOptionPKCS7Padding)
        if ecb { options |= CCOptions(kCCOptionECBMode) }
        let ivArg: [UInt8] = ecb ? [UInt8](repeating: 0, count: 16) : iv
        let op = CCOperation(encrypt ? kCCEncrypt : kCCDecrypt)
        let status = CCCrypt(op, CCAlgorithm(kCCAlgorithmAES), options,
                             key, key.count, ivArg, data, data.count, &out, cap, &moved)
        if status != CCCryptorStatus(kCCSuccess) { return nil }
        return Array(out.prefix(moved))
    }
}

enum HXAlgo: String, CaseIterable {
    case gcm256 = "AES-256-GCM"
    case gcm128 = "AES-128-GCM"
    case chacha = "ChaCha20-Poly1305"
    case cbc256 = "AES-256-CBC"
    case cbc128 = "AES-128-CBC"
    case ecb256 = "AES-256-ECB (zayıf)"

    var keySize: Int {
        switch self {
        case .gcm128, .cbc128: return 16
        default: return 32
        }
    }

    var note: String {
        switch self {
        case .gcm256, .gcm128: return "Önerilen. Doğrulamalı: yanlış parola veya değişmiş veri anında anlaşılır."
        case .chacha: return "Modern ve hızlı, doğrulamalı."
        case .cbc256, .cbc128: return "Eski usul. Doğrulama yok: yanlış parola bazen çöp metin verir."
        case .ecb256: return "Güvensiz mod: aynı bloklar aynı çıkar. Sadece öğrenme / CTF için."
        }
    }
}

enum HXCipher {
    static func key(_ text: String, hex: Bool, size: Int, salt: [UInt8]) throws -> [UInt8] {
        if hex {
            guard let b = HXEnc.hexToBytes(text), b.count == size else {
                throw HXFail("Hex anahtar \(size) bayt (\(size * 2) hex karakter) olmalı.")
            }
            return b
        }
        if text.isEmpty { throw HXFail("Parola boş olamaz.") }
        var out = [UInt8](repeating: 0, count: size)
        let saltCount = salt.count
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), text, text.utf8.count,
                                          salt, saltCount,
                                          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                          100_000, &out, size)
        if status != Int32(kCCSuccess) { throw HXFail("Anahtar türetilemedi.") }
        return out
    }

    /// Çıktı: Base64( [tuz 16 bayt] + algoritma verisi ). Hex anahtar modunda tuz yok.
    static func encrypt(_ plain: String, algo: HXAlgo, keyText: String, hex: Bool) throws -> String {
        let salt: [UInt8] = hex ? [] : HXCrypto.randomBytes(16)
        let k = try key(keyText, hex: hex, size: algo.keySize, salt: salt)
        let data = Data(plain.utf8)
        var body: [UInt8] = []
        switch algo {
        case .gcm256, .gcm128:
            let sealed = try AES.GCM.seal(data, using: SymmetricKey(data: Data(k)))
            guard let c = sealed.combined else { throw HXFail("Şifreleme başarısız.") }
            body = [UInt8](c)
        case .chacha:
            let sealed = try ChaChaPoly.seal(data, using: SymmetricKey(data: Data(k)))
            body = [UInt8](sealed.combined)
        case .cbc256, .cbc128:
            let iv = HXCrypto.randomBytes(16)
            guard let ct = HXCrypto.cc(encrypt: true, ecb: false, key: k, iv: iv, data: [UInt8](data)) else {
                throw HXFail("Şifreleme başarısız.")
            }
            body = iv + ct
        case .ecb256:
            guard let ct = HXCrypto.cc(encrypt: true, ecb: true, key: k, iv: [], data: [UInt8](data)) else {
                throw HXFail("Şifreleme başarısız.")
            }
            body = ct
        }
        return Data(salt + body).base64EncodedString()
    }

    static func decrypt(_ text: String, algo: HXAlgo, keyText: String, hex: Bool) throws -> String {
        guard let raw = HXEnc.anyBytes(text) else {
            throw HXFail("Şifreli metin Base64 veya Hex olmalı.")
        }
        let saltLen = hex ? 0 : 16
        if raw.count <= saltLen { throw HXFail("Veri çok kısa.") }
        let salt = Array(raw[0..<saltLen])
        let rest = Array(raw[saltLen...])
        let k = try key(keyText, hex: hex, size: algo.keySize, salt: salt)
        var plain: [UInt8] = []
        switch algo {
        case .gcm256, .gcm128:
            let box = try AES.GCM.SealedBox(combined: Data(rest))
            let p = try AES.GCM.open(box, using: SymmetricKey(data: Data(k)))
            plain = [UInt8](p)
        case .chacha:
            let box = try ChaChaPoly.SealedBox(combined: Data(rest))
            let p = try ChaChaPoly.open(box, using: SymmetricKey(data: Data(k)))
            plain = [UInt8](p)
        case .cbc256, .cbc128:
            if rest.count <= 16 { throw HXFail("Veri çok kısa.") }
            let iv = Array(rest[0..<16])
            let ct = Array(rest[16...])
            guard let p = HXCrypto.cc(encrypt: false, ecb: false, key: k, iv: iv, data: ct) else {
                throw HXFail("Çözülemedi: parola yanlış veya veri bozuk.")
            }
            plain = p
        case .ecb256:
            guard let p = HXCrypto.cc(encrypt: false, ecb: true, key: k, iv: [], data: rest) else {
                throw HXFail("Çözülemedi: parola yanlış veya veri bozuk.")
            }
            plain = p
        }
        if let s = String(bytes: plain, encoding: .utf8) { return s }
        return "(UTF-8 değil) HEX: " + HXEnc.hex(plain)
    }
}

// MARK: - RSA

struct HXRSAKeyPair {
    let pub: String
    let priv: String
    let fingerprint: String
}

enum HXRSA {
    static func pemWrap(_ der: Data, _ label: String) -> String {
        let b64 = der.base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed])
        return "-----BEGIN \(label)-----\n\(b64)\n-----END \(label)-----"
    }

    static func generate(bits: Int) -> HXRSAKeyPair? {
        let attrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: bits
        ]
        var err: Unmanaged<CFError>?
        guard let priv = SecKeyCreateRandomKey(attrs as CFDictionary, &err),
              let pub = SecKeyCopyPublicKey(priv) else { return nil }
        guard let pd = SecKeyCopyExternalRepresentation(pub, &err),
              let vd = SecKeyCopyExternalRepresentation(priv, &err) else { return nil }
        let pubDER = pd as Data
        let privDER = vd as Data
        let fp = HXEnc.hex(Array(SHA256.hash(data: pubDER)))
        return HXRSAKeyPair(pub: pemWrap(pubDER, "RSA PUBLIC KEY"),
                            priv: pemWrap(privDER, "RSA PRIVATE KEY"),
                            fingerprint: fp)
    }

    // Çok basit DER okuyucu (X.509 / PKCS#8 sarmalayıcılarını soymak için)
    private static func derRead(_ b: [UInt8], _ i: Int) -> (tag: UInt8, start: Int, len: Int)? {
        if i + 2 > b.count { return nil }
        let tag = b[i]
        var l = Int(b[i + 1])
        var p = i + 2
        if l & 0x80 != 0 {
            let n = l & 0x7F
            if n == 0 || n > 4 || p + n > b.count { return nil }
            l = 0
            for k in 0..<n {
                l = (l << 8) | Int(b[p + k])
            }
            p += n
        }
        if p + l > b.count { return nil }
        return (tag, p, l)
    }

    private static func unwrapSPKI(_ b: [UInt8]) -> [UInt8]? {
        guard let root = derRead(b, 0), root.tag == 0x30 else { return nil }
        guard let alg = derRead(b, root.start), alg.tag == 0x30 else { return nil }
        guard let bit = derRead(b, alg.start + alg.len), bit.tag == 0x03, bit.len > 1 else { return nil }
        return Array(b[(bit.start + 1)..<(bit.start + bit.len)])
    }

    private static func unwrapPKCS8(_ b: [UInt8]) -> [UInt8]? {
        guard let root = derRead(b, 0), root.tag == 0x30 else { return nil }
        guard let ver = derRead(b, root.start), ver.tag == 0x02 else { return nil }
        guard let alg = derRead(b, ver.start + ver.len), alg.tag == 0x30 else { return nil }
        guard let oct = derRead(b, alg.start + alg.len), oct.tag == 0x04 else { return nil }
        return Array(b[oct.start..<(oct.start + oct.len)])
    }

    static func importKey(_ pem: String, wantPrivate: Bool) throws -> SecKey {
        guard let lab = HXPem.label(pem), let raw = HXPem.der(pem) else {
            throw HXFail("PEM okunamadı. -----BEGIN ...----- ve -----END ...----- satırlarıyla birlikte yapıştır.")
        }
        var der = raw
        var isPriv = false
        switch lab {
        case "RSA PRIVATE KEY":
            isPriv = true
        case "RSA PUBLIC KEY":
            isPriv = false
        case "PUBLIC KEY":
            guard let inner = unwrapSPKI(raw) else { throw HXFail("Açık anahtar çözülemedi (RSA değil olabilir).") }
            der = inner
        case "PRIVATE KEY":
            guard let inner = unwrapPKCS8(raw) else { throw HXFail("Gizli anahtar çözülemedi (RSA değil olabilir).") }
            der = inner
            isPriv = true
        case "ENCRYPTED PRIVATE KEY":
            throw HXFail("Anahtar parola korumalı. Önce parolasını kaldırman gerekir.")
        default:
            throw HXFail("Desteklenmeyen tür: \(lab). RSA anahtarı bekleniyor.")
        }
        if wantPrivate && !isPriv { throw HXFail("Bu bir açık anahtar. Çözmek için gizli anahtar gerekir.") }
        if !wantPrivate && isPriv { throw HXFail("Bu bir gizli anahtar. Şifrelemek için açık anahtar gerekir.") }
        let attrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: isPriv ? kSecAttrKeyClassPrivate : kSecAttrKeyClassPublic
        ]
        var err: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(Data(der) as CFData, attrs as CFDictionary, &err) else {
            throw HXFail("Anahtar geçersiz veya RSA değil.")
        }
        return key
    }

    static func encryptOAEP(_ plain: [UInt8], pub: SecKey) throws -> [UInt8] {
        let alg = SecKeyAlgorithm.rsaEncryptionOAEPSHA256
        if !SecKeyIsAlgorithmSupported(pub, .encrypt, alg) { throw HXFail("Bu anahtar OAEP şifrelemeyi desteklemiyor.") }
        let maxLen = SecKeyGetBlockSize(pub) - 66
        if plain.count > maxLen {
            throw HXFail("Metin çok uzun (en fazla \(maxLen) bayt). Hibrit modunu kullan.")
        }
        var err: Unmanaged<CFError>?
        guard let ct = SecKeyCreateEncryptedData(pub, alg, Data(plain) as CFData, &err) else {
            throw HXFail("RSA şifreleme başarısız.")
        }
        return [UInt8](ct as Data)
    }

    static func decryptOAEP(_ cipher: [UInt8], priv: SecKey) throws -> [UInt8] {
        let alg = SecKeyAlgorithm.rsaEncryptionOAEPSHA256
        if !SecKeyIsAlgorithmSupported(priv, .decrypt, alg) { throw HXFail("Bu anahtar OAEP çözmeyi desteklemiyor.") }
        var err: Unmanaged<CFError>?
        guard let pt = SecKeyCreateDecryptedData(priv, alg, Data(cipher) as CFData, &err) else {
            throw HXFail("Çözülemedi: yanlış anahtar veya veri bozuk.")
        }
        return [UInt8](pt as Data)
    }

    static func encryptText(_ text: String, pub: SecKey) throws -> String {
        let ct = try encryptOAEP(Array(text.utf8), pub: pub)
        return Data(ct).base64EncodedString()
    }

    static func decryptText(_ text: String, priv: SecKey) throws -> String {
        guard let raw = HXEnc.anyBytes(text) else { throw HXFail("Şifreli metin Base64 veya Hex olmalı.") }
        let pt = try decryptOAEP(raw, priv: priv)
        if let s = String(bytes: pt, encoding: .utf8) { return s }
        return "(UTF-8 değil) HEX: " + HXEnc.hex(pt)
    }

    /// Hibrit: rastgele AES-256-GCM anahtarı RSA-OAEP ile sarılır. Çıktı: RSA bloğu + GCM verisi
    static func hybridEncrypt(_ text: String, pub: SecKey) throws -> String {
        let keyBytes = HXCrypto.randomBytes(32)
        let sealed = try AES.GCM.seal(Data(text.utf8), using: SymmetricKey(data: Data(keyBytes)))
        guard let c = sealed.combined else { throw HXFail("Şifreleme başarısız.") }
        let wrapped = try encryptOAEP(keyBytes, pub: pub)
        return Data(wrapped + [UInt8](c)).base64EncodedString()
    }

    static func hybridDecrypt(_ text: String, priv: SecKey) throws -> String {
        guard let raw = HXEnc.anyBytes(text) else { throw HXFail("Şifreli metin Base64 veya Hex olmalı.") }
        let block = SecKeyGetBlockSize(priv)
        if raw.count <= block { throw HXFail("Veri çok kısa. Bu hibrit biçimde değil olabilir.") }
        let keyBytes = try decryptOAEP(Array(raw[0..<block]), priv: priv)
        let box = try AES.GCM.SealedBox(combined: Data(Array(raw[block...])))
        let p = try AES.GCM.open(box, using: SymmetricKey(data: Data(keyBytes)))
        let plain = [UInt8](p)
        if let s = String(bytes: plain, encoding: .utf8) { return s }
        return "(UTF-8 değil) HEX: " + HXEnc.hex(plain)
    }
}

// MARK: - Üretim

enum HashGenerator {
    private static func hexString<S: Sequence>(_ s: S) -> String where S.Element == UInt8 {
        s.map { String(format: "%02x", $0) }.joined()
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for b in data {
            crc ^= UInt32(b)
            for _ in 0..<8 {
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : (crc >> 1)
            }
        }
        return ~crc
    }

    private static func adler32(_ data: Data) -> UInt32 {
        var a: UInt32 = 1, b: UInt32 = 0
        for byte in data {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        return (b << 16) | a
    }

    private static func sha224(_ data: Data) -> [UInt8] {
        var d = [UInt8](repeating: 0, count: Int(CC_SHA224_DIGEST_LENGTH))
        data.withUnsafeBytes { buf in
            _ = CC_SHA224(buf.baseAddress, CC_LONG(data.count), &d)
        }
        return d
    }

    private static func md4(_ data: Data) -> [UInt8] {
        var d = [UInt8](repeating: 0, count: 16)
        data.withUnsafeBytes { buf in
            _ = CC_MD4(buf.baseAddress, CC_LONG(data.count), &d)
        }
        return d
    }

    private static func md5(_ data: Data) -> [UInt8] { Array(Insecure.MD5.hash(data: data)) }
    private static func sha1(_ data: Data) -> [UInt8] { Array(Insecure.SHA1.hash(data: data)) }
    private static func sha256(_ data: Data) -> [UInt8] { Array(SHA256.hash(data: data)) }

    /// HMAC (anahtarlı mesaj doğrulama kodu). CommonCrypto üzerinden MD5/SHA1/SHA256/SHA512 destekler.
    private static func hmac(_ algo: CCHmacAlgorithm, _ digestLen: Int, key: Data, data: Data) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: digestLen)
        key.withUnsafeBytes { kBuf in
            data.withUnsafeBytes { dBuf in
                CCHmac(algo, kBuf.baseAddress, key.count, dBuf.baseAddress, data.count, &out)
            }
        }
        return out
    }

    static func hmacAll(_ text: String, key: String) -> [(name: String, value: String)] {
        guard !key.isEmpty else { return [] }
        let data = Data(text.utf8)
        let k = Data(key.utf8)
        let sha256Mac = hmac(CCHmacAlgorithm(kCCHmacAlgSHA256), Int(CC_SHA256_DIGEST_LENGTH), key: k, data: data)
        return [
            ("HMAC-MD5", hexString(hmac(CCHmacAlgorithm(kCCHmacAlgMD5), Int(CC_MD5_DIGEST_LENGTH), key: k, data: data))),
            ("HMAC-SHA1", hexString(hmac(CCHmacAlgorithm(kCCHmacAlgSHA1), Int(CC_SHA1_DIGEST_LENGTH), key: k, data: data))),
            ("HMAC-SHA256", hexString(sha256Mac)),
            ("HMAC-SHA256 (Base64)", Data(sha256Mac).base64EncodedString()),
            ("HMAC-SHA512", hexString(hmac(CCHmacAlgorithm(kCCHmacAlgSHA512), Int(CC_SHA512_DIGEST_LENGTH), key: k, data: data)))
        ]
    }

    static func all(_ text: String) -> [(name: String, value: String)] {
        let data = Data(text.utf8)
        let sha1Bytes = sha1(data)
        let sha256Bytes = sha256(data)
        var utf16le: [UInt8] = []
        for u in text.utf16 {
            utf16le.append(UInt8(u & 0xFF))
            utf16le.append(UInt8(u >> 8))
        }
        return [
            ("CRC32", String(format: "%08x", crc32(data))),
            ("Adler-32", String(format: "%08x", adler32(data))),
            ("MD4", hexString(md4(data))),
            ("NTLM", hexString(md4(Data(utf16le)))),
            ("MD5", hexString(md5(data))),
            ("MD5 (Base64)", Data(md5(data)).base64EncodedString()),
            ("Double MD5", hexString(md5(Data(hexString(md5(data)).utf8)))),
            ("SHA-1", hexString(sha1Bytes)),
            ("SHA-1 (Base64)", Data(sha1Bytes).base64EncodedString()),
            ("Double SHA-1", hexString(sha1(Data(sha1Bytes)))),
            ("MySQL 5.x", "*" + hexString(sha1(Data(sha1Bytes))).uppercased()),
            ("SHA-224", hexString(sha224(data))),
            ("SHA-256", hexString(sha256Bytes)),
            ("SHA-256 (Base64)", Data(sha256Bytes).base64EncodedString()),
            ("Double SHA-256 (Bitcoin)", hexString(sha256(Data(sha256Bytes)))),
            ("SHA-384", hexString(SHA384.hash(data: data))),
            ("SHA-512", hexString(SHA512.hash(data: data))),
            ("SHA-512 (Base64)", Data(SHA512.hash(data: data)).base64EncodedString())
        ]
    }
}

// MARK: - Ortak arayüz parçaları

private struct HXTextBox: UIViewRepresentable {
    @Binding var text: String

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.delegate = context.coordinator
        context.coordinator.view = v
        v.backgroundColor = UIColor.gray.withAlphaComponent(0.18)
        v.textColor = UIColor.white
        v.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        v.autocapitalizationType = .none
        v.autocorrectionType = .no
        v.smartQuotesType = .no
        v.smartDashesType = .no
        v.keyboardAppearance = .dark
        v.layer.cornerRadius = 10
        v.textContainerInset = UIEdgeInsets(top: 10, left: 6, bottom: 10, right: 6)
        let bar = UIToolbar()
        bar.sizeToFit()
        bar.items = [
            UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
            UIBarButtonItem(barButtonSystemItem: .done, target: context.coordinator,
                            action: #selector(Coordinator.done))
        ]
        v.inputAccessoryView = bar
        return v
    }

    func updateUIView(_ v: UITextView, context: Context) {
        if v.text != text { v.text = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: HXTextBox
        weak var view: UITextView?
        init(_ p: HXTextBox) { parent = p }
        func textViewDidChange(_ tv: UITextView) { parent.text = tv.text }
        @objc func done() { view?.resignFirstResponder() }
    }
}

private struct HXLabel: View {
    let text: String
    var body: some View {
        Text(text).font(.caption).foregroundColor(.gray)
    }
}

private struct HXOutBox: View {
    let title: String
    let text: String
    let accent: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.caption.bold()).foregroundColor(accent)
                Spacer()
                Button {
                    UIPasteboard.general.string = text
                    Haptics.light()
                } label: {
                    Text("Kopyala").font(.caption)
                }
            }
            Text(text)
                .font(.system(.footnote, design: .monospaced))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.gray.opacity(0.18))
                .cornerRadius(10)
        }
    }
}

private func hxButton(_ title: String, _ accent: Color, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title)
            .font(.subheadline.bold())
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(accent)
            .cornerRadius(10)
    }
}

// MARK: - Şifre (AES / ChaCha) ekranı

private struct HXCipherView: View {
    let accent: Color
    @State private var dir = 0
    @State private var algo: HXAlgo = .gcm256
    @State private var hexKey = false
    @State private var keyText = ""
    @State private var input = ""
    @State private var output = ""
    @State private var error = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Picker("", selection: $dir) {
                    Text("Şifrele").tag(0)
                    Text("Çöz").tag(1)
                }.pickerStyle(.segmented)

                HStack {
                    Text("Algoritma").foregroundColor(.gray)
                    Spacer()
                    Picker("", selection: $algo) {
                        ForEach(HXAlgo.allCases, id: \.self) { a in
                            Text(a.rawValue).tag(a)
                        }
                    }
                    .pickerStyle(.menu)
                    .accentColor(accent)
                }
                HXLabel(text: algo.note)

                Toggle("Anahtar hex girilecek (\(algo.keySize * 2) karakter)", isOn: $hexKey)
                    .font(.footnote)
                    .toggleStyle(SwitchToggleStyle(tint: accent))

                HStack(spacing: 8) {
                    TextField(hexKey ? "Hex anahtar" : "Parola", text: $keyText)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .padding(10)
                        .background(Color.gray.opacity(0.18))
                        .cornerRadius(10)
                    Button {
                        keyText = randomKey()
                        Haptics.light()
                    } label: {
                        Text("Rastgele").font(.caption.bold()).foregroundColor(accent)
                    }
                }

                HXLabel(text: dir == 0 ? "Şifrelenecek metin" : "Şifreli metin (Base64 veya Hex)")
                HXTextBox(text: $input).frame(height: 110)

                hxButton(dir == 0 ? "Şifrele" : "Çöz", accent) { run() }

                if !error.isEmpty {
                    Text(error).font(.footnote).foregroundColor(.red)
                }
                if !output.isEmpty {
                    HXOutBox(title: dir == 0 ? "Şifreli çıktı (Base64)" : "Çözülen metin", text: output, accent: accent)
                    Button {
                        input = output
                        output = ""
                        dir = dir == 0 ? 1 : 0
                    } label: {
                        Text("Çıktıyı girdiye taşı ve yön değiştir").font(.caption).foregroundColor(accent)
                    }
                }
                HXLabel(text: "Parola modunda anahtar PBKDF2-SHA256 (100.000 tur) ile türetilir, rastgele tuz çıktının başına eklenir. Her şey cihazda yapılır.")
            }
            .padding(.bottom, 20)
        }
    }

    private func randomKey() -> String {
        if hexKey {
            return HXEnc.hex(HXCrypto.randomBytes(algo.keySize))
        }
        let chars = Array("abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        var s = ""
        for _ in 0..<20 {
            s.append(chars.randomElement() ?? "x")
        }
        return s
    }

    private func run() {
        error = ""
        output = ""
        do {
            if dir == 0 {
                output = try HXCipher.encrypt(input, algo: algo, keyText: keyText, hex: hexKey)
            } else {
                output = try HXCipher.decrypt(input, algo: algo, keyText: keyText, hex: hexKey)
            }
            Haptics.light()
        } catch let e as HXFail {
            error = e.message
        } catch {
            self.error = dir == 0 ? "Şifreleme başarısız." : "Çözülemedi: parola/anahtar veya algoritma yanlış olabilir."
        }
    }
}

// MARK: - RSA ekranı

private struct HXRSAView: View {
    let accent: Color
    @State private var sub = 0
    @State private var sizeIdx = 1
    @State private var variant = 0
    @State private var busy = false
    @State private var pubPEM = ""
    @State private var privPEM = ""
    @State private var fp = ""
    @State private var input = ""
    @State private var output = ""
    @State private var error = ""
    private let sizes = [1024, 2048, 3072, 4096]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Picker("", selection: $sub) {
                    Text("Anahtar üret").tag(0)
                    Text("Şifrele").tag(1)
                    Text("Çöz").tag(2)
                }.pickerStyle(.segmented)

                if sub == 0 {
                    genSection
                } else if sub == 1 {
                    encSection
                } else {
                    decSection
                }

                if !error.isEmpty {
                    Text(error).font(.footnote).foregroundColor(.red)
                }
            }
            .padding(.bottom, 20)
        }
    }

    private var genSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HXLabel(text: "Anahtar boyutu (bit). 2048 ve üstü önerilir; 4096 birkaç saniye sürebilir.")
            Picker("", selection: $sizeIdx) {
                ForEach(0..<4, id: \.self) { i in
                    Text("\(sizes[i])").tag(i)
                }
            }.pickerStyle(.segmented)
            hxButton(busy ? "Üretiliyor…" : "RSA anahtar çifti üret", accent) {
                if !busy { generate() }
            }
            if !pubPEM.isEmpty {
                HXOutBox(title: "Açık anahtar (paylaşılabilir)", text: pubPEM, accent: accent)
                HXOutBox(title: "Gizli anahtar (KİMSEYLE PAYLAŞMA)", text: privPEM, accent: accent)
                HXLabel(text: "Parmak izi (SHA-256): " + fp)
                HXLabel(text: "Anahtarlar Şifrele ve Çöz sekmelerine otomatik yazıldı. Gizli anahtar cihazından hiçbir yere gönderilmez; uygulamayı kapatınca kaybolur, o yüzden kopyalayıp sakla.")
            }
        }
    }

    private var encSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $variant) {
                Text("RSA-OAEP (kısa)").tag(0)
                Text("Hibrit RSA+AES").tag(1)
            }.pickerStyle(.segmented)
            HXLabel(text: variant == 0
                    ? "Doğrudan RSA-OAEP (SHA-256). Kısa metin içindir (2048 bitte en fazla 190 bayt)."
                    : "Rastgele AES-256-GCM anahtarı RSA ile sarılır. Uzun metin için uygun.")
            HXLabel(text: "Açık anahtar (PEM)")
            HXTextBox(text: $pubPEM).frame(height: 110)
            HXLabel(text: "Şifrelenecek metin")
            HXTextBox(text: $input).frame(height: 90)
            hxButton("Şifrele", accent) { runEncrypt() }
            if !output.isEmpty {
                HXOutBox(title: "Şifreli çıktı (Base64)", text: output, accent: accent)
            }
        }
    }

    private var decSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $variant) {
                Text("RSA-OAEP (kısa)").tag(0)
                Text("Hibrit RSA+AES").tag(1)
            }.pickerStyle(.segmented)
            HXLabel(text: "Gizli anahtar (PEM)")
            HXTextBox(text: $privPEM).frame(height: 110)
            HXLabel(text: "Şifreli metin (Base64 veya Hex)")
            HXTextBox(text: $input).frame(height: 90)
            hxButton("Çöz", accent) { runDecrypt() }
            if !output.isEmpty {
                HXOutBox(title: "Çözülen metin", text: output, accent: accent)
            }
        }
    }

    private func generate() {
        busy = true
        error = ""
        let bits = sizes[sizeIdx]
        DispatchQueue.global(qos: .userInitiated).async {
            let pair = HXRSA.generate(bits: bits)
            DispatchQueue.main.async {
                busy = false
                if let p = pair {
                    pubPEM = p.pub
                    privPEM = p.priv
                    fp = p.fingerprint
                    Haptics.light()
                } else {
                    error = "Anahtar üretilemedi."
                }
            }
        }
    }

    private func runEncrypt() {
        error = ""
        output = ""
        do {
            let key = try HXRSA.importKey(pubPEM, wantPrivate: false)
            if variant == 0 {
                output = try HXRSA.encryptText(input, pub: key)
            } else {
                output = try HXRSA.hybridEncrypt(input, pub: key)
            }
            Haptics.light()
        } catch let e as HXFail {
            error = e.message
        } catch {
            self.error = "Şifreleme başarısız."
        }
    }

    private func runDecrypt() {
        error = ""
        output = ""
        do {
            let key = try HXRSA.importKey(privPEM, wantPrivate: true)
            if variant == 0 {
                output = try HXRSA.decryptText(input, priv: key)
            } else {
                output = try HXRSA.hybridDecrypt(input, priv: key)
            }
            Haptics.light()
        } catch let e as HXFail {
            error = e.message
        } catch {
            self.error = "Çözülemedi: yanlış anahtar, yanlış biçim (kısa/hibrit) veya bozuk veri."
        }
    }
}

// MARK: - Kodlama ekranı

private struct HXEncodeView: View {
    let accent: Color
    @State private var codec: HXCodec = .base64
    @State private var dir = 0
    @State private var shift = 0
    @State private var input = ""
    @State private var output = ""
    @State private var error = ""
    @State private var autos: [HXAutoItem] = []
    @State private var autoRan = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Picker("", selection: $dir) {
                    Text("Kodla").tag(0)
                    Text("Çöz").tag(1)
                }.pickerStyle(.segmented)

                HStack {
                    Text("Yöntem").foregroundColor(.gray)
                    Spacer()
                    Picker("", selection: $codec) {
                        ForEach(HXCodec.allCases, id: \.self) { c in
                            Text(c.rawValue).tag(c)
                        }
                    }
                    .pickerStyle(.menu)
                    .accentColor(accent)
                }

                if codec == .caesar {
                    Stepper(shift == 0 && dir == 1 ? "Kaydırma: hepsi (1-25)" : "Kaydırma: \(shift)",
                            value: $shift, in: 0...25)
                        .font(.footnote)
                    HXLabel(text: "Çözerken 0 bırakırsan 25 kaydırmanın hepsi listelenir.")
                }

                HXLabel(text: "Metin")
                HXTextBox(text: $input).frame(height: 110)

                hxButton(dir == 0 ? "Kodla" : "Çöz", accent) { run() }
                if !error.isEmpty {
                    Text(error).font(.footnote).foregroundColor(.red)
                }
                if !output.isEmpty {
                    HXOutBox(title: "Sonuç", text: output, accent: accent)
                }

                Divider().background(Color.gray)
                HXLabel(text: "Hangi kodlama olduğunu bilmiyorsan: yukarıdaki metni otomatik olarak Base64, Base32, Hex, ikili, URL, Mors, ROT13 ve benzerleriyle (2 kademeye kadar) dener.")
                hxButton("Otomatik çöz (tahmin)", accent) {
                    autos = HXEnc.autoDecode(input)
                    autoRan = true
                    Haptics.light()
                }
                if autoRan && autos.isEmpty {
                    Text("Çözülebilen bir kodlama bulunamadı.").font(.footnote).foregroundColor(.gray)
                }
                ForEach(autos) { item in
                    HXOutBox(title: item.name, text: item.value, accent: accent)
                }
            }
            .padding(.bottom, 20)
        }
    }

    private func run() {
        error = ""
        output = ""
        if input.isEmpty {
            error = "Metin boş."
            return
        }
        if let res = HXEnc.apply(codec, encode: dir == 0, input, shift: shift) {
            output = res
            Haptics.light()
        } else {
            error = "Bu metin \(codec.rawValue) olarak çözülemedi."
        }
    }
}

// MARK: - Ana görünüm

struct HXHashView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var mode = 0
    @State private var input = ""
    @State private var candidate = ""
    @State private var hmacKey = ""

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 10) {
            Picker("", selection: $mode) {
                Text("Analiz").tag(0)
                Text("Oluştur").tag(1)
                Text("Şifre").tag(2)
                Text("RSA").tag(3)
                Text("Kodlama").tag(4)
            }.pickerStyle(.segmented)

            if mode <= 1 {
                HStack(spacing: 8) {
                    TextField(mode == 0 ? "Hash, anahtar veya şifreli veri yapıştır" : "Hash'lenecek metin", text: $input)
                        .autocapitalization(.none).disableAutocorrection(true)
                        .padding(10).background(Color.gray.opacity(0.18)).cornerRadius(10)
                    if !input.isEmpty {
                        Button { input = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.gray) }
                    }
                    Button { if let s = UIPasteboard.general.string { input = s; Haptics.light() } } label: {
                        Image(systemName: "doc.on.clipboard")
                    }
                }
                if mode == 1 {
                    HStack(spacing: 8) {
                        TextField("HMAC anahtarı (opsiyonel)", text: $hmacKey)
                            .autocapitalization(.none).disableAutocorrection(true)
                            .padding(10).background(Color.gray.opacity(0.18)).cornerRadius(10)
                        if !hmacKey.isEmpty {
                            Button { hmacKey = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.gray) }
                        }
                    }
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if mode == 0 { analysis(accent) } else { generate(accent) }
                    }
                    .padding(.bottom, 20)
                }
            } else if mode == 2 {
                HXCipherView(accent: accent)
            } else if mode == 3 {
                HXRSAView(accent: accent)
            } else {
                HXEncodeView(accent: accent)
            }
        }
    }

    @ViewBuilder private func analysis(_ accent: Color) -> some View {
        if input.contains("-----BEGIN") {
            ATCard(title: "Anahtar / sertifika analizi", accent: accent) {
                ForEach(HXPem.describe(input)) { row in
                    ATRow(key: row.key, value: row.value)
                }
            }
        } else if let a = HashAnalyzer.analyze(input) {
            ATCard(title: "Genel analiz", accent: accent) {
                ATRow(key: "Uzunluk", value: "\(a.length) karakter")
                ATRow(key: "Karakter seti", value: a.charset)
                ATRow(key: "Entropi", value: String(format: "%.2f bit/karakter", a.entropy))
                if let b = a.bits { ATRow(key: "Özet boyutu", value: "\(b) bit") }
                ATRow(key: "Tuz (salt) izi", value: a.salted ? "Var / olası" : "Yok görünüyor")
            }
            ATCard(title: "Tahmin edilen türler (\(a.matches.count))", accent: accent) {
                if a.matches.isEmpty {
                    Text("Bilinen bir formatla eşleşmedi. Düz metin, şifreli veri veya özel format olabilir.")
                        .font(.footnote).foregroundColor(.gray)
                }
                ForEach(a.matches) { m in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(m.rule.name).font(.subheadline.bold())
                            Spacer()
                            Text("%\(m.confidence)").font(.subheadline.bold()).foregroundColor(accent)
                        }
                        if m.rule.strength >= 0 {
                            Text("\(HashAnalyzer.stars(m.rule.strength)) \(HashAnalyzer.strengthLabel(m.rule.strength))").font(.caption)
                        }
                        Text("Kullanım: \(m.rule.usage)").font(.caption).foregroundColor(.gray)
                        if !m.rule.note.isEmpty { Text(m.rule.note).font(.caption).foregroundColor(.gray) }
                    }
                    .padding(.vertical, 2)
                }
            }
            if a.matches.contains(where: { $0.rule.name == "JWT Token" }) {
                ATCard(title: "JWT içeriği (imza doğrulanmadı)", accent: accent) {
                    ForEach(HXJWT.decode(input)) { row in
                        ATRow(key: row.key, value: row.value)
                    }
                }
            }
            let hints = HXCipherHint.hints(input, hashMatched: !a.matches.isEmpty)
            if !hints.isEmpty {
                ATCard(title: "Şifreli veri tahmini", accent: accent) {
                    ForEach(hints, id: \.self) { h in
                        Text(h).font(.footnote)
                    }
                }
            }
            ATCard(title: "Doğrulama", accent: accent) {
                TextField("Bu hash'in kaynağı olduğunu düşündüğün metin", text: $candidate)
                    .autocapitalization(.none).disableAutocorrection(true)
                    .padding(10).background(Color.gray.opacity(0.18)).cornerRadius(10)
                if !candidate.isEmpty {
                    let target = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    let list = HashGenerator.all(candidate)
                    let hit = list.filter { $0.value.lowercased() == target }
                    if hit.isEmpty {
                        Text("Eşleşme yok (\(list.count) algoritma denendi)").font(.footnote).foregroundColor(.gray)
                    } else {
                        ForEach(hit, id: \.name) { h in
                            Label("Eşleşti: \(h.name)", systemImage: "checkmark.seal.fill").foregroundColor(.green)
                        }
                    }
                }
            }
        } else {
            Text("Bir hash, JWT, PEM anahtarı (-----BEGIN ...) ya da şifreli veri (Base64 / Hex) yapıştır. \(HashRules.all.count) hash/format türü arasından tahmin eder, şifreli veriler için AES / RSA ipuçları verir.\n\nAnaliz tamamen cihazda yapılır, hiçbir yere gönderilmez.")
                .font(.caption).foregroundColor(.gray).padding(.top, 20)
        }
    }

    @ViewBuilder private func generate(_ accent: Color) -> some View {
        if input.isEmpty {
            Text("Bir metin yaz, \(HashGenerator.all("x").count) farklı hash anında üretilir (NTLM, MD4 dahil). İsteğe bağlı bir HMAC anahtarı da girebilirsin. Satıra dokununca kopyalanır.")
                .font(.caption).foregroundColor(.gray).padding(.top, 20)
        } else {
            if let p = HashAnalyzer.passwordStrength(input) {
                ATCard(title: "Parola gücü tahmini", accent: accent) {
                    HStack {
                        Text(p.label).font(.subheadline.bold()).foregroundColor(
                            p.bits < 36 ? .red : (p.bits < 60 ? .orange : .green))
                        Spacer()
                        Text(String(format: "%.0f bit entropi", p.bits)).font(.caption).foregroundColor(.gray)
                    }
                    ForEach(p.guesses, id: \.0) { g in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(g.0).font(.caption2).foregroundColor(.gray)
                            Text("≈ \(g.1)").font(.caption.bold())
                        }.padding(.top, 2)
                    }
                    Text("Kaba tahmindir; parolanın bir sözlükte olup olmadığını hesaba katmaz.")
                        .font(.caption2).foregroundColor(.gray).padding(.top, 2)
                }
            }
            ATCard(title: "Sonuçlar", accent: accent) {
                ForEach(HashGenerator.all(input), id: \.name) { item in
                    ATRow(key: item.name, value: item.value)
                }
            }
            if !hmacKey.isEmpty {
                ATCard(title: "HMAC (anahtarlı)", accent: accent) {
                    ForEach(HashGenerator.hmacAll(input, key: hmacKey), id: \.name) { item in
                        ATRow(key: item.name, value: item.value)
                    }
                }
            }
        }
    }
}
