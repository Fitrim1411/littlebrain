//
//  ReviewService.swift
//  littlebrain
//

import Foundation
import SwiftData
import OSLog

/// The single path every answer takes, whatever surface it came from (15D.4).
/// Notifications and the widget will call this too, so no other code is
/// allowed to move a Leitner box or write a ReviewLog.
@MainActor
enum ReviewService {
    /// Told apart so a queued answer knows whether to give up on an entry or
    /// leave it for the next attempt (15D.2).
    enum Outcome {
        case recorded
        /// The card was deleted before the answer arrived. Nothing to retry.
        case unknownCard
        case saveFailed
    }

    @discardableResult
    static func recordAnswer(
        cardID: UUID,
        result: ReviewResult,
        surface: ReviewSurface,
        isScheduled: Bool,
        at answeredAt: Date = Date(),
        context: ModelContext
    ) -> Outcome {
        var descriptor = FetchDescriptor<Card>(predicate: #Predicate { $0.id == cardID })
        descriptor.fetchLimit = 1
        guard let card = try? context.fetch(descriptor).first else {
            AppLog.scheduler.error("Answer for unknown card \(AppLog.tag(cardID), privacy: .public)")
            return .unknownCard
        }
        // A card whose note is gone has outlived the thing it belonged to, and
        // that is the same situation as the card being gone: it appears on no
        // screen, since every one of them reaches cards through `note.cards`.
        // Recording against it would move a box nobody can see and then trip
        // the invariant that every card has a note, which in DEBUG is a trap.
        //
        // Observed: two answers queued from a notification arrived for cards
        // left behind this way and took the app down inside `drain`.
        // `CardRepair.removeOrphans` clears them out; this is what happens in
        // the moment before it has.
        guard card.note != nil else {
            AppLog.scheduler.error("Answer for card with no note \(AppLog.tag(cardID), privacy: .public)")
            return .unknownCard
        }

        let log = ReviewLog(
            cardID: card.id,
            // Queued answers keep the moment the user actually answered, not
            // the moment the app happened to open (3E).
            reviewedAt: answeredAt,
            result: result,
            surface: surface,
            isScheduled: isScheduled,
            topic: card.note?.topic ?? "",
            card: card
        )
        context.insert(log)

        // Free practice is recorded but never moves the box: spaced repetition
        // works because of the spacing, so answering a box 5 card today must
        // not pull its next review a month closer (3F.4).
        //
        // The state check is for the queue (3E). A widget or a banner can be
        // answered minutes after the card was snoozed or rejected inside the
        // app, and that answer arrives here on the next launch. It is a real
        // answer and is logged as one — but only an active card is
        // rescheduled, or a rejected card gets a review date back and a
        // week-long snooze quietly ends after one box interval.
        let now = Date()
        let previousBox = card.leitnerBox
        let previousDate = card.nextReviewAt
        if isScheduled && card.state == .active {
            card.leitnerBox = LeitnerScheduler.nextBox(current: card.leitnerBox, result: result)
            card.nextReviewAt = LeitnerScheduler.nextReviewDate(forBox: card.leitnerBox, from: now)
        }

        do {
            try context.save()
        } catch {
            // Put the card back and take the log out again.
            //
            // A failed save does not undo anything: the moved box and the
            // inserted log stay pending in the context and ride along on
            // whatever saves next. `AnswerImporter` leaves the entry queued on
            // purpose, so the same answer arrives again on the next launch —
            // two logs for one answer, and a box moved twice.
            //
            // Undone by hand rather than by `context.rollback()`, which
            // discards every pending change in a context the whole app shares:
            // a summary being typed on the note screen would go with it.
            card.leitnerBox = previousBox
            card.nextReviewAt = previousDate
            context.delete(log)
            AppLog.scheduler.error("Recording answer failed: \(error.localizedDescription)")
            return .saveFailed
        }
        AppLog.scheduler.notice(
            "Answered card=\(AppLog.tag(card.id), privacy: .public) box=\(card.leitnerBox) scheduled=\(isScheduled)"
        )
        #if DEBUG
        Invariants.assertInvariants(for: card)
        if isScheduled && card.state == .active { Invariants.assertReviewed(card, at: now) }
        #endif
        return .recorded
    }

    // MARK: - Ways out of a stuck card (15E.5)

    /// Hidden for a week. The state is explicit rather than inferred from the
    /// date, so nothing has to guess why the card is missing (15D.5).
    static func snooze(_ card: Card, context: ModelContext) {
        card.state = .snoozed
        card.nextReviewAt = LeitnerScheduler.snoozeDate()
        save(context, "snoozed card=\(AppLog.tag(card.id))")
    }

    /// "Belum siap belajar ini": the whole topic steps back, not one card.
    static func snoozeTopic(of card: Card, context: ModelContext) {
        let topic = card.note?.topic ?? ""
        let cards = (try? context.fetch(FetchDescriptor<Card>())) ?? []
        let group = cards.filter {
            $0.state == .active && (topic.isEmpty ? $0.note?.id == card.note?.id : $0.note?.topic == topic)
        }
        for member in group {
            member.state = .snoozed
            member.nextReviewAt = LeitnerScheduler.snoozeDate()
        }
        save(context, "snoozed \(group.count) cards in one topic")
    }

    /// The one thing loop 2 is allowed to change in the store (8B.2).
    ///
    /// Standard Leitner demotes the card that was just missed. This demotes
    /// the whole topic, including cards not due and cards already in box 4 —
    /// because when three cards fail across one topic from different notes,
    /// the concept has not formed, and the ones answered right were probably
    /// luck. That inference is the model's; the arithmetic stays here, and the
    /// dates still come from `LeitnerScheduler` like every other date (15D.3).
    ///
    /// Returns how many moved, so the caller can say so rather than change
    /// the user's schedule silently.
    @discardableResult
    static func demoteTopic(_ topic: String, context: ModelContext) -> Int {
        let wanted = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { return 0 }

        let cards = (try? context.fetch(FetchDescriptor<Card>())) ?? []
        let group = cards.filter {
            $0.state == .active
                && $0.note?.topic == wanted
                && $0.leitnerBox > LeitnerScheduler.firstBox
        }
        guard !group.isEmpty else { return 0 }

        for card in group {
            card.leitnerBox = LeitnerScheduler.firstBox
            card.nextReviewAt = LeitnerScheduler.nextReviewDate(forBox: LeitnerScheduler.firstBox)
        }
        save(context, "demoted \(group.count) cards in one topic")
        return group.count
    }

    /// "Kartu ini kurang bagus": never comes back, and stands as a quality
    /// signal for the instructions that produced it (15H.4).
    static func reject(_ card: Card, context: ModelContext) {
        card.state = .rejected
        card.nextReviewAt = nil
        save(context, "rejected card=\(AppLog.tag(card.id))")
    }

    /// Snoozed cards rejoin the rotation once their week is up. Called when
    /// the app comes forward, alongside the queues.
    static func wakeSnoozedCards(context: ModelContext) {
        let cards = (try? context.fetch(FetchDescriptor<Card>())) ?? []
        let waking = cards.filter { $0.state == .snoozed && LeitnerScheduler.isDue($0.nextReviewAt) }
        guard !waking.isEmpty else { return }
        for card in waking {
            card.state = .active
        }
        save(context, "woke \(waking.count) snoozed cards")
    }

    private static func save(_ context: ModelContext, _ message: String) {
        do {
            try context.save()
            AppLog.scheduler.notice("\(message, privacy: .public)")
        } catch {
            AppLog.scheduler.error("Card state change failed: \(error.localizedDescription)")
        }
    }
}
