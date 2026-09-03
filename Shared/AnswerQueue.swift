//
//  AnswerQueue.swift
//  meboost
//

import Foundation
import OSLog

/// One answer waiting to reach SwiftData. The notification extension and the
/// widget write these; only the main app applies them (3E, 15D.1).
struct PendingAnswer: Codable, Sendable, Identifiable {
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
enum AnswerQueue {
    private static let key = "pendingAnswers"

    static func enqueue(_ answer: PendingAnswer) {
        var queue = all()
        queue.append(answer)
        write(queue)
        AppLog.queue.notice("Enqueued answer for card=\(answer.cardID), queue \(queue.count)")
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
