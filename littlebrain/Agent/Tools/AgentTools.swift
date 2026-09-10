//
//  AgentTools.swift
//  littlebrain
//

import FoundationModels
import SwiftData
import Foundation
import OSLog

/// The five tools the model may call (7).
///
/// Every one of them obeys the same split: **the tool computes, the model
/// interprets.** Similarity is measured here, due dates are counted here,
/// forgetting rates are tallied here. What the model does with the result is
/// its own business.
///
/// Two constraints from the `Tool` protocol shaped all of them:
///
/// - `Tool` is `Sendable` and `call` is `@concurrent`, so a tool cannot hold a
///   `ModelContext` or hand `Note` objects around. They hold a `NoteStore`
///   actor instead and deal only in snapshots.
/// - Output must be `PromptRepresentable`, so each returns a `String` the
///   model can read. Compact, and never the full text of a note — that would
///   spend the context window on material the model already has.

/// A tool-call budget shared by one session's tools.
///
/// `GenerationOptions` has no tool-call limit, so nothing stops a model that
/// keeps calling tools until the transcript fills the context window. Measured
/// on device: the single word "Router." took 53 seconds and came back as
/// `exceededContextWindowSize`. Seven characters cannot overflow a context —
/// the loop did.
///
/// An actor because tools are `Sendable` and `call` is `@concurrent`, so the
/// counter is genuinely shared across concurrent calls.
actor ToolBudget {
    private var remaining: Int
    private(set) var callsMade: [String] = []

    init(limit: Int) { remaining = limit }

    /// Returns false once the budget is gone, so the tool can tell the model
    /// to stop asking and answer with what it has.
    func consume(_ toolName: String) -> Bool {
        callsMade.append(toolName)
        guard remaining > 0 else { return false }
        remaining -= 1
        return true
    }

    static let exhausted = "Tool budget spent. Do not call any more tools; answer with what you already have."
}

// MARK: - extractContent

/// "Isi materi ini apa?" — the one tool with no store behind it.
struct ExtractContentTool: Tool {
    let name = "extractContent"
    let description = "Read the material the user just saved. Call this first, once."

    /// The text is already in hand; the tool exists so the model asks for it
    /// deliberately rather than having it prepended to every prompt.
    let material: String
    let budget: ToolBudget

    @Generable
    struct Arguments {
        @Guide(description: "Always true. This tool takes no real input.")
        var confirm: Bool
    }

    func call(arguments: Arguments) async throws -> String {
        guard await budget.consume(name) else { return ToolBudget.exhausted }
        AppLog.agent.notice("Tool extractContent, chars=\(material.count)")
        guard !material.isEmpty else { return "The material is empty." }
        return material
    }
}

// MARK: - searchNotes

/// "Sudah pernah simpan soal ini?" — near-verbatim matches only (7.1).
struct SearchNotesTool: Tool {
    let name = "searchNotes"
    let description = """
        Check whether the user has already saved this material. \
        Returns only near-identical notes, not merely related ones.
        """

    let store: NoteStore
    let similarity: SimilarityService
    let budget: ToolBudget

    @Generable
    struct Arguments {
        @Guide(description: "The material to look for, or a sentence from it.")
        var text: String
    }

    func call(arguments: Arguments) async throws -> String {
        guard await budget.consume(name) else { return ToolBudget.exhausted }
        let notes = try await store.allNotes()
        guard !notes.isEmpty else { return "No notes saved yet." }

        let matches = await similarity.duplicates(
            of: arguments.text,
            among: notes.map(\.modelText)
        )
        AppLog.agent.notice("Tool searchNotes, notes=\(notes.count), matches=\(matches.count)")

        guard !matches.isEmpty else { return "Nothing like this is saved yet." }
        let lines = matches.map { match in
            let note = notes[match.index]
            return "- \"\(note.title)\" saved \(Self.relative(note.createdAt)), \(note.cardCount) cards"
        }
        return "Already saved:\n" + lines.joined(separator: "\n")
    }

