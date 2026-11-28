// Keyboard/KeyboardLayouts.swift
import UIKit

// MARK: - Sayfalar

enum KeyPage: Equatable {
    case letters   // harf sayfası
    case numbers   // 123 sayfası
    case symbols   // #+= sayfası
}

// MARK: - Tuş eylemleri

enum KeyAction: Equatable {
    case letter(String)        // harf; shift ile Türkçe büyük harfe döner
    case symbol(String)        // rakam ve işaret; shift'ten etkilenmez
    case shift
    case delete
    case switchPage(KeyPage)
    case nextKeyboard
    case emoji                 // kendi emoji panelimizi açar
    case space
    case returnKey
}

// MARK: - Tuş tanımı

struct KeyDef {
    let action: KeyAction
    /// Yazıda görünen ad. Shift, silme ve küre için yedek metindir;
    /// simgeyi tuş çizim dosyası eyleme bakarak çizer.
    let title: String
    /// Satır içindeki göreli genişlik.
    let width: CGFloat
    /// true ise koyu "özel tuş" rengiyle çizilir.
    let isSpecial: Bool

    /// Türkçe kurallarıyla büyütür: i -> İ, ı -> I.
    static func turkishUppercase(_ text: String) -> String {
        text.uppercased(with: Locale(identifier: "tr_TR"))
    }

    /// Tuşun üstünde görünecek yazı.
    func displayTitle(shifted: Bool) -> String {
        if case .letter = action, shifted {
            return KeyDef.turkishUppercase(title)
        }
        return title
    }

    /// Tuşa basınca metne eklenecek yazı. Harf veya işaret değilse nil.
    func typedText(shifted: Bool) -> String? {
        switch action {
        case .letter, .symbol:
            return displayTitle(shifted: shifted)
        default:
            return nil
        }
    }
}

// MARK: - Satır

struct KeyRow {
    let keys: [KeyDef]
    /// Satırın iki yanındaki boşluk (tuş genişliği biriminde).
    let inset: CGFloat

    /// Her satır kendi toplamına göre tüm genişliği doldurur.
    /// Harf sayfasında satırlar 12'ye, sayı sayfalarında 10'a tamamlanır.
    var totalUnits: CGFloat {
        keys.reduce(0) { $0 + $1.width } + inset * 2
    }
}

// MARK: - Yerleşimler

enum KeyboardLayouts {

    /// Sayfanın 4 satırını (alt sıra dahil) döndürür.
    static func rows(for page: KeyPage) -> [KeyRow] {
        switch page {
        case .letters: return lettersRows
        case .numbers: return numbersRows
        case .symbols: return symbolsRows
        }
    }

    // MARK: Harf sayfası (Türkçe Q)

    private static let lettersRows: [KeyRow] = [
        KeyRow(keys: chars("qwertyuıopğü", letter: true), inset: 0),
        KeyRow(keys: chars("asdfghjklşi", letter: true), inset: 0.5),
        KeyRow(
            keys: [special(.shift, "⇧", 1.5)]
                + chars("zxcvbnmöç", letter: true)
                + [special(.delete, "⌫", 1.5)],
            inset: 0
        ),
        bottomRow(pageKeyTitle: "123", target: .numbers)
    ]

    // MARK: 123 sayfası

    private static let numbersRows: [KeyRow] = [
        KeyRow(keys: chars("1234567890", letter: false), inset: 0),
        KeyRow(keys: chars("-/:;()₺&@\"", letter: false), inset: 0),
        KeyRow(
            keys: [special(.switchPage(.symbols), "#+=", 1.5)]
                + chars(".,?!'", letter: false, width: 1.4)
                + [special(.delete, "⌫", 1.5)],
            inset: 0
        ),
        bottomRow(pageKeyTitle: "ABC", target: .letters)
    ]

    // MARK: #+= sayfası

    private static let symbolsRows: [KeyRow] = [
        KeyRow(keys: chars("[]{}#%^*+=", letter: false), inset: 0),
        KeyRow(keys: chars("_\\|~<>€£¥•", letter: false), inset: 0),
        KeyRow(
            keys: [special(.switchPage(.numbers), "123", 1.5)]
                + chars(".,?!'", letter: false, width: 1.4)
                + [special(.delete, "⌫", 1.5)],
            inset: 0
        ),
        bottomRow(pageKeyTitle: "ABC", target: .letters)
    ]

    // MARK: Alt sıra

    /// 123/ABC, emoji, boşluk ("TR ES"), return.
    private static func bottomRow(pageKeyTitle: String, target: KeyPage) -> KeyRow {
        KeyRow(
            keys: [
                special(.switchPage(target), pageKeyTitle, 1.5),
                special(.emoji, "😀", 1.2),
                KeyDef(action: .space, title: "TR ES", width: 5.0, isSpecial: false),
                special(.returnKey, "return", 2)
            ],
            inset: 0
        )
    }

    // MARK: Yardımcılar

    private static func chars(_ text: String, letter: Bool, width: CGFloat = 1) -> [KeyDef] {
        text.map { character in
            let s = String(character)
            return KeyDef(
                action: letter ? .letter(s) : .symbol(s),
                title: s,
                width: width,
                isSpecial: false
            )
        }
    }

    private static func special(_ action: KeyAction, _ title: String, _ width: CGFloat) -> KeyDef {
        KeyDef(action: action, title: title, width: width, isSpecial: true)
    }
}
