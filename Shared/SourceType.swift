//
//  SourceType.swift
//  littlebrain
//

import Foundation

/// Where a note came from (3.1-3.2). Shared with extensions, so it must
/// stay free of SwiftData.
///
/// Only the two paths that exist. A `url` case was dropped with the URL path
/// (3.1), and `safariExtension` with the extension itself (3.3) — neither was
/// ever written, so no stored note can carry those raw values.
enum SourceType: String, Codable, CaseIterable, Sendable {
    case screenshot
    case text
    /// Typed or pasted inside the app itself, rather than shared into it.
    ///
    /// Nothing downstream treats this differently — the note goes to the same
    /// coordinator and the same agent. It exists so the note screen can stop
    /// telling someone their own typing was "shared text".
    case typed
}
