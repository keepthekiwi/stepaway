import AppKit

/// Der Satz auf dem schwarzen Bildschirm. Ohne eigenen gilt der mitgelieferte in der gewählten Sprache.
enum Message {
    static let longest = 120
    static var standard: String { L("Go away, let me work in peace.", "Geh weg, lass mich in Ruhe arbeiten.") }

    static var own: String {
        get { clean(UserDefaults.standard.string(forKey: "message") ?? "") }
        set { UserDefaults.standard.set(clean(newValue), forKey: "message") }
    }
    /// Wie er auf dem Bildschirm steht. Der mitgelieferte bricht nach dem Komma um.
    static var current: String { own.isEmpty ? standard.replacingOccurrences(of: ", ", with: ",\n") : own }

    static func clean(_ text: String) -> String {
        String(text.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(longest))
    }

    /// Lange Sätze werden kleiner, damit sie auf den Bildschirm passen.
    static func fontSize(for text: String, width: CGFloat) -> CGFloat {
        width / 20 * min(1, sqrt(45 / CGFloat(max(1, text.count))))
    }
}

/// Inhalt des Einstellungsfensters: der eigene Satz, die Fotos und die Bitte um einen Kaffee.
final class SettingsView: NSStackView {
    let field = NSTextField(string: Message.own)
    private let days = NSPopUpButton()
    private let path = NSTextField(labelWithString: "")
    private let problem = SettingsView.hint("")
    var resized: (() -> Void)? // damit das Fenster mitwächst
    private var folder = Storage.folder { didSet { showFolder() } }

    /// „defaults write local.stepaway hideCoffee -bool YES“ blendet die Bitte aus.
    init(showsCoffee: Bool = !UserDefaults.standard.bool(forKey: "hideCoffee")) {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 6
        let width: CGFloat = 340

        field.placeholderString = Message.standard
        field.widthAnchor.constraint(equalToConstant: width).isActive = true
        let title = NSTextField(labelWithString: L("Message on the black screen", "Spruch auf dem schwarzen Bildschirm"))
        field.setAccessibilityLabel(title.stringValue)
        let empty = Self.hint(L("Leave it empty to use the original message.", "Leer lassen für den ursprünglichen Spruch."))

        for n in 1...Storage.longestDays { days.addItem(withTitle: n == 1 ? L("1 day", "1 Tag") : L("\(n) days", "\(n) Tage")) }
        days.selectItem(at: Storage.days - 1)
        let keep = NSTextField(labelWithString: L("Delete photos after", "Fotos löschen nach"))
        days.setAccessibilityLabel(keep.stringValue)
        let keepRow = NSStackView(views: [keep, days])

        path.lineBreakMode = .byTruncatingMiddle
        path.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        path.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let change = NSButton(title: L("Change…", "Ändern …"), target: self, action: #selector(chooseFolder))
        change.setAccessibilityLabel(L("Change photo folder", "Foto-Ordner ändern"))
        let folderRow = NSStackView(views: [NSTextField(labelWithString: L("Folder", "Ordner")), path, change])
        folderRow.widthAnchor.constraint(equalToConstant: width).isActive = true
        problem.textColor = .systemRed
        problem.isHidden = true

        [title, field, empty, keepRow, folderRow, problem].forEach(addArrangedSubview)
        setCustomSpacing(20, after: empty)
        showFolder()

        if showsCoffee {
            let text = NSMutableAttributedString(string: L("Like this tool? I’d love a coffee: ",
                                                           "Gefällt dir das Tool? Dann würde ich mich über einen Kaffee freuen: "),
                                                 attributes: [.foregroundColor: NSColor.labelColor])
            text.append(NSAttributedString(string: "paypal.me/keepthekiwi",
                                           attributes: [.link: URL(string: "https://paypal.me/keepthekiwi")!]))
            text.addAttribute(.font, value: NSFont.systemFont(ofSize: NSFont.systemFontSize), range: NSRange(location: 0, length: text.length))
            let coffee = NSTextField(wrappingLabelWithString: "")
            coffee.allowsEditingTextAttributes = true // sonst ist der Link nicht anklickbar
            coffee.isSelectable = true
            coffee.attributedStringValue = text
            coffee.preferredMaxLayoutWidth = width
            coffee.widthAnchor.constraint(equalToConstant: width).isActive = true
            setCustomSpacing(20, after: folderRow)
            setCustomSpacing(20, after: problem)
            addArrangedSubview(coffee)
        }
        frame.size = fittingSize
    }

    func save() {
        Message.own = field.stringValue
        Storage.days = days.indexOfSelectedItem + 1
        if folder.path != Storage.folder.path { Storage.folder = folder }
    }

    private func showFolder() {
        path.stringValue = (folder.path as NSString).abbreviatingWithTildeInPath
        path.toolTip = folder.path
    }

    @objc private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = folder
        panel.prompt = L("Choose", "Auswählen")
        guard panel.runModal() == .OK, let chosen = panel.url else { return }
        let works = Storage.canWrite(to: chosen)
        problem.stringValue = works ? "" : L("\(appName) can’t save there. Choose another folder.",
                                             "Dort kann \(appName) nicht speichern. Nimm einen anderen Ordner.")
        problem.isHidden = works
        if works { folder = chosen }
        frame.size = fittingSize
        resized?()
    }

    private static func hint(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        return label
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }
}
