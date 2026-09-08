//
//  DefinitionCards.swift
//  meboost
//

import Foundation

/// Cards cut straight out of the material, with no model involved.
///
/// **This is the one place in the app where a card is not written by the
/// model, and that is a deliberate exception rather than an oversight.**
///
/// The user's own material kept coming back without the card they wanted. They
/// search for definitions — "X adalah Y" — and the card they expect is "Apa itu
/// X?". Three ways of asking the model for it were built and measured, and all
/// three were reverted:
///
/// ```
/// A firmer instruction in capture.txt   keep rate 25% -> 12%
/// A second model call for the gap       4 of 18, capture time +82%
/// A Verifier rule                       impossible: it rejects, never writes
/// ```
///
/// What is left is that the sentence is already in the material. "UUID adalah
/// kode 128-bit…" needs no understanding to turn into a question — only the
/// word "adalah" and a pair of scissors. The answer is a literal copy of what
/// the user saved, so it cannot be invented, which is the failure the whole
/// Verifier exists to catch.
///
/// The cost, stated plainly and for the record: these cards are not agentic.
/// The app is judged as an agent, and a card produced by pattern matching is
/// not one. The trade was put to the user with that cost named, and they chose
/// it. Everything else in loop 1 still comes from the model.
///
/// A note whose material defines three terms gets a multiple choice as well,
/// built out of those same terms. That is the "at least one card of each
/// format" the user asked for, arriving on the material they share most —
/// and arriving without the second model call that was measured at 4 of 18
/// and an 82% longer capture.
///
/// The output goes through the Verifier exactly like the model's does — same
/// length limit, same duplicate rules, same language check. Nothing here is
/// exempt from the guard; it is only exempt from the model.
enum DefinitionCards {
    /// Indonesian only. English material never contains the word, so nothing
    /// has to decide which language this is — the text answers that itself.
    private static let marker = " adalah "

    /// At most this many, so a page full of definitions cannot crowd out
    /// everything the model found. The Verifier's own cap still applies on top.
    static let limit = 3

    /// Cuts every "X adalah Y" it can find into a card.
    ///
    /// Reads the raw text rather than the translated `modelText`: the card has
    /// to be in the note's own language, and the translation is English.
    static func extract(from text: String) -> [GeneratedCard] {
        let defined = definitions(in: text)
        guard !defined.isEmpty else { return [] }

        var cards: [GeneratedCard] = []
        var remaining = defined

        // The choice card first, so the note gets both formats when the
        // material can supply one. It answers the flashcard's question from
        // the other end — the meaning is given and the term is recalled —
        // which is why the term it uses is then dropped from the flashcards
        // rather than asked twice.
        if let index = choosableTerm(among: defined) {
            cards.append(multipleChoice(for: defined[index], among: defined))
            remaining.remove(at: index)
        }
        for definition in remaining.prefix(limit - cards.count) {
            cards.append(flashcard(for: definition))
        }
        return cards
    }

    private typealias Definition = (term: String, meaning: String)

    /// Every "X adalah Y" in the material, one per term, capped at `limit`.
    ///
    /// Material often defines the same thing twice, once loosely and once
    /// precisely, and two cards asking "Apa itu X?" would only be thrown out
    /// by the duplicate rule downstream.
    private static func definitions(in text: String) -> [Definition] {
        var found: [Definition] = []
        var seen: Set<String> = []

        for sentence in sentences(in: text) {
            guard found.count < limit else { break }
            guard let definition = split(sentence) else { continue }
            guard seen.insert(definition.term.lowercased()).inserted else { continue }
            found.append(definition)
        }
        return found
    }

    private static func flashcard(for definition: Definition) -> GeneratedCard {
        GeneratedCard(
            format: .flashcard,
            question: "Apa itu \(definition.term)?",
            answer: definition.meaning,
            explanation: explanation,
            options: []
        )
    }

