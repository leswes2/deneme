// Sources/XSSHistoryStore.swift
import Foundation

struct XSSHistoryEntry: Identifiable, Codable {
    let id: UUID
    let date: Date
    let target: String
    let vulnerableCount: Int
    let encodedCount: Int
    let partialCount: Int
    let confirmedCount: Int
    let reportText: String

    init(id: UUID = UUID(), date: Date = Date(), target: String, vulnerableCount: Int,
         encodedCount: Int, partialCount: Int, confirmedCount: Int, reportText: String) {
        self.id = id
        self.date = date
        self.target = target
        self.vulnerableCount = vulnerableCount
        self.encodedCount = encodedCount
        self.partialCount = partialCount
        self.confirmedCount = confirmedCount
        self.reportText = reportText
    }
}

/// Tarama geçmişini basit bir JSON dosyasında saklar (Documents/xss_history.json).
/// CoreData kullanılmıyor: tek dosya + Codable, şema migrasyonu gerekmez,
/// Xcode/iOS sürüm değişikliklerinden etkilenmez.
@MainActor
final class XSSHistoryStore: ObservableObject {
    static let shared = XSSHistoryStore()

    @Published private(set) var entries: [XSSHistoryEntry] = []
    private let maxEntries = 50

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("xss_history.json")
    }

    private init() { load() }

    func add(target: String, vulnerableCount: Int, encodedCount: Int, partialCount: Int,
              confirmedCount: Int, reportText: String) {
        let entry = XSSHistoryEntry(target: target, vulnerableCount: vulnerableCount,
                                     encodedCount: encodedCount, partialCount: partialCount,
                                     confirmedCount: confirmedCount, reportText: reportText)
        entries.insert(entry, at: 0)
        if entries.count > maxEntries {
            entries.removeLast(entries.count - maxEntries)
        }
        save()
    }

    func delete(_ entry: XSSHistoryEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func clearAll() {
        entries.removeAll()
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([XSSHistoryEntry].self, from: data) {
            entries = decoded
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
