import AppKit
import os

/// Die Zeilen für Telegram in den Einstellungen.
final class TelegramSettings: NSStackView, NSTextFieldDelegate {
    private let isOn = NSButton(checkboxWithTitle: L("Send photos to me on Telegram", "Fotos an mich per Telegram senden"), target: nil, action: nil)
    private let listens = NSButton(checkboxWithTitle: L("Take a photo when I send “Photo”", "Foto machen, wenn ich „Foto“ schreibe"), target: nil, action: nil)
    private let beeps = NSButton(checkboxWithTitle: L("Sound a loud beep when I send “Beep”", "Lauter Piepton, wenn ich „Piep“ schreibe"), target: nil, action: nil)
    private let alarms = NSButton(checkboxWithTitle: L("Sound a loud alarm when I send “Alarm”", "Lauter Alarm, wenn ich „Alarm“ schreibe"), target: nil, action: nil)
    private let token = NSSecureTextField()
    private let connect = NSButton(title: L("Connect", "Verbinden"), target: nil, action: nil)
    private let howTo = NSButton(title: L("How to", "Anleitung"), target: nil, action: nil)
    private let guide: NSTextField
    private let status = NSTextField(wrappingLabelWithString: "")
    private var account = Telegram.account
    var changed: (() -> Void)?
    private var attempt: OSAllocatedUnfairLock<Bool>? // `false`: niemand wartet mehr auf die Verbindung

    init(width: CGFloat) {
        guide = Self.guide(width: width)
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 6
        isOn.state = account?.isOn == true ? .on : .off
        listens.state = account?.listens == true ? .on : .off
        beeps.state = account?.beeps == true ? .on : .off
        beeps.toolTip = L("Plays one beep from your Mac’s built-in speakers at full volume for 1 second, even if the sound is off.",
                          "Spielt 1 Sekunde lang einen Piepton in voller Lautstärke aus den eingebauten Lautsprechern, auch wenn der Ton aus ist.")
        alarms.state = account?.alarms == true ? .on : .off
        alarms.toolTip = L("Plays a siren from your Mac’s built-in speakers at full volume for 10 seconds, even if the sound is off.",
                           "Spielt 10 Sekunden lang eine Sirene in voller Lautstärke aus den eingebauten Lautsprechern, auch wenn der Ton aus ist.")
        token.stringValue = account?.token ?? ""
        token.placeholderString = L("Your bot’s token", "Zugangscode deines Bots")
        token.setAccessibilityLabel(token.placeholderString)
        connect.target = self
        connect.action = #selector(connectClicked)
        token.delegate = self
        howTo.target = self
        howTo.action = #selector(howToClicked)
        howTo.setButtonType(.pushOnPushOff) // bleibt gedrückt, solange die Schritte zu sehen sind
        howTo.setAccessibilityLabel(L("How to set up Telegram", "Anleitung für Telegram"))
        guide.isHidden = true
        let top = NSStackView(views: [isOn, NSView(), howTo]), row = NSStackView(views: [token, connect])
        [top, row].forEach { $0.widthAnchor.constraint(equalToConstant: width).isActive = true }
        status.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        status.preferredMaxLayoutWidth = width
        status.widthAnchor.constraint(equalToConstant: width).isActive = true
        [top, row, status, listens, beeps, alarms, guide].forEach(addArrangedSubview)
        setCustomSpacing(12, after: alarms)
        if let account, account.token == Telegram.rejected { show(Telegram.rejectedText, isProblem: true) }
        else if let account { show(L("Connected to \(account.name).", "Verbunden mit \(account.name).")) }
        else { showEmpty() }
        updateSwitch()
    }

    private static var steps: [String] { [
        L("Open @BotFather in Telegram.",
          "Öffne @BotFather in Telegram."),
        L("Send /newbot and pick a name and a username that ends in “bot”.",
          "Schick /newbot und such einen Namen und einen Benutzernamen aus. Der Benutzername muss auf „bot“ enden."),
        L("Copy the token BotFather sends you and paste it into the field above.",
          "Kopier den Zugangscode von BotFather und füg ihn oben ins Feld ein."),
        L("Click “Connect”. StepAway will show you a six-digit number.",
          "Klick auf „Verbinden“. Nachtwache zeigt dir eine sechsstellige Zahl."),
        L("Open your new bot in Telegram and send it that number.",
          "Öffne deinen neuen Bot in Telegram und schick ihm die Zahl."),
        L("Once your name appears, check “Take a photo when I send ‘Photo’” if you want to request photos. For a short warning, check “Sound a loud beep when I send ‘Beep’”, and for the siren, check “Sound a loud alarm when I send ‘Alarm’”.",
          "Sobald dein Name erscheint, setz den Haken bei „Foto machen, wenn ich ‚Foto‘ schreibe“, falls du Fotos anfordern willst. Für eine kurze Warnung setz den Haken bei „Lauter Piepton, wenn ich ‚Piep‘ schreibe“, für die Sirene bei „Lauter Alarm, wenn ich ‚Alarm‘ schreibe“."),
        L("Click “Save”. Now you can send “Photo”, “Beep” or “Alarm” to your bot, depending on what you checked. “Help” shows you the list.",
          "Klick auf „Sichern“. Jetzt kannst du deinem Bot „Foto“, „Piep“ oder „Alarm“ schreiben, je nachdem, wo du den Haken gesetzt hast. „Help“ zeigt dir die Liste."),
    ] }

