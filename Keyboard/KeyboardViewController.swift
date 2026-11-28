// Keyboard/KeyboardViewController.swift
import UIKit

// MARK: - Ana görünüm (tuş sesi için gerekli)

/// playInputClick() sadece bu protokolü uygulayan klavye görünümünde çalışır.
private final class KeyboardRootView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

// MARK: - Hesap motoru

/// İnternetsiz, güvenli küçük hesaplayıcı. Geçersiz işlemde nil döner.
private enum CalculatorEngine {

    private static let allowed: Set<Character> = Set("0123456789.,+-*/×÷() ")

    /// Metnin sonundaki işlemi bulur, hesaplar. "=sonuç" yazısını döndürür.
    static func resultSuffix(for text: String) -> String? {
        let chars = Array(text)
        var i = chars.count
        while i > 0, allowed.contains(chars[i - 1]) { i -= 1 }

        // Zaten "=" ile yazılmış sonuç varsa tekrar hesaplama.
        if i > 0, chars[i - 1] == "=" { return nil }

        var start = i
        while start < chars.count, chars[start] == " " { start += 1 }
        guard start < chars.count else { return nil }

        let body = String(chars[start...]).filter { $0 != " " }
        guard !body.isEmpty else { return nil }

        let usesComma = body.contains(",")
        let normalized = body
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: ",", with: ".")

        // Sadece tek sayı ise işlem değildir.
        if Double(normalized) != nil { return nil }

        var parser = Parser(chars: Array(normalized))
        guard let value = parser.parseExpression(), parser.isAtEnd, value.isFinite else {
            return nil
        }
        guard let formatted = format(value, comma: usesComma) else { return nil }
        return "=" + formatted
    }

    private static func format(_ value: Double, comma: Bool) -> String? {
        guard abs(value) < 1e15 else { return nil }

        var text: String
        if value == value.rounded() {
            text = String(Int64(value))
        } else {
            text = String(format: "%.8f", value)
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        if text == "-0" { text = "0" }
        if comma { text = text.replacingOccurrences(of: ".", with: ",") }
        return text
    }

    private struct Parser {
        let chars: [Character]
        var pos = 0

        init(chars: [Character]) {
            self.chars = chars
        }

        var isAtEnd: Bool { pos >= chars.count }
        private var peek: Character? { pos < chars.count ? chars[pos] : nil }

        mutating func parseExpression() -> Double? {
            guard var value = parseTerm() else { return nil }
            while let c = peek, c == "+" || c == "-" {
                pos += 1
                guard let right = parseTerm() else { return nil }
                value = (c == "+") ? value + right : value - right
            }
            return value
        }

        private mutating func parseTerm() -> Double? {
            guard var value = parseFactor() else { return nil }
            while let c = peek, c == "*" || c == "/" {
                pos += 1
                guard let right = parseFactor() else { return nil }
                if c == "*" {
                    value *= right
                } else {
                    if right == 0 { return nil }
                    value /= right
                }
            }
            return value
        }

        private mutating func parseFactor() -> Double? {
            guard let c = peek else { return nil }

            if c == "-" {
                pos += 1
                guard let v = parseFactor() else { return nil }
                return -v
            }
            if c == "+" {
                pos += 1
                return parseFactor()
            }
            if c == "(" {
                pos += 1
                guard let v = parseExpression() else { return nil }
                guard peek == ")" else { return nil }
                pos += 1
                return v
            }
            return parseNumber()
        }

        private mutating func parseNumber() -> Double? {
            let begin = pos
            while let c = peek, c.isASCII, c.isNumber || c == "." {
                pos += 1
            }
            guard pos > begin else { return nil }
            return Double(String(chars[begin..<pos]))
        }
    }
}

// MARK: - Denetleyici

final class KeyboardViewController: UIInputViewController {

    private let toolbar = ToolbarView()
    private let keyboardView = KeyboardView()
    private let panel = ToolPanelView()
    private let emojiPanel = EmojiPanelView()
    private let feedback = Feedback()
    private var effects: KeyEffects?

    private var settings = KeyboardSettings.standard
    private var lastSettingsDate: Date?
    private var settingsTimer: Timer?

