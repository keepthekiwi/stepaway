import AppKit
import AudioToolbox
import os

/// Lauter Warnton, wenn du deinem Bot „Alarm“ oder „Piep“ schreibst. Er kommt aus den eingebauten Lautsprechern, auch wenn
/// Kopfhörer verbunden sind oder der Ton aus ist. Danach ist alles wieder so laut wie vorher.
/// Läuft auf dem Haupt-Thread, nur `restoreVolume` geht überall.
final class Alarm {
    /// `siren` ist der Alarm, `beep` die kurze Warnung.
    enum Tone {
        case siren, beep
        var length: TimeInterval { self == .siren ? 10 : 1 }
    }

    private let find: () -> Speaker?
    private let play: (Speaker, Tone) -> (() -> Void)?
    private var playing: Tone?
    private var stopSound: (() -> Void)?
    private var timer: Timer?
    private let before = OSAllocatedUnfairLock<(speaker: Speaker, level: Speaker.Level)?>(uncheckedState: nil)

    /// `play` startet den Ton und liefert, womit er sich anhalten lässt.
    init(find: @escaping () -> Speaker? = Speaker.current, play: @escaping (Speaker, Tone) -> (() -> Void)? = Alarm.playSound) {
        self.find = find
        self.play = play
    }

    var isSirenOn: Bool { playing == .siren }

    /// Liefert `false`, wenn kein Ton herauskommt. Läuft schon ein Ton, fängt der neue von vorn an. Nur ein Piep unterbricht keine Sirene.
    func start(_ tone: Tone) -> Bool {
        if tone == .beep, isSirenOn { return true }
        stop()
        guard let speaker = find() else { return false }
        let level = speaker.read()
        before.withLockUnchecked { $0 = (speaker, level) }
        speaker.write(.loudest)
        guard let stopSound = play(speaker, tone) else { stop(); return false }
        self.stopSound = stopSound
        playing = tone
        // Der Ton setzt mit etwas Verzögerung ein. Etwas Luft am Ende, damit er nicht abgeschnitten wird.
        let end = ProcessInfo.processInfo.systemUptime + tone.length + 0.3
        // Wer am Mac steht, könnte den Ton leiser drehen. Bis zum Ende wird es darum immer wieder laut.
        let timer = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in
            if ProcessInfo.processInfo.systemUptime < end { speaker.write(.loudest) } else { self?.stop() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        return true
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        stopSound?()
        stopSound = nil
        playing = nil
        restoreVolume()
    }

    func restoreVolume() {
        before.withLockUnchecked {
            if let old = $0 { old.speaker.write(old.level) }
            $0 = nil
        }
    }

    // MARK: Ton

    private static func playSound(on speaker: Speaker, _ tone: Tone) -> (() -> Void)? {
        guard let sound = NSSound(data: wav(tone)) else { return nil }
        sound.playbackDeviceIdentifier = speaker.uid
        guard sound.play() else { return nil }
        return { sound.stop() }
    }

    /// Der Ton als WAV. Die Sirene geht zweimal pro Sekunde von 900 auf 3000 Hz und zurück.
    /// Der Piep springt 12-mal pro Sekunde zwischen 2700 und 4100 Hz, das klingt schriller als ein gleichmäßiger Ton.
    static func wav(_ tone: Tone, rate: Int = 44_100) -> Data {
        let count = Int(tone.length * Double(rate))
        var phase = 0.0
        let step: Double = 2 * Double.pi / Double(rate)
        let samples = (0..<count).map { (n: Int) -> Int16 in
            let sweep: Double = 0.5 - 0.5 * cos(step * 2 * Double(n))
            let trill: Double = n * 24 / rate % 2 == 0 ? 2700 : 4100
            phase += step * (tone == .siren ? 900 + 2100 * sweep : trill)
            return Int16(tanh(4 * sin(phase)) * 32_000).littleEndian // fast ein Rechteck, das klingt lauter als ein Sinus
        }
        var data = Data()
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(Data("RIFF".utf8)); add(UInt32(36 + count * 2)); data.append(Data("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(rate)); add(UInt32(rate * 2)); add(UInt16(2)); add(UInt16(16))
        data.append(Data("data".utf8)); add(UInt32(count * 2))
        samples.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}

/// Ein Tonausgang. `nil` in `Level` heißt: Das lässt sich dort nicht einstellen.
struct Speaker {
    struct Level: Equatable {
        var volume: Float?, isMuted: Bool?
        static let loudest = Level(volume: 1, isMuted: false)
    }

    var uid: String
    var read: () -> Level
    var write: (Level) -> Void

    /// Die eingebauten Lautsprecher. Hat der Mac keine, der Ausgang, der gerade gewählt ist.
    static func current() -> Speaker? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        let builtIn = all().first {
            value($0, kAudioDevicePropertyTransportType, UInt32(0)) == kAudioDeviceTransportTypeBuiltIn
                && value($0, kAudioDevicePropertyDataSource, UInt32(0), scope: kAudioObjectPropertyScopeOutput) == internalSpeaker
        }
        guard let id = builtIn ?? value(system, kAudioHardwarePropertyDefaultOutputDevice, AudioObjectID(0)), id != 0,
              let uid = value(id, kAudioDevicePropertyDeviceUID, nil as Unmanaged<CFString>?)??.takeRetainedValue() else { return nil }
        let volume = kAudioHardwareServiceDeviceProperty_VirtualMainVolume, mute = kAudioDevicePropertyMute, output = kAudioObjectPropertyScopeOutput
        return Speaker(uid: uid as String, read: {
            Level(volume: value(id, volume, Float32(0), scope: output), isMuted: value(id, mute, UInt32(0), scope: output).map { $0 != 0 })
        }, write: { level in
            if let new = level.volume { set(id, volume, Float32(new), scope: output) }
            if let new = level.isMuted { set(id, mute, UInt32(new ? 1 : 0), scope: output) }
        })
    }

    private static let internalSpeaker: UInt32 = 0x6973_706B // „ispk“, Kopfhörer am Kabel melden „hdpn“

    private static func all() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func value<T: BitwiseCopyable>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ start: T,
                                 scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> T? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value = start, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func set<T: BitwiseCopyable>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ new: T, scope: AudioObjectPropertyScope) {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value = new
        _ = AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }
}
