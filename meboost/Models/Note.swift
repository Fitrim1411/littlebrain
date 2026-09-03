//
//  Note.swift
//  meboost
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
        summary: String = "",
        tags: [String] = [],
        cards: [Card] = []
    ) {
        self.id = id
        self.createdAt = createdAt
        self.sourceType = sourceType
        self.sourceURL = sourceURL
        self.rawText = rawText
        self.summary = summary
        self.tags = tags
        self.cards = cards
    }
}

extension Note {
    /// The agent writes summaries at stage 11. Until then the first line of
    /// the captured text stands in as the title.
    var displayTitle: String {
        let source = summary.isEmpty ? rawText : summary
        let firstLine = source
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return firstLine.isEmpty ? "Tanpa judul" : String(firstLine.prefix(80))
    }

    /// Seeded on first launch so the app is not empty on day one (15E.2).
    var isSample: Bool { tags.contains(SampleNotes.tag) }
}
