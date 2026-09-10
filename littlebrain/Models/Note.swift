//
//  Note.swift
//  littlebrain
//

import Foundation
import SwiftData

@Model
final class Note {
    var id: UUID
    var createdAt: Date
    var sourceType: SourceType
    var sourceURL: URL?
    var rawText: String

    /// The text the model actually read, English (3B.2). Empty until the
    /// capture agent has run.
    ///
    /// The Verifier matches card answers against this, not `rawText`: cards
    /// made from a translation cannot be checked against the original, and
    /// checking against the original would reject correct cards (17.1).
    /// Similarity anchors here too, since `NLEmbedding` has no Indonesian.
    var modelText: String = ""

    /// Language of `rawText`, as detected at capture. Decides whether the
    /// material needed translating, and which language the cards come back in.
    var modelLanguage: String = ""

    var summary: String
    var tags: [String]

    /// Deleting a note deletes its cards; review logs survive (see 15D.6).
    @Relationship(deleteRule: .cascade, inverse: \Card.note)
    var cards: [Card]

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        sourceType: SourceType,
        sourceURL: URL? = nil,
        rawText: String,
        modelText: String = "",
        modelLanguage: String = "",
        summary: String = "",
        tags: [String] = [],
        cards: [Card] = []
    ) {
        self.id = id
        self.createdAt = createdAt
        self.sourceType = sourceType
        self.sourceURL = sourceURL
        self.rawText = rawText
        self.modelText = modelText
        self.modelLanguage = modelLanguage
        self.summary = summary
        self.tags = tags
        self.cards = cards
    }
}

extension Note {
    /// The agent writes summaries at stage 11. Until then the first line that
    /// reads like a sentence stands in as the title — OCR starts at the status
    /// bar, so "10.07 4" and "AI Mode" would otherwise become the title. This
    /// only picks what to show; `rawText` is never touched.
    var displayTitle: String {
        guard summary.isEmpty else { return String(summary.prefix(80)) }
        let lines = rawText
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let sentence = lines.first { $0.count >= 25 && $0.contains(" ") }
        guard let title = sentence ?? lines.first else { return "Tanpa judul" }
        return String(title.prefix(80))
    }

    /// Groups review history so forgetting patterns show up across cards (13).
    /// The sample marker is a label, not a topic.
    var topic: String {
        tags.first { $0 != SampleNotes.tag } ?? ""
    }

    /// Seeded on first launch so the app is not empty on day one (15E.2).
    var isSample: Bool { tags.contains(SampleNotes.tag) }
}
