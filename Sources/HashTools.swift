import SwiftUI
import CryptoKit
import CommonCrypto

// MARK: - Kurallar (48 hash / format türü)

struct HashRule: Identifiable {
    let id = UUID()
    let name: String
    let pattern: String   // girdinin TAMAMIYLA eşleşmesi gereken regex
    let weight: Int       // yaygınlık ağırlığı (1-100)
    let strength: Int     // parola saklama olarak direnç 0-5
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
        r("Argon2", #"^\$argon2(id|i|d)\$.+"#, 100, 5, "Modern parola saklama", "Bellek-yoğun, en güncel öneri."),
        r("scrypt", #"^\$(scrypt|7)\$.+"#, 100, 5, "Parola saklama / kripto", "Bellek-yoğun."),
        r("PBKDF2 (passlib)", #"^\$pbkdf2-sha(1|256|512)\$\d+\$.+"#, 100, 4, "Parola saklama", "Tur sayısına bağlı."),
        r("Django PBKDF2", #"^pbkdf2_sha(1|256)\$\d+\$[^$]+\$[A-Za-z0-9+/=]+$"#, 100, 4, "Django parola", ""),
        r("phpass (WordPress/phpBB)", #"^\$[PH]\$[./0-9A-Za-z]{31}$"#, 100, 3, "WordPress, phpBB, Joomla eski", "Tuzlu, MD5 tabanlı turlu."),
        r("Drupal 7", #"^\$S\$[./0-9A-Za-z]{52}$"#, 100, 3, "Drupal 7", "SHA-512 tabanlı turlu."),
        r("MySQL 5.x", #"^\*[A-Fa-f0-9]{40}$"#, 100, 1, "MySQL parola", "sha1(sha1(x)), tuzsuz."),
        r("PostgreSQL MD5", #"^md5[a-f0-9]{32}$"#, 90, 1, "PostgreSQL", "md5(parola + kullanıcı)."),
        r("MSSQL 2005", #"^0x0100[A-Fa-f0-9]{48}$"#, 100, 1, "MS SQL Server 2005", "Tuzlu SHA-1."),
        r("Oracle 11g", #"^S:[A-Fa-f0-9]{60}$"#, 100, 1, "Oracle 11g", "Tuzlu SHA-1."),
        r("LDAP SSHA", #"^\{SSHA\}[A-Za-z0-9+/]{27,}={0,2}$"#, 100, 2, "LDAP", "Tuzlu SHA-1 (base64)."),
        r("LDAP SHA", #"^\{SHA\}[A-Za-z0-9+/]{27}=$"#, 100, 1, "LDAP", "Tuzsuz SHA-1 (base64)."),
        r("JWT Token", #"^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]*$"#, 95, 0, "Oturum belirteci", "Hash değil, imzalı token. Header/payload base64'tür."),
        r("Unix DES Crypt", #"^[./0-9A-Za-z]{13}$"#, 30, 0, "Çok eski Unix parola", "8 karakter sınırı, kırık."),
        r("MD5:salt (Joomla/vBulletin)", #"^[a-f0-9]{32}:[A-Za-z0-9]{1,32}$"#, 70, 1, "Eski forum/CMS", "md5(parola+salt)."),
        r("MD5 (Base64)", #"^[A-Za-z0-9+/]{22}==$"#, 50, 1, "MD5'in base64 hali", ""),
        r("SHA-256 (Base64)", #"^[A-Za-z0-9+/]{43}=$"#, 50, 2, "SHA-256'nın base64 hali", "")
    ]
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

        let salted = s.hasPrefix("$") || s.contains(":") || s.hasPrefix("{SSHA}")
            || s.hasPrefix("pbkdf2_") || s.hasPrefix("0x0100") || s.hasPrefix("S:")

        return HashAnalysis(length: s.count, charset: charset, entropy: e,
                            bits: isHex ? s.count * 4 : nil, salted: salted, matches: matches)
    }

    static func strengthLabel(_ s: Int) -> String {
        switch s {
        case 0: return "Çok kırık / anında çözülür"
        case 1: return "Zayıf: GPU ile saniyeler-dakikalar"
        case 2: return "Orta-zayıf: hızlı algoritma, parola için uygun değil"
        case 3: return "Orta: turlu ve tuzlu"
        case 4: return "Güçlü: yavaş KDF"
        default: return "Çok güçlü: modern yavaş / bellek-yoğun KDF"
        }
    }

    static func stars(_ s: Int) -> String {
        String(repeating: "★", count: s) + String(repeating: "☆", count: 5 - s)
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

    private static func md5(_ data: Data) -> [UInt8] { Array(Insecure.MD5.hash(data: data)) }
    private static func sha1(_ data: Data) -> [UInt8] { Array(Insecure.SHA1.hash(data: data)) }
    private static func sha256(_ data: Data) -> [UInt8] { Array(SHA256.hash(data: data)) }

    static func all(_ text: String) -> [(name: String, value: String)] {
        let data = Data(text.utf8)
        let sha1Bytes = sha1(data)
        let sha256Bytes = sha256(data)
        return [
            ("CRC32", String(format: "%08x", crc32(data))),
            ("Adler-32", String(format: "%08x", adler32(data))),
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
            ("SHA-512", hexString(SHA512.hash(data: data)))
        ]
    }
}

// MARK: - Görünüm

struct HXHashView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var mode = 0
    @State private var input = ""
    @State private var candidate = ""

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 10) {
            Picker("", selection: $mode) {
                Text("Analiz / Tahmin").tag(0)
                Text("Oluştur").tag(1)
            }.pickerStyle(.segmented)

            HStack(spacing: 8) {
                TextField(mode == 0 ? "Hash'i yapıştır" : "Hash'lenecek metin", text: $input)
                    .textInputAutocapitalization(.never).disableAutocorrection(true)
                    .padding(10).background(Color.gray.opacity(0.18)).cornerRadius(10)
                if !input.isEmpty {
                    Button { input = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.gray) }
                }
                Button { if let s = UIPasteboard.general.string { input = s; Haptics.light() } } label: {
                    Image(systemName: "doc.on.clipboard")
                }
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if mode == 0 { analysis(accent) } else { generate(accent) }
                }
            }
        }
    }

    @ViewBuilder private func analysis(_ accent: Color) -> some View {
        if let a = HashAnalyzer.analyze(input) {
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
                        Text("\(HashAnalyzer.stars(m.rule.strength)) \(HashAnalyzer.strengthLabel(m.rule.strength))").font(.caption)
                        Text("Kullanım: \(m.rule.usage)").font(.caption).foregroundColor(.gray)
                        if !m.rule.note.isEmpty { Text(m.rule.note).font(.caption).foregroundColor(.gray) }
                    }
                    .padding(.vertical, 2)
                }
            }
            ATCard(title: "Doğrulama", accent: accent) {
                TextField("Bu hash'in kaynağı olduğunu düşündüğün metin", text: $candidate)
                    .textInputAutocapitalization(.never).disableAutocorrection(true)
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
            Text("Bir hash yapıştır. 48 hash/format türü arasından tahmin eder.\n\nAnaliz tamamen cihazda yapılır, hiçbir yere gönderilmez.")
                .font(.caption).foregroundColor(.gray).padding(.top, 20)
        }
    }

    @ViewBuilder private func generate(_ accent: Color) -> some View {
        if input.isEmpty {
            Text("Bir metin yaz, 15 farklı hash anında üretilir. Satıra dokununca kopyalanır.")
                .font(.caption).foregroundColor(.gray).padding(.top, 20)
        } else {
            ATCard(title: "Sonuçlar", accent: accent) {
                ForEach(HashGenerator.all(input), id: \.name) { item in
                    ATRow(key: item.name, value: item.value)
                }
            }
        }
    }
}
