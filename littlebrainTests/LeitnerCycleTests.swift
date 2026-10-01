//
//  LeitnerCycleTests.swift
//  littlebrainTests
//

import Testing
import Foundation
import SwiftData
@testable import littlebrain

/// The Leitner cycle is tedious to check by hand: proving a card reaches box 5
/// means answering it four times and waiting between each. These run the same
/// path the UI uses, in memory, in under a second.
@MainActor
struct LeitnerCycleTests {

    // MARK: - Box movement

    @Test func rememberedClimbsOneBoxAtATime() throws {
        let context = try makeContext()
        let card = makeCard(in: context)

        var boxes: [Int] = []
        for _ in 1...4 {
            answer(card, .remembered, in: context)
            boxes.append(card.leitnerBox)
        }

        #expect(boxes == [2, 3, 4, 5])
    }

    @Test func boxFiveIsTheCeiling() throws {
        let context = try makeContext()
        let card = makeCard(in: context)

        for _ in 1...8 {
            answer(card, .remembered, in: context)
        }

        #expect(card.leitnerBox == LeitnerScheduler.lastBox)
    }

    @Test func forgotDropsStraightToBoxOne() throws {
        let context = try makeContext()
        let card = makeCard(in: context)

        for _ in 1...3 { answer(card, .remembered, in: context) }
        #expect(card.leitnerBox == 4)

        answer(card, .forgot, in: context)
        // Straight to box 1, not down one step (section 6).
        #expect(card.leitnerBox == LeitnerScheduler.firstBox)
    }

    /// The symptom that started this: after a few rounds the cards sat in
    /// different boxes. A whole round must move every card together.
    @Test func awholeRoundMovesEveryCardTogether() throws {
        let context = try makeContext()
        let cards = (1...6).map { _ in makeCard(in: context) }

        for _ in 1...4 {
            for card in cards {
                answer(card, .remembered, in: context)
            }
        }

        #expect(cards.allSatisfy { $0.leitnerBox == LeitnerScheduler.lastBox })
    }

    // MARK: - Dates

    @Test func aReviewedCardIsNeverAlreadyDue() throws {
        let context = try makeContext()
        let card = makeCard(in: context)

        for _ in 1...5 {
            let before = Date()
            answer(card, .remembered, in: context)
            let next = try #require(card.nextReviewAt)
            #expect(next >= before)
        }
    }

    @Test func eachBoxWaitsLongerThanTheOneBelow() {
        let intervals = (LeitnerScheduler.firstBox...LeitnerScheduler.lastBox)
            .map(LeitnerScheduler.interval(forBox:))
        #expect(intervals == intervals.sorted())
        #expect(intervals.first != intervals.last)
    }

    // MARK: - Logging

    @Test func everyAnswerIsLogged() throws {
        let context = try makeContext()
        let card = makeCard(in: context)

        answer(card, .remembered, in: context)
        answer(card, .forgot, in: context)

        let logs = try context.fetch(FetchDescriptor<ReviewLog>())
        #expect(logs.count == 2)
        #expect(logs.allSatisfy { $0.cardID == card.id })
        #expect(logs.allSatisfy { $0.topic == "uji" })
    }

    @Test func freePracticeIsLoggedButDoesNotMoveTheBox() throws {
        let context = try makeContext()
        let card = makeCard(in: context)
        let dueBefore = card.nextReviewAt

        ReviewService.recordAnswer(
            cardID: card.id,
            result: .remembered,
            surface: .inApp,
            isScheduled: false,
            context: context
        )

        // 3F.4: spacing is the whole mechanism, so practice must not shift it.
        #expect(card.leitnerBox == LeitnerScheduler.firstBox)
        #expect(card.nextReviewAt == dueBefore)
        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).count == 1)
    }

    @Test func anAnswerForAMissingCardIsIgnored() throws {
        let context = try makeContext()

        ReviewService.recordAnswer(
            cardID: UUID(),
            result: .remembered,
            surface: .notification,
            isScheduled: true,
            context: context
        )

        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).isEmpty)
    }

    // MARK: - Helpers

    private func makeContext() throws -> ModelContext {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: configuration))
    }

    private func makeCard(in context: ModelContext) -> Card {
        let note = Note(
            sourceType: .text,
            rawText: "Materi uji.",
            summary: "Catatan uji",
            tags: ["uji"]
        )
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

    private func answer(_ card: Card, _ result: ReviewResult, in context: ModelContext) {
        ReviewService.recordAnswer(
            cardID: card.id,
            result: result,
            surface: .inApp,
            isScheduled: true,
            context: context
        )
    }
}