    // Araç çubuğu: başta gizli. Gizliyken klavye çubuk yüksekliği kadar (40) kısalır.
    private var toolbarVisible = false
    private var toolbarAnimating = false
    private var keyboardTopToToolbar: NSLayoutConstraint!
    private var keyboardTopToView: NSLayoutConstraint!

    // MARK: Yaşam döngüsü

    override func loadView() {
        let root = KeyboardRootView(frame: .zero, inputViewStyle: .keyboard)
        root.allowsSelfSizing = true
        inputView = root
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        toolbar.translatesAutoresizingMaskIntoConstraints = false
        keyboardView.translatesAutoresizingMaskIntoConstraints = false
        panel.translatesAutoresizingMaskIntoConstraints = false
        emojiPanel.translatesAutoresizingMaskIntoConstraints = false
        toolbar.isHidden = true
        panel.isHidden = true
        emojiPanel.isHidden = true

        view.addSubview(toolbar)
        view.addSubview(keyboardView)
        view.addSubview(panel)
        view.addSubview(emojiPanel)

        keyboardTopToToolbar = keyboardView.topAnchor.constraint(equalTo: toolbar.bottomAnchor)
        keyboardTopToView = keyboardView.topAnchor.constraint(equalTo: view.topAnchor)

        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: view.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            toolbar.heightAnchor.constraint(equalToConstant: ToolbarView.height),

            keyboardTopToView,
            keyboardView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboardView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboardView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            panel.topAnchor.constraint(equalTo: keyboardView.topAnchor),
            panel.leadingAnchor.constraint(equalTo: keyboardView.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: keyboardView.trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: keyboardView.bottomAnchor),

            emojiPanel.topAnchor.constraint(equalTo: keyboardView.topAnchor),
            emojiPanel.leadingAnchor.constraint(equalTo: keyboardView.leadingAnchor),
            emojiPanel.trailingAnchor.constraint(equalTo: keyboardView.trailingAnchor),
            emojiPanel.bottomAnchor.constraint(equalTo: keyboardView.bottomAnchor)
        ])

        keyboardView.delegate = self
        toolbar.delegate = self
        panel.delegate = self
        emojiPanel.delegate = self

        effects = KeyEffects(host: keyboardView)

        keyboardView.onKeyDown = { [weak self] keyView in
            self?.effects?.keyDown(keyView)
            self?.feedback.keyDown()
        }
        keyboardView.onKeyUp = { [weak self] in
            self?.effects?.keyUp()
        }

        reloadSettings(force: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reloadSettings(force: true)
        if !panel.isHidden { panel.reload() }
        startWatchingSettings()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stopWatchingSettings()
        effects?.stopIdle()
    }

    // MARK: Ayar dosyası izleme

    private func startWatchingSettings() {
        settingsTimer?.invalidate()
        settingsTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.reloadSettings(force: false)
        }
    }

    private func stopWatchingSettings() {
        settingsTimer?.invalidate()
        settingsTimer = nil
    }

    /// Ayar dosyası değiştiyse (ya da force true ise) yeniden okuyup uygular.
    private func reloadSettings(force: Bool) {
        let date = SettingsStore.modificationDate()
        guard force || date != lastSettingsDate else { return }
        lastSettingsDate = date

        settings = SettingsStore.load()
        keyboardView.apply(settings: settings)
        toolbar.apply(settings: settings)
        panel.apply(settings: settings)
        emojiPanel.apply(settings: settings)
        feedback.apply(settings: settings)

        // Aç-kapa ya da yön değişince ışıltı yeni ayarla yeniden başlar.
        effects?.startIdle()
    }

    // MARK: Panel

    private func closePanel() {
        panel.isHidden = true
        toolbar.setSelected(nil)
    }

    // MARK: Araç çubuğu aç/kapa

    private func showToolbar() {
        toolbarAnimating = true
        toolbarVisible = true

        keyboardTopToView.isActive = false
        keyboardTopToToolbar.isActive = true
        toolbar.isHidden = false
        view.layoutIfNeeded()

        toolbar.animateIn { [weak self] in
            self?.toolbarAnimating = false
        }
    }

    private func hideToolbar() {
        toolbarAnimating = true
        toolbarVisible = false

        // Açık araç paneli çubukla birlikte kapanır.
        if !panel.isHidden { closePanel() }

        toolbar.animateOut { [weak self] in
            guard let self = self else { return }
            self.toolbar.isHidden = true
            self.toolbar.resetContents()
            self.keyboardTopToToolbar.isActive = false
            self.keyboardTopToView.isActive = true
            self.view.layoutIfNeeded()
            self.toolbarAnimating = false
        }
    }
}

