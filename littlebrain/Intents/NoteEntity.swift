//
//  NoteEntity.swift
//  littlebrain
//

import AppIntents
import SwiftData
import Foundation

/// A note as Siri and Shortcuts see it (16).
///
/// A value, not the `@Model`. `Note` is neither `Sendable` nor safe to hand to
/// another process, and the intent system copies whatever it is given across
/// process boundaries. What travels here is a summary and an id; anything
/// wanting the full text goes back through the store.
struct NoteEntity: AppEntity, Identifiable {
    let id: UUID
    let title: String
    let cardCount: Int
    let createdAt: Date

    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: "Catatan", numericFormat: "\(placeholder: .int) catatan"
    )

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: cardCount == 0 ? "Belum ada kartu" : "\(cardCount) kartu"
        )
    }

    static let defaultQuery = NoteEntityQuery()

    init(_ note: Note) {
        id = note.id
        title = note.displayTitle
        cardCount = note.cards.count
        createdAt = note.createdAt
    }
}

/// How Shortcuts finds notes to offer.
///
/// `EntityStringQuery` rather than the plain kind, so "cari catatan tentang
/// WiFi" can match on words instead of only on a picked row.
struct NoteEntityQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [NoteEntity] {
        try fetch { note in identifiers.contains(note.id) }
    }

    func entities(matching string: String) async throws -> [NoteEntity] {
        let needle = string.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        return try fetch { note in
            note.displayTitle.lowercased().contains(needle)
                || note.rawText.lowercased().contains(needle)
                || note.tags.contains { $0.lowercased().contains(needle) }
        }
    }

    func suggestedEntities() async throws -> [NoteEntity] {
        try fetch { _ in true }
    }

    /// Newest first, and capped. Shortcuts renders every row it is given, and
    /// a store of two hundred notes would make the picker unusable.
    static let suggestionLimit = 20

    /// Filtered in memory rather than in a `#Predicate`, because the matches
    /// above reach into `tags` and `displayTitle` — a computed property that
    /// SwiftData cannot query on.
    private func fetch(_ include: (Note) -> Bool) throws -> [NoteEntity] {
        guard let container = AppContainer.storeOrNil else { return [] }
        let context = ModelContext(container)
        let notes = try context.fetch(
            FetchDescriptor<Note>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        )
        return notes.filter(include).prefix(Self.suggestionLimit).map(NoteEntity.init)
    }
}
