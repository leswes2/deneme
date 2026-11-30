// Sources/HXCrackCekirdek.swift
import Foundation
import CryptoKit
import CommonCrypto

// MARK: - Düz (saf) hash aileleri

enum HKAlgo: String, CaseIterable, Identifiable {
    case md5 = "MD5"
    case sha1 = "SHA-1"
    case sha224 = "SHA-224"
    case sha256 = "SHA-256"
    case sha384 = "SHA-384"
    case sha512 = "SHA-512"
    case md4 = "MD4"
    case ntlm = "NTLM"
    case crc32 = "CRC32"
    case adler32 = "Adler-32"
    case doubleMD5 = "Double MD5"
    case doubleSHA1 = "Double SHA-1"
    case doubleSHA256 = "Double SHA-256 (Bitcoin)"
    case mysql5x = "MySQL 5.x"

    var id: String { rawValue }
}

enum HKAlgoCompute {

    static func hash(_ algo: HKAlgo, _ word: String) -> String {
        let data = Data(word.utf8)
        switch algo {
        case .md5:
            return hexStr(Array(Insecure.MD5.hash(data: data)))
        case .sha1:
            return hexStr(Array(Insecure.SHA1.hash(data: data)))
        case .sha224:
            return hexStr(sha224Bytes(data))
        case .sha256:
            return hexStr(Array(SHA256.hash(data: data)))
        case .sha384:
            return hexStr(Array(SHA384.hash(data: data)))
        case .sha512:
            return hexStr(Array(SHA512.hash(data: data)))
        case .md4:
            return hexStr(md4Bytes(data))
        case .ntlm:
            return hexStr(md4Bytes(Data(utf16leBytes(word))))
        case .crc32:
            return String(format: "%08x", crc32Val(data))
        case .adler32:
            return String(format: "%08x", adler32Val(data))
        case .doubleMD5:
            let m1 = hexStr(Array(Insecure.MD5.hash(data: data)))
            return hexStr(Array(Insecure.MD5.hash(data: Data(m1.utf8))))
        case .doubleSHA1:
            let s1 = Array(Insecure.SHA1.hash(data: data))
            return hexStr(Array(Insecure.SHA1.hash(data: Data(s1))))
        case .doubleSHA256:
            let s1 = Array(SHA256.hash(data: data))
            return hexStr(Array(SHA256.hash(data: Data(s1))))
        case .mysql5x:
            let s1 = Array(Insecure.SHA1.hash(data: data))
            let s2 = hexStr(Array(Insecure.SHA1.hash(data: Data(s1))))
            return "*" + s2.uppercased()
        }
    }

    /// LDAP {SSHA*}/{SHA}/{MD5} karşılaştırması için ham bayt çıktısı.
    static func rawBytes(_ algo: HKAlgo, _ data: Data) -> [UInt8] {
        switch algo {
        case .md5: return Array(Insecure.MD5.hash(data: data))
        case .sha1: return Array(Insecure.SHA1.hash(data: data))
        case .sha256: return Array(SHA256.hash(data: data))
        case .sha512: return Array(SHA512.hash(data: data))
        default: return []
        }
    }

    static func matches(_ algo: HKAlgo, word: String, target: String) -> Bool {
        let h = hash(algo, word)
        return algo == .mysql5x ? (h == target) : (h.lowercased() == target)
    }

    private static func hexStr<S: Sequence>(_ s: S) -> String where S.Element == UInt8 {
        s.map { String(format: "%02x", $0) }.joined()
    }

    private static func sha224Bytes(_ data: Data) -> [UInt8] {
        var d = [UInt8](repeating: 0, count: Int(CC_SHA224_DIGEST_LENGTH))
        data.withUnsafeBytes { buf in _ = CC_SHA224(buf.baseAddress, CC_LONG(data.count), &d) }
        return d
    }

    private static func md4Bytes(_ data: Data) -> [UInt8] {
        var d = [UInt8](repeating: 0, count: 16)
        data.withUnsafeBytes { buf in _ = CC_MD4(buf.baseAddress, CC_LONG(data.count), &d) }
        return d
    }

