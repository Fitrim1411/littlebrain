//
//  TimeScale.swift
//  meboost
//

import Foundation

/// Time compression for testing. A full Leitner cycle takes 55 days in
/// production and 55 minutes in debug (15B.1).
enum TimeScale: String, CaseIterable {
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
}

extension TimeScale {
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
