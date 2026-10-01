//
//  CardRepairTests.swift
//  littlebrainTests
//

import Testing
import Foundation
import SwiftData
@testable import littlebrain

/// A multiple choice card whose answer is not literally one of its options.
///
/// Found on a device: the app died inside `ReviewService.record` with
/// "multiple choice answer must appear exactly once in options". The crash was
/// the least of it — five places decide correctness with `option ==
/// card.answer`, so such a card marks the right tap wrong and drops itself to
/// box one, silently, on every surface.
@MainActor
@Suite("Membetulkan opsi pilihan ganda")
struct CardRepairTests {

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        return ModelContext(container)
    }

    @discardableResult
    private func insert(
        _ context: ModelContext,
        answer: String,
        options: [String],
        format: CardFormat = .multipleChoice
    ) -> Card {
        let note = Note(sourceType: .text, rawText: "materi", summary: "materi")
        let card = Card(
            format: format,
            state: .active,
            question: "Berapa komponen utamanya?",
            answer: answer,
            options: options,
            nextReviewAt: Date()
        )
        context.insert(note)
        card.note = note
        return card
    }

    // MARK: - Kartu tanpa induk catatan

    private let day: TimeInterval = 24 * 60 * 60

    @discardableResult
    private func insertOrphan(_ context: ModelContext) -> Card {
        let orphan = Card(
            format: .flashcard, state: .active,
            question: "Apa fungsi utama kernel?",
            answer: "Mengelola CPU dan RAM",
            nextReviewAt: Date()
        )
        context.insert(orphan)
        return orphan
    }

    /// Found on a device: two queued answers arrived for cards whose note was
    /// gone. Such a card can never be reached again, so it goes — but only a
    /// week after it was first seen, because under iCloud a card can arrive
    /// before its note (15J.5).
    @Test func acardWithNoNoteIsRemovedAfterAWeek() throws {
        let defaults = try #require(UserDefaults(suiteName: #function))
        defer { defaults.removePersistentDomain(forName: #function) }
        let context = try makeContext()
        insertOrphan(context)
        try context.save()
        let seen = Date()

        #expect(CardRepair.removeOrphans(context: context, now: seen, defaults: defaults) == 0)
        #expect(CardRepair.removeOrphans(context: context, now: seen + 6 * day, defaults: defaults) == 0)
        #expect(CardRepair.removeOrphans(context: context, now: seen + 7 * day, defaults: defaults) == 1)
        #expect(try context.fetch(FetchDescriptor<Card>()).isEmpty)
    }

    /// The sync case itself: the note turns up late, and the card has to
    /// survive the wait. Deleting it would delete it on every device.
    @Test func acardWhoseNoteArrivesLateIsKept() throws {
        let defaults = try #require(UserDefaults(suiteName: #function))
        defer { defaults.removePersistentDomain(forName: #function) }
        let context = try makeContext()
        let card = insertOrphan(context)
        try context.save()
        let seen = Date()
        CardRepair.removeOrphans(context: context, now: seen, defaults: defaults)

        let note = Note(sourceType: .text, rawText: "Kernel mengelola CPU dan RAM.")
        context.insert(note)
        card.note = note
        try context.save()

        #expect(CardRepair.removeOrphans(context: context, now: seen + 8 * day, defaults: defaults) == 0)
        #expect(try context.fetch(FetchDescriptor<Card>()).count == 1)
    }

    @Test func acardWithANoteIsKept() throws {
        let defaults = try #require(UserDefaults(suiteName: #function))
        defer { defaults.removePersistentDomain(forName: #function) }
        let context = try makeContext()
        insert(context, answer: "Empat", options: ["Empat", "Tiga", "Lima"])
        try context.save()

        #expect(CardRepair.removeOrphans(context: context, defaults: defaults) == 0)
        #expect(try context.fetch(FetchDescriptor<Card>()).count == 1)
    }

    /// Its history outlives it, the same way a deleted note keeps its logs
    /// (15D.6). Losing the card must not lose what the agent knows about it.
    @Test func theHistoryOfARemovedOrphanSurvivesIt() throws {
        let defaults = try #require(UserDefaults(suiteName: #function))
        defer { defaults.removePersistentDomain(forName: #function) }
        let context = try makeContext()
        let orphan = insertOrphan(context)
        let log = ReviewLog(
            cardID: orphan.id, reviewedAt: Date(), result: .forgot,
            surface: .notification, isScheduled: true, topic: "perangkat", card: orphan
        )
        context.insert(log)
        try context.save()
        let seen = Date()

        CardRepair.removeOrphans(context: context, now: seen, defaults: defaults)
        #expect(CardRepair.removeOrphans(context: context, now: seen + 7 * day, defaults: defaults) == 1)

        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).count == 1)
    }

    /// The moment before the sweep has run: an answer queued for an orphan
    /// must be dropped, not recorded. In DEBUG, recording it traps.
    @Test func answeringAnOrphanIsRefusedRatherThanRecorded() throws {
        let context = try makeContext()
        let orphan = Card(
            format: .flashcard, state: .active,
            question: "Apa fungsi utama kernel?",
            answer: "Mengelola CPU dan RAM",
            nextReviewAt: Date()
        )
        context.insert(orphan)
        try context.save()

        let outcome = ReviewService.recordAnswer(
            cardID: orphan.id, result: .remembered, surface: .notification,
            isScheduled: true, context: context
        )

        #expect(outcome == .unknownCard)
        // And nothing was logged against a card no screen can show.
        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).isEmpty)
    }

    // MARK: - Kartu yang tertinggal menunggu

    /// The approval gate existed for a few hours and then came out. Every
    /// screen filters on `.active`, so a card left `pending` exists, is
    /// counted nowhere, and can never be reviewed — and taking the gate out
    /// took the only button that could have freed it.
    @Test func acardLeftWaitingByTheRemovedGateIsLetIn() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: ["Empat", "Tiga", "Lima"])
        card.state = .pending
        card.nextReviewAt = nil

        #expect(CardRepair.activateWaitingCards(context: context) == 1)
        #expect(card.state == .active)
        // An active card without a date breaks its own invariant.
        #expect(card.nextReviewAt != nil)
    }

    @Test func cardsAlreadyInTheDeckAreNotDisturbed() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: ["Empat", "Tiga", "Lima"])
        let due = card.nextReviewAt

        #expect(CardRepair.activateWaitingCards(context: context) == 0)
        #expect(card.nextReviewAt == due)
    }

    /// Both repairs in one pass, which is how the app calls them: a card that
    /// was waiting *and* has options that only look right must come out of it
    /// answerable.
    @Test func runFixesACardThatIsBothWaitingAndBroken() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: ["Empat.", "Tiga", "Lima"])
        card.state = .pending

        CardRepair.run(context: context)

        #expect(card.state == .active)
        #expect(card.options.filter { $0 == card.answer }.count == 1)
    }

    /// The exact shape that crashed: same word, different punctuation.
    @Test func anOptionThatOnlyLooksLikeTheAnswerIsMadeIntoIt() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: ["Empat.", "Tiga", "Lima"])

        let result = CardRepair.alignOptions(context: context)

        #expect(result == (aligned: 1, demoted: 0))
        #expect(card.options.filter { $0 == card.answer }.count == 1)
        #expect(card.format == .multipleChoice)
        // The others are left exactly as they were.
        #expect(card.options.contains("Tiga"))
        #expect(card.options.contains("Lima"))
    }

    @Test func leadingSpaceIsTheSameFailure() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: [" Empat ", "Tiga", "Lima"])

        CardRepair.alignOptions(context: context)

        #expect(card.options.filter { $0 == card.answer }.count == 1)
    }

    @Test func differentCaseIsToo() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Bandwidth", options: ["bandwidth", "Latency", "Throughput"])

        CardRepair.alignOptions(context: context)

        #expect(card.options.filter { $0 == card.answer }.count == 1)
    }

    /// No option matches at all, so no tap on this card could ever be right.
    /// It keeps its question and answer and becomes what it should have been.
    @Test func aCardNoTapCouldEverGetRightBecomesAFlashcard() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: ["Tiga", "Lima", "Enam"])

        let result = CardRepair.alignOptions(context: context)

        #expect(result == (aligned: 0, demoted: 1))
        #expect(card.format == .flashcard)
        #expect(card.options.isEmpty)
        #expect(card.answer == "Empat", "jawabannya ikut hilang")
        #expect(card.question == "Berapa komponen utamanya?")
    }

    /// Trimming can leave too few to choose between.
    @Test func tooFewOptionsAfterTrimmingBecomesAFlashcardToo() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: ["Empat", "   ", ""])

        let result = CardRepair.alignOptions(context: context)

        #expect(result == (aligned: 0, demoted: 1))
        #expect(card.format == .flashcard)
    }

    /// The common case, and the one that must cost nothing: this runs on every
    /// foreground, so a sound store has to come back untouched.
    @Test func asoundCardIsLeftAlone() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: ["Empat", "Tiga", "Lima"])
        let before = card.options

        let result = CardRepair.alignOptions(context: context)

        #expect(result == (aligned: 0, demoted: 0))
        #expect(card.options == before)
    }

    @Test func flashcardsAreNotTouched() throws {
        let context = try makeContext()
        let card = insert(context, answer: "gelombang radio", options: [], format: .flashcard)

        let result = CardRepair.alignOptions(context: context)

        #expect(result == (aligned: 0, demoted: 0))
        #expect(card.format == .flashcard)
    }

    /// Running twice must not undo the first run or count the same card again.
    @Test func repairingTwiceChangesNothingTheSecondTime() throws {
        let context = try makeContext()
        insert(context, answer: "Empat", options: ["Empat.", "Tiga", "Lima"])

        #expect(CardRepair.alignOptions(context: context) == (aligned: 1, demoted: 0))
        #expect(CardRepair.alignOptions(context: context) == (aligned: 0, demoted: 0))
    }

    /// What the whole thing is for: after repair, the card satisfies the
    /// invariant that took the app down.
    @Test func theRepairedCardPassesTheInvariantThatCrashed() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: ["Empat.", "Tiga", "Lima"])

        CardRepair.alignOptions(context: context)

        #expect(card.options.count >= Verifier.minimumOptions)
        #expect(card.options.filter { $0 == card.answer }.count == 1)
    }

    /// The crash itself, reproduced as far as a test can take it.
    ///
    /// It came through `ReviewService.recordAnswer`, which asserts the
    /// invariants on the card it just moved. In DEBUG that assertion is a
    /// trap, so if the repair did not do its job this test does not fail —
    /// it takes the whole run down, which is the loudest possible way of
    /// saying the card is still broken.
    @Test func answeringTheRepairedCardNoLongerTrapsOnTheInvariant() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: ["Empat.", "Tiga", "Lima"])
        try context.save()

        CardRepair.alignOptions(context: context)

        let outcome = ReviewService.recordAnswer(
            cardID: card.id, result: .remembered, surface: .widget,
            isScheduled: false, context: context
        )

        #expect(outcome != nil)
        #expect(card.options.filter { $0 == card.answer }.count == 1)
    }

    /// And the one a person cannot see: a card whose options cannot be saved
    /// must not stay a multiple choice, because answering it would trap on the
    /// same invariant for the opposite reason.
    @Test func answeringADemotedCardIsSafeToo() throws {
        let context = try makeContext()
        let card = insert(context, answer: "Empat", options: ["Tiga", "Lima", "Enam"])
        try context.save()

        CardRepair.alignOptions(context: context)

        let outcome = ReviewService.recordAnswer(
            cardID: card.id, result: .forgot, surface: .notification,
            isScheduled: false, context: context
        )

        #expect(outcome != nil)
        #expect(card.format == .flashcard)
    }
}

