// Sources/HXCrackCekirdek.swift
import Foundation
import CryptoKit
import CommonCrypto

// MARK: - Desteklenen hash türleri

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

struct HKValidation {
    let normalizedHash: String   // karşılaştırma için hazır hâl (küçük harf hex, ya da *BÜYÜK40 mysql5x için)
    let candidates: [HKAlgo]
}

// MARK: - Motor

enum HKCrackEngine {

    // Girilen hash'i doğrular; desteklenmiyorsa nil döner.
    static func validate(_ rawInput: String) -> HKValidation? {
        let s = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }

        if s.hasPrefix("*") {
            let rest = String(s.dropFirst())
            if rest.count == 40, rest.range(of: "^[A-Fa-f0-9]{40}$", options: .regularExpression) != nil {
                return HKValidation(normalizedHash: "*" + rest.uppercased(), candidates: [.mysql5x])
            }
            return nil
        }

        guard s.range(of: "^[A-Fa-f0-9]+$", options: .regularExpression) != nil else { return nil }
        let lower = s.lowercased()

        switch s.count {
        case 8:   return HKValidation(normalizedHash: lower, candidates: [.crc32, .adler32])
        case 32:  return HKValidation(normalizedHash: lower, candidates: [.md5, .md4, .ntlm, .doubleMD5])
        case 40:  return HKValidation(normalizedHash: lower, candidates: [.sha1, .doubleSHA1])
        case 56:  return HKValidation(normalizedHash: lower, candidates: [.sha224])
        case 64:  return HKValidation(normalizedHash: lower, candidates: [.sha256, .doubleSHA256])
        case 96:  return HKValidation(normalizedHash: lower, candidates: [.sha384])
        case 128: return HKValidation(normalizedHash: lower, candidates: [.sha512])
        default:  return nil
        }
    }

    // Tek bir kelimeyi verilen algoritmayla hash'ler.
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

    // Bir hash bulunan kelimeyle eşleşiyor mu?
    static func matches(_ algo: HKAlgo, word: String, target: String) -> Bool {
        let h = hash(algo, word)
        return algo == .mysql5x ? (h == target) : (h.lowercased() == target)
    }

    // MARK: Yardımcı hash hesaplamaları

    private static func hexStr<S: Sequence>(_ s: S) -> String where S.Element == UInt8 {
        s.map { String(format: "%02x", $0) }.joined()
    }

    private static func sha224Bytes(_ data: Data) -> [UInt8] {
        var d = [UInt8](repeating: 0, count: Int(CC_SHA224_DIGEST_LENGTH))
        data.withUnsafeBytes { buf in
            _ = CC_SHA224(buf.baseAddress, CC_LONG(data.count), &d)
        }
        return d
    }

    private static func md4Bytes(_ data: Data) -> [UInt8] {
        var d = [UInt8](repeating: 0, count: 16)
        data.withUnsafeBytes { buf in
            _ = CC_MD4(buf.baseAddress, CC_LONG(data.count), &d)
        }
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

// MARK: - Eşzamanlı kırma görevi

final class HKCrackJob {
    private var cancelled = false
    private let lock = NSLock()

    func cancel() {
        lock.lock(); cancelled = true; lock.unlock()
    }

    private func isCancelled() -> Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }

    /// speed: 1-5. onProgress yaklaşık deneme sayısını bildirir (denenen kelimeleri listelemez).
    /// onFinish: bulunan kelime (yoksa nil), bulunan algoritma (yoksa nil), toplam kelime sayısı.
    func start(target: String,
               candidates: [HKAlgo],
               words: [String],
               speed: Int,
               onProgress: @escaping (Int) -> Void,
               onFinish: @escaping (String?, HKAlgo?, Int) -> Void) {
        cancelled = false
        let total = words.count
        guard total > 0 else {
            onFinish(nil, nil, 0)
            return
        }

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

        let resultLock = NSLock()
        var foundWord: String?
        var foundAlgo: HKAlgo?

        let progressLock = NSLock()
        var triedTotal = 0

        let group = DispatchGroup()

        for chunk in chunks {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                defer { group.leave() }
                guard let self = self else { return }
                var localCount = 0
                for word in chunk {
                    if self.isCancelled() { return }
                    resultLock.lock()
                    let already = foundWord != nil
                    resultLock.unlock()
                    if already { return }

                    for algo in candidates {
                        if HKCrackEngine.matches(algo, word: word, target: target) {
                            resultLock.lock()
                            if foundWord == nil {
                                foundWord = word
                                foundAlgo = algo
                            }
                            resultLock.unlock()
                            self.cancel()
                            break
                        }
                    }

                    localCount += 1
                    if localCount % 200 == 0 {
                        progressLock.lock()
                        triedTotal += 200
                        let snapshot = triedTotal
                        progressLock.unlock()
                        onProgress(snapshot)
                    }
                }
            }
        }

        group.notify(queue: .main) {
            onFinish(foundWord, foundAlgo, total)
        }
    }
}
