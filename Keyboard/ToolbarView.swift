// Keyboard/ToolbarView.swift
import UIKit

// MARK: - Araçlar

enum KeyboardTool: CaseIterable {
    case notes
    case clipboard
    case quickText
    case symbols
    case dateTime
    case caseChange
    case fancy

    /// Çubukta görünen araçlar. Saat, Aa ve Süslü kaldırıldı;
    /// diğer dosyalar bu durumlara baktığı için listede duruyorlar.
    static let visibleTools: [KeyboardTool] = [.notes, .clipboard, .quickText, .symbols]

    var title: String {
        switch self {
        case .notes: return "Not"
        case .clipboard: return "Pano"
        case .quickText: return "Hızlı"
        case .symbols: return "Sembol"
        case .dateTime: return "Saat"
        case .caseChange: return "Aa"
        case .fancy: return "Süslü"
        }
    }

    var symbolName: String {
        switch self {
        case .notes: return "note.text"
        case .clipboard: return "doc.on.clipboard"
        case .quickText: return "bolt.fill"
        case .symbols: return "number"
        case .dateTime: return "clock"
        case .caseChange: return "textformat.size"
        case .fancy: return "sparkles"
        }
    }
}

// MARK: - Açılış/kapanış animasyonları

enum ToolbarAnimation: CaseIterable {
    case slideDown   // yukarıdan kayarak iner
    case fadeScale   // küçükten büyüyerek belirir
    case flip        // 3B olarak dönerek gelir
    case cascade     // butonlar tek tek düşer
    case wipe        // soldan sağa perde gibi açılır
}

// MARK: - Temsilci

protocol ToolbarViewDelegate: AnyObject {
    func toolbarView(_ toolbar: ToolbarView, didSelect tool: KeyboardTool)
    func toolbarViewDidTapCalculator(_ toolbar: ToolbarView)
}

extension ToolbarViewDelegate {
    /// Varsayılan: hiçbir şey yapma. Klavye tarafı bağlayınca çalışır.
    func toolbarViewDidTapCalculator(_ toolbar: ToolbarView) {}
}

// MARK: - Araç çubuğu

/// Klavyenin üstündeki yatay kaydırılabilir araç çubuğu.
final class ToolbarView: UIView {

    static let height: CGFloat = 40

    weak var delegate: ToolbarViewDelegate?

