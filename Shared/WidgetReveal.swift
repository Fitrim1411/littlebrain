//
//  WidgetReveal.swift
//  littlebrain
//

import Foundation
import OSLog

/// Which card, if any, has had its answer asked for on the widget.
///
/// The widget shows a flashcard the way the notification does (3E): the
/// question with a "Lihat jawaban" button, then the answer with "Lupa" and
/// "Ingat". Without that middle step the widget was asking whether you
/// remembered something it would never tell you, so a card you had
/// misremembered was filed as remembered and moved up a box.
///
/// **The rule the widget is built around still holds.** An answer is never
/// visible until it is asked for, because a widget sits in the open on a home
/// screen and an answer already sitting there turns a review into reading (2).
/// What changed is that asking is now possible; the default is unchanged.
///
/// One card id, not a list. Only one card is on the widget at a time, and the
/// state is meant to last from one tap to the next — a set of them would
/// outlive the reason it exists.
///
/// Cleared when the card is answered, so the next one starts hidden. That is
/// the half a test can catch and a person cannot: a marker left behind would
/// hand out the following card's answer for free.
nonisolated enum WidgetReveal {
    private static let key = "widgetRevealedCard"

    /// The card whose answer is currently on show, or nothing.
    static var revealedCardID: UUID? {
        guard let raw = AppGroup.defaults?.string(forKey: key) else { return nil }
        return UUID(uuidString: raw)
    }

    static func reveal(_ cardID: UUID) {
        AppGroup.defaults?.set(cardID.uuidString, forKey: key)
        AppLog.queue.notice("Widget revealed an answer")
    }

    static func clear() {
        AppGroup.defaults?.removeObject(forKey: key)
    }

    /// Whether this card's answer should be on screen.
    ///
    /// Matched against the card actually being shown rather than trusted on
    /// its own: the snapshot is rewritten whenever the app runs, so the marker
    /// can name a card the widget has already moved past, and showing an
    /// answer for one card beside another's question is worse than showing
    /// none at all.
    static func isRevealed(_ cardID: UUID) -> Bool {
        revealedCardID == cardID
    }
}
