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
    @Test func twoVisitsTakeTwo() { #expect(photos(close: [0...4, 30...31, 50...51], until: 60).count == 2) }
    @Test func singleFalseAlarmTakesNone() { #expect(photos(close: [30...30.2], until: 40).isEmpty) }
    @Test func armedAfterTenSecondsAtLatest() { #expect((10..<11).contains(photos(close: [0...30], until: 30).first ?? 99)) }

    @Test func touchAlwaysCounts() {
        var logic = VisitLogic(start: 0)
        let first = logic.photoDueAfterTouch(at: 1), tooSoon = logic.photoDueAfterTouch(at: 2)
        #expect(first && !tooSoon)
        for t in stride(from: 3.0, through: 60, by: 0.3) { _ = logic.photoDue(personClose: true, at: t) }
        let fourth = logic.photoDue(personClose: true, at: 60.3), touch = logic.photoDueAfterTouch(at: 60.4)
        #expect(!fourth && touch)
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
        #expect(levels([0.05, 0.12, 0.13, 0.25, 0.4]) == [.none, .none, .near, .inFront, .veryClose])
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
        #expect(approach.update(.init(body: 0.8), at: 0.3) == .inFront)
    }
}

@Suite struct Missed {
    @Test func locksOnlyWhenManyKeysNeverArrive() {
        var keys = MissedKeys(total: 100)
        for _ in 0..<20 { keys.keyArrived() }
        #expect(!keys.isTooMany(total: 120) && !keys.isTooMany(total: 124) && keys.isTooMany(total: 125))
        #expect(!keys.isTooMany(total: 110)) // gehaltene Tasten kommen öfter an, als sie gedrückt wurden
    }
}
