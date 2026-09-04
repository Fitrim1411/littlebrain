//
//  TranslationService.swift
//  meboost
//

import Translation
import Foundation
import OSLog

/// Bridges material the model cannot read into a language it can (3B).
///
/// Foundation Models supports 23 languages and Indonesian is not one of them,
/// so Indonesian material is refused outright. Translating to English first
/// keeps the whole flow available: the user still writes and reads Indonesian,
/// only the model works in English.
///
/// The translated text is kept, not discarded — the Verifier has to match card
/// answers against the text the cards were actually made from (17).
@MainActor
enum TranslationService {
    /// What the model can read. Everything else needs translating first.
    static let modelLanguage = Locale.Language(identifier: "en")

    enum Readiness: Equatable {
        /// Pack downloaded and authorised for this app; translation works
        /// offline, including in the background after a capture.
        case installed
        /// Supported, but not yet available to this app.
        ///
        /// The only way through, verified on device: present Apple's own
        /// translation sheet (`.translationPresentation`). `prepareTranslation()`
        /// looked like the right call and returns without error, but downloads
        /// nothing and leaves the status unchanged — a silent no-op.
        case needsDownload
        case unsupported
    }

    static func readiness(for language: Locale.Language) async -> Readiness {
        switch await LanguageAvailability().status(from: language, to: modelLanguage) {
        case .installed: return .installed
        case .supported: return .needsDownload
        case .unsupported: return .unsupported
        @unknown default: return .unsupported
        }
    }

    /// Translates into the model's language. Requires the pack to be installed
    /// already — this runs where no view exists.
    static func toModelLanguage(_ text: String, from language: Locale.Language) async throws -> String {
        let session = TranslationSession(installedSource: language, target: modelLanguage)
        do {
            let response = try await session.translate(text)
            AppLog.agent.notice("Translated \(text.count) chars to \(response.targetText.count)")
            return response.targetText
        } catch {
            let mapped = Self.map(error)
            AppLog.agent.error("Translation failed: \(mapped.logLabel, privacy: .public)")
            throw mapped
        }
    }

    /// Eight causes reach us here and they do not mean the same thing to the
    /// user. Reporting them all as "download the language pack" sends people
    /// to a screen that cannot help.
    ///
    /// `TranslationError` is a struct of constants, so matching relies on its
    /// `~=` operator rather than enum cases.
    private static func map(_ error: Error) -> AgentError {
        switch error {
        case TranslationError.notInstalled:
            return .translationUnavailable
        case TranslationError.unsupportedSourceLanguage,
             TranslationError.unsupportedTargetLanguage,
             TranslationError.unsupportedLanguagePairing,
             TranslationError.unableToIdentifyLanguage:
            return .languageNotSupported
        case TranslationError.nothingToTranslate:
            return .emptyInput
        default:
            return .failed("translationFailed")
        }
    }
}
