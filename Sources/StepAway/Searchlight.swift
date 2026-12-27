import Foundation

/// Im Dunkeln erkennt die Kamera niemanden, sie sieht aber, dass sich etwas verändert.
/// Dann geht das Licht an, damit die Personenerkennung nachschauen kann. Ist da niemand, geht es wieder aus.
struct Searchlight {
    let staysOn: TimeInterval = 3
    let shortestPause: TimeInterval = 4
    let longestPause: TimeInterval = 60
    /// So viele der 144 Felder müssen sich verändern.
    let fieldsNeeded: Int

    private(set) var isOn = false
    private var until: TimeInterval = 0
    private var falseAlarms = 0
    private var pausedUntil: TimeInterval = 0
    private var reference: [Float]?
    private var noise: Float = 1
    private var compared = 0
    private var hits = 0

    /// Wer direkt am Mac ist, füllt viel mehr vom Bild als jemand hinten im Raum.
    init(_ reach: Reach = .room) { fieldsNeeded = min(max(Int(reach.between(near: 30, room: 5).rounded()), 5), 70) }

    /// Das Licht hat sich gerade geändert. Das Bild muss sich erst beruhigen, bevor es wieder zum Vergleich taugt.
    mutating func settle(until time: TimeInterval) {
        pausedUntil = max(pausedUntil, time)
        reference = nil
        compared = 0
        hits = 0
    }

    /// `fields`: mittlere Helligkeit der Bildfelder, 0 bis 255.
    mutating func update(_ fields: [Float], personFound: Bool, at time: TimeInterval) {
        if personFound {
            falseAlarms = 0
            until = time + staysOn
        }
        if isOn {
            guard time >= until else { return }
            isOn = false
            falseAlarms += 1
            settle(until: time + min(shortestPause * pow(2, Double(falseAlarms - 1)), longestPause))
            return
        }
        guard time >= pausedUntil, !personFound else { return }
        guard let old = reference, old.count == fields.count else { reference = fields; return }

        let changes = zip(fields, old).map { abs($0 - $1) }
        compared += 1
        // Die ersten Vergleiche zeigen nur, wie stark das Bild von allein rauscht.
        let changed = compared > 3 ? changes.filter { $0 > max(1.2, 4 * noise) }.count : 0
        hits = changed >= fieldsNeeded ? hits + 1 : 0
        if hits == 0 {
            noise += (changes.reduce(0, +) / Float(max(changes.count, 1)) - noise) * 0.3
            // Zieht langsam nach, damit auch eine langsame Annäherung auffällt.
            reference = zip(fields, old).map { $1 + ($0 - $1) * 0.1 }
        } else if hits >= 2 {
            isOn = true
            until = time + staysOn
            hits = 0
        }
    }
}
