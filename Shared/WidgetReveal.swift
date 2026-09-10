//
//  WidgetReveal.swift
//  littlebrain
//

import Foundation

/// What to show on the widget straight after a card is answered there.
///
/// The widget never shows an answer beside its question, and that rule is not
/// negotiable: a widget sits in the open on a home screen, so an answer
/// visible before you try to recall it turns a review into reading (2).
///
/// It left a hole, though, and this closes it. You told the app you remembered
/// and were never told whether you had — so a misremembered card was filed as
/// remembered and moved up a box. A review that never corrects you is
/// self-assessment, which is the thing spaced repetition exists to replace.
///
/// The order is what makes it safe: the answer appears only *after* the tap
/// that commits to a recall, so nothing is given away.
///
/// In `Shared` rather than inside the widget so it can be tested. The widget
/// target has no tests of its own, and this is the half worth testing — the
/// view around it only draws what this decides.
nonisolated enum WidgetReveal {
    /// How long the answer stays up.
    ///
    /// Long enough to read a short answer and see whether the recall matched;
    /// short enough that the widget is not still sitting on a finished card
    /// when its owner glances back. Deliberately *not* multiplied by
    /// `TimeScale.current.unit` like every other interval in the app: that
    /// scale exists so a Leitner day can be tested in a minute, and this is
    /// how long a person reads one line, which does not change with it.
    ///
    /// There is no "Lanjut" button on purpose. Two taps per card on a widget
    /// costs more than the check is worth, and the timeline can retire this
    /// on its own.
    static let window: TimeInterval = 15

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
