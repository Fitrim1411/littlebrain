//
//  WidgetSnapshotTests.swift
//  littlebrainTests
//

import Testing
import Foundation
import SwiftData
@testable import littlebrain

/// A widget is not a reminder (15F).
///
/// It needs no permission, it is what a user who declined notifications is
/// left with, and it has to be *emptied* as well as filled. The snapshot used
/// to be written underneath the reminder guards, where all three of those
/// went wrong at once — so these tests are about where the write happens, not
/// what it computes.
@MainActor
@Suite("Snapshot widget", .serialized)
struct WidgetSnapshotTests {

    init() {
        ReviewSettings.isPaused = false
        WidgetStore.write(.empty)
    }

    @Test func nothingDueClearsAStaleSnapshot() async throws {
        let context = try makeContext()
        let card = makeCard(in: context, dueAt: Date())
        await NotificationService.reschedule(for: [card])
        #expect(WidgetStore.read().dueCount == 1)

        // The user answered it; nothing is due any more.
        card.nextReviewAt = Date().addingTimeInterval(60 * 60 * 24 * 7)
        await NotificationService.reschedule(for: [card])

        #expect(WidgetStore.read().cards.isEmpty, "widget masih memegang kartu lama")
        #expect(WidgetStore.read().dueCount == 0)
    }

    /// Pausing reminders is a statement about banners, not about the home
    /// screen. Freezing the widget on its last card would keep offering a
    /// review the user asked to stop being reminded of.
    @Test func pausingRemindersStillRefreshesTheWidget() async throws {
        let context = try makeContext()
        let card = makeCard(in: context, dueAt: Date())
        ReviewSettings.isPaused = true
        defer { ReviewSettings.isPaused = false }

        await NotificationService.reschedule(for: [card])

        #expect(WidgetStore.read().dueCount == 1)
    }

    /// Snoozed and rejected cards are gone from the widget too, or answering
    /// one there queues a box move for a card nobody is reviewing.
    @Test func onlyActiveCardsReachTheWidget() async throws {
        let context = try makeContext()
        let active = makeCard(in: context, dueAt: Date())
        let snoozed = makeCard(in: context, dueAt: Date())
        let rejected = makeCard(in: context, dueAt: Date())
        ReviewService.snooze(snoozed, context: context)
        ReviewService.reject(rejected, context: context)

        await NotificationService.reschedule(for: [active, snoozed, rejected])

        let snapshot = WidgetStore.read()
        #expect(snapshot.dueCount == 1)
        #expect(snapshot.cards.map(\.id) == [active.id])
    }

    @Test func theSnapshotNeverCarriesMoreThanItSaysItCan() async throws {
        let context = try makeContext()
        let cards = (0..<8).map {
            makeCard(in: context, dueAt: Date().addingTimeInterval(-Double($0) * 60))
        }

        await NotificationService.reschedule(for: cards)

        let snapshot = WidgetStore.read()
        #expect(snapshot.cards.count == WidgetSnapshot.maximumCards)
        // The count is everything due, not just what fitted — that is what
        // lets the widget say "5 menunggu" honestly.
        #expect(snapshot.dueCount == 8)
    }

    /// The snapshot already sitting in the App Group was written by the
    /// previous version and is read before the app ever comes forward. A
    /// required `source` would make the whole snapshot fail to decode, and the
    /// widget would say "belum ada yang jatuh tempo" over cards that are due.
    @Test("Snapshot lama tanpa nama materi tetap terbaca")
    func aSnapshotWrittenBeforeTheSourceExistedStillDecodes() throws {
        let json = """
        {"cards":[{"id":"E621E1F8-C36C-495A-93FC-0C247A3E6E5F","question":"Apa itu latency?",\
        "answer":"Waktu tempuh paket.","leitnerBox":2}],"dueCount":1,"updatedAt":0}
        """
        let snapshot = try JSONDecoder().decode(
            WidgetSnapshot.self, from: Data(json.utf8)
        )
        #expect(snapshot.cards.first?.source == nil)
        #expect(snapshot.dueCount == 1)
    }

    private func makeContext() throws -> ModelContext {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: configuration))
    }

    private func makeCard(in context: ModelContext, dueAt: Date?) -> Card {
        let note = Note(sourceType: .text, rawText: "Materi uji.", summary: "Catatan uji", tags: ["uji"])
        let card = Card(
            format: .flashcard,
            state: .active,
            question: "Pertanyaan uji",
            answer: "Jawaban uji",
            nextReviewAt: dueAt
        )
        context.insert(note)
        context.insert(card)
        card.note = note
        return card
    }
}
