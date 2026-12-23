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
        var delivered = 0, checked = 0, close = 0, errors = 0, restarts = 0, notSaved = 0
        var duration: TimeInterval = 0, longestGap: TimeInterval = 0
        var largest = PersonFinder.Result()
        var isArmed = false

        /// Was nicht geklappt hat. Wird auch gemeldet, wenn es Fotos gibt.
        var problem: String? {
            if notSaved > 0 {
                return L("Some photos couldn’t be saved. Is your disk full?", "Manche Fotos ließen sich nicht speichern. Ist die Festplatte voll?")
            }
            if delivered == 0, duration >= 10 {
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
            if !isArmed {
                return L("You were back before the camera was ready. Getting ready can take up to 10 seconds.",
                         "Du warst zurück, bevor die Kamera bereit war. Das kann bis zu 10 Sekunden dauern.")
            }
            if close > 0 { return L("Someone was close only for a moment.", "Es war nur ganz kurz jemand nah.") }
            return L("Nobody came close enough. ", "Es kam niemand nah genug. ") + Camera.describe(largest)
        }
    }

    /// Der Text entsteht erst beim Anzeigen, damit die Sprache nur auf dem Haupt-Thread gelesen wird.
    struct TestResult { var photo: URL?; var text: () -> String }

    static func describe(_ r: PersonFinder.Result) -> String {
        func percent(_ x: CGFloat) -> Int { Int((x * 100).rounded(.down)) }
        let b = percent(r.body), f = percent(r.face), minB = percent(PersonFinder.minBody), minF = percent(PersonFinder.minFace)
        return L("Largest detection by image height: upper body \(b)% (needs \(minB)%), face \(f)% (needs \(minF)%).",
                 "Größter Treffer nach Bildhöhe: Oberkörper \(b) % (nötig \(minB) %), Gesicht \(f) % (nötig \(minF) %).")
    }

    /// Wo jemand ist und wie nah, auf dem Haupt-Thread.
    var onPerson: ((CGPoint, Nearness) -> Void)?

    private let checkInterval: TimeInterval = 0.3
    private let queue = DispatchQueue(label: "stepaway.camera", autoreleaseFrequency: .workItem)
    private let log = Logger(subsystem: "local.stepaway", category: "camera")
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private var session = AVCaptureSession()
    private var wanted = false
    private var logic = VisitLogic(start: 0)
    private var approach = Approach()
    private var lastFrame: TimeInterval = 0
    private var lastCheck = -Double.infinity
    private var image: CVPixelBuffer?
    private var imageTime = -Double.infinity
    private var firstFrame: TimeInterval?        // seit dem letzten Einschalten
    private var lastDelivered: TimeInterval = 0
    private var failedStarts = 0
    private var started: TimeInterval = 0
    private var touchWaiting: TimeInterval?
    private var photos: [URL] = []
    private var report = Report()
    private var test: ((TestResult) -> Void)?
    private var testFrom: TimeInterval = 0

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    // MARK: Beobachten

    /// Klappt das Einschalten nicht, versucht es `reviveIfNeeded` weiter.
    func start() {
        queue.async { [self] in
            reset(at: now)
            wanted = true
            _ = turnOn()
        }
    }

    func stop(done: @escaping ([URL], Report) -> Void) {
        queue.async { [self] in
            wanted = false
            turnOff()
            report.duration = now - started
            report.longestGap = max(report.longestGap, now - lastDelivered)
            logReport("end")
            let photos = photos, report = report
            onMain { done(photos, report) }
        }
    }

    /// Jemand hat eine falsche Taste oder die Maustaste gedrückt.
    func touched() {
        queue.async { [self] in
            guard wanted else { return }
            // Startet die Kamera noch oder fällt sie gerade aus, holt das nächste brauchbare Bild das Foto nach.
            guard let image, now - imageTime < 1.5, isExposed(at: now) else { touchWaiting = now; return }
            if logic.photoDueAfterTouch(at: now) { save(image) }
        }
    }

    /// Die ersten Bilder nach dem Einschalten sind oft noch zu dunkel.
    private func isExposed(at time: TimeInterval) -> Bool { firstFrame.map { time - $0 >= 1 } ?? false }

    /// Startet die Kamera neu, wenn keine Bilder mehr kommen: nach 6 Sekunden, dann immer seltener.
    func reviveIfNeeded() {
        queue.async { [self] in
            guard wanted, test == nil, now - lastFrame > min(6 * pow(2, Double(failedStarts)), 120) else { return }
            failedStarts += 1
            report.restarts += 1
            log.error("no images, restart \(self.report.restarts)")
            turnOff()
            _ = turnOn()
        }
    }

    private func logReport(_ moment: String) {
        let r = report
        log.notice("\(moment, privacy: .public): delivered=\(r.delivered) checked=\(r.checked) close=\(r.close) errors=\(r.errors) notSaved=\(r.notSaved) gap=\(r.longestGap) restarts=\(r.restarts) armed=\(r.isArmed) body=\(r.largest.body) face=\(r.largest.face) photos=\(self.photos.count)")
    }

    /// Der Mac wurde gesperrt oder entsperrt: hält fest, ob die Kamera weiter Bilder liefert.
    func note(_ moment: String) { queue.async { [self] in logReport(moment) } }

    // MARK: Testfoto

    /// Macht ein Foto, ohne schwarzen Bildschirm.
    func takeTestPhoto(done: @escaping (TestResult) -> Void) {
        queue.async { [self] in
            reset(at: now)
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
    }

    private func test(_ image: CVPixelBuffer) {
        guard let photo = save(image) else {
            finishTest(TestResult { L("The photo couldn’t be saved.", "Das Foto ließ sich nicht speichern.") })
            return
        }
        do {
            let r = try PersonFinder.check(VNImageRequestHandler(cvPixelBuffer: image))
            finishTest(TestResult(photo: photo) {
                (r.isClose ? L("Person detected. ", "Person erkannt. ")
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
        logic = VisitLogic(start: time)
        approach = Approach()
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
        let time = now
        report.longestGap = max(report.longestGap, time - lastDelivered)
        lastFrame = time
        lastDelivered = time
        failedStarts = 0
        if firstFrame == nil { firstFrame = time }
        report.delivered += 1
        guard wanted, time - lastCheck >= checkInterval, let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastCheck = time
        self.image = image
        imageTime = time
        if let touch = touchWaiting, isExposed(at: time) {
            touchWaiting = nil
            if time - touch < 20, logic.photoDueAfterTouch(at: time) { save(image) }
        }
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
        if result.isClose { report.close += 1 }
        report.largest.body = max(report.largest.body, result.body)
        report.largest.face = max(report.largest.face, result.face)
        let due = logic.photoDue(personClose: result.isClose, at: time)
        report.isArmed = logic.isArmed
        // Wer nach dem Aktivieren erst noch aufsteht, wird nicht angeschaut.
        let nearness = logic.isArmed ? approach.update(result, at: time) : .none
        let gaze = PersonFinder.gaze(to: result.head, mirrored: mirrored)
        onMain { [weak self] in self?.onPerson?(gaze, nearness) }
        if due { save(image) }
    }

    @discardableResult
    private func save(_ image: CVPixelBuffer) -> URL? {
        let name = Cleanup.fileName(for: Date())
        // Klappt es im gewählten Ordner nicht, kommt das Foto in den normalen.
        let chosen = Storage.folder
        for folder in chosen.path == Storage.standard.path ? [chosen] : [chosen, Storage.standard] {
            let file = folder.appendingPathComponent(name)
            do {
                try Storage.create(folder)
                try ci.writeJPEGRepresentation(of: CIImage(cvPixelBuffer: image), to: file,
                                               colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) // nur für dich lesbar
                photos.append(file)
                return file
            } catch {
                log.error("saving: \(error.localizedDescription, privacy: .public)")
            }
        }
        report.notSaved += 1
        return nil
    }
}
