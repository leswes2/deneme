// // Keyboard/KeyEffects.swift
import UIKit

/// Tuşa basınca efekt, önizleme balonu ve renk dalgası çizer.
/// KeyboardView'in üstüne şeffaf bir katman ekler; dokunuş almaz.
/// Kullanım: keyDown(_:) parmak tuşa değince, keyUp() parmak kalkınca çağrılır.
final class KeyEffects {

    private weak var host: KeyboardView?
    private let overlay = UIView()
    private let bubble = UIView()
    private let bubbleLabel = UILabel()

    // Boşta ışıltı
    private var idleTimer: Timer?
    private var idleLayer: CALayer?
    private var idleResumeWork: DispatchWorkItem?

    // MARK: Kurulum

    init(host: KeyboardView) {
        self.host = host

        overlay.isUserInteractionEnabled = false
        overlay.backgroundColor = .clear
        overlay.frame = host.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(overlay)

        bubble.alpha = 0
        bubble.layer.shadowColor = UIColor.black.cgColor
        bubble.layer.shadowOpacity = 0.4
        bubble.layer.shadowRadius = 4
        bubble.layer.shadowOffset = CGSize(width: 0, height: 2)

        bubbleLabel.textAlignment = .center
        bubbleLabel.adjustsFontSizeToFitWidth = true
        bubbleLabel.minimumScaleFactor = 0.6
        bubble.addSubview(bubbleLabel)

        overlay.addSubview(bubble)
    }

    // MARK: Dışarıdan çağrılanlar

    /// Parmak bir tuşa değince.
    func keyDown(_ keyView: KeyView) {
        guard let host = host else { return }
        let s = host.settings

        // Basınca boşta ışıltı durur.
        stopIdle()

        // Sayfa değişince yeni tuşlar katmanın üstüne biner; katmanı öne al.
        host.bringSubviewToFront(overlay)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        if s.previewBubbleEnabled {
            showBubble(for: keyView, host: host, settings: s)
        } else {
            hideBubble()
        }

        if s.effectEnabled {
            switch s.effectType {
            case .glow: glow(frame: keyView.frame, settings: s)
            case .ripple: ripple(frame: keyView.frame, settings: s)
            case .spark: spark(frame: keyView.frame, settings: s)
            case .pulse: pulse(frame: keyView.frame, settings: s)
            case .rain: rain(frame: keyView.frame, settings: s)
            case .burst: burst(frame: keyView.frame, settings: s)
            case .hearts: hearts(frame: keyView.frame, settings: s)
            case .stars: stars(frame: keyView.frame, settings: s)
            case .confetti: confetti(frame: keyView.frame, settings: s)
            case .bubbles: bubbles(frame: keyView.frame, settings: s)
            case .shine: shine(frame: keyView.frame, settings: s)
            case .bounce: bounce(keyView: keyView, settings: s)
            }
        }

        if s.colorWaveEnabled {
            wave(from: keyView, host: host, settings: s)
        }

        CATransaction.commit()
    }

    /// Parmak kalkınca balonu kapatır, boşta ışıltıyı kısa süre sonra yeniden başlatır.
    func keyUp() {
        hideBubble()
        scheduleIdleResume()
    }

    // MARK: Boşta ışıltı

