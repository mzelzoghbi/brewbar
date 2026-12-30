import Foundation

/// The languages Brewbar speaks. They can be changed inside the app, without a restart.
enum Language: String, CaseIterable, Codable, Identifiable, Sendable {
    case english = "en", arabic = "ar", french = "fr", german = "de", spanish = "es", italian = "it"
    case portuguese = "pt-BR", turkish = "tr", russian = "ru", chinese = "zh-Hans", japanese = "ja", korean = "ko"

    var id: Self { self }

    /// Its own name, so people can find their way back.
    var title: String {
        switch self {
        case .english: "English"
        case .arabic: "العربية"
        case .french: "Français"
        case .german: "Deutsch"
        case .spanish: "Español"
        case .italian: "Italiano"
        case .portuguese: "Português (Brasil)"
        case .turkish: "Türkçe"
        case .russian: "Русский"
        case .chinese: "简体中文"
        case .japanese: "日本語"
        case .korean: "한국어"
        }
    }

    var isRightToLeft: Bool { self == .arabic }

    /// Arabic keeps the digits 0 to 9, like the clock beside it.
    var locale: Locale { Locale(identifier: self == .arabic ? "ar@numbers=latn" : rawValue) }

    /// The closest match to the Mac's own languages.
    static var system: Language {
        Bundle.main.preferredLocalizations.lazy.compactMap(Language.init).first ?? .english
    }

    /// Set by the settings store and read by `L` and `Format`, all on the main thread.
    nonisolated(unsafe) static var current = Language.english {
        didSet { bundle = Bundle.main.path(forResource: current.rawValue, ofType: "lproj").flatMap(Bundle.init) ?? .main }
    }
    nonisolated(unsafe) fileprivate(set) static var bundle = Bundle.main
}

/// Looks up a text in the chosen language. The English text is the key.
func L(_ key: String, _ arguments: String...) -> String {
    let text = Language.bundle.localizedString(forKey: key, value: key, table: nil)
    return arguments.isEmpty ? text : String(format: text, arguments: arguments)
}
