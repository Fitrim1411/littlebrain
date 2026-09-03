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
    static func recordAnswer(
        cardID: UUID,
        result: ReviewResult,
        surface: ReviewSurface,
        isScheduled: Bool,
        context: ModelContext
    ) {
        var descriptor = FetchDescriptor<Card>(predicate: #Predicate { $0.id == cardID })
        descriptor.fetchLimit = 1
        guard let card = try? context.fetch(descriptor).first else {
            AppLog.scheduler.error("Answer for unknown card \(cardID)")
            return
        }

        context.insert(
            ReviewLog(
                cardID: card.id,
                result: result,
                surface: surface,
                isScheduled: isScheduled,
                topic: card.note?.topic ?? "",
                card: card
            )
        )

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
        }
        AppLog.scheduler.notice(
            "Answered card=\(card.id) box=\(card.leitnerBox) scheduled=\(isScheduled)"
        )
        #if DEBUG
        Invariants.assertInvariants(for: card)
        if isScheduled { Invariants.assertReviewed(card, at: now) }
        #endif
    }
}
