//
//  TranslationService.swift
//  littlebrain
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
    nonisolated static let modelLanguage = Locale.Language(identifier: "en")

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
        /// The pack is on the device, but the pair is not usable yet.
        ///
        /// Measured: on the first run after the app is reinstalled,
        /// `status(from: id, to: en)` reports `.supported` and a session
        /// throws `notInstalled` — while `status(from: id, to: nil)` reports
        /// `.installed` in the same breath. The service logs "Failed to wait
        /// for languages to finish downloading" and recovers on its own within
        /// seconds, with no user action at all.
        ///
        /// Worth its own case because the two look identical from the pair
        /// status alone, and telling someone to download what they already
        /// have is the one answer guaranteed not to help.
        case preparing
        case unsupported
    }

    /// `LanguageAvailability` is not `Sendable`, so each instance is created
    /// and consumed inside one nonisolated call rather than shared across
    /// them. Returning plain values keeps the actor boundary clean.
    @concurrent
    private nonisolated static func knownLanguageCodes() async -> Set<String> {
        let codes = await LanguageAvailability().supportedLanguages
            .compactMap { $0.languageCode?.identifier }
        return Set(codes)
    }

    @concurrent
    private nonisolated static func status(
        from language: Locale.Language, to target: Locale.Language?
    ) async -> LanguageAvailability.Status {
        await LanguageAvailability().status(from: language, to: target)
    }

    /// Whether the language pack itself is on the device, regardless of any
    /// pair. This is the question the user means by "sudah saya unduh".
    private static func isPackPresent(_ language: Locale.Language) async -> Bool {
        await status(from: language, to: nil) == .installed
    }

    /// Whether a translation into the model's language has ever succeeded.
    ///
    /// Evidence, kept because inference keeps getting it wrong. Every check
    /// below asks Apple's availability service, and that service is flaky in a
    /// specific direction: when its XPC connection drops it reports the
    /// language *unsupported*, the most permanent-sounding answer it has. The
    /// app then told the user to download a pack they had already installed
    /// and were successfully translating with — measured, with
    /// `Translated 417 chars to 390` in the log at the same time as the screen
    /// said "Belum diunduh".
    ///
    /// A pack that has translated once is on the device. If it is later
    /// removed, the next attempt throws `translationUnavailable` and clears
    /// this, so the flag cannot outlive the truth by more than one capture.
    private static let provenKey = "translationProven"

    private static var hasTranslatedBefore: Bool {
        get { AppGroup.defaults?.bool(forKey: provenKey) ?? false }
        set { AppGroup.defaults?.set(newValue, forKey: provenKey) }
    }

    static func readiness(for language: Locale.Language) async -> Readiness {
        switch await status(from: language, to: modelLanguage) {
        case .installed:
            return .installed
        case .supported:
            // The pair is not ready, but that does not mean nothing was
            // downloaded. Asking the pack directly separates "you never got
            // it" from "it is not warmed up yet".
            // `hasTranslatedBefore` is the tiebreaker when the pack check
            // itself comes back wrong, which it does whenever the same service
            // that just failed is the one being asked.
            return await isPackPresent(language) || hasTranslatedBefore ? .preparing : .needsDownload
        default:
            // `status(from:to:)` cannot throw, so a transient failure of the
            // translation XPC service comes back as `.unsupported` — the one
            // permanent-sounding answer. Observed in a test run: the service
            // dropped, and Indonesian was reported unsupported.
            //
            // The supported-language list is static, so it settles the
            // question: if the language is in it, the pessimistic answer was a
            // glitch and the user should be offered a retry, not told their
            // language will never work (20).
            let known = await knownLanguageCodes()
            if let code = language.languageCode?.identifier, known.contains(code) {
                AppLog.agent.error("Availability said unsupported for a known language; treating as recoverable")
                // Not `needsDownload` unless it really is missing. This branch
                // is reached when the service is unwell, and the pack question
                // has a better answer than the service's own panic.
                return await isPackPresent(language) || hasTranslatedBefore ? .preparing : .needsDownload
            }
            return .unsupported
        }
    }

    /// How many times a `notInstalled` is retried before it is believed, and
    /// how long to wait between tries.
    ///
    /// Backing off rather than a fixed delay, because the first version was
    /// too impatient: three tries half a second apart, and the pack was still
    /// reported missing. Four tries at 0.5s, 1s and 2s spans three and a half
    /// seconds, which is nothing beside the ten-odd seconds a capture takes
    /// anyway.
    private static let retryDelays: [Duration] = [
        .milliseconds(500), .seconds(1), .seconds(2)
    ]

    /// Translates into the model's language. Requires the pack to be installed
    /// already — this runs where no view exists.
    static func toModelLanguage(_ text: String, from language: Locale.Language) async throws -> String {
        // Material the model already reads passes straight through. Without
        // this the framework is asked to translate en -> en, which it reports
        // as `unsupported` — a confusing failure for the one case that needs
        // no work at all (3B.2).
        guard language.languageCode != modelLanguage.languageCode else { return text }

        for attempt in 0...retryDelays.count {
            do {
                let session = TranslationSession(installedSource: language, target: modelLanguage)
                let response = try await session.translate(text)
                AppLog.agent.notice("Translated \(text.count) chars to \(response.targetText.count), attempt \(attempt + 1)")
                hasTranslatedBefore = true
                return response.targetText
            } catch {
                let mapped = Self.map(error)

                // Anything but "not installed" is a real answer; retrying an
                // unsupported pair only wastes the user's time.
                guard mapped == .translationUnavailable else {
                    AppLog.agent.error("Translation failed: \(mapped.logLabel, privacy: .public)")
                    throw mapped
                }

                // Retry unconditionally, and this is the correction to the
                // first attempt at this fix. That version only retried when
                // `isPackPresent` said yes — but when the service has not woken
                // up, *every* question it is asked comes back wrong, that one
                // included. The guard meant to protect the retry was skipping
                // it in exactly the case the retry exists for.
                guard attempt < retryDelays.count else { break }
                AppLog.agent.notice("Translation not ready, retrying (\(attempt + 1))")
                try? await Task.sleep(for: retryDelays[attempt])
            }
        }

        // Out of tries. Only now is it worth asking which of the two very
        // different messages the user should get, because by this point the
        // service has had three and a half seconds to answer honestly.
        if await isPackPresent(language) {
            AppLog.agent.error("Translation service never became ready, pack is present")
            throw AgentError.translationNotReady
        }
        AppLog.agent.error("Translation failed: pack missing")
        // The pack really is gone, so the evidence above no longer holds.
        hasTranslatedBefore = false
        throw AgentError.translationUnavailable
    }

    /// Translates model output back into the user's language.
    ///
    /// The mirror of `toModelLanguage`. Needed because the model writes the
    /// cards in the language it can actually reason in, which is not always
    /// the language the user reads.
    static func fromModelLanguage(_ text: String, to language: Locale.Language) async throws -> String {
        guard language.languageCode != modelLanguage.languageCode else { return text }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return text }

        let session = TranslationSession(installedSource: modelLanguage, target: language)
        do {
            return try await session.translate(trimmed).targetText
        } catch {
            let mapped = Self.map(error)
            AppLog.agent.error("Back-translation failed: \(mapped.logLabel, privacy: .public)")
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
