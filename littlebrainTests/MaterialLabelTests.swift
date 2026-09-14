//
//  MaterialLabelTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

/// The line under a question that says which material it came from.
///
/// It has to fit on one line in a notification banner, so it is cut — and
/// where it is cut is the whole of what can go wrong here.
@Suite("Nama materi di bawah pertanyaan")
struct MaterialLabelTests {

    @Test("Judul pendek dipakai apa adanya")
    func aShortTitleIsLeftAlone() {
        let note = Note(sourceType: .text, rawText: "Apa pun", summary: "Dasar jaringan")
        #expect(note.materialLabel == "Dasar jaringan")
    }

    /// Cut at a word, never mid-word: "Wi-Fi mengirim da…" reads as a glitch,
    /// "Wi-Fi mengirim…" reads as a title that was shortened.
    @Test("Judul panjang dipotong di spasi, bukan di tengah kata")
    func aLongTitleIsCutAtAWord() throws {
        let note = Note(
            sourceType: .text,
            rawText: "Apa pun",
            summary: "Wi-Fi mengirimkan data lewat gelombang radio pada frekuensi 2,4 GHz"
        )
        let label = note.materialLabel

        #expect(label.count <= 49)
        #expect(label.hasSuffix("…"))
        let words = note.displayTitle.split(separator: " ").map(String.init)
        let kept = label.dropLast().split(separator: " ").map(String.init)
        // Every word that survived is a whole word from the title.
        #expect(kept.allSatisfy { words.contains($0) })
    }

    /// One unbroken string longer than the bound — a URL, or German. There is
    /// no space to cut at, and cutting nowhere would defeat the bound.
    @Test("Judul tanpa spasi tetap dipotong")
    func aTitleWithNoSpacesIsStillCut() {
        let note = Note(
            sourceType: .text,
            rawText: "Apa pun",
            summary: String(repeating: "a", count: 120)
        )
        #expect(note.materialLabel.count == 49)
    }

    /// A note with no summary yet falls back to `displayTitle`, which always
    /// returns something — so this line never renders empty.
    @Test("Catatan tanpa ringkasan tetap punya nama materi")
    func aNoteWithoutASummaryStillHasALabel() {
        let note = Note(sourceType: .text, rawText: "Materi yang belum diringkas oleh agent.")
        #expect(!note.materialLabel.isEmpty)
    }
}
