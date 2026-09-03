//
//  CaptureImporter.swift
//  meboost
//

import Foundation
import SwiftData
import OSLog

/// Turns queued captures into Notes. The main app is the only writer of
/// SwiftData (15D.1).
@MainActor
enum CaptureImporter {
    /// One entry at a time, removed from the queue only after it is saved,
    /// so a crash mid-import loses nothing (15D.2).
    static func drain(context: ModelContext) {
        let queue = CaptureQueue.all()
        guard !queue.isEmpty else { return }

        var imported = 0
        for capture in queue {
            context.insert(
                Note(
                    createdAt: capture.capturedAt,
                    sourceType: capture.sourceType,
                    sourceURL: capture.sourceURL,
                    rawText: capture.rawText
                )
            )
            do {
                try context.save()
            } catch {
                // Leave the rest queued; the next launch tries again.
                AppLog.queue.error("Import failed, \(queue.count - imported) left queued: \(error.localizedDescription)")
                return
            }
            CaptureQueue.remove(id: capture.id)
            imported += 1
        }
        AppLog.queue.notice("Imported \(imported) captures")
    }
}
