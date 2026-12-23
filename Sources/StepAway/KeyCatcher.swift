import AppKit
import CoreGraphics

/// Unsichtbares Mini-Fenster, das die Tastatur festhält, solange es schwarz ist.
///
/// Andere Programme können sie mit einem kleinen Fenster an sich ziehen, ohne selbst nach vorn zu kommen.
/// AppKit merkt davon nichts und meldet weiter `isKeyWindow`. Darum wird sie zweimal pro Sekunde neu geholt.
/// Das klappt nur, wenn das Fenster kurz verschwindet. Beim Schwarzbild sähe man das, hier nicht.
final class KeyCatcher: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        backgroundColor = .black
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        animationBehavior = .none
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }
    override var canBecomeKey: Bool { true }

    func grab() {
        orderOut(nil)
        makeKeyAndOrderFront(nil)
    }
}

/// Zählt Tastendrücke, die macOS gesehen hat, die aber nie hier ankamen.
struct MissedKeys {
    static let allowed = 4
    private var before: UInt32
    private var arrived: UInt32 = 0

    init(total: UInt32 = MissedKeys.total) { before = total }

    /// Echte Tastendrücke seit dem Einschalten des Macs. Was Programme selbst tippen, zählt nicht mit.
    static var total: UInt32 { CGEventSource.counterForEventType(.hidSystemState, eventType: .keyDown) }

    mutating func keyArrived() { arrived &+= 1 }
    func isTooMany(total: UInt32 = MissedKeys.total) -> Bool { Int64(total) - Int64(before) - Int64(arrived) > Int64(Self.allowed) }
}
