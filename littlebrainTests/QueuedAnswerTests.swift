//
//  QueuedAnswerTests.swift
//  littlebrainTests
//

import Testing
import Foundation
import SwiftData
@testable import littlebrain

/// The gap between showing a card outside the app and applying its answer
/// inside it (3E).
///
/// Everything here is about time passing in between. The widget and the
/// banner both hold a card that was due when they were written, and the
/// answer only reaches SwiftData at the next launch — by which point the user
/// may have snoozed that card, rejected it, or deleted the whole note.
@MainActor
@Suite("Jawaban dari antrean")
struct QueuedAnswerTests {

    @Test func aSnoozedCardKeepsItsWeekWhenAQueuedAnswerArrives() throws {
        let context = try makeContext()
        let card = makeCard(in: context)
        ReviewService.snooze(card, context: context)
        let snoozedUntil = try #require(card.nextReviewAt)

        // Answered on the widget, which was still showing it.
        let outcome = ReviewService.recordAnswer(
            cardID: card.id, result: .remembered, surface: .widget,
            isScheduled: true, context: context
        )

        #expect(outcome == .recorded)
        #expect(card.state == .snoozed)
        #expect(card.nextReviewAt == snoozedUntil, "snooze-nya dipangkas oleh jawaban antrean")
        #expect(card.leitnerBox == 1, "kotak kartu tidur ikut naik")
    }

    @Test func aRejectedCardNeverGetsAReviewDateBack() throws {
        let context = try makeContext()
        let card = makeCard(in: context)
        ReviewService.reject(card, context: context)

        ReviewService.recordAnswer(
            cardID: card.id, result: .remembered, surface: .notification,
            isScheduled: true, context: context
        )

        #expect(card.state == .rejected)
        #expect(card.nextReviewAt == nil, "kartu yang dibuang dijadwalkan ulang")
    }

    /// The answer still happened, and the history is what the agent reasons
    /// over — dropping it would quietly rewrite what the user did.
    @Test func theAnswerIsStillRecordedEvenWhenNothingIsRescheduled() throws {
        let context = try makeContext()
        let card = makeCard(in: context)
        ReviewService.snooze(card, context: context)

        ReviewService.recordAnswer(
            cardID: card.id, result: .forgot, surface: .widget,
            isScheduled: true, context: context
        )

        let logs = try context.fetch(FetchDescriptor<ReviewLog>())
        #expect(logs.count == 1)
        #expect(logs.first?.result == .forgot)
    }

    /// An active card is untouched by all of the above.
    @Test func anActiveCardStillMovesNormally() throws {
        let context = try makeContext()
        let card = makeCard(in: context)

        ReviewService.recordAnswer(
            cardID: card.id, result: .remembered, surface: .widget,
            isScheduled: true, context: context
        )

        #expect(card.leitnerBox == 2)
        #expect(!LeitnerScheduler.isDue(card.nextReviewAt))
    }

    private func makeContext() throws -> ModelContext {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: configuration))
    }

    private func makeCard(in context: ModelContext) -> Card {
        let note = Note(sourceType: .text, rawText: "Materi uji.", summary: "Catatan uji", tags: ["uji"])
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
