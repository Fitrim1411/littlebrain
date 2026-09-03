//
//  SourceType.swift
//  meboost
//

import Foundation

/// Where a note came from (section 3). Shared with extensions, so it must
/// stay free of SwiftData.
enum SourceType: String, Codable, CaseIterable, Sendable {
    case safariExtension
    case screenshot
    case text
    case url
}
