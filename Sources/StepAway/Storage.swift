import Foundation

/// Wo die Fotos liegen und wie lange sie bleiben.
enum Storage {
    static let longestDays = 10
    static let standard = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("StepAway", isDirectory: true)

    static var days: Int {
        get { allowed(UserDefaults.standard.integer(forKey: "photoDays")) }
        set { UserDefaults.standard.set(allowed(newValue), forKey: "photoDays") }
    }
    /// 0 heißt: nie eingestellt.
    static func allowed(_ days: Int) -> Int { days == 0 ? longestDays : min(max(days, 1), longestDays) }

    /// Der gewählte Ordner. Fehlt er gerade, etwa weil eine Platte nicht angeschlossen ist, der normale.
    static var folder: URL {
        get { usable(UserDefaults.standard.string(forKey: "photoFolder")) }
        set {
            UserDefaults.standard.set(newValue.path, forKey: "photoFolder")
            if !used.contains(newValue.path) { UserDefaults.standard.set(used + [newValue.path], forKey: "usedFolders") }
        }
    }

    static func usable(_ path: String?) -> URL {
        var isFolder: ObjCBool = false
        guard let path, FileManager.default.fileExists(atPath: path, isDirectory: &isFolder), isFolder.boolValue else { return standard }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// Auch in früher gewählten Ordnern werden alte Fotos noch gelöscht.
    private static var used: [String] { UserDefaults.standard.stringArray(forKey: "usedFolders") ?? [] }
    static var allFolders: [URL] { [standard] + used.filter { $0 != standard.path }.map { URL(fileURLWithPath: $0, isDirectory: true) } }

    /// Legt nur den eigenen Ordner an und schützt nur ihn. An einem selbst gewählten ändert die App nichts.
    static func create(_ folder: URL) throws {
        guard folder.path == standard.path else { return }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
    }

    /// Probiert es aus. So fragt macOS auch gleich nach dem Zugriff und nicht erst, wenn alles schwarz ist.
    static func canWrite(to folder: URL) -> Bool {
        let probe = folder.appendingPathComponent(".stepaway-\(UUID().uuidString)")
        guard (try? Data().write(to: probe)) != nil else { return false }
        try? FileManager.default.removeItem(at: probe)
        return true
    }
}
