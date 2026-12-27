import CoreGraphics
import CoreVideo
import Foundation

/// Ist es vor der Kamera dunkel, leuchtet der Bildschirm: je näher jemand kommt, desto heller, beim Foto ganz weiß.
enum Light {
    /// Mittlere Helligkeit des Kamerabilds, unter der es als dunkel gilt. 0 = schwarz, 1 = weiß.
    static let darkBelow: CGFloat = 0.2
    /// So hell muss es sein, solange der Bildschirm selbst schwach leuchtet.
    static let brightDespiteGlow: CGFloat = 0.3
    /// So lange leuchtet der Bildschirm schon weiß, bevor das Foto entsteht. Die Kamera braucht etwas zum Umstellen.
    static let beforePhoto: TimeInterval = 0.6

    /// Darunter ist es so dunkel, dass die Kamera ohne Licht gar nichts mehr sieht.
    static let veryDarkBelow: CGFloat = 0.1
    /// So lange braucht die Kamera, bis sie sich auf anderes Licht eingestellt hat.
    static let settles: TimeInterval = 1.5

    enum Room: Int { case bright, dark, veryDark }

    static func room(_ brightness: CGFloat, before: Room) -> Room {
        // Der eigene Schimmer macht das Bild etwas heller. Davon darf er nicht wieder ausgehen.
        if brightness >= (before == .veryDark ? brightDespiteGlow : darkBelow) { return .bright }
        return brightness < veryDarkBelow || before == .veryDark ? .veryDark : .dark
    }

    /// Grauwert des Bildschirms, solange kein Foto entsteht.
    static func level(for nearness: Nearness, room: Room, searching: Bool = false) -> CGFloat {
        guard room != .bright else { return 0 }
        let step: CGFloat = switch nearness {
        case .none: room == .veryDark ? 0.2 : 0
        case .near: 0.4
        case .inFront: 0.65
        case .veryClose: 0.85
        }
        return searching ? max(step, 0.5) : step
    }

    static let columns = 16, rows = 9

    /// Mittlere Helligkeit in 16 × 9 Feldern, 0 bis 255. Leer bei einem unbekannten Bildformat.
    static func fields(of image: CVPixelBuffer) -> [Float] {
        let first: Int, step: Int, fullRange: Bool
        switch CVPixelBufferGetPixelFormatType(image) {
        case kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_422YpCbCr8BiPlanarVideoRange: (first, step, fullRange) = (0, 1, false)
        case kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, kCVPixelFormatType_422YpCbCr8BiPlanarFullRange: (first, step, fullRange) = (0, 1, true)
        case kCVPixelFormatType_422YpCbCr8: (first, step, fullRange) = (1, 2, false)
        case kCVPixelFormatType_422YpCbCr8_yuvs: (first, step, fullRange) = (0, 2, false)
        default: return []
        }
        guard CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else { return [] }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        let planar = CVPixelBufferIsPlanar(image)
        guard let base = planar ? CVPixelBufferGetBaseAddressOfPlane(image, 0) : CVPixelBufferGetBaseAddress(image) else { return [] }
        let row = planar ? CVPixelBufferGetBytesPerRowOfPlane(image, 0) : CVPixelBufferGetBytesPerRow(image)
        let width = CVPixelBufferGetWidth(image), height = CVPixelBufferGetHeight(image)
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        var sums = [Int](repeating: 0, count: columns * rows), counts = sums
        for y in stride(from: 0, to: height, by: 4) {
            for x in stride(from: 0, to: width, by: 4) {
                let field = y * rows / height * columns + x * columns / width
                sums[field] += Int(bytes[y * row + x * step + first])
                counts[field] += 1
            }
        }
        return zip(sums, counts).map {
            let mean = Float($0) / Float(max($1, 1))
            return min(max(fullRange ? mean : (mean - 16) * 255 / 219, 0), 255)
        }
    }

    /// Mittlere Helligkeit des ganzen Bildes, 0 bis 1.
    static func brightness(of fields: [Float]) -> CGFloat? {
        fields.isEmpty ? nil : CGFloat(fields.reduce(0, +)) / CGFloat(fields.count) / 255
    }
}
