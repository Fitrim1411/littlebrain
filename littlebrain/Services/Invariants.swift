//
//  Invariants.swift
//  littlebrain
//

import Foundation
import SwiftData
import OSLog

#if DEBUG
/// Debug-only checks run after writes (15D.7), so a broken card is caught
/// when it is created rather than three days later.
enum Invariants {
    static func assertInvariants(context: ModelContext) {
        do {
            for card in try context.fetch(FetchDescriptor<Card>()) {
                assertInvariants(for: card)
            }
        } catch {
            AppLog.scheduler.error("Invariant fetch failed: \(error.localizedDescription)")
        }
    }

    static func assertInvariants(for card: Card) {
        check(
            (LeitnerScheduler.firstBox...LeitnerScheduler.lastBox).contains(card.leitnerBox),
            "leitnerBox out of range", card
        )
        // No "card has a parent note" check. Under iCloud a card can arrive
        // before its note (15J.5), so a missing note is a moment, not a bug —
        // and a trap here would take the app down mid-sync.
        // `CardRepair.removeOrphans` handles the ones that stay.

        if card.state == .active {
            check(card.nextReviewAt != nil, "active card without nextReviewAt", card)
        }

        // The other half of the same rule, and the one that was missing: a
        // rejected card is gone for good, so a date on it means something
        // rescheduled a card it had no business touching.
        if card.state == .rejected {
            check(card.nextReviewAt == nil, "rejected card still has a review date", card)
        }

        if card.format == .multipleChoice {
            check(card.options.count >= 3, "multiple choice with fewer than 3 options", card)
            check(
                card.options.filter { $0 == card.answer }.count == 1,
                "multiple choice answer must appear exactly once in options", card
            )
        }
    }

    /// 15D.7, the one invariant that only makes sense right after a scheduled
    /// answer: a card must never come back already due.
    static func assertReviewed(_ card: Card, at date: Date) {
        check(card.nextReviewAt.map { $0 >= date } ?? false, "reviewed card is already due", card)
    }

    /// Logs the card ID only — never the question or answer text.
    private static func check(_ condition: Bool, _ message: String, _ card: Card) {
        guard !condition else { return }
        AppLog.verifier.fault("Invariant broken: \(message, privacy: .public) card=\(card.id)")
        assertionFailure(message)
    }
}
#endif
