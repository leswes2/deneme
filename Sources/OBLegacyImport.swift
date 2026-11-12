import Foundation

private func obLegacyDir() -> URL {
    FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DarkNotes", isDirectory: true)
}

/// Eski DarkNotes klasöründeki .md dosya sayısı
func obLegacyCount() -> Int {
    let list = (try? FileManager.default.contentsOfDirectory(at: obLegacyDir(), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
    return list.filter { $0.pathExtension.lowercased() == "md" }.count
}

/// Eski notları açık kasaya kopyalar. Aynı adlı not varsa atlar (tekrar basınca çoğalmaz).
/// Eski sabit/çöp bilgisi de taşınır. Eski dosyalar silinmez.
func obImportLegacy(into store: OBVaultStore) -> (imported: Int, skipped: Int) {
    let dir = obLegacyDir()
    let list = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
    var metas = [String: NXMeta]()
    if let d = try? Data(contentsOf: dir.appendingPathComponent(".meta.json")),
       let m = try? JSONDecoder().decode([String: NXMeta].self, from: d) { metas = m }

    var imported = 0, skipped = 0
    for u in list where u.pathExtension.lowercased() == "md" {
        let raw = u.deletingPathExtension().lastPathComponent
        let name = OBVaultStore.clean(raw)
        if name.isEmpty { continue }
        if store.noteExists(name) { skipped += 1; continue }
        let text = (try? String(contentsOf: u, encoding: .utf8)) ?? ""
        let real = store.createNote(name, body: text)
        if let m = metas[raw] {
            if m.pinned && !m.trashed { store.togglePin(real) }
            if m.trashed { store.trash(real) }
        }
        imported += 1
    }
    return (imported, skipped)
}
