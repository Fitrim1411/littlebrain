//
//  AppContainer.swift
//  littlebrain
//

import SwiftData
import Foundation

/// The one store, opened once (15D.1).
///
/// App Intents run inside the app's own process — the system launches it in
/// the background to perform them — so they may read the store directly. What
/// they must not do is open a *second* container onto the same file, which is
/// what a per-intent `AppSchema.makeContainer()` would have meant: two
/// containers with independent caches, disagreeing about a note the other just
/// wrote.
///
/// A `static let` is initialised once and is safe to touch from any thread, so
/// this needs no lock and no actor.
///
/// The failure is kept rather than trapped. Storage can genuinely fail — an
/// App Group that is not entitled, a migration the user declined — and the app
/// already has a screen that says so. An intent that traps here would instead
/// die silently inside Siri.
nonisolated enum AppContainer {
    static let shared = Result { try AppSchema.makeContainer() }

    /// For callers with nowhere to show an error: Siri and Shortcuts, where a
    /// thrown intent reads as "something went wrong" and nothing else.
    static var storeOrNil: ModelContainer? {
        try? shared.get()
    }
}
