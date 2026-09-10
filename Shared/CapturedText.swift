//
//  CapturedText.swift
//  littlebrain
//

import Foundation

/// Removes what the source added *after* the user stopped selecting.
///
/// PROJECTC3 §3.1 decided that text arrives as it is, and rests the whole
/// capture path on one claim: when the user selects, they are saying which
/// part matters, and that curation is free. This does not argue with that.
/// Indonesian news sites — Kompas, Detik, Tribun — append an attribution line
/// to whatever is copied, after the selection ends. The user did not select
/// those words. Stripping them restores the curation rather than overriding
/// it, which is why nothing here looks at the body of the text.
///
/// It matters beyond tidiness. `rawText` becomes the haystack the Verifier
/// checks answers against, so a line reading "Artikel ini telah tayang di
/// Kompas.com dengan judul…" makes a card *about that line* pass rule 1
/// legitimately — the words really are in the material. §3.1 says as much
/// itself: dirty text produces cards about footers, and those cards clear the
/// Verifier, because the Verifier catches invention and not input.
///
/// Deliberately not a boilerplate remover. It reads only the tail, never
/// guesses at ads or navigation, and parses nothing — so §3.1's "nol
/// perawatan" still holds. Nobody has to maintain a selector.
enum CapturedText {
    /// Drops trailing attribution lines, stopping at the first line that is
    /// part of the material.
    static func withoutAttribution(_ text: String) -> String {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        while let last = lines.last, isAttribution(last) {
            lines.removeLast()
        }

        let cleaned = lines.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // A note kept dirty beats a note emptied by a rule that misread it.
        // Material that is *nothing but* links is unusual, and losing it
        // silently would be the worse failure of the two.
        return cleaned.isEmpty ? text.trimmingCharacters(in: .whitespacesAndNewlines) : cleaned
    }

    /// A trailing line carrying a link is attribution whatever it says.
    ///
    /// This is the half that needs no vocabulary, and it does most of the
    /// work: "Klik untuk baca: https://…" and a bare URL are both caught by
    /// it, and so is whatever the next site invents. Material rarely ends on
    /// a link, and §3.2 decided the app takes no URLs anyway.
    ///
    /// The named prefixes only cover the lines that carry no link at all,
    /// such as "Sumber: Kompas.com". That list is short on purpose: every
    /// entry is a thing to maintain, and the link rule already covers the
    /// shape they share.
    private static func isAttribution(_ line: Substring) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty { return true }
        if trimmed.contains("http://") || trimmed.contains("https://") { return true }
        return prefixes.contains(where: trimmed.hasPrefix)
    }

    private static let prefixes = [
        "sumber:", "source:", "baca selengkapnya", "artikel ini telah tayang",
        "klik untuk baca", "read more", "via ", "copyright", "©", "hak cipta"
    ]
}
