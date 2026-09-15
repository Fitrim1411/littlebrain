//
//  FormatBalancer.swift
//  littlebrain
//

import Foundation
import OSLog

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
    /// This was four, borrowed from the bound `DefinitionCards.split` puts on
    /// a *term*, on the reasoning that an option is a button label and the
    /// tightest place it appears is the notification. Both halves of that were
    /// checked again and both were wrong:
    ///
    /// - The widget never renders options at all. `WidgetCard` has no such
    ///   field, so the tightest surface does not show them.
    /// - The two that do show them both wrap. The notification's buttons are
    ///   `byWordWrapping`, and `ReviewView` lays each one out as a `Text` at
    ///   full width. Neither truncates, so a longer option is longer, not
    ///   lost.
    ///
    /// So the bound belongs to what an option *is* — an answer, which
    /// `capture.txt` asks to keep short — rather than to a button that turns
    /// out not to exist. Paired with `optionLengthRatio` so raising it cannot
    /// make the answer the obvious odd one out.
    ///
    /// **Was eight, and eight was measured on the wrong statistic.** Eight is
    /// the *median* of the answers this project has recorded, which is true
    /// and useless: the 28 answers kept across the two device runs of 11
    /// September fall in two clumps, 1-9 words and 12-16, with almost nothing
    /// between. A median drawn across a gap describes neither side. Eight cut
    /// the upper clump off entirely, and the upper clump is every definition
    /// and every explanation the model writes in Indonesian.
    ///
    /// The cost was total rather than partial, because the bound is checked
    /// against the answer being converted as well as against the candidates:
    /// a card whose own answer ran long could not become a picker at all, no
    /// matter what else the note held. Replayed over those 28 cards, with the
    /// note's full pool available:
    ///
    /// ```
    /// cap  8   built 0 pickers   25% of cards were multiple choice
    /// cap 12   built 5           43%
    /// cap 16   built 9           57%
    /// ```
    ///
    /// Sixteen bought nine of those, and sixteen is where this stood until the
    /// deck itself was finally asked. **Twenty-six, and this time the number
    /// came off a device rather than a replay.** `Rebalance short` started
    /// naming the lengths it rejected, and one launch on the user's own phone
    /// answered the question every earlier move had guessed at:
    ///
    /// ```
    /// catatan  kartu  ditolak panjang     ditolak kolam
    /// A        3      17w                 5w 10w
    /// B        3      18w                 14w
    /// C        3      24w 24w 26w         —
    /// D        2      21w 26w             —
    /// E        2      —                   9w
    /// ```
    ///
    /// Twenty-six is the longest answer in that deck, so no card already in the
    /// store is excluded by this bound any more. It is a bound for a *legacy*
    /// deck and nothing else: `CardSchema.answer` now guides new answers to
    /// three to six words, so a card written today never comes near it.
    ///
    /// **Its limit, said plainly.** The sample is the five notes that logged a
    /// shortfall, not the whole store, so a legacy answer of twenty-seven words
    /// still will not convert. And it fixes three of those five: C gains three
    /// pickers, A and B one or two each. D and E gain nothing, because both are
    /// two-card notes and three options need the answer plus two others — that
    /// is arithmetic, and no bound here reaches it.
    ///
    /// `optionLengthRatio` holds the options to within a factor of two of one
    /// another, so this buys longer *sets*, not one long answer beside two
    /// short decoys. It only started doing that once the ratio was asked of
    /// every pair rather than of the answer alone - until then this number
    /// was the only thing standing between a phrase and a paragraph in the
    /// same picker, and it was not enough.
    ///
    /// What it still costs is reading: a note whose answers all run long
    /// offers three of them at about twenty-five words each. Rolling that
    /// back is this one number.
    static let maximumOptionWords = 26

    /// How far apart the options may be in length.
    ///
    /// The cost of allowing longer options, and it has to be paid alongside
    /// them: a nine word answer beside two two-word distractors is guessable
    /// without reading any of them, and a card guessable by shape is the same
    /// waste as a card answerable by yes or no. Two, so options can differ but
    /// never by the length of another option.
    ///
    /// Held across every pair in the set, not only against the answer. That
    /// distinction is the whole rule: an answer of middling length vouches
    /// for a short option and a long one separately while the two of them sit
    /// four times apart, which is exactly the picker a device screenshot
    /// caught - 5 words, 10 words and 17 words down the page.
    static let optionLengthRatio = 2

    /// The length below which the ratio stops measuring anything.
    ///
    /// A ratio is the wrong tool on small numbers: one word against three is
    /// a factor of three and reads as three short phrases, while five words
    /// against seventeen is the same factor and reads as a phrase beside a
    /// paragraph. Without a floor the pairwise rule throws away perfectly
    /// even sets of one- and three-word answers - which it did, and a test
    /// said so before any of this reached a device.
    ///
    /// Three, and the two bounds either side of it are both held by tests
    /// already here: one word beside three has to pass, and one word beside
    /// seven has to fail. Four lets that seven through.
    static let optionLengthFloor = 3

    /// How many of a note's cards should be multiple choice.
    ///
    /// Three quarters, rounded up. Asked for in those words — "25% flashcard
    /// dan 75% multiple choice" — after "all but one" and "half" before it.
    ///
    /// ```
    /// kartu   3    4    5
    /// picker  3    3    4
    /// ```
    ///
    /// Rounded up rather than down, because rounding down is what the previous
    /// rule already did and it is what the request was about: a three-card note
    /// splits 2/1 under either "all but one" or a rounded-down 75%, and 2 of 3
    /// is 67%.
    ///
    /// **What that costs, said once and not argued again.** At three cards the
    /// rounding takes the last flashcard with it, and a note of nothing but
    /// pickers never asks you to *produce* an answer — only to recognise one.
    /// The user has now asked five times and knows the trade. Four cards and up
    /// keep a flashcard on their own, without a rule to make them.
    ///
    /// Two cards resolve to one either way and never reach it: three options
    /// need the answer plus two others, and a two-card note has one other.
    /// **Three cards is the real floor for a picker**, which is why
    /// `CaptureAgent.minimumCards` asks for three rather than two.
    static func multipleChoiceTarget(for count: Int) -> Int {
        max(1, Int((Double(count) * choiceShare).rounded(.up)))
    }

    /// The share of a note's cards that should be multiple choice.
    static let choiceShare = 0.75

    /// Why a flashcard stayed one. Logged as a count and a reason code,
    /// never as the text (16).
    private enum Unbuildable: String {
        case answerTooLong
        case notEnoughDistractors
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
    /// `existing` is the rest of the note: cards kept by an earlier pass, or by
    /// an earlier tap on "buat kartu lagi". They are counted and their answers
    /// join the pool, but they are never rewritten — an older card is one the
    /// user may already have been reviewing, and changing its format under them
    /// is not a rebalance, it is a different card.
    ///
    /// **Leaving them out was a hole, not a simplification.** Capture retries
    /// when the first pass keeps fewer cards than `CaptureAgent.minimumCards`,
    /// and the retry called this with only the cards it had just made. A note
    /// that ended with one card from the first pass and two from the second had
    /// three answers to draw on and was handed no picker at all, because this
    /// only ever saw the second pass's two.
    ///
    /// The two directions are deliberately not symmetric. Converting *up* adds
    /// options to a card that had none, costs nothing, and so runs all the way
    /// to the target. Converting *down* throws away options the model wrote on
    /// purpose, so it runs only as far as the user's rule demands: one
    /// flashcard has to survive, because a picker asks you to recognise an
    /// answer and only a flashcard asks you to produce one.
    @discardableResult
    static func balance(_ cards: [Card], existing: [Card] = []) -> Changed {
        let all = existing + cards
        guard all.count >= 2, !cards.isEmpty else { return .nothing }

        let choices = all.filter { $0.format == .multipleChoice }
        // Only this batch may be rewritten: an older card is one the user may
        // already be reviewing.
        let convertible = cards.filter { $0.format == .flashcard }

        // A picker used to be demoted back when a note had no flashcard left,
        // so that something on the note still asked for an answer rather than
        // for a recognition. The share above replaced that rule: at four cards
        // and up it leaves a flashcard standing by itself, and at three the
        // user asked for the picker instead. A rule that pulls against the
        // target it is given is not a floor, it is a contradiction.
        let toFlashcard = 0

        var toChoice = 0
        var unbuilt: [Unbuildable: [Int]] = [:]
        let wanted = multipleChoiceTarget(for: all.count) - choices.count
        if wanted > 0 {
            let answers = all.map(\.answer)
            for card in convertible {
                guard toChoice < wanted else { break }
                guard let built = options(forAnswer: card.answer, among: answers) else {
                    // Asked of the same predicate `options` asks first, so the
                    // two reasons cannot drift apart from what it actually
                    // checked: either the answer itself is too long to be an
                    // option, or the note could not supply enough wrong ones.
                    // The length as well as the reason. `maximumOptionWords`
                    // has moved twice already and both moves were argued from
                    // a replay rather than from the deck in front of the user,
                    // so the one number needed to argue the next move — how
                    // far over the bound these answers actually run — is the
                    // one the log never carried. Lengths are what rule 16
                    // permits; the answer itself stays out.
                    let why: Unbuildable =
                        isUsableOption(card.answer) ? .notEnoughDistractors : .answerTooLong
                    unbuilt[why, default: []].append(wordCount(of: card.answer))
                    continue
                }
                card.format = .multipleChoice
                card.options = built
                toChoice += 1
            }
        }
        // Only when a picker was wanted and did not arrive. The silence
        // otherwise is the point: `CardRepair.rebalanceUntouched` runs this
        // over every note on every foreground, and a note already at its
        // target has nothing to say.
        //
        // `notice` rather than `debug`, and that was measured rather than
        // assumed. Debug costs nothing — it never reaches the on-disk store —
        // but `OSLogStore(scope: .currentProcessIdentifier)` does not hand
        // debug entries back either, so `LogViewerView` cannot show them and
        // neither can Xcode's console. A line nobody can read is not a
        // cheaper log, it is no log.
        //
        // The repetition that buys is small and bounded: this fires only for
        // a note that wants a picker and cannot have one, which is the case
        // worth seeing again anyway.
        if wanted > 0, toChoice < wanted {
            // A shortfall with nothing in `unbuilt` is its own reason: every
            // flashcard on offer was converted and the target still was not
            // met, because the note had no more flashcards to give. Saying so
            // beats the dangling dash this line used to end on.
            let reasons = unbuilt.isEmpty
                ? "noFlashcardLeft"
                : unbuilt
                .sorted { $0.key.rawValue < $1.key.rawValue }
                .map { reason, lengths in
                    let words = lengths.sorted().map { "\($0)w" }.joined(separator: " ")
                    return "\(reason.rawValue)=\(lengths.count) (\(words))"
                }
                .joined(separator: " ")
            AppLog.agent.notice(
                """
                Rebalance short: \(all.count) card(s), wanted \(wanted) more picker(s), \
                built \(toChoice) — \(reasons, privacy: .public)
                """
            )
        }
        return Changed(toChoice: toChoice, toFlashcard: toFlashcard)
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

            // Close enough in length to *every* option already taken, not
            // only to the answer. Measured on a device: a 10-word answer
            // vouched for a 5-word option and a 17-word one, each within the
            // ratio of the answer and neither within the ratio of the other,
            // and the picker that came out gave itself away by shape alone.
            // The answer is `options[0]`, so this still asks what it asked.
            guard options.allSatisfy({ isComparableInLength(candidate, to: $0) })
            else { continue }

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

    /// True when a stored option set holds together under the length rule.
    ///
    /// `options(forAnswer:among:)` enforces this while it builds, but only
    /// while it builds: a picker already in the store was written by whatever
    /// version shipped that day, and the version that compared each candidate
    /// to the answer alone wrote sets that spread to a factor of three. This
    /// is how `CardRepair` finds those again.
    static func isEvenInLength(_ options: [String]) -> Bool {
        let lengths = options.map { $0.split(separator: " ").count }
        guard let longest = lengths.max(), let shortest = lengths.min() else { return true }
        return longest <= max(shortest, optionLengthFloor) * optionLengthRatio
    }

    /// True when two options are near enough in length to be told apart by
    /// their meaning rather than by their size.
    private static func isComparableInLength(_ candidate: String, to other: String) -> Bool {
        let a = candidate.split(separator: " ").count
        let b = other.split(separator: " ").count
        guard a > 0, b > 0 else { return false }
        return max(a, b) <= max(min(a, b), optionLengthFloor) * optionLengthRatio
    }

    /// True when a phrase reads as an answer rather than as a sentence.
    private static func isUsableOption(_ text: String) -> Bool {
        let count = wordCount(of: text)
        return count > 0 && count <= maximumOptionWords
    }

    /// Words in a phrase, counted once so the number written to the log is
    /// the same number `isUsableOption` checked the bound against.
    private static func wordCount(of text: String) -> Int {
        text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ").count
    }

    /// Compared the way the Verifier compares them, so an option this builds
    /// is never one the Verifier would then call a repeat.
    private static func words(of text: String) -> Set<Substring> {
        Set(Verifier.normalise(text).split(separator: " "))
    }
}
