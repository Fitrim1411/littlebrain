//
//  FoundationModelsProvider.swift
//  littlebrain
//

import FoundationModels
import Foundation
import OSLog

/// The real provider, on-device (11).
@MainActor
struct FoundationModelsProvider: AgentProvider {
    var availability: ModelAvailability { .current }

    /// English, always — the model follows instructions in English
    /// noticeably better, and this is about how it thinks, not what the
    /// user reads (3B.3). It is also load-bearing here: instructions that
    /// read as predominantly Indonesian make the whole request fail with
    /// `unsupportedLanguageOrLocale`. A few Indonesian example cards inside
    /// otherwise-English instructions are fine — verified on device — which
    /// is what keeps the few-shot quality guard of 3B.8 possible.
    /// Stage 13 moves these into a file.
    private static func instructions(replyIn language: String) -> String {
        """
        You summarise study material so it can be turned into recall practice.

        Reply with two or three sentences that capture the main idea, in your \
        own words. Never repeat the material back unchanged — if it already \
        reads like a summary, compress it further. Always reply in \(language), \
        whatever the language of the material. Keep technical terms in their \
        original form. Stay strictly faithful to the material and never add \
        facts. No preamble, no bullet points.
        """
    }

    /// The model reads English instructions, so the language has to be named
    /// in English too — "Indonesian", not "Bahasa Indonesia".
    ///
    /// Not private: this is the hinge the Indonesian output hangs on. If it
    /// ever returns the wrong name the cards come back in English and nothing
    /// else fails, so it is tested directly rather than only through the
    /// pipeline (which skips when the language pack is absent).
    nonisolated static func englishName(of language: Locale.Language) -> String {
        guard let code = language.languageCode?.identifier,
              let name = Locale(identifier: "en_US").localizedString(forLanguageCode: code)
        else {
            // Falling back means the user silently gets English cards. Nothing
            // throws, so this log is the only trace it ever happened.
            AppLog.agent.error("No English name for language; cards will be in English")
            return "English"
        }
        return name
    }

    func summarize(_ text: String, replyIn language: Locale.Language) async throws -> String {
        let availability = self.availability
        guard availability.isReady else {
            throw AgentError.unavailable(availability)
        }

        let material = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !material.isEmpty else { throw AgentError.emptyInput }

        AppLog.agent.notice("Summarize started, chars=\(material.count)")

        // A fresh session per call: this is one-shot, so there is no earlier
        // turn worth carrying, and a reused session would spend context on it.
        let session = LanguageModelSession(
            instructions: Self.instructions(replyIn: Self.englishName(of: language))
        )

        do {
            let response = try await session.respond(to: material)
            let summary = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            AppLog.agent.notice("Summarize ok, chars=\(summary.count)")
            return summary
        } catch let error as LanguageModelSession.GenerationError {
            let mapped = Self.map(error)
            AppLog.agent.error("Summarize failed: \(mapped.logLabel, privacy: .public)")
            throw mapped
        } catch {
            AppLog.agent.error("Summarize failed: unexpected")
            throw AgentError.failed("unexpected")
        }
    }

    /// Apple's context objects quote the material back, so only the case name
    /// crosses this boundary.
    private static func map(_ error: LanguageModelSession.GenerationError) -> AgentError {
        switch error {
        case .exceededContextWindowSize: return .textTooLong
        case .guardrailViolation: return .refused
        case .rateLimited, .concurrentRequests: return .busy
        case .assetsUnavailable: return .unavailable(.downloading)
        case .decodingFailure: return .failed("decodingFailure")
        case .unsupportedGuide: return .failed("unsupportedGuide")
        case .unsupportedLanguageOrLocale: return .languageNotSupported
        case .refusal: return .refused
        @unknown default: return .failed("unknownGenerationError")
        }
    }
}
