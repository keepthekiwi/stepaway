import AppKit
import AVFoundation
import Carbon.HIToolbox

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum State {
        case off
        case asking   // macOS fragt gerade nach der Kamera
        case testing  // Testfoto läuft
        case black    // Bildschirme sind schwarz
        case locked   // Sperrbildschirm ist da, das Schwarzbild ist weg
    }

    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let camera = Camera()
    private let screenLock = ScreenLock()
    private var state = State.off
    private var windows: [BlackWindow] = []
    private let keyCatcher = KeyCatcher()
    private var missedKeys = MissedKeys()
    private var keyCode = KeyCode()
    private var unlockKey = "g"
    private var eventMonitor: Any?
    private var watchdog: Timer?
    private var awake: NSObjectProtocol?
    private var hotkey: EventHotKeyRef?
    private var blackSince: TimeInterval = 0
    private var noFocusSince: TimeInterval?
    private var lastModifiers: NSEvent.ModifierFlags = []
    private var mouse = MouseWatch(at: .zero)
    private var lockRequested: TimeInterval?     // Sperren ausgelöst, aber noch nicht bestätigt
    private var lockedSince: TimeInterval?       // gesperrt, aber das Anmeldefenster fehlt noch
    private var triedDisplayOff = false
    private var lockFailed = false
    private var lostKeyboard = false
    private var cameraAccess = Camera.Access.off
    private var activateNext = false             // Aktivieren gewünscht, während noch ein Testfoto läuft
    private var camerasStopping = 0
    private var photos: [URL] = []               // seit der letzten Zusammenfassung
    private var notes: [String] = []             // was nach der Rückkehr zu melden ist
    private var previousApp: NSRunningApplication?

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var defaults: UserDefaults { .standard }

    // MARK: Start

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["photos": true])
        status.button?.image = NSImage(systemSymbolName: "eye.fill", accessibilityDescription: appName)
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        NSApp.mainMenu = Self.editMenu
        camera.onPerson = { [weak self] gaze, nearness in self?.windows.forEach { $0.person(at: gaze, nearness) } }
        registerHotkey()
        cleanUp()
        Timer.scheduledTimer(withTimeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in self?.cleanUp() }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // „open -a StepAway --args -activate YES“ aktiviert direkt, zum Beispiel für Kurzbefehle.
        if defaults.bool(forKey: "activate") { activate(userIsHere: false) } else { showStartDialog() }
    }

    private func cleanUp() { DispatchQueue.global(qos: .utility).async { Storage.allFolders.forEach { Cleanup.deleteOld(in: $0) } } }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if state == .off, NSApp.modalWindow == nil { showStartDialog() }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        state == .black ? .terminateCancel : .terminateNow
    }

    private func showStartDialog() {
        let key = UnlockKey.current.uppercased()
        let start = hotkey == nil
            ? L("To activate, click the eye in the menu bar and choose Activate Now.",
                "Aktivieren: auf das Auge in der Menüleiste klicken und „Jetzt aktivieren“ wählen.")
            : L("To activate, press ⌃⌥⌘G or use the eye in the menu bar.", "Aktivieren: ⌃⌥⌘G oder über das Auge in der Menüleiste.")
        let back = L("To come back, press \(key) three times quickly.", "Zurück: dreimal zügig hintereinander \(key) drücken.")
        let wrong = defaults.bool(forKey: "photos")
            ? L("A wrong key takes a photo. The second one locks your Mac.",
                "Eine falsche Taste macht ein Foto, die zweite sperrt deinen Mac.")
            : L("The second wrong key locks your Mac.", "Die zweite falsche Taste sperrt deinen Mac.")
        if ask(L("\(appName) is ready", "\(appName) ist bereit"), [start, back, wrong].joined(separator: "\n"),
               [L("Activate Now", "Jetzt aktivieren"), L("Later", "Später")]) == .alertFirstButtonReturn {
            activate(userIsHere: true)
        }
    }

    private func registerHotkey() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            onMain { (NSApp.delegate as? AppDelegate)?.activationRequested(userIsHere: false) }
            return noErr
        }, 1, &type, nil, nil)
        let error = RegisterEventHotKey(UInt32(kVK_ANSI_G), UInt32(controlKey | optionKey | cmdKey),
                                        EventHotKeyID(signature: 0x53544157, id: 1), GetApplicationEventTarget(), 0, &hotkey)
        if error != noErr { hotkey = nil; NSLog("StepAway: shortcut is taken (\(error))") }
    }

    /// Wer das Kürzel drückt, geht vielleicht sofort weg. Deshalb darf nichts das Aktivieren aufhalten:
    /// kein offener Hinweis, kein Testfoto und keine Kamera, die noch anhält.
    private func activationRequested(userIsHere: Bool) {
        switch state {
        case .black, .locked: break
        case .testing: activateNext = true
        case .asking: state = .off; activate(userIsHere: false)
        case .off:
            guard NSApp.modalWindow != nil else { activate(userIsHere: userIsHere); return }
            // In den Einstellungen kann über dem Fenster noch die Ordnerauswahl offen sein. Dann eins nach dem anderen.
            var tries = 0
            let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] timer in
                tries += 1
                if NSApp.modalWindow != nil, tries < 10 { NSApp.abortModal(); return }
                timer.invalidate()
                self?.activate(userIsHere: userIsHere)
            }
            RunLoop.main.add(timer, forMode: .common)
            NSApp.abortModal()
        }
    }

    // MARK: Menü

    /// Unsichtbar, aber ohne dieses Menü gingen Kopieren und Einsetzen im Textfeld nicht.
    private static var editMenu: NSMenu {
        let edit = NSMenu()
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let item = NSMenuItem(), main = NSMenu()
        item.submenu = edit
        main.addItem(item)
        return main
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let start = add(menu, L("Activate Now", "Jetzt aktivieren"), #selector(menuActivate), key: hotkey == nil ? "" : "g")
        start.keyEquivalentModifierMask = [.control, .option, .command]
        menu.addItem(.separator())
        add(menu, L("Take Photos", "Fotos machen"), #selector(menuPhotos))
            .state = defaults.bool(forKey: "photos") ? .on : .off
        add(menu, L("Take a Test Photo", "Testfoto machen"), #selector(menuTest))
        add(menu, L("Show Photos", "Fotos anzeigen"), #selector(menuFolder))
        menu.addItem(.separator())

        let keys = NSMenu()
        for letter in UnlockKey.letters {
            let item = add(keys, letter.uppercased(), #selector(menuKey))
            item.representedObject = letter
            item.state = letter == UnlockKey.current ? .on : .off
        }
        addSubmenu(menu, L("Key That Brings You Back (Press 3 Times)", "Taste zum Zurückkommen (3-mal drücken)"), keys)

        let languages = NSMenu()
        for language in Language.allCases {
            let item = add(languages, language.name, #selector(menuLanguage))
            item.representedObject = language.rawValue
            item.state = language == Language.current ? .on : .off
        }
        addSubmenu(menu, L("Language", "Sprache"), languages)
        add(menu, L("Settings…", "Einstellungen …"), #selector(menuSettings))
        menu.addItem(.separator())
        add(menu, L("Quit \(appName)", "\(appName) beenden"), #selector(menuQuit), key: "q")
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    private func addSubmenu(_ menu: NSMenu, _ title: String, _ submenu: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        menu.addItem(item)
    }

    @objc private func menuActivate() { activationRequested(userIsHere: true) }
    @objc private func menuPhotos() { defaults.set(!defaults.bool(forKey: "photos"), forKey: "photos") }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    @objc private func menuKey(_ item: NSMenuItem) {
        if let letter = item.representedObject as? String { UnlockKey.current = letter }
    }

    @objc private func menuLanguage(_ item: NSMenuItem) {
        guard let language = (item.representedObject as? String).flatMap(Language.init) else { return }
        Language.choose(language)
        status.button?.image?.accessibilityDescription = appName
    }

    @objc private func menuSettings() {
        guard state == .off, NSApp.modalWindow == nil else { return }
        let settings = SettingsView()
        if ask(L("Settings", "Einstellungen"), "", [L("Save", "Sichern"), L("Cancel", "Abbrechen")], with: settings) == .alertFirstButtonReturn {
            settings.save()
            cleanUp()
        }
    }

    @objc private func menuFolder() {
        let folder = Storage.folder
        try? Storage.create(folder)
        NSWorkspace.shared.open(folder)
    }

    @objc private func menuTest() {
        guard state == .off, NSApp.modalWindow == nil else { return }
        switch Camera.access {
        case .missing: ask(L("No built-in camera", "Keine eingebaute Kamera"), Self.noCamera, ["OK"])
        case .denied: reportDenied()
        case .notAsked: askForCamera { [self] allowed in if allowed { takeTestPhoto() } else { reportDenied() } }
        case .off, .allowed: takeTestPhoto()
        }
    }

    private func takeTestPhoto() {
        state = .testing
        camera.takeTestPhoto { [self] result in
            state = .off
            if startWaitingActivation() { return }
            if let photo = result.photo { NSWorkspace.shared.open(photo) }
            ask(result.photo == nil ? L("Test photo failed", "Testfoto fehlgeschlagen")
                                    : L("Test photo saved", "Testfoto gespeichert"), result.text(), ["OK"])
        }
    }

    // MARK: Kameraerlaubnis

    private static var noCamera: String {
        L("\(appName) only uses the camera built into your Mac, and it couldn’t find one. Everything else works without photos.",
          "\(appName) nutzt nur die eingebaute Kamera deines Macs und hat keine gefunden. Alles andere geht auch ohne Fotos.")
    }

    private func askForCamera(then: @escaping (Bool) -> Void) {
        state = .asking
        AVCaptureDevice.requestAccess(for: .video) { allowed in
            onMain { [self] in
                guard state == .asking else { return } // inzwischen per Kürzel aktiviert
                state = .off
                then(allowed)
            }
        }
    }

    private func reportDenied() {
        if ask(L("No camera access", "Kein Kamerazugriff"),
               L("To get photos, allow camera access in System Settings > Privacy & Security > Camera.",
                 "Für Fotos erlaube den Zugriff in den Systemeinstellungen unter Datenschutz & Sicherheit > Kamera."),
               [L("Open System Settings", "Systemeinstellungen öffnen"), L("Close", "Schließen")]) == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
        }
    }

    // MARK: Aktivieren

    /// Nur wer gerade auf „Jetzt aktivieren“ geklickt hat, wird vorher nach der Kamera gefragt.
    /// In allen anderen Fällen wird es sofort schwarz, notfalls ohne Fotos.
    private func activate(userIsHere: Bool) {
        guard state == .off else { return }
        if userIsHere, defaults.bool(forKey: "photos"), Camera.access == .notAsked {
            askForCamera { [self] _ in goBlack() }
        } else {
            goBlack()
        }
    }

    private func startWaitingActivation() -> Bool {
        guard activateNext else { return false }
        activateNext = false
        activate(userIsHere: false)
        return true
    }

    private func goBlack() {
        state = .black
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front == .current ? nil : front
        noFocusSince = nil
        lastModifiers = NSEvent.modifierFlags
        mouse = MouseWatch(at: NSEvent.mouseLocation)
        cameraAccess = defaults.bool(forKey: "photos") ? Camera.access : .off
        lockRequested = nil
        lockedSince = nil
        lockFailed = false
        lostKeyboard = false
        keyCode = KeyCode()
        unlockKey = UnlockKey.current
        blackSince = now
        awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled, .idleDisplaySleepDisabled],
                                                      reason: "StepAway is active")
        eventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .keyUp, .flagsChanged, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]) { [weak self] event in
            guard let self, state == .black else { return event }
            switch event.type {
            case .keyDown:
                missedKeys.keyArrived()
                pressed(event)
            case .leftMouseDown, .rightMouseDown, .otherMouseDown: touched()
            case .flagsChanged: // ⌘, ⇧, ⌥ oder ⌃ neu gedrückt. Loslassen und Feststelltaste zählen nicht.
                let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control, .function])
                if !modifiers.subtracting(lastModifiers).isEmpty { touched() }
                lastModifiers = modifiers
                return event
            default: break
            }
            return nil // alles schlucken, auch ⌘Q
        }
        NSApp.presentationOptions = Self.restrictions
        buildWindows()
        NSCursor.hide()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.watch() }
        RunLoop.main.add(timer, forMode: .common) // läuft auch weiter, wenn ein Hinweis offen ist
        watchdog = timer
        if cameraAccess == .allowed { camera.start() }
    }

    // MARK: Schwarz bleiben

    private static let restrictions: NSApplication.PresentationOptions = [
        .hideDock, .hideMenuBar, .disableAppleMenu, .disableProcessSwitching,
        .disableForceQuit, .disableSessionTermination, .disableHideApplication]

    // Die Einschränkungen greifen nur, solange die App vorn ist. Darum beim Aktivwerden neu setzen
    // und bei Fokusverlust sofort zurückholen, statt auf den Timer zu warten.
    func applicationDidBecomeActive(_ notification: Notification) {
        guard state == .black else { return }
        NSApp.presentationOptions = []
        NSApp.presentationOptions = Self.restrictions
    }

    func applicationDidResignActive(_ notification: Notification) {
        onMain { [self] in if state == .black, !isMacLocked { takeFocus() } }
    }

    @objc private func screensChanged() {
        if state == .black { buildWindows() }
    }

    private func buildWindows() {
        let old = windows
        windows = NSScreen.screens.map(BlackWindow.init)
        windows.forEach { $0.orderFrontRegardless() }
        old.forEach { $0.close() }
        takeFocus()
    }

    private func takeFocus() {
        NSApp.activate(ignoringOtherApps: true)
        keyCatcher.grab()
    }

    private var isMacLocked: Bool { screenLock.isLocked(trustAnnouncement: state == .locked || lockRequested != nil) }

    private func watch() {
        if cameraAccess == .allowed { camera.reviveIfNeeded() }
        switch state {
        case .locked:
            if !isMacLocked { // mit Passwort oder Touch ID entsperrt
                camera.note("unlocked")
                finish()
            }
        case .black:
            if isMacLocked {
                let since = lockedSince ?? now
                lockedSince = since
                if screenLock.loginWindowIsShown || now - since > 8 { showLockScreen() }
                return
            }
            lockedSince = nil
            if mouse.hasMoved(to: NSEvent.mouseLocation), !isJustActivated { showMessage() }
            checkLockRequest()
            keepFocus()
            checkMissedKeys()
        case .off, .asking, .testing: break
        }
    }

    private func keepFocus() {
        if NSApp.isActive, keyCatcher.isKeyWindow {
            noFocusSince = nil
            if lockRequested == nil { keyCatcher.grab() } // vielleicht hat sie trotzdem jemand anders
            return
        }
        // Ohne Tastaturfokus käme die Taste nie an. Statt den Mac offen zu lassen, wird er dann gesperrt.
        // Nur wenn auch das nicht klappt, öffnet die App, damit niemand ausgesperrt bleibt.
        let since = noFocusSince ?? now
        noFocusSince = since
        if now - since > 5, lockRequested == nil {
            if lockFailed { finish(); return }
            lostKeyboard = true
            requestLock()
        }
        takeFocus()
    }

    /// Hält ein anderes Programm die Tastatur trotz allem fest, kommt man nur noch über die Sperre zurück.
    private func checkMissedKeys() {
        if isJustActivated { missedKeys = MissedKeys(); return }
        guard lockRequested == nil, !lockFailed, missedKeys.isTooMany() else { return }
        missedKeys = MissedKeys()
        lostKeyboard = true
        requestLock()
    }

    // MARK: Tasten

    /// Wer beim Aktivieren noch tippt oder klickt, ist kein Besuch.
    private var isJustActivated: Bool { now - blackSince < 2 }

    private func touched() {
        if isJustActivated { return }
        camera.touched()
        showMessage()
    }

    private func showMessage() { windows.forEach { $0.showMessage() } }

    private func pressed(_ event: NSEvent) {
        guard !event.isARepeat, lockRequested == nil else { return } // gedrückt halten zählt nicht
        let plain = event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        let isRight = plain && UnlockKey.matches(unlockKey, typed: event.charactersIgnoringModifiers, position: event.keyCode)
        if !isRight {
            if isJustActivated { return }
            touched()
        }
        switch keyCode.press(isRight: isRight, at: event.timestamp) {
        case .open: finish()
        case .lock: requestLock()
        case .none: break
        }
    }

    // MARK: Sperren

    private func requestLock() {
        lockRequested = now
        triedDisplayOff = false
        NSLog("StepAway: locking the Mac")
        screenLock.lock()
    }

    private func checkLockRequest() {
        guard let since = lockRequested else { return }
        // Die Sperre greift sofort, Apples Anmeldefenster braucht aber manchmal rund 5 Sekunden.
        if now - since > 15 {
            // Sperren klappt nicht: schwarz bleiben und die Taste wieder zulassen, statt auszusperren.
            NSLog("StepAway: the Mac could not be locked")
            if !lockFailed {
                notes.append(L("Your Mac couldn’t be locked. The screens stayed black instead.",
                               "Dein Mac ließ sich nicht sperren. Die Bildschirme blieben stattdessen schwarz."))
            }
            lockFailed = true
            lockRequested = nil
            keyCode = KeyCode()
        } else if now - since > 8, !triedDisplayOff {
            triedDisplayOff = true
            screenLock.turnDisplayOff()
        }
    }

    /// Erst wenn das Anmeldefenster da ist, verschwindet das Schwarzbild. Es würde sonst das
    /// Passwortfeld verdecken. Kamera und Wachhalten laufen weiter, der Bildschirm darf ausgehen.
    private func showLockScreen() {
        state = .locked
        lockRequested = nil
        if lostKeyboard {
            lostKeyboard = false
            notes.append(L("Another app kept the keyboard, so \(appName) locked your Mac to be safe.",
                           "Ein anderes Programm hielt die Tastatur fest. Deshalb hat \(appName) deinen Mac zur Sicherheit gesperrt."))
        }
        removeWindows()
        let old = awake
        awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled],
                                                      reason: "StepAway is active (locked)")
        if let old { ProcessInfo.processInfo.endActivity(old) }
        camera.note("locked")
    }

    // MARK: Zurück zum Normalzustand

    private func removeWindows() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
        NSApp.presentationOptions = []
        NSCursor.unhide()
        keyCatcher.orderOut(nil)
        windows.forEach { $0.close() }
        windows = []
    }

    private func finish() {
        guard state == .black || state == .locked else { return }
        if state == .black { removeWindows() }
        watchdog?.invalidate()
        watchdog = nil
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = nil

        // Die Kamera hält im Hintergrund an, das dauert bis zu 2 Sekunden. Wer in dieser Zeit wieder
        // aktiviert, hat sofort Schwarz und bekommt die Meldung beim nächsten Mal.
        state = .off
        guard cameraAccess == .allowed else {
            onMain { [self] in if state == .off { summarize(nil) } }
            return
        }
        camerasStopping += 1
        camera.stop { [self] new, report in
            camerasStopping -= 1
            photos += new
            if let problem = report.problem { notes.append(problem) }
            if state == .off, camerasStopping == 0 { summarize(report) }
        }
    }

    /// Sagt nach der Rückkehr, was war. Gab es nichts zu melden, geht es ohne Hinweis weiter.
    private func summarize(_ report: Camera.Report?) {
        let photos = photos, notes = notes
        self.photos = []
        self.notes = []
        var title = L("No photo taken", "Kein Foto aufgenommen")
        var text = notes
        var action: (name: String, run: () -> Void)?

        if !photos.isEmpty {
            title = photos.count == 1 ? L("1 photo taken", "1 Foto aufgenommen")
                                      : L("\(photos.count) photos taken", "\(photos.count) Fotos aufgenommen")
            text.insert(L("Someone was close to your Mac while you were away. Your own return counts, too.",
                          "Während du weg warst, war jemand nah an deinem Mac. Deine eigene Rückkehr zählt mit."), at: 0)
            action = (L("Show", "Ansehen"), { NSWorkspace.shared.activateFileViewerSelecting(photos) })
        } else if let report {
            if report.problem == nil { text.append(report.text) }
        } else if cameraAccess == .notAsked || cameraAccess == .denied {
            text.append(L("\(appName) isn’t allowed to use the camera yet.", "\(appName) darf die Kamera noch nicht benutzen."))
            action = (L("Set Up Camera…", "Kamera einrichten …"), { [self] in menuTest() })
        } else if cameraAccess == .missing, !defaults.bool(forKey: "toldNoCamera") {
            defaults.set(true, forKey: "toldNoCamera")
            text.append(Self.noCamera)
        } else if !notes.isEmpty {
            title = L("While you were away", "Während du weg warst")
        }

        guard !text.isEmpty else { giveFocusBack(); return }
        let answer = ask(title, text.joined(separator: "\n\n"), [action?.name, L("Close", "Schließen")].compactMap { $0 })
        if answer == .abort { // per Kürzel gleich wieder aktiviert: die Meldung kommt beim nächsten Mal
            self.photos = photos + self.photos
            self.notes = notes + self.notes
            return
        }
        if let action, answer == .alertFirstButtonReturn { action.run() } else { giveFocusBack() }
    }

    private func giveFocusBack() {
        if let previousApp {
            NSApp.yieldActivation(to: previousApp)
            previousApp.activate(from: .current)
        } else {
            NSApp.hide(nil)
        }
    }

    @discardableResult
    private func ask(_ title: String, _ text: String, _ buttons: [String],
                     with view: SettingsView? = nil) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        buttons.forEach { alert.addButton(withTitle: $0) }
        if let view {
            alert.accessoryView = view
            view.resized = { [weak alert] in alert?.layout() }
            alert.window.initialFirstResponder = view.field
        }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }
}

/// Führt etwas auf dem Haupt-Thread aus, auch während ein Hinweis offen ist. Mit DispatchQueue.main
/// ginge das nicht: Öffnet ein Block dort einen Hinweis, wartet alles Weitere, bis er geschlossen ist.
func onMain(_ block: @escaping () -> Void) {
    RunLoop.main.perform(inModes: [.common], block: block)
    CFRunLoopWakeUp(CFRunLoopGetMain())
}
