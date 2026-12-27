import Foundation

/// Löscht eigene Fotos, die älter sind als eingestellt, höchstens 10 Tage. Alles andere im Ordner bleibt unberührt.
enum Cleanup {
    private static let nameFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "'StepAway_'yyyy-MM-dd_HH-mm-ss"
        f.isLenient = false
        return f
    }()

    static func fileName(for date: Date) -> String { nameFormat.string(from: date) + ".jpg" }

    /// Ein freier Platz im Ordner. Das zweite Foto in derselben Sekunde bekommt „_2“ angehängt.
    static func freeFile(for date: Date, in folder: URL) -> URL {
        let name = nameFormat.string(from: date)
        var file = folder.appendingPathComponent(name + ".jpg"), number = 2
        while FileManager.default.fileExists(atPath: file.path) {
            file = folder.appendingPathComponent("\(name)_\(number).jpg")
            number += 1
        }
        return file
    }

    /// Aufnahmezeit aus dem Dateinamen, nil bei fremden oder umbenannten Dateien.
    static func takenAt(_ file: URL) -> Date? {
        guard file.pathExtension == "jpg" else { return nil }
        let name = file.deletingPathExtension().lastPathComponent.replacingOccurrences(of: #"(_\d\d-\d\d-\d\d)_\d+$"#, with: "$1", options: .regularExpression)
        guard let date = nameFormat.date(from: name), nameFormat.string(from: date) == name else { return nil }
        return date
    }

    @discardableResult
    static func deleteOld(in folder: URL, days: Int = Storage.days, now: Date = Date()) -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isRegularFileKey])) ?? []
        var deleted = 0
        for file in files {
            guard let date = takenAt(file), now.timeIntervalSince(date) > TimeInterval(days) * 24 * 60 * 60,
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