    private(set) var selectedTool: KeyboardTool?

    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private var buttons: [KeyboardTool: UIButton] = [:]
    private var orderedButtons: [UIButton] = []
    private let calculatorButton = UIButton(type: .system)
    private var settings = KeyboardSettings.standard
    private var lastAnimation: ToolbarAnimation = .slideDown

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: ToolbarView.height)
    }

    // MARK: Kurulum

    private func setUp() {
        clipsToBounds = true

        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)

        stackView.axis = .horizontal
        stackView.spacing = 6
        stackView.alignment = .fill
        stackView.distribution = .fill
        stackView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stackView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),

            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 4),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -4),
            stackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 6),
            stackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -6),
            stackView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor, constant: -8)
        ])

        for tool in KeyboardTool.visibleTools {
            let button = makeButton(for: tool)
            buttons[tool] = button
            orderedButtons.append(button)
            stackView.addArrangedSubview(button)
        }

        setUpCalculatorButton()
        orderedButtons.append(calculatorButton)
        stackView.addArrangedSubview(calculatorButton)

        refreshColors()
    }

    private func makeButton(for tool: KeyboardTool) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.title = tool.title
        config.image = UIImage(systemName: tool.symbolName)
        config.imagePadding = 4
        config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
            return outgoing
        }

        let button = UIButton(configuration: config)
        button.accessibilityLabel = tool.title
        button.layer.masksToBounds = true
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.delegate?.toolbarView(self, didSelect: tool)
        }, for: .touchUpInside)
        return button
    }

    /// Yarı şeffaf, arka plansız, sadece simgeli hesap butonu.
    private func setUpCalculatorButton() {
        let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        calculatorButton.setImage(UIImage(systemName: "plus.forwardslash.minus", withConfiguration: config), for: .normal)
        calculatorButton.accessibilityLabel = "Hesapla"
        calculatorButton.backgroundColor = .clear
        calculatorButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        calculatorButton.setContentHuggingPriority(.required, for: .horizontal)
        calculatorButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        calculatorButton.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            self.delegate?.toolbarViewDidTapCalculator(self)
        }, for: .touchUpInside)
    }

    // MARK: Genel metotlar

    /// Ayarlar değişince çağrılır.
    func apply(settings newSettings: KeyboardSettings) {
        settings = newSettings
        refreshColors()
    }

    /// Açık olan aracı vurgular. nil verilirse vurgu kalkar.
    func setSelected(_ tool: KeyboardTool?) {
        selectedTool = tool
        refreshColors()
    }

    // MARK: Açılış / kapanış animasyonu

    /// İçeriği animasyonla gösterir. Stil verilmezse rastgele seçilir.
    func animateIn(_ style: ToolbarAnimation? = nil, completion: (() -> Void)? = nil) {
        let chosen = style ?? ToolbarAnimation.allCases.randomElement() ?? .slideDown
        lastAnimation = chosen
        resetContents()
        layoutIfNeeded()

        let h = max(bounds.height, ToolbarView.height)

        switch chosen {
        case .slideDown:
            scrollView.transform = CGAffineTransform(translationX: 0, y: -h)
            scrollView.alpha = 0
            UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.7,
                           initialSpringVelocity: 0.5, options: [.allowUserInteraction]) {
                self.scrollView.transform = .identity
                self.scrollView.alpha = 1
            } completion: { _ in completion?() }

        case .fadeScale:
            scrollView.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
            scrollView.alpha = 0
            UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.65,
                           initialSpringVelocity: 0.6, options: [.allowUserInteraction]) {
                self.scrollView.transform = .identity
                self.scrollView.alpha = 1
            } completion: { _ in completion?() }

        case .flip:
            scrollView.transform3D = ToolbarView.flipTransform(angle: .pi / 2)
            scrollView.alpha = 0
            UIView.animate(withDuration: 0.55, delay: 0, options: [.curveEaseOut, .allowUserInteraction]) {
                self.scrollView.transform3D = CATransform3DIdentity
                self.scrollView.alpha = 1
            } completion: { _ in completion?() }

        case .cascade:
            for button in orderedButtons {
                button.alpha = 0
                button.transform = CGAffineTransform(translationX: 0, y: -h)
            }
            let count = orderedButtons.count
            for (index, button) in orderedButtons.enumerated() {
                UIView.animate(withDuration: 0.4, delay: Double(index) * 0.07,
                               usingSpringWithDamping: 0.6, initialSpringVelocity: 0.8,
                               options: [.allowUserInteraction]) {
                    button.alpha = 1
                    button.transform = .identity
                } completion: { _ in
                    if index == count - 1 { completion?() }
                }
            }
            if count == 0 { completion?() }

        case .wipe:
            let maskView = UIView(frame: CGRect(x: 0, y: 0, width: 0, height: h))
            maskView.backgroundColor = .black
            scrollView.mask = maskView
            UIView.animate(withDuration: 0.5, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
                maskView.frame = CGRect(x: 0, y: 0, width: self.bounds.width, height: h)
            } completion: { _ in
                self.scrollView.mask = nil
                completion?()
            }
        }
    }

    /// Son açılış animasyonunu tersten oynatır. Bitince içerik gizli kalır;
    /// çubuğu tamamen saklamak çağıranın işidir.
    func animateOut(completion: (() -> Void)? = nil) {
        resetContents()
        layoutIfNeeded()

        let h = max(bounds.height, ToolbarView.height)

        switch lastAnimation {
        case .slideDown:
            UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseIn]) {
                self.scrollView.transform = CGAffineTransform(translationX: 0, y: -h)
                self.scrollView.alpha = 0
            } completion: { _ in completion?() }

        case .fadeScale:
            UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseIn]) {
                self.scrollView.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
                self.scrollView.alpha = 0
            } completion: { _ in completion?() }

        case .flip:
            UIView.animate(withDuration: 0.4, delay: 0, options: [.curveEaseIn]) {
                self.scrollView.transform3D = ToolbarView.flipTransform(angle: .pi / 2)
                self.scrollView.alpha = 0
            } completion: { _ in completion?() }

        case .cascade:
            let reversed = Array(orderedButtons.reversed())
            let count = reversed.count
            for (index, button) in reversed.enumerated() {
                UIView.animate(withDuration: 0.25, delay: Double(index) * 0.05,
                               options: [.curveEaseIn]) {
                    button.alpha = 0
                    button.transform = CGAffineTransform(translationX: 0, y: -h)
                } completion: { _ in
                    if index == count - 1 { completion?() }
                }
            }
            if count == 0 { completion?() }

        case .wipe:
            let maskView = UIView(frame: CGRect(x: 0, y: 0, width: bounds.width, height: h))
            maskView.backgroundColor = .black
            scrollView.mask = maskView
            UIView.animate(withDuration: 0.4, delay: 0, options: [.curveEaseInOut]) {
                maskView.frame = CGRect(x: 0, y: 0, width: 0, height: h)
            } completion: { _ in completion?() }
        }
    }

    /// Tüm animasyon izlerini temizler, içerik normal görünür.
    func resetContents() {
        scrollView.layer.removeAllAnimations()
        scrollView.transform = .identity
        scrollView.transform3D = CATransform3DIdentity
        scrollView.alpha = 1
        scrollView.mask = nil
        for button in orderedButtons {
            button.layer.removeAllAnimations()
            button.alpha = 1
            button.transform = .identity
        }
    }

    private static func flipTransform(angle: CGFloat) -> CATransform3D {
        var t = CATransform3DIdentity
        t.m34 = -1.0 / 500.0
        return CATransform3DRotate(t, angle, 1, 0, 0)
    }

    // MARK: Görünüm

    private func refreshColors() {
        let theme = settings.theme
        let textColor = theme.keyTextColor.uiColor
        let neon = theme.neonColorA.uiColor
        let intensity = CGFloat(settings.neonIntensity)

        backgroundColor = theme.backgroundColor.uiColor

        for (tool, button) in buttons {
            let isSelected = (tool == selectedTool)

            var config = button.configuration ?? UIButton.Configuration.plain()
            config.baseForegroundColor = textColor
            button.configuration = config

            button.backgroundColor = isSelected
                ? neon.withAlphaComponent(0.35)
                : theme.keyColor.uiColor
            button.layer.cornerRadius = CGFloat(settings.keyCornerRadius)

            if isSelected {
                button.layer.borderWidth = 1.5
                button.layer.borderColor = neon.cgColor
            } else if settings.neonEnabled {
                button.layer.borderWidth = 1
                button.layer.borderColor = neon.withAlphaComponent(0.2 + 0.5 * intensity).cgColor
            } else {
                button.layer.borderWidth = 0
                button.layer.borderColor = nil
            }
        }

        // Hesap simgesi: arka plansız, yarı şeffaf.
        calculatorButton.tintColor = textColor.withAlphaComponent(0.45)
        calculatorButton.backgroundColor = .clear
    }
}
