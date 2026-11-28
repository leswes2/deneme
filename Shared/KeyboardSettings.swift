// Shared/KeyboardSettings.swift
import UIKit

// MARK: - Renk

/// Dosyaya yazılabilen renk. Değerler 0...1 arasındadır.
struct RGBAColor: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// Örnek: RGBAColor(hex: 0x00E5FF)
    init(hex: UInt32, alpha: Double = 1) {
        self.red = Double((hex >> 16) & 0xFF) / 255.0
        self.green = Double((hex >> 8) & 0xFF) / 255.0
        self.blue = Double(hex & 0xFF) / 255.0
        self.alpha = alpha
    }

    init(_ color: UIColor) {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        self.red = Double(r)
        self.green = Double(g)
        self.blue = Double(b)
        self.alpha = Double(a)
    }

    var uiColor: UIColor {
        UIColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(alpha))
    }
}

// MARK: - Tema

struct KeyboardTheme: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var isBuiltIn: Bool

    var backgroundColor: RGBAColor
    var keyColor: RGBAColor
    var specialKeyColor: RGBAColor
    var keyTextColor: RGBAColor
    var neonColorA: RGBAColor
    var neonColorB: RGBAColor
}

extension KeyboardTheme {

    static let neonBluePink = KeyboardTheme(
        id: "builtin-neon-mavi-pembe",
        name: "Neon Mavi-Pembe",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0x0B0B14),
        keyColor: RGBAColor(hex: 0x1A1A2E),
        specialKeyColor: RGBAColor(hex: 0x12121F),
        keyTextColor: RGBAColor(hex: 0xFFFFFF),
        neonColorA: RGBAColor(hex: 0x00E5FF),
        neonColorB: RGBAColor(hex: 0xFF2BD6)
    )

    static let night = KeyboardTheme(
        id: "builtin-gece",
        name: "Gece",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0x000000),
        keyColor: RGBAColor(hex: 0x2C2C2E),
        specialKeyColor: RGBAColor(hex: 0x1C1C1E),
        keyTextColor: RGBAColor(hex: 0xFFFFFF),
        neonColorA: RGBAColor(hex: 0x0A84FF),
        neonColorB: RGBAColor(hex: 0x5E5CE6)
    )

    static let matrix = KeyboardTheme(
        id: "builtin-matrix",
        name: "Matrix",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0x020A02),
        keyColor: RGBAColor(hex: 0x0A1F0A),
        specialKeyColor: RGBAColor(hex: 0x061406),
        keyTextColor: RGBAColor(hex: 0x39FF14),
        neonColorA: RGBAColor(hex: 0x39FF14),
        neonColorB: RGBAColor(hex: 0x00FFA3)
    )

    static let light = KeyboardTheme(
        id: "builtin-acik",
        name: "Açık",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0xD1D3D9),
        keyColor: RGBAColor(hex: 0xFFFFFF),
        specialKeyColor: RGBAColor(hex: 0xAEB3BE),
        keyTextColor: RGBAColor(hex: 0x000000),
        neonColorA: RGBAColor(hex: 0x0A84FF),
        neonColorB: RGBAColor(hex: 0xFF2D55)
    )

    static let redBlack = KeyboardTheme(
        id: "builtin-kirmizi-siyah",
        name: "Kırmızı-Siyah",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0x000000),
        keyColor: RGBAColor(hex: 0x120808),
        specialKeyColor: RGBAColor(hex: 0x0A0404),
        keyTextColor: RGBAColor(hex: 0xFFFFFF),
        neonColorA: RGBAColor(hex: 0xFF1F1F),
        neonColorB: RGBAColor(hex: 0x8B0000)
    )

    static let ocean = KeyboardTheme(
        id: "builtin-okyanus",
        name: "Okyanus",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0x03121C),
        keyColor: RGBAColor(hex: 0x0B2A3D),
        specialKeyColor: RGBAColor(hex: 0x071D2B),
        keyTextColor: RGBAColor(hex: 0xE8FBFF),
        neonColorA: RGBAColor(hex: 0x00D1FF),
        neonColorB: RGBAColor(hex: 0x00FFC6)
    )

    static let sunset = KeyboardTheme(
        id: "builtin-gun-batimi",
        name: "Gün Batımı",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0x14080F),
        keyColor: RGBAColor(hex: 0x2A1220),
        specialKeyColor: RGBAColor(hex: 0x1C0A15),
        keyTextColor: RGBAColor(hex: 0xFFFFFF),
        neonColorA: RGBAColor(hex: 0xFF8A00),
        neonColorB: RGBAColor(hex: 0xFF2D75)
    )

    static let purpleNeon = KeyboardTheme(
        id: "builtin-mor-neon",
        name: "Mor Neon",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0x0D0618),
        keyColor: RGBAColor(hex: 0x1E1038),
        specialKeyColor: RGBAColor(hex: 0x150B28),
        keyTextColor: RGBAColor(hex: 0xFFFFFF),
        neonColorA: RGBAColor(hex: 0xB026FF),
        neonColorB: RGBAColor(hex: 0xFF2BD6)
    )

    static let gold = KeyboardTheme(
        id: "builtin-altin",
        name: "Siyah-Altın",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0x000000),
        keyColor: RGBAColor(hex: 0x1A1608),
        specialKeyColor: RGBAColor(hex: 0x100D04),
        keyTextColor: RGBAColor(hex: 0xFFE9A8),
        neonColorA: RGBAColor(hex: 0xFFC400),
        neonColorB: RGBAColor(hex: 0xFF8F00)
    )

    static let ice = KeyboardTheme(
        id: "builtin-buz",
        name: "Buz",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0x0A1220),
        keyColor: RGBAColor(hex: 0x16233A),
        specialKeyColor: RGBAColor(hex: 0x0F1A2E),
        keyTextColor: RGBAColor(hex: 0xFFFFFF),
        neonColorA: RGBAColor(hex: 0xA5F3FF),
        neonColorB: RGBAColor(hex: 0x7AA2FF)
    )

    static let pinkLight = KeyboardTheme(
        id: "builtin-pembe-acik",
        name: "Pembe Açık",
        isBuiltIn: true,
        backgroundColor: RGBAColor(hex: 0xF3D6E0),
        keyColor: RGBAColor(hex: 0xFFFFFF),
        specialKeyColor: RGBAColor(hex: 0xE3B5C6),
        keyTextColor: RGBAColor(hex: 0x2A0A18),
        neonColorA: RGBAColor(hex: 0xFF2D95),
        neonColorB: RGBAColor(hex: 0xB026FF)
    )

    static let builtInThemes: [KeyboardTheme] = [
        neonBluePink, night, matrix, light,
        redBlack, ocean, sunset, purpleNeon, gold, ice, pinkLight
    ]
}

