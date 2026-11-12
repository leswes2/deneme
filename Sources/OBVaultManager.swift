import Foundation
import CryptoKit

/// Birden çok kasa: oluştur, aç, kilitle, yeniden adlandır, sil, parola değiştir.
final class OBVaultManager: ObservableObject {
    static let shared = OBVaultManager()

    @Published private(set) var vaults: [OBVaultInfo] = []
    @Published private(set) var store: OBVaultStore?
    @Published var message: String?

    private let base: URL
    private var listURL: URL { base.appendingPathComponent("vaults.json") }
    private static let okText = Data("OBVAULT-OK".utf8)
    private let lastKey = "ob.lastVault"

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        base = docs.appendingPathComponent("Vaults", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        if let d = try? Data(contentsOf: listURL),
           let l = try? JSONDecoder().decode([OBVaultInfo].self, from: d) { vaults = l }
        if vaults.isEmpty {
            let v = OBVaultInfo(id: UUID(), name: "Kasam", encrypted: false, salt: nil, verifier: nil, created: Date())
            vaults = [v]
            saveList()
        }
        // Son açık kasa şifresizse otomatik aç
        if let s = UserDefaults.standard.string(forKey: lastKey), let id = UUID(uuidString: s),
           let v = vaults.first(where: { $0.id == id }), !v.encrypted {
            openPlain(v)
        } else if let v = vaults.first(where: { !$0.encrypted }) {
            openPlain(v)
        }
    }

    private func saveList() {
        if let d = try? JSONEncoder().encode(vaults) { try? d.write(to: listURL, options: .atomic) }
    }
    private func folder(_ id: UUID) -> URL { base.appendingPathComponent(id.uuidString, isDirectory: true) }

    var currentID: UUID? { store?.info.id }
    func info(_ id: UUID) -> OBVaultInfo? { vaults.first { $0.id == id } }

    private func openPlain(_ v: OBVaultInfo) {
        store = OBVaultStore(info: v, root: folder(v.id), key: nil)
        UserDefaults.standard.set(v.id.uuidString, forKey: lastKey)
    }

    // MARK: Oluştur
    @MainActor
    func createVault(name: String, password: String?) async -> Bool {
        let n = OBVaultStore.clean(name)
        guard !n.isEmpty else { message = "Kasa adı boş olamaz."; return false }
        var v = OBVaultInfo(id: UUID(), name: n, encrypted: false, salt: nil, verifier: nil, created: Date())
        if let pw = password {
            guard pw.count >= 6 else { message = "Parola en az 6 karakter olmalı."; return false }
            let salt = OBCrypto.randomBytes(16)
            do {
                let key = try await Task.detached { try OBCrypto.deriveKey(password: pw, salt: salt) }.value
                v.encrypted = true
                v.salt = salt
                v.verifier = try OBCrypto.seal(OBVaultManager.okText, key: key)
            } catch {
                message = "Anahtar üretilemedi."; return false
            }
        }
        try? FileManager.default.createDirectory(at: folder(v.id), withIntermediateDirectories: true)
        vaults.append(v)
        saveList()
        return true
    }

    // MARK: Aç / kilitle
    @MainActor
    func open(_ id: UUID, password: String?) async -> Bool {
        guard let v = info(id) else { return false }
        if !v.encrypted { openPlain(v); return true }
        guard let pw = password, let salt = v.salt, let ver = v.verifier else {
            message = "Parola gerekli."; return false
        }
        do {
            let key = try await Task.detached { try OBCrypto.deriveKey(password: pw, salt: salt) }.value
            guard let ok = try? OBCrypto.open(ver, key: key), ok == OBVaultManager.okText else {
                message = "Parola yanlış."; return false
            }
            store = OBVaultStore(info: v, root: folder(v.id), key: key)
            UserDefaults.standard.set(v.id.uuidString, forKey: lastKey)
            return true
        } catch {
            message = "Kasa açılamadı."; return false
        }
    }

    func lock() { store = nil }

    // MARK: Face ID (isteğe bağlı) — türetilmiş anahtar SecureStore'da tutulur
    // Not: sideload'da Keychain yazılamazsa SecureStore UserDefaults'a düşer; bu daha zayıftır.
    private func bioName(_ id: UUID) -> String { "ob.bio." + id.uuidString }

