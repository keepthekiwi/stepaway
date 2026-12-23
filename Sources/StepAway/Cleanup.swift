import Foundation

/// Löscht eigene Fotos, die älter als 10 Tage sind. Alles andere im Ordner bleibt unberührt.
enum Cleanup {
    static let maxAge: TimeInterval = 10 * 24 * 60 * 60

    private static let nameFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "'StepAway_'yyyy-MM-dd_HH-mm-ss"
        f.isLenient = false
        return f
    }()

    static func fileName(for date: Date) -> String { nameFormat.string(from: date) + ".jpg" }

    /// Aufnahmezeit aus dem Dateinamen, nil bei fremden oder umbenannten Dateien.
    static func takenAt(_ file: URL) -> Date? {
        guard file.pathExtension == "jpg" else { return nil }
        let name = file.deletingPathExtension().lastPathComponent
        guard let date = nameFormat.date(from: name), nameFormat.string(from: date) == name else { return nil }
        return date
    }

    @discardableResult
    static func deleteOld(in folder: URL, now: Date = Date()) -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey])) ?? []
        var deleted = 0
        for file in files {
            guard let date = takenAt(file), now.timeIntervalSince(date) > maxAge,
                  (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { continue }
            do {
                try FileManager.default.removeItem(at: file)
                deleted += 1
            } catch {
                NSLog("StepAway: could not delete an old photo: \(error.localizedDescription)")
            }
        }
        return deleted
    }
}
