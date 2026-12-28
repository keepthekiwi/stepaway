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

    private lazy var eye = MenuBarEye { [weak self] in self?.activationRequested(userIsHere: true) }
    private let camera = Camera()
    private let screenLock = ScreenLock()
    private let listener = TelegramListener()
    private let backlight = Backlight()
    private let alarm = Alarm()
    private var endSignals: [DispatchSourceSignal] = []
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
    private var lockedByKeys: Date?              // seit dem Aktivieren haben falsche Tasten den Mac gesperrt
    private var lockedSince: TimeInterval?       // gesperrt, aber das Anmeldefenster fehlt noch
    private var triedDisplayOff = false
    private var lockFailed = false
    private var lostKeyboard = false
    private var cameraAccess = Camera.Access.off
    private var camerasStopping = 0
    private var photos: [URL] = []               // seit der letzten Zusammenfassung
    private var asleepSince: Date?               // der Mac schläft trotz Wachhalten, etwa zugeklappt
    private var notes: [String] = []             // was nach der Rückkehr zu melden ist
    private var previousApp: NSRunningApplication?
    private weak var settingsWindow: SettingsWindow?

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var defaults: UserDefaults { .standard }

    // MARK: Start

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["photos": true])
        backlight.recover()
        brightenWhenKilled()
        eye.menu.delegate = self
        NSApp.mainMenu = Self.editMenu
        camera.onPerson = { [weak self] gaze, nearness, light in self?.windows.forEach { $0.person(at: gaze, nearness, light: light) } }
        camera.onFlash = { [weak self] in self?.windows.forEach { $0.flash() } }
        camera.onPhoto = { [weak self] saved in self?.windows.forEach { $0.photoTaken(saved: saved) } }
        listener.onRequest = { [weak self] in self?.received($0, from: $1) }
        listener.restart()
        registerHotkey()
        cleanUp()
        Timer.scheduledTimer(withTimeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in self?.cleanUp() }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        if defaults.bool(forKey: "isBlack") {
            defaults.removeObject(forKey: "isBlack")
            notes.append(L("\(appName) stopped unexpectedly while your screens were black. Your Mac may have been open.",
                           "\(appName) wurde unerwartet beendet, während die Bildschirme schwarz waren. Dein Mac war danach vielleicht offen."))
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(fallsAsleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(wakesUp), name: NSWorkspace.didWakeNotification, object: nil)
        // „open -a StepAway --args -activate YES“ aktiviert direkt, zum Beispiel für Kurzbefehle.
        if defaults.bool(forKey: "activate") {
            activate(userIsHere: false)
        } else if !Self.isLoginLaunch(NSAppleEventManager.shared().currentAppleEvent) || !notes.isEmpty {
            showStartDialog()
        }
    }

    /// Öffnet macOS die App bei der Anmeldung, reicht das Auge in der Menüleiste. Nur eine Warnung kommt auch dann.
    static func isLoginLaunch(_ event: NSAppleEventDescriptor?) -> Bool {
        event?.eventID == AEEventID(kAEOpenApplication)
            && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    private func cleanUp() { DispatchQueue.global(qos: .utility).async { Storage.allFolders.forEach { Cleanup.deleteOld(in: $0) } } }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if state == .off, NSApp.modalWindow == nil { showStartDialog() }
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        state == .black ? .terminateCancel : .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) { alarm.stop(); backlight.restore() }

    /// Auch wer die App von außen beendet, etwa macOS beim Abmelden, soll keinen dunklen Bildschirm und keinen lauten Ton zurückbekommen.
    private func brightenWhenKilled() {
        endSignals = [SIGTERM, SIGINT, SIGHUP].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
            source.setEventHandler { [backlight, alarm] in
                alarm.restoreVolume()
                backlight.recover() // nimmt den gemerkten Wert und braucht den Haupt-Thread nicht
                exit(0)
            }
            source.resume()
            return source
        }
    }

    private func showStartDialog() {
        let key = UnlockKey.current.uppercased(), warnings = notes
        notes = []
        let start = hotkey == nil
            ? L("To activate, click the eye in the menu bar. Right-click it for the menu.",
                "Aktivieren: auf das Auge in der Menüleiste klicken. Rechtsklick öffnet das Menü.")
            : L("To activate, click the eye in the menu bar or press ⌃⌘W. Right-click the eye for the menu.",
                "Aktivieren: auf das Auge in der Menüleiste klicken oder ⌃⌘W. Rechtsklick öffnet das Menü.")
        let back = L("To come back, press \(key) three times quickly.", "Zurück: dreimal zügig hintereinander \(key) drücken.")
        let wrong = defaults.bool(forKey: "photos") && [.allowed, .notAsked].contains(Camera.access)
            ? L("A wrong key takes a photo. The second one locks your Mac.",
                "Eine falsche Taste macht ein Foto, die zweite sperrt deinen Mac.")
            : L("The second wrong key locks your Mac.", "Die zweite falsche Taste sperrt deinen Mac.")
        let answer = ask(L("\(appName) is ready", "\(appName) ist bereit"), (warnings + [[start, back, wrong].joined(separator: "\n")]).joined(separator: "\n\n"),
               [L("Activate Now", "Jetzt aktivieren"), L("Later", "Später")])
        if answer == .abort { notes = warnings + notes } // per Kürzel aktiviert, vielleicht ungelesen
        if answer == .alertFirstButtonReturn { activate(userIsHere: true) }
    }

    private func registerHotkey() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            onMain { (NSApp.delegate as? AppDelegate)?.activationRequested(userIsHere: false) }
            return noErr
        }, 1, &type, nil, nil)
        let error = RegisterEventHotKey(UInt32(kVK_ANSI_W), UInt32(controlKey | cmdKey),
                                        EventHotKeyID(signature: 0x53544157, id: 1), GetApplicationEventTarget(), 0, &hotkey)
        if error != noErr { hotkey = nil; NSLog("StepAway: shortcut is taken (\(error))") }
    }

    /// Wer das Kürzel drückt, geht vielleicht sofort weg. Deshalb darf nichts das Aktivieren aufhalten:
    /// kein offener Hinweis, kein Testfoto und keine Kamera, die noch anhält.
    private func activationRequested(userIsHere: Bool) {
        switch state {
        case .black, .locked: break
        case .testing, .asking: state = .off; activate(userIsHere: false) // ein laufendes Testfoto bricht die Kamera ab
        case .off: closeDialogs { [self] in activate(userIsHere: userIsHere) }
        }
    }

    /// Schließt offene Hinweise und Fenster, ohne etwas zu sichern, und macht dann weiter.
    private func closeDialogs(then next: @escaping () -> Void) {
        guard NSApp.modalWindow != nil else { next(); return }
        // In den Einstellungen kann über dem Fenster noch die Ordnerauswahl offen sein. Dann eins nach dem anderen.
        var tries = 0
        let timer = Timer(timeInterval: 0.2, repeats: true) { timer in
            tries += 1
            if NSApp.modalWindow != nil, tries < 10 { NSApp.abortModal(); return }
            timer.invalidate()
            next()
        }
        RunLoop.main.add(timer, forMode: .common)
        NSApp.abortModal()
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
        // Von allein sperrt macOS die Einträge, solange irgendein Hinweis offen ist.
        menu.autoenablesItems = false
        add(menu, L("Show Photos", "Fotos anzeigen"), #selector(menuFolder))

        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: L("Range", "Reichweite")))
        // Sind die Einstellungen offen, wird dort gewählt. Sonst überschriebe „Sichern“ die Wahl aus dem Menü.
        let isFree = settingsWindow == nil
        for mode in Reach.Mode.allCases {
            let item = add(menu, mode.menuName, #selector(menuMode))
            item.representedObject = mode.rawValue
            item.state = mode == .current ? .on : .off
            item.isEnabled = isFree
        }
        menu.addItem(.separator())
        let saver = add(menu, PowerPlan.saverName, #selector(menuSaver))
        saver.state = PowerPlan.touchMinutes > 0 ? .on : .off
        saver.isEnabled = isFree
        let telegram = add(menu, L("Send Photos to Telegram", "Fotos per Telegram senden"), #selector(menuTelegram))
        telegram.state = Telegram.account?.isOn == true ? .on : .off
        telegram.isEnabled = isFree
        menu.addItem(.separator())
        let keys = NSMenu()
        keys.autoenablesItems = false
        for letter in UnlockKey.letters {
            let item = add(keys, letter.uppercased(), #selector(menuKey))
            item.representedObject = letter
            item.state = letter == UnlockKey.current ? .on : .off
        }
        addSubmenu(menu, L("Key That Brings You Back (Press 3 Times)", "Taste zum Zurückkommen (3-mal drücken)"), keys)

        add(menu, L("Settings", "Einstellungen"), #selector(menuSettings)).isEnabled = state == .off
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

    /// Ohne das bewirken die Einträge nichts, solange ein Hinweis offen ist.
    @objc var worksWhenModal: Bool { true }

    @objc private func menuQuit() { closeDialogs { NSApp.terminate(nil) } }

    @objc private func menuMode(_ item: NSMenuItem) {
        if let mode = (item.representedObject as? String).flatMap(Reach.Mode.init) { Reach.Mode.current = mode }
    }

    @objc private func menuSaver() { PowerPlan.toggleSaver() }

    /// Schaltet nur das Senden um. Ohne Verbindung geht es erst in die Einstellungen.
    @objc private func menuTelegram() {
        guard var account = Telegram.account else { menuSettings(); return }
        account.isOn.toggle()
        Telegram.account = account
        if Telegram.account != account { closeDialogs { [self] in telegramNotSaved() } }
    }

    private func telegramNotSaved() {
        ask(L("Not saved", "Nicht gesichert"), L("The Telegram settings couldn’t be saved. Your previous settings are still in use.",
            "Die Telegram-Einstellungen ließen sich nicht sichern. Deine bisherigen Einstellungen gelten weiter."), ["OK"])
    }

    @objc private func menuKey(_ item: NSMenuItem) {
        if let letter = item.representedObject as? String { UnlockKey.current = letter }
    }

    @objc private func menuSettings() {
        if let settingsWindow { NSApp.activate(ignoringOtherApps: true); settingsWindow.makeKeyAndOrderFront(nil); return }
        closeDialogs { [self] in showSettings() }
    }

    private func showSettings() {
        guard state == .off, NSApp.modalWindow == nil else { return }
        let settings = SettingsView()
        listener.stop() // beim Verbinden fragt sonst zweimal jemand nach denselben Nachrichten
        defer { listener.restart() }
        let window = SettingsWindow(settings)
        settingsWindow = window
        let answer = window.run()
        settingsWindow = nil
        settings.closed()
        guard answer == .OK || answer == SettingsView.testPhoto else { return }
        let isSaved = settings.save()
        eye.rename()
        cleanUp()
        if !isSaved { telegramNotSaved() }
        if answer == SettingsView.testPhoto { takeTestPhotoIfAllowed() }
    }

    @objc private func menuFolder() {
        let folder = Storage.folder
        try? Storage.create(folder)
        NSWorkspace.shared.open(folder)
    }

    private func takeTestPhotoIfAllowed() {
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
            guard state == .testing else { return } // inzwischen aktiviert
            state = .off
            if let photo = result.photo { NSWorkspace.shared.open(photo) }
            ask(result.photo == nil ? L("Test photo failed", "Testfoto fehlgeschlagen")
                                    : L("Test photo saved", "Testfoto gespeichert"), result.text(), ["OK"])
        }
    }

    // MARK: Foto, Piep und Alarm auf Zuruf

    private func received(_ request: TelegramListener.Request, from account: Telegram.Account) {
        switch request {
        case .help: Telegram.reply(TelegramListener.help(for: account), to: account)
        case .tooOld: Telegram.reply(L("Your request is more than 2 minutes old. Your Mac was asleep or offline, or Settings was open. Send it again.",
                       "Deine Anfrage ist älter als 2 Minuten. Dein Mac hat geschlafen, war offline oder die Einstellungen waren offen. Schick sie noch mal."), to: account)
        case .alarm:
            Telegram.reply(alarm.start(.siren) ? L("The alarm is sounding for 10 seconds.", "Der Alarm läuft, 10 Sekunden lang.")
                                         : L("The alarm didn’t work. Your Mac couldn’t play any sound.", "Der Alarm hat nicht geklappt. Dein Mac konnte keinen Ton abspielen."), to: account)
        case .beep:
            let isSirenOn = alarm.isSirenOn // die ist lauter und länger, der Piep käme nicht durch
            Telegram.reply(!alarm.start(.beep) ? L("The beep didn’t work. Your Mac couldn’t play any sound.", "Der Piepton hat nicht geklappt. Dein Mac konnte keinen Ton abspielen.")
                           : isSirenOn ? L("The alarm is already sounding, so there was no extra beep.", "Der Alarm läuft gerade, darum kam kein extra Piepton.")
                           : L("Your Mac just beeped.", "Dein Mac hat gepiept."), to: account)
        case .photo:
            guard Camera.access == .allowed else {
                Telegram.reply(L("StepAway can’t find the built-in camera or doesn’t have permission to use it.", "Nachtwache findet die eingebaute Kamera nicht oder darf sie nicht benutzen."), to: account)
                return
            }
            camera.takeRequestedPhoto { photo in
                if let photo { Telegram.send(photo, askedBy: account) }
                else { Telegram.reply(L("The photo didn’t work this time. Send “Photo” again.", "Das Foto hat gerade nicht geklappt. Schreib noch mal „Foto“."), to: account) }
            }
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

    private func goBlack() {
        state = .black
        defaults.set(true, forKey: "isBlack")
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front == .current ? nil : front
        noFocusSince = nil
        lastModifiers = NSEvent.modifierFlags
        mouse = MouseWatch(at: NSEvent.mouseLocation)
        cameraAccess = defaults.bool(forKey: "photos") ? Camera.access : .off
        lockRequested = nil
        lockedByKeys = nil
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
                if !event.isARepeat { missedKeys.keyArrived() } // Wiederholungen zählt macOS auch nicht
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
        if cameraAccess == .allowed { camera.start(touchMinutes: PowerPlan.touchMinutes) } else { camera.stopTestPhoto() }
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

    @objc private func fallsAsleep() {
        asleepSince = state == .black || state == .locked ? Date() : nil
        if asleepSince != nil { Telegram.stopWaiting() } // vielleicht klappt gerade jemand das MacBook zu und nimmt es mit
    }

    /// Im Schlaf arbeitet nichts und die Kamera sieht niemanden. Das soll nicht unbemerkt bleiben.
    @objc private func wakesUp() {
        guard let since = asleepSince else { return }
        asleepSince = nil
        let minutes = max(1, Int((Date().timeIntervalSince(since) / 60).rounded()))
        notes.append(L("Your Mac was asleep for about \(minutes) min. During that time it did nothing and took no photos.",
                       "Dein Mac hat etwa \(minutes) Min. geschlafen. In der Zeit hat er nichts gemacht und keine Fotos aufgenommen."))
    }

    @objc private func screensChanged() {
        if state == .black { buildWindows(); return }
        // War das MacBook bei der Rückkehr zugeklappt, wird es erst jetzt wieder hell.
        backlight.restore()
        backlight.recover()
    }

    private func buildWindows() {
        let old = windows
        windows = NSScreen.screens.map(BlackWindow.init)
        windows.forEach { $0.changed = { [weak self] in self?.updateBacklight() } }
        windows.forEach { $0.orderFrontRegardless() }
        old.forEach { $0.close() }
        takeFocus()
    }

    private func takeFocus() {
        NSApp.activate(ignoringOtherApps: true)
        keyCatcher.grab()
    }

    private var isMacLocked: Bool { screenLock.isLocked(trustAnnouncement: state == .locked || lockRequested != nil) }

    private static let anyInput = CGEventType(rawValue: ~0)! // Maus, Trackpad oder Tastatur, auch am Sperrbildschirm

    private func watch() {
        if cameraAccess == .allowed {
            camera.adapt(to: PowerPlan.current)
            camera.reviveIfNeeded()
        }
        switch state {
        case .locked:
            if CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: Self.anyInput) < 1 { camera.noticed() }
            if !isMacLocked { // mit Passwort oder Touch ID entsperrt
                camera.note("unlocked")
                finish()
            }
        case .black:
            defer { updateBacklight() }
            if isMacLocked {
                let since = lockedSince ?? now
                lockedSince = since
                if screenLock.loginWindowIsShown || now - since > 8 { showLockScreen() }
                return
            }
            lockedSince = nil
            if windows.map(\.frame) != NSScreen.screens.map(\.frame) { buildWindows() } // Meldung über neuen Bildschirm verpasst
            if mouse.hasMoved(to: NSEvent.mouseLocation), !isJustActivated {
                camera.noticed()
                showMessage()
            }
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
            if lockFailed { openAnyway(); return }
            lostKeyboard = true
            requestLock()
        }
        takeFocus()
    }

    private func openAnyway() {
        notes.removeAll { $0 == Self.stayedBlack }
        notes.append(L("Another app kept the keyboard, and locking your Mac didn’t work. StepAway brought back your normal screens, so your Mac was open after that.",
                       "Ein anderes Programm hielt die Tastatur fest, und das Sperren hat nicht geklappt. Nachtwache hat die Bildschirme wieder freigegeben, dein Mac war danach offen."))
        finish(isOwner: false)
    }

    private static var stayedBlack: String {
        L("Your Mac couldn’t be locked. The screens stayed black instead.", "Dein Mac ließ sich nicht sperren. Die Bildschirme blieben stattdessen schwarz.")
    }

    /// Hält ein anderes Programm die Tastatur trotz allem fest, kommt man nur noch über die Sperre zurück.
    private func checkMissedKeys() {
        if isJustActivated { missedKeys = MissedKeys(); return }
        guard lockRequested == nil, missedKeys.isTooMany() else { return }
        if lockFailed { openAnyway(); return }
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

    /// Dunkel nur, solange alles schwarz ist. Beim Sperren muss das Anmeldefenster zu sehen sein.
    private func updateBacklight() {
        guard state == .black else { return }
        backlight.update(isNeeded: windows.contains(where: \.showsSomething) || lockRequested != nil || lockedSince != nil, at: now)
    }

    private func showMessage() { windows.forEach { $0.showMessage() } }

    private func pressed(_ event: NSEvent) {
        guard !event.isARepeat, lockRequested == nil else { return } // gedrückt halten zählt nicht
        let plain = event.modifierFlags.intersection([.command, .control, .option]).isEmpty
        let isRight = plain && UnlockKey.matches(unlockKey, typed: event.charactersIgnoringModifiers, position: event.keyCode)
        if !isRight {
            if isJustActivated { keyCode = KeyCode(); return } // sonst ließen sich hier alle Buchstaben durchprobieren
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
        lockedByKeys = Date()
        // Diese Fotos sind wichtig und gehen sofort raus, auch das zur letzten Taste.
        Telegram.stopWaiting()
        let timer = Timer(timeInterval: OwnReturn.afterLock, repeats: false) { _ in Telegram.stopWaiting() }
        RunLoop.main.add(timer, forMode: .common)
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
            if !lockFailed { notes.append(Self.stayedBlack) }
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
        defaults.removeObject(forKey: "isBlack") // ab jetzt schützt die Sperre, auch wenn die App endet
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
        backlight.restore()
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
        NSApp.presentationOptions = []
        NSCursor.unhide()
        keyCatcher.orderOut(nil)
        windows.forEach { $0.close() }
        windows = []
    }

    /// `isOwner`: Der Buchstabe oder das Passwort hat gestimmt. Dann verschwinden die Fotos von eben.
    private func finish(isOwner: Bool = true) {
        guard state == .black || state == .locked else { return }
        let unlocked = Date(), lockedByKeys = lockedByKeys, dropsOwn = isOwner && OwnReturn.isOn
        if dropsOwn { Telegram.drop(since: OwnReturn.start(unlocked: unlocked, lockedByKeys: lockedByKeys)) }
        if state == .black { removeWindows() }
        defaults.removeObject(forKey: "isBlack")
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
            var kept = new
            let neverLeft = report.delivered > 0 && !report.hasLeft
            if dropsOwn {
                let ownSince = OwnReturn.start(unlocked: unlocked, lockedByKeys: lockedByKeys, neverLeft: neverLeft)
                Telegram.drop(since: ownSince) // eins kann beim Anhalten noch dazugekommen sein
                kept = OwnReturn.remove(from: new, since: ownSince)
            }
            photos += kept.map(\.file)
            if let problem = report.problem { notes.append(problem) }
            // Warst nur du selbst auf den Fotos, nie weg oder vor dem ersten Foto zurück, gibt es nichts zu melden.
            let isNothing = kept.isEmpty && (!new.isEmpty || neverLeft || report.duration < report.wait)
            if state == .off, camerasStopping == 0 { summarize(isNothing ? nil : report) }
        }
    }

    /// Sagt nach der Rückkehr, was war. Gab es nichts zu melden, geht es ohne Hinweis weiter.
    private func summarize(_ report: Camera.Report?) {
        let late = Telegram.unsent()
        if let rejected = Telegram.rejected, rejected == Telegram.account?.token {
            notes.append(Telegram.rejectedText)
        } else if late > 0 {
            notes.append(late == 1 ? L("1 photo hasn’t reached Telegram yet. It’s on your Mac.", "1 Foto ist noch nicht bei Telegram angekommen. Es liegt auf deinem Mac.")
                                   : L("\(late) photos haven’t reached Telegram yet. They’re on your Mac.", "\(late) Fotos sind noch nicht bei Telegram angekommen. Sie liegen auf deinem Mac."))
        }
        let photos = photos, notes = notes
        self.photos = []
        self.notes = []
        var title = L("No photo taken", "Kein Foto aufgenommen")
        var text = notes
        var action: (name: String, run: () -> Void)?

        if !photos.isEmpty {
            title = photos.count == 1 ? L("1 photo taken", "1 Foto aufgenommen")
                                      : L("\(photos.count) photos taken", "\(photos.count) Fotos aufgenommen")
            text.insert(OwnReturn.isOn ? L("Someone was close to your Mac while you were away.", "Während du weg warst, war jemand nah an deinem Mac.")
                                       : L("Someone was close to your Mac while you were away. Your own return counts, too.",
                                           "Während du weg warst, war jemand nah an deinem Mac. Deine eigene Rückkehr zählt mit."), at: 0)
            action = (L("Show", "Ansehen"), { NSWorkspace.shared.activateFileViewerSelecting(photos) })
        } else if let report {
            if report.problem == nil { text.append(report.text) }
        } else if cameraAccess == .notAsked || cameraAccess == .denied {
            text.append(L("\(appName) isn’t allowed to use the camera yet.", "\(appName) darf die Kamera noch nicht benutzen."))
            action = (L("Set Up Camera", "Kamera einrichten"), { [self] in takeTestPhotoIfAllowed() })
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
    private func ask(_ title: String, _ text: String, _ buttons: [String]) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        buttons.forEach { alert.addButton(withTitle: $0) }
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
