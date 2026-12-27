import Foundation

/// Ein Foto und wann es entstand.
struct Photo: Equatable { var file: URL, taken: Date }

/// Kurz vor dem Entsperren steht man selbst vor der Kamera. Diese Fotos will niemand haben.
enum OwnReturn {
    static let window: TimeInterval = 15
    /// Das Foto zur letzten falschen Taste entsteht erst kurz nach dem Sperren und gehört noch dazu.
    static let afterLock: TimeInterval = 3

    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: "deletesOwnPhotos") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "deletesOwnPhotos") }
    }

    /// Ab hier gelten Fotos als die eigenen. Was falsche Tasten ausgelöst haben, die den Mac gesperrt haben, bleibt immer.
    /// `neverLeft`: Seit dem Aktivieren war immer jemand am Mac. Dann warst du es die ganze Zeit selbst.
    static func start(unlocked: Date, lockedByKeys: Date?, neverLeft: Bool = false) -> Date {
        max(neverLeft ? .distantPast : unlocked - window, lockedByKeys.map { $0 + afterLock } ?? .distantPast)
    }

    /// Löscht die eigenen Fotos und liefert die übrigen. Was sich nicht löschen lässt, bleibt in der Liste.
    static func remove(from photos: [Photo], since start: Date) -> [Photo] {
        photos.filter { photo in
            guard photo.taken > start else { return true }
            try? FileManager.default.removeItem(at: photo.file)
            return FileManager.default.fileExists(atPath: photo.file.path)
        }
    }
}
