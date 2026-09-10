//
//  AppGroup.swift
//  littlebrain
//

import Foundation

/// The one place the App Group identifier is written down.
///
/// `nonisolated` because this is the root of a chain the extensions read from
/// off the main actor. `UserDefaults` is thread-safe; the main-actor isolation
/// this used to inherit from the build setting was never real.
nonisolated enum AppGroup {
    static let identifier = "group.com.fitrimaharani.meboost"

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: identifier)
    }
}
