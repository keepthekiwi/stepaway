import Foundation
import os

/// Wartet auf Nachrichten an deinen Bot und meldet, wenn du „Foto“, „Piep“, „Alarm“ oder „Help“ schreibst. Läuft auf dem Haupt-Thread.
final class TelegramListener {
    /// `help`: „Help“ oder ein Text, mit dem die App nichts anfangen kann.
    enum Request: Equatable { case photo, beep, alarm, help, tooOld }

    /// Länger liegt eine Nachricht nur, wenn der Mac geschlafen hat. Dann soll nicht Stunden später noch ein Foto entstehen oder ein Ton losgehen.
    static let maxAge: TimeInterval = 120
    static var pauses: [TimeInterval] = [5, 10, 30, 60]

    var onRequest: ((Request, Telegram.Account) -> Void)?
    private var account: Telegram.Account?
    private var run = 0          // steigt bei jedem Neustart, damit Antworten von vorher nichts mehr auslösen
    private var next = 0         // erste Nachricht, die noch nicht dran war
    private var lastToken = ""
    private var failures = 0
    private var activity: NSObjectProtocol?
    private let log = Logger(subsystem: "local.stepaway", category: "telegram")

    /// Übernimmt, was in den Einstellungen steht.
    func restart() {
        stop()
        guard let account = Telegram.account, account.listens == true || account.beeps == true || account.alarms == true else { return }
        if account.token != lastToken { next = 0 } // jeder Bot zählt für sich
        lastToken = account.token
        self.account = account
        // Ohne das bremst macOS die App im Hintergrund. Schlafen darf der Mac trotzdem.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Waiting for Telegram messages")
        ask(run)
    }

    func stop() {
        run += 1
        account = nil
        failures = 0
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }

    private func ask(_ current: Int) {
        guard current == run, let account else { return }
        Telegram.waitForMessages(token: account.token, from: next) { result in
            onMain { [self] in
                guard current == run else { return }
                switch result {
                case .success(let updates):
                    failures = 0
                    if let last = updates.compactMap({ $0["update_id"] as? Int }).max() { next = last + 1 }
                    Self.requests(in: updates, for: account, now: Date()).forEach { onRequest?($0, account) }
                    ask(current)
                case .failure(.wrongToken):
                    log.error("not listening: token rejected")
                    Telegram.rejected = account.token
                    stop()
                case .failure:
                    let pause = Self.pauses[min(failures, Self.pauses.count - 1)]
                    failures += 1
                    let timer = Timer(timeInterval: pause, repeats: false) { [weak self] _ in self?.ask(current) }
                    RunLoop.main.add(timer, forMode: .common)
                }
            }
        }
    }

    /// Nur Nachrichten aus dem verbundenen Chat zählen. Andere Leute können dem Bot auch schreiben, bekommen aber nie eine Antwort.
    static func requests(in updates: [[String: Any]], for account: Telegram.Account, now: Date) -> [Request] {
        let chat = account.chat
        let mine = updates.compactMap { $0["message"] as? [String: Any] }.filter { message in
            guard let from = message["chat"] as? [String: Any], from["type"] as? String == "private" else { return false }
            return (from["id"] as? NSNumber)?.int64Value == chat && ((message["from"] as? [String: Any])?["id"] as? NSNumber)?.int64Value == chat
        }
        func isFresh(_ message: [String: Any]) -> Bool {
            now.timeIntervalSince1970 - ((message["date"] as? NSNumber)?.doubleValue ?? 0) < maxAge
        }
        // Mehrere gleiche auf einmal zählen einmal. Der Alarm kommt zuerst.
        let wishes = mine.compactMap { message in wish(message["text"] as? String ?? "", for: account).map { (wish: $0, isFresh: isFresh(message)) } }
        let fresh = [Request.alarm, .beep, .photo, .help].filter { kind in wishes.contains { $0.wish == kind && $0.isFresh } }
        if !fresh.isEmpty { return fresh }
        if !wishes.isEmpty { return [.tooOld] }
        return mine.contains(where: isFresh) ? [.help] : []
    }

    /// Was in den Einstellungen aus ist, zählt wie jeder andere Text. Der Schrägstrich vorn („/alarm“) fällt mit den Satzzeichen weg.
    private static func wish(_ text: String, for account: Telegram.Account) -> Request? {
        switch text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters).union(.symbols)) {
        case "foto", "photo": account.listens == true ? .photo : nil
        case "piep", "beep": account.beeps == true ? .beep : nil
        case "alarm": account.alarms == true ? .alarm : nil
        case "help", "hilfe": .help
        default: nil
        }
    }

    /// Die Wörter mit Beschreibung, aber nur, was in den Einstellungen an ist. Mit dem Schrägstrich lassen sie sich in Telegram antippen.
    static func help(for account: Telegram.Account) -> String {
        var lines = [L("Tap a word or type it, with or without the slash:", "Tipp ein Wort an oder schreib es, mit oder ohne Schrägstrich:"), ""]
        if account.listens == true { lines.append(L("/photo: Your Mac takes a photo and sends it to you.", "/foto: Dein Mac macht ein Foto und schickt es dir.")) }
        if account.beeps == true { lines.append(L("/beep: One loud beep as a warning, 1 second long.", "/piep: Ein lauter Piepton als Warnung, 1 Sekunde lang.")) }
        if account.alarms == true { lines.append(L("/alarm: Loud siren for 10 seconds.", "/alarm: Laute Sirene, 10 Sekunden lang.")) }
        lines.append(L("/help: Shows this list.", "/help: Zeigt diese Liste."))
        return lines.joined(separator: "\n")
    }
}
