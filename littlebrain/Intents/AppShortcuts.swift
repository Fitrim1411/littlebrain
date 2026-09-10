//
//  AppShortcuts.swift
//  littlebrain
//

import AppIntents

/// The phrases Siri listens for (16).
///
/// Every phrase must contain `\(.applicationName)`; the system rejects any
/// that does not, silently, and the shortcut then simply never fires. The
/// token resolves to the app's name and to whatever the user has renamed it
/// to, so it is not a placeholder to work around.
///
/// Indonesian, because that is the language of the app and of the person using
/// it — and because a phrase you have to translate in your head before saying
/// it is a phrase you stop using. Several wordings per intent, since people do
/// not say the same sentence twice: "buka", "mulai", "ayo" all reach review.
struct LittlebrainShortcuts: AppShortcutsProvider {
    /// Shown on the shortcut tiles in the Shortcuts app.
    static let shortcutTileColor = ShortcutTileColor.teal

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartReviewIntent(),
            phrases: [
                "Mulai review di \(.applicationName)",
                "Review kartu di \(.applicationName)",
                "Ayo belajar di \(.applicationName)",
                "Buka kartu hari ini di \(.applicationName)"
            ],
            shortTitle: "Mulai review",
            systemImageName: "rectangle.stack"
        )
        AppShortcut(
            intent: SaveNoteIntent(),
            phrases: [
                "Simpan catatan di \(.applicationName)",
                "Catat ini di \(.applicationName)",
                "Tambah catatan baru di \(.applicationName)"
            ],
            shortTitle: "Simpan catatan",
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent: SearchNotesIntent(),
            phrases: [
                "Cari catatan di \(.applicationName)",
                "Cari di \(.applicationName)",
                "Catatan tentang apa saja di \(.applicationName)"
            ],
            shortTitle: "Cari catatan",
            systemImageName: "magnifyingglass"
        )
    }
}