    private static func utf16leBytes(_ text: String) -> [UInt8] {
        var out: [UInt8] = []
        for u in text.utf16 {
            out.append(UInt8(u & 0xFF))
            out.append(UInt8(u >> 8))
        }
        return out
    }

    private static func crc32Val(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for b in data {
            crc ^= UInt32(b)
            for _ in 0..<8 {
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : (crc >> 1)
            }
        }
        return ~crc
    }

    private static func adler32Val(_ data: Data) -> UInt32 {
        var a: UInt32 = 1, b: UInt32 = 0
        for byte in data {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        return (b << 16) | a
    }
}

// MARK: - Tespit edilen biçim (saf hash / tuzlu / LDAP / PostgreSQL)

enum HKFormat {
    case plain(target: String, candidates: [HKAlgo])
    case saltedColon(target: String, salt: String, candidates: [HKAlgo])
    case postgresMD5(target: String)
    case ldap(kind: String, algo: HKAlgo, digest: [UInt8], salt: [UInt8])
}

struct HKDetectionResult {
    let label: String
    let format: HKFormat
    let needsExtra: Bool
    let extraPrompt: String?
}

enum HKFormatDetector {

    static func validate(_ rawInput: String) -> HKDetectionResult? {
        let raw = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }

        let ldapPrefixes: [(name: String, digestLen: Int, algo: HKAlgo)] = [
            ("SSHA512", 64, .sha512),
            ("SSHA256", 32, .sha256),
            ("SSHA", 20, .sha1),
            ("SHA", 20, .sha1),
            ("MD5", 16, .md5)
        ]
        for p in ldapPrefixes {
            let marker = "{\(p.name)}"
            if raw.count > marker.count, raw.uppercased().hasPrefix(marker) {
                let body = String(raw.dropFirst(marker.count))
                guard let bytes = b64Decode(body), bytes.count >= p.digestLen else { continue }
                let digest = Array(bytes.prefix(p.digestLen))
                let salt = Array(bytes.dropFirst(p.digestLen))
                let label = salt.isEmpty ? "LDAP {\(p.name)} (tuzsuz)" : "LDAP {\(p.name)} (tuzlu, \(salt.count) bayt tuz)"
                return HKDetectionResult(label: label,
                                          format: .ldap(kind: p.name, algo: p.algo, digest: digest, salt: salt),
                                          needsExtra: false, extraPrompt: nil)
            }
        }

        if raw.lowercased().hasPrefix("md5"), raw.count == 35 {
            let rest = String(raw.dropFirst(3))
            if rest.range(of: "^[A-Fa-f0-9]{32}$", options: .regularExpression) != nil {
                return HKDetectionResult(label: "PostgreSQL MD5",
                                          format: .postgresMD5(target: rest.lowercased()),
                                          needsExtra: true, extraPrompt: "Kullanıcı adı")
            }
        }

        if raw.hasPrefix("*") {
            let rest = String(raw.dropFirst())
            if rest.count == 40, rest.range(of: "^[A-Fa-f0-9]{40}$", options: .regularExpression) != nil {
                return HKDetectionResult(label: "MySQL 5.x",
                                          format: .plain(target: "*" + rest.uppercased(), candidates: [.mysql5x]),
                                          needsExtra: false, extraPrompt: nil)
            }
            return nil
        }

        if raw.contains(":") {
            let parts = raw.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            if parts.count == 2 {
                func candidatesForLen(_ n: Int) -> [HKAlgo]? {
                    switch n {
                    case 32: return [.md5]
                    case 40: return [.sha1]
                    case 64: return [.sha256]
                    case 128: return [.sha512]
                    default: return nil
                    }
                }
                let a = parts[0], b = parts[1]
                let aIsHex = a.range(of: "^[A-Fa-f0-9]+$", options: .regularExpression) != nil
                let bIsHex = b.range(of: "^[A-Fa-f0-9]+$", options: .regularExpression) != nil
                if aIsHex, !b.isEmpty, let cands = candidatesForLen(a.count) {
                    return HKDetectionResult(label: "\(cands[0].rawValue):tuz",
                                              format: .saltedColon(target: a.lowercased(), salt: b, candidates: cands),
                                              needsExtra: false, extraPrompt: nil)
                }
                if bIsHex, !a.isEmpty, let cands = candidatesForLen(b.count) {
                    return HKDetectionResult(label: "\(cands[0].rawValue):tuz",
                                              format: .saltedColon(target: b.lowercased(), salt: a, candidates: cands),
                                              needsExtra: false, extraPrompt: nil)
                }
            }
            return nil
        }