// MARK: - Efekt türü

enum KeyEffect: String, Codable, CaseIterable, Identifiable {
    case glow
    case ripple
    case spark
    case pulse
    case rain
    case burst
    case hearts
    case stars
    case confetti
    case bubbles
    case shine
    case bounce

    var id: String { rawValue }

    var title: String {
        switch self {
        case .glow: return "Parlama"
        case .ripple: return "Dalga"
        case .spark: return "Kıvılcım"
        case .pulse: return "Nabız"
        case .rain: return "Yağmur"
        case .burst: return "Patlama"
        case .hearts: return "Kalp"
        case .stars: return "Yıldız"
        case .confetti: return "Konfeti"
        case .bubbles: return "Baloncuk"
        case .shine: return "Işık Şeridi"
        case .bounce: return "Zıplama"
        }
    }
}

// MARK: - Boşta ışıltı yönü

enum IdleDirection: String, Codable, CaseIterable, Identifiable {
    case leftToRight
    case rightToLeft

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leftToRight: return "Soldan sağa"
        case .rightToLeft: return "Sağdan sola"
        }
    }
}

// MARK: - Ayarlar

struct KeyboardSettings: Codable, Equatable {

    // Tema
    var theme: KeyboardTheme = .neonBluePink
    var customThemes: [KeyboardTheme] = []

    // Neon
    var neonEnabled: Bool = true
    var neonIntensity: Double = 0.7          // 0...1

    // Ölçüler
    var keyCornerRadius: Double = 8          // 0...20
    var keySpacing: Double = 5               // 2...10
    var fontSize: Double = 22                // 14...30
    var keyboardHeight: Double = 250         // 200...340 (puan)

    // Tuşa basınca efekt
    var effectEnabled: Bool = true
    var effectType: KeyEffect = .glow
    var effectDuration: Double = 0.35        // 0.1...1.0 saniye

    // Tuş önizleme balonu
    var previewBubbleEnabled: Bool = true

    // Renk dalgası (neon rengin tuştan tuşa yayılması)
    var colorWaveEnabled: Bool = true

    // Boşta ışıltı (dokunulmazken tuşların üstünden geçen ışık)
    var idleShimmerEnabled: Bool = true
    var idleShimmerDirection: IdleDirection = .leftToRight

    // Titreşim
    var hapticEnabled: Bool = true
    var hapticIntensity: Double = 0.6        // 0...1

    // Ses
    var soundEnabled: Bool = false

    static let standard = KeyboardSettings()

    init() {}

    // MARK: Codable (eski dosya yeni alanlara takılmasın diye)

