//
//  ReviewSettings.swift
//  littlebrain
//

import Foundation

/// What the user controls (3F.3). Stored in the App Group because the
/// notification extension reads the session limit too. Backed by UserDefaults
/// rather than stored properties, which strict concurrency would reject as
/// shared mutable state.
nonisolated enum ReviewSettings {
    static let notificationsPerDayRange = 0...5
    static let cardsPerSessionRange = 3...10

    private enum Key {
        static let notificationsPerDay = "notificationsPerDay"
        static let cardsPerSession = "cardsPerSession"
        static let deliveryHours = "deliveryHours"
        static let isPaused = "reviewPaused"
    }

    /// Zero is a real choice: review then happens only in the app (3F.3).
    static var notificationsPerDay: Int {
        get { stored(Key.notificationsPerDay, default: 3, in: notificationsPerDayRange) }
        set { AppGroup.defaults?.set(clamp(newValue, to: notificationsPerDayRange), forKey: Key.notificationsPerDay) }
    }

    static var cardsPerSession: Int {
        get { stored(Key.cardsPerSession, default: 5, in: cardsPerSessionRange) }
        set { AppGroup.defaults?.set(clamp(newValue, to: cardsPerSessionRange), forKey: Key.cardsPerSession) }
    }

    /// One hour per possible daily reminder; only the first
    /// `notificationsPerDay` of them are ever used.
    static var deliveryHours: [Int] {
        get {
            guard let stored = AppGroup.defaults?.array(forKey: Key.deliveryHours) as? [Int],
                  stored.count == defaultHours.count else { return defaultHours }
            return stored.map { clamp($0, to: 0...23) }
        }
        set { AppGroup.defaults?.set(newValue.map { clamp($0, to: 0...23) }, forKey: Key.deliveryHours) }
    }

    /// No reminders at all until switched back off. Cards still wait.
    static var isPaused: Bool {
        get { AppGroup.defaults?.bool(forKey: Key.isPaused) ?? false }
        set { AppGroup.defaults?.set(newValue, forKey: Key.isPaused) }
    }

    /// Which language the interface is drawn in. Unlike the keys above this
    /// one is not private: `@AppStorage` needs the literal key to observe it,
    /// so a change here redraws the app without a relaunch.
    static let interfaceLanguageKey = "interfaceLanguage"

    /// An unreadable or absent value means the user never chose, which is
    /// `.system` — the same answer as a fresh install.
    static var interfaceLanguage: InterfaceLanguage {
        get {
            guard let raw = AppGroup.defaults?.string(forKey: interfaceLanguageKey) else { return .system }
            return InterfaceLanguage(rawValue: raw) ?? .system
        }
        set { AppGroup.defaults?.set(newValue.rawValue, forKey: interfaceLanguageKey) }
    }

    /// Whether the debug panel and the demo buttons on a note are showing.
    ///
    /// `#if DEBUG` already keeps them out of a release build; this keeps them
    /// out of a demo. Off by default, so the app a stranger picks up is the
    /// one without them.
    static let debugToolsKey = "debugToolsEnabled"

    static var debugToolsEnabled: Bool {
        get { AppGroup.defaults?.bool(forKey: debugToolsKey) ?? false }
        set { AppGroup.defaults?.set(newValue, forKey: debugToolsKey) }
    }

    static let defaultHours = [12, 18, 21, 9, 15]

    /// The hours actually in use, earliest first.
    static var activeHours: [Int] {
        Array(deliveryHours.prefix(notificationsPerDay)).sorted()
    }

    private static func stored(_ key: String, default fallback: Int, in range: ClosedRange<Int>) -> Int {
        guard let defaults = AppGroup.defaults, defaults.object(forKey: key) != nil else { return fallback }
        return clamp(defaults.integer(forKey: key), to: range)
    }

    private static func clamp(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
