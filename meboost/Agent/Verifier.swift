//
//  Verifier.swift
//  meboost
//

import SwiftData
import Foundation
import OSLog

/// The guard that stands outside the model (17).
///
/// It exists because the model that invents cannot be asked whether it
/// invented. Measured on device: given the single word "Router.", the model
/// returned 258 characters about IP addresses, firewalls, proxies and DNS —
/// none of it in the material, all of it plausible (17.2).
///
/// Every rule here is a lookup or a count. Nothing needs judgement, which is
/// exactly why none of it belongs to the model.
@MainActor
enum Verifier {
    /// Why a card was thrown away. Counted and logged, never shown as jargon.
    enum Rejection: String, CaseIterable {
        case answerNotInSource
        case emptyField
        case questionTooLong
        case tooFewOptions
        case answerNotAmongOptions
        case duplicateOfExisting
        case duplicateWithinBatch
        case overCardLimit
    }

    /// Cards sent through a notification banner have to be readable there (17).
    static let maximumQuestionLength = 120
    static let maximumCardsPerNote = 5
    static let minimumOptions = 3

    /// Returns the cards worth keeping, already built as models.
    ///
    /// `sourceText` must be the material in **every language it exists in** —
    /// the translation the model read, the user's original, and a translation
    /// back into the language the cards are written in (see
    /// `CaptureAgent.groundingText`).
    ///
    /// Rule 1 below matches words, and words do not survive translation. Given
    /// only the English text, a correct Indonesian card answer shares nothing
    /// with it and is rejected; measured on device, 0 of 3 correct Indonesian
    /// cards survived. The rule is sound — it was being asked the question in
    /// the wrong language (17.1).
    static func accept(
        _ generated: [GeneratedCard],
        sourceText: String,
        existing: [Card]
    ) -> [Card] {
        var kept: [Card] = []
        var rejections: [Rejection: Int] = [:]
        let haystack = normalise(sourceText)
        let existingQuestions = existing.map { normalise($0.question) }

        for candidate in generated {
            if kept.count >= maximumCardsPerNote {
                rejections[.overCardLimit, default: 0] += 1
                continue
            }
            if let reason = reject(
                candidate,
                haystack: haystack,
                existingQuestions: existingQuestions,
                acceptedQuestions: kept.map { normalise($0.question) }
            ) {
                rejections[reason, default: 0] += 1
                continue
            }
            kept.append(card(from: candidate))
        }

        // Counts and reasons only — never the text that was rejected (16).
        for (reason, count) in rejections.sorted(by: { $0.value > $1.value }) {
            AppLog.verifier.notice("Rejected \(count) card(s): \(reason.rawValue, privacy: .public)")
        }
        AppLog.verifier.notice("Verifier kept \(kept.count) of \(generated.count)")
        return kept
    }

    // MARK: - Rules

    private static func reject(
        _ card: GeneratedCard,
        haystack: String,
        existingQuestions: [String],
        acceptedQuestions: [String]
    ) -> Rejection? {
        let question = card.question.trimmingCharacters(in: .whitespacesAndNewlines)
        let answer = card.answer.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !question.isEmpty, !answer.isEmpty else { return .emptyField }
        guard question.count <= maximumQuestionLength else { return .questionTooLong }

        // Rule 1, the one that matters most: the answer has to come from the
        // material. Matched on significant words rather than as a substring —
        // the model rephrases, and demanding a literal match would throw away
        // correct cards.
        guard isGrounded(answer, in: haystack) else { return .answerNotInSource }

        if card.format == .multipleChoice {
            let options = card.options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard options.count >= minimumOptions else { return .tooFewOptions }
            // Exactly one correct answer means the answer must be present,
            // and the UI can find it by matching text rather than by index.
            guard options.contains(where: { normalise($0) == normalise(answer) }) else {
                return .answerNotAmongOptions
            }
        }

        let normalisedQuestion = normalise(question)
        if existingQuestions.contains(normalisedQuestion) { return .duplicateOfExisting }
        if acceptedQuestions.contains(normalisedQuestion) { return .duplicateWithinBatch }
        return nil
    }

    /// True when enough of the answer's significant words appear in the
    /// material. Short answers must match wholly; longer ones are allowed
    /// some rephrasing, since the model writes its own sentences.
    private static func isGrounded(_ answer: String, in haystack: String) -> Bool {
        let words = significantWords(in: answer)
        guard !words.isEmpty else {
            // Nothing but stopwords and numbers — fall back to a plain lookup.
            return haystack.contains(normalise(answer))
        }
        let found = words.filter { haystack.contains($0) }.count
        let ratio = Double(found) / Double(words.count)
        return words.count <= 3 ? found == words.count : ratio >= 0.6
    }

    private static func significantWords(in text: String) -> [String] {
        normalise(text)
            .split(separator: " ")
            .map(String.init)
            .filter { $0.count > 3 && !stopwords.contains($0) }
    }

    /// Both Indonesian and English: material can be either, and the answer
    /// follows the material.
    private static let stopwords: Set<String> = [
        "yang", "untuk", "dengan", "dari", "pada", "adalah", "akan", "atau",
        "tidak", "dalam", "juga", "bisa", "saat", "karena", "lebih", "itu",
        "this", "that", "with", "from", "when", "which", "while", "they",
        "them", "their", "there", "have", "into", "than", "then", "because"
    ]

    /// Lowercased, punctuation stripped, whitespace collapsed — so "RAM."
    /// and "ram" are the same word to every rule above.
    private static func normalise(_ text: String) -> String {
        let stripped = text.lowercased().map { character -> Character in
            character.isLetter || character.isNumber || character.isWhitespace ? character : " "
        }
        return String(stripped)
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
    }

    private static func card(from generated: GeneratedCard) -> Card {
        Card(
            format: generated.format.cardFormat,
            state: .active,
            instructionsVersion: AgentInstructions.version(of: "capture"),
            question: generated.question.trimmingCharacters(in: .whitespacesAndNewlines),
            answer: generated.answer.trimmingCharacters(in: .whitespacesAndNewlines),
            explanation: generated.explanation.trimmingCharacters(in: .whitespacesAndNewlines),
            options: generated.format == .multipleChoice ? generated.options : [],
            leitnerBox: LeitnerScheduler.firstBox,
            nextReviewAt: LeitnerScheduler.nextReviewDate(forBox: LeitnerScheduler.firstBox)
        )
    }
}
