import CoreGraphics
import Foundation

/// Wie nah jemand ist. Davon hängt ab, was auf dem schwarzen Bildschirm zu sehen ist.
enum Nearness: Int, Comparable {
    case none       // nichts, alles schwarz
    case near       // das Auge geht auf und folgt der Person
    case inFront    // dazu kommt der Spruch
    case veryClose  // das Auge wird rot

    static func < (a: Nearness, b: Nearness) -> Bool { a.rawValue < b.rawValue }
}

/// Macht aus den einzelnen Erkennungen eine ruhige Stufe, die nicht flackert.
struct Approach {
    private(set) var level = Nearness.none
    private var hits = 0
    private var lastSeen = -Double.infinity

    /// `slack` unter 1 lässt eine erreichte Stufe etwas länger gelten.
    /// Das Gesicht misst genauer. Der Oberkörper zählt für Leute, die sich wegdrehen.
    private static func measure(_ r: PersonFinder.Result, slack: CGFloat) -> Nearness {
        if r.face >= 0.38 * slack { return .veryClose }
        if r.face >= 0.22 * slack || r.body >= 0.75 * slack { return .inFront }
        return r.body >= PersonFinder.minBody * slack || r.face >= PersonFinder.minFace * slack ? .near : .none
    }

    mutating func update(_ result: PersonFinder.Result, at time: TimeInterval) -> Nearness {
        let strict = Self.measure(result, slack: 1), loose = Self.measure(result, slack: 0.85)
        let now = strict > level ? strict : min(level, loose)
        if now == .none {
            hits = 0
            if time - lastSeen > 1.5 { level = .none } // kurze Aussetzer überbrücken
        } else {
            hits += 1
            lastSeen = time
            if hits >= 2 { level = now } // ein einzelner Fehlalarm zählt nicht
        }
        return level
    }
}
