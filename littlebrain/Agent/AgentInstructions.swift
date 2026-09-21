//
//  AgentInstructions.swift
//  littlebrain
//

import Foundation
import OSLog

/// Instructions live in files, not in string literals (13).
///
/// Two reasons that matter in practice: they are long enough that embedding
/// them makes the Swift unreadable, and they are the thing most often edited
/// while tuning card quality. A file can be diffed and its version recorded
/// against the cards it produced (15H.4).
nonisolated enum AgentInstructions {
    enum Failure: LocalizedError {
        case missing(String)

        var errorDescription: String? {
            .inAppLanguage("Berkas instructions tidak ditemukan. Ini bug, bukan kesalahanmu.")
        }
    }

    /// Replaced with the English name of the language the cards must be
    /// written in. The material reaching the model may already be translated,
    /// so "the language of the material" is the wrong instruction (3B.4).
    private static let languagePlaceholder = "{{OUTPUT_LANGUAGE}}"

    static func capture(replyIn language: Locale.Language) throws -> String {
        try load("capture", replyIn: language)
    }

    static func schedule(replyIn language: Locale.Language) throws -> String {
        try load("schedule", replyIn: language)
    }

    /// Identifies which instructions produced a card, so quality can be traced
    /// back when it changes (15H.4). The file's own length is enough: it moves
    /// whenever the text is edited, and needs no separate bookkeeping.
    static func version(of name: String) -> String {
        guard let text = try? raw(name) else { return "unknown" }
        return "\(name)-\(text.count)"
    }

    private static func load(_ name: String, replyIn language: Locale.Language) throws -> String {
        let text = try raw(name)
        let englishName = FoundationModelsProvider.englishName(of: language)
        return text.replacingOccurrences(of: languagePlaceholder, with: englishName)
    }

    private static func raw(_ name: String) throws -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else {
            AppLog.agent.error("Instructions file missing: \(name, privacy: .public)")
            throw Failure.missing(name)
        }
        return text
    }
}
