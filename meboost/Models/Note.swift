//
//  Note.swift
//  meboost
//

import Foundation
import SwiftData

/// Where a note came from. See PROJECTC3.md section 3.
enum SourceType: String, Codable, CaseIterable {
    case safariExtension
    case screenshot
    case text
    case url
}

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