        guard raw.range(of: "^[A-Fa-f0-9]+$", options: .regularExpression) != nil else { return nil }
        let lower = raw.lowercased()
        switch raw.count {
        case 8:
            return HKDetectionResult(label: "CRC32 / Adler-32", format: .plain(target: lower, candidates: [.crc32, .adler32]), needsExtra: false, extraPrompt: nil)
        case 32:
            return HKDetectionResult(label: "MD5 / MD4 / NTLM / Double MD5", format: .plain(target: lower, candidates: [.md5, .md4, .ntlm, .doubleMD5]), needsExtra: false, extraPrompt: nil)
        case 40:
            return HKDetectionResult(label: "SHA-1 / Double SHA-1", format: .plain(target: lower, candidates: [.sha1, .doubleSHA1]), needsExtra: false, extraPrompt: nil)
        case 56:
            return HKDetectionResult(label: "SHA-224", format: .plain(target: lower, candidates: [.sha224]), needsExtra: false, extraPrompt: nil)
        case 64:
            return HKDetectionResult(label: "SHA-256 / Double SHA-256", format: .plain(target: lower, candidates: [.sha256, .doubleSHA256]), needsExtra: false, extraPrompt: nil)
        case 96:
            return HKDetectionResult(label: "SHA-384", format: .plain(target: lower, candidates: [.sha384]), needsExtra: false, extraPrompt: nil)
        case 128:
            return HKDetectionResult(label: "SHA-512", format: .plain(target: lower, candidates: [.sha512]), needsExtra: false, extraPrompt: nil)
        default:
            return nil
        }
    }

    private static func b64Decode(_ s: String) -> [UInt8]? {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        while t.count % 4 != 0 { t += "=" }
        guard let d = Data(base64Encoded: t) else { return nil }
        return [UInt8](d)
    }
}

// MARK: - Bir kelimeyi tespit edilen biçime göre dener

enum HKFormatTester {
    static func attempt(_ format: HKFormat, word: String, extra: String) -> (matched: Bool, info: String) {
        switch format {
        case .plain(let target, let candidates):
            for a in candidates where HKAlgoCompute.matches(a, word: word, target: target) {
                return (true, a.rawValue)
            }
            return (false, "")

        case .saltedColon(let target, let salt, let candidates):
            for a in candidates {
                if HKAlgoCompute.hash(a, word + salt).lowercased() == target {
                    return (true, "\(a.rawValue) (kelime+tuz)")
                }
                if HKAlgoCompute.hash(a, salt + word).lowercased() == target {
                    return (true, "\(a.rawValue) (tuz+kelime)")
                }
            }
            return (false, "")

        case .postgresMD5(let target):
            guard !extra.isEmpty else { return (false, "") }
            let h = HKAlgoCompute.hash(.md5, word + extra).lowercased()
            return h == target ? (true, "PostgreSQL MD5 (kullanıcı: \(extra))") : (false, "")

        case .ldap(let kindName, let algo, let digest, let salt):
            let data = Data(word.utf8) + Data(salt)
            let bytes = HKAlgoCompute.rawBytes(algo, data)
            return bytes == digest ? (true, "LDAP {\(kindName)}") : (false, "")
        }
    }
}

// MARK: - Kural tabanlı mutasyon

enum HKMutation {
    private static let builtinSuffixes = ["1", "12", "123", "1234", "12345", "0", "00", "01", "007",
                                           "!", "!!", "?", "2023", "2024", "2025", "2026"]
    private static let leetMap: [Character: Character] = [
        "a": "4", "A": "4", "e": "3", "E": "3", "i": "1", "I": "1",
        "o": "0", "O": "0", "s": "5", "S": "5"
    ]

