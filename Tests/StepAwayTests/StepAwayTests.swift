import AppKit
import CoreVideo
import Foundation
import Testing
@testable import StepAway

/// Spielt Zeiträume mit naher Person durch und liefert die Fotozeitpunkte.
private func photos(close: [ClosedRange<Double>], until end: Double) -> [Double] {
    var logic = VisitLogic(start: 0)
    return stride(from: 0, through: end, by: 0.3).filter { t in
        logic.photoDue(personClose: close.contains { $0.contains(t) }, at: t)
    }
}

@Suite struct Visits {
    @Test func leavingTakesNoPhoto() { #expect(photos(close: [0...8], until: 40).isEmpty) }
    @Test func shortVisitTakesOne() { #expect(photos(close: [0...4, 30...31], until: 40).count == 1) }
    @Test func longVisitTakesThree() { #expect(photos(close: [0...4, 30...59], until: 70).count == 3) }
    /// Sonst könnte jemand die drei Fotos abwarten und hätte dann Ruhe.
    @Test func thenOneAMinute() { #expect(photos(close: [0...4, 30...330], until: 340).count == 3 + 4) }
    @Test func twoVisitsTakeTwo() { #expect(photos(close: [0...4, 30...31, 50...51], until: 60).count == 2) }
    @Test func singleFalseAlarmTakesNone() { #expect(photos(close: [30...30.2], until: 40).isEmpty) }
    @Test func armedAfterTenSecondsAtLatest() {
        var logic = VisitLogic(start: 0)
        for t in stride(from: 0.0, through: 9.9, by: 0.3) { _ = logic.photoDue(personClose: true, at: t) }
        let early = logic.isArmed
        _ = logic.photoDue(personClose: true, at: 10)
        #expect(!early && logic.isArmed)
    }

    @Test func touchAlwaysCounts() {
        var logic = VisitLogic(start: 0)
        let first = logic.photoDueAfterTouch(at: 1), tooSoon = logic.photoDueAfterTouch(at: 2)
        #expect(first && !tooSoon)
        for t in stride(from: 12.0, through: 30, by: 0.3) { _ = logic.photoDue(personClose: true, at: t) }
        let fourth = logic.photoDue(personClose: true, at: 30.3), touch = logic.photoDueAfterTouch(at: 30.4)
        #expect(!fourth && touch)
    }
}

@Suite struct Waiting {
    @Test func noPhotoBeforeTheTimeIsUp() {
        var logic = VisitLogic(start: 0, wait: 30)
        var photos: [Double] = []
        for t in stride(from: 0.0, through: 40, by: 0.3) {
            if logic.photoDue(personClose: t < 5 || t > 20, at: t) { photos.append(t) }
            if t < 30, logic.photoDueAfterTouch(at: t) { photos.append(-1) }
        }
        #expect(photos.first! >= 30 && photos.first! < 30.4 && photos.count == 3)
    }

    /// Wer nach dem Aktivieren einfach sitzen bleibt, löst nichts aus, egal wie lange. Tasten und Klicks zählen weiter.
    @Test func stayingTakesNoPhoto() {
        var logic = VisitLogic(start: 0, wait: 30)
        var photos = 0
        for t in stride(from: 0.0, through: 600, by: 0.3) where logic.photoDue(personClose: true, at: t) { photos += 1 }
        let touch = logic.photoDueAfterTouch(at: 601)
        #expect(photos == 0 && !logic.hasLeft && touch)
    }

    /// Zurückgelehnt oder kurz nicht erkannt heißt nicht weg.
    @Test func leaningBackIsNotLeaving() {
        var logic = VisitLogic(start: 0, wait: 30)
        var photos = 0
        for t in stride(from: 0.0, through: 120, by: 0.3) {
            let isClose = t.truncatingRemainder(dividingBy: 40) > 30, isMissed = t.truncatingRemainder(dividingBy: 15) < 8
            if logic.photoDue(personClose: isClose && !isMissed, stillThere: !isMissed, at: t) { photos += 1 }
        }
        #expect(photos == 0)
        let r = PersonFinder.Result(body: 0.5, face: 0)
        #expect(!r.isClose(.near) && r.isStillThere(.near))
        #expect(!PersonFinder.Result(body: 0.3, face: 0.08).isStillThere(.near))
    }

    @Test func visitAfterLeavingCounts() {
        var logic = VisitLogic(start: 0, wait: 30)
        var photos: [Double] = []
        for t in stride(from: 0.0, through: 100, by: 0.3) where logic.photoDue(personClose: t < 50 || t > 70, at: t) { photos.append(t) }
        #expect(photos.count == 3 && photos[0] > 70 && photos[0] < 71)
    }

    /// Im Energiesparmodus war die Kamera aus. Die Zeit bis zur ersten Berührung zählt als weg.
    @Test func cameraOffCountsAsLeaving() {
        var logic = VisitLogic(start: 0, wait: 30)
        _ = logic.photoDue(personClose: true, at: 300)
        #expect(logic.hasLeft)
    }

    @Test func touchCountsRightAfterwards() {
        var logic = VisitLogic(start: 100, wait: 10)
        let early = logic.photoDueAfterTouch(at: 109.9), later = logic.photoDueAfterTouch(at: 110)
        #expect(!early && later)
    }
}

@Suite struct Keys {
    private func actions(_ keys: String, pause: Double = 0.3) -> [KeyCode.Action] {
        var code = KeyCode()
        return keys.enumerated().map { code.press(isRight: $1 == "g", at: Double($0) * pause) }
    }
    @Test func threeTimesOpens() { #expect(actions("ggg") == [.none, .none, .open]) }
    @Test func interruptedDoesNot() { #expect(!actions("ggxg").contains(.open)) }
    @Test func tooSlowDoesNot() { #expect(!actions("ggg", pause: 3).contains(.open)) }
    @Test func oneMistakeIsFine() { #expect(actions("xggg").last == .open); #expect(!actions("x").contains(.lock)) }
    @Test func secondMistakeLocks() { #expect(actions("xy") == [.none, .lock]); #expect(actions("xggy").last == .lock) }

    @Test func letterDecidesNotThePosition() {
        #expect(UnlockKey.matches("g", typed: "g", position: 5))
        #expect(UnlockKey.matches("g", typed: "G", position: 5))
        #expect(!UnlockKey.matches("z", typed: "y", position: 6))   // deutsche Tastatur: dort liegt Y
        #expect(UnlockKey.matches("z", typed: "z", position: 16))
        #expect(UnlockKey.matches("g", typed: "п", position: 5))    // kyrillische Tastatur
        #expect(!UnlockKey.matches("g", typed: "п", position: 4))
        #expect(!UnlockKey.matches("g", typed: nil, position: 5))
        #expect(!UnlockKey.matches("g", typed: "\u{1b}", position: 53))
    }
}

@Suite struct Texts {
    @Test func followsTheSystemLanguage() {
        #expect(Language.preferred(["de-DE", "en-US"]) == .german)
        #expect(Language.preferred(["de"]) == .german)
        #expect(Language.preferred(["en-US", "de-DE"]) == .english)
        #expect(Language.preferred(["fr-FR"]) == .english)
        #expect(Language.preferred([]) == .english)
    }
}

@Suite struct OldPhotos {
    @Test func deletesOnlyOwnPhotosOlderThanTenDays() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("stepaway-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let now = Date()
        func name(daysAgo d: Double) -> String { Cleanup.fileName(for: now.addingTimeInterval(-d * 86400)) }
        let old = [name(daysAgo: 10.1), name(daysAgo: 40)]
        let keep = [name(daysAgo: 9.9), name(daysAgo: 0), "Holiday.jpg", "2020-01-01_00-00-00.jpg",
                    "StepAway_2020-01-01_00-00-00 copy.jpg", "StepAway_2020-01-01_00-00-00.png"]
        for file in old + keep { FileManager.default.createFile(atPath: folder.appendingPathComponent(file).path, contents: Data()) }
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("StepAway_2020-01-01_00-00-00.jpg"), withIntermediateDirectories: true)

        #expect(Cleanup.deleteOld(in: folder, days: 10, now: now) == 2)
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(Set(left) == Set(keep + ["StepAway_2020-01-01_00-00-00.jpg"]))
        #expect(Cleanup.deleteOld(in: folder, days: 3, now: now) == 1) // 9,9 Tage alt
    }
    @Test func twoPhotosInOneSecondBothStay() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("stepaway-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = Date().addingTimeInterval(-11 * 86400)
        for _ in 0..<3 { FileManager.default.createFile(atPath: Cleanup.freeFile(for: old, in: folder).path, contents: Data()) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 3)
        #expect(Cleanup.deleteOld(in: folder, days: 10) == 3)
    }
    @Test func neverLongerThanTenDays() {
        #expect([0, -5, 1, 7, 10, 11, 9999].map(Storage.allowed) == [10, 1, 1, 7, 10, 10, 10])
    }
    @Test func missingFolderFallsBack() {
        #expect(Storage.usable(nil) == Storage.standard)
        #expect(Storage.usable("/not-there/photos") == Storage.standard)
        #expect(Storage.usable("/usr/bin/true") == Storage.standard) // kein Ordner
        #expect(Storage.usable("/usr/bin").path == "/usr/bin")
        #expect(!Storage.canWrite(to: URL(fileURLWithPath: "/usr/bin")))
    }
    @Test func chosenFolderKeepsItsPermissions() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("stepaway-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        defer { try? FileManager.default.removeItem(at: folder) }
        try Storage.create(folder)
        #expect(Storage.canWrite(to: folder))
        #expect(try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int == 0o755)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }
}

@Suite struct Reports {
    @Test func failuresAreNotReportedAsNobodyThere() {
        var report = Camera.Report()
        report.delivered = 100; report.checked = 20; report.isArmed = true; report.duration = 60
        #expect(report.problem == nil)
        report.longestGap = 300
        #expect(report.problem != nil && report.text == report.problem)
        report.longestGap = 0; report.notSaved = 1
        #expect(report.problem != nil && report.text == report.problem)
    }
    @Test func quickReturnIsNoCameraFailure() {
        var report = Camera.Report()
        report.duration = 3
        #expect(report.problem == nil)
        report.duration = 30
        #expect(report.problem != nil)
    }
}

@Suite struct System {
    @Test func lockFunctionExists() { #expect(ScreenLock.systemFunction != nil) }
}

@Suite struct Mouse {
    @Test func movingCounts() {
        var mouse = MouseWatch(at: CGPoint(x: 100, y: 100))
        let moved = mouse.hasMoved(to: CGPoint(x: 160, y: 100)), still = mouse.hasMoved(to: CGPoint(x: 160, y: 100))
        #expect(moved && !still)
    }
    @Test func wobblingTableDoesNot() {
        var mouse = MouseWatch(at: .zero)
        let wobble = [(4, 3), (-5, 2), (6, -4)].contains { mouse.hasMoved(to: CGPoint(x: $0.0, y: $0.1)) }
        #expect(!wobble)
    }
}

@Suite struct OwnMessage {
    @Test func isTidiedUp() {
        #expect(Message.clean("  Finger\n weg!  ") == "Finger weg!")
        #expect(Message.clean(" \n ").isEmpty)
        #expect(Message.clean(String(repeating: "a", count: 500)).count == Message.longest)
    }
    @Test func longOnesGetSmaller() {
        #expect(Message.fontSize(for: "Weg!", width: 2000) == 100)
        #expect(Message.fontSize(for: String(repeating: "a", count: 120), width: 2000) < 70)
    }
}

@Suite struct Gaze {
    @Test func followsThePerson() {
        #expect(PersonFinder.gaze(to: nil, mirrored: false) == .zero)
        let left = CGPoint(x: 0.1, y: 0.9) // links im Kamerabild, also rechts vor dem Bildschirm
        #expect(PersonFinder.gaze(to: left, mirrored: false) == CGPoint(x: 1, y: 1))
        #expect(PersonFinder.gaze(to: left, mirrored: true) == CGPoint(x: -1, y: 1))
    }
}

@Suite struct Approaching {
    /// Gesichtshöhen im Abstand von 0,3 Sekunden.
    private func levels(_ faces: [CGFloat]) -> [Nearness] {
        var approach = Approach()
        return faces.enumerated().map { approach.update(.init(face: $1), at: Double($0) * 0.3) }
    }
    @Test func growsStepByStep() {
        #expect(levels([0.05, 0.12, 0.13, 0.25, 0.32, 0.4]) == [.none, .none, .near, .near, .inFront, .veryClose])
    }
    @Test func singleFalseAlarmShowsNothing() { #expect(levels([0, 0.5, 0, 0]).allSatisfy { $0 == .none }) }
    @Test func doesNotFlicker() {
        #expect(levels([0.4, 0.4, 0.36, 0.39, 0.35]).dropFirst().allSatisfy { $0 == .veryClose })
        #expect(levels([0.12, 0.12, 0, 0.12]).last == .near)
    }
    @Test func goesBlackAgain() {
        #expect(levels([0.4, 0.4, 0.12] + Array(repeating: 0, count: 7)).last == Nearness.none)
        #expect(levels([0.4, 0.4, 0.12]).last == .near)
    }
    @Test func bodyCountsWhenTheFaceIsHidden() {
        var approach = Approach()
        _ = approach.update(.init(body: 0.8), at: 0)
        #expect(approach.update(.init(body: 0.8), at: 0.3) == .near)
        #expect(approach.update(.init(body: 1.1), at: 0.6) == .inFront)
    }
}

@Suite struct Reaches {
    /// Gesichtshöhen: hinten im Raum, ein paar Schritte entfernt, direkt am Mac, davor, ganz nah.
    let faces: [CGFloat] = [0.06, 0.14, 0.26, 0.32, 0.42]

    @Test func closeUpModeIgnoresPeopleFartherAway() {
        #expect(faces.map { PersonFinder.Result(face: $0).isClose(.room) } == [false, true, true, true, true])
        #expect(faces.map { PersonFinder.Result(face: $0).isClose(.near) } == [false, false, true, true, true])
        func level(_ face: CGFloat, _ reach: Reach) -> Nearness {
            var approach = Approach(reach)
            _ = approach.update(.init(face: face), at: 0)
            return approach.update(.init(face: face), at: 0.3)
        }
        #expect(faces.map { level($0, .room) } == [.none, .near, .near, .inFront, .veryClose])
        #expect(faces.map { level($0, .near) } == [.none, .none, .near, .inFront, .veryClose])
        // Bei jeder Empfindlichkeit kommt erst das Auge, dann der Spruch, dann Rot. Und alles ist erreichbar.
        for percent in Reach.range {
            let steps = stride(from: 0.05, through: 0.44, by: 0.005).map { level($0, Reach(percent: percent)) }
            #expect(steps == steps.sorted() && Set(steps).isSuperset(of: [.near, .inFront, .veryClose]))
        }
    }

    @Test func percentMatchesTheFixedModesAndGrowsEvenly() {
        #expect(abs(Reach.room.minFace - 0.10) < 0.0001 && abs(Reach.room.minBody - 0.35) < 0.0001)
        #expect(abs(Reach.near.minFace - 0.22) < 0.0001 && abs(Reach.near.minBody - 0.75) < 0.0001)
        let all = Reach.range.map(Reach.init(percent:))
        #expect(zip(all, all.dropFirst()).allSatisfy { $0.minFace > $1.minFace && $0.minBody > $1.minBody })
        #expect(zip(all, all.dropFirst()).allSatisfy { Searchlight($0).fieldsNeeded >= Searchlight($1).fieldsNeeded })
        #expect(Searchlight(.room).fieldsNeeded == 5 && Searchlight(.near).fieldsNeeded == 30)
        #expect(Reach(percent: 0).percent == 10 && Reach(percent: 500).percent == 100)
        // Auch die kleinste Stufe muss erreichbar sein: So groß war ein Gesicht ganz nah vor der Kamera.
        #expect(all[0].minFace < 0.43)
    }

    @Test func settingsAlwaysFitOnTheScreen() {
        #expect(SettingsWindow.contentHeight(500, on: 800) == 500)
        #expect(SettingsWindow.contentHeight(900, on: 800) == 690)
    }

    @Test func wavesStopAtTheChosenRange() {
        for percent in [10, 30, 70, 100] {
            let all = stride(from: 0.0, to: 6, by: 0.05).flatMap { ReachView.waves(at: $0, percent: percent) }
            #expect(all.max()! <= CGFloat(percent) / 100 && all.max()! > CGFloat(percent) / 100 - 0.05)
        }
    }

    @Test func farMovementInTheDarkKeepsTheScreenDark() {
        func turnsOn(_ reach: Reach, moving: Int) -> Bool {
            var light = Searchlight(reach)
            for i in 0..<20 {
                light.update((0..<144).map { $0 < moving && i > 9 ? 20 : 5 }, personFound: false, at: Double(i) * 0.3)
                if light.isOn { return true }
            }
            return false
        }
        #expect(turnsOn(.room, moving: 10) && !turnsOn(.near, moving: 10) && turnsOn(.near, moving: 60))
    }
}

@Suite struct Missed {
    @Test func locksOnlyWhenManyKeysNeverArrive() {
        var keys = MissedKeys(total: 100)
        for _ in 0..<20 { keys.keyArrived() }
        #expect(!keys.isTooMany(total: 120) && !keys.isTooMany(total: 124) && keys.isTooMany(total: 125))
    }
}

@Suite struct Lighting {
    private func image(_ format: OSType, _ value: UInt8) -> CVPixelBuffer {
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, 640, 360, format, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &made)
        let image = made!
        CVPixelBufferLockBaseAddress(image, [])
        defer { CVPixelBufferUnlockBaseAddress(image, []) }
        if CVPixelBufferIsPlanar(image) {
            memset(CVPixelBufferGetBaseAddressOfPlane(image, 0)!, Int32(value), CVPixelBufferGetBytesPerRowOfPlane(image, 0) * 360)
            memset(CVPixelBufferGetBaseAddressOfPlane(image, 1)!, 128, CVPixelBufferGetBytesPerRowOfPlane(image, 1) * 180)
        } else {
            let bytes = CVPixelBufferGetBaseAddress(image)!.assumingMemoryBound(to: UInt8.self)
            for i in 0..<CVPixelBufferGetBytesPerRow(image) * 360 { bytes[i] = i % 2 == 1 ? value : 128 }
        }
        return image
    }

    @Test func measuresHowBrightTheImageIs() throws {
        for format in [kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelFormatType_422YpCbCr8] {
            #expect(try #require(Light.brightness(of: Light.fields(of: image(format, 16)))) == 0)
            #expect(try #require(Light.brightness(of: Light.fields(of: image(format, 235)))) == 1)
            #expect(try #require(Light.brightness(of: Light.fields(of: image(format, 40)))) < Light.darkBelow)
            #expect(try #require(Light.brightness(of: Light.fields(of: image(format, 110)))) > Light.darkBelow)
        }
        #expect(Light.brightness(of: Light.fields(of: image(kCVPixelFormatType_32BGRA, 0))) == nil)
    }

    @Test func getsBrighterStepByStepOnlyInTheDark() {
        let steps: [Nearness] = [.none, .near, .inFront, .veryClose]
        let levels = steps.map { Light.level(for: $0, room: .dark) }
        #expect(levels == levels.sorted() && Set(levels).count == 4 && levels[0] == 0 && levels[3] < 1)
        #expect(steps.allSatisfy { Light.level(for: $0, room: .bright) == 0 })
    }
}

@Suite struct Searching {
    /// Rauschendes, fast schwarzes Bild. `person` hellt ein paar Felder ein wenig auf.
    private func fields(_ seed: inout UInt64, person: Float = 0) -> [Float] {
        (0..<144).map { i in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return 6 + Float(seed >> 40) / Float(1 << 24) * 0.8 + (i % 16 < 6 && i > 60 ? person : 0)
        }
    }

    @Test func noiseAloneNeverTurnsTheLightOn() {
        var light = Searchlight(), seed: UInt64 = 3
        for i in 0..<3000 { light.update(fields(&seed), personFound: false, at: Double(i) * 0.3); #expect(!light.isOn) }
    }

    @Test func slowApproachTurnsItOnAndNobodyTurnsItOffAgain() {
        var light = Searchlight(), seed: UInt64 = 5, t = 0.0
        for _ in 0..<20 { light.update(fields(&seed), personFound: false, at: t); t += 0.3 }
        var person: Float = 0
        while !light.isOn, person < 6 { person += 0.3; light.update(fields(&seed, person: person), personFound: false, at: t); t += 0.3 }
        #expect(light.isOn)
        let on = t
        while light.isOn { light.update(fields(&seed), personFound: false, at: t); t += 0.3 }
        #expect(t - on < 4)
        // Danach erst einmal Pause, auch wenn sich wieder etwas tut
        light.update(fields(&seed), personFound: false, at: t + 1)
        light.update(fields(&seed, person: 20), personFound: false, at: t + 1.3)
        light.update(fields(&seed, person: 20), personFound: false, at: t + 1.6)
        #expect(!light.isOn)
    }

    @Test func staysOnWhileSomeoneIsThere() {
        var light = Searchlight(), seed: UInt64 = 9, t = 0.0
        for i in 0..<12 { light.update(fields(&seed, person: i > 8 ? 10 : 0), personFound: false, at: t); t += 0.3 }
        #expect(light.isOn)
        for _ in 0..<40 { light.update(fields(&seed), personFound: true, at: t); t += 0.3; #expect(light.isOn) }
    }

    @Test func glowKeepsItselfOnButARealLampTurnsItOff() {
        #expect(Light.room(0.05, before: .bright) == .veryDark && Light.room(0.15, before: .veryDark) == .veryDark)
        #expect(Light.room(0.15, before: .bright) == .dark && Light.room(0.35, before: .veryDark) == .bright)
        #expect(Light.room(0.25, before: .veryDark) == .veryDark && Light.room(0.25, before: .dark) == .bright)
        #expect(Light.level(for: .none, room: .veryDark) > 0 && Light.level(for: .none, room: .dark) == 0)
        #expect(Light.level(for: .none, room: .dark, searching: true) > Light.level(for: .near, room: .dark))
    }
}

@Suite struct Sending {
    @Test func onlyRealTokensAreAccepted() {
        #expect(Telegram.isToken("123456:" + String(repeating: "a", count: 35)))
        for wrong in ["", "123456", "123456:short", "123456:" + String(repeating: "a", count: 35) + "/../x", "x y:" + String(repeating: "a", count: 35)] {
            #expect(!Telegram.isToken(wrong))
        }
    }

    @Test func tokenFileIsPrivateAndCanBeRemoved() throws {
        let original = Telegram.file, folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        Telegram.file = folder.appendingPathComponent("telegram.json")
        defer { Telegram.file = original; try? FileManager.default.removeItem(at: folder) }
        #expect(Telegram.account == nil)
        let account = Telegram.Account(token: "1:x", chat: 5, name: "Test", isOn: true, listens: nil, alarms: true, beeps: true)
        Telegram.account = account
        #expect(Telegram.account == account)
        #expect(try FileManager.default.attributesOfItem(atPath: Telegram.file.path)[.posixPermissions] as? Int == 0o600)
        Telegram.account = nil
        #expect(!FileManager.default.fileExists(atPath: Telegram.file.path))
    }
}

@Suite struct Pairing {
    func message(_ text: String, chat: Int64, type: String = "private", age: TimeInterval = 5) -> [String: Any] {
        ["message": ["text": text, "date": Date().timeIntervalSince1970 - age, "chat": ["id": chat, "type": type]] as [String: Any]]
    }
    @Test func onlyWhoSendsTheNumberIsConnected() {
        let updates = [message("Hallo", chat: 1), message("123456", chat: 2, type: "group"), message("654321", chat: 3), message(" 123 456", chat: 4), message("Hallo", chat: 5)]
        #expect(Telegram.sender(of: "123456", in: updates)?["id"] as? Int64 == 4)
        #expect(Telegram.sender(of: "111111", in: updates) == nil)
        #expect(Telegram.sender(of: "123456", in: [message("123456", chat: 9, age: 3600)]) == nil)
        #expect(Telegram.newCode().count == 6)
    }
    @Test func namesCannotTrick() {
        #expect(Telegram.cleanName("A\u{202E}b\nc") == "Abc")
        #expect(Telegram.cleanName(String(repeating: "x", count: 300)).count == 40)
    }
}

@Suite struct PhotoOnRequest {
    let now = Date()
    func message(_ text: String, chat: Int64 = 7, from: Int64 = 7, type: String = "private", age: TimeInterval = 1) -> [String: Any] {
        ["update_id": 1, "message": ["text": text, "date": now.timeIntervalSince1970 - age, "from": ["id": from], "chat": ["id": chat, "type": type]] as [String: Any]]
    }
    func request(_ messages: [String: Any]..., photos: Bool? = true, alarms: Bool? = true, beeps: Bool? = true) -> [TelegramListener.Request] {
        let account = Telegram.Account(token: "1:x", chat: 7, name: "Test", isOn: false, listens: photos, alarms: alarms, beeps: beeps)
        return TelegramListener.requests(in: messages, for: account, now: now)
    }

    @Test func onlyTheOwnerGetsAPhoto() {
        for word in ["Foto", "photo", " /foto ", "Foto!", "FOTO"] { #expect(request(message(word)) == [.photo]) }
        #expect(request(message("Foto", chat: 8, from: 8)) == [])
        #expect(request(message("Foto", from: 8)) == [])
        #expect(request(message("Foto", type: "group")) == [])
        #expect(request(["update_id": 1]) == [])
        #expect(request(message("Hallo", chat: 8, from: 8), message("Foto")) == [.photo])
    }

    @Test func oldWishesAndOtherTexts() {
        #expect(request(message("Foto", age: 3600)) == [.tooOld])
        #expect(request(message("Foto", age: 3600), message("Foto")) == [.photo])
        #expect(request(message("Hallo")) == [.help])
        #expect(request(message("Hallo", age: 3600)) == [])
        #expect(request() == [])
    }

    @Test func alarmOnlyForTheOwner() {
        for word in ["alarm", "Alarm", "ALARM!", " /alarm "] { #expect(request(message(word)) == [.alarm]) }
        #expect(request(message("Alarm", chat: 8, from: 8)) == [])
        #expect(request(message("Alarm", type: "group")) == [])
        #expect(request(message("Alarm", age: 3600)) == [.tooOld])
        #expect(request(message("Foto"), message("Alarm"), message("Alarm")) == [.alarm, .photo])
    }

    @Test func beepOnlyForTheOwner() {
        for word in ["Piep", "piep", "/piep", "/Piep", "Piep!", "beep", "/beep"] { #expect(request(message(word)) == [.beep]) }
        #expect(request(message("Piep", chat: 8, from: 8)) == [])
        #expect(request(message("Piep", age: 3600)) == [.tooOld])
        #expect(request(message("Foto"), message("Piep"), message("Alarm")) == [.alarm, .beep, .photo])
    }

    @Test func helpAlwaysWorks() {
        for word in ["help", "Help", "/help", "/Help", "Hilfe", "/start"] {
            #expect(request(message(word)) == [.help])
            #expect(request(message(word), photos: false, alarms: true, beeps: nil) == [.help])
        }
        #expect(request(message("Help", chat: 8, from: 8)) == [])
        #expect(request(message("Alarm"), message("Help")) == [.alarm, .help])
    }

    /// Jedes Wort aus der Liste muss beim Antippen auch wirken. Was aus ist, steht nicht darin.
    @Test func helpListsOnlyWhatIsOn() {
        func listed(photos: Bool?, beeps: Bool?, alarms: Bool?) -> [[TelegramListener.Request]] {
            let account = Telegram.Account(token: "1:x", chat: 7, name: "Test", isOn: false, listens: photos, alarms: alarms, beeps: beeps)
            let text = TelegramListener.help(for: account)
            #expect(!text.contains("("))
            return text.split(separator: "\n").filter { $0.hasPrefix("/") }.map { request(message(String($0.prefix { $0 != ":" }))) }
        }
        #expect(listed(photos: true, beeps: true, alarms: true) == [[.photo], [.beep], [.alarm], [.help]])
        #expect(listed(photos: true, beeps: nil, alarms: true) == [[.photo], [.alarm], [.help]])
        #expect(listed(photos: false, beeps: true, alarms: false) == [[.beep], [.help]])
    }

    @Test func eachSwitchCountsOnItsOwn() {
        #expect(request(message("Alarm"), alarms: false) == [.help])
        #expect(request(message("Alarm"), alarms: nil) == [.help])
        #expect(request(message("Foto"), photos: false) == [.help])
        #expect(request(message("Piep"), beeps: false) == [.help])
        #expect(request(message("Piep"), beeps: nil) == [.help])
        #expect(request(message("Foto"), message("Alarm"), photos: false) == [.alarm])
    }

    /// Wer die App schon eingerichtet hat, behält seine Verbindung. Der Alarm ist dann aus.
    @Test func oldAccountsStillWork() throws {
        let old = Data(#"{"token":"1:x","chat":7,"name":"Test","isOn":true,"listens":true}"#.utf8)
        let account = try JSONDecoder().decode(Telegram.Account.self, from: old)
        #expect(account.listens == true && account.alarms == nil && account.beeps == nil)
    }
}

/// Alles ohne echten Ton.
@Suite struct LoudAlarm {
    final class Fake {
        var level = Speaker.Level(volume: 0.2, isMuted: true), sounds = 0
        lazy var speaker = Speaker(uid: "x", read: { self.level }, write: { self.level = $0 })
    }

    @Test @MainActor func isLoudAndThenAsBefore() {
        let fake = Fake(), quiet = fake.level
        let alarm = Alarm(find: { fake.speaker }, play: { _, _ in fake.sounds += 1; return { fake.sounds -= 1 } })
        #expect(alarm.start(.siren))
        #expect(fake.level == .loudest && fake.sounds == 1)
        #expect(alarm.start(.siren)) // ein zweiter Alarm darf sich nicht „laut“ als vorher merken
        #expect(fake.level == .loudest && fake.sounds == 1)
        alarm.stop()
        #expect(fake.level == quiet && fake.sounds == 0)
        fake.level.volume = 0.7
        alarm.restoreVolume() // ohne Alarm ändert sich nichts
        #expect(fake.level.volume == 0.7)
    }

    @Test @MainActor func withoutSoundNothingChanges() {
        let fake = Fake(), quiet = fake.level
        #expect(!Alarm(find: { nil }, play: { _, _ in {} }).start(.siren))
        #expect(!Alarm(find: { fake.speaker }, play: { _, _ in nil }).start(.beep))
        #expect(fake.level == quiet)
    }

    @Test @MainActor func beepNeverCutsTheSiren() {
        let fake = Fake(), quiet = fake.level
        var tones: [Alarm.Tone] = []
        let alarm = Alarm(find: { fake.speaker }, play: { _, tone in tones.append(tone); return {} })
        #expect(alarm.start(.beep) && !alarm.isSirenOn)
        #expect(alarm.start(.siren) && alarm.isSirenOn) // andersherum schon
        #expect(alarm.start(.beep) && alarm.isSirenOn)
        #expect(tones == [.beep, .siren])
        alarm.stop()
        #expect(!alarm.isSirenOn && fake.level == quiet)
    }

    /// Nach dem Piep wird es von allein wieder so laut wie vorher.
    @Test @MainActor func beepEndsByItself() async throws {
        let fake = Fake(), quiet = fake.level
        let alarm = Alarm(find: { fake.speaker }, play: { _, _ in fake.sounds += 1; return { fake.sounds -= 1 } })
        #expect(alarm.start(.beep))
        try await Task.sleep(for: .seconds(0.8))
        #expect(fake.level == .loudest && fake.sounds == 1)
        try await Task.sleep(for: .seconds(1.7))
        #expect(fake.level == quiet && fake.sounds == 0)
    }

    @Test(arguments: [Alarm.Tone.siren, .beep]) func soundIsLoudAndLongEnough(_ tone: Alarm.Tone) throws {
        let data = Alarm.wav(tone)
        #expect(data.count == 44 + 2 * 44_100 * Int(tone.length))
        let samples = data.dropFirst(44).withUnsafeBytes { Array($0.bindMemory(to: Int16.self)) }.map { Double($0) / 32_768 }
        #expect(sqrt(samples.map { $0 * $0 }.reduce(0, +) / Double(samples.count)) > 0.8)
        #expect(NSSound(data: data).map { abs($0.duration - tone.length) < 0.1 } == true)
    }
}

@Suite struct SavingPower {
    /// Anteil der Zeit, in der die Kamera an ist, nach der ersten Minute.
    func share(_ plan: PowerPlan, wakeAt: Double? = nil, from: Double = 60, to: Double = 660) -> Double {
        var rest = CameraRest(start: 0), on = 0, all = 0
        for t in stride(from: 0.0, to: to, by: 0.5) {
            if let wakeAt, abs(t - wakeAt) < 0.1 { rest.wake(at: t) }
            let off = rest.shouldRest(plan, at: t)
            if t >= from { all += 1; on += off ? 0 : 1 }
        }
        return Double(on) / Double(all)
    }

    @Test func stepsFollowTheBattery() {
        #expect(PowerPlan(battery: nil) == .always)
        #expect([100, 51].allSatisfy { PowerPlan(battery: $0) == .relaxed })
        #expect([50, 21].allSatisfy { PowerPlan(battery: $0) == .glances })
        #expect([20, 0].allSatisfy { PowerPlan(battery: $0) == .onTouch })
    }

    @Test func cameraWorksLessAndLess() {
        #expect(share(.always) == 1 && share(.relaxed) == 1)
        #expect((0.1...0.2).contains(share(.glances)))
        #expect(share(.onTouch) == 0)
    }

    @Test func chosenModeWaitsForATouch() {
        for minutes in 1...3 {
            var rest = CameraRest(start: 0, touchMinutes: minutes)
            #expect(rest.isResting)
            #expect([0.5, 30, 500].allSatisfy { rest.shouldRest(.onTouch, at: $0) })
            for touch in [1000.0, 2000] { // danach beginnt es von vorn
                rest.wake(at: touch)
                let end = touch + Double(minutes) * 60
                let on = !rest.shouldRest(.onTouch, at: touch) && !rest.shouldRest(.onTouch, at: end - 1), off = rest.shouldRest(.onTouch, at: end + 1)
                #expect(on && off)
            }
        }
    }

    @Test func waitingIsNoCameraFailure() {
        var report = Camera.Report()
        report.duration = 3600; report.resting = 3600; report.waitsForTouch = true
        #expect(report.problem == nil)
        report.resting = 3000 // eingeschaltet, aber kein Bild
        #expect(report.problem != nil)
    }

    @Test func touchWakesForAWhile() {
        #expect(share(.onTouch, wakeAt: 100, from: 100, to: 129) == 1)
        #expect(share(.onTouch, wakeAt: 100, from: 131, to: 300) == 0)
        #expect(share(.glances, wakeAt: 100, from: 100, to: 129) == 1)
    }
}

@Suite struct Dimming {
    final class Fake {
        var level: Float? = 0.65
        var panel: Backlight.Panel { .init(level: { self.level }, set: { if self.level != nil { self.level = $0 } }) }
    }
    let fake = Fake(), defaults = UserDefaults(suiteName: "StepAwayTests.\(UUID().uuidString)")!

    @Test func darkOnlyWhileThereIsNothingToSee() {
        let light = Backlight(panel: fake.panel, defaults: defaults)
        light.update(isNeeded: false, at: 0)
        #expect(fake.level == 0.65) // erst ausblenden lassen
        light.update(isNeeded: false, at: 1.1)
        #expect(fake.level == 0 && light.isDark)
        light.update(isNeeded: true, at: 5)
        #expect(fake.level == 0.65 && !light.isDark)
        light.update(isNeeded: false, at: 5.5)
        light.update(isNeeded: false, at: 6)
        #expect(fake.level == 0.65) // die Pause zählt neu
        light.update(isNeeded: false, at: 6.6)
        #expect(fake.level == 0)
    }

    @Test func staysDarkWhenMacOSBrightensAndStillRestoresTheOldLevel() {
        let light = Backlight(panel: fake.panel, defaults: defaults)
        light.update(isNeeded: false, at: 0); light.update(isNeeded: false, at: 2)
        fake.level = 0.2
        light.update(isNeeded: false, at: 3)
        #expect(fake.level == 0)
        light.restore()
        #expect(fake.level == 0.65)
    }

    @Test func comesBackAfterACrash() {
        let first = Backlight(panel: fake.panel, defaults: defaults)
        first.update(isNeeded: false, at: 0); first.update(isNeeded: false, at: 2)
        Backlight(panel: fake.panel, defaults: defaults).recover()
        #expect(fake.level == 0.65)
        fake.level = 0.3 // beim nächsten Start gilt der alte Wert nicht mehr
        Backlight(panel: fake.panel, defaults: defaults).recover()
        #expect(fake.level == 0.3)
    }

    @Test func closedLidAndExternalMonitorsAreLeftAlone() {
        let light = Backlight(panel: fake.panel, defaults: defaults)
        light.update(isNeeded: false, at: 0); light.update(isNeeded: false, at: 2)
        fake.level = nil // zugeklappt
        light.restore()
        fake.level = 0 // wieder aufgeklappt
        light.restore()
        #expect(fake.level == 0.65 && !light.isDark)
        fake.level = nil
        light.update(isNeeded: false, at: 10); light.update(isNeeded: false, at: 12)
        #expect(!light.isDark)
    }
}

@Suite struct ComingBack {
    let back = Date(timeIntervalSince1970: 1000)

    @Test func onlyTheLastSecondsCount() {
        #expect(OwnReturn.start(unlocked: back, lockedByKeys: nil) == back - 15)
        #expect(OwnReturn.start(unlocked: back, lockedByKeys: back - 600) == back - 15)
        // Gerade erst haben falsche Tasten gesperrt: Die Fotos davon bleiben.
        #expect(OwnReturn.start(unlocked: back, lockedByKeys: back - 5) == back - 2)
        // Nie weg gewesen: Dann warst du es die ganze Zeit selbst, außer falsche Tasten haben gesperrt.
        #expect(OwnReturn.start(unlocked: back, lockedByKeys: nil, neverLeft: true) == .distantPast)
        #expect(OwnReturn.start(unlocked: back, lockedByKeys: back - 600, neverLeft: true) == back - 597)
    }

    @Test func deletesOnlyOwnPhotos() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let photos = [60.0, 16, 14, 1].map { Photo(file: folder.appendingPathComponent("\($0).jpg"), taken: back - $0) }
        try photos.forEach { try Data("x".utf8).write(to: $0.file) }
        let kept = OwnReturn.remove(from: photos, since: OwnReturn.start(unlocked: back, lockedByKeys: nil))
        #expect(kept == Array(photos.prefix(2)))
        #expect(photos.map { FileManager.default.fileExists(atPath: $0.file.path) } == [true, true, false, false])
    }
}

@Suite struct LoginLaunch {
    private func openEvent(_ reason: Int?) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication),
                                           targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        if let reason { event.setParam(NSAppleEventDescriptor(enumCode: OSType(reason)), forKeyword: AEKeyword(keyAEPropData)) }
        return event
    }
    @Test func loginIsQuiet() { #expect(AppDelegate.isLoginLaunch(openEvent(Int(keyAELaunchedAsLogInItem)))) }
    @Test func openingByHandShowsTheHint() { #expect(!AppDelegate.isLoginLaunch(openEvent(nil)) && !AppDelegate.isLoginLaunch(nil)) }
}
