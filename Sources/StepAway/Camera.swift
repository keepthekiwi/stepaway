import AVFoundation
import CoreImage
import os
import Vision

/// Beobachtet die eingebaute Kamera und speichert Fotos, wenn sich jemand nähert.
/// Alles außer den Rückmeldungen läuft auf `queue`.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Darf und kann die App fotografieren? `off` heißt: im Menü ausgeschaltet.
    enum Access { case off, missing, notAsked, denied, allowed }

    static var access: Access {
        guard builtIn != nil else { return .missing }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return .allowed
        case .notDetermined: return .notAsked
        default: return .denied
        }
    }

    /// Bewusst nur die eingebaute Kamera. Ein iPhone kann sich über Continuity auch als solche melden.
    private static var builtIn: AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera], mediaType: .video, position: .unspecified)
            .devices.first { !$0.isContinuityCamera }
    }

    struct Report {
        var delivered = 0, checked = 0, close = 0, errors = 0, restarts = 0, notSaved = 0, searches = 0
        var darkest: CGFloat = 1
        var duration: TimeInterval = 0, longestGap: TimeInterval = 0
        var largest = PersonFinder.Result()
        var isArmed = false
        var hasLeft = false           // wer aktiviert hat, ist danach weggegangen
        var resting: TimeInterval = 0 // so lange war sie mit Absicht aus
        var waitsForTouch = false     // so gewählt in den Einstellungen
        var wait: TimeInterval = 0    // so lange gab es am Anfang noch keine Fotos

        /// Was nicht geklappt hat. Wird auch gemeldet, wenn es Fotos gibt.
        var problem: String? {
            if notSaved > 0 {
                return L("Some photos couldn’t be saved. Is your disk full?", "Manche Fotos ließen sich nicht speichern. Ist die Festplatte voll?")
            }
            if delivered == 0, duration - resting >= 10 {
                return L("The camera didn’t deliver any images.", "Die Kamera hat keine Bilder geliefert.")
            }
            if checked > 0, errors == checked { return L("Person detection failed.", "Die Personenerkennung ist fehlgeschlagen.") }
            if longestGap >= 60 {
                let minutes = Int((longestGap / 60).rounded())
                return L("The camera was interrupted for about \(minutes) min.", "Die Kamera war etwa \(minutes) Min. lang unterbrochen.")
            }
            if longestGap >= 15 {
                return L("The camera was interrupted for about \(Int(longestGap)) seconds.",
                         "Die Kamera war etwa \(Int(longestGap)) Sekunden lang unterbrochen.")
            }
            return nil
        }

        var text: String {
            if let problem { return problem }
            if waitsForTouch, delivered == 0 { return L("Nobody used your Mac while you were away, so the camera stayed off.", "Während du weg warst, hat niemand deinen Mac benutzt. Deshalb blieb die Kamera aus.") }
            if !isArmed {
                return L("You were back before the camera was ready. Getting ready can take up to 10 seconds.",
                         "Du warst zurück, bevor die Kamera bereit war. Das kann bis zu 10 Sekunden dauern.")
            }
            if close > 0 { return L("Someone was close only for a moment.", "Es war nur ganz kurz jemand nah.") }
            return L("Nobody came close enough. ", "Es kam niemand nah genug. ") + Camera.describe(largest)
                + (waitsForTouch ? L(" The camera was only on for part of the time you were away.", " Die Kamera war nur zeitweise an, während du weg warst.")
                   : resting > 0 ? L(" To save battery, the camera wasn’t on the whole time.", " Um Akku zu sparen, war die Kamera nicht die ganze Zeit an.") : "")
        }
    }

    /// Der Text entsteht erst beim Anzeigen, damit die Sprache nur auf dem Haupt-Thread gelesen wird.
    struct TestResult { var photo: URL?; var text: () -> String }

    static func describe(_ r: PersonFinder.Result) -> String {
        func percent(_ x: CGFloat) -> Int { Int((x * 100).rounded(.down)) }
        let b = percent(r.body), f = percent(r.face), minB = percent(Reach.current.minBody), minF = percent(Reach.current.minFace)
        return L("Largest detection by image height: upper body \(b)% (needs \(minB)%), face \(f)% (needs \(minF)%).",
                 "Größter Treffer nach Bildhöhe: Oberkörper \(b) % (nötig \(minB) %), Gesicht \(f) % (nötig \(minF) %).")
    }

    /// Wo jemand ist, wie nah und wie hell der Bildschirm leuchten soll, auf dem Haupt-Thread.
    var onPerson: ((CGPoint, Nearness, CGFloat) -> Void)?
    /// Es ist dunkel und gleich entsteht ein Foto: jetzt Licht machen.
    var onFlash: (() -> Void)?
    /// Das Foto ist gemacht. `false`: Es ließ sich nicht speichern.
    var onPhoto: ((Bool) -> Void)?

    private var plan = PowerPlan.always
    private var rest = CameraRest(start: 0)
    private var isResting = false
    private var restingSince: TimeInterval = 0
    private let queue = DispatchQueue(label: "stepaway.camera", autoreleaseFrequency: .workItem)
    private let log = Logger(subsystem: "local.stepaway", category: "camera")
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private var session = AVCaptureSession()
    private var wanted = false
    private var logic = VisitLogic(start: 0)
    private var reach = Reach.room
    private var approach = Approach()
    private var room = Light.Room.bright
    private var searchlight = Searchlight()
    private var level: CGFloat = 0
    private var levelChanged = -Double.infinity
    /// Das Foto wartet auf das Licht. Kommt kein helleres Bild mehr, wird dieses hier gespeichert.
    private var waitingForLight: (since: TimeInterval, image: CVPixelBuffer)?
    private var lastFrame: TimeInterval = 0
    private var lastCheck = -Double.infinity
    private var image: CVPixelBuffer?
    private var imageTime = -Double.infinity
    private var firstFrame: TimeInterval?        // seit dem letzten Einschalten
    private var lastDelivered: TimeInterval = 0
    private var failedStarts = 0
    private var started: TimeInterval = 0
    private var touchWaiting: TimeInterval?
    private var photos: [Photo] = []
    private var report = Report()
    private var test: ((TestResult) -> Void)?
    private var testFrom: TimeInterval = 0
    private var testIsRequested = false
    private var requested: ((URL?) -> Void)?
    private var requests = 0

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    // MARK: Beobachten

    /// Klappt das Einschalten nicht, versucht es `reviveIfNeeded` weiter.
    /// `touchMinutes` über 0: Sie bleibt aus, bis jemand den Mac berührt.
    func start(touchMinutes: Int = 0) {
        queue.async { [self] in
            cancelTest() // ein angefordertes Foto darf das Aktivieren nicht aufhalten
            reset(at: now)
            wanted = true
            guard touchMinutes > 0 else { _ = turnOn(); return }
            rest = CameraRest(start: now, touchMinutes: touchMinutes)
            plan = .onTouch
            isResting = true
            restingSince = now
            report.waitsForTouch = true
        }
    }

    func stop(done: @escaping ([Photo], Report) -> Void) {
        queue.async { [self] in
            wanted = false
            finishRequest(nil)
            turnOff()
            report.duration = now - started
            if isResting { report.resting += now - restingSince } else { report.longestGap = max(report.longestGap, now - lastDelivered) }
            logReport("end")
            let photos = photos, report = report
            onMain { done(photos, report) }
        }
    }

    /// Jemand hat eine falsche Taste oder die Maustaste gedrückt.
    func touched() {
        queue.async { [self] in
            guard wanted, test == nil else { return }
            wakeUp()
            guard logic.allowsPhotos(at: now) else { return }
            // Startet die Kamera noch oder fällt sie gerade aus, holt das nächste brauchbare Bild das Foto nach.
            guard let image, now - imageTime < 1.5, isExposed(at: now) else { touchWaiting = now; return }
            if logic.photoDueAfterTouch(at: now) { takePhoto(image, at: now) }
        }
    }

    /// Im Dunkeln wird der Bildschirm erst weiß. Gespeichert wird dann ein Bild, auf dem das Licht schon zu sehen ist.
    private func takePhoto(_ image: CVPixelBuffer, at time: TimeInterval) {
        guard room != .bright else { finishPhoto(image); return }
        guard waitingForLight == nil else { return }
        waitingForLight = (time, image)
        onMain { [weak self] in self?.onFlash?() }
    }

    private func finishPhoto(_ image: CVPixelBuffer) {
        waitingForLight = nil
        levelChanged = now // das Blitzlicht geht gerade aus
        let saved = save(image) != nil
        onMain { [weak self] in self?.onPhoto?(saved) }
    }

    /// Die ersten Bilder nach dem Einschalten sind oft noch zu dunkel.
    private func isExposed(at time: TimeInterval) -> Bool { firstFrame.map { time - $0 >= 1 } ?? false }

    /// Startet die Kamera neu, wenn keine Bilder mehr kommen: nach 6 Sekunden, dann immer seltener.
    func reviveIfNeeded() {
        queue.async { [self] in
            guard wanted, test == nil, !isResting, now - lastFrame > min(6 * pow(2, Double(failedStarts)), 120) else { return }
            failedStarts += 1
            report.restarts += 1
            log.error("no images, restart \(self.report.restarts)")
            turnOff()
            _ = turnOn()
        }
    }

    /// Jemand bewegt die Maus. War die Kamera aus, gibt es gleich ein Foto, sonst schaut sie einfach weiter hin.
    func noticed() {
        queue.async { [self] in
            guard wanted, test == nil else { return }
            if isResting, logic.allowsPhotos(at: now) { touchWaiting = now }
            wakeUp()
        }
    }

    /// Passt die Kamera an Netzteil und Akku an. Wird zweimal pro Sekunde aufgerufen.
    func adapt(to new: PowerPlan) {
        queue.async { [self] in
            guard wanted, test == nil else { return }
            if new != plan { log.notice("power: \(String(describing: new), privacy: .public)") }
            plan = new
            // Solange etwas läuft, bleibt sie an.
            if requested != nil || touchWaiting != nil || waitingForLight != nil || searchlight.isOn { rest.wake(at: now) }
            let rests = rest.shouldRest(plan, at: now)
            if rests, !isResting { fallAsleep() } else if !rests, isResting { wakeUp(extends: false) }
        }
    }

    private func fallAsleep() {
        isResting = true
        restingSince = now
        turnOff()
        approach = Approach(reach)
        searchlight = Searchlight(reach)
        room = .bright
        level = 0
        onMain { [weak self] in self?.onPerson?(.zero, .none, 0) }
    }

    private func wakeUp(extends: Bool = true) {
        if extends { rest.wake(at: now) }
        guard isResting else { return }
        isResting = false
        report.resting += now - restingSince
        lastDelivered = now // die Pause war gewollt und zählt nicht als Ausfall
        lastCheck = -Double.infinity
        _ = turnOn()
    }

    private func logReport(_ moment: String) {
        let r = report
        log.notice("\(moment, privacy: .public): delivered=\(r.delivered) checked=\(r.checked) close=\(r.close) errors=\(r.errors) notSaved=\(r.notSaved) gap=\(r.longestGap) restarts=\(r.restarts) armed=\(r.isArmed) left=\(r.hasLeft) body=\(r.largest.body) face=\(r.largest.face) photos=\(self.photos.count) darkest=\(r.darkest) searches=\(r.searches)")
    }

    /// Der Mac wurde gesperrt oder entsperrt: hält fest, ob die Kamera weiter Bilder liefert.
    func note(_ moment: String) { queue.async { [self] in logReport(moment) } }

    // MARK: Testfoto

    /// Macht still ein Foto, ohne Licht und Wellen. Beobachtet die Kamera gerade, läuft das einfach weiter.
    func takeRequestedPhoto(done: @escaping (URL?) -> Void) {
        queue.async { [self] in
            guard test == nil, requested == nil else { onMain { done(nil) }; return }
            guard wanted else { startTest(isRequested: true) { done($0.photo) }; return } // direkt, sonst käme ein Aktivieren dazwischen
            requested = done
            requests += 1
            wakeUp()
            let request = requests
            queue.asyncAfter(deadline: .now() + 8) { [self] in if requests == request { finishRequest(nil) } }
        }
    }

    private func finishRequest(_ photo: URL?) {
        guard let done = requested else { return }
        requested = nil
        onMain { done(photo) }
    }

    private func cancelTest() { finishTest(TestResult { "" }) }

    /// Macht ein Foto, ohne schwarzen Bildschirm.
    func takeTestPhoto(done: @escaping (TestResult) -> Void) { queue.async { [self] in startTest(isRequested: false, done: done) } }

    /// Beim Aktivieren ohne Kamera: Ein Testfoto soll dann auch nicht mehr entstehen.
    func stopTestPhoto() { queue.async { [self] in if !testIsRequested { cancelTest() } } }

    private func startTest(isRequested: Bool, done: @escaping (TestResult) -> Void) {
        cancelTest()
        reset(at: now)
        testIsRequested = isRequested
        wanted = true
        let from = now + 2 // Belichtung einpendeln lassen
        testFrom = from
        test = done
        guard turnOn() else {
            finishTest(TestResult { L("The camera couldn’t be started.", "Die Kamera ließ sich nicht starten.") })
            return
        }
        queue.asyncAfter(deadline: .now() + 8) { [self] in
            guard testFrom == from else { return }
            finishTest(TestResult { L("The camera didn’t deliver any images.", "Die Kamera hat keine Bilder geliefert.") })
        }
    }

    private func test(_ image: CVPixelBuffer) {
        guard let photo = save(image, isRequested: testIsRequested) else {
            finishTest(TestResult { L("The photo couldn’t be saved.", "Das Foto ließ sich nicht speichern.") })
            return
        }
        if testIsRequested { finishTest(TestResult(photo: photo) { "" }); return }
        do {
            let r = try PersonFinder.check(VNImageRequestHandler(cvPixelBuffer: image))
            let reach = reach
            finishTest(TestResult(photo: photo) {
                (r.isClose(reach) ? L("Person detected. ", "Person erkannt. ")
                           : L("Nobody detected nearby. ", "Keine Person in der Nähe erkannt. ")) + Self.describe(r)
            })
        } catch {
            log.error("detection: \(error.localizedDescription, privacy: .public)")
            finishTest(TestResult(photo: photo) { L("Person detection failed.", "Die Personenerkennung ist fehlgeschlagen.") })
        }
    }

    private func finishTest(_ result: TestResult) {
        guard let done = test else { return }
        test = nil
        wanted = false
        turnOff()
        onMain { done(result) }
    }

    // MARK: Kamera

    private func reset(at time: TimeInterval) {
        photos = []
        report = Report()
        lastCheck = -Double.infinity
        touchWaiting = nil
        started = time
        lastDelivered = time
        failedStarts = 0
        report.wait = TimeInterval(FirstPhoto.wait)
        logic = VisitLogic(start: time, wait: report.wait)
        rest = CameraRest(start: time)
        isResting = false
        plan = .always
        reach = Reach.current
        approach = Approach(reach)
        room = .bright
        searchlight = Searchlight(reach)
        level = 0
        levelChanged = -Double.infinity
        waitingForLight = nil
    }

    private func turnOn() -> Bool {
        lastFrame = now
        guard setUp() else { return false }
        session.startRunning()
        lastFrame = now // der Start selbst kann dauern
        guard session.isRunning else { return false }
        slowDown()
        return true
    }

    /// Gibt Kamera und Bildspeicher ganz frei, solange nichts beobachtet wird.
    private func turnOff() {
        if session.isRunning { session.stopRunning() }
        if let waiting = waitingForLight { finishPhoto(waiting.image) }
        image = nil
        firstFrame = nil
        session = AVCaptureSession()
        ci.clearCaches()
    }

    private func setUp() -> Bool {
        guard let device = Self.builtIn,
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.beginConfiguration()
        session.sessionPreset = .high
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()
        return true
    }

    /// So wenige Bilder pro Sekunde, wie die Kamera erlaubt. Erst nach startRunning(),
    /// weil macOS den Wert beim Start zurücksetzt.
    private func slowDown() {
        guard let device = (session.inputs.first as? AVCaptureDeviceInput)?.device,
              let slowest = device.activeFormat.videoSupportedFrameRateRanges.min(by: { $0.minFrameRate < $1.minFrameRate }),
              (try? device.lockForConfiguration()) != nil else { return }
        device.activeVideoMinFrameDuration = slowest.maxFrameDuration
        device.activeVideoMaxFrameDuration = slowest.maxFrameDuration
        device.unlockForConfiguration()
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard !isResting else { return } // ein Nachzügler nach dem Ausschalten
        let time = now
        report.longestGap = max(report.longestGap, time - lastDelivered)
        lastFrame = time
        lastDelivered = time
        failedStarts = 0
        if firstFrame == nil { firstFrame = time }
        report.delivered += 1
        let isWaiting = test != nil || requested != nil || touchWaiting != nil || waitingForLight != nil
        guard wanted, time - lastCheck >= (isWaiting ? 0.3 : plan.checkInterval),
              let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastCheck = time
        self.image = image
        imageTime = time
        if let touch = touchWaiting, isExposed(at: time) {
            touchWaiting = nil
            // Gerade erst eingeschaltet: erst nachsehen, ob es dunkel ist und das Foto Licht braucht.
            if level == 0 { room = Light.room(Light.brightness(of: Light.fields(of: image)) ?? 1, before: room) }
            if time - touch < 20, logic.photoDueAfterTouch(at: time) { takePhoto(image, at: time) }
        }
        if requested != nil, isExposed(at: time) { finishRequest(save(image, isRequested: true)) }
        if let waiting = waitingForLight, time - waiting.since >= Light.beforePhoto { finishPhoto(image) }
        if test == nil {
            process(image, at: time, mirrored: connection.isVideoMirrored)
        } else if time >= testFrom {
            test(image)
        }
    }

    private func process(_ image: CVPixelBuffer, at time: TimeInterval, mirrored: Bool) {
        var result = PersonFinder.Result()
        report.checked += 1
        do {
            result = try PersonFinder.check(VNImageRequestHandler(cvPixelBuffer: image))
        } catch {
            report.errors += 1
            if report.errors == 1 { log.error("detection: \(error.localizedDescription, privacy: .public)") }
        }
        let isClose = result.isClose(reach)
        let hadLeft = logic.hasLeft
        let due = logic.photoDue(personClose: isClose, stillThere: result.isStillThere(reach), at: time)
        report.isArmed = logic.isArmed
        report.hasLeft = logic.hasLeft
        if logic.hasLeft, !hadLeft { log.notice("left, \(Int(time - self.started)) s after activating") }
        let counts = logic.hasLeft && logic.allowsPhotos(at: time) // vorher bist du es selbst
        if isClose, counts { report.close += 1 }
        // Wer zu sehen ist, wird weiter beobachtet. Reicht es weniger weit, nur, wer wirklich nah ist.
        // Bis du gegangen bist, bleibt die Kamera auch an, wenn du dich nur zurücklehnst. Ihre Pause gälte sonst als weg.
        if isClose || (!logic.hasLeft && result.isStillThere(reach)) || (reach.isWide && (result.body > 0 || result.face > 0)) { rest.wake(at: time) }
        if counts {
            report.largest.body = max(report.largest.body, result.body)
            report.largest.face = max(report.largest.face, result.face)
        }
        // Wer nach dem Aktivieren erst noch aufsteht, wird nicht angeschaut.
        let nearness = logic.isArmed ? approach.update(result, at: time) : .none
        // Solange jemand da ist, bleibt es dabei. Sonst würde das eigene Licht als hell gelten und gleich wieder ausgehen.
        let fields = Light.fields(of: image), brightness = Light.brightness(of: fields) ?? 1
        report.darkest = min(report.darkest, brightness)
        let isSettled = time - levelChanged >= Light.settles && waitingForLight == nil
        if nearness == .none, !searchlight.isOn, isSettled, isExposed(at: time) { room = Light.room(brightness, before: room) }
        if logic.isArmed { search(fields, personFound: nearness > .none, isSettled: isSettled, at: time) }
        let new = logic.isArmed ? Light.level(for: nearness, room: room, searching: searchlight.isOn) : 0
        if new != level {
            level = new
            levelChanged = time
        }
        let gaze = PersonFinder.gaze(to: result.head, mirrored: mirrored)
        onMain { [weak self] in self?.onPerson?(gaze, nearness, new) }
        if due { takePhoto(image, at: time) }
    }

    private func search(_ fields: [Float], personFound: Bool, isSettled: Bool, at time: TimeInterval) {
        guard room != .bright || searchlight.isOn else { searchlight = Searchlight(reach); return }
        // Solange sich das Licht ändert, sagt ein Vergleich nichts.
        if !isSettled, !searchlight.isOn { searchlight.settle(until: time) }
        let was = searchlight.isOn
        searchlight.update(fields, personFound: personFound, at: time)
        if searchlight.isOn, !was { report.searches += 1 }
    }

    /// Angeforderte Fotos zählen nicht als Besuch. Verschickt werden sie vom Aufrufer.
    @discardableResult
    private func save(_ image: CVPixelBuffer, isRequested: Bool = false) -> URL? {
        let date = Date()
        // Klappt es im gewählten Ordner nicht, kommt das Foto in den normalen.
        let chosen = Storage.folder
        for folder in chosen.path == Storage.standard.path ? [chosen] : [chosen, Storage.standard] {
            do {
                try Storage.create(folder)
                let file = Cleanup.freeFile(for: date, in: folder)
                try ci.writeJPEGRepresentation(of: CIImage(cvPixelBuffer: image), to: file,
                                               colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) // nur für dich lesbar
                if !isRequested {
                    photos.append(Photo(file: file, taken: date))
                    Telegram.send(file, waits: OwnReturn.isOn ? OwnReturn.window : 0)
                }
                return file
            } catch {
                log.error("saving: \(error.localizedDescription, privacy: .public)")
            }
        }
        report.notSaved += 1
        return nil
    }
}
