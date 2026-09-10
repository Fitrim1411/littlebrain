//
//  WidgetReveal.swift
//  littlebrain
//

import Foundation

/// The answer to the card just tapped here, to be shown above the next one.
///
/// The widget never shows an answer beside *its own* question, and that rule
/// is not negotiable: a widget sits in the open on a home screen, so an answer
/// visible before you try to recall it turns a review into reading (2).
///
/// It left a hole, though, and this closes it. You told the app you remembered
/// and were never told whether you had — so a misremembered card was filed as
/// remembered and moved up a box. A review that never corrects you is
/// self-assessment, which is the thing spaced repetition exists to replace.
///
/// Two things make it safe, and they are different things. The answer belongs
/// to a card already answered, so nothing about the question on screen is
/// given away. And it appears only after the tap that committed to a recall,
/// so it cannot be read instead of remembering.
///
/// It never costs a wait. The next question arrives on the same tap that
/// reveals this one — a widget is tapped through in a spare minute, and a
/// countdown between cards turns that into a queue.
///
/// In `Shared` rather than inside the widget so it can be tested. The widget
/// target has no tests of its own, and this is the half worth testing — the
/// view around it only draws what this decides.
nonisolated enum WidgetReveal {
    /// How long the last answer keeps its line on the widget.
    ///
    /// This gates nothing. The first version of this made the answer *replace*
    /// the next card for fifteen seconds, and that was wrong for the way the
    /// widget is actually used: someone with a spare minute taps through
    /// several cards in a row, and a countdown between them turns a habit into
    /// a wait. The next question now arrives on the same tap, and the answer
    /// just given sits above it — so this is only the point at which a line
    /// stops being worth showing.
    ///
    /// Ten minutes: long enough that a sitting of taps keeps its last answer
    /// in view, short enough that yesterday's is not still there. The queue
    /// usually empties before that anyway, since opening the app drains it.
    ///
    /// Deliberately *not* multiplied by `TimeScale.current.unit` like every
    /// other interval in the app: that scale exists so a Leitner day can be
    /// tested in a minute, and this is how long a line stays interesting,
    /// which does not move with it.
    static let window: TimeInterval = 600

    /// A card whose answer is being shown, and what its owner claimed.
    struct Checked: Equatable, Sendable {
        let card: WidgetCard
        let remembered: Bool
        /// When this stops being shown. The provider puts a second timeline
        /// entry at this date, so the reveal retires itself rather than
        /// waiting for something to reload the widget.
        let until: Date
    }

    /// The answer worth showing right now, or nothing.
    ///
    /// Only answers given *here* count. One tapped in a notification is a
    /// different surface with its own reveal, and hijacking the home screen to
    /// report it would be answering a question nobody asked there.
    static func current(
        answers: [PendingAnswer], cards: [WidgetCard], now: Date = Date()
    ) -> Checked? {
        let latest = answers
            .filter { $0.surface == .widget }
            // Both ends bounded. A future timestamp is a clock that moved
            // between the tap and the read, and showing an answer for the next
            // quarter minute of every refresh is worse than showing none.
            .filter { (0..<window).contains(now.timeIntervalSince($0.answeredAt)) }
            .max { $0.answeredAt < $1.answeredAt }

        guard let latest,
              let card = cards.first(where: { $0.id == latest.cardID })
        else { return nil }

        return Checked(
            card: card,
            remembered: latest.result == .remembered,
            until: latest.answeredAt.addingTimeInterval(window)
        )
    }
}
