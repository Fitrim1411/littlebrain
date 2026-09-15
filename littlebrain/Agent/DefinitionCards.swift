//
//  DefinitionCards.swift
//  littlebrain
//

import Foundation
import OSLog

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
/// `nonisolated` for the same reason `MaterialFilter` and `TextChunker` are:
/// this is string work with no state, and `Note.materialLabel` reads it from
/// wherever a card is about to be shown.
nonisolated enum DefinitionCards {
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

        // The choice cards first, so the note gets both formats when the
        // material can supply them. They answer the flashcard's question from
        // the other end — the meaning is given and the term is recalled —
        // which is why a term used here is then dropped from the flashcards
        // rather than asked twice.
        //
        // **As many as the material can carry, minus one.** This built exactly
        // one for a long time, and one was a habit rather than a decision: the
        // user has now asked four times for more multiple choice, most
        // recently for "2 multiple choice dan 1 flashcard aja" on a
        // three-card note, which is precisely what this produces from three
        // defined terms.
        //
        // It is also the only picker in the app that never fails to build, and
        // the measured reason is worth keeping in view (EVAL.md, percobaan
        // 12): its options are *terms*, one or two words each, so they are
        // automatically the same length as one another. `FormatBalancer` works
        // from whole answers, which in one note ran from one word to twenty,
        // and no pair of those can sit in the same picker.
        //
        // Every term that can carry one, with no flashcard held back: "yang
        // definition card tuh multiple choice ajaaaa". A term whose meaning is
        // too long to quote, or whose meaning names the term itself, still
        // becomes a flashcard — that is a term this format cannot ask about,
        // not a quota.
        while cards.count < limit,
              let index = choosableTerm(
                  among: remaining, drawnFrom: defined,
                  avoiding: cards.map(\.question)
              ) {
            cards.append(multipleChoice(for: remaining.remove(at: index), among: defined))
        }
        for definition in remaining.prefix(limit - cards.count) {
            // Why this term kept its flashcard. The format decision used to be
            // the quietest step in capture — cards went in, cards came out,
            // and nothing said which branch was taken, which is how
            // `FormatBalancer.choiceShare` got moved three times against a
            // cause that was never the share. A reason code and a count; the
            // term itself is note content (16).
            if let why = unchoosable(
                definition, drawnFrom: defined, avoiding: cards.map(\.question)
            ) {
                AppLog.agent.notice(
                    "Definition kept a flashcard: \(why.rawValue, privacy: .public), pool=\(defined.count)"
                )
            }
            cards.append(flashcard(for: definition))
        }
        return cards
    }

    /// The one thing the material is about, or nothing when it does not say.
    ///
    /// `Note.materialLabel` prints this under every question, and the user
    /// asked for the subject rather than the sentence: "Docker", not "Docker
    /// adalah platform untuk menjalankan aplikasi di dalam container".
    ///
    /// **Every cheaper way of guessing it was measured on the thirteen eval
    /// materials first, and all three were nonsense:**
    ///
    /// ```
    /// most frequent word              "lebih", "the", "yang", "rp"
    /// most frequent capitalised word  "GHz" for the WiFi material
    /// most repeated sentence opener   "Program" for the material about
    ///                                 how an operating system schedules them
    /// ```
    ///
    /// The model's own tags were not considered. They never go through the
    /// Verifier, and `Note.topic` takes whichever sorts first alphabetically
    /// rather than whichever matters.
    ///
    /// What is left is the same move the cards themselves make: the material
    /// says it. Three conditions, and the last two are what keep this from
    /// guessing after all.
    ///
    /// - It has to be *defined* here — the same scissors, so all of `split`'s
    ///   guards apply and a clause can never become a subject.
    /// - The material must define fewer than three things. A glossary defines
    ///   several and is *about* none of them: the eval's own glossary defines
    ///   Latency, Bandwidth, Throughput and Packet loss, and labelling every
    ///   card in it "Bandwidth" is the confusion this line exists to end.
    /// - The term has to be *mentioned again* somewhere else. A glossary
    ///   mentions each term once; material about Docker says Docker
    ///   throughout. That difference costs one count to see.
    static func subject(of text: String) -> String? {
        let defined = definitions(in: text)
        guard defined.count < limit else { return nil }
        return defined.map(\.term).first { mentions(of: $0, in: text) >= 2 }
    }

    /// How often the term appears, whole. Case-insensitive, and bounded at
    /// both ends by something that is not a letter — without that, "RAM" is
    /// found inside every "program" and a term defined once would read as a
    /// term the material keeps returning to.
    private static func mentions(of term: String, in text: String) -> Int {
        let haystack = text.lowercased()
        return haystack.ranges(of: term.lowercased()).count { range in
            let before = range.lowerBound == haystack.startIndex
                ? nil
                : haystack[haystack.index(before: range.lowerBound)]
            let after = range.upperBound == haystack.endIndex
                ? nil
                : haystack[range.upperBound]
            return !(before?.isLetter ?? false) && !(after?.isLetter ?? false)
        }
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
    ///
    /// The pool is passed separately from the candidates because they stop
    /// being the same list once a term has been used: the options are still
    /// drawn from every term the material defines, while the term being asked
    /// about must be one that has not been asked about yet.
    private static func choosableTerm(
        among candidates: [Definition], drawnFrom pool: [Definition], avoiding asked: [String]
    ) -> Int? {
        candidates.firstIndex { unchoosable($0, drawnFrom: pool, avoiding: asked) == nil }
    }

    /// Why a term cannot carry a picker. Logged, never shown to anyone.
    private enum Unchoosable: String {
        case poolTooSmall
        case questionTooLong
        case meaningNamesItsTerm
        case duplicateQuestion
    }

    /// The three conditions above, asked one at a time so the answer can be
    /// named rather than only acted on.
    ///
    /// The pool check comes first because it is the only one that is true of
    /// every term at once: material defining fewer than `minimumOptions`
    /// terms has no picker in it at all, and saying that once beats saying it
    /// per term.
    private static func unchoosable(
        _ definition: Definition, drawnFrom pool: [Definition], avoiding asked: [String]
    ) -> Unchoosable? {
        guard pool.count >= Verifier.minimumOptions else { return .poolTooSmall }
        let question = choiceQuestion(for: definition)
        if question.count > Verifier.maximumQuestionLength { return .questionTooLong }
        if definition.meaning.localizedCaseInsensitiveContains(definition.term) {
            return .meaningNamesItsTerm
        }
        if duplicates(question, of: asked) { return .duplicateQuestion }
        return nil
    }

    /// Whether this picker would be thrown away as a repeat of one already
    /// built — asked of the rule itself, never of a copy of it.
    ///
    /// A picker quotes a whole meaning, so two terms the material defines in
    /// nearly the same words produce nearly the same question. Measured on the
    /// eval's own glossary: "jumlah data yang bisa dikirim per satuan waktu"
    /// and "jumlah data yang benar-benar sampai per satuan waktu" overlap past
    /// `duplicateQuestionOverlap`, and the third picker was discarded as
    /// `duplicateWithinBatch` — costing the note a card rather than changing
    /// its format.
    ///
    /// So the term that cannot carry a picker here keeps its flashcard. That
    /// is the one place a flashcard still comes out of this file, and it is
    /// not a quota: it is a card that would otherwise be lost.
    private static func duplicates(_ question: String, of asked: [String]) -> Bool {
        asked.contains {
            Verifier.questionOverlap(question, $0) >= Verifier.duplicateQuestionOverlap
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
        // A definition says one thing. A sentence that says "adalah" twice is
        // a compound one — "Jika diibaratkan komputer adalah sebuah restoran,
        // maka perangkat lunak adalah pelanggan, dan perangkat keras adalah
        // dapur" — and cutting it at the first one is wrong every time, which
        // is how "Apa itu Jika diibaratkan komputer?" reached a user. No word
        // list can anticipate this; counting can.
        guard sentence.ranges(of: marker).count == 1 else { return nil }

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
        // A meaning that ends in a colon is announcing what comes next, not
        // saying what something is: "Berikut adalah perbandingan mendalam
        // antara keduanya:" is a heading with a verb in it. Structural rather
        // than a word, so it catches the ones no list anticipated.
        guard !meaning.hasSuffix(":") else { return nil }
        // A term is a word, not a number or a date.
        guard term.contains(where: \.isLetter) else { return nil }
        return (term, meaning)
    }

    /// Words that cannot be the start of a term.
    ///
    /// Two kinds, and the first is the reliable one. Conjunctions and
    /// prepositions are a closed class — Indonesian has a finite list of them
    /// and it does not grow — so a term starting with one is a clause every
    /// time. The second group is open-ended and therefore always incomplete:
    /// nouns that name a relationship to the surrounding text rather than a
    /// thing in it. "Berikut adalah perbandingan mendalam antara keduanya"
    /// defines nothing, it points at the table underneath it.
    ///
    /// The structural rules above carry the weight. This list only trims what
    /// they leave, and a card slipping past it is expected rather than a
    /// surprise.
    private static let clauseOpeners: Set<String> = [
        // Closed class: conjunctions, prepositions, discourse markers.
        "yang", "ini", "itu", "jika", "kalau", "bila", "apabila", "ketika",
        "saat", "setelah", "sebelum", "karena", "meski", "meskipun", "walau",
        "walaupun", "agar", "supaya", "sehingga", "sedangkan", "sementara",
        "namun", "tetapi", "tapi", "dan", "atau", "untuk", "dengan", "dari",
        "pada", "dalam", "jadi", "maka", "oleh", "selain", "tanpa", "bahwa",
        "seperti", "secara", "sebagai", "menurut", "berdasarkan", "adapun",
        // Open class: nouns that point at text instead of naming a thing.
        "salah", "hal", "bagian", "contoh", "tujuan", "kelebihan",
        "kekurangan", "kelemahan", "alasan", "akibat", "sebab", "berikut",
        "demikian", "selanjutnya", "intinya", "kesimpulannya", "artinya",
        "misalnya", "sisanya", "langkah", "cara", "syarat", "ciri", "manfaat",
        "dampak", "perbedaan", "persamaan"
    ]

    /// Sentences, split on the punctuation that ends one. Line by line, since
    /// shared material is full of headings and list items that never reach a
    /// full stop — and since a line is what tells a table row apart from
    /// prose.
    ///
    /// Table rows are dropped before anything is cut out of them. A row is a
    /// cell beside a cell, and a cell that happens to say "adalah" would give
    /// a term made of table furniture.
    private static func sentences(in text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .filter { !MaterialFilter.isTableRow($0) }
            .flatMap { $0.split(whereSeparator: { $0 == "." || $0 == "!" || $0 == "?" }) }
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
