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

        #expect(Cleanup.deleteOld(in: folder, now: now) == 2)
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(Set(left) == Set(keep + ["StepAway_2020-01-01_00-00-00.jpg"]))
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
