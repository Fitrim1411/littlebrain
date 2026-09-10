//
//  NoteStore.swift
//  littlebrain
//

import SwiftData
import Foundation
import OSLog

/// A note as the agent sees it: plain values, safe to hand across actors.
///
/// `Note` itself is a `@Model` class, not `Sendable`, and `Tool.call` runs
/// off the main actor by protocol requirement. Passing models straight to a
/// tool is therefore impossible, not merely untidy — this snapshot is what
/// crosses instead.
nonisolated struct NoteSnapshot: Sendable, Equatable, Identifiable {
    let id: UUID
    let title: String
    let topic: String
    let createdAt: Date
    let tags: [String]
    let cardCount: Int

    /// What the model actually reads: English, translated where the material
    /// was not (3B.2). Similarity and the Verifier both anchor here (17.1).
    let modelText: String

    /// The user's own words, kept for display and never sent to the model
    /// when it differs from `modelText`.
    let rawText: String
}

/// One card as the agent sees it.
nonisolated struct CardSnapshot: Sendable, Equatable, Identifiable {
    let id: UUID
    let noteID: UUID
    let question: String
    let answer: String
    let topic: String
    let leitnerBox: Int
    let nextReviewAt: Date?
    let format: CardFormat
}

/// How often a topic has been forgotten.
nonisolated struct TopicRecall: Sendable, Equatable {
    let topic: String
    let reviewed: Int
    let forgotten: Int

    /// 0...1. Higher means more often forgotten.
    var forgetRate: Double {
        reviewed == 0 ? 0 : Double(forgotten) / Double(reviewed)
    }
}

/// Read-only access to the store for the agent's tools (7).
///
/// `@ModelActor` gives this its own `ModelContext` on its own actor, which is
/// what makes reading from a tool possible at all. Nothing is written here:
/// the rule that only the main app writes SwiftData (15D.1) is about avoiding
/// two writers, and this side stays a reader.
@ModelActor
actor NoteStore {
    /// Everything the agent may look at. Sample notes are included — they are
    /// real notes to the user, and hiding them would make the agent's view
    /// differ from the screen.
    func allNotes() throws -> [NoteSnapshot] {
        let notes = try modelContext.fetch(FetchDescriptor<Note>())
        return notes.map(Self.snapshot)
    }

    func note(id: UUID) throws -> NoteSnapshot? {
        var descriptor = FetchDescriptor<Note>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first.map(Self.snapshot)
    }

    /// Active cards that are due, earliest first.
    func dueCards(now: Date = Date()) throws -> [CardSnapshot] {
        let cards = try modelContext.fetch(FetchDescriptor<Card>())
        return cards
            .filter { $0.state == .active && LeitnerScheduler.isDue($0.nextReviewAt, at: now) }
            .sorted { ($0.nextReviewAt ?? .distantPast) < ($1.nextReviewAt ?? .distantPast) }
            .map(Self.snapshot)
    }

    func activeCards() throws -> [CardSnapshot] {
        try modelContext.fetch(FetchDescriptor<Card>())
            .filter { $0.state == .active }
            .map(Self.snapshot)
    }

    /// Which topics get forgotten, worst first. Free practice is excluded:
    /// it never moved the box, so counting it would distort the picture.
    func recallHistory(since: Date? = nil) throws -> [TopicRecall] {
        let logs = try modelContext.fetch(FetchDescriptor<ReviewLog>())
            .filter { $0.isScheduled && !$0.topic.isEmpty }
            .filter { log in since.map { log.reviewedAt >= $0 } ?? true }

        var reviewed: [String: Int] = [:]
        var forgotten: [String: Int] = [:]
        for log in logs {
            reviewed[log.topic, default: 0] += 1
            if log.result == .forgot { forgotten[log.topic, default: 0] += 1 }
        }

        return reviewed
            .map { TopicRecall(topic: $0.key, reviewed: $0.value, forgotten: forgotten[$0.key] ?? 0) }
            .sorted { $0.forgetRate > $1.forgetRate }
    }

    // MARK: - Mapping

    private static func snapshot(_ note: Note) -> NoteSnapshot {
        NoteSnapshot(
            id: note.id,
            title: note.displayTitle,
            topic: note.topic,
            createdAt: note.createdAt,
            tags: note.tags,
            cardCount: note.cards.count,
            // Falls back to the raw text for notes captured before the agent
            // existed. SimilarityService refuses that when it is not English,
            // which is the safe outcome rather than a silently wrong score.
            modelText: note.modelText.isEmpty ? note.rawText : note.modelText,
            rawText: note.rawText
        )
    }

    private static func snapshot(_ card: Card) -> CardSnapshot {
        CardSnapshot(
            id: card.id,
            noteID: card.note?.id ?? UUID(),
            question: card.question,
            answer: card.answer,
            topic: card.note?.topic ?? "",
            leitnerBox: card.leitnerBox,
            nextReviewAt: card.nextReviewAt,
            format: card.format
        )
    }
}