    /// Boşta ışıltıyı başlatır. Ayar kapalıysa hiçbir şey çizmez.
    func startIdle() {
        stopIdle()
        guard let host = host, host.settings.idleShimmerEnabled else { return }
        idleTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
            self?.idleSweep()
        }
        idleSweep()
    }

    /// Boşta ışıltıyı durdurur ve çizileni siler.
    func stopIdle() {
        idleTimer?.invalidate()
        idleTimer = nil
        idleResumeWork?.cancel()
        idleResumeWork = nil
        idleLayer?.removeFromSuperlayer()
        idleLayer = nil
    }

    private func scheduleIdleResume() {
        idleResumeWork?.cancel()
        guard let host = host, host.settings.idleShimmerEnabled else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.startIdle()
        }
        idleResumeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    /// Tuşların üstünden bir kez geçen ışık şeridi.
    private func idleSweep() {
        guard let host = host, host.settings.idleShimmerEnabled, host.bounds.width > 0 else { return }
        let s = host.settings
        let color = s.theme.neonColorA.uiColor

        idleLayer?.removeFromSuperlayer()

        // Şerit sadece tuşların olduğu yerde görünsün diye tuş şekilleriyle kırpılan kap.
        let container = CALayer()
        container.frame = host.bounds

        let path = UIBezierPath()
        for key in host.keyViews.flatMap({ $0 }) where !key.isHidden && key.frame.width > 0 {
            path.append(UIBezierPath(
                roundedRect: key.frame,
                cornerRadius: CGFloat(s.keyCornerRadius)
            ))
        }
        let mask = CAShapeLayer()
        mask.frame = container.bounds
        mask.path = path.cgPath
        container.mask = mask

        let width = host.bounds.width
        let stripeWidth = max(width * 0.18, 50)
        let stripe = CAGradientLayer()
        stripe.bounds = CGRect(x: 0, y: 0, width: stripeWidth, height: host.bounds.height * 1.4)
        stripe.startPoint = CGPoint(x: 0, y: 0.5)
        stripe.endPoint = CGPoint(x: 1, y: 0.5)
        stripe.colors = [
            color.withAlphaComponent(0).cgColor,
            color.withAlphaComponent(0.28).cgColor,
            color.withAlphaComponent(0).cgColor
        ]
        stripe.setAffineTransform(CGAffineTransform(rotationAngle: 0.35))

        let y = host.bounds.height / 2
        let left = CGPoint(x: -stripeWidth, y: y)
        let right = CGPoint(x: width + stripeWidth, y: y)
        let leftToRight = s.idleShimmerDirection == .leftToRight
        let start = leftToRight ? left : right
        let end = leftToRight ? right : left

        // Bitince görünmesin diye son yeri klavyenin dışında.
        stripe.position = end
        container.addSublayer(stripe)
        overlay.layer.addSublayer(container)
        idleLayer = container

        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = NSValue(cgPoint: start)
        move.toValue = NSValue(cgPoint: end)
        move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        run(stripe, [move], duration: 1.4)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak container] in
            container?.removeFromSuperlayer()
        }
    }

    // MARK: Önizleme balonu

    private func showBubble(for keyView: KeyView, host: KeyboardView, settings s: KeyboardSettings) {
        switch keyView.key.action {
        case .letter, .symbol:
            break
        default:
            hideBubble()
            return
        }

        let theme = s.theme
        let text = keyView.key.displayTitle(shifted: host.shiftState.isUppercase)
        let keyFrame = keyView.frame

        let width = max(keyFrame.width * 1.5, 44)
        let height = keyFrame.height * 1.45
        var x = keyFrame.midX - width / 2
        x = min(max(x, 2), max(host.bounds.width - width - 2, 2))
        // Üst sıradaki tuşlarda balon klavyenin dışına taşamaz; üst kenara yaslanır.
        let y = max(keyFrame.minY - height + keyFrame.height * 0.1, 0)

        bubble.frame = CGRect(x: x, y: y, width: width, height: height)
        bubble.backgroundColor = theme.keyColor.uiColor
        bubble.layer.cornerRadius = CGFloat(s.keyCornerRadius) + 4
        bubble.layer.borderWidth = s.neonEnabled ? 1.5 : 0
        bubble.layer.borderColor = theme.neonColorA.uiColor.cgColor

        bubbleLabel.frame = bubble.bounds.insetBy(dx: 2, dy: 0)
        bubbleLabel.font = UIFont.systemFont(ofSize: CGFloat(s.fontSize) * 1.5, weight: .regular)
        bubbleLabel.textColor = theme.keyTextColor.uiColor
        bubbleLabel.text = text

        bubble.layer.removeAllAnimations()
        bubble.alpha = 1
    }

    private func hideBubble() {
        UIView.animate(
            withDuration: 0.08,
            delay: 0.05,
            options: [.beginFromCurrentState, .allowUserInteraction],
            animations: { self.bubble.alpha = 0 }
        )
    }

    // MARK: Parlama

    private func glow(frame: CGRect, settings s: KeyboardSettings) {
        let color = s.theme.neonColorA.uiColor

        let layer = CAShapeLayer()
        layer.frame = frame
        layer.path = UIBezierPath(
            roundedRect: layer.bounds,
            cornerRadius: CGFloat(s.keyCornerRadius)
        ).cgPath
        layer.fillColor = color.withAlphaComponent(0.45).cgColor
        layer.shadowColor = color.cgColor
        layer.shadowRadius = 10
        layer.shadowOpacity = 1
        layer.shadowOffset = .zero
        layer.opacity = 0
        overlay.layer.addSublayer(layer)

        run(layer, [fade(from: 1, to: 0)], duration: s.effectDuration)
    }

    // MARK: Dalga

    private func ripple(frame: CGRect, settings s: KeyboardSettings) {
        let diameter = frame.height
        let layer = CAShapeLayer()
        layer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        layer.position = CGPoint(x: frame.midX, y: frame.midY)
        layer.path = UIBezierPath(ovalIn: layer.bounds).cgPath
        layer.fillColor = UIColor.clear.cgColor
        layer.strokeColor = s.theme.neonColorB.uiColor.cgColor
        layer.lineWidth = 2
        layer.opacity = 0
        overlay.layer.addSublayer(layer)

        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 0.3
        grow.toValue = 1.8
        grow.timingFunction = CAMediaTimingFunction(name: .easeOut)

        run(layer, [grow, fade(from: 0.9, to: 0)], duration: s.effectDuration)
    }

    // MARK: Kıvılcım

    private func spark(frame: CGRect, settings s: KeyboardSettings) {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let reach = max(frame.height * 0.9, 24)
        let colorA = s.theme.neonColorA.uiColor
        let colorB = s.theme.neonColorB.uiColor
        let count = 8

        for i in 0..<count {
            let angle = CGFloat(i) / CGFloat(count) * 2 * .pi + CGFloat.random(in: -0.3...0.3)
            let distance = reach * CGFloat.random(in: 0.7...1.1)

            let dot = CALayer()
            dot.bounds = CGRect(x: 0, y: 0, width: 5, height: 5)
            dot.cornerRadius = 2.5
            dot.backgroundColor = (i % 2 == 0 ? colorA : colorB).cgColor
            dot.position = center
            dot.opacity = 0
            overlay.layer.addSublayer(dot)

            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = NSValue(cgPoint: center)
            move.toValue = NSValue(cgPoint: CGPoint(
                x: center.x + cos(angle) * distance,
                y: center.y + sin(angle) * distance
            ))
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)

            let shrink = CABasicAnimation(keyPath: "transform.scale")
            shrink.fromValue = 1
            shrink.toValue = 0.3

            run(dot, [move, shrink, fade(from: 1, to: 0)], duration: s.effectDuration)
        }
    }

    // MARK: Nabız

    /// Tuşun kenar çizgisi büyüyerek söner.
    private func pulse(frame: CGRect, settings s: KeyboardSettings) {
        let color = s.theme.neonColorA.uiColor

        let layer = CAShapeLayer()
        layer.frame = frame
        layer.path = UIBezierPath(
            roundedRect: layer.bounds,
            cornerRadius: CGFloat(s.keyCornerRadius)
        ).cgPath
        layer.fillColor = UIColor.clear.cgColor
        layer.strokeColor = color.cgColor
        layer.lineWidth = 2.5
        layer.shadowColor = color.cgColor
        layer.shadowRadius = 6
        layer.shadowOpacity = 1
        layer.shadowOffset = .zero
        layer.opacity = 0
        overlay.layer.addSublayer(layer)

        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 1.0
        grow.toValue = 1.4
        grow.timingFunction = CAMediaTimingFunction(name: .easeOut)

        run(layer, [grow, fade(from: 1, to: 0)], duration: s.effectDuration)
    }

    // MARK: Yağmur

    /// Tuşun üstünden aşağı doğru ince çizgiler düşer.
    private func rain(frame: CGRect, settings s: KeyboardSettings) {
        let colorA = s.theme.neonColorA.uiColor
        let colorB = s.theme.neonColorB.uiColor
        let count = 6
        let fall = max(frame.height * 1.1, 30)

        for i in 0..<count {
            let x = CGFloat.random(in: frame.minX...frame.maxX)
            let start = CGPoint(x: x, y: frame.minY + 2)
            let end = CGPoint(x: x, y: frame.minY + 2 + fall * CGFloat.random(in: 0.7...1.2))

            let drop = CALayer()
            drop.bounds = CGRect(x: 0, y: 0, width: 2, height: 10)
            drop.cornerRadius = 1
            drop.backgroundColor = (i % 2 == 0 ? colorA : colorB).cgColor
            drop.position = start
            drop.opacity = 0
            overlay.layer.addSublayer(drop)

            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = NSValue(cgPoint: start)
            move.toValue = NSValue(cgPoint: end)
            move.timingFunction = CAMediaTimingFunction(name: .easeIn)

            run(drop, [move, fade(from: 1, to: 0)], duration: s.effectDuration,
                delay: Double(i) * 0.02)
        }
    }

    // MARK: Patlama

    /// Kıvılcımdan daha çok ve daha geniş parçacık.
    private func burst(frame: CGRect, settings s: KeyboardSettings) {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let reach = max(frame.height * 1.6, 40)
        let colorA = s.theme.neonColorA.uiColor
        let colorB = s.theme.neonColorB.uiColor
        let count = 14

        for i in 0..<count {
            let angle = CGFloat(i) / CGFloat(count) * 2 * .pi + CGFloat.random(in: -0.2...0.2)
            let distance = reach * CGFloat.random(in: 0.6...1.2)

            let dot = CALayer()
            dot.bounds = CGRect(x: 0, y: 0, width: 4, height: 4)
            dot.cornerRadius = 2
            dot.backgroundColor = (i % 2 == 0 ? colorA : colorB).cgColor
            dot.position = center
            dot.opacity = 0
            overlay.layer.addSublayer(dot)

            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = NSValue(cgPoint: center)
            move.toValue = NSValue(cgPoint: CGPoint(
                x: center.x + cos(angle) * distance,
                y: center.y + sin(angle) * distance
            ))
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)

            let shrink = CABasicAnimation(keyPath: "transform.scale")
            shrink.fromValue = 1.4
            shrink.toValue = 0.2

            run(dot, [move, shrink, fade(from: 1, to: 0)], duration: s.effectDuration)
        }
    }

    // MARK: Kalp

    /// Tuştan yukarı doğru küçük kalpler yükselir.
    private func hearts(frame: CGRect, settings s: KeyboardSettings) {
        let colorA = s.theme.neonColorA.uiColor
        let colorB = s.theme.neonColorB.uiColor
        let scale = host?.traitCollection.displayScale ?? 2
        let count = 3
        let rise = max(frame.height * 1.3, 36)

        for i in 0..<count {
            let startX = frame.midX + CGFloat.random(in: -10...10)
            let start = CGPoint(x: startX, y: frame.midY)
            let end = CGPoint(
                x: startX + CGFloat.random(in: -14...14),
                y: frame.midY - rise * CGFloat.random(in: 0.8...1.2)
            )

            let heart = CATextLayer()
            heart.string = "♥"
            heart.fontSize = 16
            heart.alignmentMode = .center
            heart.contentsScale = scale
            heart.foregroundColor = (i % 2 == 0 ? colorA : colorB).cgColor
            heart.bounds = CGRect(x: 0, y: 0, width: 20, height: 20)
            heart.position = start
            heart.opacity = 0
            overlay.layer.addSublayer(heart)

            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = NSValue(cgPoint: start)
            move.toValue = NSValue(cgPoint: end)
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)

            run(heart, [move, fade(from: 1, to: 0)], duration: s.effectDuration,
                delay: Double(i) * 0.03)
        }
    }

    // MARK: Yıldız

    /// Tuştan dışa doğru dönerek saçılan küçük yıldızlar.
    private func stars(frame: CGRect, settings s: KeyboardSettings) {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let reach = max(frame.height * 1.1, 30)
        let colorA = s.theme.neonColorA.uiColor
        let colorB = s.theme.neonColorB.uiColor
        let scale = host?.traitCollection.displayScale ?? 2
        let count = 6

        for i in 0..<count {
            let angle = CGFloat(i) / CGFloat(count) * 2 * .pi + CGFloat.random(in: -0.4...0.4)
            let distance = reach * CGFloat.random(in: 0.6...1.0)
            let end = CGPoint(
                x: center.x + cos(angle) * distance,
                y: center.y + sin(angle) * distance
            )

            let star = CATextLayer()
            star.string = "✦"
            star.fontSize = CGFloat.random(in: 11...16)
            star.alignmentMode = .center
            star.contentsScale = scale
            star.foregroundColor = (i % 2 == 0 ? colorA : colorB).cgColor
            star.bounds = CGRect(x: 0, y: 0, width: 20, height: 20)
            star.position = center
            star.opacity = 0
            overlay.layer.addSublayer(star)

            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = NSValue(cgPoint: center)
            move.toValue = NSValue(cgPoint: end)
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)

            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = CGFloat.pi * (i % 2 == 0 ? 1 : -1)

            let twinkle = CAKeyframeAnimation(keyPath: "opacity")
            twinkle.values = [0.0, 1.0, 0.5, 1.0, 0.0]
            twinkle.keyTimes = [0.0, 0.15, 0.4, 0.6, 1.0]

            run(star, [move, spin, twinkle], duration: s.effectDuration)
        }
    }

    // MARK: Konfeti

    /// Küçük renkli kâğıtlar dönerek saçılır ve aşağı düşer.
    private func confetti(frame: CGRect, settings s: KeyboardSettings) {
        let center = CGPoint(x: frame.midX, y: frame.minY + frame.height * 0.3)
        let reach = max(frame.height * 1.2, 32)
        let colors: [UIColor] = [
            s.theme.neonColorA.uiColor,
            s.theme.neonColorB.uiColor,
            s.theme.keyTextColor.uiColor
        ]
        let count = 10

        for i in 0..<count {
            let end = CGPoint(
                x: center.x + CGFloat.random(in: -reach...reach),
                y: center.y + CGFloat.random(in: (reach * 0.2)...(reach * 1.1))
            )
            let peak = CGPoint(
                x: center.x + (end.x - center.x) * 0.5,
                y: center.y - CGFloat.random(in: (reach * 0.3)...(reach * 0.7))
            )

            let piece = CALayer()
            piece.bounds = CGRect(x: 0, y: 0, width: 6, height: 3)
            piece.backgroundColor = colors[i % colors.count].cgColor
            piece.position = center
            piece.opacity = 0
            overlay.layer.addSublayer(piece)

            let path = UIBezierPath()
            path.move(to: center)
            path.addQuadCurve(to: end, controlPoint: peak)

            let move = CAKeyframeAnimation(keyPath: "position")
            move.path = path.cgPath

            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = CGFloat.random(in: -3 * .pi ... 3 * .pi)

            let opacity = CAKeyframeAnimation(keyPath: "opacity")
            opacity.values = [1.0, 1.0, 0.0]
            opacity.keyTimes = [0.0, 0.6, 1.0]

            run(piece, [move, spin, opacity], duration: s.effectDuration)
        }
    }

    // MARK: Baloncuk

    /// Tuştan yukarı süzülen içi boş halkalar.
    private func bubbles(frame: CGRect, settings s: KeyboardSettings) {
        let colorA = s.theme.neonColorA.uiColor
        let colorB = s.theme.neonColorB.uiColor
        let rise = max(frame.height * 1.2, 34)
        let count = 4

        for i in 0..<count {
            let size = CGFloat.random(in: 7...13)
            let startX = CGFloat.random(in: (frame.minX + 4)...max(frame.maxX - 4, frame.minX + 5))
            let start = CGPoint(x: startX, y: frame.midY)
            let end = CGPoint(
                x: startX + CGFloat.random(in: -8...8),
                y: frame.midY - rise * CGFloat.random(in: 0.7...1.1)
            )

            let ring = CAShapeLayer()
            ring.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            ring.path = UIBezierPath(ovalIn: ring.bounds.insetBy(dx: 0.75, dy: 0.75)).cgPath
            ring.fillColor = (i % 2 == 0 ? colorA : colorB).withAlphaComponent(0.15).cgColor
            ring.strokeColor = (i % 2 == 0 ? colorA : colorB).cgColor
            ring.lineWidth = 1.5
            ring.position = start
            ring.opacity = 0
            overlay.layer.addSublayer(ring)

            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = NSValue(cgPoint: start)
            move.toValue = NSValue(cgPoint: end)
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)

            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = 0.5
            grow.toValue = 1.2

            run(ring, [move, grow, fade(from: 1, to: 0)], duration: s.effectDuration,
                delay: Double(i) * 0.04)
        }
    }

    // MARK: Işık şeridi

    /// Tuşun üstünden soldan sağa çapraz parlak bir şerit geçer.
    private func shine(frame: CGRect, settings s: KeyboardSettings) {
        let color = s.theme.neonColorA.uiColor

        // Şerit tuşun dışına taşmasın diye kırpılan kap.
        let container = CALayer()
        container.frame = frame
        container.cornerRadius = CGFloat(s.keyCornerRadius)
        container.masksToBounds = true
        overlay.layer.addSublayer(container)

        let stripeWidth = max(frame.width * 0.45, 14)
        let stripe = CAGradientLayer()
        stripe.bounds = CGRect(x: 0, y: 0, width: stripeWidth, height: frame.height * 2)
        stripe.startPoint = CGPoint(x: 0, y: 0.5)
        stripe.endPoint = CGPoint(x: 1, y: 0.5)
        stripe.colors = [
            color.withAlphaComponent(0).cgColor,
            color.withAlphaComponent(0.65).cgColor,
            color.withAlphaComponent(0).cgColor
        ]
        stripe.setAffineTransform(CGAffineTransform(rotationAngle: 0.35))

        let y = frame.height / 2
        let start = CGPoint(x: -stripeWidth, y: y)
        let end = CGPoint(x: frame.width + stripeWidth, y: y)
        // Bitince görünmesin diye son yeri tuşun dışında.
        stripe.position = end
        container.addSublayer(stripe)

        let move = CABasicAnimation(keyPath: "position")
        move.fromValue = NSValue(cgPoint: start)
        move.toValue = NSValue(cgPoint: end)
        move.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        run(stripe, [move], duration: s.effectDuration)

        DispatchQueue.main.asyncAfter(deadline: .now() + s.effectDuration + 0.05) { [weak container] in
            container?.removeFromSuperlayer()
        }
    }

    // MARK: Zıplama

    /// Tuşun kendisi küçülüp esneyerek eski boyuna döner.
    private func bounce(keyView: KeyView, settings s: KeyboardSettings) {
        let animation = CAKeyframeAnimation(keyPath: "transform.scale")
        animation.values = [1.0, 0.86, 1.08, 0.97, 1.0]
        animation.keyTimes = [0.0, 0.25, 0.55, 0.8, 1.0]
        animation.duration = s.effectDuration
        keyView.layer.removeAnimation(forKey: "fxBounce")
        keyView.layer.add(animation, forKey: "fxBounce")
    }

    // MARK: Renk dalgası

    /// Basılan tuştan çevreye doğru, uzaklığa göre gecikmeli renk yayılır.
    private func wave(from source: KeyView, host: KeyboardView, settings s: KeyboardSettings) {
        let origin = CGPoint(x: source.frame.midX, y: source.frame.midY)
        let reach = max(source.frame.height * 3.2, 100)
        let a = s.theme.neonColorA
        let b = s.theme.neonColorB

        for other in host.keyViews.flatMap({ $0 }) where other !== source {
            let center = CGPoint(x: other.frame.midX, y: other.frame.midY)
            let distance = hypot(center.x - origin.x, center.y - origin.y)
            guard distance < reach else { continue }

            let t = Double(distance / reach)
            let color = RGBAColor(
                red: a.red + (b.red - a.red) * t,
                green: a.green + (b.green - a.green) * t,
                blue: a.blue + (b.blue - a.blue) * t
            ).uiColor

            let layer = CAShapeLayer()
            layer.frame = other.frame
            layer.path = UIBezierPath(
                roundedRect: layer.bounds,
                cornerRadius: CGFloat(s.keyCornerRadius)
            ).cgPath
            layer.fillColor = color.withAlphaComponent(0.55).cgColor
            layer.opacity = 0
            overlay.layer.addSublayer(layer)

            let pulse = CAKeyframeAnimation(keyPath: "opacity")
            pulse.values = [0.0, 1.0, 0.0]
            pulse.keyTimes = [0.0, 0.3, 1.0]

            let delay = t * s.effectDuration * 0.6
            run(layer, [pulse], duration: s.effectDuration * 0.8, delay: delay)
        }
    }

    // MARK: Yardımcılar

    private func fade(from: Float, to: Float) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = from
        animation.toValue = to
        return animation
    }

    /// Animasyonları çalıştırır, bitince katmanı siler.
    private func run(_ layer: CALayer, _ animations: [CAAnimation], duration: Double, delay: Double = 0) {
        animations.forEach { $0.duration = duration }

        let group = CAAnimationGroup()
        group.animations = animations
        group.duration = duration
        group.beginTime = CACurrentMediaTime() + delay
        layer.add(group, forKey: "fx")

        DispatchQueue.main.asyncAfter(deadline: .now() + delay + duration + 0.05) { [weak layer] in
            layer?.removeFromSuperlayer()
        }
    }
}
