//
//  CaptureCoordinatorTests.swift
//  littlebrainTests
//

import Testing
import SwiftData
import Foundation
@testable import littlebrain

/// Stage 13. The coordinator decides what gets processed and when, which is
/// where a wrong decision costs seconds of model time per mistake.
@Suite("Koordinator capture")
@MainActor
struct CaptureCoordinatorTests {

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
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

    // MARK: - Jejak agent (15I.3 langkah 2)

    /// The trace is the screen the demo opens, and "0 lolos dari 6" with no
    /// reason reads as the app having failed. It is the same event as the
    /// guard having worked, and the wording decides which one a juror sees.
    @Test func theTraceSaysWhyNothingSurvived() {
        let outcome = CaptureAgent.traceOutcome(saved: 0, rejection: .duplicateOfExisting)

        #expect(outcome.contains("Verifier"), "jejaknya tidak menyebut penjaganya")
        #expect(
            outcome.contains(CaptureAgent.Outcome.cause(.duplicateOfExisting)),
            "jejaknya tidak menyebut sebabnya"
        )
    }

    /// One wording, two screens. A second copy of these sentences would be the
    /// one nobody remembers to update, and the note screen and the trace would
    /// start giving different reasons for the same run.
    @Test func theTraceAndTheNoteScreenGiveTheSameReason() {
        for reason in Verifier.Rejection.allCases {
            let trace = CaptureAgent.traceOutcome(saved: 0, rejection: reason)
            #expect(
                trace.contains(CaptureAgent.Outcome.cause(reason)),
                "\(reason.rawValue): jejak dan layar catatan berbeda alasan"
            )
        }
    }

    /// An unknown reason is still a sentence, not an empty tail after a colon.
    @Test func aTraceWithoutAKnownReasonStillReads() {
        let outcome = CaptureAgent.traceOutcome(saved: 0, rejection: nil)
        #expect(outcome.contains("Verifier"))
        #expect(outcome.hasSuffix(CaptureAgent.Outcome.cause(nil)))
    }

    /// Nothing was thrown away, so there is nothing to explain.
    @Test func aTraceThatKeptEveryCardJustCountsThem() {
        let outcome = CaptureAgent.traceOutcome(saved: 2, rejection: nil)
        // The count, and nothing about a cause — stated without naming one
        // language, since the line is translated now.
        #expect(outcome.contains("2"))
        #expect(!outcome.contains(CaptureAgent.Outcome.cause(nil)))
    }

    /// The half that used to say nothing, and the commonest one by far.
    ///
    /// This test asserted the opposite until a user opened the trace on a note
    /// that kept one card of six and had to ask why. "It is not news here" was
    /// the comment standing where this one is, and it was wrong: the row is
    /// the only place the reason could have been, and the alternative was
    /// reading OSLog in the log viewer.
    @Test func aPartialTraceNamesWhatKilledTheRest() {
        let outcome = CaptureAgent.traceOutcome(saved: 1, rejection: .answerNotInSource)

        #expect(outcome.hasPrefix(CaptureAgent.traceOutcome(saved: 1, rejection: nil)))
        #expect(outcome.contains(CaptureAgent.Outcome.cause(.answerNotInSource)))
    }

    /// The card cap is not an objection to a card.
    ///
    /// A note can never lose all of its cards this way — the cap only fires
    /// once `maximumCardsPerNote` have already been kept — so it appears on
    /// partial rows only, where the shared "tidak lolos pemeriksaan" wording
    /// blamed the guard for cards it had never looked at.
    @Test func hittingTheCardCapIsNotReportedAsAFailedCheck() {
        let outcome = CaptureAgent.traceOutcome(saved: 5, rejection: .overCardLimit)

        // Named by its own cause rather than by the generic one, stated in
        // whichever language the app is currently in.
        #expect(outcome.contains(CaptureAgent.Outcome.cause(.overCardLimit)))
        #expect(!outcome.contains(CaptureAgent.Outcome.cause(nil)))
    }

    // MARK: - Getting out of an empty note (20)

    /// The recovery path must not depend on anything held in memory.
    ///
    /// It used to: the retry was offered only while `lastOutcome` still said
    /// `.failed`, and that map is rebuilt empty on every launch. A note that
    /// came back with nothing, then outlived one relaunch, had no cards, no
    /// reason on screen, and no button — the app had quietly stopped offering
    /// a way out of a state it put the user in.
    @Test func aNoteWithNoCardsCanAlwaysBeAskedAgain() throws {
        let context = try makeContext()
        let coordinator = coordinator
        let note = Note(sourceType: .text, rawText: "Materi yang gagal jadi kartu.")
        note.modelText = "Material that produced nothing."
        context.insert(note)
        try context.save()

        // Nothing remembered about it: exactly the state after a relaunch.
        #expect(coordinator.lastOutcome[note.id] == nil)

        // `processPending` leaves it alone, because it was already read once
        // and an automatic second attempt on every appearance would spend the
        // model on the same note forever.
        coordinator.processPending(context: context)
        #expect(coordinator.inFlight.isEmpty)

        // The deliberate ask still starts it.
        coordinator.retry(noteID: note.id, container: context.container)
        #expect(coordinator.inFlight.contains(note.id))
    }

    /// A note that already has cards is a different request — asking again
    /// would only pile more on — so nothing offers it automatically.
    @Test func aNoteThatAlreadyHasCardsIsNotPickedUpAgain() throws {
        let context = try makeContext()
        let coordinator = coordinator
        let note = Note(sourceType: .text, rawText: "Materi yang sudah jadi kartu.")
        note.modelText = "Material that worked."
        let card = Card(format: .flashcard, state: .active, question: "Apa?", answer: "Itu")
        card.note = note
        context.insert(note)
        context.insert(card)
        try context.save()

        coordinator.processPending(context: context)
        #expect(coordinator.inFlight.isEmpty)
    }

    /// …but it may still be asked, and this is the half that was missing.
    ///
    /// Found in use: "fotosintesis" dictated to Siri arrived as
    /// "photosynthetic". The transcription happens in the system, so the app
    /// is handed a finished String and builds perfectly good cards about the
    /// wrong word. The note fails no check — which is exactly why nothing
    /// offered a way back, the retry button being hidden precisely because
    /// cards existed. `NoteDetailView` now lets the material be corrected and
    /// asked again, and this is what has to keep working underneath it (20).
    @Test func aNoteWhoseMaterialWasCorrectedCanBeAskedAgain() throws {
        let context = try makeContext()
        let coordinator = coordinator
        let note = Note(sourceType: .text, rawText: "Photosynthetic adalah proses tumbuhan.")
        note.modelText = "Material built from a mis-heard word."
        let card = Card(format: .flashcard, state: .active, question: "Apa itu photosynthetic?", answer: "Proses tumbuhan")
        card.note = note
        context.insert(note)
        context.insert(card)
        try context.save()

        note.rawText = "Fotosintesis adalah proses tumbuhan membuat makanan dari cahaya."
        try context.save()

        coordinator.retry(noteID: note.id, container: context.container)
        #expect(coordinator.inFlight.contains(note.id))
    }
}