    private static func capitalizeFirst(_ s: String) -> String {
        guard let f = s.first else { return s }
        return String(f).uppercased() + s.dropFirst().lowercased()
    }

    private static func leet(_ s: String) -> String { String(s.map { leetMap[$0] ?? $0 }) }

    static func generate(_ base: String, enabled: Bool,
                          customSuffixes: [String] = [], customPrefixes: [String] = []) -> [String] {
        guard !base.isEmpty else { return [] }
        guard enabled else { return [base] }

        var seen = Set<String>()
        var out: [String] = []
        func add(_ s: String) {
            guard !s.isEmpty, !seen.contains(s) else { return }
            seen.insert(s)
            out.append(s)
        }

        let bases = [base, base.lowercased(), base.uppercased(), capitalizeFirst(base)]
        let allSuffixes = builtinSuffixes + customSuffixes
        for b in bases {
            add(b)
            for suf in allSuffixes { add(b + suf) }
            for pre in customPrefixes { add(pre + b) }
        }
        add(String(base.reversed()))
        add(base + base)
        add(leet(base))
        add(leet(capitalizeFirst(base)))
        return out
    }
}

// MARK: - Maske saldırısı (?l ?u ?d ?s ?a)

enum HKMaskGenerator {
    private static let lowers = Array("abcdefghijklmnopqrstuvwxyz")
    private static let uppers = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    private static let digits = Array("0123456789")
    private static let symbols = Array("!@#$%^&*_-.")

    private static func charset(for token: Character) -> [Character]? {
        switch token {
        case "l": return lowers
        case "u": return uppers
        case "d": return digits
        case "s": return symbols
        case "a": return lowers + uppers + digits + symbols
        default: return nil
        }
    }

    static func parse(_ mask: String) -> [[Character]]? {
        var sets: [[Character]] = []
        let chars = Array(mask)
        var i = 0
        while i < chars.count {
            if chars[i] == "?" {
                guard i + 1 < chars.count, let set = charset(for: chars[i + 1]) else { return nil }
                sets.append(set)
                i += 2
            } else {
                sets.append([chars[i]])
                i += 1
            }
        }
        return sets.isEmpty ? nil : sets
    }

    static func estimatedCount(_ mask: String) -> Int? {
        guard let sets = parse(mask) else { return nil }
        var total = 1
        for s in sets {
            if total > 100_000_000 { return total }
            let (r, overflow) = total.multipliedReportingOverflow(by: s.count)
            if overflow { return Int.max }
            total = r
        }
        return total
    }

    /// total cap üstündeyse nil döner (çok büyük, üretilmez).
    static func generate(_ mask: String, cap: Int) -> [String]? {
        guard let sets = parse(mask) else { return nil }
        var total = 1
        for s in sets {
            let (r, overflow) = total.multipliedReportingOverflow(by: s.count)
            if overflow || r > cap { return nil }
            total = r
        }
        guard total > 0 else { return nil }
        var result = [""]
        result.reserveCapacity(total)
        for set in sets {
            var next: [String] = []
            next.reserveCapacity(result.count * set.count)
            for prefix in result {
                for c in set { next.append(prefix + String(c)) }
            }
            result = next
        }
        return result
    }
}

// MARK: - Kombinasyon saldırısı (liste1 + ayraç + liste2)

enum HKCombinationGenerator {
    static func combine(_ listA: [String], _ listB: [String], separator: String, cap: Int) -> [String]? {
        guard !listA.isEmpty, !listB.isEmpty else { return nil }
        let (total, overflow) = listA.count.multipliedReportingOverflow(by: listB.count)
        guard !overflow, total > 0, total <= cap else { return nil }
        var out: [String] = []
        out.reserveCapacity(total)
        for a in listA {
            for b in listB {
                out.append(a + separator + b)
            }
        }
        return out
    }
}

// MARK: - Çoklu hedef (aynı anda birden fazla hash)

struct HKMultiTarget {
    let id: UUID
    let rawLabel: String
    let detection: HKDetectionResult
    let extra: String
}

struct HKMultiMatch {
    let targetId: UUID
    let word: String
    let info: String
}

// MARK: - Eşzamanlı kırma görevi (NSCondition ile gerçek duraklat/devam, çoklu hedef)

