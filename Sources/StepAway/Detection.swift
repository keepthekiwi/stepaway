import CoreGraphics
import Foundation
import Vision

/// Findet Personen in einem Bild und entscheidet, ob sie nah genug sind.
enum PersonFinder {
    /// Anteil der Bildhöhe, ab dem jemand als nah gilt. Größer = Person muss näher kommen.
    static let minBody: CGFloat = 0.35
    static let minFace: CGFloat = 0.10

    struct Result {
        var body: CGFloat = 0
        var face: CGFloat = 0
        var head: CGPoint? // Mitte des größten Kopfes, von 0 bis 1, y nach oben
        var isClose: Bool { body >= minBody || face >= minFace }
    }

    static func check(_ handler: VNImageRequestHandler) throws -> Result {
        let body = VNDetectHumanRectanglesRequest()
        body.upperBodyOnly = true
        let face = VNDetectFaceRectanglesRequest()
        try handler.perform([body, face])
        func largest(_ hits: [VNDetectedObjectObservation]?) -> CGRect? {
            (hits ?? []).filter { $0.confidence >= 0.5 }.map(\.boundingBox).max { $0.height < $1.height }
        }
        let b = largest(body.results), f = largest(face.results)
        // Wer sich wegdreht, hat kein Gesicht im Bild. Dann sitzt der Kopf oben im Oberkörper.
        let head = f.map { CGPoint(x: $0.midX, y: $0.midY) } ?? b.map { CGPoint(x: $0.midX, y: $0.maxY - $0.height * 0.2) }
        return Result(body: b?.height ?? 0, face: f?.height ?? 0, head: head)
    }

    /// Blickrichtung des Auges, von -1 bis 1. Die Kamera sieht die Person seitenverkehrt zum Bildschirm:
    /// Wer im Bild links ist, steht vor dem Bildschirm rechts.
    static func gaze(to head: CGPoint?, mirrored: Bool) -> CGPoint {
        guard let head else { return .zero }
        func limit(_ x: CGFloat) -> CGFloat { min(max(x * 3, -1), 1) } // auch kleine Bewegungen sollen zu sehen sein
        return CGPoint(x: limit(mirrored ? head.x - 0.5 : 0.5 - head.x), y: limit(head.y - 0.5))
    }
}

/// Macht aus einzelnen Bildern Besuche und sagt, wann ein Foto fällig ist.
struct VisitLogic {
    let emptyBeforeArmed: TimeInterval = 3  // so lange muss niemand nah sein, bis scharf geschaltet wird
    let armedAtLatest: TimeInterval = 10
    let photoInterval: TimeInterval = 3
    let photosPerVisit = 3
    let visitEndsAfter: TimeInterval = 10   // so lange niemand nah = Besuch vorbei

    private let start: TimeInterval
    private(set) var isArmed = false
    private var lastSeen: TimeInterval
    private var hitsInARow = 0
    private var photosThisVisit = 0
    private var lastPhoto = -Double.infinity

    init(start: TimeInterval) {
        self.start = start
        lastSeen = start
    }

    /// Taste oder Klick: Dann ist sicher jemand da. Gilt sofort, auch bevor die Kamera scharf ist,
    /// und ohne Höchstzahl pro Besuch. Nur der Mindestabstand bleibt.
    mutating func photoDueAfterTouch(at time: TimeInterval) -> Bool {
        guard time - lastPhoto >= photoInterval else { return false }
        lastPhoto = time
        return true
    }

    mutating func photoDue(personClose: Bool, at time: TimeInterval) -> Bool {
        let emptyFor = time - lastSeen
        if personClose {
            lastSeen = time
            hitsInARow += 1
        } else {
            hitsInARow = 0
        }

        if !isArmed {
            isArmed = (!personClose && emptyFor >= emptyBeforeArmed) || time - start >= armedAtLatest
            if !isArmed { return false }
        }
        if emptyFor >= visitEndsAfter { photosThisVisit = 0 }

        // Zwei Treffer in Folge, damit ein einzelner Fehlalarm kein Foto auslöst.
        guard personClose, hitsInARow >= 2, photosThisVisit < photosPerVisit,
              time - lastPhoto >= photoInterval else { return false }
        photosThisVisit += 1
        lastPhoto = time
        return true
    }
}
