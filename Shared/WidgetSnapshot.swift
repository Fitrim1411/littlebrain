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

    /// How many options a picker may have. Four is common — the model writes
    /// them and the sample deck is full of them — and rejecting four was the
    /// first version's mistake, not a constraint anything measured.
    static let pickerOptions = 3...4

    /// How long a question can be before it needs a second line.
    static let oneLineQuestionCharacters = 55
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
    /// Measured rather than reasoned about, and measured twice — the first
    /// pass got the width right and guessed the height, which is how a rule
    /// that rejected every four-option card shipped. A medium widget is about
    /// 329 by 155 points, leaving roughly 297 by 123 for content, and the
    /// layout was rendered at that size until it broke.
    ///
    /// **Width.** One option on one line, and the bound is in characters
    /// rather than words because characters are what wrap: 45 fitted, 53
    /// truncated.
    ///
    /// **Height.** Nothing, once the rows are tight. The worst case a card
    /// can be is a two-line question beside four options, and at five points
    /// of row padding that pushed the question out; at three it fits with
    /// room left, verdict row included. So there is no height clause here —
    /// the layout was changed instead of the rule, which is the better place
    /// for it.
    ///
    /// The first version of this rule had one, and it was wrong twice over:
    /// it rejected four options outright, and then it rejected a two-line
    /// question beside four. Measured on a real device snapshot, that second
    /// rule alone was throwing away a card whose options all fitted.
    ///
    /// A card that fails this is not lost. It falls back to the flashcard the
    /// widget already shows, which is what every card there does today (no
    /// dead ends).
    var fitsAsPicker: Bool {
        guard let options, WidgetSnapshot.pickerOptions.contains(options.count) else {
            return false
        }
        return options.allSatisfy { $0.count <= WidgetSnapshot.maximumOptionCharacters }
    }

    /// How many lines the question needs at the picker's text size.
    var questionLines: Int {
        question.count <= WidgetSnapshot.oneLineQuestionCharacters ? 1 : 2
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
