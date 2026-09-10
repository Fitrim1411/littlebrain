//
//  SearchNotesIntent.swift
//  littlebrain
//

import AppIntents
import Foundation
import OSLog

/// "Cari catatan di littlebrain" (16).
///
/// Read-only, and the one intent that answers without opening the app: a
/// question deserves an answer where it was asked. Returns entities as well as
/// a spoken line, so a Shortcut can carry the result into its next step.
struct SearchNotesIntent: AppIntent {
    static let title: LocalizedStringResource = "Cari catatan"
    static let description = IntentDescription(
        "Cari catatan berdasarkan judul, isi, atau topiknya.",
        categoryName: "Catatan"
    )

    static let openAppWhenRun = false

    @Parameter(title: "Kata kunci", description: "Kata yang dicari di catatan.")
    var query: String

    func perform() async throws -> some IntentResult & ReturnsValue<[NoteEntity]> & ProvidesDialog {
        let found = try await NoteEntityQuery().entities(matching: query)
        AppLog.queue.notice("Intent searched notes, matches=\(found.count)")

        // Counts and the user's own words back, never the note's contents —
        // Siri speaks aloud, and a spoken note is a content leak with an
        // audience (16).
        let dialog: IntentDialog = switch found.count {
        case 0: "Tidak ada catatan yang cocok dengan \"\(query)\"."
        case 1: "Ada satu: \(found[0].title)."
        default: "Ada \(found.count) catatan yang cocok."
        }
        return .result(value: found, dialog: dialog)
    }
}
