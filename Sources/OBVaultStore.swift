import Foundation
import CryptoKit

struct OBVaultInfo: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var encrypted: Bool
    var salt: Data?
    var verifier: Data?
    var created: Date
}

struct OBMeta: Codable {
    var pinned: [String] = []
    var trashed: [String] = []
}

// MARK: - Tek kasanın dosya işlemleri
final class OBVaultStore: ObservableObject {
    let info: OBVaultInfo
    let root: URL
    private let key: SymmetricKey?
    let index = OBLinkIndex()

    @Published private(set) var paths: [String] = []   // kök dizindeki .md / .canvas vb.
    @Published private(set) var meta = OBMeta()
    @Published var lastError: String?

    static let metaPath = ".obmeta.json"

    init(info: OBVaultInfo, root: URL, key: SymmetricKey?) {
        self.info = info
        self.root = root
        self.key = key
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        reload()
    }

    // MARK: Düşük seviye
    private func fileURL(_ path: String) -> URL {
        if let key = key { return root.appendingPathComponent(OBCrypto.nameTag(path, key: key) + ".enc") }
        return root.appendingPathComponent(path)
    }

    /// Diskteki tüm kasa dosyaları (yeniden şifreleme / silme için)
    func diskURLs() -> [URL] {
        let list = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [])) ?? []
        if key != nil { return list.filter { $0.pathExtension == "enc" } }
        return list.filter { !$0.hasDirectoryPath }
    }

    func reload() {
        var found = [String]()
        let list = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [])) ?? []
        for u in list {
            if let key = key {
                guard u.pathExtension == "enc", let d = try? Data(contentsOf: u),
                      let (name, _) = try? OBCrypto.unpack(d, key: key) else { continue }
                found.append(name)
            } else {
                if u.hasDirectoryPath { continue }
                found.append(u.lastPathComponent)
            }
        }
        paths = found.filter { !$0.hasPrefix(".") }.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        if let d = read(OBVaultStore.metaPath), let m = try? JSONDecoder().decode(OBMeta.self, from: d) { meta = m } else { meta = OBMeta() }
        rebuildIndex()
    }

    func read(_ path: String) -> Data? {
        guard let d = try? Data(contentsOf: fileURL(path)) else { return nil }
        if let key = key { return (try? OBCrypto.unpack(d, key: key))?.1 }
        return d
    }

    @discardableResult
    func write(_ path: String, _ data: Data) -> Bool {
        do {
            if let key = key {
                try OBCrypto.pack(path: path, content: data, key: key).write(to: fileURL(path), options: .atomic)
            } else {
                try data.write(to: fileURL(path), options: .atomic)
            }
            if !path.hasPrefix("."), !paths.contains(path) {
                paths.append(path)
                paths.sort { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            }
            return true
        } catch {
            lastError = "Dosya kaydedilemedi: \(path)"
            return false
        }
    }

    func delete(_ path: String) {
        try? FileManager.default.removeItem(at: fileURL(path))
        paths.removeAll { $0 == path }
    }

    /// Şifre değiştirirken tüm içerik (meta dahil)
    func allEntries() -> [String: Data] {
        var out: [String: Data] = [:]
        for p in paths { if let d = read(p) { out[p] = d } }
        if let d = read(OBVaultStore.metaPath) { out[OBVaultStore.metaPath] = d }
        return out
    }

    private func saveMeta() {
        if let d = try? JSONEncoder().encode(meta) { write(OBVaultStore.metaPath, d) }
    }

    // MARK: Not işlemleri
    static func clean(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|#^[]")
        var t = s.components(separatedBy: bad).joined(separator: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasPrefix(".") { t.removeFirst() }
        return String(t.prefix(80))
    }

    var noteNames: [String] { paths.filter { $0.hasSuffix(".md") }.map { String($0.dropLast(3)) } }
    var canvasNames: [String] { paths.filter { $0.hasSuffix(".canvas") }.map { String($0.dropLast(7)) } }

    func actualName(_ n: String) -> String? {
        let low = n.lowercased()
        return noteNames.first { $0.lowercased() == low }
    }
    func noteExists(_ n: String) -> Bool { actualName(n) != nil }

    func uniqueName(_ base: String) -> String {
        let c = OBVaultStore.clean(base)
        let b = c.isEmpty ? "Adsız" : c
        var n = b, i = 2
        while noteExists(n) { n = "\(b) \(i)"; i += 1 }
        return n
    }

    func readNote(_ name: String) -> String {
        guard let d = read(name + ".md") else { return "" }
        return String(decoding: d, as: UTF8.self)
    }

    @discardableResult
    func saveNote(_ name: String, _ text: String) -> Bool {
        let ok = write(name + ".md", Data(text.utf8))
        if ok && !meta.trashed.contains(name) { index.update(name: name, text: text) }
        return ok
    }

    /// Yeni not (frontmatter ile). Gerçek adı döner.
    @discardableResult
    func createNote(_ name: String, body: String = "", tags: [String] = []) -> String {
        let n = uniqueName(name)
        let text = OBFrontmatter.build(tags: tags, created: OBFrontmatter.now(), extra: [], body: body)
        saveNote(n, text)
        return n
    }

    /// [[Not Adı]] için: varsa gerçek adı, yoksa oluşturup adını döner.
    func ensureNote(_ name: String) -> String {
        if let a = actualName(name) { return a }
        let clean = OBVaultStore.clean(name)
        return createNote(clean.isEmpty ? name : clean, body: "# \(clean)\n")
    }

    func isPinned(_ n: String) -> Bool { meta.pinned.contains(n) }
    func isTrashed(_ n: String) -> Bool { meta.trashed.contains(n) }

    func togglePin(_ n: String) {
        if let i = meta.pinned.firstIndex(of: n) { meta.pinned.remove(at: i) } else { meta.pinned.append(n) }
        saveMeta()
    }
    func trash(_ n: String) {
        if !meta.trashed.contains(n) { meta.trashed.append(n) }
        meta.pinned.removeAll { $0 == n }
        saveMeta()
        index.remove(name: n)
    }
    func restore(_ n: String) {
        meta.trashed.removeAll { $0 == n }
        saveMeta()
        index.update(name: n, text: readNote(n))
    }
    func permDelete(_ n: String) {
        delete(n + ".md")
        meta.trashed.removeAll { $0 == n }
        meta.pinned.removeAll { $0 == n }
        saveMeta()
        index.remove(name: n)
    }
    func emptyTrash() { for n in meta.trashed { permDelete(n) } }

    /// Yeniden adlandırır, diğer notlardaki [[bağlantıları]] günceller. Başarısızsa nil.
    func renameNote(_ old: String, to new: String) -> String? {
        let n = OBVaultStore.clean(new)
        if n.isEmpty || n == old { return old }
        if noteExists(n) && n.lowercased() != old.lowercased() { return nil }
        guard let data = read(old + ".md") else { return nil }
        guard write(n + ".md", data) else { return nil }
        if n != old { delete(old + ".md") }
        if let i = meta.pinned.firstIndex(of: old) { meta.pinned[i] = n }
        if let i = meta.trashed.firstIndex(of: old) { meta.trashed[i] = n }
        saveMeta()
        for other in noteNames where other != n {
            var t = readNote(other)
            var changed = false
            for (a, b) in [("[[\(old)]]", "[[\(n)]]"), ("[[\(old)|", "[[\(n)|"), ("[[\(old)#", "[[\(n)#")] where t.contains(a) {
                t = t.replacingOccurrences(of: a, with: b); changed = true
            }
            if changed { write(other + ".md", Data(t.utf8)) }
        }
        rebuildIndex()
        return n
    }

    func rebuildIndex() {
        let live = noteNames.filter { !meta.trashed.contains($0) }.map { (name: $0, text: readNote($0)) }
        index.rebuild(notes: live)
    }

    func backlinks(to name: String) -> [String] { index.backlinks(to: name) }
}
