//
//  StartReviewIntent.swift
//  littlebrain
//

import AppIntents
import SwiftData
import Foundation
import OSLog

/// "Mulai review di littlebrain" (16).
///
/// Opens the app straight into a session rather than onto the note list, using
/// the same router the notification tap uses — so there is one way in, and it
/// behaves the same however it was triggered.
struct StartReviewIntent: AppIntent {
    static let title: LocalizedStringResource = "Mulai review"
    static let description = IntentDescription(
        "Buka littlebrain langsung ke sesi review kartu yang jatuh tempo.",
        categoryName: "Review"
    )

    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let due = dueCount()
        guard due > 0 else {
            // Opening into an empty session would be a dead end, so this stops
            // at the note list and says why (20).
            return .result(dialog: "Belum ada kartu yang jatuh tempo. Latihan bebas tetap bisa dari halaman utama.")
        }

        NotificationRouter.shared.shouldStartReview = true
        AppLog.queue.notice("Intent started a review, due=\(due)")
        return .result(dialog: due == 1 ? "Ada satu kartu. Mulai sekarang." : "Ada \(due) kartu. Mulai sekarang.")
    }

    /// Counted the same way every other surface counts it: active cards whose
    /// date has passed, never snoozed or rejected ones.
    private func dueCount() -> Int {
        guard let container = AppContainer.storeOrNil else { return 0 }
        let context = ModelContext(container)
        let cards = (try? context.fetch(FetchDescriptor<Card>())) ?? []
        return cards.filter { $0.state == .active && LeitnerScheduler.isDue($0.nextReviewAt) }.count
    }
}
