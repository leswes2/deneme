// Keyboard/KeyView.swift
import UIKit

// MARK: - Shift durumu

enum ShiftState {
    case off      // küçük harf
    case on       // sıradaki tek harf büyük
    case locked   // caps lock

    var isUppercase: Bool { self != .off }
}

// MARK: - Tuş görünümü

/// Tek bir tuşu çizer. Dokunuş almaz (isUserInteractionEnabled = false);
/// dokunuşları klavye görünümü tek yerden toplar.
final class KeyView: UIView {

    let key: KeyDef

    /// Neon çerçeve. Efekt dosyası bunu kullanabilsin diye dışarıdan erişilebilir.
    let neonBorder = CAGradientLayer()

    private let neonMask = CAShapeLayer()
    private let titleLabel = UILabel()
    private let iconView = UIImageView()

    private var settings: KeyboardSettings = .standard
    private var shiftState: ShiftState = .off
    private var isPressed = false

    // MARK: Kurulum

    init(key: KeyDef) {
        self.key = key
        super.init(frame: .zero)

        isUserInteractionEnabled = false
        layer.masksToBounds = false

        neonMask.fillColor = UIColor.clear.cgColor
        neonMask.strokeColor = UIColor.black.cgColor
        neonMask.lineWidth = 1.5
        neonBorder.mask = neonMask
        layer.addSublayer(neonBorder)

        titleLabel.textAlignment = .center
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.6
        addSubview(titleLabel)

        iconView.contentMode = .center
        addSubview(iconView)

        render()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) kullanılmıyor")
    }

    // MARK: Dışarıdan çağrılanlar

    /// Ayar veya shift değişince çağrılır.
    func update(settings: KeyboardSettings, shiftState: ShiftState) {
        self.settings = settings
        self.shiftState = shiftState
        render()
    }

    /// Parmak tuşa değince true, kalkınca false.
    func setPressed(_ pressed: Bool) {
        guard pressed != isPressed else { return }
        isPressed = pressed
        render()
    }

    // MARK: Yerleşim

    override func layoutSubviews() {
        super.layoutSubviews()

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        titleLabel.frame = bounds.insetBy(dx: 2, dy: 0)
        iconView.frame = bounds

        let radius = CGFloat(settings.keyCornerRadius)

        neonBorder.frame = bounds
        neonMask.frame = bounds
        let borderPath = UIBezierPath(
            roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75),
            cornerRadius: max(radius - 0.75, 0)
        )
        neonMask.path = borderPath.cgPath

        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath

        CATransaction.commit()
    }

    // MARK: Çizim

    private func render() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let theme = settings.theme
        let isShiftKey = (key.action == .shift)
        let shiftActive = isShiftKey && shiftState != .off

        // Renkler
        let base = key.isSpecial ? theme.specialKeyColor : theme.keyColor
        var fill = base
        var text = theme.keyTextColor
        if shiftActive {
            fill = theme.keyTextColor
            text = base
        }
        if isPressed {
            fill = KeyView.mix(fill, text, 0.22)
        }

        layer.backgroundColor = fill.uiColor.cgColor
        layer.cornerRadius = CGFloat(settings.keyCornerRadius)

        // Neon
        if settings.neonEnabled {
            let k = CGFloat(min(max(settings.neonIntensity, 0), 1))
            neonBorder.isHidden = false
            neonBorder.colors = [theme.neonColorA.uiColor.cgColor, theme.neonColorB.uiColor.cgColor]
            neonBorder.startPoint = CGPoint(x: 0, y: 0)
            neonBorder.endPoint = CGPoint(x: 1, y: 1)
            neonBorder.opacity = Float(0.35 + 0.65 * k)

            layer.shadowColor = theme.neonColorA.uiColor.cgColor
            layer.shadowOffset = .zero
            layer.shadowRadius = 1 + 6 * k
            layer.shadowOpacity = Float(0.15 + 0.7 * k)
        } else {
            neonBorder.isHidden = true
            layer.shadowColor = UIColor.black.cgColor
            layer.shadowOffset = CGSize(width: 0, height: 1)
            layer.shadowRadius = 0
            layer.shadowOpacity = 0.35
        }

        // İçerik: simge ya da yazı
        let iconName = symbolName()
        let fontSize = CGFloat(settings.fontSize)

        if let iconName = iconName {
            let config = UIImage.SymbolConfiguration(pointSize: fontSize * 0.85, weight: .regular)
            iconView.image = UIImage(systemName: iconName, withConfiguration: config)
            iconView.tintColor = text.uiColor
            iconView.isHidden = false
            titleLabel.isHidden = true
        } else {
            iconView.isHidden = true
            titleLabel.isHidden = false
            titleLabel.text = key.displayTitle(shifted: shiftState.isUppercase)
            titleLabel.textColor = text.uiColor

            switch key.action {
            case .letter, .symbol:
                titleLabel.font = UIFont.systemFont(ofSize: fontSize, weight: .regular)
            default:
                titleLabel.font = UIFont.systemFont(ofSize: max(12, fontSize * 0.65), weight: .regular)
            }
        }

        CATransaction.commit()

        // Köşe yuvarlaklığı değişmiş olabilir; gölge ve çerçeve yolu yenilensin.
        setNeedsLayout()
    }

    /// Simgeyle çizilecek tuşlar için SF Symbols adı. Diğerleri yazıyla çizilir.
    private func symbolName() -> String? {
        switch key.action {
        case .shift:
            switch shiftState {
            case .off: return "shift"
            case .on: return "shift.fill"
            case .locked: return "capslock.fill"
            }
        case .delete:
            return "delete.left"
        case .nextKeyboard:
            return "globe"
        case .emoji:
            // iPhone klavyesindeki gibi tek renk gülen yüz; temanın yazı rengini alır.
            return "face.smiling"
        default:
            return nil
        }
    }

    // MARK: Renk karıştırma

    /// a rengini b rengine doğru t (0...1) kadar yaklaştırır.
    private static func mix(_ a: RGBAColor, _ b: RGBAColor, _ t: Double) -> RGBAColor {
        RGBAColor(
            red: a.red + (b.red - a.red) * t,
            green: a.green + (b.green - a.green) * t,
            blue: a.blue + (b.blue - a.blue) * t,
            alpha: a.alpha + (b.alpha - a.alpha) * t
        )
    }
}
