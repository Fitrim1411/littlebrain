//
//  CaptureQueue.swift
//  meboost
//

import Foundation
import OSLog

/// One captured text waiting to become a Note. Extensions write these;
/// only the main app turns them into SwiftData rows (15D.1).
struct PendingCapture: Codable, Sendable, Identifiable {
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
enum CaptureQueue {
    private static let key = "pendingCaptures"

    static func enqueue(_ capture: PendingCapture) {
        var queue = all()
        queue.append(capture)
        write(queue)
        AppLog.queue.notice("Enqueued capture, length \(capture.rawText.count), queue \(queue.count)")
    }

    static func all() -> [PendingCapture] {
        guard let data = AppGroup.defaults?.data(forKey: key) else { return [] }
        do {
            return try JSONDecoder().decode([PendingCapture].self, from: data)
        } catch {
            // A queue we cannot read would block every future capture.
            AppLog.queue.error("Capture queue unreadable, dropping: \(error.localizedDescription)")
            AppGroup.defaults?.removeObject(forKey: key)
            return []
        }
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
