//
//  AnswerQueue.swift
//  littlebrain
//

import Foundation
import OSLog

/// One answer waiting to reach SwiftData. The notification extension and the
/// widget write these; only the main app applies them (3E, 15D.1).
nonisolated struct PendingAnswer: Codable, Sendable, Identifiable {
    let id: UUID
    let cardID: UUID
    let result: ReviewResult
    let answeredAt: Date
    let surface: ReviewSurface

    init(
        id: UUID = UUID(),
        cardID: UUID,
        result: ReviewResult,
        answeredAt: Date = Date(),
        surface: ReviewSurface
    ) {
        self.id = id
        self.cardID = cardID
        self.result = result
        self.answeredAt = answeredAt
        self.surface = surface
    }
}

/// Answers queued in the App Group. Writing here takes milliseconds, so it
/// finishes long before iOS stops the extension's process (3E).
/// Explicitly `nonisolated`: this is `UserDefaults` access and nothing more,
/// and both an App Intent and a notification extension reach it from off the
/// main actor. Under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` it would
/// otherwise be main-actor bound, forcing a hop onto exactly the queue write
/// that has to finish before iOS stops the process.
nonisolated enum AnswerQueue {
    private static let key = "pendingAnswers"

    /// Replaces any answer already waiting for the same card rather than
    /// adding a second one.
    ///
    /// Two pending answers for one card is one card answered twice inside a
    /// single due cycle, and applying both moves the box twice. The widget
    /// cannot cause it — it hides cards this queue already holds — but a
    /// notification can: a banner left in Notification Center reopens at its
    /// first card, so answering it again queues that card afresh.
    ///
    /// The later answer wins, being the one the user meant last.
    static func enqueue(_ answer: PendingAnswer) {
        var queue = all().filter { $0.cardID != answer.cardID }
        queue.append(answer)
        write(queue)
        AppLog.queue.notice("Enqueued answer for card=\(AppLog.tag(answer.cardID), privacy: .public), queue \(queue.count)")
    }

    static func all() -> [PendingAnswer] {
        guard let data = AppGroup.defaults?.data(forKey: key) else { return [] }
        do {
            return try JSONDecoder().decode([PendingAnswer].self, from: data)
        } catch {
            // A queue we cannot read would block every future answer.
            AppLog.queue.error("Answer queue unreadable, dropping: \(error.localizedDescription)")
            AppGroup.defaults?.removeObject(forKey: key)
            return []
        }
    }

    /// Called only after the answer is safely stored, never before (15D.2).
    static func remove(id: UUID) {
        write(all().filter { $0.id != id })
    }

    static func removeAll() {
        AppGroup.defaults?.removeObject(forKey: key)
    }

    private static func write(_ queue: [PendingAnswer]) {
        do {
            AppGroup.defaults?.set(try JSONEncoder().encode(queue), forKey: key)
        } catch {
            AppLog.queue.error("Answer queue write failed: \(error.localizedDescription)")
        }
    }
}
