//
//  Verifier.swift
//  littlebrain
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
        case reversibleComparison
        case perishableAnswer
        case quantityWithoutANumber
        case duplicateAnswer
    }

    /// Cards sent through a notification banner have to be readable there (17).
    ///
    /// `nonisolated` so `DefinitionCards` can build a card that fits these
    /// limits. It runs off the main actor, and a copy of the numbers over
    /// there would drift the first time one of them moved.
    nonisolated static let maximumQuestionLength = 120
    nonisolated static let maximumCardsPerNote = 5
    nonisolated static let minimumOptions = 3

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
    ///
    /// A third number, added after the rule threw away a card from real
    /// material: "Apa itu UUID?" answered "UUID adalah pengidentifikasi unik"
    /// scored 1.00 repeated and 2 added, and died. The 21 cards above happen
    /// to contain no question whose subject is a single word, and that is the
    /// blind spot — over one significant word a ratio is not evidence. Every
    /// definition of a term names the term, so "Apa itu X?" scores 1.00 the
    /// moment the answer is correct, exactly as an echo does.
    ///
    /// Three is where the ratio starts to mean something. Below it the rule
    /// falls back to the one thing that still separates: an answer that adds
    /// nothing at all.
    ///
    /// Five was then tried at three, and put back. The run that prompted it
    /// threw away "Bagaimana WiFi mengirimkan dan menerima data?" answered
    /// "WiFi menggunakan gelombang radio untuk mengirim dan menerima data" —
    /// a correct card, and "gelombang radio" is the whole point of it. It
    /// scores 4 added. So do two of the restatements in the calibration
    /// fixture, which repeat their question word for word and finish with a
    /// vague tail. One good card and two bad ones sit on the same number, and
    /// a fourth restatement sits at 3. The count does not separate here any
    /// more than the ratio separates below three words, and moving the
    /// threshold trades two known-bad cards for one known-good one.
    ///
    /// This matters more than one card. `capture.txt` orders "Answers stay
    /// short", definitional material is demo claim 1 in 19, and short
    /// definitions were the exact shape being deleted — the instructions and
    /// this rule were pulling against each other.
    static let echoRepeat = 0.7
    static let echoNewWords = 5
    static let echoMinimumAsked = 3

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
    nonisolated static let duplicateQuestionOverlap = 0.45

    /// Two answers on one note that share this much of their significant words
    /// are answering the same question, however differently the two questions
    /// were worded.
    ///
    /// **Why a second duplicate rule exists at all.** The rule above compares
    /// questions, and it is structurally blind to the commonest repeat this app
    /// produces: one concept named in two languages. Material written in
    /// Indonesian glosses its English terms — "Context window (jendela konteks)
    /// adalah ..." — so `DefinitionCards` cuts "Apa itu Context window?" from
    /// the term and the model writes "Window konteks AI adalah apa?" from the
    /// gloss. Those are one card. Measured through `questionOverlap` itself
    /// they score 0.333, because `context` and `konteks` are two strings:
    ///
    /// ```
    /// "Apa itu Context window?"       {context, window}
    /// "Window konteks AI adalah apa?" {konteks, window}
    /// overlap 1/3 = 0.333, ambang 0.45 -> lolos
    /// ```
    ///
    /// No threshold fixes that. 0.45 was placed deliberately clear of 0.333,
    /// which the calibration above names as the worst *honest* pair, so
    /// lowering it to catch this twin would start deleting cards that are
    /// genuinely different. The question side has no information left to give.
    /// The answers do: both have to be grounded in the same sentence of the
    /// same material, so a twin borrows the same words twice.
    ///
    /// **Higher than the question threshold, on purpose.** Questions keep only
    /// their subject once `questionWords` is stripped, so two of them sharing
    /// half their words is already suspicious. Answers all come out of one
    /// material and share its vocabulary by construction, which makes a low
    /// bar here far more dangerous than a low bar there. Same reasoning as
    /// above about which mistake to make: a false positive deletes a correct
    /// card and says nothing, a false negative leaves a repeat the user can see
    /// and delete.
    ///
    /// **Belum diukur.** There is no recorded corpus of answer pairs to
    /// calibrate against the way `duplicateQuestionOverlap` was calibrated, and
    /// inventing one would only measure the invention. 0.6 is chosen as the
    /// strict end of the plausible range, to be moved once EVAL.md has a run
    /// that counts `duplicateAnswer` against the cards a human calls repeats.
    ///
    /// What it catches: the twin that reused the material's wording, which
    /// `isGrounded` and the three-to-six word bound on `CardSchema.answer` both
    /// push the model towards. What it misses: the same fact answered in two
    /// genuinely different phrasings, which counting words cannot see in either
    /// language — the same honest limit the question rule already states.
    nonisolated static let duplicateAnswerOverlap = 0.6

    /// How many significant words an answer needs before this rule will judge
    /// it at all.
    ///
    /// One word is not enough to be a repeat of anything: "token" is a correct
    /// answer to several different questions about one material, and the subset
    /// branch below would call every one of them the same card.
    nonisolated static let duplicateAnswerMinimumWords = 2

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

    #if DEBUG
    /// One card the guard threw away, with the text it threw away.
    ///
    /// **DEBUG only, and this is not a log.** Rule 16 forbids writing note or
    /// card text to OSLog, and nothing here does: the cards are handed back in
    /// memory, printed by the evaluation in a test run, and the whole type is
    /// compiled out of a shipped build.
    ///
    /// It exists because the counts were not enough. `answerNotInSource`
    /// accounts for 26% of every rejection across five device runs, and a
    /// count cannot say whether those cards deserved it. The same blind spot
    /// hid the echo bug for weeks — twelve evaluation cases measured and not
    /// one of them asked "Apa itu X?" — and it was found by a user looking at
    /// a card, not by a number moving. This puts the cards in front of us.
    struct Discarded {
        let question: String
        let answer: String
        let reason: Rejection
    }

    /// Everything thrown away since `resetDiscarded`. Not cleared by `review`
    /// itself: one capture calls it once per pass, and the retry pass is
    /// exactly the part worth seeing.
    ///
    /// One collector for the whole process, and that is its limit: Swift
    /// Testing runs suites in parallel, so a full test run mixes the unit
    /// tests' own fixtures into the evaluation's report. Measured — a run of
    /// the whole suite attributed "Solid gold and hope" to real material.
    /// Read it from a run of the evaluation on its own.
    static var discarded: [Discarded] = []

    static func resetDiscarded() { discarded.removeAll() }
    #endif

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
        let existingAnswers = existing.map(\.answer).map(answerKey)
        var acceptedQuestions: [QuestionKey] = []
        var acceptedAnswers: [Set<String>] = []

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
                acceptedQuestions: acceptedQuestions,
                existingAnswers: existingAnswers,
                acceptedAnswers: acceptedAnswers
            ) {
                rejections[reason, default: 0] += 1
                #if DEBUG
                discarded.append(
                    Discarded(
                        question: candidate.question, answer: candidate.answer, reason: reason
                    )
                )
                #endif
                continue
            }
            acceptedQuestions.append(questionKey(candidate.question))
            acceptedAnswers.append(answerKey(candidate.answer))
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
        acceptedQuestions: [QuestionKey],
        existingAnswers: [Set<String>],
        acceptedAnswers: [Set<String>]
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
        guard !isReversibleComparison(question), !isBareComparative(answer) else {
            return .reversibleComparison
        }

        // Checked after grounding would be too late: a price is quoted
        // straight from the material, so rule 1 waves it through.
        guard !isPerishable(question: question, answer: answer) else {
            return .perishableAnswer
        }

        guard !asksAQuantityWithoutOne(question: question, answer: answer) else {
            return .quantityWithoutANumber
        }

        guard !isRestatement(echo(question: question, answer: answer)) else {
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

        // Last, and last on purpose: it is the only rule here that can be
        // right about a card every rule above was right to let through. A
        // card reaching this line is grounded, in the note's language, not a
        // restatement, and asks something no other question asks — everything
        // except new.
        if isSameAnswer(answerKey(answer), as: existingAnswers + acceptedAnswers) {
            return .duplicateAnswer
        }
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

    /// True when the question asks which of several things wins.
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
    /// Comparatives were left out when this rule was first written, on the
    /// grounds that "lebih" and "kurang" are ordinary words. The next
    /// evaluation run said otherwise: of thirteen cards, two were "Jenis
    /// frekuensi Wi-Fi yang lebih cepat?" and "Berapa frekuensi yang lebih
    /// cepat, 2.4 GHz atau 5 GHz?" — the same reversal, wearing the other
    /// half of the grammar. Reversibility is the defect, and a superlative is
    /// only a comparison against everything at once.
    ///
    /// What keeps the cost down is the *selection* shape rather than the
    /// comparative word: "yang lebih" and "yang kurang" pick one thing out of
    /// several, which is what reverses. A question that merely says something
    /// is faster than something else, without asking the reader to choose,
    /// passes — as does every ordinary use of "lebih" that is not a question
    /// about which one wins.
    static func isReversibleComparison(_ question: String) -> Bool {
        let normalised = normalise(question)
        let words = Set(normalised.split(separator: " ").map(String.init))

        if !words.isDisjoint(with: superlatives) { return true }
        if normalised.contains("yang lebih") || normalised.contains("yang kurang") {
            return true
        }
        // The second selection shape, and the run that found it produced
        // "Apakah frekuensi 2.4 GHz lebih cepat atau lebih lambat?" — the
        // same reversal again, with the alternatives spelled out instead of
        // implied. Measured within three words rather than anywhere in the
        // sentence, because "Mengapa lebih banyak RAM mengurangi swapping
        // atau thrashing?" is a good question that holds both words far
        // apart.
        if offersAComparativeChoice(normalised.split(separator: " ")) { return true }
        // English has no "yang", so the selection shows up as "which".
        //
        // "than" was tried here too and taken out again: it reads as a
        // comparison but never as a choice, so it would have rejected "Why is
        // RAM faster than storage?" — a question with one right answer and no
        // direction to reverse. The known gap is "What is faster, X or Y",
        // which this lets through; " or " was too blunt to close it without
        // taking ordinary questions along.
        if !words.isDisjoint(with: comparatives) { return words.contains("which") }
        return false
    }

    /// True when "atau" follows "lebih" or "kurang" closely enough to be the
    /// other half of a comparison rather than an unrelated list.
    private static func offersAComparativeChoice(_ words: [Substring]) -> Bool {
        for (index, word) in words.enumerated() where word == "lebih" || word == "kurang" {
            let window = words[words.index(after: index)...].prefix(3)
            if window.contains("atau") { return true }
        }
        return false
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

    /// English only. Indonesian comparatives are all "lebih" or "kurang" plus
    /// an ordinary adjective, and those are caught by the phrase above.
    private static let comparatives: Set<String> = [
        "more", "less", "fewer", "faster", "slower", "bigger", "smaller",
        "larger", "higher", "lower", "longer", "shorter", "better", "worse",
        "cheaper", "stronger", "weaker", "heavier", "lighter"
    ]

    /// True when the question asks how much and the answer is a name.
    ///
    /// The commonest defect in the cards this app actually produces — eight
    /// across four device runs, more than any other single shape:
    ///
    /// ```
    /// Berapa jumlah data yang dapat ditransfer per unit waktu? -> Bandwidth
    /// Berapa waktu yang dibutuhkan satu paket data sampai?     -> Latency
    /// Berapa banyak paket data yang tidak mencapai tujuan?     -> Packet Loss
    /// ```
    ///
    /// The material says "Latency adalah waktu yang dibutuhkan…" and the model
    /// turns the definition inside out. Latency is not an amount of time, it
    /// is the *name* of one, so the question cannot be answered as asked: the
    /// reader reaches for a duration and there is none.
    ///
    /// Against a recorded judgement, and worth saying plainly. One of these —
    /// "Berapa lama waktu yang dibutuhkan untuk paket data mencapai
    /// destinasi?" -> "Latency" — sits in `realAnswers` in the tests, a list
    /// headed "cards the rubric scored 11 or better, none of these may be
    /// lost". The rubric read the content, which is sound; this rule reads the
    /// interrogative, which is not. Both can be true, and the card is still
    /// one a student cannot answer.
    ///
    /// So the rejection is fixable rather than final: the retry tells the
    /// model to ask "apa nama" or to answer with a number, and a card is only
    /// lost when that also fails.
    static func asksAQuantityWithoutOne(question: String, answer: String) -> Bool {
        asksAQuantity(question) && !isQuantity(answer)
    }

    /// Counting and amount only, never duration or distance.
    ///
    /// "berapa" on its own was tried and an existing test caught it: "How long
    /// does storage keep data?" answered "Permanently, even after the device
    /// powers down" is a good card, and "permanently" is a real answer to how
    /// long. Duration and distance take qualitative answers; how *many* and
    /// how *much* do not.
    ///
    /// Closing that by listing duration words — permanently, selamanya,
    /// seketika — was the other option, and it is the shape this file has
    /// twice learned to avoid: a list that leaks one word per run.
    private static func asksAQuantity(_ question: String) -> Bool {
        let normalised = normalise(question)
        return [
            "berapa banyak", "berapa jumlah", "berapa persen", "berapa kali",
            "how many", "how much"
        ].contains(where: normalised.contains)
    }

    /// Digits, or a number written out. Checked against the raw split rather
    /// than `significantWords`, which drops everything of three letters or
    /// fewer — and that is most of the words this has to find.
    private static func isQuantity(_ answer: String) -> Bool {
        if answer.contains(where: \.isNumber) { return true }
        let words = Set(normalise(answer).split(separator: " ").map(String.init))
        return !words.isDisjoint(with: numberWords)
    }

    private static let numberWords: Set<String> = [
        "nol", "satu", "dua", "tiga", "empat", "lima", "enam", "tujuh",
        "delapan", "sembilan", "sepuluh", "belas", "puluh", "ratus", "ribu",
        "juta", "miliar", "setengah", "seperempat", "semua", "tidak",
        "zero", "one", "two", "three", "four", "five", "six", "seven",
        "eight", "nine", "ten", "half", "quarter", "dozen", "none", "all"
    ]

    /// True when the answer is a comparison with nothing to compare against.
    ///
    /// The third shape this rule has had to learn, and the first found on the
    /// answer rather than the question. Two runs produced "Berapa jauh
    /// jangkauan frekuensi 2.4 GHz?" answered "Lebih jauh" and "Lebih pendek"
    /// — further than *what*? The comparand is missing, so there is no answer
    /// to get right, and the card cannot be marked honestly either way.
    ///
    /// Two words at most, which is what makes it safe: "Lebih cepat daripada
    /// RAM" carries its comparand and survives. A bare one never can, even
    /// when the question names both sides — swap them and the answer flips,
    /// with nothing in the card to say which way round it was.
    static func isBareComparative(_ answer: String) -> Bool {
        let words = normalise(answer).split(separator: " ")
        guard (1...2).contains(words.count), let first = words.first else { return false }
        if first == "lebih" || first == "kurang" { return true }
        return words.count == 1 && comparatives.contains(String(first))
    }

    /// True when the answer is a price or a clock time.
    ///
    /// The gap this closes was found by evaluation, not by reasoning: material
    /// listing train times and ticket prices produced "Berapa harga tiket
    /// kelas ekonomi untuk perjalanan dari Bandung ke Jakarta?" — a card that
    /// passes every rule above, because the price really is in the material
    /// and the question really is well formed. It is simply not worth knowing
    /// next week, which is the one thing none of the other rules measure.
    ///
    /// `capture.txt` already forbids exactly this, in as many words: *return
    /// an empty card list when the material is a schedule, a price, an
    /// address, a one-off announcement*. The card above was produced with
    /// that sentence in the prompt. Third time this project has learned that
    /// a prohibition only holds once code can decide it (17.3).
    ///
    /// The first version of this rule asked the question for help, on the
    /// grounds that "1.50" is a clock and also a perfectly good measurement.
    /// It shipped a list of schedule words that held "time" and not "waktu",
    /// and the very next run produced "Apa waktu kereta api terakhir pada
    /// hari Selasa?" → "17.05". A word list is the wrong shape for this: it
    /// leaks a new word every run, and each patch looks like progress.
    ///
    /// What separates a schedule from a measurement is not the question but
    /// whether anything else is in the answer. A measurement carries a unit —
    /// "1.50 mikrodetik" — and a departure time stands alone. So the answer
    /// has to be a clock time and nothing besides, which needs no vocabulary
    /// at all and cannot leak.
    ///
    /// The cost, stated plainly: an answer that is exactly "1.50" and means a
    /// ratio is thrown away. A card whose whole answer is a bare two-decimal
    /// number is a weak card anyway, and this is a far smaller hole than the
    /// one the word list left open.
    /// The question comes back for the price half only, and the reason is not
    /// symmetry but evidence. A run produced "Berapa harga tiket ekonomi untuk
    /// perjalanan Bandung-Jakarta pada hari Selasa?" answered `150.000` — no
    /// "Rp", no symbol, nothing. `17.05` announces itself as a time; `150.000`
    /// announces nothing at all, and could as easily be a population or a
    /// distance. The only place that says "price" is the question, so that is
    /// where this one has to read.
    static func isPerishable(question: String, answer: String) -> Bool {
        if isPrice(answer) || isBareTime(answer) { return true }
        return asksAPrice(question) && isPlainQuantity(answer)
    }

    private static func asksAPrice(_ question: String) -> Bool {
        let words = Set(normalise(question).split(separator: " ").map(String.init))
        return !words.isDisjoint(with: priceQuestions)
    }

    private static let priceQuestions: Set<String> = [
        "harga", "biaya", "tarif", "ongkos", "price", "cost", "fee", "fare"
    ]

    /// A number carrying at most one word, so "150.000" and "150 ribu" count
    /// and "Karena SRAM butuh 6 transistor per bit" does not. Paired with the
    /// question above, never on its own — plenty of good answers are numbers.
    private static func isPlainQuantity(_ answer: String) -> Bool {
        guard answer.contains(where: \.isNumber) else { return false }
        return normalise(answer)
            .split(separator: " ")
            .filter { $0.contains(where: \.isLetter) }
            .count <= 1
    }

    /// True when the answer holds a clock time and nothing but clock times.
    ///
    /// "jam" is deliberately not a marker here: "1.50 jam" is a duration, and
    /// admitting the word would take every duration with it. The cost is that
    /// "jam 17.05" survives where "pukul 17.05" does not.
    private static func isBareTime(_ answer: String) -> Bool {
        let tokens = answer.lowercased()
            .split(whereSeparator: { $0.isWhitespace || $0 == "," })
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".:;!?()")) }
            .filter { !$0.isEmpty }

        var sawTime = false
        for token in tokens {
            if isClockTime(token[...]) {
                sawTime = true
            } else if !timeMarkers.contains(token) {
                return false
            }
        }
        return sawTime
    }

    /// Range words were missing, and a real run walked through the gap:
    /// "Kapan waktu operasional kantor penjualan kereta api?" answered "04.30
    /// hingga 12.00" is a timetable, and it survived because "hingga" was not
    /// listed and so the answer looked like it held something besides times.
    ///
    /// A list, and this project has said twice that lists leak — but this one
    /// is closed in a way the others were not. There are only so many ways to
    /// join two clock times, whereas "words that signal a schedule" has no end
    /// at all. That was the list this rule was rewritten to get rid of.
    private static let timeMarkers: Set<String> = [
        "pukul", "wib", "wita", "wit", "am", "pm",
        "dan", "atau", "and", "or",
        "hingga", "sampai", "sd", "to", "until", "till"
    ]

    /// Symbols are checked against the raw text because `normalise` strips
    /// them; words are checked against the normalised tokens so that "rp"
    /// cannot match inside "corporate".
    private static func isPrice(_ answer: String) -> Bool {
        guard answer.contains(where: \.isNumber) else { return false }
        if answer.contains("$") || answer.contains("€") || answer.contains("£") {
            return true
        }
        let words = Set(normalise(answer).split(separator: " ").map(String.init))
        if !words.isDisjoint(with: currencies) { return true }
        // "Rp150.000" normalises to one token, so the symbol never stands
        // apart from the digits it belongs to.
        return words.contains { word in
            guard word.hasPrefix("rp"), word.count > 2 else { return false }
            return word.dropFirst(2).allSatisfy(\.isNumber)
        }
    }

    private static let currencies: Set<String> = [
        "rp", "idr", "usd", "eur", "gbp", "rupiah", "dollar", "dolar", "euro"
    ]

    /// Hours and minutes in range, so "12.34" reads as a time but "150.000"
    /// and "3.1416" do not.
    private static func isClockTime(_ token: Substring) -> Bool {
        let parts = token.split(whereSeparator: { $0 == ":" || $0 == "." })
        guard parts.count == 2,
              (1...2).contains(parts[0].count), parts[1].count == 2,
              let hour = Int(parts[0]), let minute = Int(parts[1]),
              hour <= 23, minute <= 59
        else { return false }
        return true
    }

    /// Whether a summary may be shown, which is the same question asked of a
    /// card and was never asked of this.
    ///
    /// The summary is model output that reaches the user — the note's title on
    /// every screen — so the rule that all model output passes through here
    /// applies to it as much as to a card. It came back in English on
    /// Indonesian material, on a device, after the guide in `CardSchema` had
    /// already been moved field-level to stop exactly that.
    ///
    /// **The guide cannot fully win this one, and the reason is structural.**
    /// `summary` is the first field of `GeneratedCardSet`, so it is generated
    /// *before* the cards; a guide that says "the same language as the
    /// questions below" points at text that does not exist yet. The model is
    /// reading English — the material is translated for it (3B.2) — so English
    /// is what it reaches for.
    ///
    /// So the decision moves into code, where a decidable rule belongs. A
    /// summary in the wrong language is refused rather than repaired, and the
    /// note falls back to `displayTitle`: the first real line of the user's own
    /// material, which is in the user's own language by definition.
    ///
    /// Too short to judge is let through, for the reason `isWrongLanguage`
    /// gives: a guess would refuse correct ones.
    static func isUsableSummary(_ summary: String, language: Locale.Language) -> Bool {
        let trimmed = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard let wanted = language.languageCode?.identifier,
              let found = LanguageDetector.languageOfCard(trimmed)?.languageCode?.identifier
        else { return true }
        return found == wanted
    }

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
    nonisolated private struct QuestionKey {
        let normalised: String
        let words: Set<String>
    }

    nonisolated private static func questionKey(_ question: String) -> QuestionKey {
        QuestionKey(
            normalised: normalise(question),
            words: Set(significantWords(in: question)).subtracting(questionWords)
        )
    }

    /// How much two questions overlap, 0...1, exactly as the duplicate rules
    /// measure it. Internal rather than private so the calibration above can
    /// be asserted directly instead of restated in a test.
    nonisolated static func questionOverlap(_ a: String, _ b: String) -> Double {
        overlap(questionKey(a), questionKey(b))
    }

    /// How much of what the question asked the answer simply hands back, and
    /// how many words it adds that the question did not already contain.
    ///
    /// Internal so the calibration below can be measured through the rule
    /// itself rather than through a copy of it that can drift.
    static func echo(question: String, answer: String) -> Echo {
        let asked = Set(significantWords(in: question)).subtracting(questionWords)
        let given = Set(significantWords(in: answer))
        guard !asked.isEmpty else { return Echo(repeated: 0, added: given.count, asked: 0) }
        return Echo(
            repeated: Double(asked.intersection(given).count) / Double(asked.count),
            added: given.subtracting(asked).count,
            asked: asked.count
        )
    }

    /// How much of the question came back, how much the answer brought of its
    /// own, and how many words the ratio was taken over.
    struct Echo {
        let repeated: Double
        let added: Int
        /// Carried because a ratio over one or two words says nothing: see
        /// `echoMinimumAsked`.
        let asked: Int
    }

    /// True when the answer hands the question back instead of answering it.
    static func isRestatement(_ echo: Echo) -> Bool {
        guard echo.repeated >= echoRepeat else { return false }
        // Nothing of its own, whatever the question's length.
        if echo.added == 0 { return true }
        return echo.asked >= echoMinimumAsked && echo.added <= echoNewWords
    }

    nonisolated private static func overlap(_ a: QuestionKey, _ b: QuestionKey) -> Double {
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
    nonisolated private static let questionWords: Set<String> = [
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

    /// An answer reduced to what the answer duplicate rule compares.
    ///
    /// `questionWords` is deliberately *not* subtracted here. Those words are
    /// how a question is asked, and an answer that contains one is using it as
    /// a word — "berapa" in an answer is content, not asking.
    nonisolated private static func answerKey(_ answer: String) -> Set<String> {
        Set(significantWords(in: answer))
    }

    /// True when this answer says what one of the others already said.
    ///
    /// Two branches, and the second is borrowed rather than invented:
    /// `FormatBalancer.options` already refuses a distractor whose words are a
    /// subset of the answer's, or the reverse, calling it "the same answer
    /// shortened or lengthened". Two *cards* in that relationship are the same
    /// card for the same reason, so the two files agree instead of each
    /// deciding separately what counts as the same phrase.
    ///
    /// Both sides must clear `duplicateAnswerMinimumWords` before either
    /// branch runs. The subset test is the reason: containment is trivially
    /// true for a one-word answer, and a note about one subject has several
    /// questions that can honestly be answered with the same single word.
    nonisolated private static func isSameAnswer(
        _ words: Set<String>, as others: [Set<String>]
    ) -> Bool {
        guard words.count >= duplicateAnswerMinimumWords else { return false }
        return others.contains { other in
            guard other.count >= duplicateAnswerMinimumWords else { return false }
            if words.isSubset(of: other) || other.isSubset(of: words) { return true }
            let union = words.union(other).count
            guard union > 0 else { return false }
            return Double(words.intersection(other).count) / Double(union)
                >= duplicateAnswerOverlap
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

    nonisolated private static func significantWords(in text: String) -> [String] {
        normalise(text)
            .split(separator: " ")
            .map(String.init)
            .filter { $0.count > 3 && !stopwords.contains($0) }
    }

    /// Both Indonesian and English: material can be either, and the answer
    /// follows the material.
    nonisolated private static let stopwords: Set<String> = [
        "yang", "untuk", "dengan", "dari", "pada", "adalah", "akan", "atau",
        "tidak", "dalam", "juga", "bisa", "saat", "karena", "lebih", "itu",
        "this", "that", "with", "from", "when", "which", "while", "they",
        "them", "their", "there", "have", "into", "than", "then", "because"
    ]

    /// Lowercased, punctuation stripped, whitespace collapsed — so "RAM."
    /// and "ram" are the same word to every rule above.
    ///
    /// Internal rather than private so `FormatBalancer` compares options the
    /// way the `repeatedOption` rule below will compare them. A second copy of
    /// this could drift, and the drift would show up as the Verifier rejecting
    /// options the app had just finished building.
    nonisolated static func normalise(_ text: String) -> String {
        let stripped = text.lowercased().map { character -> Character in
            character.isLetter || character.isNumber || character.isWhitespace ? character : " "
        }
        return String(stripped)
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
    }

    /// Answer and options with the material's own lettering removed.
    ///
    /// Study material copied out of a textbook arrives already enumerated —
    /// "A.", "b)", "3." — and the model keeps those marks, because they are
    /// part of the line it was handed. `ReviewView` then shuffles the options
    /// on the way to the screen, so the letters land out of order and a sound
    /// card reads as a broken one: D, B, A, C down the page.
    ///
    /// Answer and options are stripped together and returned together. They
    /// have to move as a pair: five places decide whether the user picked
    /// correctly with `option == card.answer`, so stripping "B. " off the
    /// options while the answer keeps its own would mark every right tap
    /// wrong — the same failure `card(from:)` below exists to prevent.
    ///
    /// Only when at least two options carry a mark. One option that happens
    /// to begin "A. " is text, not a list, and the material is allowed to
    /// start a sentence with a letter and a full stop.
    nonisolated static func unnumbered(
        answer: String, options: [String]
    ) -> (answer: String, options: [String]) {
        let marked = options.filter { enumerationMarker(of: $0) != nil }.count
        guard marked >= 2 else { return (answer, options) }
        return (unnumbered(answer), options.map(unnumbered))
    }

    nonisolated private static func unnumbered(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let marker = enumerationMarker(of: trimmed) else { return text }
        return String(trimmed.dropFirst(marker.count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The leading enumeration mark on a trimmed phrase, or nothing.
    ///
    /// A single letter or at most two digits, then a full stop or a bracket,
    /// then a space. Narrow on purpose: "A." opens a list, "AI." opens a
    /// sentence, and "3.5" is a number the material meant to say.
    nonisolated private static func enumerationMarker(of trimmed: String) -> Substring? {
        guard let mark = trimmed.firstIndex(where: { $0 == "." || $0 == ")" }) else { return nil }
        let label = trimmed[trimmed.startIndex..<mark]
        let letter = label.count == 1 && label.allSatisfy(\.isLetter)
        let number = (1...2).contains(label.count) && label.allSatisfy(\.isNumber)
        guard letter || number else { return nil }
        let after = trimmed.index(after: mark)
        guard after < trimmed.endIndex, trimmed[after].isWhitespace else { return nil }
        return trimmed[trimmed.startIndex...mark]
    }

    /// Stores what was checked, not what arrived.
    ///
    /// The options used to be stored exactly as the model wrote them while the
    /// question, answer and explanation were trimmed, and `reject` above
    /// compared them *normalised* — so an answer of "Empat" beside an option
    /// of "Empat." or " empat" passed every rule here and was stored as two
    /// strings that only look alike.
    ///
    /// That is not a tidiness problem. Five places decide whether the user
    /// picked correctly with `option == card.answer`, plain string equality:
    /// `ReviewView` twice, its marker, its answer path, and the notification.
    /// A card like that marks the right answer wrong and drops itself to box
    /// one. The DEBUG invariant is what finally said so, on a device.
    ///
    /// So the option that *is* the answer is stored as the answer, character
    /// for character. The answer keeps its own wording rather than the
    /// option's, because it is also what the notification, the widget snapshot
    /// and the review feedback show. `repeatedOption` above has already
    /// refused two options that normalise alike, so exactly one can match.
    private static func card(from generated: GeneratedCard) -> Card {
        // The material's own lettering comes off before anything is
        // compared, so the answer and the option carrying it lose it
        // together and the equality below still finds its match.
        let plain = unnumbered(
            answer: generated.answer.trimmingCharacters(in: .whitespacesAndNewlines),
            options: generated.options
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )
        let answer = plain.answer
        let options = generated.format == .multipleChoice
            ? plain.options.map { normalise($0) == normalise(answer) ? answer : $0 }
            : []

        return Card(
            format: generated.format.cardFormat,
            state: .active,
            instructionsVersion: AgentInstructions.version(of: "capture"),
            question: generated.question.trimmingCharacters(in: .whitespacesAndNewlines),
            answer: answer,
            explanation: generated.explanation.trimmingCharacters(in: .whitespacesAndNewlines),
            options: options,
            leitnerBox: LeitnerScheduler.firstBox,
            nextReviewAt: LeitnerScheduler.nextReviewDate(forBox: LeitnerScheduler.firstBox)
        )
    }
}
