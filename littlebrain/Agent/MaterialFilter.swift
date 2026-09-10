//
//  MaterialFilter.swift
//  littlebrain
//

import Foundation

/// Tells a pasted table apart from prose.
///
/// Shared material is rarely clean. A comparison table copied out of a web
/// page or a document arrives as text whose columns have collapsed into runs
/// of spaces, one row per line — twenty lines of fragments that read as
/// sentences to anything counting words. Two cards that reached a user came
/// out of material shaped like that, and the model that read the same note
/// returned nothing at all.
///
/// **Headings are deliberately not filtered.** "Arsitektur", "Ukuran File",
/// "Waktu Boot" are what tell the model the material's subject; dropping them
/// costs context and buys nothing. Only rows are dropped.
nonisolated enum MaterialFilter {
    /// Spaces in a row that read as a column gap rather than as spacing.
    ///
    /// Three rather than two, and the gap between those two numbers is the
    /// whole rule: a double space is an ordinary typing slip, a triple space
    /// is not something prose does. A tab counts on its own.
    static let columnGap = 3

    /// Whether this line is one row of a table.
    ///
    /// Structural, with no vocabulary in it — a word list would have to
    /// anticipate every subject anyone ever pastes.
    static func isTableRow(_ line: String) -> Bool {
        columns(in: line).count >= 2
    }

    private static func columns(in line: String) -> [String] {
        line
            .replacingOccurrences(of: "\t", with: String(repeating: " ", count: columnGap))
            .components(separatedBy: String(repeating: " ", count: columnGap))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// The material with its table rows removed, or the material untouched
    /// when removing them would leave nothing at all.
    ///
    /// The fallback is the point, and it is the only one. A note that is
    /// nothing but a table would otherwise come back empty, and an empty note
    /// fails the capture before the model ever reads it — trading a bad card
    /// for a dead end (20).
    ///
    /// Nothing else is guarded, deliberately. A floor was tried at one
    /// chunk's worth of prose and measured against the note that prompted all
    /// of this: 607 characters of material, 245 of them prose, so the floor
    /// would have handed the table straight back on the one case it was
    /// written for. A short paragraph is material; only nothing is not.
    static func withoutTableRows(_ text: String) -> String {
        let filtered = text
            .components(separatedBy: .newlines)
            .filter { !isTableRow($0) }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard filtered.isEmpty else { return filtered }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
