//
//  AnswerImporter.swift
//  littlebrain
//

import Foundation
import SwiftData
import OSLog

/// Applies answers the notification extension and the widget left in the App
/// Group. The main app is the only writer of SwiftData (15D.1).
@MainActor
enum AnswerImporter {
    /// One entry at a time, removed only once it is safely stored (15D.2).
    /// A card that no longer exists is dropped rather than retried forever.
    static func drain(context: ModelContext) {
        let queue = AnswerQueue.all()
        guard !queue.isEmpty else { return }

        var applied = 0
        for pending in queue {
            let outcome = ReviewService.recordAnswer(
                cardID: pending.cardID,
                result: pending.result,
                surface: pending.surface,
                isScheduled: true,
                at: pending.answeredAt,
                context: context
            )
            switch outcome {
            case .recorded:
                AnswerQueue.remove(id: pending.id)
                applied += 1
            case .unknownCard:
                AnswerQueue.remove(id: pending.id)
            case .saveFailed:
                // Leave this and the rest queued; the next launch tries again.
                AppLog.queue.error("Answer import stopped, \(queue.count - applied) left queued")
                return
            }
        }
        AppLog.queue.notice("Imported \(applied) answers")
    }
}
