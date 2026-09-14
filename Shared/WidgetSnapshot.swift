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