    /// Die Schritte zum eigenen Bot. Der Name @BotFather ist ein Link, damit niemand bei einem falschen Konto landet.
    private static func guide(width: CGFloat) -> NSTextField {
        let indent = NSMutableParagraphStyle()
        indent.headIndent = 16
        indent.tabStops = [NSTextTab(textAlignment: .left, location: 16)]
        indent.paragraphSpacing = 4
        let lines = steps.enumerated().map { "\($0.offset + 1).\t\($0.element)" }
        let warning = L("Keep your token to yourself. Anyone who has it can control your bot.",
                        "Gib den Zugangscode niemandem. Wer ihn hat, kann deinen Bot steuern.")
        let text = NSMutableAttributedString(string: (lines + [warning]).joined(separator: "\n"), attributes: [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.labelColor, .paragraphStyle: indent])
        let all = text.string as NSString
        text.addAttribute(.link, value: URL(string: "https://t.me/BotFather")!, range: all.range(of: "@BotFather"))
        text.addAttribute(.paragraphStyle, value: NSParagraphStyle.default, range: all.range(of: warning))
        let label = NSTextField(wrappingLabelWithString: "")
        label.allowsEditingTextAttributes = true // sonst ist der Link nicht anklickbar
        label.isSelectable = true
        label.attributedStringValue = text
        label.preferredMaxLayoutWidth = width
        label.widthAnchor.constraint(equalToConstant: width).isActive = true
        return label
    }

    func stopWaiting() { attempt?.withLock { $0 = false } }

    @objc private func howToClicked() {
        guide.isHidden = howTo.state != .on
        changed?()
    }

    func controlTextDidChange(_ notification: Notification) {
        stopWaiting()
        connect.isEnabled = true
        updateSwitch()
        if let account, account.token == typed { show(L("Connected to \(account.name).", "Verbunden mit \(account.name).")) }
        else if typed.isEmpty { showEmpty() }
        else { show(L("Now click “Connect”.", "Klick jetzt auf „Verbinden“.")) }
    }

    /// Einschalten geht erst mit einer Verbindung, die zum Zugangscode im Feld passt.
    private func updateSwitch() { [isOn, listens, beeps, alarms].forEach { $0.isEnabled = account != nil && account?.token == typed } }

    private func showEmpty() {
        show(L("Not connected yet. “How to” shows you how to connect.", "Noch nicht verbunden. Unter „Anleitung“ stehen die Schritte."))
    }

    private var typed: String { token.stringValue.trimmingCharacters(in: .whitespacesAndNewlines) }

    @objc private func connectClicked() {
        connect.isEnabled = false
        show(L("Connecting …", "Verbinde …"))
        let used = typed, code = Telegram.newCode()
        stopWaiting()
        let attempt = OSAllocatedUnfairLock(initialState: true)
        self.attempt = attempt
        let waiting = { [weak self] (bot: String) in
            onMain { if attempt.withLock({ $0 }) { self?.show(L("Send \(code) to @\(bot) in Telegram now.", "Schick jetzt \(code) an @\(bot) in Telegram."), isImportant: true) } }
        }
        Telegram.connect(token: used, code: code, hello: L("StepAway is connected.", "Nachtwache ist verbunden."), isWanted: { attempt.withLock { $0 } }, waiting: waiting) { result in
            onMain { [self] in
                guard attempt.withLock({ $0 }) else { return } // Fenster zu oder inzwischen ein anderer Zugangscode
                connect.isEnabled = true
                switch result {
                case .success(let new):
                    Telegram.rejected = nil
                    if account?.token != new.token { [listens, beeps, alarms].forEach { $0.state = .off } } // gilt für jeden Bot neu
                    account = new
                    isOn.state = .on
                    updateSwitch()
                    show(L("Connected to \(new.name). Click Save.", "Verbunden mit \(new.name). Klick noch auf „Sichern“."))
                case .failure(.wrongToken):
                    show(L("Telegram doesn’t accept this token.", "Diesen Zugangscode nimmt Telegram nicht an."), isProblem: true)
                case .failure(.unreachable), .failure(.busy):
                    show(L("Telegram can’t be reached right now. Check your internet and VPN, then try again.",
                           "Telegram ist gerade nicht erreichbar. Prüf dein Internet und dein VPN und versuch es noch mal."), isProblem: true)
                case .failure(.noMessageYet):
                    show(L("No number came through. Click “Connect” again.", "Es kam keine Zahl an. Klick noch mal auf „Verbinden“."), isProblem: true)
                case .failure(.other(let text)):
                    show(L("That didn’t work: \(text)", "Das hat nicht geklappt: \(text)"), isProblem: true)
                }
            }
        }
    }

    /// Ein leeres Feld löscht den Zugangscode vom Mac. Steht dort einer ohne Verbindung, bleibt alles, wie es war.
    /// Liefert `false`, wenn es sich nicht sichern ließ.
    func save() -> Bool {
        if typed.isEmpty { Telegram.account = nil; return Telegram.account == nil }
        guard var new = account, new.token == typed else { return true }
        new.isOn = isOn.state == .on
        new.listens = listens.state == .on
        new.beeps = beeps.state == .on
        new.alarms = alarms.state == .on
        Telegram.account = new
        return Telegram.account == new
    }

    private func show(_ text: String, isProblem: Bool = false, isImportant: Bool = false) {
        status.isSelectable = isImportant // damit sich die Zahl kopieren lässt
        status.font = isImportant ? .boldSystemFont(ofSize: NSFont.systemFontSize) : .systemFont(ofSize: NSFont.smallSystemFontSize)
        status.stringValue = text
        status.textColor = isProblem ? .systemRed : isImportant ? .labelColor : .secondaryLabelColor
        changed?()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }
}
