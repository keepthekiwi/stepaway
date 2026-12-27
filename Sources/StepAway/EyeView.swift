import AppKit

/// Das Auge auf dem schwarzen Bildschirm. Es geht auf, blinzelt ab und zu, schaut der Person hinterher und wird rot, wenn sie ganz nah ist.
final class EyeView: NSView {
    static let yellow = CGColor(red: 1, green: 0.79, blue: 0.3, alpha: 1)
    private let size: NSSize
    private let ball = CALayer(), iris = CALayer(), pupil = CALayer()
    private let lid = CAShapeLayer(), rim = CAShapeLayer()
    private var blinking: Timer?
    private(set) var isOpen = false
    private var isCalm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    init(width: CGFloat) {
        size = NSSize(width: width, height: width * 0.66)
        super.init(frame: NSRect(origin: .zero, size: size))
        wantsLayer = true
        ball.frame = bounds
        lid.frame = bounds
        ball.mask = lid

        let r = width * 0.17
        iris.bounds = CGRect(x: 0, y: 0, width: 2 * r, height: 2 * r)
        iris.cornerRadius = r
        iris.backgroundColor = NSColor.black.cgColor
        iris.position = CGPoint(x: bounds.midX, y: bounds.midY)
        pupil.frame = iris.bounds.insetBy(dx: r * 0.58, dy: r * 0.58)
        pupil.cornerRadius = r * 0.42
        iris.addSublayer(pupil)
        ball.addSublayer(iris)

        rim.frame = bounds
        rim.fillColor = nil
        rim.lineWidth = width * 0.045
        rim.lineJoin = .round
        rim.lineCap = .round
        [lid, rim].forEach { $0.path = outline(open: 0) }
        layer?.addSublayer(ball)
        layer?.addSublayer(rim)
        paint()
    }

    var isAlarmed = false {
        didSet {
            guard isAlarmed != oldValue else { return }
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.5)
            paint()
            CATransaction.commit()
        }
    }

    /// Auf hellem Grund bekommt das Auge einen schwarzen Rand, sonst ist Gelb kaum zu sehen.
    var isOnLight = false { didSet { if isOnLight != oldValue { paint() } } }

    private func paint() {
        let color = isAlarmed ? CGColor(red: 1, green: 0.23, blue: 0.19, alpha: 1) : Self.yellow
        ball.backgroundColor = color
        pupil.backgroundColor = color
        rim.strokeColor = isOnLight ? .black : color
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }
    override var intrinsicContentSize: NSSize { size }

    /// 1 = ganz offen, 0 = zu. Dann bleibt nur ein Strich, der sich nach unten wölbt.
    private func outline(open: CGFloat) -> CGPath {
        let inset = size.width * 0.03, middle = size.height / 2, reach = size.height * 0.92
        let left = CGPoint(x: inset, y: middle), right = CGPoint(x: size.width - inset, y: middle)
        let low = middle - reach * (0.35 + 0.65 * open), high = middle + reach * (1.35 * open - 0.35)
        let path = CGMutablePath()
        path.move(to: left)
        path.addQuadCurve(to: right, control: CGPoint(x: size.width / 2, y: high))
        path.addQuadCurve(to: left, control: CGPoint(x: size.width / 2, y: low))
        path.closeSubpath()
        return path
    }

    /// Von -1 bis 1, nach rechts und nach oben.
    func look(at gaze: CGPoint, animated: Bool = true) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(animated ? 0.35 : 0)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        iris.position = CGPoint(x: bounds.midX + gaze.x * size.width * 0.21, y: bounds.midY + gaze.y * size.height * 0.1)
        CATransaction.commit()
    }

    func open() {
        guard !isOpen else { return }
        isOpen = true
        move([0, 1], duration: 0.25)
        blinkLater(after: 1.4)
    }

    func close() {
        guard isOpen else { return }
        isOpen = false
        blinking?.invalidate()
        blinking = nil
        move([1, 0], duration: 0.2)
    }

    private func blinkLater(after pause: TimeInterval) {
        let timer = Timer(timeInterval: pause, repeats: false) { [weak self] _ in
            guard let self else { return }
            if !isCalm { move([1, 0, 1], duration: 0.3) }
            blinkLater(after: .random(in: 1.8...3.5))
        }
        RunLoop.main.add(timer, forMode: .common)
        blinking = timer
    }

    private func move(_ steps: [CGFloat], duration: TimeInterval) {
        let paths = steps.map(outline)
        for layer in [lid, rim] {
            let animation = CAKeyframeAnimation(keyPath: "path")
            animation.values = paths
            animation.duration = isCalm ? 0 : duration
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.path = paths.last
            CATransaction.commit()
            if !isCalm { layer.add(animation, forKey: "path") }
        }
    }
}
