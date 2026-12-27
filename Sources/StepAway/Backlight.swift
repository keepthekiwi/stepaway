import CoreGraphics
import Foundation
import os

/// Schaltet die Beleuchtung des eingebauten Bildschirms ab, solange nur Schwarz zu sehen ist.
/// Der Bildschirm bleibt dabei angemeldet: Der Mac sperrt sich nicht, und kein Fenster verrutscht.
/// Externe Monitore lassen sich so nicht steuern und zeigen weiter einfach Schwarz.
final class Backlight {
    /// So lange bleibt es nach dem letzten Bild noch hell, damit Auge und Spruch in Ruhe ausblenden.
    static let pause: TimeInterval = 1

    private let panel: Panel
    private let defaults: UserDefaults
    private let log = Logger(subsystem: "local.stepaway", category: "backlight")
    private var normal: Float? // Helligkeit von vorher, solange es dunkel ist
    private var emptySince: TimeInterval?
    private var corrected = 0

    init(panel: Panel = .builtIn, defaults: UserDefaults = .standard) {
        self.panel = panel
        self.defaults = defaults
    }

    var isDark: Bool { normal != nil }

    /// Regelmäßig und bei jeder Änderung aufrufen. Zu sehen gibt es sofort Licht, dunkel wird es erst nach der Pause.
    func update(isNeeded: Bool, at time: TimeInterval) {
        guard !isNeeded else { restore(); return }
        let since = emptySince ?? time
        emptySince = since
        guard time - since >= Self.pause, let level = panel.level(), level > 0.001 else { return }
        if normal == nil {
            normal = level
            defaults.set(level, forKey: Self.key) // falls die App im Dunkeln endet
        } else { corrected += 1 } // macOS hat selbst wieder aufgehellt, etwa weil es im Raum heller wurde
        panel.set(0)
    }

    /// Wieder so hell wie vorher.
    func restore() {
        emptySince = nil
        guard let old = normal else { return }
        panel.set(old)
        // Ist das MacBook gerade zugeklappt, bleibt der Wert für später stehen.
        guard let level = panel.level(), level > 0.001 else { return }
        normal = nil
        defaults.removeObject(forKey: Self.key)
        if corrected > 0 { log.notice("dimmed again \(self.corrected) times") }
        corrected = 0
    }

    /// Beim Start: Endete die App im Dunkeln, wird es jetzt wieder hell. Hat schon jemand aufgehellt, bleibt es so.
    func recover() {
        guard let old = defaults.object(forKey: Self.key) as? Float, let level = panel.level() else { return }
        if level <= 0.001 { panel.set(old) }
        defaults.removeObject(forKey: Self.key)
    }

    private static let key = "brightness"

    /// Zugriff auf die Helligkeit. `level` liefert `nil`, wenn es nichts zu steuern gibt.
    struct Panel {
        var level: () -> Float?
        var set: (Float) -> Void

        /// Apple bietet dafür keine öffentliche Funktion, daher der Weg über DisplayServices.
        /// Fehlt sie einmal, bleibt es beim schwarzen Bild.
        static let builtIn: Panel = {
            guard let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW),
                  let get = dlsym(library, "DisplayServicesGetBrightness"), let set = dlsym(library, "DisplayServicesSetBrightness")
            else { return Panel(level: { nil }, set: { _ in }) }
            let read = unsafeBitCast(get, to: (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self)
            let write = unsafeBitCast(set, to: (@convention(c) (CGDirectDisplayID, Float) -> Int32).self)
            return Panel(level: {
                var level: Float = 0
                return display.flatMap { read($0, &level) == 0 ? level : nil }
            }, set: { new in if let display { _ = write(display, new) } })
        }()

        private static var display: CGDirectDisplayID? {
            var all = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
            guard CGGetActiveDisplayList(16, &all, &count) == .success else { return nil }
            return all.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
        }
    }
}
