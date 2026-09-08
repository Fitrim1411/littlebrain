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
        var cards: [GeneratedCard] = []
        var seen: Set<String> = []

        for sentence in sentences(in: text) {
            guard cards.count < limit else { break }
            guard let (term, meaning) = split(sentence) else { continue }
            // One card per term. Material often defines the same thing twice,
            // once loosely and once precisely, and two cards asking "Apa itu
            // X?" would only be thrown out by the duplicate rule downstream.
            guard seen.insert(term.lowercased()).inserted else { continue }

            cards.append(
                GeneratedCard(
                    format: .flashcard,
                    question: "Apa itu \(term)?",
                    answer: meaning,
                    explanation: "Diambil dari kalimat di materinya sendiri.",
                    options: []
                )
            )
        }
        return cards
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
