// Keyboard/TextTools.swift
import Foundation

// MARK: - Harf çevirme (BÜYÜK / küçük / Başlık)

/// Türkçe kurallarına göre harf çevirme (i → İ, ı → I).
enum CaseMode: CaseIterable {
    case upper
    case lower
    case title

    var title: String {
        switch self {
        case .upper: return "BÜYÜK"
        case .lower: return "küçük"
        case .title: return "Başlık"
        }
    }

    func apply(to text: String) -> String {
        let tr = Locale(identifier: "tr_TR")
        switch self {
        case .upper:
            return text.uppercased(with: tr)
        case .lower:
            return text.lowercased(with: tr)
        case .title:
            var result = ""
            var atWordStart = true
            for character in text {
                let piece = String(character)
                if character.isWhitespace || character.isNewline {
                    result += piece
                    atWordStart = true
                } else if atWordStart {
                    result += piece.uppercased(with: tr)
                    atWordStart = false
                } else {
                    result += piece.lowercased(with: tr)
                }
            }
            return result
        }
    }
}

// MARK: - Süslü yazı

/// Unicode süslü harf stilleri. Sadece A-Z, a-z ve rakamlar çevrilir.
/// Türkçe harfler (ç, ğ, ı, ö, ş, ü ...) ve diğer karakterler olduğu gibi kalır.
enum FancyStyle: CaseIterable {
    case bold
    case italic
    case boldItalic
    case script
    case fraktur
    case doubleStruck
    case monospace
    case circled

    var title: String {
        switch self {
        case .bold: return "Kalın"
        case .italic: return "İtalik"
        case .boldItalic: return "Kalın İtalik"
        case .script: return "El Yazısı"
        case .fraktur: return "Gotik"
        case .doubleStruck: return "Çift Çizgi"
        case .monospace: return "Daktilo"
        case .circled: return "Daire"
        }
    }

    // Büyük harf, küçük harf ve rakam başlangıç noktaları
    private var upperBase: UInt32 {
        switch self {
        case .bold: return 0x1D400
        case .italic: return 0x1D434
        case .boldItalic: return 0x1D468
        case .script: return 0x1D49C
        case .fraktur: return 0x1D504
        case .doubleStruck: return 0x1D538
        case .monospace: return 0x1D670
        case .circled: return 0x24B6
        }
    }

    private var lowerBase: UInt32 {
        switch self {
        case .bold: return 0x1D41A
        case .italic: return 0x1D44E
        case .boldItalic: return 0x1D482
        case .script: return 0x1D4B6
        case .fraktur: return 0x1D51E
        case .doubleStruck: return 0x1D552
        case .monospace: return 0x1D68A
        case .circled: return 0x24D0
        }
    }

    /// Rakam desteği yoksa nil (rakamlar olduğu gibi kalır).
    private var digitBase: UInt32? {
        switch self {
        case .bold: return 0x1D7CE
        case .doubleStruck: return 0x1D7D8
        case .monospace: return 0x1D7F6
        default: return nil
        }
    }

    /// Unicode'da ayrı yerde duran istisna harfler.
    private var exceptions: [Character: UInt32] {
        switch self {
        case .italic:
            return ["h": 0x210E]
        case .script:
            return [
                "B": 0x212C, "E": 0x2130, "F": 0x2131, "H": 0x210B,
                "I": 0x2110, "L": 0x2112, "M": 0x2133, "R": 0x211B,
                "e": 0x212F, "g": 0x210A, "o": 0x2134
            ]
        case .fraktur:
            return ["C": 0x212D, "H": 0x210C, "I": 0x2111, "R": 0x211C, "Z": 0x2128]
        case .doubleStruck:
            return [
                "C": 0x2102, "H": 0x210D, "N": 0x2115, "P": 0x2119,
                "Q": 0x211A, "R": 0x211D, "Z": 0x2124
            ]
        default:
            return [:]
        }
    }

    func apply(to text: String) -> String {
        var result = ""
        for character in text {
            result += convert(character)
        }
        return result
    }

    private func convert(_ character: Character) -> String {
        if let special = exceptions[character], let scalar = Unicode.Scalar(special) {
            return String(Character(scalar))
        }

        // Tek unicode değeri olmayan karakterlere (emoji, birleşik harf vb.) dokunma
        guard character.unicodeScalars.count == 1,
              let value = character.unicodeScalars.first?.value else {
            return String(character)
        }

        var mapped: UInt32?
        switch value {
        case 0x41...0x5A: // A-Z
            mapped = upperBase + (value - 0x41)
        case 0x61...0x7A: // a-z
            mapped = lowerBase + (value - 0x61)
        case 0x30...0x39: // 0-9
            if self == .circled {
                mapped = value == 0x30 ? 0x24EA : 0x2460 + (value - 0x31)
            } else if let base = digitBase {
                mapped = base + (value - 0x30)
            }
        default:
            break
        }

        if let mapped = mapped, let scalar = Unicode.Scalar(mapped) {
            return String(Character(scalar))
        }
        return String(character)
    }
}

// MARK: - Tarih ve saat

enum DateTimeFormat: CaseIterable {
    case date
    case time
    case dateTime
    case longDate

    var title: String {
        switch self {
        case .date: return "Tarih"
        case .time: return "Saat"
        case .dateTime: return "Tarih + Saat"
        case .longDate: return "Uzun tarih"
        }
    }

    private var pattern: String {
        switch self {
        case .date: return "dd.MM.yyyy"
        case .time: return "HH:mm"
        case .dateTime: return "dd.MM.yyyy HH:mm"
        case .longDate: return "d MMMM yyyy EEEE"
        }
    }

    func string(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}
