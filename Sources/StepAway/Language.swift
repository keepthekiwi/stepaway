import Foundation

/// Sprache der Oberfläche. Beim ersten Start wie das System, danach wie im Menü gewählt.
enum Language: String, CaseIterable {
    case english = "en", german = "de"

    static var current = saved ?? preferred(Locale.preferredLanguages)

    var name: String { self == .english ? "English" : "Deutsch" }

    static func preferred(_ system: [String]) -> Language {
        system.first?.lowercased().hasPrefix("de") == true ? .german : .english
    }

    static func choose(_ language: Language) {
        current = language
        UserDefaults.standard.set(language.rawValue, forKey: "language")
    }

    private static var saved: Language? {
        UserDefaults.standard.string(forKey: "language").flatMap(Language.init)
    }
}

/// Beide Fassungen stehen dort, wo sie gebraucht werden.
func L(_ english: String, _ german: String) -> String { Language.current == .english ? english : german }

var appName: String { L("StepAway", "Nachtwache") }
