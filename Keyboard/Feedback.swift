// Keyboard/Feedback.swift
import UIKit

/// Tuş titreşimi ve tuş sesi.
/// - Titreşim: UIImpactFeedbackGenerator, şiddet ayardan (0...1).
/// - Ses: sistemin tuş tıkı (UIDevice.playInputClick). Ayarlar > Sesler >
///   "Klavye Tıklamaları" kapalıysa çalmaz. Kendi ses dosyası kullanılmaz.
/// Not: Tam Erişim kapalıyken ikisinin de çalışmadığı bildirildi; telefonda test edilecek.
final class Feedback {

    private var hapticEnabled = true
    private var hapticIntensity: CGFloat = 0.5
    private var soundEnabled = true

    private let generator = UIImpactFeedbackGenerator(style: .medium)

    init() {
        generator.prepare()
    }

    /// Ayar değişince çağrılır.
    func apply(settings: KeyboardSettings) {
        hapticEnabled = settings.hapticEnabled
        hapticIntensity = min(max(CGFloat(settings.hapticIntensity), 0), 1)
        soundEnabled = settings.soundEnabled
        if hapticEnabled { generator.prepare() }
    }

    /// Bir tuşa parmak değince çağrılır.
    func keyDown() {
        if hapticEnabled, hapticIntensity > 0 {
            generator.impactOccurred(intensity: hapticIntensity)
            generator.prepare()
        }
        if soundEnabled {
            UIDevice.current.playInputClick()
        }
    }
}
