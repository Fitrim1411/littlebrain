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
    let container: ModelContainer

    /// Built where it is used rather than injected with a default: the
    /// provider is `@MainActor`, so a default argument would have to be
    /// constructed in a nonisolated context.
    @MainActor
    private var provider: FoundationModelsProvider { FoundationModelsProvider() }

    init(container: ModelContainer) {
        self.container = container
    }

    /// Where the work has got to. Reported as it happens, because generation
    /// takes tens of seconds and a spinner alone tells the user nothing about
    /// whether anything is wrong (20).
    enum Stage: Sendable, Equatable {
        case detectingLanguage
        case translating
        case reading(chunk: Int, of: Int)
        case checking
        case done

        var label: String {
            switch self {
            case .detectingLanguage: return "Membaca bahasa materi"
            case .translating: return "Menerjemahkan untuk model"
            case .reading(let chunk, let total):
                return total > 1 ? "Membuat kartu, bagian \(chunk) dari \(total)" : "Membuat kartu"
            case .checking: return "Memeriksa kartu"
            case .done: return "Selesai"
            }
        }

        /// Rough, and honestly so: the model step has no progress to report,
        /// only a start and an end. Showing a bar that moves through known
        /// steps beats one that pretends to measure the unmeasurable.
        var fraction: Double {
            switch self {
            case .detectingLanguage: return 0.05
            case .translating: return 0.2
            case .reading(let chunk, let total):
                let span = 0.65 / Double(max(total, 1))
                return 0.3 + span * Double(chunk - 1)
            case .checking: return 0.95
            case .done: return 1
            }
        }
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
        /// The model wrote cards and the Verifier threw all of them away.
        ///
        /// Kept apart from `skipped`, which is the model deciding the material
        /// is not worth remembering. The two look identical from outside and
        /// need opposite responses: one is a judgement to accept, the other is
        /// a guard the user can work around. Conflating them is how "Kartunya
        /// tidak lolos pemeriksaan" came to be shown for both, saying nothing
        /// useful about either.
        case allRejected(Verifier.Rejection?)
        case failed(AgentError)
    }

    func run(noteID: UUID, onStage: @MainActor @Sendable @escaping (Stage) -> Void = { _ in }) async -> Outcome {
        @Sendable func report(_ stage: Stage) async {
            await MainActor.run { onStage(stage) }
        }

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

        await report(.detectingLanguage)
        let language = LanguageDetector.language(of: note.rawText)
        AppLog.agent.notice("Capture start note=\(noteID) chars=\(note.rawText.count) lang=\(language.languageCode?.identifier ?? "?", privacy: .public)")

        // Translate before the model ever sees it (3B.2). Doing this first
        // means the whole rest of the loop deals in one language.
        let modelText: String
        if LanguageDetector.isReadableByModel(language) {
            modelText = note.rawText
        } else {
            await report(.translating)
            do {
                modelText = try await TranslationService.toModelLanguage(note.rawText, from: language)
            } catch let error as AgentError {
                return .failed(error)
            } catch {
                return .failed(.failed("translationFailed"))
            }
        }

        // Empty, and honestly so. This loop offers no tools — see `generate`
        // for the measurement that decided it — and naming three here made
        // the trace claim work the model never did. What the tools would have
        // computed is computed in code and handed over as context instead.
        toolsUsed = []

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
            await report(.reading(chunk: chunk.index + 1, of: chunks.count))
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
            _ = await save(noteID: noteID, modelText: modelText, grounding: modelText,
                           language: language, summary: summary, tags: tags, cards: [])
            return .skipped(reason: skipReason.isEmpty ? "Materinya belum cukup untuk dijadikan kartu." : skipReason)
        }

        await report(.checking)
        let grounding = await Self.groundingText(
            modelText: modelText, rawText: note.rawText, cardLanguage: language
        )
        let (saved, rejection) = await save(
            noteID: noteID, modelText: modelText, grounding: grounding,
            language: language, summary: summary, tags: tags, cards: collected
        )
        await report(.done)
        AppLog.agent.notice("Capture done note=\(noteID) proposed=\(collected.count) saved=\(saved)")
        await MainActor.run {
            trace(
            noteID: noteID, started: started, clock: clock, tools: toolsUsed,
            proposed: collected.count, kept: saved,
            outcome: saved == 0 ? "Semua kartu tersaring Verifier" : "\(saved) kartu dibuat"
            )
        }
        if saved == 0 { return .allRejected(rejection) }
        return dropped > 0 ? .createdPartially(cards: saved, sectionsDropped: dropped) : .created(cards: saved)
    }

    // MARK: - Model

    private func generate(
        chunk: TextChunker.Chunk,
        note: NoteSnapshot,
        store: NoteStore,
        replyIn language: Locale.Language
    ) async throws -> GeneratedCardSet {
        // No tools, and this is the most consequential decision in the file.
        //
        // Offered as tools, `searchNotes` and `findRelated` were called 54
        // times against a budget of 2. A tool cannot make the model stop: the
        // budget message is itself a tool result, so every refusal was another
        // turn in the transcript until the context window overflowed. Measured
        // repeatedly, on material of 1,200 characters, with instructions cut
        // from 5,400 to 1,700 — the loop was indifferent to both.
        //
        // The same computations still happen, in code, and their results are
        // handed to the model as context. Nothing is lost from "the tool
        // computes, the model interprets" (7): the arithmetic still belongs to
        // code, and the judgement still belongs to the model. What is lost is
        // the model choosing *when* to look, and that choice was costing every
        // note its cards.
        let context = await Self.priorContext(for: chunk, note: note, store: store)

        let session = LanguageModelSession(
            instructions: try AgentInstructions.capture(replyIn: language)
        )

        do {
            let response = try await session.respond(
                to: context + chunk.promptText,
                generating: GeneratedCardSet.self
            )
            return response.content
        } catch let error as LanguageModelSession.GenerationError {
            throw Self.mapped(error)
        }
    }

    /// What the tools would have said, computed up front.
    ///
    /// Empty when there is nothing to report, so short material is not made
    /// longer for no reason.
    private static func priorContext(
        for chunk: TextChunker.Chunk,
        note: NoteSnapshot,
        store: NoteStore
    ) async -> String {
        guard let notes = try? await store.allNotes() else { return "" }
        let others = notes.filter { $0.id != note.id }
        guard !others.isEmpty else { return "" }

        var lines: [String] = []

        let duplicates = await SimilarityService.shared.duplicates(
            of: chunk.text, among: others.map(\.modelText)
        )
        if let first = duplicates.first {
            // Named only when the name is safe to send. Unnamed, the fact
            // still tells the model what to do with it.
            let named = modelTitle(of: others[first.index]).map { ": \"\($0)\"" } ?? ""
            lines.append("The user already saved something almost identical\(named). Only make cards for what is genuinely new here.")
        }

        let related = await SimilarityService.shared.rank(chunk.text, among: others.map(\.modelText))
        let titles = related.prefix(3).compactMap { modelTitle(of: others[$0.index]) }
        if !titles.isEmpty {
            let quoted = titles.map { "\"\($0)\"" }.joined(separator: ", ")
            lines.append("Related notes the user already has: \(quoted). You may write one card that bridges them, only if the connection is real.")
        }

        guard !lines.isEmpty else { return "" }
        return contextBlock(lines)
    }

    /// A note's title as the model may read it, or nothing.
    ///
    /// `NoteSnapshot.title` is the user's own words — Indonesian for an
    /// Indonesian user — and quoting it here put Indonesian into a prompt
    /// whose material had just been translated out of it. The model does not
    /// grade a prompt part by part: one line it cannot read fails the whole
    /// request, and it fails as `unsupportedLanguageOrLocale`, which reads as
    /// though the user's own material were the problem.
    ///
    /// Measured on device, and this is the whole of stage 14's first eval run:
    /// eight of twelve cases produced no cards, every one of them logging
    /// `ctxLang id`, and every case that did produce cards logging `en` or no
    /// context at all. The material was innocent in all eight (17.5).
    ///
    /// `modelText` is the English the model already read, so a title cut from
    /// it needs no translating. Internal rather than private so the rule can
    /// be asserted directly.
    static func modelTitle(of note: NoteSnapshot) -> String? {
        let title = note.modelText
            .prefix(titleLength)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard LanguageDetector.languageOfCard(title)?.languageCode
            == TranslationService.modelLanguage.languageCode
        else { return nil }
        return title
    }

    /// Long enough to say what a note is about, short enough that three of
    /// them do not crowd out the material.
    private static let titleLength = 80

    /// The assembled block, or nothing when it is not the model's language.
    ///
    /// `modelTitle` should make this unreachable. It is here anyway because
    /// the check costs one detection and what it guards against is not a
    /// worse card but no cards at all — the failure above, which was silent
    /// until the language was logged.
    static func contextBlock(_ lines: [String]) -> String {
        let block = "Context:\n" + lines.joined(separator: "\n")
        guard LanguageDetector.language(of: block).languageCode
            == TranslationService.modelLanguage.languageCode
        else {
            AppLog.agent.error("Prior context was not the model's language; dropped")
            return ""
        }
        return block + "\n\nMaterial:\n"
    }

    /// The material in every language we hold it in, for the Verifier to
    /// match card answers against (17.1).
    ///
    /// This is the fix for the bug that made the app look monolingual. The
    /// Verifier grounds a card by looking for the answer's words in the
    /// material — but the cards are written in the user's language while
    /// `modelText` is the English translation the model read. An Indonesian
    /// answer shares no words with English material, so every correct
    /// Indonesian card was rejected as unsupported, and the only cards that
    /// survived were the ones the model happened to slip into English. The
    /// guard was quietly selecting for the one language the user did not want.
    ///
    /// Measured on device, three correct Indonesian cards and two invented
    /// ones: against `modelText` alone 0 of 3 correct cards survived; against
    /// the material in both languages 3 of 3 survived and both invented cards
    /// were still rejected. One translation per note, about 0.35 seconds.
    ///
    /// `rawText` is included because it is the same material, in the user's
    /// own words — a card grounded in what they actually saved is grounded.
    @MainActor
    private static func groundingText(
        modelText: String,
        rawText: String,
        cardLanguage: Locale.Language
    ) async -> String {
        var parts = [modelText]
        if rawText != modelText { parts.append(rawText) }

        if cardLanguage.languageCode != TranslationService.modelLanguage.languageCode {
            if let translated = try? await TranslationService.fromModelLanguage(
                modelText, to: cardLanguage
            ) {
                parts.append(translated)
            } else {
                // Not fatal: `rawText` is still in the card's language, so the
                // Verifier keeps a same-language anchor. Fewer cards survive,
                // which is why this is worth a log.
                AppLog.agent.error("Verification back-translation failed; expect more rejections")
            }
        }
        return parts.joined(separator: "\n")
    }

    /// Internal, because loop 2 fails in exactly the same ways and there is
    /// no reason for two lists of these cases to drift apart.
    static func mapped(_ error: LanguageModelSession.GenerationError) -> AgentError {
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
        /// The material in every language available, not just the model's —
        /// see `groundingText`. Kept separate from `modelText`, which stays
        /// English because similarity scoring needs it that way (7.2).
        grounding: String,
        language: Locale.Language,
        summary: String,
        tags: [String],
        cards: [GeneratedCard]
    ) async -> (saved: Int, rejection: Verifier.Rejection?) {
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Note>(predicate: #Predicate { $0.id == noteID })
        descriptor.fetchLimit = 1
        guard let note = try? context.fetch(descriptor).first else { return (0, nil) }

        note.modelText = modelText
        note.modelLanguage = language.languageCode?.identifier ?? ""
        if !summary.isEmpty { note.summary = summary }
        if !tags.isEmpty {
            // Sample notes keep their marker so the wipe button still finds them.
            let existing = note.tags.filter { $0 == SampleNotes.tag }
            note.tags = existing + Array(Set(tags.map { $0.lowercased() })).sorted()
        }

        let verdict = Verifier.review(
            cards, sourceText: grounding, language: language, existing: note.cards
        )
        let accepted = verdict.cards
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
            return (0, nil)
        }
        return (accepted.count, verdict.dominant)
    }
}