    enum CodingKeys: String, CodingKey {
        case theme, customThemes
        case neonEnabled, neonIntensity
        case keyCornerRadius, keySpacing, fontSize, keyboardHeight
        case effectEnabled, effectType, effectDuration
        case previewBubbleEnabled
        case colorWaveEnabled
        case idleShimmerEnabled, idleShimmerDirection
        case hapticEnabled, hapticIntensity
        case soundEnabled
    }

    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)

        theme = try c.decodeIfPresent(KeyboardTheme.self, forKey: .theme) ?? theme
        customThemes = try c.decodeIfPresent([KeyboardTheme].self, forKey: .customThemes) ?? customThemes

        neonEnabled = try c.decodeIfPresent(Bool.self, forKey: .neonEnabled) ?? neonEnabled
        neonIntensity = try c.decodeIfPresent(Double.self, forKey: .neonIntensity) ?? neonIntensity

        keyCornerRadius = try c.decodeIfPresent(Double.self, forKey: .keyCornerRadius) ?? keyCornerRadius
        keySpacing = try c.decodeIfPresent(Double.self, forKey: .keySpacing) ?? keySpacing
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? fontSize
        keyboardHeight = try c.decodeIfPresent(Double.self, forKey: .keyboardHeight) ?? keyboardHeight

        effectEnabled = try c.decodeIfPresent(Bool.self, forKey: .effectEnabled) ?? effectEnabled
        effectType = try c.decodeIfPresent(KeyEffect.self, forKey: .effectType) ?? effectType
        effectDuration = try c.decodeIfPresent(Double.self, forKey: .effectDuration) ?? effectDuration

        previewBubbleEnabled = try c.decodeIfPresent(Bool.self, forKey: .previewBubbleEnabled) ?? previewBubbleEnabled
        colorWaveEnabled = try c.decodeIfPresent(Bool.self, forKey: .colorWaveEnabled) ?? colorWaveEnabled

        idleShimmerEnabled = try c.decodeIfPresent(Bool.self, forKey: .idleShimmerEnabled) ?? idleShimmerEnabled
        idleShimmerDirection = try c.decodeIfPresent(IdleDirection.self, forKey: .idleShimmerDirection) ?? idleShimmerDirection

        hapticEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticEnabled) ?? hapticEnabled
        hapticIntensity = try c.decodeIfPresent(Double.self, forKey: .hapticIntensity) ?? hapticIntensity

        soundEnabled = try c.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? soundEnabled

        clamp()
    }

    // MARK: Sınırlar

    /// Değerleri izin verilen aralığa çeker.
    mutating func clamp() {
        neonIntensity = min(max(neonIntensity, 0), 1)
        keyCornerRadius = min(max(keyCornerRadius, 0), 20)
        keySpacing = min(max(keySpacing, 2), 10)
        fontSize = min(max(fontSize, 14), 30)
        keyboardHeight = min(max(keyboardHeight, 200), 340)
        effectDuration = min(max(effectDuration, 0.1), 1.0)
        hapticIntensity = min(max(hapticIntensity, 0), 1)
    }

    // MARK: Tema işlemleri

    /// Hazır ve kendi temaların hepsi.
    var allThemes: [KeyboardTheme] {
        KeyboardTheme.builtInThemes + customThemes
    }

    /// Bir temayı seçer.
    mutating func apply(theme newTheme: KeyboardTheme) {
        theme = newTheme
    }

    /// Şu anki renkleri yeni bir kendi temam olarak kaydeder.
    mutating func saveCurrentThemeAsCustom(named name: String) {
        var copy = theme
        copy.id = "custom-" + UUID().uuidString
        copy.name = name
        copy.isBuiltIn = false
        customThemes.append(copy)
        theme = copy
    }

    /// Kendi temamı siler. Hazır temalar silinmez.
    mutating func deleteCustomTheme(id: String) {
        customThemes.removeAll { $0.id == id }
        if theme.id == id {
            theme = .neonBluePink
        }
    }
}

// MARK: - Dosyaya kaydetme / okuma

/// Ayarları ortak klasördeki settings.json dosyasında tutar.
enum SettingsStore {

    static let fileName = "settings.json"

    static var fileURL: URL? {
        AppGroup.containerURL?.appendingPathComponent(fileName)
    }

    /// Dosya yoksa ya da okunamazsa varsayılan ayarları döndürür.
    static func load() -> KeyboardSettings {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url),
              let settings = try? JSONDecoder().decode(KeyboardSettings.self, from: data) else {
            return .standard
        }
        return settings
    }

    /// Başarılı olursa true döner.
    @discardableResult
    static func save(_ settings: KeyboardSettings) -> Bool {
        guard let url = fileURL else { return false }
        var clean = settings
        clean.clamp()
        guard let data = try? JSONEncoder().encode(clean) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    /// Klavye, ayar değişti mi diye bununla bakacak.
    static func modificationDate() -> Date? {
        guard let url = fileURL,
              let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else {
            return nil
        }
        return attrs[.modificationDate] as? Date
    }
}
