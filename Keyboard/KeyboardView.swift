// Keyboard/KeyboardView.swift
import UIKit

// MARK: - Temsilci

/// Klavye görünümü metin işlemlerini kendisi yapmaz; denetleyiciye bildirir.
protocol KeyboardViewDelegate: AnyObject {
    func keyboardView(_ view: KeyboardView, insert text: String)
    func keyboardViewDeleteBackward(_ view: KeyboardView)
    func keyboardViewDeleteWord(_ view: KeyboardView)
    func keyboardView(_ view: KeyboardView, moveCursorBy offset: Int)
    func keyboardViewReturn(_ view: KeyboardView)
    /// Sonraki klavye tuşuna basıldı. Denetleyici handleInputModeList(from:with:) çağırmalı.
    func keyboardView(_ view: KeyboardView, requestNextKeyboardFrom keyView: UIView, with event: UIEvent?)
    /// Emoji tuşuna basıldı. Denetleyici emoji panelini açmalı.
    func keyboardViewOpenEmoji(_ view: KeyboardView)
    /// Boşluk tuşuna kaydırmadan uzun süre basıldı. Denetleyici araç çubuğunu açıp kapatmalı.
    func keyboardViewToggleToolbar(_ view: KeyboardView)
}

extension KeyboardViewDelegate {
    /// Varsayılan: hiçbir şey yapmaz. Denetleyici kendi hâlini yazınca o çalışır.
    func keyboardViewOpenEmoji(_ view: KeyboardView) {}
    func keyboardViewToggleToolbar(_ view: KeyboardView) {}
}

// MARK: - Klavye görünümü

final class KeyboardView: UIView {

    weak var delegate: KeyboardViewDelegate?

    /// Bir tuşa parmak değince çağrılır (efekt, titreşim, ses, balon için).
    var onKeyDown: ((KeyView) -> Void)?

    /// Parmak kalkınca veya dokunuş iptal olunca çağrılır (efekti kapatmak için).
    var onKeyUp: (() -> Void)?

    private(set) var page: KeyPage = .letters
    private(set) var shiftState: ShiftState = .off
    private(set) var settings: KeyboardSettings = .standard

    /// Satır satır tuş görünümleri. Efekt dosyası bunları kullanabilir.
    private(set) var keyViews: [[KeyView]] = []

    // MARK: Ayarlar

    private let cursorStep: CGFloat = 9          // imleç kaydırmada 1 karakter = 9 pt
    private let cursorStartDistance: CGFloat = 10
    private let doubleTapShiftWindow: TimeInterval = 0.35
    private let deleteHoldDelay: TimeInterval = 0.4
    private let deleteCharInterval: TimeInterval = 0.08
    private let deleteWordInterval: TimeInterval = 0.18
    private let deleteCharsBeforeWord = 10
    private let toolbarHoldDuration: TimeInterval = 1.0

    private var lastShiftTap: Date = .distantPast

    // MARK: Dokunuş takibi

    private final class TouchInfo {
        var keyView: KeyView
        let startPoint: CGPoint
        var lastCursorX: CGFloat
        var cursorMode = false
        var deleteCount = 0
        var repeatTimer: Timer?
        var holdTimer: Timer?
        var holdFired = false

        init(keyView: KeyView, point: CGPoint) {
            self.keyView = keyView
            self.startPoint = point
            self.lastCursorX = point.x
        }
    }

    private var active: [ObjectIdentifier: TouchInfo] = [:]

