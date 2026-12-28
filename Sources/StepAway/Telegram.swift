import Foundation
import os

/// Schickt neue Fotos über deinen eigenen Telegram-Bot an dich. Ohne eingerichteten Bot geht die App nie ins Netz.
enum Telegram {
    struct Account: Codable, Equatable { var token: String, chat: Int64, name: String, isOn: Bool, listens: Bool?, alarms: Bool?, beeps: Bool? }
    /// `busy`: später noch mal, frühestens nach so vielen Sekunden. `other`: Telegram lehnt ab.
    enum Problem: Error { case wrongToken, unreachable, busy(TimeInterval), noMessageYet, other(String) }

    static let host = "api.telegram.org"
    /// Der übliche Weg und ein zweiter Server von Telegram. Über manche VPNs ist der erste zeitweise nicht erreichbar.
    static var servers = [URL(string: "https://api.telegram.org")!, URL(string: "https://149.154.167.220")!] {
        didSet { route.withLock { $0 = (nil, nil) } }
    }
    static var file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("StepAway/telegram.json")
    static var pauses: [TimeInterval] = [3, 10, 30, 60, 120, 300, 600]
    static var longest: TimeInterval = 24 * 60 * 60 // so lange werden Fotos nachgesendet
    static var patience: TimeInterval = 6 // so lange darf ein Server für seine Antwort brauchen
    private static let log = Logger(subsystem: "local.stepaway", category: "telegram")

