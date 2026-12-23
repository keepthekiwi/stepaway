import AppKit

/// Deckt einen Bildschirm komplett schwarz ab, über allen anderen Fenstern und in jedem Space.
final class BlackWindow: NSPanel {
    private let message = NSStackView()
    private let eye: EyeView
    private let text = NSTextField(wrappingLabelWithString: Message.current)
    private var nearness = Nearness.none
    private var hideMessage: Timer?

    init(screen: NSScreen) {
        eye = EyeView(width: screen.frame.width / 11)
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
        message.translatesAutoresizingMaskIntoConstraints = false
        guard let contentView else { return }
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
    func person(at gaze: CGPoint, _ new: Nearness) {
        let old = nearness
        nearness = new
        eye.look(at: gaze, animated: eye.isOpen)
        eye.isAlarmed = new == .veryClose
        if old < .inFront, new >= .inFront { showMessage() } else if old != new { refresh() }
    }

    private func refresh() {
        let showsText = hideMessage != nil, showsEye = showsText || nearness > .none
        if showsEye { eye.open() } else { eye.close() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            eye.animator().alphaValue = showsEye ? 1 : 0
            text.animator().alphaValue = showsText ? 1 : 0
        }
    }

    override func close() {
        hideMessage?.invalidate()
        eye.close()
        super.close()
    }

    override var canBecomeKey: Bool { true }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