    /// A choice between the terms the material itself defines.
    ///
    /// The distractors are the other terms in the same note, so every option
    /// is a word the user actually saved and exactly one of them matches the
    /// meaning quoted in the question. Nothing is invented here either — the
    /// wrong answers are as real as the right one, which is what makes them
    /// worth telling apart.
    ///
    /// Terms rather than meanings as the options, and that is the whole design
    /// of this card. Meanings are sentences; three of them stacked in a picker
    /// is a wall of text nobody reads on a phone. Terms are a word or two.
    private static func multipleChoice(
        for definition: Definition, among all: [Definition]
    ) -> GeneratedCard {
        let distractors = all
            .filter { $0.term != definition.term }
            .prefix(Verifier.minimumOptions - 1)
            .map(\.term)
        return GeneratedCard(
            format: .multipleChoice,
            question: choiceQuestion(for: definition),
            answer: definition.term,
            explanation: explanation,
            options: [definition.term] + distractors
        )
    }

    private static func choiceQuestion(for definition: Definition) -> String {
        "\(choiceOpener)\(definition.meaning)?"
    }

    private static let choiceOpener = "Istilah mana yang berarti: "
    private static let explanation = "Diambil dari kalimat di materinya sendiri."

    /// The first term that can carry a choice card, or nothing when none can.
    ///
    /// Three conditions, and all three are cheap enough to check here rather
    /// than to discover as a rejection later:
    ///
    /// - There have to be enough terms to fill the options at all.
    /// - The question quotes a whole meaning, and a long meaning pushes it
    ///   past the length a notification banner can show.
    /// - A meaning that names its own term gives the answer away, which the
    ///   Verifier has no rule against because no model writes that mistake.
    private static func choosableTerm(among defined: [Definition]) -> Int? {
        guard defined.count >= Verifier.minimumOptions else { return nil }
        return defined.firstIndex { definition in
            choiceQuestion(for: definition).count <= Verifier.maximumQuestionLength
                && !definition.meaning.localizedCaseInsensitiveContains(definition.term)
        }
    }

    /// Splits a definition into what is being defined and what it means, or
    /// nothing when the sentence only happens to contain the word.
    ///
    /// Both halves are bounded. A term is a name — a handful of words at most —
    /// so a long left side means "adalah" is doing ordinary work in an ordinary
    /// sentence ("Yang membuat perangkat terasa lambat adalah…"), and that is
    /// not a definition of anything. A very short right side is not a meaning.
    static func split(_ sentence: String) -> (term: String, meaning: String)? {
        guard let range = sentence.range(of: marker) else { return nil }

        let term = cleaned(String(sentence[sentence.startIndex..<range.lowerBound]))
        let meaning = cleaned(String(sentence[range.upperBound...]))

        let termWords = term.split(separator: " ")
        guard (1...4).contains(termWords.count), meaning.split(separator: " ").count >= 3 else {
            return nil
        }
        // "Yang", "Ini", "Itu" and friends open a clause, not a term. Checked
        // on the first word only: "Protokol yang dipakai adalah…" is still a
        // clause, but its term runs to four words and is caught above.
        guard !clauseOpeners.contains(termWords[0].lowercased()) else { return nil }
        // A term is a word, not a number or a date.
        guard term.contains(where: \.isLetter) else { return nil }
        return (term, meaning)
    }

    private static let clauseOpeners: Set<String> = [
        "yang", "ini", "itu", "salah", "hal", "bagian", "contoh", "tujuan",
        "kelebihan", "kekurangan", "kelemahan", "alasan", "akibat", "sebab"
    ]

    /// Sentences, split on the punctuation that ends one. Newlines count:
    /// shared material is full of headings and list items that never reach a
    /// full stop.
    private static func sentences(in text: String) -> [String] {
        text.split(whereSeparator: { $0 == "." || $0 == "!" || $0 == "?" || $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Trims the edges and drops a trailing parenthetical, so "UUID
    /// (Universally Unique Identifier)" asks about "UUID".
    private static func cleaned(_ part: String) -> String {
        var text = part.trimmingCharacters(in: .whitespacesAndNewlines)
        if let open = text.firstIndex(of: "("), text.hasSuffix(")") {
            text = String(text[text.startIndex..<open])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
