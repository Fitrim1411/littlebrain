//
//  DemoDataTests.swift
//  littlebrainTests
//

import Testing
import SwiftData
import Foundation
@testable import littlebrain

/// A demo fails on setup, not on the model (15B.2, 15B.3).
///
/// Every one of these checks a pattern the agent is supposed to *read*. A seed
/// where "jaringan" is not actually failing, or where twelve cards are not
/// actually due, produces an agent with nothing to reason about — and that
/// looks exactly like an agent that cannot reason.
@Suite("Data demo")
@MainActor
struct DemoDataTests {

    private func store() throws -> ModelContext {
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        return ModelContext(container)
    }

    private func cards(_ context: ModelContext) throws -> [Card] {
        try context.fetch(FetchDescriptor<Card>())
    }

    private func logs(_ context: ModelContext, topic: String) throws -> [ReviewLog] {
        try context.fetch(FetchDescriptor<ReviewLog>()).filter { $0.topic == topic }
    }

    // MARK: - The seed itself

    @Test func theSeedMatchesWhatTheSpecAsksFor() throws {
        let context = try store()
        SeedData.install(context: context)

        let notes = try context.fetch(FetchDescriptor<Note>())
        #expect(notes.count == SeedData.expectedNotes)
        #expect(try cards(context).count == SeedData.expectedCards)
        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).count >= 50)
    }

    /// Seeding twice must not double the history. The counts are the whole
    /// point: "forgotten 4 of 5" becomes "8 of 10" and reads the same, but
    /// "wrong three times in a row" silently becomes six.
    @Test func seedingTwiceLeavesTheSameStore() throws {
        let context = try store()
        SeedData.install(context: context)
        SeedData.install(context: context)

        #expect(try cards(context).count == SeedData.expectedCards)
        #expect(try context.fetch(FetchDescriptor<Note>()).count == SeedData.expectedNotes)
        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).count < 100)
    }

    /// A note the user actually saved must survive a seed.
    @Test func seedingLeavesRealNotesAlone() throws {
        let context = try store()
        let mine = Note(sourceType: .text, rawText: "Catatan saya sendiri.", tags: ["punyaku"])
        context.insert(mine)
        try context.save()

        SeedData.install(context: context)
        SeedData.clear(context: context)

        let remaining = try context.fetch(FetchDescriptor<Note>())
        #expect(remaining.count == 1)
        #expect(remaining.first?.tags == ["punyaku"])
    }

    /// The two demo datasets share the `isSample` marker, so loading one
    /// clears the other — that part is intended. What was not intended: the
    /// sample loader deleted the seeded notes without their `ReviewLog`s,
    /// which are nullified rather than cascaded so they survive their card
    /// (15D.6). Fifty-seven orphans stayed in the store and kept counting
    /// towards every forgetting rate the agent reads.
    @Test func loadingTheSmallSamplesLeavesNoOrphanedHistory() throws {
        let context = try store()
        SeedData.install(context: context)
        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).count >= 50)

        _ = SampleNotes.insertForDebug(context: context)

        let liveCardIDs = Set(try cards(context).map(\.id))
        let orphans = try context.fetch(FetchDescriptor<ReviewLog>())
            .filter { !liveCardIDs.contains($0.cardID) }
        #expect(orphans.isEmpty, "\(orphans.count) riwayat menggantung tanpa kartunya")
    }

    /// The same leak, in the second place nobody checked: the button on the
    /// notes list. It deleted the seeded notes and left their history, which
    /// keeps telling ScheduleAgent which topics the user forgets — about cards
    /// that no longer exist.
    @Test func clearingTheSamplesFromTheListTakesTheHistoryWithIt() throws {
        let context = try store()
        SeedData.install(context: context)
        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).count >= 50)

        SampleNotes.removeAll(context: context)

        #expect(try context.fetch(FetchDescriptor<Note>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).isEmpty, "riwayat contoh tertinggal")
    }

    /// And it must leave the user's own history alone, however it is cleared.
    @Test func clearingTheSamplesKeepsTheUsersOwnHistory() throws {
        let context = try store()
        SeedData.install(context: context)

        let mine = Note(sourceType: .text, rawText: "Catatan saya sendiri.", tags: ["punyaku"])
        let card = Card(format: .flashcard, state: .active, question: "Apa?", answer: "Itu")
        card.note = mine
        context.insert(mine)
        context.insert(card)
        context.insert(ReviewLog(cardID: card.id, result: .remembered, surface: .notification,
                                 isScheduled: true, topic: "punyaku", card: card))
        try context.save()

        SampleNotes.removeAll(context: context)

        #expect(try context.fetch(FetchDescriptor<Note>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<ReviewLog>()).count == 1)
    }

    // MARK: - The patterns the agent has to read

    /// 8B.2. Without this the demotion demo has nothing to demote.
    @Test func networkingIsActuallyFailing() throws {
        let context = try store()
        SeedData.install(context: context)

        let entries = try logs(context, topic: "jaringan")
        let forgotten = entries.filter { $0.result == .forgot }.count
        #expect(forgotten > entries.count / 2, "topik ini harus lebih sering salah daripada benar")
    }

    /// 8B.1 and 8B.4. Sending three of these wastes the day; leaning on them
    /// is the point of a bridge card.
    @Test func devicesIsActuallyMastered() throws {
        let context = try store()
        SeedData.install(context: context)

        let entries = try logs(context, topic: "perangkat")
        #expect(!entries.isEmpty)
        #expect(entries.allSatisfy { $0.result == .remembered })
    }

    @Test func leitnerHasNeverBeenReviewed() throws {
        let context = try store()
        SeedData.install(context: context)
        #expect(try logs(context, topic: "leitner").isEmpty)
    }

    /// 8B.3. Three in a row, and the most recent three — a card that failed
    /// three times last month and has been fine since is a different story.
    @Test func oneCardHasFailedThreeTimesRunning() throws {
        let context = try store()
        SeedData.install(context: context)

        let byCard = Dictionary(grouping: try logs(context, topic: "memori"), by: \.cardID)
        let failing = byCard.values.filter { entries in
            let recent = entries.sorted { $0.reviewedAt > $1.reviewedAt }.prefix(3)
            return recent.count == 3 && recent.allSatisfy { $0.result == .forgot }
        }
        #expect(failing.count == 1, "harus ada tepat satu kartu yang gagal tiga kali berturut")
    }

    /// 8B.9. The split has to be along the format, not scattered.
    @Test func photosynthesisIsRightOnDefinitionsAndWrongOnChoices() throws {
        let context = try store()
        SeedData.install(context: context)

        let all = try cards(context).filter { $0.note?.topic == "fotosintesis" }
        let entries = try logs(context, topic: "fotosintesis")
        let flashcardIDs = Set(all.filter { $0.format == .flashcard }.map(\.id))

        let onFlashcards = entries.filter { flashcardIDs.contains($0.cardID) }
        let onChoices = entries.filter { !flashcardIDs.contains($0.cardID) }

        #expect(!onFlashcards.isEmpty && !onChoices.isEmpty)
        #expect(onFlashcards.allSatisfy { $0.result == .remembered })
        #expect(onChoices.allSatisfy { $0.result == .forgot })
    }

    /// 8B.10. Abandoned rather than forgotten, and the difference is the age.
    @Test func oneTopicHasNotBeenTouchedInOverThirtyDays() throws {
        let context = try store()
        SeedData.install(context: context)

        let entries = try logs(context, topic: "pengulangan")
        let newest = try #require(entries.map(\.reviewedAt).max())
        let age = Date().timeIntervalSince(newest) / TimeScale.current.unit
        #expect(age > 30)
    }

    // MARK: - Scenarios reach their state in one call

    @Test func everyScenarioLeavesTwelveCardsDue() throws {
        for scenario in ScenarioBuilder.Scenario.allCases {
            let context = try store()
            let expectation = ScenarioBuilder.build(scenario, context: context)

            let due = try cards(context).filter {
                $0.state == .active && LeitnerScheduler.isDue($0.nextReviewAt)
            }
            #expect(due.count == 12, "\(scenario.rawValue): \(due.count) jatuh tempo, bukan 12")
            #expect(!expectation.isEmpty, "\(scenario.rawValue): tanpa kalimat harapan, demonya tidak bisa dinilai")
        }
    }

    /// 8B.2 needs cards it can be seen falling from — a demotion that only
    /// touches box 1 cards shows nothing.
    @Test func theConceptFailureScenarioLeavesRoomToFall() throws {
        let context = try store()
        ScenarioBuilder.build(.conceptFailure, context: context)

        let networking = try cards(context).filter { $0.note?.topic == "jaringan" }
        #expect(networking.allSatisfy { $0.leitnerBox > LeitnerScheduler.firstBox })

        let moved = ReviewService.demoteTopic("jaringan", context: context)
        #expect(moved == networking.count)
        #expect(networking.allSatisfy { $0.leitnerBox == LeitnerScheduler.firstBox })
    }

    // MARK: - Export

    @Test func theExportCarriesCardsHistoryAndTraces() throws {
        let context = try store()
        SeedData.install(context: context)
        context.insert(AgentTrace(
            noteID: UUID(), loop: "schedule", cardsProposed: 12, cardsKept: 3,
            outcome: "3 dari 12 kartu dipilih", reasons: ["Kotak 1, menunggu 5 hari."]
        ))
        try context.save()

        let export = try ExportService.build(context: context)

        #expect(export.notes.count == SeedData.expectedNotes)
        #expect(export.notes.flatMap(\.cards).count == SeedData.expectedCards)
        #expect(export.notes.flatMap(\.cards).contains { !$0.reviews.isEmpty })
        #expect(export.traces.first?.reasons == ["Kotak 1, menunggu 5 hari."])

        // Round-trips, because an export that cannot be decoded is not an
        // export — and this is the file a user leaves with (19).
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let again = try decoder.decode(ExportService.Export.self, from: encoder.encode(export))
        #expect(again.notes.count == export.notes.count)
    }

    // MARK: - The demo, end to end (perangkat saja)

    /// The scenario the presentation opens on, run for real.
    ///
    /// Everything above checks that the store was arranged correctly. This
    /// checks the thing that arrangement exists for: that the agent, shown
    /// twelve cards of which four belong to a topic the user has answered
    /// correctly nine times running, does not fill the day with them.
    @Test func theBacklogScenarioProducesAPlanWorthShowing() async throws {
        #if targetEnvironment(simulator)
        print("Dilewati — demo loop 2 butuh perangkat sungguhan.")
        #else
        guard FoundationModelsProvider().availability.isReady else {
            print("Dilewati — model tidak tersedia."); return
        }

        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        ScenarioBuilder.build(.chooseFromBacklog, context: context)

        let plan = await ScheduleAgent(container: container).run(limit: 3)

        for (index, card) in plan.cards.enumerated() {
            let topic = card.topic.isEmpty ? "tanpa topik" : card.topic
            print("  \(index + 1). [\(topic)] box \(card.leitnerBox) — \(plan.reasons[index])")
        }

        // A range, not a number, and `schedule.txt` is why: "It is fine to
        // send fewer if there is nothing worth sending." Demanding exactly
        // three asserts against the agent's own licence to judge, and it went
        // red on a run that chose two perfectly sensible cards.
        #expect((1...3).contains(plan.cards.count), "\(plan.cards.count) kartu dipilih")
        #expect(
            plan.reasons.allSatisfy { $0 != ScheduleAgent.fallbackReason },
            "jatuh ke cadangan — model menolak promptnya"
        )
        // The judgement 8B.1 turns on. "perangkat" is answered correctly every
        // time, so a day made entirely of it teaches nothing — that is the
        // mistake a random picker makes, and the one the agent must not.
        #expect(
            plan.cards.filter { $0.topic == "perangkat" }.count < 3,
            "ketiganya dari topik yang sudah dikuasai — agent tidak membaca riwayatnya"
        )
        #endif
    }
}
