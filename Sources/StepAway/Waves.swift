import AppKit

/// Kleine Wellen rund um die Kamera: Gerade wurde ein Foto gemacht.
final class Waves: CALayer {
    private var rings: [CAShapeLayer] { (sublayers ?? []).compactMap { $0 as? CAShapeLayer } }

    /// So weit laufen die Wellen, in Millimetern ab der Kamera.
    static let reach: CGFloat = 28

    init(screen: NSScreen) {
        super.init()
        let width = screen.frame.width, radius = Self.reach * screen.pointsPerMillimeter
        frame = CGRect(origin: .zero, size: screen.frame.size)
        for _ in 0..<3 {
            let ring = CAShapeLayer()
            ring.bounds = CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius)
            ring.path = CGPath(ellipseIn: ring.bounds, transform: nil)
            // Mit Kerbe sitzt die Kamera im Bild, sonst knapp darüber.
            ring.position = CGPoint(x: width / 2, y: screen.frame.height - screen.safeAreaInsets.top / 2)
            ring.fillColor = nil
            ring.lineWidth = radius * 0.025
            ring.contentsScale = screen.backingScaleFactor
            ring.opacity = 0
            addSublayer(ring)
        }
    }

    override init(layer: Any) { super.init(layer: layer) }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    /// So lange sind sie insgesamt zu sehen.
    static let duration: TimeInterval = 1.6 + 2 * 0.18

    func run(color: CGColor) {
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        for (i, ring) in rings.enumerated() {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            ring.strokeColor = color
            CATransaction.commit()
            let grow = CABasicAnimation(keyPath: "transform.scale")
            grow.fromValue = calm ? 0.76 + 0.12 * Double(i) : 0.4
            grow.toValue = calm ? 0.76 + 0.12 * Double(i) : 1
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            let both = CAAnimationGroup()
            both.animations = [grow, fade]
            both.duration = 1.6
            both.beginTime = ring.convertTime(CACurrentMediaTime(), from: nil) + (calm ? 0 : 0.18 * Double(i))
            both.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ring.add(both, forKey: "wave")
        }
    }
}

extension NSScreen {
    /// Nur dieser Bildschirm hat die Kamera, die fotografiert.
    var isBuiltIn: Bool {
        displayID.map { CGDisplayIsBuiltin($0) != 0 } ?? false
    }

    /// Aus der echten Größe des Bildschirms. Kennt macOS sie nicht, gilt der Wert eines MacBooks.
    var pointsPerMillimeter: CGFloat {
        let millimeters = displayID.map { CGDisplayScreenSize($0).width } ?? 0
        return millimeters > 0 ? frame.width / millimeters : 5
    }

    private var displayID: CGDirectDisplayID? { deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
}
