//
//  AnswerQueueTests.swift
//  littlebrainTests
//

import Testing
import Foundation
import SwiftData
@testable import littlebrain

/// The half of stage 8 that does not need a device, a banner, or a long
/// press. Everything the extension will do reduces to "append one entry",
/// and everything after that is checked here.
@MainActor
@Suite(.serialized)
struct AnswerQueueTests {

    init() { AnswerQueue.removeAll() }

    @Test func anEntrySurvivesTheRoundTrip() {
        let answer = PendingAnswer(cardID: UUID(), result: .forgot, surface: .notification)
        AnswerQueue.enqueue(answer)

        let stored = AnswerQueue.all()
        #expect(stored.count == 1)
        #expect(stored.first?.cardID == answer.cardID)
        #expect(stored.first?.result == .forgot)
        #expect(stored.first?.surface == .notification)

        AnswerQueue.remove(id: answer.id)
        #expect(AnswerQueue.all().isEmpty)
    }

    @Test func drainingMovesTheBoxAndEmptiesTheQueue() throws {
        let context = try makeContext()
        let card = makeCard(in: context)
        AnswerQueue.enqueue(PendingAnswer(cardID: card.id, result: .remembered, surface: .notification))

        AnswerImporter.drain(context: context)

        #expect(card.leitnerBox == 2)
        #expect(AnswerQueue.all().isEmpty)

        let logs = try context.fetch(FetchDescriptor<ReviewLog>())
        #expect(logs.count == 1)
        #expect(logs.first?.surface == .notification)
    }

    @Test func theAnswerKeepsTheMomentItWasGiven() throws {
        let context = try makeContext()
        let card = makeCard(in: context)
        // Answered in the banner an hour before the app was next opened (3E).
        let answeredAt = Date().addingTimeInterval(-3600)
        AnswerQueue.enqueue(
            PendingAnswer(cardID: card.id, result: .remembered, answeredAt: answeredAt, surface: .notification)
        )

        AnswerImporter.drain(context: context)

        let log = try #require(try context.fetch(FetchDescriptor<ReviewLog>()).first)
        #expect(abs(log.reviewedAt.timeIntervalSince(answeredAt)) < 1)
    }

    @Test func severalAnswersAreAllApplied() throws {
        let context = try makeContext()
        let cards = (0..<5).map { _ in makeCard(in: context) }
        for card in cards {
            AnswerQueue.enqueue(PendingAnswer(cardID: card.id, result: .remembered, surface: .notification))
        }

        AnswerImporter.drain(context: context)

        #expect(cards.allSatisfy { $0.leitnerBox == 2 })
        #expect(AnswerQueue.all().isEmpty)
    }

    /// A card deleted between answering and opening the app must not wedge
    /// the queue shut for every answer behind it.
    @Test func anAnswerForADeletedCardIsDroppedNotRetried() throws {
        let context = try makeContext()
        let card = makeCard(in: context)
        AnswerQueue.enqueue(PendingAnswer(cardID: UUID(), result: .remembered, surface: .notification))
        AnswerQueue.enqueue(PendingAnswer(cardID: card.id, result: .remembered, surface: .notification))

        AnswerImporter.drain(context: context)

        #expect(AnswerQueue.all().isEmpty)
        #expect(card.leitnerBox == 2)
    }

    @Test func drainingAnEmptyQueueDoesNothing() throws {
        let context = try makeContext()
        AnswerImporter.drain(context: context)
        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).isEmpty)
    }

    /// A banner left in Notification Center reopens at its first card, so the
    /// same card can be answered twice before the app ever catches up. Two
    /// entries would move the box twice inside one due cycle.
    @Test func answeringOneCardTwiceLeavesOneEntry() {
        let cardID = UUID()
        AnswerQueue.enqueue(PendingAnswer(cardID: cardID, result: .remembered, surface: .notification))
        AnswerQueue.enqueue(PendingAnswer(cardID: cardID, result: .forgot, surface: .notification))

        let stored = AnswerQueue.all()
        #expect(stored.count == 1)
        #expect(stored.first?.result == .forgot, "jawaban terakhir yang harus menang")
    }

    @Test func theBoxMovesOnceWhenTheSameCardIsAnsweredTwice() throws {
        let context = try makeContext()
        let card = makeCard(in: context)
        AnswerQueue.enqueue(PendingAnswer(cardID: card.id, result: .remembered, surface: .notification))
        AnswerQueue.enqueue(PendingAnswer(cardID: card.id, result: .remembered, surface: .notification))

        AnswerImporter.drain(context: context)

        #expect(card.leitnerBox == 2, "kotak naik dua kali untuk satu siklus")
        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).count == 1)
    }

    /// The guard against the fix above being too eager: dedup is per card, so
    /// two different cards answered in the same banner both survive.
    @Test func twoDifferentCardsAreBothKept() {
        AnswerQueue.enqueue(PendingAnswer(cardID: UUID(), result: .remembered, surface: .notification))
        AnswerQueue.enqueue(PendingAnswer(cardID: UUID(), result: .remembered, surface: .notification))
        #expect(AnswerQueue.all().count == 2)
    }

    // MARK: - Helpers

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
