//
//  FormatBalancer.swift
//  littlebrain
//

import Foundation

/// Gives a note both card formats, by rebuilding some of its flashcards as
/// multiple choice out of the note's own other cards.
///
/// The user asked for both formats on a note rather than a screen of one.
/// Three routes lead there and two of them are gambles this project has
/// already lost once:
///
/// ```
/// Ask the model for more multipleChoice   an instruction change moved keep rate 25% -> 12%
/// A second model call for the format      measured 4 of 18, capture time +82%
/// Build them from cards already accepted  no model, nothing invented
/// ```
///
/// Nothing is invented here. Every wrong option is another card's answer from
/// the same note, so it has already been through the Verifier: grounded in the
/// material, in the note's language, not a restatement of its own question. A
/// distractor is as real as the answer, and wrong only because it answers a
/// different question.
///
/// **The cost, stated plainly.** "Wrong only because it answers a different
/// question" is an assumption, not a guarantee. Two cards from one note are
/// about one subject, and an answer to one of them can be defensible for the
/// other. The duplicate rule keeps the questions apart; nothing keeps the
/// answers apart, because seeing that two short phrases mean the same thing
/// needs the understanding the Verifier deliberately does not have (17). What
/// *is* guarded is the near miss — an option whose words are a subset of the
/// answer's, or the reverse — since "gelombang" beside "gelombang radio" is
/// not a wrong answer but the right one cut short.
///
/// Runs after the Verifier rather than before it, and that order carries
/// weight: before it, a distractor could be the answer of a card about to be
/// thrown out for having invented it.
@MainActor
enum FormatBalancer {
    /// The longest an option may be, in words.
    ///
    /// An option is a button label — in the review screen, and more tightly in
    /// the notification, where the options *are* the notification's buttons.
    /// Three sentences stacked there is the wall of text `DefinitionCards`
    /// refused to build out of meanings.
    ///
    /// Four rather than a number picked for feel: it is the bound
    /// `DefinitionCards.split` already puts on a term, and that card is the
    /// only multiple choice this app has measured on a device — "Bandwidth",
    /// "Latency", "Throughput" (EVAL.md, percobaan 6).
    static let maximumOptionWords = 4

    /// How many of a note's cards should be multiple choice.
    ///
    /// Half: two cards give one of each, which is what the user asked for, and
    /// five give two rather than a screen of pickers.
    static func multipleChoiceTarget(for count: Int) -> Int {
        max(1, count / 2)
    }

    /// What `balance` changed, in counts. Never the text — that is rule 16.
    struct Changed: Equatable {
        let toChoice: Int
        let toFlashcard: Int

        static let nothing = Changed(toChoice: 0, toFlashcard: 0)
        var any: Bool { toChoice > 0 || toFlashcard > 0 }
    }

    /// Rebalances a note's accepted cards in place and says how many changed.
    ///
    /// The two directions are deliberately not symmetric. Converting *up* adds
    /// options to a card that had none, costs nothing, and so runs all the way
    /// to the target. Converting *down* throws away options the model wrote on
    /// purpose, so it runs only as far as the user's rule demands: one
    /// flashcard has to survive, because a picker asks you to recognise an
    /// answer and only a flashcard asks you to produce one.
    @discardableResult
    static func balance(_ cards: [Card]) -> Changed {
        guard cards.count >= 2 else { return .nothing }

        var choices = cards.filter { $0.format == .multipleChoice }
        let flashcards = cards.filter { $0.format == .flashcard }

        var toFlashcard = 0
        if flashcards.isEmpty, let weakest = weakestChoice(among: choices) {
            weakest.format = .flashcard
            weakest.options = []
            toFlashcard = 1
            choices.removeAll { $0 === weakest }
        }

        var toChoice = 0
        let wanted = multipleChoiceTarget(for: cards.count) - choices.count
        if wanted > 0 {
            let answers = cards.map(\.answer)
            for card in flashcards {
                guard toChoice < wanted else { break }
                // Never the last one, whatever the target says.
                guard flashcards.count - toChoice > 1 else { break }
                guard let built = options(forAnswer: card.answer, among: answers) else { continue }
                card.format = .multipleChoice
                card.options = built
                toChoice += 1
            }
        }
        return Changed(toChoice: toChoice, toFlashcard: toFlashcard)
    }

    /// The choice card that loses the least by becoming a flashcard: the one
    /// offering the fewest options.
    ///
    /// Ties go to the last, which keeps the note's first cards as they are.
    /// That is where `DefinitionCards` puts its own choice card, and it was
    /// built from the material's terms rather than from another card.
    private static func weakestChoice(among choices: [Card]) -> Card? {
        guard var weakest = choices.first else { return nil }
        for card in choices.dropFirst() where card.options.count <= weakest.options.count {
            weakest = card
        }
        return weakest
    }

    /// Options for a card with this answer, or nothing when the note cannot
    /// supply enough wrong ones.
    ///
    /// The answer comes first and the others follow. That is not the order
    /// anyone sees — `ReviewView` shuffles on the way to the screen — so it
    /// only has to be stable enough to test.
    private static func options(forAnswer answer: String, among answers: [String]) -> [String]? {
        guard isUsableOption(answer) else { return nil }

        let answerWords = words(of: answer)
        var options = [answer]
        var seen: Set<String> = [Verifier.normalise(answer)]

        for candidate in answers {
            guard options.count < Verifier.minimumOptions else { break }
            guard isUsableOption(candidate) else { continue }

            let candidateWords = words(of: candidate)
            // The near miss: the same answer shortened or lengthened, which
            // marking wrong would teach the wrong thing.
            guard !candidateWords.isSubset(of: answerWords),
                  !answerWords.isSubset(of: candidateWords) else { continue }
            // What the Verifier's own `repeatedOption` rule would catch, caught
            // before it is built rather than after.
            guard seen.insert(Verifier.normalise(candidate)).inserted else { continue }

            options.append(candidate)
        }
        return options.count >= Verifier.minimumOptions ? options : nil
    }

    /// True when a phrase reads as a button rather than as a sentence.
    private static func isUsableOption(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return trimmed.split(separator: " ").count <= maximumOptionWords
    }

    /// Compared the way the Verifier compares them, so an option this builds
    /// is never one the Verifier would then call a repeat.
    private static func words(of text: String) -> Set<Substring> {
        Set(Verifier.normalise(text).split(separator: " "))
    }
}
