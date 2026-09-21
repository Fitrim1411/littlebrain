//
//  CaptureAgent.swift
//  littlebrain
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
        /// The first set was thrown away for something the model can fix, and
        /// it is being asked again with the reason (2).
        case retrying
        case done

        var label: String {
            switch self {
            case .detectingLanguage: return .inAppLanguage("Membaca bahasa materi")
            case .translating: return .inAppLanguage("Menerjemahkan untuk model")
            case .reading(let chunk, let total):
                return total > 1
                    ? .inAppLanguage("Membuat kartu, bagian \(chunk) dari \(total)")
                    : .inAppLanguage("Membuat kartu")
            case .checking: return .inAppLanguage("Memeriksa kartu")
            case .retrying: return .inAppLanguage("Kartunya kurang bagus, mencoba sekali lagi")
            case .done: return .inAppLanguage("Selesai")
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
            // Backwards, and deliberately: a retry means the bar has to give
            // ground. Pretending otherwise would leave it stuck at 95% for
            // another twenty seconds, which reads as a hang.
            case .retrying: return 0.6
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
            AppLog.agent.error("Capture skipped: note \(AppLog.tag(noteID), privacy: .public) not found")
            return .failed(.failed("noteMissing"))
        }
        let availability = await MainActor.run { provider.availability }
        guard availability.isReady else { return .failed(.unavailable(availability)) }

        await report(.detectingLanguage)
        let language = LanguageDetector.language(of: note.rawText)
        AppLog.agent.notice("Capture start note=\(AppLog.tag(noteID), privacy: .public) chars=\(note.rawText.count) lang=\(language.languageCode?.identifier ?? "?", privacy: .public)")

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

        // Table rows out, headings kept. A pasted comparison table is twenty
        // lines of fragments, and they crowd real prose out of a 3,000
        // character chunk — the note that produced them came back with no
        // cards at all. `MaterialFilter` hands the text back untouched when
        // there would be nothing left, so this can only ever help.
        //
        // Filtered here rather than at `modelText` itself, which stays whole:
        // it is also the grounding the Verifier checks answers against, and
        // narrowing that would start rejecting correct cards.
        let prose = MaterialFilter.withoutTableRows(modelText)
        let chunks = TextChunker.chunks(of: prose)
        guard !chunks.isEmpty else { return .failed(.emptyInput) }

        // Say so rather than quietly losing the tail (20).
        let dropped = TextChunker.allChunkCount(of: prose) - chunks.count
        if dropped > 0 {
            AppLog.agent.notice("Capture truncated note=\(AppLog.tag(noteID), privacy: .public), \(dropped) section(s) dropped")
        }

        // Cut out of the material itself, with no model involved. See
        // `DefinitionCards` for why this one exception exists and what it
        // costs; in short, the user asked for it after three model-side
        // attempts were built, measured and reverted.
        //
        // Read from `rawText` rather than `modelText`, because the card has to
        // be in the note's language and `modelText` may be the translation.
        //
        // Cut *before* the model runs, and that placement is the point. The
        // first version cut afterwards, and a rate-limited model meant the
        // function returned before ever reaching it — the one card that needs
        // no model was the one a busy model took away. Measured: an eval run
        // where the model was busy seven times cut zero definitions from
        // material that plainly defined its terms.
        let defined = DefinitionCards.extract(from: note.rawText)
        if !defined.isEmpty {
            // The split, not only the count. This is the first of the two
            // places a card's format is decided, and a bare count never said
            // which way it went.
            let pickers = defined.filter { $0.format == .multipleChoice }.count
            AppLog.agent.notice(
                """
                Capture cut \(defined.count) definition card(s) for note=\(AppLog.tag(noteID), privacy: .public): \
                \(pickers) picker(s), \(defined.count - pickers) flashcard(s)
                """
            )
        }

        var pass: Draft
        do {
            pass = try await read(chunks, note: note, store: store, language: language,
                                  correction: "", report: report)
        } catch let error as AgentError {
            // The model is gone, and the definitions are not. Saving them beats
            // handing back a failure for material that answers itself.
            if await saveDefinitionsOnly(
                defined, noteID: noteID, modelText: modelText,
                rawText: note.rawText, language: language
            ) {
                await report(.done)
                return .created(cards: defined.count)
            }
            return .failed(error)
        } catch {
            return .failed(.failed("unexpected"))
        }

        // `defined` counts here too: material the model made nothing of can
        // still define its own terms, and that note used to come back empty.
        guard !pass.cards.isEmpty || !defined.isEmpty else {
            AppLog.agent.notice("Capture produced no cards for note=\(AppLog.tag(noteID), privacy: .public)")
            // Still saved: the translation and summary are worth keeping even
            // when no card survived, and the note must not look unprocessed.
            _ = await save(noteID: noteID, modelText: modelText, grounding: modelText,
                           language: language, summary: pass.summary, tags: pass.tags,
                           cards: [])
            return .skipped(
                reason: pass.skipReason.isEmpty
                    ? "Materinya belum cukup untuk dijadikan kartu."
                    : pass.skipReason
            )
        }

        await report(.checking)
        let grounding = await Self.groundingText(
            modelText: modelText, rawText: note.rawText, cardLanguage: language
        )
        // Definitions first, so that when there are more than five good cards
        // it is the model's that give way. That is the user's stated priority,
        // and the whole reason this path exists.
        var proposed = pass.cards.count + defined.count
        let first = await save(
            noteID: noteID, modelText: modelText, grounding: grounding,
            language: language, summary: pass.summary, tags: pass.tags,
            cards: defined + pass.cards
        )
        var saved = first.saved
        var rejection = first.rejection
        // Everything this run has written, so a later pass may rebalance it.
        var minted = Set(first.minted)

        // "result not ok -> ulang", which the loop 1 diagram has always said
        // and the code never did (2).
        //
        // Found in real use, not in a test: material about error tracking
        // produced three cards, all of them answerable with yes or no, all
        // three thrown away, and the user got nothing from two thousand words.
        // The guard was right and the outcome was still wrong.
        //
        // One retry, and only when the guard's complaint is something a model
        // can act on. The complaint is handed back in words rather than as a
        // rule appended to the instructions, because a rule appended to the
        // instructions is exactly what was measured not to work (EVAL.md,
        // percobaan 1) — this is the model being told what it just did.
        // Fired at zero for a long time, and that gate was the wrong one. One
        // surviving card is the commonest outcome by far — four notes out of
        // five in a clean run — and it never got the second attempt, because
        // the code read "nothing came back" as the only failure worth another
        // try. A note the user finishes in a single tap is not much better.
        //
        // Two rather than a larger number: it is the smallest count that makes
        // a review feel like one, and every extra pass costs the user ten to
        // twenty seconds of waiting.
        //
        // The complaint is whatever the Verifier objected to most, and when it
        // objected to nothing — the model simply wrote one card and stopped —
        // the model is told that instead. Neither message is a rule appended
        // to the instructions, which is what was measured not to work.
        // Kept asking while the note is still under the floor, rather than
        // asking exactly once.
        //
        // One retry was not enough for the format the user keeps asking for,
        // and the numbers say why. A picker is built out of the note's own
        // other answers, so **three cards is the floor before multiple choice
        // is possible at all** — and across the device runs of 11 September,
        // 11 of 15 carded notes stopped under three (EVAL.md, percobaan 11),
        // every one of them *after* the single retry had already run. The guard
        // was not wrong and the ceiling was: the model proposes plenty, most of
        // it is rejected on purpose, and one more ask is the difference between
        // a note that can carry a picker and one that cannot.
        //
        // The cost, stated rather than hidden: each pass is ten to twenty
        // seconds of model time. It is spent in the background on a note that
        // is already saved and on screen with a progress bar, and it stops the
        // moment the floor is reached — a note that gives three cards on the
        // first pass never sees a second.
        //
        // It also stops when a pass comes back with nothing. A model that found
        // no more cards in this material will not find them on the next ask
        // either, and spending ten more seconds to hear the same silence is
        // worse than stopping.
        var attempts = 1
        while saved < Self.minimumCards, attempts < Self.maximumAttempts {
            attempts += 1
            let reason = rejection
            let complaint = reason.flatMap(Self.correction(for:)) ?? Self.askForMoreCards
            let cause = reason?.rawValue ?? "tooFew"
            AppLog.agent.notice(
                "Capture attempt \(attempts) with \(saved) card(s), reason=\(cause, privacy: .public)"
            )
            await report(.retrying)
            guard let again = try? await read(chunks, note: note, store: store, language: language,
                                             correction: complaint, report: report),
                  !again.cards.isEmpty else { break }
            proposed += again.cards.count
            let result = await save(
                noteID: noteID, modelText: modelText, grounding: grounding,
                language: language, summary: again.summary.isEmpty ? pass.summary : again.summary,
                tags: again.tags.isEmpty ? pass.tags : again.tags, cards: again.cards,
                minted: minted
            )
            // Added, not assigned. An earlier pass may already have saved a
            // card, and overwriting the count here would report one card for a
            // note that now holds two.
            saved += result.saved
            minted.formUnion(result.minted)
            rejection = result.rejection ?? rejection
        }

        await report(.done)
        AppLog.agent.notice("Capture done note=\(AppLog.tag(noteID), privacy: .public) proposed=\(proposed) saved=\(saved)")
        await MainActor.run {
            trace(
            noteID: noteID, started: started, clock: clock, tools: toolsUsed,
            proposed: proposed, kept: saved,
            outcome: Self.traceOutcome(saved: saved, rejection: rejection)
            )
        }
        if saved == 0 { return .allRejected(rejection) }
        return dropped > 0 ? .createdPartially(cards: saved, sectionsDropped: dropped) : .created(cards: saved)
    }

    /// The floor the retry aims for.
    ///
    /// Was two, on the reasoning that a review of one card is barely a review.
    /// True, and not the whole rule: the user asks for both formats on a note,
    /// and **two cards cannot produce a picker.** Three options need the answer
    /// plus two others, and a two-card note has exactly one other, so a note
    /// that stopped at the old floor was guaranteed to be flashcards only.
    ///
    /// Three is where the floor and the format rule agree. It costs the notes
    /// that land on two an extra pass — ten to twenty seconds — and buys the
    /// multiple choice that could not otherwise exist.
    static let minimumCards = 3

    /// How many times the material may be read in one capture, first pass
    /// included.
    ///
    /// **Tried at three on 14 September and put back to two the same day.** The
    /// reasoning was sound and the measurement was not kind (EVAL.md, percobaan
    /// 12): a picker needs three cards on the note, two passes left 11 of 15
    /// notes under that, so a third ask should have helped.
    ///
    /// What happened on device instead. The first five materials took 61, 26,
    /// 60, 29 and 19 seconds — the extra passes did run — and kept two, two,
    /// three, zero and zero cards, every discard a yes/no or an invention the
    /// Verifier was right to refuse. Then the sixth material and the three
    /// after it failed in a second and a half each with `.busy`, which is
    /// `rateLimited` or `concurrentRequests`: up to fifteen model sessions in
    /// three minutes is more than the device allows, and the one-second retry
    /// in `generateRetryingWhenBusy` cannot clear a limit that stays. Four
    /// materials produced nothing for a reason that had nothing to do with
    /// them.
    ///
    /// So a third pass buys cards the Verifier throws away, at twenty seconds
    /// each, and risks telling the *next* note to try again later. Two.
    static let maximumAttempts = 2

    /// What the trace row says happened.
    ///
    /// The row beneath it already reads "1 lolos dari 6", so the count is not
    /// the missing half — the reason is. This used to say only "Semua kartu
    /// tersaring Verifier" while the reason sat in a variable one line away,
    /// and on the screen the demo actually opens (15I.3 step 2) that reads as
    /// the app having failed rather than as the guard having worked. The two
    /// are the same event and the opposite impression.
    ///
    /// **The reason is named whenever anything was thrown away, not only when
    /// everything was.** Naming it only at zero was the more common half left
    /// silent: a note that keeps one card of six is the ordinary outcome, and
    /// it is the one where the user asks why. They had to open the log viewer
    /// and read OSLog to find an answer the app already held — a dead end on
    /// the screen built to explain the agent (20).
    ///
    /// Worded through `Outcome.cause` rather than beside it, so the note
    /// screen and the trace can never come to disagree about why.
    static func traceOutcome(saved: Int, rejection: Verifier.Rejection?) -> String {
        let cause = Outcome.cause(rejection)
        guard saved > 0 else { return .inAppLanguage("Semua tersaring Verifier: \(cause)") }
        guard rejection != nil else { return .inAppLanguage("\(saved) kartu dibuat") }
        return .inAppLanguage("\(saved) kartu dibuat. Sisanya tersaring: \(cause)")
    }

    /// What to say when the Verifier objected to nothing and the model just
    /// wrote too few. Deliberately does not ask for "an idea the earlier cards
    /// did not cover": that exact phrasing was measured pushing the model into
    /// inventing, because material whose ideas are used up has none left to
    /// find. Repeats are the duplicate rule's job, and it checks rather than
    /// asks.
    static let askForMoreCards = "Only one card from this material survived checking. Write more cards from the same material, each about something it actually states."

    /// Saves the definition cards on their own, for when the model never got
    /// to run. Returns whether any survived.
    ///
    /// `rawText` is the grounding here rather than the full `groundingText`,
    /// which wants a summary the model never produced. These answers are
    /// copied from the material word for word, so the material itself is all
    /// rule 1 needs.
    private func saveDefinitionsOnly(
        _ cards: [GeneratedCard],
        noteID: UUID,
        modelText: String,
        rawText: String,
        language: Locale.Language
    ) async -> Bool {
        guard !cards.isEmpty else { return false }
        let result = await save(
            noteID: noteID, modelText: modelText, grounding: rawText,
            language: language, summary: "", tags: [], cards: cards
        )
        if result.saved > 0 {
            AppLog.agent.notice(
                "Capture saved \(result.saved) definition card(s) without the model, note=\(AppLog.tag(noteID), privacy: .public)"
            )
        }
        return result.saved > 0
    }

    /// What to tell the model about its own last attempt, or nothing when the
    /// complaint is not something a second try can fix.
    ///
    /// English, because that is what the model reads (3B.2, 17.5). Written as
    /// an observation about what just happened rather than as a rule, since a
    /// rule in the instructions was measured not to change the behaviour at
    /// all — the ban on yes/no cards was already there, and the run after it
    /// was tightened produced six of them (EVAL.md).
    static func correction(for rejection: Verifier.Rejection) -> String? {
        switch rejection {
        case .guessableAnswer:
            return "Your last attempt was rejected: every answer was just yes or no, which can be guessed. Ask what, why or how, and make each answer a fact taken from the material."
        case .answerRepeatsQuestion:
            return "Your last attempt was rejected: each answer only repeated its own question. The answer must supply what the question asks for."
        // Reworded after the rejected cards were finally looked at rather
        // than counted. The commonest card this rule kills is not an invented
        // one — it is a faithful paraphrase: material reading "keeps recently
        // used data close by" answered "To improve data retrieval by storing
        // frequently accessed items", which is correct and shares one word
        // with the source. Telling the model to stop inventing does not fix a
        // card that invented nothing. Telling it to borrow the wording does.
        case .answerNotInSource:
            return "Your last attempt was rejected: the answers could not be found in the material. Answer in the material's own words wherever it supplies them, rather than rewording what it says."
        case .duplicateWithinBatch:
            return "Your last attempt was rejected: the cards repeated each other. Cover different ideas from the material."
        // Named apart from the one above, because the model cannot see what it
        // did wrong from that wording: the questions genuinely were different,
        // and it is the answers that were not.
        case .duplicateAnswer:
            return "Your last attempt was rejected: two cards gave the same answer, asked in different words. Each card must be about a different fact in the material, not the same fact reworded."
        case .questionTooLong:
            return "Your last attempt was rejected: the questions were too long. Keep every question under 120 characters."
        case .tooFewOptions, .answerNotAmongOptions, .repeatedOption:
            return "Your last attempt was rejected: the multiple choice options were wrong. Give at least three different options, one of which is exactly the correct answer."
        case .wrongLanguage:
            return "Your last attempt was rejected: the cards were written in the wrong language. Follow the language rule in the instructions for every field."
        case .reversibleComparison:
            return "Your last attempt was rejected: the questions asked which of several things was the largest, the fastest, or more than another. Those reverse easily and cannot be checked. Ask what something is, what it does, or why it happens instead."
        case .quantityWithoutANumber:
            return "Your last attempt was rejected: a question asked how much or how many, and the answer was the name of a concept instead of an amount. If the material gives a number, ask for it and answer with it. If it only names something, ask what that thing is called instead."
        case .perishableAnswer:
            return "Your last attempt was rejected: the answers were prices or clock times. Those stop being true and are looked up, not learned. Ask about the ideas in the material, and skip it entirely if it holds nothing but a schedule or a price list."
        // Nothing a second attempt changes: the material genuinely repeats a
        // note the user already has, or there were simply more than five good
        // cards, which is not a failure at all.
        case .duplicateOfExisting, .overCardLimit, .emptyField:
            return nil
        }
    }

    /// One pass over the material.
    struct Draft {
        var cards: [GeneratedCard] = []
        var summary = ""
        var tags: [String] = []
        var skipReason = ""
    }

    /// Reads every section once. `correction` is empty on the first pass and
    /// carries the Verifier's complaint on the retry.
    private func read(
        _ chunks: [TextChunker.Chunk],
        note: NoteSnapshot,
        store: NoteStore,
        language: Locale.Language,
        correction: String,
        report: @Sendable (Stage) async -> Void
    ) async throws -> Draft {
        var draft = Draft()
        for chunk in chunks {
            if correction.isEmpty {
                await report(.reading(chunk: chunk.index + 1, of: chunks.count))
            }
            do {
                let set = try await generateRetryingWhenBusy(
                    chunk: chunk, note: note, store: store,
                    replyIn: language, correction: correction
                )
                if draft.summary.isEmpty { draft.summary = set.summary }
                draft.tags.append(contentsOf: set.tags)
                draft.cards.append(contentsOf: set.cards)
                if set.cards.isEmpty, draft.skipReason.isEmpty { draft.skipReason = set.skipReason }
            } catch let error as AgentError {
                // One bad section does not lose the others.
                AppLog.agent.error("Chunk \(chunk.index) failed: \(error.logLabel, privacy: .public)")
                if chunks.count == 1 { throw error }
            } catch {
                if chunks.count == 1 { throw AgentError.failed("unexpected") }
            }
        }
        return draft
    }

    /// One retry on `.busy`, and only on `.busy`.
    ///
    /// Rate limiting is the one failure whose own message tells the user to do
    /// what this code can do itself — "coba lagi sebentar". It clears in about
    /// a second, and it fires precisely when several captures land at once:
    /// `processPending` starts every queued note in its own task, so three
    /// notes shared into a closed app become three concurrent sessions that
    /// defeat one another (`concurrentRequests`), and all three fail together.
    /// Measured on device, not assumed — five `busy` failures in one run.
    ///
    /// Once, not a loop, and it is the only error retried here. Everything
    /// else is either permanent or already handled by the Verifier's own
    /// second attempt, and a model still busy a second later means something
    /// longer is wrong — better said than hidden behind a spinner.
    private func generateRetryingWhenBusy(
        chunk: TextChunker.Chunk,
        note: NoteSnapshot,
        store: NoteStore,
        replyIn language: Locale.Language,
        correction: String
    ) async throws -> GeneratedCardSet {
        do {
            return try await generate(
                chunk: chunk, note: note, store: store,
                replyIn: language, correction: correction
            )
        } catch AgentError.busy {
            AppLog.agent.notice("Model busy, retrying chunk \(chunk.index) once")
            // `try?`: a cancelled sleep must not become a second error class
            // for `read` to sort out. The retry below fails fast anyway.
            try? await Task.sleep(for: .seconds(1))
            return try await generate(
                chunk: chunk, note: note, store: store,
                replyIn: language, correction: correction
            )
        }
    }

    // MARK: - Model

    private func generate(
        chunk: TextChunker.Chunk,
        note: NoteSnapshot,
        store: NoteStore,
        replyIn language: Locale.Language,
        correction: String = ""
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

        // The complaint goes first, where a short instruction is read, rather
        // than after two thousand words of material.
        let preface = correction.isEmpty ? "" : correction + "\n\n"

        do {
            let response = try await session.respond(
                to: preface + context + chunk.promptText,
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
        cards: [GeneratedCard],
        /// Cards this same run has already written, by id.
        ///
        /// They are the note's own cards by the time a later pass gets here,
        /// and `FormatBalancer` is allowed to rewrite them — which cards from
        /// *before* this run are not. See the call below.
        minted: Set<UUID> = []
    ) async -> (saved: Int, rejection: Verifier.Rejection?, minted: [UUID]) {
        let context = ModelContext(container)
        var descriptor = FetchDescriptor<Note>(predicate: #Predicate { $0.id == noteID })
        descriptor.fetchLimit = 1
        guard let note = try? context.fetch(descriptor).first else { return (0, nil, []) }

        note.modelText = modelText
        note.modelLanguage = language.languageCode?.identifier ?? ""
        // Never over the user's own. They can edit the summary, and this runs
        // again every time "Buat kartu lagi" is tapped — which is exactly what
        // someone does after fixing the note's text (20).
        //
        // And never in the wrong language: the summary is the note's title on
        // every screen, and it came back English on Indonesian material. See
        // `Verifier.isUsableSummary`. Refused rather than repaired — the note
        // then shows the first line of the user's own text.
        if !note.summaryEdited, Verifier.isUsableSummary(summary, language: language) {
            note.summary = summary
        }
        if !tags.isEmpty {
            // Sample notes keep their marker so the wipe button still finds them.
            let existing = note.tags.filter { $0 == SampleNotes.tag }
            note.tags = existing + Array(Set(tags.map { $0.lowercased() })).sorted()
        }

        let verdict = Verifier.review(
            cards, sourceText: grounding, language: language, existing: note.cards
        )
        let accepted = verdict.cards

        // Both formats on one note, built from the note's own accepted cards.
        // See `FormatBalancer` for why this is not asked of the model, and for
        // the one thing it cannot check.
        //
        // The cards already on the note count as well. This runs once per pass,
        // and a note reaches its third card on the retry more often than on the
        // first pass — passing only the new ones asked for a picker to be built
        // out of two answers when the note had three.
        //
        // **What this run wrote itself is rewritable; what it found is not.**
        // Both were `existing` before, which meant only the newest batch could
        // become a picker: a note built as one card then two could reach a
        // target of two pickers and was handed at most one, because the card
        // from the first pass was treated as one the user might already be
        // reviewing. Seconds old, in a run that has not finished, on a note
        // whose cards nobody has seen yet — the reason for protecting an older
        // card is real and does not reach these.
        let onTheNote = note.cards.filter { $0.state == .active }
        let mine = onTheNote.filter { minted.contains($0.id) }
        let older = onTheNote.filter { !minted.contains($0.id) }
        let rebalanced = FormatBalancer.balance(accepted + mine, existing: older)
        if rebalanced.any {
            AppLog.agent.notice(
                """
                Rebalanced note=\(AppLog.tag(noteID), privacy: .public): \(rebalanced.toChoice) to choice, \
                \(rebalanced.toFlashcard) to flashcard
                """
            )
        }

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
            return (0, nil, [])
        }
        return (accepted.count, verdict.dominant, accepted.map(\.id))
    }
}
