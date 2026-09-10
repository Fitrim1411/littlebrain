//
//  SaveNoteIntent.swift
//  littlebrain
//

import AppIntents
import Foundation
import OSLog

/// "Simpan catatan di littlebrain" (16).
///
/// Writes to the App Group queue rather than to SwiftData, and that is not
/// caution for its own sake. An intent may be performed while the app is not
/// running, in a launch the system can cut short at any moment; enqueuing is a
/// `UserDefaults` write measured in milliseconds, while inserting a note and
/// starting the capture agent is tens of seconds. The queue is the same one
/// the Share Extension uses, drained by the same importer (15D.1).
///
/// So the honest promise here is "saved", not "cards made". The cards appear
/// when the app next comes forward, exactly as they do for a share.
struct SaveNoteIntent: AppIntent {
    static let title: LocalizedStringResource = "Simpan catatan"
    static let description = IntentDescription(
        "Simpan teks sebagai catatan baru. Kartunya dibuat saat littlebrain dibuka.",
        categoryName: "Catatan"
    )

    /// Brings the app forward so the queue is drained and the user sees what
    /// happened. Without this a note can sit queued until the next launch,
    /// which from Siri looks like nothing happened at all (20).
    static let openAppWhenRun = true

    @Parameter(
        title: "Teks",
        description: "Materi yang mau disimpan.",
        inputOptions: String.IntentInputOptions(multiline: true)
    )
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            // Never a dead end: say what to do, not just that it failed (20).
            return .result(dialog: "Teksnya kosong. Coba salin materinya dulu, lalu ulangi.")
        }

        CaptureQueue.enqueue(PendingCapture(rawText: trimmed, sourceType: .text))
        // Length, never content (16).
        AppLog.queue.notice("Intent queued a capture, chars=\(trimmed.count)")

        return .result(dialog: "Tersimpan. Kartunya dibuat begitu littlebrain terbuka.")
    }
}
