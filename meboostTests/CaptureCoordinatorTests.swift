//
//  CaptureCoordinatorTests.swift
//  meboostTests
//

import Testing
import SwiftData
import Foundation
@testable import meboost

/// Stage 13. The coordinator decides what gets processed and when, which is
/// where a wrong decision costs seconds of model time per mistake.
@Suite("Koordinator capture")
@MainActor
struct CaptureCoordinatorTests {

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return ModelContext(container)
    }

    private var coordinator: CaptureCoordinator {
        let coordinator = CaptureCoordinator.shared
        coordinator.resetForTesting()
        return coordinator
    }

    /// `HomeView.task` runs every time the list appears, not only at launch.
    /// A note that cannot be processed would otherwise be retried on every
    /// return to the list — another model call and the same error each time.
    @Test func aNoteIsNotAttemptedTwiceInOneSession() throws {
        let context = try makeContext()
        let coordinator = coordinator
        context.insert(Note(sourceType: .text, rawText: "Material worth remembering."))
        try context.save()

        coordinator.processPending(context: context)
        let firstRound = coordinator.inFlight
        #expect(firstRound.count == 1)

        // Appearing again must not queue the same note a second time.
        coordinator.processPending(context: context)
        #expect(coordinator.inFlight == firstRound)
    }

    /// Samples arrive with their cards already made; running the agent over
    /// them would replace hand-written examples with generated ones.
    @Test func sampleNotesAreLeftAlone() throws {
        let context = try makeContext()
        let coordinator = coordinator
        context.insert(Note(sourceType: .text, rawText: "Contoh", tags: [SampleNotes.tag]))
        try context.save()

        coordinator.processPending(context: context)
        #expect(coordinator.inFlight.isEmpty)
    }

    /// A note the agent already read is done, whether or not it produced
    /// cards — the instructions allow deciding material is not worth cards.
    @Test func alreadyProcessedNotesAreNotReprocessed() throws {
        let context = try makeContext()
        let coordinator = coordinator
        let note = Note(sourceType: .text, rawText: "Sudah diproses")
        note.modelText = "Already processed"
        context.insert(note)
        try context.save()

        coordinator.processPending(context: context)
        #expect(coordinator.inFlight.isEmpty)
    }

    /// Retrying has to remain possible — just from a deliberate action rather
    /// than from a screen appearing.
    @Test func anExplicitRetryIsAllowedAfterAnAttempt() throws {
        let context = try makeContext()
        let coordinator = coordinator
        let note = Note(sourceType: .text, rawText: "Material worth remembering.")
        context.insert(note)
        try context.save()

        coordinator.processPending(context: context)
        coordinator.processPending(context: context)

        coordinator.retry(noteID: note.id, container: context.container)
        #expect(coordinator.isProcessing(note.id))
    }

    @Test func anEmptyStoreQueuesNothing() throws {
        let context = try makeContext()
        let coordinator = coordinator
        coordinator.processPending(context: context)
        #expect(coordinator.inFlight.isEmpty)
    }

    // MARK: - What the user is told

    /// Every outcome names something the user can act on (20).
    @Test func everyOutcomeSaysSomethingUseful() {
        let outcomes: [CaptureAgent.Outcome] = [
            .created(cards: 3),
            .createdPartially(cards: 3, sectionsDropped: 2),
            .skipped(reason: "Materinya berupa jadwal, tidak berguna minggu depan."),
            .failed(.languageNotSupported),
            .failed(.translationUnavailable)
        ]
        for outcome in outcomes {
            #expect(!outcome.message.isEmpty, "\(outcome) tidak mengatakan apa-apa")
        }
    }

    /// Success is silent; anything else is worth a word on the row.
    @Test func onlyPlainSuccessIsSilent() {
        #expect(!CaptureAgent.Outcome.created(cards: 2).needsAttention)
        #expect(CaptureAgent.Outcome.createdPartially(cards: 2, sectionsDropped: 1).needsAttention)
        #expect(CaptureAgent.Outcome.skipped(reason: "x").needsAttention)
        #expect(CaptureAgent.Outcome.failed(.busy).needsAttention)
    }

    /// Truncation must say how much was missed, or "3 kartu siap" hides that
    /// half the material was never read.
    @Test func partialSuccessSaysHowMuchWasMissed() {
        let message = CaptureAgent.Outcome.createdPartially(cards: 3, sectionsDropped: 2).message
        #expect(message.contains("3"))
        #expect(message.contains("2"))
    }
}
