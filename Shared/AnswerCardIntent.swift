//
//  AnswerCardIntent.swift
//  littlebrain
//

import AppIntents
import Foundation
import OSLog

/// Answering a card from outside the app — the widget, and any Shortcut the
/// user builds (3E, 15D.1).
///
/// In `Shared` rather than with the other intents, because the widget runs in
/// its own process and has to compile this too. Nothing here needs the app: it
/// writes one queue entry and returns.
///
/// Never touches SwiftData. It writes one `PendingAnswer` to the App Group and
/// returns; the main app applies it through the same `ReviewService` path a
/// tap in the app uses, so the Leitner arithmetic exists in exactly one place
/// (15D.4).
///
/// `openAppWhenRun` is false on purpose. The whole point of answering from a
/// widget is not opening the app: the queue write takes milliseconds and the
/// box moves the next time the app is looked at.
struct AnswerCardIntent: AppIntent {
    static let title: LocalizedStringResource = "Jawab kartu"
    static let description = IntentDescription(
        "Catat jawaban satu kartu tanpa membuka aplikasi.",
        categoryName: "Review"
    )

    static let openAppWhenRun = false

    @Parameter(title: "Kartu")
    var cardID: String

    @Parameter(title: "Ingat")
    var remembered: Bool

    init() {}

    /// Used by the widget, which knows the card it is showing.
    init(cardID: UUID, remembered: Bool) {
        self.cardID = cardID.uuidString
        self.remembered = remembered
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let id = UUID(uuidString: cardID) else {
            AppLog.queue.error("Intent got an unusable card id")
            return .result(dialog: "Kartunya tidak dikenali. Coba jawab dari dalam aplikasi.")
        }

        AnswerQueue.enqueue(
            PendingAnswer(cardID: id, result: remembered ? .remembered : .forgot, surface: .widget)
        )
        // The card is done, so its answer stops being on show. Left behind,
        // the marker would hand the *next* card's question its answer for
        // free, which is the one thing the widget is built not to do (2).
        WidgetReveal.clear()
        AppLog.queue.notice("Intent queued an answer, remembered=\(remembered)")

        // WidgetKit reloads a widget after its own button runs an intent, but
        // this intent is also a Shortcut the user can build — and from there
        // nothing reloads anything, so the widget would go on offering a card
        // that has already been answered.
        WidgetRefresh.reload()

        return .result(
            dialog: remembered
                ? "Tercatat. Kartunya naik satu kotak."
                : "Tercatat. Kartunya kembali ke kotak satu."
        )
    }
}
