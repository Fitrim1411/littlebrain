//
//  VerifierTests.swift
//  meboostTests
//

import Testing
import Foundation
@testable import meboost

/// The guard that stands outside the model (17). These are the tests that
/// decide whether invented cards reach the user.
@Suite("Verifier")
@MainActor
struct VerifierTests {

    private let source = """
        RAM holds data temporarily while an app runs, and its contents vanish when \
        the device is switched off. Storage keeps data permanently, even after the \
        device powers down. Adding RAM lets a device run more apps at once.
        """

    private func card(
        _ question: String = "What happens to RAM when the device is switched off?",
        answer: String = "Its contents vanish",
        format: GeneratedCardFormat = .flashcard,
        options: [String] = [],
        explanation: String = "RAM only holds data while there is power."
    ) -> GeneratedCard {
        GeneratedCard(
            format: format,
            question: question,
            answer: answer,
            explanation: explanation,
            options: options
        )
    }

    // MARK: - The anchor language (17.1)

    /// The bug that made the app look monolingual, kept as a test.
    ///
    /// The cards are written in the user's language; the material the model
    /// read is the English translation. Rule 1 matches words, and words do not
    /// survive translation — so every correct Indonesian card was thrown away
    /// as unsupported, and the only ones that got through were the ones the
    /// model happened to write in English. From the outside it looked like the
    /// model ignoring the language instruction. It was the guard, not the model.
    ///
    /// These two tests are the before and after. Neither needs the model or a
    /// language pack, so the guarantee holds on any machine.
    private var indonesianCard: GeneratedCard {
        card(
            "Apa yang terjadi pada isi RAM saat perangkat dimatikan?",
            answer: "Isinya hilang saat perangkat dimatikan.",
            explanation: "RAM hanya menyimpan data selama ada daya."
        )
    }

    /// The same material, translated back the way the app now does it.
    private var bilingualSource: String {
        source + """

        RAM menyimpan data sementara saat aplikasi berjalan, dan isinya hilang \
        saat perangkat dimatikan. Penyimpanan menyimpan data secara permanen, \
        bahkan setelah perangkat dimatikan.
        """
    }

    @Test func anIndonesianCardIsRejectedByAnEnglishOnlyAnchor() {
        let kept = Verifier.accept([indonesianCard], sourceText: source, existing: [])
        #expect(kept.isEmpty, "Kalau ini lolos, bug-nya sudah berubah bentuk")
    }

    @Test func anIndonesianCardSurvivesWhenTheMaterialIsThereInItsOwnLanguage() {
        let kept = Verifier.accept([indonesianCard], sourceText: bilingualSource, existing: [])
        #expect(kept.count == 1, "Kartu Indonesia yang benar harus lolos")
    }

    /// The fix must not have bought its permissiveness by lowering the guard:
    /// an invented Indonesian card still has to be rejected.
    @Test func anInventedIndonesianCardIsStillRejected() {
        let invented = card(
            "Siapa yang merancang protokol DNS?",
            answer: "Paul Mockapetris pada tahun seribu sembilan ratus delapan puluh tiga.",
            explanation: "Bagian dari sejarah internet."
        )
        #expect(Verifier.accept([invented], sourceText: bilingualSource, existing: []).isEmpty)
    }

    // MARK: - Rule 1: grounding

    @Test func aGroundedAnswerIsKept() {
        let kept = Verifier.accept([card()], sourceText: source, existing: [])
        #expect(kept.count == 1)
    }

    /// The measured failure this whole class exists for: given one word, the
    /// model produced fluent, plausible, entirely invented material (17.2).
    @Test func aninventedAnswerIsThrownAway() {
        let invented = card(
            "What does a router use to choose a path?",
            answer: "It uses IP addresses and DNS to pick the best route"
        )
        let kept = Verifier.accept([invented], sourceText: source, existing: [])
        #expect(kept.isEmpty, "Jawaban yang tidak ada di materi harus dibuang")
    }

    /// Grounding must not demand a literal copy. The model rewrites in its own
    /// words, and rejecting that would throw away correct cards.
    @Test func aRephrasedAnswerStillCounts() {
        let rephrased = card(answer: "The contents vanish once the device is switched off")
        let kept = Verifier.accept([rephrased], sourceText: source, existing: [])
        #expect(kept.count == 1, "Parafrase yang setia harus lolos")
    }

    // MARK: - Shape

