//
//  NextCardIntent.swift
//  littlebrain
//

import AppIntents
import Foundation
import OSLog

/// "Lanjut" — leaving the verdict and moving to the next card (4.2).
///
/// The only way past a verdict, and the only thing that clears
/// `WidgetChoice`. The answer was already recorded when the option was
/// tapped, so nothing is queued here: this writes nothing and removes one
/// marker, which is the whole of it.
///
/// Without it a card that has been answered would sit on the widget forever,
/// because the marker that keeps it visible is the same one nothing else
/// removes.
struct NextCardIntent: AppIntent {
    static let title: LocalizedStringResource = "Lanjut ke kartu berikutnya"
    static let description = IntentDescription(
        "Tutup hasil jawaban dan tampilkan kartu berikutnya di widget.",
        categoryName: "Review"
    )

    static let openAppWhenRun = false

    init() {}

    func perform() async throws -> some IntentResult {
        WidgetChoice.clear()
        // A picker never reveals anything, but a Shortcut could run this
        // after a flashcard was revealed, and a marker left behind hands the
        // next card its answer for free (2).
        WidgetReveal.clear()
        WidgetRefresh.reload()
        return .result()
    }
}
