//
//  CaptureQueue.swift
//  littlebrain
//

import Foundation
import OSLog

/// One captured text waiting to become a Note. Extensions write these;
/// only the main app turns them into SwiftData rows (15D.1).
nonisolated struct PendingCapture: Codable, Sendable, Identifiable {
    let id: UUID
    let rawText: String
    let sourceType: SourceType
    let sourceURL: URL?
    let capturedAt: Date

    init(
        id: UUID = UUID(),
        rawText: String,
        sourceType: SourceType,
        sourceURL: URL? = nil,
        capturedAt: Date = Date()
    ) {
        self.id = id
        self.rawText = rawText
        self.sourceType = sourceType
        self.sourceURL = sourceURL
        self.capturedAt = capturedAt
    }
}

/// Queue of incoming text in the App Group, written by extensions and
/// drained by the main app (15D.1).
/// Explicitly `nonisolated`: this is `UserDefaults` access and nothing more,
/// and both an App Intent and a notification extension reach it from off the
/// main actor. Under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` it would
/// otherwise be main-actor bound, forcing a hop onto exactly the queue write
/// that has to finish before iOS stops the process.
nonisolated enum CaptureQueue {
    private static let key = "pendingCaptures"

    private static let droppedKey = "pendingCapturesWereDropped"

    /// Whether the capture is really in the queue afterwards.
    ///
    /// Proved by reading it back rather than by trusting the write, because
    /// there is no other honest check available here.
    /// `UserDefaults(suiteName:)` returns nil when the App Group is not
    /// reachable, so `defaults?.set` does nothing at all and throws nothing at
    /// all — the call cannot fail, in the literal sense that its type is
    /// `Void`.
    ///
    /// The share sheet said "Tersimpan di littlebrain" on the strength of that
    /// call. Material lost this way was lost while the user was being told it
    /// was safe, which is worse than a dead end: a dead end at least stops
    /// you (20).
    @discardableResult
    static func enqueue(_ capture: PendingCapture) -> Bool {
        var queue = all()
        queue.append(capture)
        write(queue)

        let stored = all().contains { $0.id == capture.id }
        if stored {
            AppLog.queue.notice("Enqueued capture, length \(capture.rawText.count), queue \(queue.count)")
        } else {
            // Length only, never the text (16).
            AppLog.queue.error("Enqueue did not survive the write, length \(capture.rawText.count)")
        }
        return stored
    }

    static func all() -> [PendingCapture] {
        guard let data = AppGroup.defaults?.data(forKey: key) else { return [] }
        do {
            return try JSONDecoder().decode([PendingCapture].self, from: data)
        } catch {
            // A queue we cannot read would block every future capture, so it
            // goes — but the user shared that material and is owed the news.
            // Dropping it silently meant opening the app to nothing, with the
            // only account of it in a log they never see (20).
            AppLog.queue.error("Capture queue unreadable, dropping: \(error.localizedDescription)")
            AppGroup.defaults?.removeObject(forKey: key)
            AppGroup.defaults?.set(true, forKey: droppedKey)
            return []
        }
    }

    /// True when a queue had to be thrown away and nobody has been told yet.
    ///
    /// A flag rather than a count, and deliberately: the queue could not be
    /// decoded, so how many entries it held is exactly what is unknown. A
    /// number here would be invented.
    static var didDropQueue: Bool {
        AppGroup.defaults?.bool(forKey: droppedKey) ?? false
    }

    static func acknowledgeDroppedQueue() {
        AppGroup.defaults?.removeObject(forKey: droppedKey)
    }

    /// Empties the queue. Used by the tests, which share the real App Group
    /// suite with the app and have to start from a known state.
    static func removeAll() {
        AppGroup.defaults?.removeObject(forKey: key)
        AppGroup.defaults?.removeObject(forKey: droppedKey)
    }

    /// Called only after the entry is safely stored, never before (15D.2).
    static func remove(id: UUID) {
        write(all().filter { $0.id != id })
    }

    private static func write(_ queue: [PendingCapture]) {
        do {
            AppGroup.defaults?.set(try JSONEncoder().encode(queue), forKey: key)
        } catch {
            AppLog.queue.error("Capture queue write failed: \(error.localizedDescription)")
        }
    }
}
