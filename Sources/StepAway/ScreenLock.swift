import CoreGraphics
import Foundation
import os

/// Sperrt den Mac wie ⌃⌘Q und meldet, ob er gerade gesperrt ist.
final class ScreenLock: NSObject {
    private var announced: TimeInterval?   // wann macOS „gesperrt“ gemeldet hat
    private let log = Logger(subsystem: "local.stepaway", category: "lock")

    override init() {
        super.init()
        // Sofort zustellen: Sonst hält macOS die Mitteilung zurück, solange die App nicht vorn ist.
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(announce), name: .init(name),
                                                                object: nil, suspensionBehavior: .deliverImmediately)
        }
    }

    @objc private func announce(_ notification: Notification) {
        let locked = notification.name.rawValue == "com.apple.screenIsLocked"
        announced = locked ? ProcessInfo.processInfo.systemUptime : nil
        log.notice("announced=\(locked) session=\(self.sessionIsLocked)")
    }

    private var sessionIsLocked: Bool {
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true
    }

    /// Die Mitteilung könnte jedes lokale Programm fälschen, und das Entsperren könnte untergehen. Sie zählt
    /// deshalb nur, wenn StepAway selbst sperrt, und nur kurz. Danach gilt allein der Zustand der Sitzung.
    func isLocked(trustAnnouncement: Bool) -> Bool {
        if sessionIsLocked { return true }
        guard trustAnnouncement, let announced else { return false }
        return ProcessInfo.processInfo.systemUptime - announced < 10
    }

    /// Nach dem Sperren dauert es bis zu 5 Sekunden, bis macOS sein Anmeldefenster zeigt.
    /// So lange wäre der Schreibtisch noch zu sehen.
    var loginWindowIsShown: Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { window in
            guard window[kCGWindowOwnerName as String] as? String == "loginwindow",
                  window[kCGWindowLayer as String] as? Int ?? 0 > 0, // eines liegt kurz hinter dem Schreibtisch
                  window[kCGWindowAlpha as String] as? Double ?? 1 > 0.95,
                  let bounds = window[kCGWindowBounds as String] as? [String: Double] else { return false }
            return bounds["Width", default: 0] >= 800 && bounds["Height", default: 0] >= 500
        }
    }

    /// Apple bietet dafür keine öffentliche Funktion, daher der Weg über login.framework.
    static let systemFunction: (@convention(c) () -> Int32)? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_NOW),
              let function = dlsym(library, "SACLockScreenImmediate") else { return nil }
        return unsafeBitCast(function, to: (@convention(c) () -> Int32).self)
    }()

    func lock() {
        announced = nil
        if let function = Self.systemFunction { _ = function() } else { turnDisplayOff() }
    }

    /// Ersatzweg: Bildschirm aus. Sperrt, wenn „Passwort sofort verlangen“ eingestellt ist.
    func turnDisplayOff() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = ["displaysleepnow"]
        try? p.run()
    }
}
