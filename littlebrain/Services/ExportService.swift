//
//  ExportService.swift
//  littlebrain
//

import SwiftData
import Foundation
import OSLog

/// Everything the app holds, as JSON the user can keep (15H.5, 19).
///
/// Two jobs, and the second is the one that matters. It is a way to inspect a
/// demo afterwards — but it is also the answer to "what happens to my notes if
/// I stop using this". On its own the data only ever goes to the user's own
/// iCloud (15J.5), where only this app can use it; this is how the user takes
/// it anywhere else.
///
/// Written to a file rather than returned as a string: a store of any size
/// makes a string too large to hand around, and a file is what a share sheet
/// wants anyway.
enum ExportService {
    struct Export: Codable {
        let exportedAt: Date
        let notes: [ExportedNote]
        let traces: [ExportedTrace]
    }

    struct ExportedNote: Codable {
        let id: UUID
        let createdAt: Date
        let summary: String
        let tags: [String]
        let rawText: String
        let cards: [ExportedCard]
    }

    struct ExportedCard: Codable {
        let id: UUID
        let format: String
        let state: String
        let question: String
        let answer: String
        let explanation: String
        let options: [String]
        let leitnerBox: Int
        let nextReviewAt: Date?
        /// Which instructions produced it, so a card's quality can be traced
        /// back to the version that wrote it (15H.4).
        let instructionsVersion: String
        let reviews: [ExportedReview]
    }

    struct ExportedReview: Codable {
        let reviewedAt: Date
        let result: String
        let surface: String
        let isScheduled: Bool
    }

    struct ExportedTrace: Codable {
        let startedAt: Date
        let loop: String
        let duration: Double
        let toolCalls: [String]
        let cardsProposed: Int
        let cardsKept: Int
        let instructionsVersion: String
        let outcome: String
        let reasons: [String]
    }

    /// Writes the export and returns where it went.
    @MainActor
    static func write(context: ModelContext) throws -> URL {
        let payload = try build(context: context)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601

        let stamp = Date().formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("littlebrain-\(stamp).json")
        try encoder.encode(payload).write(to: url, options: .atomic)

        // Counts, never content (16).
        AppLog.scheduler.notice(
            "Exported \(payload.notes.count) notes, \(payload.traces.count) traces"
        )
        return url
    }

    /// Separate from `write` so a test can check the shape without touching
    /// the file system.
    @MainActor
    static func build(context: ModelContext) throws -> Export {
        let notes = try context.fetch(
            FetchDescriptor<Note>(sortBy: [SortDescriptor(\.createdAt)])
        )
        let traces = try context.fetch(
            FetchDescriptor<AgentTrace>(sortBy: [SortDescriptor(\.startedAt)])
        )

        return Export(
            exportedAt: Date(),
            notes: notes.map { note in
                ExportedNote(
                    id: note.id, createdAt: note.createdAt, summary: note.summary,
                    tags: note.tags, rawText: note.rawText,
                    cards: note.cards
                        .sorted { $0.question < $1.question }
                        .map { card in
                            ExportedCard(
                                id: card.id,
                                format: card.format == .flashcard ? "flashcard" : "multipleChoice",
                                state: String(describing: card.state),
                                question: card.question, answer: card.answer,
                                explanation: card.explanation, options: card.options,
                                leitnerBox: card.leitnerBox, nextReviewAt: card.nextReviewAt,
                                instructionsVersion: card.instructionsVersion,
                                reviews: card.reviewLogs
                                    .sorted { $0.reviewedAt < $1.reviewedAt }
                                    .map {
                                        ExportedReview(
                                            reviewedAt: $0.reviewedAt,
                                            result: String(describing: $0.result),
                                            surface: String(describing: $0.surface),
                                            isScheduled: $0.isScheduled
                                        )
                                    }
                            )
                        }
                )
            },
            traces: traces.map {
                ExportedTrace(
                    startedAt: $0.startedAt, loop: $0.loop, duration: $0.duration,
                    toolCalls: $0.toolCalls, cardsProposed: $0.cardsProposed,
                    cardsKept: $0.cardsKept, instructionsVersion: $0.instructionsVersion,
                    outcome: $0.outcome, reasons: $0.reasons
                )
            }
        )
    }
}
