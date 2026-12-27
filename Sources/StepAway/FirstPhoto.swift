import Foundation

/// So lange nach dem Aktivieren gibt es noch keine Fotos. Sonst wärst du beim Weggehen selbst drauf.
/// Bleibst du länger sitzen, wartet `VisitLogic` außerdem, bis du gegangen bist.
enum FirstPhoto {
    static let choices = [0, 10, 30, 60, 120]
    static var wait: Int {
        get { (UserDefaults.standard.object(forKey: "firstPhotoAfter") as? Int).flatMap { choices.contains($0) ? $0 : nil } ?? 30 }
        set { UserDefaults.standard.set(newValue, forKey: "firstPhotoAfter") }
    }
    static func name(_ seconds: Int) -> String {
        seconds == 0 ? L("right away", "sofort") : L("after \(seconds) seconds", "nach \(seconds) Sekunden")
    }
}
