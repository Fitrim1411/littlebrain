//
//  WidgetSnapshot.swift
//  littlebrain
//

import Foundation
import OSLog

/// What the widget is allowed to know (15D.1, 15F).
///
/// A widget is an extension, and extensions never open the store — the rule
/// that keeps one writer over one database. The notification solves this by
/// carrying its cards in `userInfo`; a widget has no such envelope, so the
/// main app leaves one behind in the App Group instead.
///
/// Small on purpose. Enough to ask a question and record an answer, nothing
/// more: a widget that held the whole store would be a second copy going
/// stale in the background.
nonisolated struct WidgetSnapshot: Codable, Sendable, Equatable {
    /// The cards due now, soonest first, already capped.
    let cards: [WidgetCard]
    /// Everything due, including what did not fit — so the widget can say
    /// "3 lagi" rather than pretend the list is the whole story.
    let dueCount: Int
    let updatedAt: Date

    static let empty = WidgetSnapshot(cards: [], dueCount: 0, updatedAt: .distantPast)

    /// Three is what a small widget can show one at a time without the user
    /// running out before the app next writes.
    static let maximumCards = 3

    /// How long an option may be before it truncates on a medium widget.
    /// See `WidgetCard.fitsAsPicker` for where the number came from.
    static let maximumOptionCharacters = 46

    /// How many options a medium widget has the height for.
    static let pickerOptions = 3
}

nonisolated struct WidgetCard: Codable, Sendable, Equatable, Identifiable {
    let id: UUID
    let question: String
    let answer: String
    let leitnerBox: Int
    /// Which material the card came from. Optional for the same reason as
    /// `NotificationCard.source`: the snapshot already sitting in the App
    /// Group was written by the previous version, and a widget whose snapshot
    /// will not decode says "belum ada yang jatuh tempo" until the app next
    /// comes forward.
    let source: String?
    /// The picker's options, or nothing when the card is a flashcard.
    ///
    /// Optional for the same reason `source` is, and it is not a small one
    /// here: every snapshot already written lacks this key, so a
    /// non-optional would fail to decode and blank the widget of everyone who
    /// updates until the app next came forward.
    let options: [String]?

    /// Whether this card can be shown as a picker on a medium widget.
    ///
    /// Measured rather than reasoned about. A medium widget is about 329 by
    /// 155 points, leaving roughly 297 by 123 for content, and rendering
    /// candidate layouts at that size put the ceiling here:
    ///
    /// | words per option | what happened |
    /// |---|---|
    /// | 6 | all three fit and read cleanly |
    /// | 9 | two fit, the third truncated at 53 characters |
    /// | 14 | all three truncated. Useless |
    ///
    /// So the bound is in characters, not words, because characters are what
    /// actually wrap: 45 fitted, 53 did not.
    ///
    /// Three options, never four. Height is the other budget — a fourth row
    /// costs about 24 points and there are not 24 to spare — and dropping one
    /// of four is not an option, since the one dropped could be the answer.
    ///
    /// A card that fails this is not lost. It falls back to the flashcard the
    /// widget already shows, which is what every card there does today (no
    /// dead ends).
    var fitsAsPicker: Bool {
        guard let options, options.count == WidgetSnapshot.pickerOptions else { return false }
        return options.allSatisfy { $0.count <= WidgetSnapshot.maximumOptionCharacters }
    }
}

/// Read by the widget, written by the app, never the other way round.
nonisolated enum WidgetStore {
    private static let key = "widgetSnapshot"

    static func write(_ snapshot: WidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        AppGroup.defaults?.set(data, forKey: key)
        // Counts only, never the questions (16).
        AppLog.queue.notice("Widget snapshot: \(snapshot.cards.count) of \(snapshot.dueCount)")
    }

    static func read() -> WidgetSnapshot {
        guard let data = AppGroup.defaults?.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
        else { return .empty }
        return snapshot
    }
}
