//
//  ReviewService.swift
//  meboost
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
            AppLog.scheduler.error("Answer for unknown card \(cardID)")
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
        let now = Date()
        if isScheduled {
            card.leitnerBox = LeitnerScheduler.nextBox(current: card.leitnerBox, result: result)
            card.nextReviewAt = LeitnerScheduler.nextReviewDate(forBox: card.leitnerBox, from: now)
        }

        do {
            try context.save()
        } catch {
            AppLog.scheduler.error("Recording answer failed: \(error.localizedDescription)")
            return .saveFailed
        }
        AppLog.scheduler.notice(
            "Answered card=\(card.id) box=\(card.leitnerBox) scheduled=\(isScheduled)"
        )
        #if DEBUG
        Invariants.assertInvariants(for: card)
        if isScheduled { Invariants.assertReviewed(card, at: now) }
        #endif
        return .recorded
    }

    // MARK: - Ways out of a stuck card (15E.5)

    /// Hidden for a week. The state is explicit rather than inferred from the
    /// date, so nothing has to guess why the card is missing (15D.5).
    static func snooze(_ card: Card, context: ModelContext) {
        card.state = .snoozed
        card.nextReviewAt = LeitnerScheduler.snoozeDate()
        save(context, "snoozed card=\(card.id)")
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

    /// "Kartu ini kurang bagus": never comes back, and stands as a quality
    /// signal for the instructions that produced it (15H.4).
    static func reject(_ card: Card, context: ModelContext) {
        card.state = .rejected
        card.nextReviewAt = nil
        save(context, "rejected card=\(card.id)")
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
