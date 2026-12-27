import AppKit

/// Die Einstellungen in einem gewöhnlichen Fenster. Ein Hinweisfenster von macOS zeigt immer ein Symbol, und hier gibt es keins.
final class SettingsWindow: NSPanel, NSWindowDelegate {
    private let settings: SettingsView
    private let box = NSStackView()
    private let scroll = NSScrollView()
    private lazy var height = scroll.heightAnchor.constraint(equalToConstant: 0)
    private static let edge: CGFloat = 20

    /// Fängt oben an, damit beim Scrollen der Anfang zuerst zu sehen ist.
    private final class Page: NSView { override var isFlipped: Bool { true } }

    init(_ settings: SettingsView) {
        self.settings = settings
        super.init(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        title = L("Settings", "Einstellungen")
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        delegate = self

        let save = NSButton(title: L("Save", "Sichern"), target: self, action: #selector(saveClicked))
        save.keyEquivalent = "\r"
        let cancel = NSButton(title: L("Cancel", "Abbrechen"), target: self, action: #selector(cancelClicked))
        cancel.keyEquivalent = "\u{1b}"
        let buttons = NSStackView(views: [NSView(), cancel, save])

        box.orientation = .vertical
        box.alignment = .leading
        box.spacing = 18
        box.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: Self.edge, right: 0)
        box.setViews([scroll, buttons], in: .top)
        buttons.edgeInsets = NSEdgeInsets(top: 0, left: Self.edge, bottom: 0, right: Self.edge)

        let page = Page()
        page.addSubview(settings)
        scroll.documentView = page
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        [page, settings].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            settings.topAnchor.constraint(equalTo: page.topAnchor, constant: Self.edge),
            settings.leadingAnchor.constraint(equalTo: page.leadingAnchor, constant: Self.edge),
            settings.trailingAnchor.constraint(equalTo: page.trailingAnchor, constant: -Self.edge),
            settings.bottomAnchor.constraint(equalTo: page.bottomAnchor, constant: -4), // Platz für den Rahmen des gewählten Felds
            page.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            page.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            scroll.widthAnchor.constraint(equalTo: page.widthAnchor),
            buttons.widthAnchor.constraint(equalTo: scroll.widthAnchor),
            height,
        ])
        contentView = box
        settings.resized = { [weak self] in self?.fit() }
        initialFirstResponder = settings.field
        fit()
    }

    private func fit() {
        let room = (screen ?? .main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1024, height: 700)
        let old = frame
        height.constant = Self.contentHeight(settings.fittingSize.height + Self.edge + 4, on: room.height)
        box.layoutSubtreeIfNeeded()
        setContentSize(box.fittingSize)
        guard isVisible else { return }
        // Oben bleibt es stehen, unten rutscht es nicht vom Bildschirm.
        setFrameOrigin(NSPoint(x: old.minX, y: max(old.maxY - frame.height, room.minY)))
    }

    /// Passt nicht alles auf den Bildschirm, wird der Inhalt gescrollt. „Sichern“ bleibt immer zu sehen.
    static func contentHeight(_ wanted: CGFloat, on screen: CGFloat) -> CGFloat { min(wanted, max(200, screen - 110)) }

    /// Wartet, bis gesichert oder abgebrochen wurde.
    func run() -> NSApplication.ModalResponse {
        center()
        NSApp.activate(ignoringOtherApps: true)
        defer { orderOut(nil) }
        return NSApp.runModal(for: self)
    }

    @objc private func saveClicked() { NSApp.stopModal(withCode: .OK) }
    @objc private func cancelClicked() { NSApp.stopModal(withCode: .cancel) }
    func windowShouldClose(_ sender: NSWindow) -> Bool { cancelClicked(); return false }
}
