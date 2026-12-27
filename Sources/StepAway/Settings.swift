import AppKit

/// Der Satz auf dem schwarzen Bildschirm. Ohne eigenen gilt der mitgelieferte in der gewählten Sprache.
enum Message {
    static let longest = 120
    /// In den Einstellungen lässt er sich ganz abstellen. Das Auge bleibt.
    static var isShown: Bool {
        get { UserDefaults.standard.object(forKey: "showsMessage") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "showsMessage") }
    }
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

/// Inhalt des Einstellungsfensters: der eigene Satz, die Fotos, Telegram, die Sprache und die Bitte um einen Kaffee.
final class SettingsView: NSStackView {
    let field = NSTextField(string: Message.own)
    /// Antwort des Fensters, wenn „Testfoto machen“ geklickt wurde.
    static let testPhoto = NSApplication.ModalResponse(rawValue: 4711)
    private let takesPhotos = NSButton(checkboxWithTitle: L("Take photos", "Fotos machen"), target: nil, action: nil)
    private let showsMessage = NSButton(checkboxWithTitle: L("Message on the black screen", "Spruch auf dem schwarzen Bildschirm"), target: nil, action: nil)
    private let firstPhoto = NSPopUpButton()
    private let deletesOwn = NSButton(checkboxWithTitle: L("Delete recent photos when you unlock", "Letzte Fotos beim Entsperren löschen"), target: nil, action: nil)
    private let language = NSPopUpButton()
    private let days = NSPopUpButton()
    private let cameraTime = NSPopUpButton()
    private let reach = NSPopUpButton()
    private let sensitivity = NSSlider()
    private let percent = NSTextField(labelWithString: "")
    private let reachView = ReachView()
    private var ownPercent = Reach.Mode.ownPercent
    private let telegram = TelegramSettings(width: 340)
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
        showsMessage.state = Message.isShown ? .on : .off
        showsMessage.target = self
        showsMessage.action = #selector(messageSwitched)
        field.setAccessibilityLabel(showsMessage.title)
        messageSwitched()
        let empty = Self.hint(L("Leave it empty to use the original message.", "Leer lassen für den ursprünglichen Spruch."))

        takesPhotos.state = UserDefaults.standard.bool(forKey: "photos") ? .on : .off
        firstPhoto.addItems(withTitles: FirstPhoto.choices.map(FirstPhoto.name))
        firstPhoto.selectItem(withTitle: FirstPhoto.name(FirstPhoto.wait))
        let firstLabel = NSTextField(labelWithString: L("First photo", "Erstes Foto"))
        firstPhoto.setAccessibilityLabel(firstLabel.stringValue)
        let firstRow = NSStackView(views: [firstLabel, firstPhoto])
        deletesOwn.state = OwnReturn.isOn ? .on : .off
        deletesOwn.toolTip = L("Deletes photos from the last 15 seconds before you unlock. New photos wait that long before they go to Telegram.",
                               "Löscht die Fotos der letzten 15 Sekunden vor dem Entsperren. So lange warten neue Fotos auch, bevor sie an Telegram gehen.")
        let test = NSButton(title: L("Take a Test Photo", "Testfoto machen"), target: self, action: #selector(testClicked))
        let photoRow = NSStackView(views: [takesPhotos, NSView(), test])
        photoRow.widthAnchor.constraint(equalToConstant: width).isActive = true

        cameraTime.addItem(withTitle: L("Always on", "Immer an"))
        for n in 1...PowerPlan.longestTouchMinutes { cameraTime.addItem(withTitle: PowerPlan.saverName + L(", \(n) min", ", \(n) Min.")) }
        cameraTime.selectItem(at: PowerPlan.touchMinutes)
        cameraTime.toolTip = L("In Power Saver, the camera stays off until someone uses the mouse or keyboard.",
                               "Im Energiesparmodus bleibt die Kamera aus, bis jemand Maus oder Tasten benutzt.")
        let cameraLabel = NSTextField(labelWithString: L("Camera", "Kamera"))
        cameraTime.setAccessibilityLabel(cameraLabel.stringValue)
        let cameraRow = NSStackView(views: [cameraLabel, cameraTime])

        reach.addItems(withTitles: Reach.Mode.allCases.map(\.name))
        reach.selectItem(withTitle: Reach.Mode.current.name)
        reach.target = self
        reach.action = #selector(modeChosen)
        let reachLabel = NSTextField(labelWithString: L("Range", "Reichweite"))
        reach.setAccessibilityLabel(reachLabel.stringValue)
        let reachRow = NSStackView(views: [reachLabel, reach])
        sensitivity.minValue = Double(Reach.range.lowerBound)
        sensitivity.maxValue = Double(Reach.range.upperBound)
        sensitivity.target = self
        sensitivity.action = #selector(sensitivityMoved)
        let sensitivityLabel = NSTextField(labelWithString: L("Sensitivity", "Empfindlichkeit"))
        sensitivity.setAccessibilityLabel(sensitivityLabel.stringValue)
        percent.alignment = .right
        percent.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        percent.widthAnchor.constraint(equalToConstant: 46).isActive = true
        let sensitivityRow = NSStackView(views: [sensitivityLabel, sensitivity, percent])
        sensitivityRow.widthAnchor.constraint(equalToConstant: width).isActive = true
        reachView.setAccessibilityElement(false) // der Regler sagt dasselbe

        language.addItems(withTitles: Language.allCases.map(\.name))
        language.selectItem(withTitle: Language.current.name)
        let languageLabel = NSTextField(labelWithString: L("Language", "Sprache"))
        language.setAccessibilityLabel(languageLabel.stringValue)
        let languageRow = NSStackView(views: [languageLabel, language])

        for n in 1...Storage.longestDays { days.addItem(withTitle: n == 1 ? L("1 day", "1 Tag") : L("\(n) days", "\(n) Tage")) }
        days.selectItem(at: Storage.days - 1)
        let keep = NSTextField(labelWithString: L("Delete photos after", "Fotos löschen nach"))
        days.setAccessibilityLabel(keep.stringValue)
        let keepRow = NSStackView(views: [keep, days])

        path.lineBreakMode = .byTruncatingMiddle
        path.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        path.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let change = NSButton(title: L("Change", "Ändern"), target: self, action: #selector(chooseFolder))
        change.setAccessibilityLabel(L("Change photo folder", "Foto-Ordner ändern"))
        let folderRow = NSStackView(views: [NSTextField(labelWithString: L("Folder", "Ordner")), path, change])
        folderRow.widthAnchor.constraint(equalToConstant: width).isActive = true
        problem.textColor = .systemRed
        problem.isHidden = true

        [showsMessage, field, empty, photoRow, firstRow, deletesOwn, reachRow, sensitivityRow, reachView, cameraRow, keepRow, folderRow, problem, telegram, languageRow].forEach(addArrangedSubview)
        setCustomSpacing(20, after: empty)
        setCustomSpacing(20, after: folderRow)
        setCustomSpacing(14, after: deletesOwn)
        setCustomSpacing(14, after: reachView)
        modeChosen()
        setCustomSpacing(20, after: problem)
        setCustomSpacing(20, after: telegram)
        telegram.changed = { [weak self] in
            guard let self else { return }
            frame.size = fittingSize
            resized?()
        }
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
            setCustomSpacing(20, after: languageRow)
            addArrangedSubview(coffee)
        }
        frame.size = fittingSize
    }

