// Shared/SharedStores.swift
import Foundation

// MARK: - Ortak dosya yardımcısı

/// Ortak klasörde JSON dosyası okur/yazar. Klasör yoksa hepsi sessizce başarısız olur.
enum SharedFiles {

    static func url(for fileName: String) -> URL? {
        AppGroup.containerURL?.appendingPathComponent(fileName)
    }

    static func load<T: Decodable>(_ type: T.Type, from fileName: String) -> T? {
        guard let fileURL = url(for: fileName),
              let data = try? Data(contentsOf: fileURL) else {
            return nil
        }
        return try? JSONDecoder().decode(type, from: data)
    }

    @discardableResult
    static func save<T: Encodable>(_ value: T, to fileName: String) -> Bool {
        guard let fileURL = url(for: fileName) else { return false }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(value) else { return false }
        do {
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Not defteri

struct NoteItem: Codable, Identifiable, Equatable {
    var id: UUID
    var text: String
    var date: Date

    init(id: UUID = UUID(), text: String, date: Date = Date()) {
        self.id = id
        self.text = text
        self.date = date
    }
}

enum NotesStore {
    static let fileName = "notes.json"

    static func load() -> [NoteItem] {
        SharedFiles.load([NoteItem].self, from: fileName) ?? []
    }

    @discardableResult
    static func save(_ items: [NoteItem]) -> Bool {
        SharedFiles.save(items, to: fileName)
    }

    /// Yeni notu başa ekler. Boş metni eklemez.
    @discardableResult
    static func add(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        var items = load()
        items.insert(NoteItem(text: trimmed), at: 0)
        return save(items)
    }

    @discardableResult
    static func update(id: UUID, text: String) -> Bool {
        var items = load()
        guard let index = items.firstIndex(where: { $0.id == id }) else { return false }
        items[index].text = text
        items[index].date = Date()
        return save(items)
    }

    @discardableResult
    static func delete(id: UUID) -> Bool {
        var items = load()
        items.removeAll { $0.id == id }
        return save(items)
    }
}

// MARK: - Pano geçmişi

struct ClipItem: Codable, Identifiable, Equatable {
    var id: UUID
    var text: String
    var date: Date
    var isPinned: Bool

    init(id: UUID = UUID(), text: String, date: Date = Date(), isPinned: Bool = false) {
        self.id = id
        self.text = text
        self.date = date
        self.isPinned = isPinned
    }
}

enum ClipboardStore {
    static let fileName = "clipboard.json"
    /// Sabitlenmemiş en fazla kaç kayıt tutulur.
    static let maxUnpinned = 50

    static func load() -> [ClipItem] {
        SharedFiles.load([ClipItem].self, from: fileName) ?? []
    }

    @discardableResult
    static func save(_ items: [ClipItem]) -> Bool {
        SharedFiles.save(items, to: fileName)
    }

    /// Metni başa ekler. Aynı metin varsa eskisini siler, sabit durumunu korur.
    @discardableResult
    static func add(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        var items = load()
        var wasPinned = false
        if let existing = items.firstIndex(where: { $0.text == trimmed }) {
            wasPinned = items[existing].isPinned
            items.remove(at: existing)
        }
        items.insert(ClipItem(text: trimmed, isPinned: wasPinned), at: 0)

        // Sabitlenmemişleri sınırla
        var unpinnedCount = 0
        items = items.filter { item in
            if item.isPinned { return true }
            unpinnedCount += 1
            return unpinnedCount <= maxUnpinned
        }
        return save(items)
    }

    @discardableResult
    static func togglePin(id: UUID) -> Bool {
        var items = load()
        guard let index = items.firstIndex(where: { $0.id == id }) else { return false }
        items[index].isPinned.toggle()
        return save(items)
    }

    @discardableResult
    static func delete(id: UUID) -> Bool {
        var items = load()
        items.removeAll { $0.id == id }
        return save(items)
    }

    /// Sabitlenmemiş kayıtları siler, sabitlenenleri bırakır.
    @discardableResult
    static func clearUnpinned() -> Bool {
        let items = load().filter { $0.isPinned }
        return save(items)
    }
}

// MARK: - Hızlı yazılar

struct QuickText: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var text: String

    init(id: UUID = UUID(), title: String, text: String) {
        self.id = id
        self.title = title
        self.text = text
    }
}

enum QuickTextStore {
    static let fileName = "quicktexts.json"

    static func load() -> [QuickText] {
        SharedFiles.load([QuickText].self, from: fileName) ?? []
    }

    @discardableResult
    static func save(_ items: [QuickText]) -> Bool {
        SharedFiles.save(items, to: fileName)
    }

    @discardableResult
    static func add(title: String, text: String) -> Bool {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, !text.isEmpty else { return false }
        var items = load()
        items.append(QuickText(title: cleanTitle, text: text))
        return save(items)
    }

    @discardableResult
    static func update(id: UUID, title: String, text: String) -> Bool {
        var items = load()
        guard let index = items.firstIndex(where: { $0.id == id }) else { return false }
        items[index].title = title
        items[index].text = text
        return save(items)
    }

    @discardableResult
    static func delete(id: UUID) -> Bool {
        var items = load()
        items.removeAll { $0.id == id }
        return save(items)
    }
}

// MARK: - Sembol çekmecesi

enum SymbolStore {
    static let fileName = "symbols.json"

    /// Kayıt dosyası hiç yokken gösterilen hazır semboller.
    static let defaultSymbols: [String] = [
        "★", "☆", "♥", "♡", "♦", "♣", "♠", "♪", "♫", "☀",
        "☁", "☂", "☾", "✓", "✗", "✔", "✘", "✿", "❀", "❁",
        "→", "←", "↑", "↓", "↔", "⇒", "⇐", "➜", "➤", "▶",
        "◀", "▲", "▼", "●", "○", "◆", "◇", "■", "□", "▪",
        "•", "·", "…", "‰", "°", "©", "®", "™", "§", "¶",
        "†", "‡", "※", "∞", "≈", "≠", "≤", "≥", "±", "×",
        "÷", "√", "∑", "π", "Ω", "µ", "€", "₺", "£", "¥",
        "$", "¢", "«", "»", "‹", "›", "“", "”", "‘", "’",
        "¿", "¡", "½", "¼", "¾", "²", "³", "¹", "☎", "✉",
        "☺", "☹", "✂", "✈", "⚡", "⚑", "☮", "☯", "☠", "♛"
    ]

    /// Dosya yoksa hazır semboller döner. Dosya varsa (boş bile olsa) onu döner.
    static func load() -> [String] {
        SharedFiles.load([String].self, from: fileName) ?? defaultSymbols
    }

    @discardableResult
    static func save(_ symbols: [String]) -> Bool {
        SharedFiles.save(symbols, to: fileName)
    }

    /// Yinelenen sembolü eklemez.
    @discardableResult
    static func add(_ symbol: String) -> Bool {
        let trimmed = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        var symbols = load()
        guard !symbols.contains(trimmed) else { return false }
        symbols.append(trimmed)
        return save(symbols)
    }

    @discardableResult
    static func remove(_ symbol: String) -> Bool {
        var symbols = load()
        symbols.removeAll { $0 == symbol }
        return save(symbols)
    }
}