    /// Der Zugangscode steht nur in dieser Datei, lesbar nur für dich.
    static var account: Account? {
        get { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Account.self, from: $0) } }
        set {
            guard let new = newValue, let data = try? JSONEncoder().encode(new) else { try? FileManager.default.removeItem(at: file); return }
            let files = FileManager.default
            try? files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            // Erst geschützt daneben schreiben, dann tauschen. So ist die Datei nie halb voll, auch nicht auf einer vollen Platte.
            let draft = file.appendingPathExtension("new")
            try? files.removeItem(at: draft)
            guard files.createFile(atPath: draft.path, contents: data, attributes: [.posixPermissions: 0o600]),
                  (try? Data(contentsOf: draft)) == data, rename(draft.path, file.path) == 0 else {
                try? files.removeItem(at: draft)
                log.error("account not saved")
                return
            }
        }
    }

    static func isToken(_ text: String) -> Bool { text.range(of: #"^\d{5,}:[A-Za-z0-9_-]{30,}$"#, options: .regularExpression) != nil }

    private static let session: URLSession = {
        URLSession(configuration: .ephemeral, delegate: Guard(), delegateQueue: nil)
    }()

    /// Auch beim zweiten Server muss das Zertifikat auf api.telegram.org lauten, sonst wird abgebrochen.
    private final class Guard: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
                        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
            guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
                  challenge.protectionSpace.host != Telegram.host, let trust = challenge.protectionSpace.serverTrust else {
                completionHandler(.performDefaultHandling, nil); return
            }
            SecTrustSetPolicies(trust, SecPolicyCreateSSL(true, Telegram.host as CFString))
            if SecTrustEvaluateWithError(trust, nil) { completionHandler(.useCredential, URLCredential(trust: trust)) }
            else { completionHandler(.cancelAuthenticationChallenge, nil) }
        }

        /// Der Zugangscode steht in der Adresse und soll nirgends anders hin.
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }

    /// Fragt alle Server gleichzeitig, ohne Zugangscode, und nimmt den ersten, der antwortet.
    /// Der Server, der gerade nicht ging, kommt nur dran, wenn sonst keiner antwortet.
    private static func findServer(avoiding bad: URL? = nil, done: @escaping (URL?) -> Void) {
        let lock = NSLock(), tried = servers.filter { $0 != bad }
        var open = tried.count, isDone = false
        if open == 0 { done(nil) }
        for server in tried {
            var request = URLRequest(url: server, timeoutInterval: patience)
            request.setValue(server.scheme == "https" ? host : nil, forHTTPHeaderField: "Host")
            session.dataTask(with: request) { _, response, _ in
                lock.lock()
                open -= 1
                let isFirst = !isDone && (response != nil || open == 0)
                if isFirst { isDone = true }
                lock.unlock()
                guard isFirst else { return }
                if response != nil { done(server) } else if bad != nil { findServer(done: done) } else { done(nil) }
            }.resume()
        }
    }

    // MARK: Verbinden

    static var connectTime: TimeInterval = 180 // so lange wartet die App auf die Zahl

    /// Der Empfänger beweist mit einer Zufallszahl, dass er vor diesem Mac sitzt. Den Bot finden und ihm schreiben kann jeder.
    /// Derselbe Bot bleibt ohne neue Zahl bei derselben Person.
    static func connect(token: String, code: String, hello: String, isWanted: @escaping () -> Bool, waiting: @escaping (String) -> Void,
                        done: @escaping (Result<Account, Problem>) -> Void) {
        func confirm(_ new: Account) {
            call(token, "sendMessage", ["chat_id": "\(new.chat)", "text": hello]) { result in done(result.map { _ in new }) }
        }
        call(token, "getMe") { result in
            switch result {
            case .failure(let problem): done(.failure(problem))
            case .success(let me):
                if let account, account.token == token { confirm(account); return }
                let bot = (me as? [String: Any])?["username"] as? String ?? "bot"
                waiting(bot)
                findSender(of: code, token: token, from: 0, until: Date() + connectTime, isWanted: isWanted) { result in
                    guard case .success(let chat) = result, let id = (chat["id"] as? NSNumber)?.int64Value else {
                        if case .failure(let problem) = result { done(.failure(problem)) }
                        return
                    }
                    let name = cleanName([chat["first_name"], chat["last_name"]].compactMap { $0 as? String }.joined(separator: " "))
                    confirm(Account(token: token, chat: id, name: name.isEmpty ? "\(id)" : name, isOn: true, listens: nil, alarms: nil, beeps: nil))
                }
            }
        }
    }

    private static func findSender(of code: String, token: String, from next: Int, until end: Date, isWanted: @escaping () -> Bool,
                                   done: @escaping (Result<[String: Any], Problem>) -> Void) {
        guard isWanted(), Date() < end else { done(.failure(.noMessageYet)); return }
        waitForMessages(token: token, from: next, seconds: 20) { result in
            if case .failure(.other(let text)) = result { done(.failure(.other(text))); return } // etwa ein Bot, der schon woanders läuft
            guard case .success(let updates) = result else {
                DispatchQueue.global().asyncAfter(deadline: .now() + 2) { findSender(of: code, token: token, from: next, until: end, isWanted: isWanted, done: done) }
                return
            }
            if let chat = sender(of: code, in: updates) { done(.success(chat)); return }
            let last = updates.compactMap { $0["update_id"] as? Int }.max()
            findSender(of: code, token: token, from: last.map { $0 + 1 } ?? next, until: end, isWanted: isWanted, done: done)
        }
    }

    /// Nur ein Gespräch mit einer Person, keine Gruppe, und keine alte Nachricht. Geht die Uhr etwas falsch, klappt es trotzdem.
    static func sender(of code: String, in updates: [[String: Any]], now: Date = Date()) -> [String: Any]? {
        updates.compactMap { $0["message"] as? [String: Any] }.first { message in
            (message["chat"] as? [String: Any])?["type"] as? String == "private"
                && now.timeIntervalSince1970 - ((message["date"] as? NSNumber)?.doubleValue ?? 0) < 600
                && (message["text"] as? String)?.filter { !$0.isWhitespace } == code
        }?["chat"] as? [String: Any]
    }

    static func newCode() -> String { String(Int.random(in: 100_000...999_999)) } // kommt aus dem sicheren Zufall des Systems

    /// Namen bei Telegram sind frei wählbar, auch mit Umbrüchen und Steuerzeichen.
    static func cleanName(_ name: String) -> String {
        String(String.UnicodeScalarView(name.unicodeScalars.filter { ![.control, .format, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory) }).prefix(40))
    }

    // MARK: Senden

    /// Ein Foto, das noch zu Telegram muss.
    private struct Parcel { var photo: URL, caption: String, account: Account, isRequested: Bool, since = Date(), waits: TimeInterval = 0, failures = 0 }

    // Alles hier nur auf dem Haupt-Thread. Es geht immer nur ein Foto auf einmal raus, auch nach einem Tag ohne Internet.
    private static var parcels: [Parcel] = []
    private static var current: Parcel?
    private static var lost = 0
    private static var retry: Timer?
    private static var notBefore = Date.distantPast // Telegram bittet manchmal um eine Pause
    /// Diesen Zugangscode nimmt Telegram nicht mehr an.
    static var rejected: String?
    static var rejectedText: String {
        L("Telegram no longer accepts your bot’s token, so you aren’t getting photos. Reconnect your bot in Settings.",
          "Telegram nimmt den Zugangscode deines Bots nicht mehr an. Deshalb kommen keine Fotos an. Verbinde deinen Bot in den Einstellungen neu.")
    }

    /// Neue Fotos gehen nur raus, wenn das eingeschaltet ist. Ein angefordertes geht nur an den, der gefragt hat.
    /// `waits`: So lange bleibt es noch hier, falls du es gerade selbst bist.
    static func send(_ photo: URL, askedBy asker: Account? = nil, waits: TimeInterval = 0) {
        guard let account = asker ?? account, wants(account, asker != nil) else { return }
        let taken = Date().formatted(date: .abbreviated, time: .standard)
        let caption = asker == nil ? taken : L("Photo: ", "Foto: ") + taken // so erkennst du, welches du angefordert hast
        let parcel = Parcel(photo: photo, caption: caption, account: account, isRequested: asker != nil, waits: waits)
        onMain {
            if asker == nil { parcels.append(parcel) } else { parcels.insert(parcel, at: 0) }
            sendNext()
        }
    }

    /// Der Mac hat sich gesperrt oder schläft ein: Jetzt warten die Fotos nicht mehr.
    static func stopWaiting() {
        for i in parcels.indices { parcels[i].waits = 0 }
        sendNext()
    }

    /// Du bist zurück: Was seit `start` entstanden ist und noch wartet, geht nicht mehr raus.
    static func drop(since start: Date) { parcels.removeAll { !$0.isRequested && $0.waits > 0 && $0.since > start } }

    private static func wants(_ account: Account, _ isRequested: Bool) -> Bool { isRequested ? account.listens == true : account.isOn }

    /// Wurde Telegram inzwischen abgeschaltet oder jemand anders verbunden, geht nichts mehr raus.
    private static func isWanted(_ parcel: Parcel, by now: Account?) -> Bool {
        guard let now else { return false }
        return now.token == parcel.account.token && now.chat == parcel.account.chat && wants(now, parcel.isRequested)
    }

    private static func sendNext() {
        retry?.invalidate()
        guard current == nil else { return }
        let account = account
        parcels.removeAll { !isWanted($0, by: account) || !FileManager.default.fileExists(atPath: $0.photo.path) }
        guard !parcels.isEmpty else { return }
        guard notBefore <= Date() else { sendNext(in: notBefore.timeIntervalSinceNow); return }
        // Die Reihe bleibt, wie sie ist: Wartet das erste, sind die dahinter noch neuer.
        let pause = parcels[0].since.timeIntervalSinceNow + parcels[0].waits
        guard pause <= 0 else { sendNext(in: pause + 0.05); return }
        let parcel = parcels.removeFirst()
        current = parcel
        call(parcel.account.token, "sendPhoto", ["chat_id": "\(parcel.account.chat)", "caption": parcel.caption], photo: parcel.photo) { result in
            onMain { sent(parcel, result) }
        }
    }

    private static func sendNext(in pause: TimeInterval) {
        let timer = Timer(timeInterval: pause, repeats: false) { _ in sendNext() }
        RunLoop.main.add(timer, forMode: .common)
        retry = timer
    }

    private static func sent(_ parcel: Parcel, _ result: Result<Any, Problem>) {
        current = nil
        switch result {
        case .success: log.notice("photo sent, attempt \(parcel.failures + 1)")
        case .failure(.wrongToken):
            log.error("photo not sent: token rejected")
            rejected = parcel.account.token
            lost += 1
        case .failure(.other(let text)): // zum Beispiel den Bot blockiert: noch mal hilft nicht
            log.error("photo refused: \(text, privacy: .public)")
            lost += 1
        case .failure(let problem): // kein Internet oder Telegram gerade überlastet: später noch mal
            var parcel = parcel
            parcel.failures += 1
            log.error("photo not sent, attempt \(parcel.failures)")
            guard Date().timeIntervalSince(parcel.since) < longest else { lost += 1; break }
            parcels.insert(parcel, at: 0)
            if case .busy(let pause) = problem { notBefore = Date() + pause }
            sendNext(in: pauses[min(parcel.failures, pauses.count) - 1])
            return
        }
        sendNext()
    }

    /// Wie viele Fotos nicht angekommen sind. Was gerade erst rausgeht, zählt noch nicht.
    static func unsent() -> Int {
        let account = account
        let all = (parcels + [current].compactMap { $0 }).filter { isWanted($0, by: account) }
        let isStuck = all.contains { $0.failures > 0 } // dann hängen auch die dahinter
        let open = all.filter { isStuck || Date().timeIntervalSince($0.since) > 10 }
        defer { lost = 0 }
        return account == nil ? 0 : open.count + lost
    }

    static func reply(_ text: String, to account: Account) {
        call(account.token, "sendMessage", ["chat_id": "\(account.chat)", "text": text]) { _ in }
    }

    /// Telegram antwortet erst, wenn eine Nachricht da ist, spätestens nach `seconds`.
    static func waitForMessages(token: String, from next: Int, seconds: Int = 50, done: @escaping (Result<[[String: Any]], Problem>) -> Void) {
        call(token, "getUpdates", ["offset": "\(next)", "timeout": "\(seconds)", "allowed_updates": #"["message"]"#], tries: 1, wait: TimeInterval(seconds) + 15) { result in
            done(result.map { $0 as? [[String: Any]] ?? [] })
        }
    }

    // MARK: Netz

    /// Der Server, der zuletzt ging, und der, der zuletzt nicht ging.
    private static let route = OSAllocatedUnfairLock<(good: URL?, bad: URL?)>(initialState: (nil, nil))

    private static func call(_ token: String, _ method: String, _ fields: [String: String] = [:], photo: URL? = nil, tries: Int = 3, wait: TimeInterval = patience,
                             done: @escaping (Result<Any, Problem>) -> Void) {
        guard isToken(token) else { done(.failure(.wrongToken)); return }
        let known = route.withLock { $0 }
        if let good = known.good { call(good, token, method, fields, photo: photo, tries: tries, wait: wait, done: done); return }
        findServer(avoiding: known.bad) { server in
            if let server { route.withLock { $0 = (server, nil) } }
            if let server { call(server, token, method, fields, photo: photo, tries: tries, wait: wait, done: done) }
            else { noConnection(-1, token, method, fields, photo: photo, tries: tries, wait: wait, done: done) }
        }
    }

    /// Hängt die Leitung kurz, hilft oft schon ein neuer Versuch. Fotos haben ihre eigenen, längeren Pausen.
    private static func noConnection(_ code: Int, _ token: String, _ method: String, _ fields: [String: String], photo: URL?, tries: Int, wait: TimeInterval,
                                     done: @escaping (Result<Any, Problem>) -> Void) {
        log.error("\(method, privacy: .public): no connection, code \(code)")
        guard photo == nil, tries > 1 else { done(.failure(.unreachable)); return }
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { call(token, method, fields, tries: tries - 1, wait: wait, done: done) }
    }

    private static func call(_ server: URL, _ token: String, _ method: String, _ fields: [String: String], photo: URL?, tries: Int, wait: TimeInterval,
                             done: @escaping (Result<Any, Problem>) -> Void) {
        var request = URLRequest(url: server.appendingPathComponent("bot\(token)").appendingPathComponent(method))
        request.timeoutInterval = photo == nil ? wait : 30
        if server.scheme == "https" { request.setValue(host, forHTTPHeaderField: "Host") }
        // Ein Formular ohne Felder lehnt Telegram ab. Ohne Angaben wird darum einfach abgefragt.
        if !fields.isEmpty {
            request.httpMethod = "POST"
            let line = "stepaway-\(UUID().uuidString)"
            request.setValue("multipart/form-data; boundary=\(line)", forHTTPHeaderField: "Content-Type")
            var body = Data()
            for (name, value) in fields { body.append(Data("--\(line)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8)) }
            if let photo {
                guard let image = try? Data(contentsOf: photo) else { done(.failure(.other("photo is gone"))); return }
                body.append(Data("--\(line)\r\nContent-Disposition: form-data; name=\"photo\"; filename=\"photo.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8))
                body.append(image)
                body.append(Data("\r\n".utf8))
            }
            body.append(Data("--\(line)--\r\n".utf8))
            request.httpBody = body
        }
        session.dataTask(with: request) { data, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let answer = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            if status == 200, answer?["ok"] as? Bool == true { done(.success(answer?["result"] ?? [:])) }
            else if response == nil {
                route.withLock { if $0.good == server { $0 = (nil, server) } }
                noConnection((error as? URLError)?.errorCode ?? 0, token, method, fields, photo: photo, tries: tries, wait: wait, done: done)
            }
            else if status == 401 || status == 404 { done(.failure(.wrongToken)) }
            else {
                let text = answer?["description"] as? String ?? "HTTP \(status)"
                let pause = ((answer?["parameters"] as? [String: Any])?["retry_after"] as? NSNumber)?.doubleValue ?? 0
                // 409 ohne Webhook: Es fragt gerade noch jemand anders nach Nachrichten.
                let passes = status == 429 || status >= 500 || (status == 409 && !text.contains("webhook"))
                done(.failure(passes ? .busy(pause) : .other(text)))
            }
        }.resume()
    }
}
