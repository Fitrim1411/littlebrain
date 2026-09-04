//
//  LanguageDetector.swift
//  meboost
//

import NaturalLanguage
import Foundation

/// Which language the material is in, decided in code (3B.6).
///
/// This cannot be left to the model: Foundation Models refuses Indonesian
/// material outright, so it never gets far enough to have an opinion. The
/// answer decides two things before the model is called at all — whether the
/// text needs translating, and which language the cards come back in.
nonisolated enum LanguageDetector {
    /// Below this, detection is unreliable and the guess would do more harm
    /// than the default. Measured behaviour, not a hunch: two-sentence
    /// Indonesian was sometimes read as English.
    static let minimumLength = 40

    /// The user's material language. Defaults to Indonesian for text too
    /// short to judge, because that is what this app's users write.
    static func language(of text: String) -> Locale.Language {
        guard text.count >= minimumLength else { return .init(identifier: "id") }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let dominant = recognizer.dominantLanguage else {
            return .init(identifier: "id")
        }
        return Locale.Language(identifier: dominant.rawValue)
    }

    /// How confident the guess is, 0...1. Mixed-language material scores low,
    /// and 3B.2 says to follow the dominant language in that case.
    static func confidence(of text: String) -> Double {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let dominant = recognizer.dominantLanguage else { return 0 }
        return recognizer.languageHypotheses(withMaximum: 1)[dominant] ?? 0
    }

    /// Whether Foundation Models can read this directly (3B.1). Anything else
    /// has to go through translation first.
    static func isReadableByModel(_ language: Locale.Language) -> Bool {
        guard let code = language.languageCode?.identifier else { return false }
        return modelLanguageCodes.contains(code)
    }

    /// The 23 languages `SystemLanguageModel.supportedLanguages` reported on
    /// device. Held as a constant rather than queried, because the answer is
    /// needed before a session exists — and because it must not change under
    /// the app while a capture is in flight.
    private static let modelLanguageCodes: Set<String> = [
        "da", "de", "en", "es", "fr", "it", "ja", "ko",
        "nb", "nl", "pt", "sv", "tr", "vi", "zh"
    ]
}
