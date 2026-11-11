import SwiftUI
import Foundation
import Security
import CryptoKit
import LocalAuthentication
import UIKit

// MARK: - Keychain (sideload ortamında yazılamazsa UserDefaults'a düşer; içerik yine hash)
enum SecureStore {
    static let service = "com.dark.tools.lock"
    private static func base(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
    }
    @discardableResult
    static func set(_ data: Data, _ key: String) -> Bool {
        SecItemDelete(base(key) as CFDictionary)
        var q = base(key)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        if SecItemAdd(q as CFDictionary, nil) == errSecSuccess { UserDefaults.standard.removeObject(forKey: "fb." + key); return true }
        UserDefaults.standard.set(data, forKey: "fb." + key)
        return false
    }
    static func get(_ key: String) -> Data? {
        var q = base(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data { return d }
        return UserDefaults.standard.data(forKey: "fb." + key)
    }
    static func remove(_ key: String) {
        SecItemDelete(base(key) as CFDictionary)
        UserDefaults.standard.removeObject(forKey: "fb." + key)
    }
    static func setString(_ s: String, _ key: String) { set(Data(s.utf8), key) }
    static func string(_ key: String) -> String? { get(key).map { String(decoding: $0, as: UTF8.self) } }
}

// MARK: - PIN / kurtarma kodu / bekleme süresi
enum PinStore {
    static let kPinHash = "pin.hash", kPinSalt = "pin.salt", kRecHash = "rec.hash", kRecSalt = "rec.salt"
    static let kFails = "lock.fails", kUntil = "lock.until"

    static func randomBytes(_ n: Int) -> Data {
        var b = [UInt8](repeating: 0, count: n)
        _ = SecRandomCopyBytes(kSecRandomDefault, n, &b)
        return Data(b)
    }
    static func hash(_ secret: String, salt: Data) -> Data {
        var h = Data(SHA256.hash(data: salt + Data(secret.utf8)))
        for _ in 0..<10_000 { h = Data(SHA256.hash(data: h + salt)) }
        return h
    }
    static func equal(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count { diff |= a[a.startIndex + i] ^ b[b.startIndex + i] }
        return diff == 0
    }
    static var isSetup: Bool { SecureStore.get(kPinHash) != nil }

    static func setPin(_ pin: String) {
        let salt = randomBytes(16)
        SecureStore.set(salt, kPinSalt)
        SecureStore.set(hash(pin, salt: salt), kPinHash)
    }
    static func checkPin(_ pin: String) -> Bool {
        guard let h = SecureStore.get(kPinHash), let s = SecureStore.get(kPinSalt) else { return false }
        return equal(hash(pin, salt: s), h)
    }
    /// 12 haneli kod üretir (saklamaz; setRecovery ile saklanır)
    static func newRecoveryCode() -> String {
        var digits = ""
        while digits.count < 12 {
            for b in randomBytes(24) where b < 250 && digits.count < 12 { digits.append(String(b % 10)) }
        }
        return digits
    }
    static func setRecovery(_ code: String) {
        let salt = randomBytes(16)
        SecureStore.set(salt, kRecSalt)
        SecureStore.set(hash(code, salt: salt), kRecHash)
    }
    static func checkRecovery(_ input: String) -> Bool {
        let code = input.filter { $0.isNumber }
        guard code.count == 12, let h = SecureStore.get(kRecHash), let s = SecureStore.get(kRecSalt) else { return false }
        return equal(hash(code, salt: s), h)
    }

    // Artan bekleme: 3 hatadan sonra 30 sn, 5'ten sonra 5 dk (Keychain'de, uygulama kapanınca da korunur)
    static var fails: Int { Int(SecureStore.string(kFails) ?? "") ?? 0 }
    static func registerFailure() {
        let n = fails + 1
        SecureStore.setString(String(n), kFails)
        let secs: Double = n >= 5 ? 300 : (n >= 3 ? 30 : 0)
        if secs > 0 { SecureStore.setString(String(Date().timeIntervalSince1970 + secs), kUntil) }
    }
    static func resetFailures() { SecureStore.remove(kFails); SecureStore.remove(kUntil) }
    static func remaining() -> Int {
        guard let s = SecureStore.string(kUntil), let u = Double(s) else { return 0 }
        return min(300, max(0, Int(ceil(u - Date().timeIntervalSince1970))))
    }
    static func wipe() { for k in [kPinHash, kPinSalt, kRecHash, kRecSalt, kFails, kUntil] { SecureStore.remove(k) } }
}

// MARK: - Face ID / Touch ID (kullanılamazsa sessizce PIN'e düşer)
enum Biometrics {
    static var available: Bool {
        var e: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e)
    }
    static var symbol: String {
        let c = LAContext(); var e: NSError?
        _ = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e)
        switch c.biometryType { case .faceID: return "faceid"; case .touchID: return "touchid"; default: return "lock.open" }
    }
    static func authenticate(reason: String, _ done: @escaping (Bool) -> Void) {
        let c = LAContext(); var e: NSError?
        guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &e) else { done(false); return }
        c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { ok, _ in
            DispatchQueue.main.async { done(ok) }
        }
    }
}

// MARK: - Uygulama kilit durumu
final class AppLock: ObservableObject {
    @Published var isSetup: Bool
    @Published var locked: Bool
    @Published var cover = false
    @Published var sessionID = UUID()
    private(set) var lastActivity = Date()
    private var backgroundedAt: Date?
    private var timer: Timer?

    init() {
        let s = PinStore.isSetup
        isSetup = s
        locked = s
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.idleTick() }
    }
    func touch() { lastActivity = Date() }
    private func idleTick() {
        let idle = Prefs.idleSec
        guard isSetup, !locked, idle > 0 else { return }
        if Date().timeIntervalSince(lastActivity) >= Double(idle) { lockNow() }
    }
    func lockNow() {
        guard isSetup, !locked else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        locked = true
    }
    func unlock() {
        PinStore.resetFailures()
        lastActivity = Date()
        locked = false
        Haptics.success()
    }
    func finishSetup() {
        isSetup = true; locked = false; lastActivity = Date()
        Haptics.success()
    }
    func phaseChanged(_ p: ScenePhase) {
        switch p {
        case .active:
            cover = false
            if let t = backgroundedAt {
                backgroundedAt = nil
                if isSetup && Date().timeIntervalSince(t) >= Double(Prefs.autoLockSec) { lockNow() }
            }
            lastActivity = Date()
        case .inactive:
            if isSetup { cover = true }
        case .background:
            if backgroundedAt == nil { backgroundedAt = Date() }
            if isSetup && Prefs.autoLockSec == 0 { lockNow() }
        @unknown default: break
        }
    }
    /// PIN, kurtarma kodu, ayarlar, geçmiş, API anahtarları ve ekrandaki tarama çıktıları silinir.
    func wipeAll() {
        ScanHistory.shared.clear()
        Console.shared.clear()
        PinStore.wipe()
        for k in KEY_NAMES { UserDefaults.standard.removeObject(forKey: k) }
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        sessionID = UUID(); backgroundedAt = nil
        isSetup = false; locked = false
        Haptics.success()
    }
}
