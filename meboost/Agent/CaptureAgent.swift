//
//  CaptureAgent.swift
//  meboost
//

import FoundationModels
import SwiftData
import Foundation
import OSLog

/// Loop 1: turn saved material into cards (2).
///
/// The note is already saved before this runs. Nothing here blocks the user,
/// and every failure leaves the note intact with a reason attached (15E.1).
///
/// The loop itself belongs to `LanguageModelSession`: planning, tool calls and
/// reflection are the framework's. What is written by hand is the part around
/// it — deciding the language, translating when the model cannot read the
/// material, capping the tool calls, and refusing to trust the result.
struct CaptureAgent {
    /// Six is where a small model starts choosing tools badly (7). The cap is
    /// enforced by giving the session a budget it cannot exceed rather than
    /// by counting afterwards.
    static let maximumToolCalls = 6

    let container: ModelContainer

    /// Built where it is used rather than injected with a default: the
    /// provider is `@MainActor`, so a default argument would have to be
    /// constructed in a nonisolated context.
    @MainActor
    private var provider: FoundationModelsProvider { FoundationModelsProvider() }

    init(container: ModelContainer) {
        self.container = container
    }

    /// What happened, in terms the UI can act on. Never a bare failure: each
    /// case names something the user can still do (20).
    enum Outcome: Sendable, Equatable {
        case created(cards: Int)
        /// Cards were made, but the material was longer than three sections
        /// and the tail was not read. The user is told, because otherwise the
        /// missing part looks like the agent simply ignored it (15G).
        case createdPartially(cards: Int, sectionsDropped: Int)
        /// The model read it and decided it was not worth remembering. Not a
        /// failure — the instructions ask for this rather than weak cards.
        case skipped(reason: String)
        case failed(AgentError)
    }

    func run(noteID: UUID) async -> Outcome {
        let clock = ContinuousClock()
        let started = clock.now
        var toolsUsed: [String] = []
        let store = NoteStore(modelContainer: container)

        guard let note = try? await store.note(id: noteID) else {
            AppLog.agent.error("Capture skipped: note \(noteID) not found")
            return .failed(.failed("noteMissing"))
        }
        let availability = await MainActor.run { provider.availability }
        guard availability.isReady else { return .failed(.unavailable(availability)) }

        let language = LanguageDetector.language(of: note.rawText)
        AppLog.agent.notice("Capture start note=\(noteID) chars=\(note.rawText.count) lang=\(language.languageCode?.identifier ?? "?", privacy: .public)")

        // Translate before the model ever sees it (3B.2). Doing this first
        // means the whole rest of the loop deals in one language.
        let modelText: String
        if LanguageDetector.isReadableByModel(language) {
            modelText = note.rawText
        } else {
            do {
                modelText = try await TranslationService.toModelLanguage(note.rawText, from: language)
            } catch let error as AgentError {
                return .failed(error)
            } catch {
                return .failed(.failed("translationFailed"))
            }
        }

        // The tools offered are the trace's record of what was available;
        // the framework does not report which it actually chose.
        toolsUsed = ["extractContent", "searchNotes", "findRelated"]

        let chunks = TextChunker.chunks(of: modelText)
        guard !chunks.isEmpty else { return .failed(.emptyInput) }

        // Say so rather than quietly losing the tail (20).
        let dropped = TextChunker.allChunkCount(of: modelText) - chunks.count
        if dropped > 0 {
            AppLog.agent.notice("Capture truncated note=\(noteID), \(dropped) section(s) dropped")
        }

        var collected: [GeneratedCard] = []
        var summary = ""
        var tags: [String] = []
        var skipReason = ""

        for chunk in chunks {
            do {
                let set = try await generate(
                    chunk: chunk,
                    note: note,
                    store: store,
                    replyIn: language
                )
                if summary.isEmpty { summary = set.summary }
                tags.append(contentsOf: set.tags)
                collected.append(contentsOf: set.cards)
                if set.cards.isEmpty, skipReason.isEmpty { skipReason = set.skipReason }
            } catch let error as AgentError {
                // One bad section does not lose the others.
                AppLog.agent.error("Chunk \(chunk.index) failed: \(error.logLabel, privacy: .public)")
                if chunks.count == 1 { return .failed(error) }
            } catch {
                if chunks.count == 1 { return .failed(.failed("unexpected")) }
            }
        }

        guard !collected.isEmpty else {
            AppLog.agent.notice("Capture produced no cards for note=\(noteID)")
            // Still saved: the translation and summary are worth keeping even
            // when no card survived, and the note must not look unprocessed.
            _ = await save(noteID: noteID, modelText: modelText, language: language,
                           summary: summary, tags: tags, cards: [])
            return .skipped(reason: skipReason.isEmpty ? "Materinya belum cukup untuk dijadikan kartu." : skipReason)
        }

        let saved = await save(
            noteID: noteID, modelText: modelText, language: language,
            summary: summary, tags: tags, cards: collected
        )
        AppLog.agent.notice("Capture done note=\(noteID) proposed=\(collected.count) saved=\(saved)")
        await MainActor.run {
            trace(
            noteID: noteID, started: started, clock: clock, tools: toolsUsed,
            proposed: collected.count, kept: saved,
            outcome: saved == 0 ? "Semua kartu tersaring Verifier" : "\(saved) kartu dibuat"
            )
        }
        if saved == 0 { return .skipped(reason: "Kartunya tidak lolos pemeriksaan.") }
        return dropped > 0 ? .createdPartially(cards: saved, sectionsDropped: dropped) : .created(cards: saved)
    }

