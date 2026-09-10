//
//  ReviewLog.swift
//  littlebrain
//

import Foundation
import SwiftData

@Model
final class ReviewLog {
    var id: UUID
    /// Kept as a value so the log survives its card being deleted (15D.6).
    var cardID: UUID
    var reviewedAt: Date
    var result: ReviewResult
    var surface: ReviewSurface
    /// Free practice does not move the Leitner box.
    var isScheduled: Bool
    /// Used to spot forgetting patterns across cards.
    var topic: String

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
