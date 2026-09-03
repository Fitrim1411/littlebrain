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
}
