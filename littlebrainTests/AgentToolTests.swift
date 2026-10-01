//
//  AgentToolTests.swift
//  littlebrainTests
//

import Testing
import SwiftData
import Foundation
@testable import littlebrain

/// Stage 12. Each tool is exercised on its own against a store built for the
/// case, which is the stage's definition of done.
///
/// Seed text is English because that is what `modelText` holds once stage 13
/// runs (3B.2), and because `SimilarityService` refuses anything else (7.2).
@Suite("Tool agent")
struct AgentToolTests {

    private let wifi = "WiFi sends data over radio waves rather than cables. The router receives data from the internet and broadcasts it as waves to nearby devices."
    private let wifiEcho = "WiFi sends data over radio waves rather than cables. The router receives data from the internet and broadcasts it as waves to nearby devices!"
    private let router = "A router takes the internet connection and spreads it through the air so nearby devices can pick it up with their antenna."
    private let rendang = "Rendang is slow-cooked beef simmered in coconut milk with lemongrass, galangal and chilli until the sauce dries."

    @MainActor
    private func makeStore(_ notes: [(String, String)], cards: [(String, Int, Date?)] = []) throws -> (NoteStore, ModelContainer) {
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        for (title, text) in notes {
            context.insert(Note(sourceType: .text, rawText: text, summary: title, tags: [title.lowercased()]))
        }
        for (question, box, due) in cards {
            let note = Note(sourceType: .text, rawText: wifi, summary: "Cards", tags: ["jaringan"])
            // `.active` explicitly: a card starts `.pending` until it clears
            // the Verifier, and only active cards are ever due.
            let card = Card(format: .flashcard, state: .active, question: question, answer: "answer", leitnerBox: box, nextReviewAt: due)
            card.note = note
            note.cards = [card]
            context.insert(note)
        }
        try context.save()
        return (NoteStore(modelContainer: container), container)
    }

    // MARK: - extractContent

    @Test func extractContentHandsBackTheMaterial() async throws {
        let tool = ExtractContentTool(material: wifi, budget: ToolBudget(limit: 6))
        let output = try await tool.call(arguments: .init(confirm: true))
        #expect(output == wifi)
    }

    @Test func extractContentSaysSoWhenThereIsNothing() async throws {
        let tool = ExtractContentTool(material: "", budget: ToolBudget(limit: 6))
        let output = try await tool.call(arguments: .init(confirm: true))
        #expect(output.contains("empty"))
    }

    /// The two tools below score text, and scoring needs `NLEmbedding`'s
    /// English sentence model — an on-demand asset that a simulator often does
    /// not have at all ("Unable to locate Asset for sentence embedding model
    /// for local en"). `SimilarityTests` already skips on this; these two
    /// asserted instead, so they failed for a missing asset rather than for
    /// anything wrong with the tool.
    ///
    /// The tools' behaviour without a score is checked separately below, and
    /// that part runs everywhere.
    private func requireEmbedding() async -> Bool {
        let available = await SimilarityService.shared.isAvailable
        if !available { print("Dilewati — embedding Inggris tidak ada di mesin ini.") }
        return available
    }

    // MARK: - searchNotes

    @Test func searchNotesFindsANearIdenticalNote() async throws {
        guard await requireEmbedding() else { return }
        let (store, _) = try await makeStore([("WiFi", wifi), ("Rendang", rendang)])
        let tool = SearchNotesTool(store: store, similarity: SimilarityService.shared, budget: ToolBudget(limit: 6))

        let output = try await tool.call(arguments: .init(text: wifiEcho))
        #expect(output.contains("Already saved"))
        #expect(output.contains("WiFi"))
        #expect(!output.contains("Rendang"))
    }

    /// A note on the same topic in different words is not "already saved".
    /// Measured at 0.656, under the 0.80 cut (7.1).
    @Test func searchNotesIgnoresMerelyRelatedNotes() async throws {
        let (store, _) = try await makeStore([("Router", router)])
        let tool = SearchNotesTool(store: store, similarity: SimilarityService.shared, budget: ToolBudget(limit: 6))

        let output = try await tool.call(arguments: .init(text: wifi))
        #expect(output.contains("Nothing like this"))
    }

    @Test func searchNotesOnAnEmptyStoreSaysSo() async throws {
        let (store, _) = try await makeStore([])
        let tool = SearchNotesTool(store: store, similarity: SimilarityService.shared, budget: ToolBudget(limit: 6))
        let output = try await tool.call(arguments: .init(text: wifi))
        #expect(output.contains("No notes saved yet"))
    }

    // MARK: - findRelated

    @Test func findRelatedRanksTheClosestFirst() async throws {
        guard await requireEmbedding() else { return }
        let (store, _) = try await makeStore([("Rendang", rendang), ("Router", router)])
        let tool = FindRelatedTool(store: store, similarity: SimilarityService.shared, excludingNoteID: nil, budget: ToolBudget(limit: 6))

        let output = try await tool.call(arguments: .init(text: wifi))
        #expect(output.contains("Router"), "Catatan setopik harus muncul")

        let routerLine = output.range(of: "Router")
        let rendangLine = output.range(of: "Rendang")
        if let routerLine, let rendangLine {
            #expect(routerLine.lowerBound < rendangLine.lowerBound, "Yang terdekat harus di atas")
        }
    }

