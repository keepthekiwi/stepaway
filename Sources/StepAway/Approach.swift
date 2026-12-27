import CoreGraphics
import Foundation

/// Wie nah jemand ist. Davon hängt ab, was auf dem schwarzen Bildschirm zu sehen ist.
enum Nearness: Int, Comparable {
    case none       // nichts, alles schwarz
    case near       // das Auge geht auf und folgt der Person
    case inFront    // noch ein Stück näher: Dazu kommt der Spruch
    case veryClose  // das Auge wird rot

    static func < (a: Nearness, b: Nearness) -> Bool { a.rawValue < b.rawValue }
}

/// Macht aus den einzelnen Erkennungen eine ruhige Stufe, die nicht flackert.
struct Approach {
    let reach: Reach
    private(set) var level = Nearness.none
    private var hits = 0
    private var lastSeen = -Double.infinity

    init(_ reach: Reach = .room) { self.reach = reach }

    /// `slack` unter 1 lässt eine erreichte Stufe etwas länger gelten.
    /// Das Gesicht misst genauer. Der Oberkörper zählt für Leute, die sich wegdrehen.
    private func measure(_ r: PersonFinder.Result, slack: CGFloat) -> Nearness {
        // Erst das Auge, dann der Spruch, dann Rot. Das gilt auch, wenn die Reichweite sehr kurz eingestellt ist.
        let textFace = max(0.30, reach.minFace * 1.15), textBody = max(1.02, reach.minBody * 1.15)
        if r.face >= max(0.38, textFace * 1.1) * slack { return .veryClose }
        guard r.body >= reach.minBody * slack || r.face >= reach.minFace * slack else { return .none }
        return r.face >= textFace * slack || r.body >= textBody * slack ? .inFront : .near
    }

    mutating func update(_ result: PersonFinder.Result, at time: TimeInterval) -> Nearness {
        let strict = measure(result, slack: 1), loose = measure(result, slack: 0.85)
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