    // MARK: Kurulum

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        rebuildKeys()
        apply(settings: .standard)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) kullanılmıyor")
    }

    deinit {
        active.values.forEach {
            $0.repeatTimer?.invalidate()
            $0.holdTimer?.invalidate()
        }
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: CGFloat(settings.keyboardHeight))
    }

    // MARK: Dışarıdan çağrılanlar

    /// Ayar değişince çağrılır.
    func apply(settings: KeyboardSettings) {
        self.settings = settings
        backgroundColor = settings.theme.backgroundColor.uiColor
        invalidateIntrinsicContentSize()
        refreshKeys()
        setNeedsLayout()
    }

    // MARK: Tuşları kurma

    private func rebuildKeys() {
        cancelAllTouches()
        keyViews.flatMap { $0 }.forEach { $0.removeFromSuperview() }

        keyViews = KeyboardLayouts.rows(for: page).map { row in
            row.keys.map { def in
                let view = KeyView(key: def)
                view.update(settings: settings, shiftState: shiftState)
                addSubview(view)
                return view
            }
        }
        setNeedsLayout()
    }

    private func refreshKeys() {
        for view in keyViews.flatMap({ $0 }) {
            view.update(settings: settings, shiftState: shiftState)
        }
    }

    private func setPage(_ newPage: KeyPage) {
        guard newPage != page else { return }
        page = newPage
        rebuildKeys()
    }

    private func setShift(_ state: ShiftState) {
        guard state != shiftState else { return }
        shiftState = state
        refreshKeys()
    }

    // MARK: Yerleşim

    override func layoutSubviews() {
        super.layoutSubviews()

        let rows = KeyboardLayouts.rows(for: page)
        guard rows.count == keyViews.count, bounds.width > 0, bounds.height > 0 else { return }

        let spacing = CGFloat(settings.keySpacing)
        let margin = spacing
        let rowCount = CGFloat(rows.count)
        let rowHeight = (bounds.height - spacing * (rowCount + 1)) / rowCount
        guard rowHeight > 0 else { return }

        for (r, row) in rows.enumerated() {
            let views = keyViews[r]
            guard views.count == row.keys.count, row.totalUnits > 0 else { continue }

            let gaps = spacing * CGFloat(max(views.count - 1, 0))
            let unit = (bounds.width - margin * 2 - gaps) / row.totalUnits
            guard unit > 0 else { continue }

            var x = margin + row.inset * unit
            let y = spacing + CGFloat(r) * (rowHeight + spacing)

            for view in views {
                let w = view.key.width * unit
                view.frame = CGRect(x: x, y: y, width: w, height: rowHeight)
                x += w + spacing
            }
        }
    }

    // MARK: Tuş bulma

    /// Boşluklarda ölü bölge kalmasın diye en yakın tuşu seçer.
    private func nearestKey(to point: CGPoint) -> KeyView? {
        let pad = CGFloat(settings.keySpacing) / 2
        var best: KeyView?
        var bestDistance = CGFloat.greatestFiniteMagnitude

        for view in keyViews.flatMap({ $0 }) {
            let rect = view.frame.insetBy(dx: -pad, dy: -pad)
            let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
            let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
            let distance = hypot(dx, dy)
            if distance < bestDistance {
                bestDistance = distance
                best = view
            }
        }
        return best
    }

    private func isTypingKey(_ view: KeyView) -> Bool {
        switch view.key.action {
        case .letter, .symbol: return true
        default: return false
        }
    }

    // MARK: Dokunuşlar

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let point = touch.location(in: self)
            guard let keyView = nearestKey(to: point) else { continue }

            let info = TouchInfo(keyView: keyView, point: point)
            active[ObjectIdentifier(touch)] = info

            keyView.setPressed(true)
            onKeyDown?(keyView)

            switch keyView.key.action {
            case .delete:
                delegate?.keyboardViewDeleteBackward(self)
                scheduleDeleteRepeat(info, after: deleteHoldDelay)
            case .nextKeyboard:
                // Kısa basış sonraki klavyeye geçer, uzun basış listeyi açar.
                delegate?.keyboardView(self, requestNextKeyboardFrom: keyView, with: event)
            case .space:
                scheduleToolbarHold(info)
            default:
                break
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let info = active[ObjectIdentifier(touch)] else { continue }
            let point = touch.location(in: self)

            switch info.keyView.key.action {
            case .space:
                handleSpaceDrag(info, point: point)

            case .letter, .symbol:
                // Parmak başka harfe kayarsa seçim ona geçer (iPhone gibi).
                if let newView = nearestKey(to: point),
                   newView !== info.keyView,
                   isTypingKey(newView) {
                    info.keyView.setPressed(false)
                    newView.setPressed(true)
                    info.keyView = newView
                    onKeyDown?(newView)
                }

            default:
                break
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { finish(touch, commit: true) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { finish(touch, commit: false) }
    }

    // MARK: Boşlukta imleç kaydırma

    private func handleSpaceDrag(_ info: TouchInfo, point: CGPoint) {
        if !info.cursorMode {
            if abs(point.x - info.startPoint.x) > cursorStartDistance {
                info.cursorMode = true
                info.lastCursorX = point.x
                // Parmak hareket etti: araç çubuğu sayacı iptal.
                info.holdTimer?.invalidate()
                info.holdTimer = nil
            }
            return
        }

        let steps = Int((point.x - info.lastCursorX) / cursorStep)
        if steps != 0 {
            delegate?.keyboardView(self, moveCursorBy: steps)
            info.lastCursorX += CGFloat(steps) * cursorStep
        }
    }

    // MARK: Boşlukta uzun basış (araç çubuğu)

    private func scheduleToolbarHold(_ info: TouchInfo) {
        info.holdTimer?.invalidate()
        info.holdTimer = Timer.scheduledTimer(withTimeInterval: toolbarHoldDuration, repeats: false) { [weak self, weak info] _ in
            guard let self, let info else { return }
            info.holdTimer = nil
            guard !info.cursorMode else { return }
            info.holdFired = true
            self.delegate?.keyboardViewToggleToolbar(self)
        }
    }

    // MARK: Silme tekrarı

    private func scheduleDeleteRepeat(_ info: TouchInfo, after delay: TimeInterval) {
        info.repeatTimer?.invalidate()
        info.repeatTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self, weak info] _ in
            guard let self, let info else { return }
            self.deleteTick(info)
        }
    }

    private func deleteTick(_ info: TouchInfo) {
        info.deleteCount += 1
        if info.deleteCount > deleteCharsBeforeWord {
            delegate?.keyboardViewDeleteWord(self)
            scheduleDeleteRepeat(info, after: deleteWordInterval)
        } else {
            delegate?.keyboardViewDeleteBackward(self)
            scheduleDeleteRepeat(info, after: deleteCharInterval)
        }
    }

    // MARK: Parmak kalkınca

    private func finish(_ touch: UITouch, commit: Bool) {
        let id = ObjectIdentifier(touch)
        guard let info = active.removeValue(forKey: id) else { return }

        info.repeatTimer?.invalidate()
        info.repeatTimer = nil
        info.holdTimer?.invalidate()
        info.holdTimer = nil
        info.keyView.setPressed(false)

        // Hem commit hem iptalde çağrılır.
        onKeyUp?()

        guard commit else { return }
        let key = info.keyView.key

        switch key.action {
        case .letter, .symbol:
            if let text = key.typedText(shifted: shiftState.isUppercase) {
                delegate?.keyboardView(self, insert: text)
            }
            if shiftState == .on { setShift(.off) }

        case .space:
            if !info.cursorMode && !info.holdFired {
                delegate?.keyboardView(self, insert: " ")
            }

        case .shift:
            handleShiftTap()

        case .switchPage(let target):
            setPage(target)

        case .returnKey:
            delegate?.keyboardViewReturn(self)

        case .emoji:
            delegate?.keyboardViewOpenEmoji(self)

        case .delete, .nextKeyboard:
            break
        }
    }

    private func handleShiftTap() {
        let now = Date()
        defer { lastShiftTap = now }

        switch shiftState {
        case .locked:
            setShift(.off)
        case .on:
            if now.timeIntervalSince(lastShiftTap) < doubleTapShiftWindow {
                setShift(.locked)
            } else {
                setShift(.off)
            }
        case .off:
            setShift(.on)
        }
    }

    private func cancelAllTouches() {
        for info in active.values {
            info.repeatTimer?.invalidate()
            info.holdTimer?.invalidate()
            info.keyView.setPressed(false)
        }
        active.removeAll()
    }
}
