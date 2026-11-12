import SwiftUI
import UIKit
import CryptoKit

struct VXFolder: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var section: String
    var created: Date
    var itemIDs: [UUID]
}

struct VXTrashEntry: Codable, Equatable {
    var id: UUID
    var date: Date
}

struct VXOrgData: Codable {
    var folders: [VXFolder]
    var bin: [VXTrashEntry]
}

/// Klasörler ve çöp kutusu (şifreli, ayrı dosyada)
final class VXOrg: ObservableObject {
    static let shared = VXOrg()

    @Published var folders: [VXFolder] = []
    @Published var bin: [VXTrashEntry] = []

    private var key: SymmetricKey?
    private var readOnly = false
    private let tag: UInt64 = 0xFFFF_FFFF_FFFF_FF03
    private var fileURL: URL { VXPaths.root.appendingPathComponent("org.dat") }
    private var bakURL: URL { VXPaths.root.appendingPathComponent("org.bak") }

    private init() {
        _ = VXStore.shared
        load()
    }

    static func section(_ kind: String) -> String {
        (kind == "image" || kind == "video") ? "media" : "files"
    }

    func load() {
        readOnly = false
        key = VXKey.load(create: false)
        guard let k = key else { return }
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) || fm.fileExists(atPath: bakURL.path) else { return }
        for url in [fileURL, bakURL] {
            if let d = try? Data(contentsOf: url),
               let p = try? VXCrypto.open(d, key: k, tag: tag),
               let o = try? JSONDecoder().decode(VXOrgData.self, from: p) {
                folders = o.folders
                bin = o.bin
                return
            }
        }
        readOnly = true
    }

    private func save() {
        guard !readOnly, let key = key,
              let json = try? JSONEncoder().encode(VXOrgData(folders: folders, bin: bin)),
              let enc = try? VXCrypto.seal(json, key: key, tag: tag) else { return }
        let fm = FileManager.default
        if fm.fileExists(atPath: fileURL.path) {
            try? fm.removeItem(at: bakURL)
            try? fm.copyItem(at: fileURL, to: bakURL)
        }
        try? enc.write(to: fileURL, options: .atomic)
    }

    // MARK: Sorgular
    func isTrashed(_ id: UUID) -> Bool { bin.contains { $0.id == id } }
    func folderOf(_ id: UUID) -> VXFolder? { folders.first { $0.itemIDs.contains(id) } }

    // MARK: Klasörler
    func createFolder(name: String, section: String, items: Set<UUID>) {
        let f = VXFolder(id: UUID(), name: name, section: section, created: Date(), itemIDs: [])
        folders.append(f)
        if items.isEmpty { save() } else { move(items, to: f.id) }
    }

    /// folderID nil ise klasörden çıkarır
    func move(_ ids: Set<UUID>, to folderID: UUID?) {
        for i in folders.indices { folders[i].itemIDs.removeAll { ids.contains($0) } }
        if let fid = folderID, let i = folders.firstIndex(where: { $0.id == fid }) {
            folders[i].itemIDs.append(contentsOf: ids)
        }
        save()
    }

    func rename(_ id: UUID, to name: String) {
        if let i = folders.firstIndex(where: { $0.id == id }) {
            folders[i].name = name
            save()
        }
    }

    /// Klasörü kaldırır, içindeki dosyalar dışarıda kalır
    func removeFolder(_ id: UUID) {
        folders.removeAll { $0.id == id }
        save()
    }

    // MARK: Çöp kutusu
    func moveToTrash(_ ids: Set<UUID>) {
        for id in ids where !isTrashed(id) { bin.append(VXTrashEntry(id: id, date: Date())) }
        save()
        Haptics.success()
    }

    func restore(_ ids: Set<UUID>) {
        bin.removeAll { ids.contains($0.id) }
        save()
    }

    /// Kalıcı silme (geri alınamaz)
    func purge(_ ids: Set<UUID>) {
        VXStore.shared.delete(ids)
        for i in folders.indices { folders[i].itemIDs.removeAll { ids.contains($0) } }
        bin.removeAll { ids.contains($0.id) }
        save()
    }

    func emptyTrash() { purge(Set(bin.map { $0.id })) }
}

// MARK: - Ad soran küçük pencere
enum VXPrompt {
    static func ask(title: String, message: String? = nil, text: String = "", ok: String = "Tamam",
                    _ done: @escaping (String) -> Void) {
        let a = UIAlertController(title: title, message: message, preferredStyle: .alert)
        a.addTextField { f in
            f.text = text
            f.placeholder = "Ad"
            f.autocapitalizationType = .sentences
            f.clearButtonMode = .whileEditing
        }
        a.addAction(UIAlertAction(title: "Vazgeç", style: .cancel))
        a.addAction(UIAlertAction(title: ok, style: .default) { _ in
            let s = (a.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { done(s) }
        })
        top()?.present(a, animated: true)
    }

    private static func top() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var vc = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }
}