    @Test func anEmptyQuestionOrAnswerIsRejected() {
        let empty = [card("", answer: "Its contents vanish"), card(answer: "   ")]
        #expect(Verifier.accept(empty, sourceText: source, existing: []).isEmpty)
    }

    /// A card that will not fit a notification banner is not usable (17).
    @Test func anOverlongQuestionIsRejected() {
        let long = card(String(repeating: "Why does RAM lose its contents? ", count: 8))
        #expect(Verifier.accept([long], sourceText: source, existing: []).isEmpty)
    }

    @Test func multipleChoiceNeedsAtLeastThreeOptions() {
        let thin = card(
            format: .multipleChoice,
            options: ["Its contents vanish", "They are kept"]
        )
        #expect(Verifier.accept([thin], sourceText: source, existing: []).isEmpty)
    }

    /// Exactly one correct answer, and the UI finds it by matching text — so
    /// the answer has to actually be among the options.
    @Test func multipleChoiceMustContainItsOwnAnswer() {
        let mismatched = card(
            format: .multipleChoice,
            options: ["They are kept", "They move to storage", "They are compressed"]
        )
        #expect(Verifier.accept([mismatched], sourceText: source, existing: []).isEmpty)
    }

    @Test func aValidMultipleChoiceCardIsKeptWithItsOptions() {
        let good = card(
            format: .multipleChoice,
            options: ["Its contents vanish", "They are kept", "They move to storage"]
        )
        let kept = Verifier.accept([good], sourceText: source, existing: [])
        #expect(kept.count == 1)
        #expect(kept.first?.options.count == 3)
    }

    /// Flashcards must not carry options, or the UI would render them as a
    /// multiple choice with no wrong answers.
    @Test func aFlashcardKeepsNoOptions() {
        let stray = card(options: ["Its contents vanish", "Something else"])
        let kept = Verifier.accept([stray], sourceText: source, existing: [])
        #expect(kept.first?.options.isEmpty == true)
    }

    // MARK: - Duplicates and limits

    @Test func aDuplicateOfAnExistingCardIsRejected() {
        let existing = Card(
            format: .flashcard,
            question: "What happens to RAM when the device is switched off?",
            answer: "Its contents vanish"
        )
        let kept = Verifier.accept([card()], sourceText: source, existing: [existing])
        #expect(kept.isEmpty)
    }

    /// Punctuation and case must not let a duplicate through.
    @Test func duplicateDetectionIgnoresPunctuationAndCase() {
        let existing = Card(
            format: .flashcard,
            question: "what happens to ram when the device is switched off",
            answer: "Its contents vanish"
        )
        let kept = Verifier.accept([card()], sourceText: source, existing: [existing])
        #expect(kept.isEmpty)
    }

    @Test func twoIdenticalCardsInOneBatchYieldOne() {
        let kept = Verifier.accept([card(), card()], sourceText: source, existing: [])
        #expect(kept.count == 1)
    }

    @Test func noMoreThanFiveCardsSurvive() {
        let many = (0..<9).map {
            card("Question number \($0) about what happens to RAM?", answer: "Its contents vanish")
        }
        let kept = Verifier.accept(many, sourceText: source, existing: [])
        #expect(kept.count == Verifier.maximumCardsPerNote)
    }

    // MARK: - Shape of what comes out

    /// Cards enter box 1 with a due date, so a saved note is reviewable
    /// immediately rather than sitting inert (6).
    @Test func keptCardsStartInBoxOneAndAreScheduled() {
        let kept = Verifier.accept([card()], sourceText: source, existing: [])
        let first = kept.first
        #expect(first?.leitnerBox == LeitnerScheduler.firstBox)
        #expect(first?.nextReviewAt != nil)
        #expect(first?.state == .active)
    }

    /// Which instructions produced a card, for tracing quality changes (15H.4).
    @Test func keptCardsRecordTheirInstructionsVersion() {
        let kept = Verifier.accept([card()], sourceText: source, existing: [])
        #expect(kept.first?.instructionsVersion.isEmpty == false)
    }

    @Test func anEmptyBatchIsFineAndYieldsNothing() {
        #expect(Verifier.accept([], sourceText: source, existing: []).isEmpty)
    }

    /// If every card is thrown away, the note is kept and the user is offered
    /// manual cards — never a dead end (20).
    @Test func everythingCanBeRejectedWithoutCrashing() {
        let junk = (0..<3).map { card("Invented question \($0)?", answer: "Something never mentioned anywhere") }
        #expect(Verifier.accept(junk, sourceText: source, existing: []).isEmpty)
    }
}
