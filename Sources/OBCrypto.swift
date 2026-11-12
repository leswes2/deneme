import Foundation
import CryptoKit
import CommonCrypto

enum OBCryptoError: Error { case kdf, badData }

enum OBCrypto {
    static let iterations = 200_000

    static func randomBytes(_ n: Int) -> Data {
        var b = [UInt8](repeating: 0, count: n)
        _ = SecRandomCopyBytes(kSecRandomDefault, n, &b)
        return Data(b)
    }

    /// PBKDF2-HMAC-SHA256 -> 256 bit anahtar
    static func deriveKey(password: String, salt: Data, iterations: Int = OBCrypto.iterations) throws -> SymmetricKey {
        var out = [UInt8](repeating: 0, count: 32)
        let pwLen = password.utf8.count
        let status: Int32 = salt.withUnsafeBytes { (sp: UnsafeRawBufferPointer) -> Int32 in
            let saltPtr = sp.bindMemory(to: UInt8.self).baseAddress
            return CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, pwLen,
                                        saltPtr, salt.count,
                                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                        UInt32(iterations), &out, 32)
        }
        guard status == Int32(kCCSuccess) else { throw OBCryptoError.kdf }
        return SymmetricKey(data: Data(out))
    }

    static func seal(_ d: Data, key: SymmetricKey) throws -> Data {
        guard let c = try AES.GCM.seal(d, using: key).combined else { throw OBCryptoError.badData }
        return c
    }

    static func open(_ d: Data, key: SymmetricKey) throws -> Data {
        try AES.GCM.open(try AES.GCM.SealedBox(combined: d), using: key)
    }

    /// Dosya adını gizlemek için anahtarlı özet (diskte görünen ad)
    static func nameTag(_ path: String, key: SymmetricKey) -> String {
        HMAC<SHA256>.authenticationCode(for: Data(path.utf8), using: key)
            .map { String(format: "%02x", $0) }.joined()
    }

    /// [2 bayt ad uzunluğu][ad][içerik] -> AES-GCM
    static func pack(path: String, content: Data, key: SymmetricKey) throws -> Data {
        let nm = Data(path.utf8)
        guard nm.count < 65_536 else { throw OBCryptoError.badData }
        var plain = Data([UInt8(nm.count >> 8), UInt8(nm.count & 255)])
        plain.append(nm)
        plain.append(content)
        return try seal(plain, key: key)
    }

    static func unpack(_ blob: Data, key: SymmetricKey) throws -> (String, Data) {
        let plain = try open(blob, key: key)
        guard plain.count >= 2 else { throw OBCryptoError.badData }
        let s = plain.startIndex
        let n = Int(plain[s]) << 8 | Int(plain[s + 1])
        guard plain.count >= 2 + n else { throw OBCryptoError.badData }
        let nameData = plain.subdata(in: (s + 2)..<(s + 2 + n))
        let content = plain.subdata(in: (s + 2 + n)..<plain.endIndex)
        return (String(decoding: nameData, as: UTF8.self), content)
    }
}
