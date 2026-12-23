import CoreGraphics

/// Merkt, ob jemand die Maus bewegt. Ein kleiner Ruck, etwa weil der Tisch wackelt, zählt nicht.
struct MouseWatch {
    private var last: CGPoint

    init(at start: CGPoint) { last = start }

    mutating func hasMoved(to point: CGPoint) -> Bool {
        defer { last = point }
        return hypot(point.x - last.x, point.y - last.y) >= 25
    }
}