    /// The tool must not offer the note back to itself.
    @Test func findRelatedExcludesTheNoteBeingProcessed() async throws {
        let container = try await MainActor.run { () -> ModelContainer in
            let container = try ModelContainer(
                for: Note.self, Card.self, ReviewLog.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            )
            let context = ModelContext(container)
            context.insert(Note(sourceType: .text, rawText: wifi, summary: "WiFi", tags: ["wifi"]))
            try context.save()
            return container
        }
        let store = NoteStore(modelContainer: container)
        let onlyNote = try #require(try await store.allNotes().first)

        let tool = FindRelatedTool(store: store, similarity: SimilarityService.shared, excludingNoteID: onlyNote.id, budget: ToolBudget(limit: 6))
        let output = try await tool.call(arguments: .init(text: wifi))
        #expect(output.contains("No other notes"))
    }

    // MARK: - getReviewDue

    @Test func reviewDueListsOnlyWhatIsDue() async throws {
        let past = Date().addingTimeInterval(-3600)
        let future = Date().addingTimeInterval(86_400)
        let (store, _) = try await makeStore([], cards: [
            ("Due question", 1, past),
            ("Not yet", 3, future)
        ])
        let tool = ReviewDueTool(store: store)

        let output = try await tool.call(arguments: .init(limit: 20))
        #expect(output.contains("Due question"))
        #expect(!output.contains("Not yet"))
    }

    @Test func reviewDueRespectsItsLimitAndSaysWhatIsHidden() async throws {
        let past = Date().addingTimeInterval(-3600)
        let cards = (0..<5).map { ("Question \($0)", 1, Optional(past)) }
        let (store, _) = try await makeStore([], cards: cards)
        let tool = ReviewDueTool(store: store)

        let output = try await tool.call(arguments: .init(limit: 2))
        #expect(output.contains("5 cards due"))
        #expect(output.contains("3 more not listed"))
    }

    /// A model can pass anything; the tool has to survive it.
    @Test func reviewDueSurvivesAnAbsurdLimit() async throws {
        let (store, _) = try await makeStore([], cards: [("Q", 1, Date().addingTimeInterval(-60))])
        let tool = ReviewDueTool(store: store)

        #expect(try await tool.call(arguments: .init(limit: 0)).contains("Q"))
        #expect(try await tool.call(arguments: .init(limit: -5)).contains("Q"))
        #expect(try await tool.call(arguments: .init(limit: 10_000)).contains("Q"))
    }

    @Test func reviewDueSaysSoWhenNothingIsDue() async throws {
        let (store, _) = try await makeStore([], cards: [("Later", 2, Date().addingTimeInterval(86_400))])
        let tool = ReviewDueTool(store: store)
        let output = try await tool.call(arguments: .init(limit: 20))
        #expect(output.contains("Nothing is due"))
    }

    // MARK: - getRecallHistory

    @Test func recallHistoryRanksWorstTopicFirst() async throws {
        let container = try await MainActor.run { () -> ModelContainer in
            let container = try ModelContainer(
                for: Note.self, Card.self, ReviewLog.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            )
            let context = ModelContext(container)
            // jaringan: forgotten 2 of 2. perangkat: forgotten 0 of 2.
            for result in [ReviewResult.forgot, .forgot] {
                context.insert(ReviewLog(cardID: UUID(), result: result, surface: .inApp, isScheduled: true, topic: "jaringan"))
            }
            for result in [ReviewResult.remembered, .remembered] {
                context.insert(ReviewLog(cardID: UUID(), result: result, surface: .inApp, isScheduled: true, topic: "perangkat"))
            }
            try context.save()
            return container
        }
        let tool = RecallHistoryTool(store: NoteStore(modelContainer: container))

        let output = try await tool.call(arguments: .init(days: 30))
        let jaringan = try #require(output.range(of: "jaringan"))
        let perangkat = try #require(output.range(of: "perangkat"))
        #expect(jaringan.lowerBound < perangkat.lowerBound, "Topik terlemah harus di atas")
        #expect(output.contains("100%"))
    }

    /// Free practice never moved the box, so counting it would distort the
    /// picture the agent uses to decide what to send (9).
    @Test func recallHistoryIgnoresFreePractice() async throws {
        let container = try await MainActor.run { () -> ModelContainer in
            let container = try ModelContainer(
                for: Note.self, Card.self, ReviewLog.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            )
            let context = ModelContext(container)
            context.insert(ReviewLog(cardID: UUID(), result: .forgot, surface: .inApp, isScheduled: false, topic: "jaringan"))
            try context.save()
            return container
        }
        let tool = RecallHistoryTool(store: NoteStore(modelContainer: container))
        let output = try await tool.call(arguments: .init(days: 30))
        #expect(output.contains("No review history"))
    }

    @Test func recallHistorySurvivesAnAbsurdWindow() async throws {
        let (store, _) = try await makeStore([])
        let tool = RecallHistoryTool(store: store)
        #expect(try await tool.call(arguments: .init(days: 0)).contains("No review history"))
        #expect(try await tool.call(arguments: .init(days: -30)).contains("No review history"))
        #expect(try await tool.call(arguments: .init(days: 99_999)).contains("No review history"))
    }

    // MARK: - Shape

    /// Six tools is where a small model starts choosing wrongly (7).
    @Test func thereAreFiveToolsAndTheyAreNamedDistinctly() async throws {
        let (store, _) = try await makeStore([])
        let similarity = SimilarityService.shared
        let names = [
            ExtractContentTool(material: "", budget: ToolBudget(limit: 6)).name,
            SearchNotesTool(store: store, similarity: similarity, budget: ToolBudget(limit: 6)).name,
            FindRelatedTool(store: store, similarity: similarity, excludingNoteID: nil, budget: ToolBudget(limit: 6)).name,
            ReviewDueTool(store: store).name,
            RecallHistoryTool(store: store).name
        ]
        #expect(names.count == 5)
        #expect(Set(names).count == 5)
    }
}
