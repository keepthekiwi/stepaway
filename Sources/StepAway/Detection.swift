import CoreGraphics
import Foundation
import Vision

/// Ab wann jemand als nah gilt, als Empfindlichkeit in Prozent. Mehr = reagiert auch weiter weg.
struct Reach: Equatable {
    static let range = 10...100
    static let room = Reach(percent: 70) // auch ein paar Schritte entfernt
    static let near = Reach(percent: 30) // nur direkt am Mac, grob einen Meter

    let percent: Int

    init(percent: Int) { self.percent = min(max(percent, Self.range.lowerBound), Self.range.upperBound) }

    /// Anteil der Bildhöhe, ab dem jemand als nah gilt. Größer = Person muss näher kommen.
    var minBody: CGFloat { between(near: 0.75, room: 0.35) }
    var minFace: CGFloat { between(near: 0.22, room: 0.10) }
    /// Reicht mindestens so weit wie der Raum-Modus.
    var isWide: Bool { percent >= Self.room.percent }

    /// Trifft bei 30 und 70 Prozent genau die beiden festen Modi, dazwischen und darüber hinaus gleichmäßig.
    func between(near: CGFloat, room: CGFloat) -> CGFloat {
        near * pow(room / near, CGFloat(percent - 30) / 40)
    }

    /// Wie in den Einstellungen gewählt.
    static var current: Reach { Mode.current.reach }

    enum Mode: String, CaseIterable {
        case room, near, own

        static var current: Mode {
            get { UserDefaults.standard.string(forKey: "reach").flatMap(Mode.init) ?? .room }
            set { UserDefaults.standard.set(newValue.rawValue, forKey: "reach") }
        }
        /// Der selbst eingestellte Wert, am Anfang in der Mitte zwischen den beiden festen Modi.
        static var ownPercent: Int {
            get { UserDefaults.standard.object(forKey: "reachPercent") == nil ? 50 : Reach(percent: UserDefaults.standard.integer(forKey: "reachPercent")).percent }
            set { UserDefaults.standard.set(newValue, forKey: "reachPercent") }
        }

        var reach: Reach {
            switch self {
            case .room: .room
            case .near: .near
            case .own: Reach(percent: Self.ownPercent)
            }
        }
        var name: String {
            switch self {
            case .room: L("Room mode: farther away", "Raum-Modus: weiter weg")
            case .near: L("Close-up mode: right at the Mac", "Nah-Modus: direkt am Mac")
            case .own: L("Custom mode: set your own range", "Eigen-Modus: so weit du willst")
            }
        }
        /// Im Menü reicht der Name ohne Erklärung.
        var menuName: String { String(name.prefix { $0 != ":" }) }
    }
}

/// Findet Personen in einem Bild und entscheidet, ob sie nah genug sind.
enum PersonFinder {
    struct Result {
        var body: CGFloat = 0
        var face: CGFloat = 0
        var head: CGPoint? // Mitte des größten Kopfes, von 0 bis 1, y nach oben
        func isClose(_ reach: Reach) -> Bool { body >= reach.minBody || face >= reach.minFace }
        /// Großzügiger als `isClose`: Wer sich nur zurücklehnt oder aufsteht, ist noch nicht weg.
        func isStillThere(_ reach: Reach) -> Bool { body >= reach.minBody * 0.6 || face >= reach.minFace * 0.6 }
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
    let photosPerVisit = 3                  // danach nur noch eins pro Minute, solange jemand bleibt
    let laterInterval: TimeInterval = 60
    let visitEndsAfter: TimeInterval = 10   // so lange niemand nah = Besuch vorbei
    let goneAfter: TimeInterval = 10        // so lange niemand mehr da = du bist nach dem Aktivieren gegangen

    private let start: TimeInterval
    private let photosFrom: TimeInterval
    private(set) var isArmed = false
    /// Bis dahin sitzt oder steht noch der vor dem Mac, der aktiviert hat. Von allein gibt es dann keine Fotos.
    private(set) var hasLeft = false
    private var lastThere: TimeInterval
    private var lastSeen: TimeInterval
    private var hitsInARow = 0
    private var photosThisVisit = 0
    private var lastPhoto = -Double.infinity

    /// `wait`: So lange gibt es noch gar keine Fotos.
    init(start: TimeInterval, wait: TimeInterval = 0) {
        self.start = start
        photosFrom = start + wait
        lastSeen = start
        lastThere = start
    }

    func allowsPhotos(at time: TimeInterval) -> Bool { time >= photosFrom }

    /// Taste oder Klick: Dann ist sicher jemand da. Gilt sofort, auch bevor die Kamera scharf ist,
    /// und ohne Höchstzahl pro Besuch. Nur der Mindestabstand bleibt.
    mutating func photoDueAfterTouch(at time: TimeInterval) -> Bool {
        guard allowsPhotos(at: time), time - lastPhoto >= photoInterval else { return false }
        lastPhoto = time
        return true
    }

    /// `stillThere`: Es ist noch jemand am Mac, auch wenn es für `personClose` nicht reicht.
    mutating func photoDue(personClose: Bool, stillThere: Bool = false, at time: TimeInterval) -> Bool {
        // War die Kamera zwischendurch aus, zählt die Pause mit.
        if time - lastThere >= goneAfter { hasLeft = true }
        if personClose || stillThere { lastThere = time }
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
        guard hasLeft, allowsPhotos(at: time), personClose, hitsInARow >= 2,
              time - lastPhoto >= (photosThisVisit < photosPerVisit ? photoInterval : laterInterval) else { return false }
        photosThisVisit += 1
        lastPhoto = time
        return true
    }
}