    /// Liefert `false`, wenn sich die Telegram-Einstellungen nicht sichern ließen.
    func save() -> Bool {
        Message.own = field.stringValue
        let isSaved = telegram.save()
        UserDefaults.standard.set(takesPhotos.state == .on, forKey: "photos")
        Message.isShown = showsMessage.state == .on
        FirstPhoto.wait = FirstPhoto.choices[firstPhoto.indexOfSelectedItem]
        OwnReturn.isOn = deletesOwn.state == .on
        Language.choose(Language.allCases[language.indexOfSelectedItem])
        Storage.days = days.indexOfSelectedItem + 1
        Reach.Mode.current = mode
        Reach.Mode.ownPercent = ownPercent
        PowerPlan.touchMinutes = cameraTime.indexOfSelectedItem
        if folder.path != Storage.folder.path { Storage.folder = folder }
        return isSaved
    }

    /// Das Fenster ist zu.
    func closed() { telegram.stopWaiting() }

    private func showFolder() {
        path.stringValue = (folder.path as NSString).abbreviatingWithTildeInPath
        path.toolTip = folder.path
    }

    @objc private func messageSwitched() { field.isEnabled = showsMessage.state == .on }

    private var mode: Reach.Mode { Reach.Mode.allCases[reach.indexOfSelectedItem] }

    @objc private func modeChosen() { showPercent(mode == .own ? ownPercent : mode.reach.percent) }

    /// Wer am Regler zieht, stellt selbst ein, egal welcher Modus gerade gewählt ist.
    @objc private func sensitivityMoved() {
        ownPercent = Int((sensitivity.doubleValue / 5).rounded()) * 5
        reach.selectItem(withTitle: Reach.Mode.own.name)
        showPercent(ownPercent)
    }

    private func showPercent(_ value: Int) {
        sensitivity.integerValue = value
        percent.stringValue = L("\(value)%", "\(value) %")
        sensitivity.setAccessibilityValueDescription(percent.stringValue)
        reachView.percent = value
    }

    /// Schließt das Fenster erst, damit das Testfoto schon im gewählten Ordner landet.
    @objc private func testClicked() { NSApp.stopModal(withCode: Self.testPhoto) }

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
