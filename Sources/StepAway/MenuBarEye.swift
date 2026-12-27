import AppKit

/// Das Auge in der Menüleiste: Klick aktiviert sofort, Rechtsklick oder ⌃-Klick öffnet das Menü.
final class MenuBarEye: NSObject {
    let menu = NSMenu()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let clicked: () -> Void
    private var button: NSStatusBarButton? { item.button }

    init(clicked: @escaping () -> Void) {
        self.clicked = clicked
        super.init()
        button?.target = self
        button?.action = #selector(pressed)
        button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        rename()
    }

    /// Name und Hinweis in der gewählten Sprache. VoiceOver kennt keinen Rechtsklick und bekommt das Menü als Aktion.
    func rename() {
        button?.setAccessibilityCustomActions([NSAccessibilityCustomAction(name: L("Open Menu", "Menü öffnen"), target: self, selector: #selector(openMenuAction))])
        button?.image = NSImage(systemSymbolName: "eye.fill", accessibilityDescription: appName)
        button?.toolTip = L("Click to activate. Right-click for the menu.", "Klick: aktivieren. Rechtsklick: Menü.")
    }

    static func opensMenu(_ event: NSEvent?) -> Bool {
        event?.type == .rightMouseUp || (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true)
    }

    @objc private func pressed() { if Self.opensMenu(NSApp.currentEvent) { openMenu() } else { clicked() } }

    @objc private func openMenuAction() -> Bool {
        onMain { [weak self] in self?.openMenu() }
        return true
    }

    private func openMenu() {
        // Mit gesetztem Menü ginge auch der einfache Klick dorthin. Darum hängt es nur dran, solange es offen ist.
        item.menu = menu
        button?.performClick(nil)
        item.menu = nil
    }
}