// MARK: - Klavye tuşları

extension KeyboardViewController: KeyboardViewDelegate {

    func keyboardView(_ view: KeyboardView, insert text: String) {
        textDocumentProxy.insertText(text)
    }

    func keyboardViewDeleteBackward(_ view: KeyboardView) {
        textDocumentProxy.deleteBackward()
    }

    func keyboardViewDeleteWord(_ view: KeyboardView) {
        let proxy = textDocumentProxy
        guard let before = proxy.documentContextBeforeInput, !before.isEmpty else {
            proxy.deleteBackward()
            return
        }

        var characters = Array(before)
        var count = 0

        // Önce sondaki boşlukları, sonra kelimeyi say.
        while let last = characters.last, last.isWhitespace || last.isNewline {
            characters.removeLast()
            count += 1
        }
        while let last = characters.last, !(last.isWhitespace || last.isNewline) {
            characters.removeLast()
            count += 1
        }

        for _ in 0..<max(count, 1) {
            proxy.deleteBackward()
        }
    }

    func keyboardView(_ view: KeyboardView, moveCursorBy offset: Int) {
        textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
    }

    func keyboardViewReturn(_ view: KeyboardView) {
        textDocumentProxy.insertText("\n")
    }

    func keyboardView(_ view: KeyboardView, requestNextKeyboardFrom keyView: UIView, with event: UIEvent?) {
        if let event = event {
            handleInputModeList(from: keyView, with: event)
        } else {
            advanceToNextInputMode()
        }
    }

    func keyboardViewOpenEmoji(_ view: KeyboardView) {
        emojiPanel.isHidden = false
    }

    func keyboardViewToggleToolbar(_ view: KeyboardView) {
        guard !toolbarAnimating else { return }
        if toolbarVisible {
            hideToolbar()
        } else {
            showToolbar()
        }
    }
}

// MARK: - Araç çubuğu

extension KeyboardViewController: ToolbarViewDelegate {

    func toolbarView(_ toolbarView: ToolbarView, didSelect tool: KeyboardTool) {
        // Emoji paneli açıksa kapanır; yoksa araç panelinin üstünde kalır.
        emojiPanel.isHidden = true

        // Açık olan araca tekrar basınca panel kapanır.
        if !panel.isHidden && panel.currentTool == tool {
            closePanel()
            return
        }
        panel.show(tool: tool)
        panel.isHidden = false
        toolbar.setSelected(tool)
    }

    /// İmlecin önündeki işlemi hesaplar, sonuna "=sonuç" ekler.
    /// Geçersizse hiçbir şey yazmaz.
    func toolbarViewDidTapCalculator(_ toolbarView: ToolbarView) {
        guard let before = textDocumentProxy.documentContextBeforeInput,
              !before.isEmpty,
              let suffix = CalculatorEngine.resultSuffix(for: before) else { return }
        textDocumentProxy.insertText(suffix)
    }
}

// MARK: - Araç paneli

extension KeyboardViewController: ToolPanelViewDelegate {

    func toolPanelView(_ panel: ToolPanelView, insert text: String) {
        textDocumentProxy.insertText(text)
    }

    /// Sadece seçili yazıyı değiştirir. Seçili yazı yoksa bir şey yapmaz.
    func toolPanelView(_ panel: ToolPanelView, transformSelectionWith transform: @escaping (String) -> String) {
        guard let selected = textDocumentProxy.selectedText, !selected.isEmpty else { return }
        textDocumentProxy.insertText(transform(selected))
    }

    func toolPanelViewDidRequestClose(_ panel: ToolPanelView) {
        closePanel()
    }
}

// MARK: - Emoji paneli

extension KeyboardViewController: EmojiPanelViewDelegate {

    func emojiPanelView(_ panel: EmojiPanelView, insert emoji: String) {
        textDocumentProxy.insertText(emoji)
    }

    func emojiPanelViewDidRequestClose(_ panel: EmojiPanelView) {
        emojiPanel.isHidden = true
    }
}
