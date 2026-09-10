//
//  TimeScale.swift
//  littlebrain
//

import Foundation

/// Time compression for testing. A full Leitner cycle takes 55 days in
/// production and 55 minutes in debug (15B.1).
nonisolated enum TimeScale: String, CaseIterable {
    case production
    case debug

    var unit: TimeInterval {
        switch self {
        case .production: return 86_400
        case .debug: return 60
        }
    }

    var label: String {
        switch self {
        case .production: return "Production (1 hari = 1 hari)"
        case .debug: return "Debug (1 hari = 1 menit)"
        }
    }

    /// What one unit is actually called right now.
    ///
    /// Every interval in the app is a multiple of `unit`, so in debug mode a
    /// card waiting one unit has waited a minute — and calling that "1 hari"
    /// on screen is simply false. Seen in the wild: a note saved an hour
    /// earlier was described as "menunggu 82 hari".
    var unitName: String {
        switch self {
        case .production: return "hari"
        case .debug: return "menit"
        }
    }
}

/// Explicitly `nonisolated`: an extension does not inherit it from the type,
/// so under `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` these members would be
/// main-actor bound and unusable as default arguments.
nonisolated extension TimeScale {
    /// Shared with @AppStorage in DebugPanelView.
    static let storageKey = "timeScale"

    /// Backed by UserDefaults rather than a stored static, which strict
    /// concurrency would reject as shared mutable state.
    static var current: TimeScale {
        get {
            let raw = UserDefaults.standard.string(forKey: storageKey) ?? ""
            return TimeScale(rawValue: raw) ?? .production
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: storageKey)
        }
    }
}
