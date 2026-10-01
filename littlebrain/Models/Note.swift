//
//  Note.swift
//  littlebrain
//

import Foundation
import SwiftData

/// Every stored property has a default where it is declared, and every
/// relationship is optional: CloudKit refuses to mirror a schema without both
/// (15J.5). The init still sets each one.
@Model
final class Note {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var sourceType: SourceType = SourceType.text
    var sourceURL: URL?
    var rawText: String = ""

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

    var summary: String = ""

    /// True once the user has written the summary themselves.
    ///
    /// Additive with a default, which is what lets it migrate on its own
    /// (see `AppMigrationPlan`).
    ///
    /// Two things read it, and both are the same idea: the user's own words
    /// outrank anything the app worked out. `materialLabel` prefers this
    /// summary over the subject it can find in the material, and the capture
    /// agent stops overwriting the summary once this is true — otherwise
    /// "Buat kartu lagi" would quietly replace what the user typed, half a
    /// minute after they typed it.
    var summaryEdited: Bool = false

    var tags: [String] = []

    /// Deleting a note deletes its cards; review logs survive (see 15D.6).
    ///
    /// Optional only because CloudKit demands it. Renamed so `cards` below can
    /// keep meaning what every caller means by it: a list, possibly empty.
    @Relationship(deleteRule: .cascade, originalName: "cards", inverse: \Card.note)
    var storedCards: [Card]? = []

    var cards: [Card] {
        get { storedCards ?? [] }
        set { storedCards = newValue }
    }

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        sourceType: SourceType,
        sourceURL: URL? = nil,
        rawText: String,
        modelText: String = "",
        modelLanguage: String = "",
        summary: String = "",
        summaryEdited: Bool = false,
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
        self.summaryEdited = summaryEdited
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

    /// What a card says it came from, short enough to sit under a question.
    ///
    /// A card on its own says nothing about which material it belongs to, and
    /// a review mixes cards from every note the user has — so a question can
    /// arrive with no idea what subject it is even about. The three surfaces
    /// that ask a question all carry this line now, and all three take it from
    /// here so they cannot word it differently.
    ///
    /// The subject when the material names one — "Docker", not "Docker adalah
    /// platform untuk menjalankan aplikasi di dalam container". What counts as
    /// naming one, and why nothing cheaper is trusted to guess it, is in
    /// `DefinitionCards.subject`.
    ///
    /// Otherwise the title, which is never wrong and only long. `displayTitle`
    /// runs to 80 characters — a whole sentence, right in the notes list and
    /// far too long in a banner — so it is cut at a word rather than mid-word:
    /// "Wi-Fi mengirim da…" reads as a glitch, "Wi-Fi mengirim…" reads as a
    /// title that was shortened.
    var materialLabel: String {
        // The user's own words first, and they are not second-guessed. Someone
        // who renamed this note wrote that name for the note as a whole, which
        // is more than any rule reading one sentence of the material can know.
        if summaryEdited, !summary.isEmpty { return shortened(summary) }
        if let subject = DefinitionCards.subject(of: rawText) { return subject }
        return shortened(displayTitle)
    }

    /// Cut at a word, never mid-word.
    private func shortened(_ text: String) -> String {
        guard text.count > 48 else { return text }
        let clipped = text.prefix(48)
        guard let space = clipped.lastIndex(of: " ") else { return String(clipped) + "…" }
        return String(clipped[..<space]) + "…"
    }

    /// Groups review history so forgetting patterns show up across cards (13).
    /// The sample marker is a label, not a topic.
    var topic: String {
        tags.first { $0 != SampleNotes.tag } ?? ""
    }

    /// Seeded on first launch so the app is not empty on day one (15E.2).
    var isSample: Bool { tags.contains(SampleNotes.tag) }
}
