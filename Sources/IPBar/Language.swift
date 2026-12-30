import Foundation

enum Language: String, CaseIterable, Sendable {
    case english = "en"
    case chinese = "zh-Hans"

    static let preferenceKey = "IPBarLanguage"

    static func resolve(saved: String?, preferred: [String]) -> Self {
        if let saved, let choice = Self(rawValue: saved) { return choice }
        for tag in preferred {
            switch Locale(identifier: tag).language.languageCode?.identifier {
            case "zh": return .chinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }

    static var current: Self {
        resolve(saved: UserDefaults.standard.string(forKey: preferenceKey),
                preferred: Locale.preferredLanguages)
    }

    func callAsFunction(_ english: String, _ chinese: String) -> String {
        self == .english ? english : chinese
    }

    var locale: Locale { Locale(identifier: rawValue) }
    var displayName: String { self("English", "简体中文") }
    var lookupCode: String { self("en", "zh-CN") }
}
