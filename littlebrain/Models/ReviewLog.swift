//
//  ReviewLog.swift
//  littlebrain
//

import Foundation
import SwiftData

/// Defaults for CloudKit, as on `Note` (15J.5).
@Model
final class ReviewLog {
    var id: UUID = UUID()
    /// Kept as a value so the log survives its card being deleted (15D.6).
    var cardID: UUID = UUID()
    var reviewedAt: Date = Date()
    var result: ReviewResult = ReviewResult.remembered
    var surface: ReviewSurface = ReviewSurface.inApp
    /// Free practice does not move the Leitner box.
    var isScheduled: Bool = false
    /// Used to spot forgetting patterns across cards.
    var topic: String = ""

    var card: Card?

    init(
        id: UUID = UUID(),
        cardID: UUID,
        reviewedAt: Date = Date(),
        result: ReviewResult,
        surface: ReviewSurface,
        isScheduled: Bool,
        topic: String = "",
        card: Card? = nil
    ) {
        self.id = id
        self.cardID = cardID
        self.reviewedAt = reviewedAt
        self.result = result
        self.surface = surface
        self.isScheduled = isScheduled
        self.topic = topic
        self.card = card
    }
}
