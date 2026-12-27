import AppKit

/// Deckt einen Bildschirm komplett schwarz ab, über allen anderen Fenstern und in jedem Space.
final class BlackWindow: NSPanel {
    private let message = NSStackView()
    private let eye: EyeView
    private let glow = CALayer()
    private let waves: Waves?
    private let text = NSTextField(wrappingLabelWithString: Message.current)
    private var nearness = Nearness.none
    private var hideMessage: Timer?
    private var steady: CGFloat = 0 // so hell leuchtet der Bildschirm, wenn gerade kein Foto entsteht
    private var endFlash: Timer?
    private var endWaves: Timer?
    var changed: (() -> Void)?
    /// Gerade ist mehr zu sehen als Schwarz.
    var showsSomething: Bool { hideMessage != nil || nearness > .none || light > 0.01 || endWaves != nil }

    init(screen: NSScreen) {
        eye = EyeView(width: screen.frame.width / 11)
        waves = screen.isBuiltIn ? Waves(screen: screen) : nil
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        setFrame(screen.frame, display: true)
        backgroundColor = .black
        isOpaque = true
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        buildMessage(width: screen.frame.width)
    }

    /// Ein Auge und ein Satz, mitten auf dem Schwarz. Unsichtbar, bis jemand kommt oder etwas anfasst.
    private func buildMessage(width: CGFloat) {
        let bold = NSFont.systemFont(ofSize: Message.fontSize(for: Message.current, width: width), weight: .heavy)
        text.font = bold.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 0) } ?? bold
        text.textColor = .white
        text.alignment = .center
        text.isSelectable = false
        text.preferredMaxLayoutWidth = width * 0.66

        message.orientation = .vertical
        message.spacing = width / 40
        message.setViews([eye, text], in: .center)
        eye.alphaValue = 0
        text.alphaValue = 0
        text.isHidden = !Message.isShown // dann sitzt das Auge allein in der Mitte
        message.translatesAutoresizingMaskIntoConstraints = false
        guard let contentView else { return }
        contentView.wantsLayer = true
        glow.frame = contentView.bounds
        glow.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        glow.backgroundColor = .black
        contentView.layer?.addSublayer(glow)
        if let waves { contentView.layer?.addSublayer(waves) }
        contentView.addSubview(message)
        NSLayoutConstraint.activate([
            message.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            message.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            text.widthAnchor.constraint(lessThanOrEqualToConstant: width * 0.66),
        ])
    }

    /// Zeigt den Satz für 4 Sekunden. Wird weiter getippt, bleibt er entsprechend länger stehen.
    func showMessage() {
        hideMessage?.invalidate()
        let timer = Timer(timeInterval: 4, repeats: false) { [weak self] _ in
            self?.hideMessage = nil
            self?.refresh()
        }
        RunLoop.main.add(timer, forMode: .common)
        hideMessage = timer
        refresh()
    }

    /// Solange jemand in der Nähe ist, schaut das Auge hin. Kommt die Person vor den Mac, erscheint der Satz dazu.
    func person(at gaze: CGPoint, _ new: Nearness, light: CGFloat) {
        let old = nearness, oldLight = steady
        nearness = new
        steady = light
        eye.look(at: gaze, animated: eye.isOpen)
        eye.isAlarmed = new == .veryClose
        if old < .inFront, new >= .inFront { showMessage() } else if old != new || oldLight != light { refresh() }
    }

    /// Macht den Bildschirm fürs Foto weiß. Kommt keins, geht das Licht nach 2 Sekunden von selbst wieder aus.
    func flash() {
        endFlash?.invalidate()
        let timer = Timer(timeInterval: 2, repeats: false) { [weak self] _ in self?.lightsOut() }
        RunLoop.main.add(timer, forMode: .common)
        endFlash = timer
        refresh()
    }

    /// Nur wenn es wirklich ein Foto gibt, laufen die Wellen.
    func photoTaken(saved: Bool) {
        lightsOut()
        guard saved, let waves else { return }
        endWaves?.invalidate()
        let timer = Timer(timeInterval: Waves.duration, repeats: false) { [weak self] _ in
            self?.endWaves = nil
            self?.changed?()
        }
        RunLoop.main.add(timer, forMode: .common)
        endWaves = timer
        changed?()
        waves.run(color: light > 0.5 ? CGColor(gray: 0.1, alpha: 1) : EyeView.yellow)
    }

    private func lightsOut() {
        guard endFlash != nil else { return }
        endFlash?.invalidate()
        endFlash = nil
        refresh()
    }

    private var light: CGFloat { endFlash != nil ? 1 : steady }

    private func shine() {
        eye.isOnLight = light > 0.3
        CATransaction.begin()
        CATransaction.setAnimationDuration(endFlash != nil ? 0.1 : 0.6)
        glow.backgroundColor = CGColor(gray: light, alpha: 1)
        CATransaction.commit()
    }

    private func refresh() {
        changed?()
        shine()
        let showsText = hideMessage != nil, showsEye = showsText || nearness > .none
        if showsEye { eye.open() } else { eye.close() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            eye.animator().alphaValue = showsEye ? 1 : 0
            text.animator().alphaValue = showsText ? 1 : 0
        }
    }

    override func close() {
        changed = nil
        [hideMessage, endFlash, endWaves].forEach { $0?.invalidate() }
        eye.close()
        super.close()
    }

    override var canBecomeKey: Bool { true }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