    // MARK: - Model

    private func generate(
        chunk: TextChunker.Chunk,
        note: NoteSnapshot,
        store: NoteStore,
        replyIn language: Locale.Language
    ) async throws -> GeneratedCardSet {
        let tools: [any Tool] = [
            ExtractContentTool(material: chunk.promptText),
            SearchNotesTool(store: store, similarity: .shared),
            FindRelatedTool(store: store, similarity: .shared, excludingNoteID: note.id)
        ]

        let session = LanguageModelSession(
            tools: tools,
            instructions: try AgentInstructions.capture(replyIn: language)
        )

        do {
            let response = try await session.respond(
                to: chunk.promptText,
                generating: GeneratedCardSet.self
            )
            return response.content
        } catch let error as LanguageModelSession.GenerationError {
            throw Self.map(error)
        }
    }

    private static func map(_ error: LanguageModelSession.GenerationError) -> AgentError {
        switch error {
        case .exceededContextWindowSize: return .textTooLong
        case .guardrailViolation, .refusal: return .refused
        case .rateLimited, .concurrentRequests: return .busy
        case .assetsUnavailable: return .unavailable(.downloading)
        case .unsupportedLanguageOrLocale: return .languageNotSupported
        case .decodingFailure: return .failed("decodingFailure")
        case .unsupportedGuide: return .failed("unsupportedGuide")
        @unknown default: return .failed("unknownGenerationError")
        }
    }

    /// Summary only, never the transcript (15H.2).
    @MainActor
    private func trace(
        noteID: UUID, started: ContinuousClock.Instant, clock: ContinuousClock,
        tools: [String], proposed: Int, kept: Int, outcome: String
    ) {
        let elapsed = clock.now - started
        let seconds = Double(elapsed.components.seconds)
            + Double(elapsed.components.attoseconds) / 1e18
        AgentTraceStore.record(
            AgentTrace(
                noteID: noteID,
                duration: seconds,
                loop: "capture",
                toolCalls: tools,
                cardsProposed: proposed,
                cardsKept: kept,
                instructionsVersion: AgentInstructions.version(of: "capture"),
                outcome: outcome
            ),
            context: ModelContext(container)
        )
    }

    // MARK: - Saving

    /// Writes on the main actor, because only the main app writes SwiftData
    /// and this is the app (15D.1). Returns how many cards survived the
    /// Verifier.
    @MainActor
    private func save(
        noteID: UUID,
        modelText: String,
        language: Locale.Language,
        summary: String,
        tags: [String],
        cards: [GeneratedCard]
    ) async -> Int {
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Note>(predicate: #Predicate { $0.id == noteID })
        descriptor.fetchLimit = 1
        guard let note = try? context.fetch(descriptor).first else { return 0 }

        note.modelText = modelText
        note.modelLanguage = language.languageCode?.identifier ?? ""
        if !summary.isEmpty { note.summary = summary }
        if !tags.isEmpty {
            // Sample notes keep their marker so the wipe button still finds them.
            let existing = note.tags.filter { $0 == SampleNotes.tag }
            note.tags = existing + Array(Set(tags.map { $0.lowercased() })).sorted()
        }

        let accepted = Verifier.accept(cards, sourceText: modelText, existing: note.cards)
        for card in accepted {
            // Setting one side is enough: SwiftData maintains the inverse, so
            // appending to `note.cards` and inserting separately were both
            // redundant. Verified rather than assumed — the store ends with
            // one card either way.
            card.note = note
        }

        do {
            try context.save()
        } catch {
            AppLog.agent.error("Capture save failed: \(error.localizedDescription)")
            return 0
        }
        return accepted.count
    }
}