    private static func relative(_ date: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: date, to: Date()).day ?? 0
        switch days {
        case 0: return "today"
        case 1: return "yesterday"
        default: return "\(days) days ago"
        }
    }
}

// MARK: - findRelated

/// "Nyambung dengan catatan mana?" — a ranked shortlist, never a verdict.
///
/// Calibration showed same-topic and different-topic bands overlap (7.1), so
/// this deliberately does not decide. It returns the five closest and says
/// how close, and the model judges which are genuinely connected.
struct FindRelatedTool: Tool {
    let name = "findRelated"
    let description = """
        Find earlier notes that may connect to this material. \
        Results are ranked candidates, not confirmed matches — judge them yourself.
        """

    let store: NoteStore
    let similarity: SimilarityService
    /// Excluded from its own results when the note is already saved.
    let excludingNoteID: UUID?
    let budget: ToolBudget

    @Generable
    struct Arguments {
        @Guide(description: "The material to find connections for.")
        var text: String
    }

    func call(arguments: Arguments) async throws -> String {
        guard await budget.consume(name) else { return ToolBudget.exhausted }
        let notes = try await store.allNotes().filter { $0.id != excludingNoteID }
        guard !notes.isEmpty else { return "No other notes to compare against." }

        let ranked = await similarity.rank(arguments.text, among: notes.map(\.modelText))
        AppLog.agent.notice("Tool findRelated, notes=\(notes.count), candidates=\(ranked.count)")

        guard !ranked.isEmpty else { return "No related notes found." }
        let lines = ranked.map { match in
            let note = notes[match.index]
            return String(format: "- \"%@\" (topic: %@, closeness %.2f)", note.title, note.topic, match.score)
        }
        return "Possibly related, closest first:\n" + lines.joined(separator: "\n")
    }
}

// MARK: - getReviewDue

/// "Apa yang jatuh tempo hari ini?" — the scheduling loop's starting point.
struct ReviewDueTool: Tool {
    let name = "getReviewDue"
    let description = "List the cards that are due for review now, earliest first."

    let store: NoteStore

    @Generable
    struct Arguments {
        @Guide(description: "Maximum number of cards to list. Use 20 unless told otherwise.")
        var limit: Int
    }

    func call(arguments: Arguments) async throws -> String {
        let due = try await store.dueCards()
        AppLog.agent.notice("Tool getReviewDue, due=\(due.count)")
        guard !due.isEmpty else { return "Nothing is due right now." }

        let limit = max(1, min(arguments.limit, 50))
        let lines = due.prefix(limit).map { card in
            "- [box \(card.leitnerBox)] \(card.topic): \(card.question)"
        }
        let more = due.count > limit ? "\n(\(due.count - limit) more not listed)" : ""
        return "\(due.count) cards due:\n" + lines.joined(separator: "\n") + more
    }
}

// MARK: - getRecallHistory

/// "Topik mana yang sering dilupakan?" — counted here, weighed by the model.
struct RecallHistoryTool: Tool {
    let name = "getRecallHistory"
    let description = """
        Show which topics the user forgets most often, worst first. \
        Free practice is excluded because it never moves the Leitner box.
        """

    let store: NoteStore

    @Generable
    struct Arguments {
        @Guide(description: "How many days back to look. Use 30 unless told otherwise.")
        var days: Int
    }

    func call(arguments: Arguments) async throws -> String {
        let days = max(1, min(arguments.days, 365))
        let since = Calendar.current.date(byAdding: .day, value: -days, to: Date())
        let history = try await store.recallHistory(since: since)
        AppLog.agent.notice("Tool getRecallHistory, days=\(days), topics=\(history.count)")

        guard !history.isEmpty else { return "No review history yet." }
        let lines = history.map { topic in
            String(format: "- %@: forgotten %d of %d (%.0f%%)",
                   topic.topic, topic.forgotten, topic.reviewed, topic.forgetRate * 100)
        }
        return "Recall over the last \(days) days:\n" + lines.joined(separator: "\n")
    }
}
