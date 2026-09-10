//
//  RevealAnswerIntent.swift
//  littlebrain
//

import AppIntents
import Foundation
import OSLog

/// Asking the widget for the answer to the card it is showing.
///
/// The middle step a flashcard needs, and the one the widget was missing: the
/// question, then the answer, then whether you had it. The notification has
/// had it since 3E; this is the same three steps on the home screen.
///
/// Writes one flag and returns, exactly like `AnswerCardIntent`, and touches
/// SwiftData no more than that one does — extensions do not open the store
/// (15D.1). `openAppWhenRun` is false for the same reason as there: the point
/// of the widget is not opening the app.
struct RevealAnswerIntent: AppIntent {
    static let title: LocalizedStringResource = "Lihat jawaban kartu"
    static let description = IntentDescription(
        "Tampilkan jawaban kartu yang sedang ada di widget.",
        categoryName: "Review"
    )

    static let openAppWhenRun = false

    @Parameter(title: "Kartu")
    var cardID: String

    init() {}

    /// Used by the widget, which knows the card it is showing.
    init(cardID: UUID) {
        self.cardID = cardID.uuidString
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: cardID) else {
            AppLog.queue.error("Reveal intent got an unusable card id")
            return .result()
        }

        WidgetReveal.reveal(id)
        // WidgetKit reloads after its own button runs an intent, but this is
        // also a Shortcut someone could build, and from there nothing reloads
        // anything — the same reason `AnswerCardIntent` calls this.
        WidgetRefresh.reload()

        return .result()
    }
}
