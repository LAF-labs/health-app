import Foundation

/// The app's own language choice, independent of the iPhone's.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system, english = "en", korean = "ko", japanese = "ja", chineseTraditional = "zh-Hant", german = "de"
    case french = "fr", spanish = "es", italian = "it", portuguese = "pt-BR"

    var id: String { rawValue }

    private static let key = "appLanguage"

    /// What the person picked last time; `.system` until they pick.
    static var saved: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system
    }

    func save() { UserDefaults.standard.set(rawValue, forKey: Self.key) }

    /// The language code the app shows for this choice, such as "ko" or "en".
    var code: String {
        guard self == .system else { return rawValue }
        let first = Bundle.main.preferredLocalizations.first ?? "en"
        return AppLanguage(rawValue: first)?.rawValue ?? "en"
    }
}

/// Where words come from right now. Written on the main actor when the language changes (and once at
/// launch), before any view renders with it; `L()` and `Format` read it from anywhere.
enum Lang {
    nonisolated(unsafe) private(set) static var code = AppLanguage.saved.code
    nonisolated(unsafe) private(set) static var bundle = lprojBundle(for: code)
    /// nil normally. English is the source language and its words are the keys: if the build has no
    /// English folder, a table that does not exist makes every lookup return its English key.
    nonisolated(unsafe) private(set) static var table = sourceTable(for: code)

    static var locale: Locale {
        let ids = ["ko": "ko_KR", "ja": "ja_JP", "zh-Hant": "zh_Hant_TW", "de": "de_DE", "fr": "fr_FR",
                   "es": "es_ES", "it": "it_IT", "pt-BR": "pt_BR"]
        return Locale(identifier: ids[code] ?? "en_US")
    }

    @MainActor
    static func apply(_ language: AppLanguage) {
        language.save()
        guard language.code != code else { return }
        code = language.code
        bundle = lprojBundle(for: code)
        table = sourceTable(for: code)
        Format.reset()
    }

    /// The compiled strings of one language.
    private static func lprojBundle(for code: String) -> Bundle {
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"), let b = Bundle(path: path) { return b }
        return .main
    }

    private static func sourceTable(for code: String) -> String? {
        code == "en" && Bundle.main.path(forResource: "en", ofType: "lproj") == nil ? "HaruSourceKeys" : nil
    }
}
