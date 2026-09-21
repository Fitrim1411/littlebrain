//
//  InterfaceLanguage.swift
//  littlebrain
//

import Foundation

/// The language the interface is drawn in.
///
/// Deliberately separate from the language of a card. A card is written in the
/// language of the material it came from — decided by `LanguageDetector` and
/// passed to the model as `replyIn` — and switching this does not rewrite the
/// cards that already exist.
///
/// Lives in Shared because the widget and the notification extension draw
/// their own text, in their own processes, from this same preference.
nonisolated enum InterfaceLanguage: String, CaseIterable, Sendable {
    case system
    case indonesian = "id"
    case english = "en"

    /// `.autoupdatingCurrent` rather than an optional: the environment wants a
    /// `Locale`, and following iOS is what an untouched preference means.
    var locale: Locale {
        switch self {
        case .system: .autoupdatingCurrent
        case .indonesian, .english: Locale(identifier: rawValue)
        }
    }

    /// The bundle holding this language's strings.
    ///
    /// Needed because `String(localized:locale:)` does not read its `locale`
    /// argument to pick an `.lproj` — that argument formats the interpolated
    /// values. Measured in a test: preference "id", locale "id", `id.lproj`
    /// present in the bundle, and the English string came back anyway. The
    /// bundle is what chooses the language; the locale only shapes what is
    /// poured into it.
    ///
    /// Falls back to `.main` rather than failing: a missing `.lproj` means the
    /// language was never built in, and the development language is the
    /// honest answer.
    var bundle: Bundle {
        switch self {
        case .system:
            return .main
        case .indonesian, .english:
            guard let path = Bundle.main.path(forResource: rawValue, ofType: "lproj"),
                  let bundle = Bundle(path: path)
            else { return .main }
            return bundle
        }
    }
}

/// Explicitly `nonisolated`: an extension does not inherit it from the type,
/// and the agent resolves these sentences off the main thread.
nonisolated extension String {
    /// Localised into the language the user picked, for code with no SwiftUI
    /// environment to read it from — a reminder being scheduled, an outcome
    /// sentence built inside the agent.
    ///
    /// Views use `@Environment(\.locale)` instead. Same value: the app root
    /// sets it from this same preference.
    static func inAppLanguage(_ value: String.LocalizationValue) -> String {
        let language = ReviewSettings.interfaceLanguage
        return String(localized: value, bundle: language.bundle, locale: language.locale)
    }
}
