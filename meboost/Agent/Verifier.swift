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
        case wrongLanguage
        case guessableAnswer
        case answerRepeatsQuestion
        case repeatedOption
        case overCardLimit
        case superlativeQuestion
    }

    /// Cards sent through a notification banner have to be readable there (17).
    static let maximumQuestionLength = 120
    static let maximumCardsPerNote = 5
    static let minimumOptions = 3

    /// An answer that hands back this much of what the question already said,
    /// while adding no more than `echoNewWords` words of its own, is not an
    /// answer (14).
    ///
    /// Two numbers rather than one, because one does not separate. Measured
    /// on 21 real cards from four device runs, labelled by the rubric scores
    /// they were actually given:
    ///
    /// ```
    ///                 mengulang         baik
    /// ulang           0.500-1.000   0.000-1.000
    /// ```
    ///
    /// Completely overlapping. But among the cards that repeat 0.7 or more,
    /// the separation is total: every restatement adds 0 to 4 new words, and
    /// the one good card up there — a definition, "What is a cache?" answered
    /// with what a cache is — adds 7. So the rule reads both.
    ///
    /// 0.7 sits in the gap between a real answer at 0.600 and the lowest
    /// restatement at 0.714. Five sits in the gap between 4 and 7, one step
    /// clear of the worst restatement rather than flush against it: a false
    /// positive silently deletes a correct card, a false negative leaves a
    /// weak one the user can see and delete.
    static let echoRepeat = 0.7
    static let echoNewWords = 5

    /// Two questions whose significant words overlap this much are asking the
    /// same thing (14).
    ///
    /// Overlap rather than `SimilarityService`, because the embedding cannot
    /// do this job. Measured: it has no Indonesian model at all, so it refuses
    /// an Indonesian question outright — and a question short enough to slip
    /// past its language guard comes back scored anyway, 0.794 for two cards
    /// about entirely different topics. Even in English it reads two unrelated
    /// questions at 0.529 and two related ones at 0.581; nothing separates
    /// there. Word overlap separates in both languages and scores the same in
    /// each (17.4).
    ///
    /// Measured, and the measurement is not flattering:
    ///
    /// ```
    /// kelompok bagus, Indonesia   0.000-0.167
    /// kelompok bagus, Inggris     0.000-0.333
    /// pasangan kembar sejati      0.286-0.800
    /// ```
    ///
    /// The bands overlap. Word counting cannot separate "is Sendable a marker
    /// protocol" from "does Sendable mark safe types" — those share almost no
    /// words and are almost the same card. So the value is chosen for which
    /// mistake it makes, not for accuracy: a false positive deletes a correct
    /// card and says nothing, a false negative leaves a repeat the user can
    /// see and delete. 0.45 sits in the widest clean gap, 0.375 to 0.500, well
    /// clear of the worst honest pair at 0.333.
    ///
    /// What it therefore catches: blatant restatements. What it misses: the
    /// same fact asked from a different angle, around 0.286. That is the
    /// honest limit of counting words, and buying more would mean a semantic
    /// measure no Apple framework offers in Indonesian.
    static let duplicateQuestionOverlap = 0.45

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
    /// What survived, and what did not.
    ///
    /// The counts are returned rather than only logged, because the user is
    /// told when nothing survives and "Kartunya tidak lolos pemeriksaan" told
    /// them nothing they could act on — a dead end, which this project does
    /// not allow (20). The dominant reason becomes a sentence they can do
    /// something about.
    struct Verdict: Sendable {
        let cards: [Card]
        let rejections: [Rejection: Int]

        /// The reason that threw away the most cards, which is the one worth
        /// naming. Ties break on the rule's own order, so the same batch
        /// always reports the same cause.
        var dominant: Rejection? {
            rejections
                .sorted { left, right in
                    left.value == right.value
                        ? left.key.rawValue < right.key.rawValue
                        : left.value > right.value
                }
                .first?.key
        }
    }

    /// Kept for the many call sites that only care what survived.
    static func accept(
        _ generated: [GeneratedCard],
        sourceText: String,
        language: Locale.Language,
        existing: [Card]
    ) -> [Card] {
        review(generated, sourceText: sourceText, language: language, existing: existing).cards
    }

    static func review(
        _ generated: [GeneratedCard],
        sourceText: String,
        language: Locale.Language,
        existing: [Card]
    ) -> Verdict {
        var kept: [Card] = []
        var rejections: [Rejection: Int] = [:]
        let haystack = normalise(sourceText)
        let existingQuestions = existing.map(\.question).map(questionKey)
        var acceptedQuestions: [QuestionKey] = []

        for candidate in generated {
            if kept.count >= maximumCardsPerNote {
                rejections[.overCardLimit, default: 0] += 1
                continue
            }
            if let reason = reject(
                candidate,
                haystack: haystack,
                language: language,
                existingQuestions: existingQuestions,
                acceptedQuestions: acceptedQuestions
            ) {
                rejections[reason, default: 0] += 1
                continue
            }
            acceptedQuestions.append(questionKey(candidate.question))
            kept.append(card(from: candidate))
        }

        // Counts and reasons only — never the text that was rejected (16).
        for (reason, count) in rejections.sorted(by: { $0.value > $1.value }) {
            AppLog.verifier.notice("Rejected \(count) card(s): \(reason.rawValue, privacy: .public)")
        }
        AppLog.verifier.notice("Verifier kept \(kept.count) of \(generated.count)")
        return Verdict(cards: kept, rejections: rejections)
    }

    // MARK: - Rules

    private static func reject(
        _ card: GeneratedCard,
        haystack: String,
        language: Locale.Language,
        existingQuestions: [QuestionKey],
        acceptedQuestions: [QuestionKey]
    ) -> Rejection? {
        let question = card.question.trimmingCharacters(in: .whitespacesAndNewlines)
        let answer = card.answer.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !question.isEmpty, !answer.isEmpty else { return .emptyField }
        guard question.count <= maximumQuestionLength else { return .questionTooLong }

        // Checked before the source rule, and deliberately so. A card in the
        // wrong language fails both, and this is the failure worth naming: in
        // 17.1 every correct Indonesian card was thrown away as unsupported,
        // and the log said `answerNotInSource` on all of them. It read as a
        // model that could not stay on topic. Had the log said `wrongLanguage`
        // the cause would have been on the screen the first time.
        if isWrongLanguage(card, expected: language) { return .wrongLanguage }

        // Checked before the source rule for the same reason: "Tidak" is a
        // common enough word to be found in almost any Indonesian material,
        // so a yes/no card passes rule 1 and the log would say nothing.
        guard !isGuessable(answer) else { return .guessableAnswer }

        // The one failure every other rule in this file is blind to.
        guard !isSuperlative(question) else { return .superlativeQuestion }

        let echoed = echo(question: question, answer: answer)
        guard echoed.repeated < echoRepeat || echoed.added > echoNewWords else {
            return .answerRepeatsQuestion
        }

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
            // Measured: one run offered four options of which two were word
            // for word identical, which quietly turns a four-way choice into
            // a three-way one and makes a wrong answer unmarkable.
            guard Set(options.map(normalise)).count == options.count else {
                return .repeatedOption
            }
        }

        let key = questionKey(question)
        if isDuplicate(key, of: existingQuestions) { return .duplicateOfExisting }
        if isDuplicate(key, of: acceptedQuestions) { return .duplicateWithinBatch }
        return nil
    }

    /// An answer of yes or no, which is a coin toss rather than a memory.
    ///
    /// This rule lives here and not in the instructions, and that placement is
    /// the measured result rather than a preference. `capture.txt` was given
    /// an explicit ban — *never ask a question that can be answered yes or
    /// no* — and the next run produced six such cards where the run before it
    /// produced five, including the identical question the ban was written
    /// against. The instructions were reverted (15C.4); the rule survived by
    /// moving into code, which is what 17.3 says to do with anything a check
    /// can decide.
    ///
    /// Matched on the whole answer, not on words within it: a card whose
    /// answer merely *contains* "tidak" is usually a real answer.
    ///
    /// Internal so the evaluation can assert that none survived, which is the
    /// one measurement in 15C.4 that does not drown in run-to-run noise.
    static func isGuessable(_ answer: String) -> Bool {
        guessableAnswers.contains(normalise(answer))
    }

    /// Both languages, because the rule is about the shape of the answer and
    /// the shape survives translation.
    private static let guessableAnswers: Set<String> = [
        "yes", "no", "true", "false",
        "ya", "iya", "tidak", "bukan", "benar", "salah"
    ]

    /// True when the question turns on a superlative.
    ///
    /// Measured, and the reason this rule exists: material stating that a Pod
    /// is the *smallest* unit Kubernetes manages produced "Apa unit terbesar
    /// yang dikelola Kubernetes?" → "Pod". Every other rule here passes it.
    /// "Pod" is in the material, the answer is not a yes or no, it repeats
    /// nothing of the question — because the mistake is a reversed direction,
    /// and no amount of word matching can see a direction. Seeing it would
    /// take understanding the material, and the only thing on the device that
    /// understands it is the model that just got it wrong.
    ///
    /// So the category goes rather than the card. This throws away correct
    /// superlative cards too, and that is the price: a wrong card of this
    /// shape cannot be caught by the user either, because it reads exactly
    /// like a right one.
    ///
    /// Superlatives only, never comparatives. "lebih" and "kurang" are
    /// ordinary words running through perfectly good questions, and rejecting
    /// those would cost far more than it saves.
    static func isSuperlative(_ question: String) -> Bool {
        let words = Set(normalise(question).split(separator: " ").map(String.init))
        return !words.isDisjoint(with: superlatives)
    }

    /// Listed rather than matched by the `ter-` prefix, which would also catch
    /// "tercatat", "terdiri", "terjadi" and "tersebut" — all of them ordinary.
    private static let superlatives: Set<String> = [
        "terbesar", "terkecil", "tertinggi", "terendah", "terbanyak",
        "tersedikit", "terpanjang", "terpendek", "tercepat", "terlambat",
        "terberat", "teringan", "terluas", "tersempit", "terjauh", "terdekat",
        "paling",
        "largest", "smallest", "biggest", "highest", "lowest", "greatest",
        "longest", "shortest", "fastest", "slowest", "most", "least", "fewest"
    ]

    /// True when the card is not written in the language the note is in.
    ///
    /// Judged on the whole card rather than the question alone: a question is
    /// a handful of words, and question plus answer plus explanation is long
    /// enough to read reliably. Cards too short to judge are let through — a
    /// guess here would throw away correct cards, which is the exact damage
    /// this rule exists to prevent.
    private static func isWrongLanguage(_ card: GeneratedCard, expected: Locale.Language) -> Bool {
        guard let wanted = expected.languageCode?.identifier else { return false }
        let whole = [card.question, card.answer, card.explanation].joined(separator: " ")
        guard let found = LanguageDetector.languageOfCard(whole)?.languageCode?.identifier else {
            return false
        }
        return found != wanted
    }

    /// A question reduced to what the duplicate rules compare: the whole
    /// normalised string, and the set of words that carry its meaning.
    private struct QuestionKey {
        let normalised: String
        let words: Set<String>
    }

    private static func questionKey(_ question: String) -> QuestionKey {
        QuestionKey(
            normalised: normalise(question),
            words: Set(significantWords(in: question)).subtracting(questionWords)
        )
    }

    /// How much two questions overlap, 0...1, exactly as the duplicate rules
    /// measure it. Internal rather than private so the calibration above can
    /// be asserted directly instead of restated in a test.
    static func questionOverlap(_ a: String, _ b: String) -> Double {
        overlap(questionKey(a), questionKey(b))
    }

    /// How much of what the question asked the answer simply hands back, and
    /// how many words it adds that the question did not already contain.
    ///
    /// Internal so the calibration below can be measured through the rule
    /// itself rather than through a copy of it that can drift.
    static func echo(question: String, answer: String) -> (repeated: Double, added: Int) {
        let asked = Set(significantWords(in: question)).subtracting(questionWords)
        let given = Set(significantWords(in: answer))
        guard !asked.isEmpty else { return (0, given.count) }
        return (
            Double(asked.intersection(given).count) / Double(asked.count),
            given.subtracting(asked).count
        )
    }

    private static func overlap(_ a: QuestionKey, _ b: QuestionKey) -> Double {
        guard !a.words.isEmpty, !b.words.isEmpty else { return 0 }
        return Double(a.words.intersection(b.words).count)
            / Double(a.words.union(b.words).count)
    }

    /// How a question is asked, as opposed to what it is about.
    ///
    /// Kept apart from `stopwords`, which rule 1 uses on answers and which is
    /// calibrated. These belong only to the duplicate rules, and they are the
    /// whole reason the rule works: "What happens to RAM when the device is
    /// switched off?" and "What does adding RAM let a device do?" are
    /// different questions that shared `what` and `device` and were called
    /// duplicates. Strip the asking and only the subject is compared.
    private static let questionWords: Set<String> = [
        "what", "does", "where", "whose", "whom", "were", "will", "shall",
        "should", "would", "could", "must", "many", "much", "name",
        "apakah", "mengapa", "kapan", "bagaimana", "siapa", "berapa",
        "manakah", "sebutkan", "jelaskan", "disebut", "maksud"
    ]

    /// Exact match first, overlap second. The exact test is not redundant:
    /// a question made entirely of stopwords and short words has no
    /// significant words at all, and overlap alone would call two identical
    /// ones different.
    private static func isDuplicate(_ key: QuestionKey, of others: [QuestionKey]) -> Bool {
        others.contains { other in
            other.normalised == key.normalised
                || overlap(key, other) >= duplicateQuestionOverlap
        }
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
