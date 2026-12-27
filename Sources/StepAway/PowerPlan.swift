import Foundation
import IOKit.ps

/// Wie viel die Kamera arbeitet. Am Netzteil immer, mit Akku in Stufen weniger.
enum PowerPlan: Equatable {
    case always      // Netzteil
    case relaxed     // Akku über 50 %: immer an, schaut aber seltener hin
    case glances     // Akku über 20 %: schaut nur ab und zu kurz hin
    case onTouch     // darunter: erst wenn jemand Maus oder Tastatur benutzt

    static let glanceEvery: TimeInterval = 30
    /// Ein Blick: Einschalten, Belichtung einpendeln, ein paar Bilder prüfen.
    static let glanceLength: TimeInterval = 5
    /// So lange bleibt die Kamera nach einer Berührung oder einer nahen Person an, wenn sie Akku spart.
    static let staysAwake: TimeInterval = 30

    /// In den Einstellungen gewählt: Kamera erst bei Berührung, dann so viele Minuten. 0 = immer an.
    static let longestTouchMinutes = 3
    static var touchMinutes: Int {
        get { min(max(UserDefaults.standard.integer(forKey: "touchMinutes"), 0), longestTouchMinutes) }
        set {
            UserDefaults.standard.set(newValue, forKey: "touchMinutes")
            if newValue > 0 { UserDefaults.standard.set(newValue, forKey: "saverMinutes") }
        }
    }
    static var saverName: String { L("Power Saver", "Energiesparmodus") }

    /// Der Haken im Menü. Es gilt die zuletzt in den Einstellungen gewählte Zeit, sonst 3 Minuten.
    static func toggleSaver() {
        let last = UserDefaults.standard.integer(forKey: "saverMinutes")
        touchMinutes = touchMinutes > 0 ? 0 : (1...longestTouchMinutes).contains(last) ? last : longestTouchMinutes
    }

    /// Bei kurzen Blicken und nach einer Berührung zählt jede Sekunde, da wird öfter geprüft.
    var checkInterval: TimeInterval { self == .relaxed ? 1 : 0.3 }

    /// `battery`: Ladung von 0 bis 100, `nil` am Netzteil oder ohne Akku.
    init(battery: Int?) {
        switch battery {
        case nil: self = .always
        case let x? where x > 50: self = .relaxed
        case let x? where x > 20: self = .glances
        default: self = .onTouch
        }
    }

    static var current: PowerPlan { touchMinutes > 0 ? .onTouch : PowerPlan(battery: battery) }

    private static var battery: Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPSBatteryPowerValue,
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = d[kIOPSCurrentCapacityKey] as? Int, let full = d[kIOPSMaxCapacityKey] as? Int, full > 0 else { continue }
            return now * 100 / full
        }
        return nil
    }
}

/// Entscheidet, ob die Kamera gerade an sein soll.
struct CameraRest {
    private(set) var isResting = false
    private var awakeUntil: TimeInterval
    private var restingSince: TimeInterval = 0
    private let staysAwake: TimeInterval

    /// `touchMinutes`: Die Kamera wartet von Anfang an auf eine Berührung. Sonst läuft sie erst eine Weile und sieht, wie du gehst.
    init(start: TimeInterval, touchMinutes: Int = 0) {
        isResting = touchMinutes > 0
        staysAwake = isResting ? TimeInterval(touchMinutes) * 60 : PowerPlan.staysAwake
        awakeUntil = isResting ? start : start + staysAwake
    }

    /// Jemand ist da oder es wird ein Foto gebraucht.
    mutating func wake(at time: TimeInterval) { awakeUntil = max(awakeUntil, time + staysAwake) }

    /// Liefert, ob die Kamera aus sein soll. Wird etwa zweimal pro Sekunde gefragt.
    mutating func shouldRest(_ plan: PowerPlan, at time: TimeInterval) -> Bool {
        let rests: Bool
        switch plan {
        case .always, .relaxed: rests = false
        case .onTouch: rests = time >= awakeUntil
        case .glances:
            if isResting, time - restingSince >= PowerPlan.glanceEvery { awakeUntil = max(awakeUntil, time + PowerPlan.glanceLength) }
            rests = time >= awakeUntil
        }
        if rests, !isResting { restingSince = time }
        isResting = rests
        return rests
    }
}
