//
//  ChooseOptionIntent.swift
//  littlebrain
//

import AppIntents
import Foundation
import OSLog

/// Tapping one option of a picker on the widget (4.2).
///
/// Does what `AnswerCardIntent` does and one thing more. The answer goes to
/// the App Group queue exactly the same way, so the Leitner arithmetic still
/// lives in one place (15D.4) — but the card is also marked as having been
/// chosen on, which is what keeps it on screen long enough to say whether the
/// tap was right. See `WidgetChoice`.
///
/// Right and wrong are worked out here rather than passed in. The widget has
/// the answer in its snapshot and could send a `Bool`, but an intent is also
/// a Shortcut anyone can build, and one that takes "was I correct?" as a
/// parameter is one that can be told the wrong thing. Reading the snapshot
/// costs nothing and cannot be argued with.
///
/// Never touches SwiftData, for the reason every intent here does not: one
/// writer over one store (15D.1).
struct ChooseOptionIntent: AppIntent {
    static let title: LocalizedStringResource = "Pilih jawaban kartu"
    static let description = IntentDescription(
        "Jawab satu kartu pilihan ganda tanpa membuka aplikasi.",
        categoryName: "Review"
    )

    static let openAppWhenRun = false

    @Parameter(title: "Kartu")
    var cardID: String

    @Parameter(title: "Pilihan")
    var option: String

    init() {}

    /// Used by the widget, which knows the card it is showing.
    init(cardID: UUID, option: String) {
        self.cardID = cardID.uuidString
        self.option = option
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let id = UUID(uuidString: cardID) else {
            AppLog.queue.error("Choice intent got an unusable card id")
            return .result(dialog: "Kartunya tidak dikenali. Coba jawab dari dalam aplikasi.")
        }
        guard let card = WidgetStore.read().cards.first(where: { $0.id == id }) else {
            // The snapshot moved on under the tap. Saying so beats recording
            // an answer against a card nobody can name (no dead ends).
            AppLog.queue.error("Choice intent could not find its card in the snapshot")
            return .result(dialog: "Kartunya sudah berganti. Buka aplikasi untuk melanjutkan.")
        }

        let correct = option == card.answer
        WidgetChoice.choose(id, option: option)
        AnswerQueue.enqueue(
            PendingAnswer(cardID: id, result: correct ? .remembered : .forgot, surface: .widget)
        )
        // Counts and verdicts only, never the option's text (16).
        AppLog.queue.notice("Choice intent queued an answer, correct=\(correct)")

        // Same reason as `AnswerCardIntent`: WidgetKit reloads after its own
        // button, but a Shortcut built on this reloads nothing.
        WidgetRefresh.reload()

        return .result(dialog: correct ? "Benar." : "Belum tepat. Jawabannya ada di widget.")
    }
}
