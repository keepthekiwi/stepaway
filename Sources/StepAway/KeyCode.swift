import Foundation

/// Dreimal die gewählte Taste hintereinander öffnet. Andere Tasten oder lange Pausen setzen zurück,
/// ab der zweiten falschen Taste wird gesperrt.
struct KeyCode {
    enum Action { case none, open, lock }

    let maxPause: TimeInterval = 2
    let allowedMistakes = 1
    private var count = 0
    private var mistakes = 0
    private var last = -Double.infinity

    mutating func press(isRight: Bool, at time: TimeInterval) -> Action {
        guard isRight else {
            count = 0
            mistakes += 1
            return mistakes > allowedMistakes ? .lock : .none
        }
        count = time - last <= maxPause ? count + 1 : 1
        last = time
        return count >= 3 ? .open : .none
    }
}

/// Die Taste, die zurückführt: ein Buchstabe von A bis Z, am Anfang G.
enum UnlockKey {
    static let letters = "abcdefghijklmnopqrstuvwxyz".map(String.init)

    static var current: String {
        get {
            let saved = UserDefaults.standard.string(forKey: "unlockKey") ?? "g"
            return letters.contains(saved) ? saved : "g"
        }
        set { UserDefaults.standard.set(newValue, forKey: "unlockKey") }
    }

    /// Lage der Buchstaben auf der US-Tastatur. Nur für Belegungen ohne lateinische Buchstaben,
    /// etwa Kyrillisch: Dort gäbe es die Taste sonst gar nicht.
    private static let positions: [UInt16: String] = [
        0: "a", 11: "b", 8: "c", 2: "d", 14: "e", 3: "f", 5: "g", 4: "h", 34: "i", 38: "j", 40: "k", 37: "l", 46: "m",
        45: "n", 31: "o", 35: "p", 12: "q", 15: "r", 1: "s", 17: "t", 32: "u", 9: "v", 13: "w", 7: "x", 16: "y", 6: "z",
    ]

    static func matches(_ key: String, typed: String?, position: UInt16) -> Bool {
        let typed = typed?.lowercased() ?? ""
        if typed == key { return true }
        let isForeignLetter = typed.unicodeScalars.first.map { !$0.isASCII && $0.properties.isAlphabetic } ?? false
        return isForeignLetter && positions[position] == key
    }
}