    func hasBiometric(_ id: UUID) -> Bool { SecureStore.get(bioName(id)) != nil }

    @MainActor
    func enableBiometric(_ id: UUID, password: String) async -> Bool {
        guard let v = info(id), v.encrypted, let salt = v.salt, let ver = v.verifier else { return false }
        do {
            let key = try await Task.detached { try OBCrypto.deriveKey(password: password, salt: salt) }.value
            guard (try? OBCrypto.open(ver, key: key)) != nil else { message = "Parola yanlış."; return false }
            let raw = key.withUnsafeBytes { Data($0) }
            SecureStore.set(raw, bioName(id))
            return true
        } catch { return false }
    }

    func disableBiometric(_ id: UUID) { SecureStore.remove(bioName(id)) }

    /// Face ID başarısız olursa false döner; arayüz parola ekranına düşer.
    func openWithBiometric(_ id: UUID, _ done: @escaping (Bool) -> Void) {
        guard let v = info(id), v.encrypted, let raw = SecureStore.get(bioName(id)), raw.count == 32 else { done(false); return }
        Biometrics.authenticate(reason: "\(v.name) kasasını aç") { ok in
            guard ok else { done(false); return }
            let key = SymmetricKey(data: raw)
            guard let ver = v.verifier, (try? OBCrypto.open(ver, key: key)) != nil else { done(false); return }
            self.store = OBVaultStore(info: v, root: self.folder(v.id), key: key)
            UserDefaults.standard.set(v.id.uuidString, forKey: self.lastKey)
            done(true)
        }
    }

    // MARK: Ad değiştir / sil
    func rename(_ id: UUID, to name: String) {
        let n = OBVaultStore.clean(name)
        guard !n.isEmpty, let i = vaults.firstIndex(where: { $0.id == id }) else { return }
        vaults[i].name = n
        saveList()
    }

    func delete(_ id: UUID) {
        if store?.info.id == id { store = nil }
        try? FileManager.default.removeItem(at: folder(id))
        disableBiometric(id)
        vaults.removeAll { $0.id == id }
        if vaults.isEmpty {
            let v = OBVaultInfo(id: UUID(), name: "Kasam", encrypted: false, salt: nil, verifier: nil, created: Date())
            vaults = [v]
            try? FileManager.default.createDirectory(at: folder(v.id), withIntermediateDirectories: true)
        }
        saveList()
    }

    // MARK: Parola değiştir (içerik yeni anahtarla yeniden şifrelenir)
    @MainActor
    func changePassword(_ id: UUID, old: String, new: String) async -> Bool {
        guard let i = vaults.firstIndex(where: { $0.id == id }) else { return false }
        let v = vaults[i]
        guard v.encrypted, let salt = v.salt, let ver = v.verifier else { return false }
        guard new.count >= 6 else { message = "Yeni parola en az 6 karakter olmalı."; return false }
        do {
            let oldKey = try await Task.detached { try OBCrypto.deriveKey(password: old, salt: salt) }.value
            guard (try? OBCrypto.open(ver, key: oldKey)) != nil else { message = "Eski parola yanlış."; return false }
            let newSalt = OBCrypto.randomBytes(16)
            let newKey = try await Task.detached { try OBCrypto.deriveKey(password: new, salt: newSalt) }.value

            let oldStore = OBVaultStore(info: v, root: folder(id), key: oldKey)
            let entries = oldStore.allEntries()
            let oldFiles = oldStore.diskURLs()

            var nv = v
            nv.salt = newSalt
            nv.verifier = try OBCrypto.seal(OBVaultManager.okText, key: newKey)
            let newStore = OBVaultStore(info: nv, root: folder(id), key: newKey)

            // önce yenileri yaz (adları farklı çıkar), hepsi başarılıysa eskileri sil
            for (path, data) in entries {
                guard newStore.write(path, data) else { message = "Parola değişmedi, veriler korundu."; return false }
            }
            for u in oldFiles { try? FileManager.default.removeItem(at: u) }
            vaults[i] = nv
            saveList()
            if hasBiometric(id) { disableBiometric(id) }
            if store?.info.id == id { store = newStore }
            return true
        } catch {
            message = "Parola değiştirilemedi."; return false
        }
    }
}
