//
//  StuckCardTests.swift
//  littlebrainTests
//

import Testing
import Foundation
import SwiftData
@testable import littlebrain

/// A card answered wrong over and over needs a way out that is not deleting
/// it (15E.5).
@MainActor
struct StuckCardTests {

    @Test func snoozingHidesTheCardAndPushesItAWeekOut() throws {
        let context = try makeContext()
        let card = makeCard(in: context, topic: "concurrency")
        let before = Date()

        ReviewService.snooze(card, context: context)

        #expect(card.state == .snoozed)
        let next = try #require(card.nextReviewAt)
        #expect(next > before)
        #expect(!LeitnerScheduler.isDue(next))
    }

    @Test func aSnoozedCardComesBackOnceItsWeekIsUp() throws {
        let context = try makeContext()
        let card = makeCard(in: context, topic: "concurrency")
        ReviewService.snooze(card, context: context)

        // Its week has passed.
        card.nextReviewAt = Date().addingTimeInterval(-60)
        ReviewService.wakeSnoozedCards(context: context)

        #expect(card.state == .active)
    }

    @Test func aSnoozedCardStaysHiddenUntilThen() throws {
        let context = try makeContext()
        let card = makeCard(in: context, topic: "concurrency")
        ReviewService.snooze(card, context: context)

        ReviewService.wakeSnoozedCards(context: context)

        #expect(card.state == .snoozed)
    }

    @Test func snoozingATopicTakesTheWholeGroupButNotTheRest() throws {
        let context = try makeContext()
        let swiftData = makeCard(in: context, topic: "swiftdata")
        let concurrencyA = makeCard(in: context, topic: "concurrency")
        let concurrencyB = makeCard(in: context, topic: "concurrency")

        ReviewService.snoozeTopic(of: concurrencyA, context: context)

        #expect(concurrencyA.state == .snoozed)
        #expect(concurrencyB.state == .snoozed)
        #expect(swiftData.state == .active)
    }

    /// A rejected card is a quality signal, not a hidden one: it never comes
    /// back, and waking snoozed cards must not resurrect it.
    @Test func aRejectedCardNeverReturns() throws {
        let context = try makeContext()
        let card = makeCard(in: context, topic: "concurrency")

        ReviewService.reject(card, context: context)
        ReviewService.wakeSnoozedCards(context: context)

        #expect(card.state == .rejected)
        #expect(card.nextReviewAt == nil)
    }

    // MARK: - Helpers

    private func makeContext() throws -> ModelContext {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: configuration))
    }

    private func makeCard(in context: ModelContext, topic: String) -> Card {
        let note = Note(sourceType: .text, rawText: "Materi uji.", summary: "Catatan uji", tags: [topic])
        let card = Card(
            format: .flashcard,
            state: .active,
            question: "Pertanyaan uji",
            answer: "Jawaban uji",
            nextReviewAt: LeitnerScheduler.firstReviewDate()
        )
        context.insert(note)
        context.insert(card)
        card.note = note
        return card
    }
}
