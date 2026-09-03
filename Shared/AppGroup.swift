//
//  AppGroup.swift
//  meboost
//

import Foundation

/// The one place the App Group identifier is written down.
enum AppGroup {
    static let identifier = "group.com.fitrimaharani.meboost"

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: identifier)
    }
}
