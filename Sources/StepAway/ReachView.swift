import AppKit

/// Kleine Animation in den Einstellungen: Vom Computer gehen Wellen aus, so weit wie der gewählte Modus reicht.
/// Kommt eine Welle bei der Person an, leuchtet sie auf.
final class ReachView: NSView {
    var percent = Reach.room.percent { didSet { needsDisplay = true } }
    private let start = ProcessInfo.processInfo.systemUptime
    private var timer: Timer?
    /// So lange braucht eine Welle vom Computer bis ganz nach rechts, und so oft geht eine los.
    static let crossing = 3.0, every = 0.75

    override var intrinsicContentSize: NSSize { NSSize(width: 340, height: 46) }
    override var isFlipped: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        timer?.invalidate()
        timer = nil
        guard window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let timer = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] timer in
            guard let self, window != nil else { timer.invalidate(); return }
            needsDisplay = true
        }
        RunLoop.main.add(timer, forMode: .common) // das Fenster läuft modal
        self.timer = timer
    }

    /// Abstände der Wellen vom Computer, von 0 bis 1 über die ganze Breite.
    static func waves(at time: TimeInterval, percent: Int) -> [CGFloat] {
        let end = CGFloat(percent) / 100
        return (0..<Int(crossing / every)).map { CGFloat(((time + Double($0) * every) / crossing).truncatingRemainder(dividingBy: 1)) }
            .filter { $0 <= end }.sorted()
    }

    override func draw(_ dirtyRect: NSRect) {
        let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        draw(at: isStill ? Self.every / 2 : ProcessInfo.processInfo.systemUptime - start)
    }

    func draw(at time: TimeInterval) {
        let left: CGFloat = 48, right = bounds.width - 14, middle = bounds.midY
        let end = CGFloat(percent) / 100
        symbol("laptopcomputer", size: 26, color: .labelColor, center: CGPoint(x: 20, y: middle))

        let waves = Self.waves(at: time, percent: percent)
        for wave in waves {
            // Am Rand der Reichweite läuft die Welle aus.
            let fade = min(1, (end - wave) / 0.12) * min(1, wave / 0.05)
            // Alle Bögen bleiben rund und werden nach außen etwas größer.
            let x = left + wave * (right - left) - 12, height = 9 + 11 * wave, depth = height * 0.55
            let arc = NSBezierPath()
            arc.move(to: CGPoint(x: x - depth, y: middle - height))
            arc.curve(to: CGPoint(x: x - depth, y: middle + height),
                      controlPoint1: CGPoint(x: x + depth * 0.35, y: middle - height * 0.45),
                      controlPoint2: CGPoint(x: x + depth * 0.35, y: middle + height * 0.45))
            arc.lineWidth = 2
            arc.lineCapStyle = .round
            NSColor.controlAccentColor.withAlphaComponent(0.85 * max(0, fade)).setStroke()
            arc.stroke()
        }

        let isReached = waves.contains { abs($0 - end) < 0.07 }
        symbol("figure.stand", size: 24, color: isReached ? .controlAccentColor : .secondaryLabelColor,
               center: CGPoint(x: left + end * (right - left), y: middle))
    }

    private func symbol(_ name: String, size: CGFloat, color: NSColor, center: CGPoint) {
        let look = NSImage.SymbolConfiguration(pointSize: size, weight: .regular).applying(.init(paletteColors: [color]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(look) else { return }
        image.draw(in: NSRect(x: center.x - image.size.width / 2, y: center.y - image.size.height / 2,
                              width: image.size.width, height: image.size.height))
    }
}