final class HKCrackJob {
    private var cancelled = false
    private var paused = false
    private let cond = NSCondition()

    func cancel() {
        cond.lock()
        cancelled = true
        paused = false
        cond.broadcast()
        cond.unlock()
    }

    func pause() {
        cond.lock()
        paused = true
        cond.unlock()
    }

    func resume() {
        cond.lock()
        paused = false
        cond.broadcast()
        cond.unlock()
    }

    private func isCancelled() -> Bool {
        cond.lock(); defer { cond.unlock() }
        return cancelled
    }

    /// Duraklatılmışsa gerçekten uyur (CPU harcamaz), Devam Et / Durdur ile anında uyanır.
    private func waitIfPaused() {
        cond.lock()
        while paused && !cancelled {
            cond.wait()
        }
        cond.unlock()
    }

    func start(words: [String],
               targets: [HKMultiTarget],
               speed: Int,
               onMatch: @escaping (HKMultiMatch) -> Void,
               onProgress: @escaping (Int) -> Void,
               onFinish: @escaping (Int) -> Void) {
        cond.lock(); cancelled = false; paused = false; cond.unlock()
        let total = words.count
        guard total > 0, !targets.isEmpty else { onFinish(0); return }

        let threadOptions = [1, 2, 3, 5, 8]
        let threads = threadOptions[max(0, min(4, speed - 1))]
        let chunkSize = max(1, (total + threads - 1) / threads)

        var chunks: [[String]] = []
        var idx = 0
        while idx < total {
            let end = min(total, idx + chunkSize)
            chunks.append(Array(words[idx..<end]))
            idx = end
        }

        let resolvedLock = NSLock()
        var resolvedIds = Set<UUID>()

        let progressLock = NSLock()
        var triedTotal = 0

        let group = DispatchGroup()
        for chunk in chunks {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                defer { group.leave() }
                guard let self = self else { return }
                var sinceReport = 0

                wordLoop: for word in chunk {
                    self.waitIfPaused()
                    if self.isCancelled() { break wordLoop }

                    resolvedLock.lock()
                    let remaining = targets.filter { !resolvedIds.contains($0.id) }
                    resolvedLock.unlock()
                    if remaining.isEmpty { break wordLoop }

                    for t in remaining {
                        let r = HKFormatTester.attempt(t.detection.format, word: word, extra: t.extra)
                        if r.matched {
                            resolvedLock.lock()
                            let already = resolvedIds.contains(t.id)
                            if !already { resolvedIds.insert(t.id) }
                            resolvedLock.unlock()
                            if !already {
                                onMatch(HKMultiMatch(targetId: t.id, word: word, info: r.info))
                            }
                        }
                    }

                    sinceReport += 1
                    if sinceReport >= 200 {
                        progressLock.lock()
                        triedTotal += sinceReport
                        let snap = triedTotal
                        progressLock.unlock()
                        onProgress(snap)
                        sinceReport = 0
                    }

                    resolvedLock.lock()
                    let allDone = resolvedIds.count == targets.count
                    resolvedLock.unlock()
                    if allDone { self.cancel(); break wordLoop }
                }

                if sinceReport > 0 {
                    progressLock.lock()
                    triedTotal += sinceReport
                    let snap = triedTotal
                    progressLock.unlock()
                    onProgress(snap)
                }
            }
        }
        group.notify(queue: .main) {
            onFinish(total)
        }
    }
}

// MARK: - Sonuç geçmişi

struct HKHistoryEntry: Codable, Identifiable {
    let id: UUID
    let hash: String
    let word: String
    let info: String
    let date: Date
}

enum HKHistory {
    private static let key = "hk_crack_history_v1"
    private static let maxEntries = 50

    static func load() -> [HKHistoryEntry] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([HKHistoryEntry].self, from: data) else { return [] }
        return list
    }

    static func add(hash: String, word: String, info: String) {
        var list = load()
        list.insert(HKHistoryEntry(id: UUID(), hash: hash, word: word, info: info, date: Date()), at: 0)
        if list.count > maxEntries { list = Array(list.prefix(maxEntries)) }
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