/// Cards made before today's format share.
///
/// `FormatBalancer` runs inside capture and nowhere else, so a deck built by
/// yesterday's share keeps yesterday's share forever. That is what a user sees
/// when they say the reviews are still all flashcards after the share moved.
@MainActor
@Suite("Kartu lama ikut dihitung ulang")
struct RebalanceUntouchedTests {

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        return ModelContext(container)
    }

    /// Three flashcards whose answers are near enough in length to sit in one
    /// picker — the shape `FormatBalancer` can actually build from.
    @discardableResult
    private func makeNote(_ context: ModelContext) -> Note {
        let note = Note(sourceType: .text, rawText: "materi jaringan", summary: "jaringan")
        context.insert(note)
        let written = [
            ("Apa yang membawa sinyal di jaringan kabel?", "kabel tembaga"),
            ("Apa yang dipakai jaringan nirkabel?", "gelombang radio"),
            ("Apa yang membawa cahaya sebagai data?", "serat optik")
        ]
        for (question, answer) in written {
            let card = Card(
                format: .flashcard, state: .active,
                question: question, answer: answer, nextReviewAt: Date()
            )
            context.insert(card)
            card.note = note
        }
        return note
    }

    @Test func anOldFlashcardNobodyHasSeenBecomesAPicker() throws {
        let context = try makeContext()
        let note = makeNote(context)

        let changed = CardRepair.rebalanceUntouched(context: context)

        #expect(changed == 3)
        #expect(note.cards.allSatisfy { $0.format == .multipleChoice })
        #expect(note.cards.allSatisfy { $0.options.count >= Verifier.minimumOptions })
    }

    /// The line this draws is the same one `balance(_:existing:)` draws, and
    /// for the same reason: a card someone is midway through learning changes
    /// into a different card, not a rebalanced one.
    @Test func aCardTheUserHasAlreadyAnsweredKeepsItsFormat() throws {
        let context = try makeContext()
        let note = makeNote(context)
        guard let answered = note.cards.first else { return }
        let log = ReviewLog(
            cardID: answered.id, result: .remembered,
            surface: .inApp, isScheduled: true, card: answered
        )
        context.insert(log)

        let changed = CardRepair.rebalanceUntouched(context: context)

        #expect(changed == 2)
        #expect(answered.format == .flashcard)
        #expect(answered.options.isEmpty)
    }

    /// Runs on every foreground beside the other repairs, so a second pass has
    /// to be free.
    @Test func aSecondPassWritesNothing() throws {
        let context = try makeContext()
        makeNote(context)

        #expect(CardRepair.rebalanceUntouched(context: context) == 3)
        #expect(CardRepair.rebalanceUntouched(context: context) == 0)
    }

    /// Two cards cannot make three options, and the balancer says so rather
    /// than building a picker with two.
    @Test func aNoteOfTwoCardsIsLeftAlone() throws {
        let context = try makeContext()
        let note = Note(sourceType: .text, rawText: "materi", summary: "materi")
        context.insert(note)
        for (question, answer) in [
            ("Apa yang membawa sinyal di jaringan kabel?", "kabel tembaga"),
            ("Apa yang dipakai jaringan nirkabel?", "gelombang radio")
        ] {
            let card = Card(
                format: .flashcard, state: .active,
                question: question, answer: answer, nextReviewAt: Date()
            )
            context.insert(card)
            card.note = note
        }

        #expect(CardRepair.rebalanceUntouched(context: context) == 0)
        #expect(note.cards.allSatisfy { $0.format == .flashcard })
    }

    // MARK: - Picker yang opsinya timpang

    /// A picker already in the store, with the options the old rule wrote.
    @discardableResult
    private func unevenPicker(_ context: ModelContext) -> Card {
        let note = Note(sourceType: .text, rawText: "materi", summary: "materi")
        context.insert(note)
        let answer = "dengan membuat keputusan yang dapat dipahami oleh pengguna itu"
        let card = Card(
            format: .multipleChoice, state: .active,
            question: "Bagaimana caranya?", answer: answer,
            options: [
                answer,
                "memperkuat produktivitas manusia",
                "pendekatan dalam pengembangan kecerdasan buatan yang menempatkan "
                    + "kebutuhan nilai dan keselamatan manusia sebagai pusat dari "
                    + "perancangan teknologi itu"
            ],
            nextReviewAt: Date()
        )
        context.insert(card)
        card.note = note
        return card
    }

    /// Screenshotted on a device: five words, ten words and seventeen words
    /// in one picker, written by the version that compared each candidate to
    /// the answer alone. No later rule reached a card already in the store.
    @Test func apickerWhoseOptionsAreUnevenGoesBackToFlashcard() throws {
        let context = try makeContext()
        let card = unevenPicker(context)

        #expect(CardRepair.demoteUnevenChoices(context: context) == 1)
        #expect(card.format == .flashcard)
        #expect(card.options.isEmpty)
    }

    @Test func apickerWhoseOptionsAreEvenIsLeftAlone() throws {
        let context = try makeContext()
        let note = makeNote(context)
        CardRepair.rebalanceUntouched(context: context)
        let before = note.cards.map(\.options)

        #expect(CardRepair.demoteUnevenChoices(context: context) == 0)
        #expect(note.cards.allSatisfy { $0.format == .multipleChoice })
        #expect(note.cards.map(\.options) == before)
    }

    /// The same line `rebalanceUntouched` draws, for the same reason.
    @Test func anUnevenPickerAlreadyReviewedKeepsItsFormat() throws {
        let context = try makeContext()
        let card = unevenPicker(context)
        let log = ReviewLog(
            cardID: card.id, result: .remembered,
            surface: .inApp, isScheduled: true, card: card
        )
        context.insert(log)

        #expect(CardRepair.demoteUnevenChoices(context: context) == 0)
        #expect(card.format == .multipleChoice)
    }

    /// Runs on every foreground, so a second pass has to be free — and the
    /// demoted card must not bounce back into the same uneven picker.
    @Test func demotingTwiceWritesNothingTheSecondTime() throws {
        let context = try makeContext()
        unevenPicker(context)

        #expect(CardRepair.demoteUnevenChoices(context: context) == 1)
        CardRepair.rebalanceUntouched(context: context)
        #expect(CardRepair.demoteUnevenChoices(context: context) == 0)
    }
}
