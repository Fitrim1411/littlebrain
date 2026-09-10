//
//  CaptureImporter.swift
//  littlebrain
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
            let note = Note(
                createdAt: capture.capturedAt,
                sourceType: capture.sourceType,
                sourceURL: capture.sourceURL,
                rawText: capture.rawText
            )
            context.insert(note)
            do {
                try context.save()
            } catch {
                // Take the note back out. Left inserted it would ride along on
                // whatever saves next — and since the capture stays queued for
                // the retry, that is one note imported twice.
                context.delete(note)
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
