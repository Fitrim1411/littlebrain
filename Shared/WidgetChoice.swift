//
//  WidgetChoice.swift
//  littlebrain
//

import Foundation
import OSLog

/// Which option was tapped on the widget, and on which card.
///
/// The verdict step a picker needs, and the reason the widget could not have
/// one before: tapping an option records an answer, and `DueCardProvider`
/// drops any card whose answer is already in the queue — so without this the
/// card would vanish the instant it was answered and never say whether the
/// tap was right. A flashcard has nothing to say there, because the user
/// grades themselves. A picker does.
///
/// The same shape as `WidgetReveal`, deliberately: one card id in the App
/// Group, not a list. Only one card is on the widget at a time and the state
/// lives from one tap to the next, so a set of them would outlive its reason.
/// What it adds is the option itself, because green on the answer and orange
/// on what was taken instead needs to know which one was taken.
///
/// Cleared by "Lanjut", which is the only way past a verdict. Left behind, it
/// would hold a card on screen that has already been answered and paid for.
nonisolated enum WidgetChoice {
    private static let cardKey = "widgetChosenCard"
    private static let optionKey = "widgetChosenOption"

    /// The card being shown a verdict for, and the option tapped on it.
    static var current: (cardID: UUID, option: String)? {
        guard let raw = AppGroup.defaults?.string(forKey: cardKey),
              let id = UUID(uuidString: raw),
              let option = AppGroup.defaults?.string(forKey: optionKey)
        else { return nil }
        return (id, option)
    }

    static func choose(_ cardID: UUID, option: String) {
        AppGroup.defaults?.set(cardID.uuidString, forKey: cardKey)
        AppGroup.defaults?.set(option, forKey: optionKey)
        // Never the option's text (16). That it happened is the whole record.
        AppLog.queue.notice("Widget recorded a choice")
    }

    static func clear() {
        AppGroup.defaults?.removeObject(forKey: cardKey)
        AppGroup.defaults?.removeObject(forKey: optionKey)
    }

    /// The option tapped on this card, or nothing.
    ///
    /// Matched against the card actually on screen rather than trusted on its
    /// own, for the reason `WidgetReveal.isRevealed` gives: the snapshot is
    /// rewritten whenever the app runs, so the marker can name a card the
    /// widget has already moved past, and a verdict shown against another
    /// card's options is worse than no verdict at all.
    static func chosenOption(on cardID: UUID) -> String? {
        guard let current, current.cardID == cardID else { return nil }
        return current.option
    }
}
