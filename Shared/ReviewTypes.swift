//
//  ReviewTypes.swift
//  littlebrain
//

import Foundation

/// In Shared because extensions answer cards too and must describe the
/// answer without touching SwiftData (15D.1).
enum ReviewResult: String, Codable, CaseIterable, Sendable {
    case remembered
    case forgot
}

/// Which surface the answer came from — used to see which one actually works.
enum ReviewSurface: String, Codable, CaseIterable, Sendable {
    case notification
    case widget
    case inApp
}
