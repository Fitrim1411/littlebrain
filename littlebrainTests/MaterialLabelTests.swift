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

    /// What the user asked for, in their own words: "cuman 1 sub inti gitu
    /// misal langsung docker, bukan docker adalah platform bllalalalala".
    @Test("Materi yang mendefinisikan satu hal dinamai hal itu")
    func aDefinedAndRepeatedTermBecomesTheLabel() {
        let note = Note(sourceType: .typed, rawText: """
        Docker adalah platform untuk menjalankan aplikasi di dalam container. \
        Container adalah paket berisi aplikasi beserta seluruh kebutuhannya. \
        Berbeda dengan mesin virtual, Docker memakai kernel sistem operasi \
        yang sama dengan host, sehingga jauh lebih ringan. Image Docker \
        dibangun dari Dockerfile.
        """)
        #expect(note.materialLabel == "Docker")
    }

    /// The user's own words outrank anything read out of the material. Asked
    /// for directly: "iya, ringkasan yang menang aja kalau udah diedit".
    @Test("Ringkasan yang diedit sendiri mengalahkan istilah di materi")
    func anEditedSummaryWinsOverTheSubject() {
        let note = Note(
            sourceType: .typed,
            rawText: "Docker adalah platform untuk menjalankan aplikasi di dalam container. "
                + "Docker memakai kernel yang sama dengan host.",
            summary: "Kuliah 3 — kontainerisasi",
            summaryEdited: true
        )
        #expect(note.materialLabel == "Kuliah 3 — kontainerisasi")
    }

    /// The same note before the user touches it. A summary the agent wrote is
    /// not the user's own, so the subject still wins.
    @Test("Ringkasan dari agent tidak mengalahkan istilah di materi")
    func anAgentSummaryDoesNotWin() {
        let note = Note(
            sourceType: .typed,
            rawText: "Docker adalah platform untuk menjalankan aplikasi di dalam container. "
                + "Docker memakai kernel yang sama dengan host.",
            summary: "Pengantar kontainerisasi dan cara kerjanya"
        )
        #expect(note.materialLabel == "Docker")
    }

    @Test("Ringkasan sendiri yang kepanjangan tetap dipotong")
    func anEditedSummaryIsStillShortened() {
        let note = Note(
            sourceType: .typed,
            rawText: "Apa pun",
            summary: "Catatan kuliah jaringan komputer pertemuan ketiga tentang protokol dan lapisannya",
            summaryEdited: true
        )
        #expect(note.materialLabel.count <= 49)
        #expect(note.materialLabel.hasSuffix("…"))
    }

    /// The parenthetical is cut by `DefinitionCards.cleaned`, so the label is
    /// the term rather than the term and its expansion.
    @Test("Singkatan dipakai tanpa kepanjangannya")
    func anAbbreviationLosesItsExpansion() {
        let note = Note(sourceType: .text, rawText: """
        UUID (Universally Unique Identifier) adalah kode 128-bit berupa \
        rangkaian 36 karakter alfanumerik yang dijamin unik secara global. \
        UUID dipakai sebagai kunci utama basis data ketika beberapa mesin \
        membuat baris baru sekaligus.
        """)
        #expect(note.materialLabel == "UUID")
    }

    /// A glossary defines several things and is about none of them. Verbatim
    /// from the eval dataset, which defines four terms in four sentences —
    /// labelling every card in it "Bandwidth" is the confusion the line was
    /// added to end.
    @Test("Daftar istilah tidak diakui punya satu sub inti")
    func aGlossaryFallsBackToTheTitle() {
        let note = Note(sourceType: .text, rawText: """
        Latency adalah waktu yang dibutuhkan satu paket data untuk sampai \
        dari pengirim ke penerima, diukur dalam milidetik. Bandwidth adalah \
        jumlah data yang bisa lewat per detik. Throughput adalah jumlah data \
        yang benar-benar sampai. Packet loss adalah bagian data yang hilang \
        di jalan.
        """)
        #expect(note.materialLabel != "Latency")
        #expect(note.materialLabel != "Bandwidth")
        #expect(note.materialLabel.hasPrefix("Latency adalah"))
    }

    /// Defined once and never returned to. One mention is a line in a list,
    /// not a subject.
    @Test("Istilah yang cuma disebut sekali tidak jadi nama materi")
    func aTermMentionedOnceIsNotASubject() {
        let note = Note(sourceType: .text, rawText: """
        Garbage collection adalah proses otomatis membebaskan memori yang \
        sudah tidak dipakai. Objek yang tidak terjangkau memorinya \
        dikembalikan ke sistem.
        """)
        #expect(note.materialLabel != "Garbage collection")
    }

    /// Prose that never defines its own subject, verbatim from the eval
    /// dataset. Measured before this was built: the most frequent word here is
    /// "lebih", the most frequent capitalised word is "GHz", and the most
    /// repeated sentence opener is "Gelombang" — so the title, which is long
    /// but true, is what it falls back to.
    @Test("Materi yang tidak mendefinisikan apa pun memakai judulnya")
    func proseWithoutADefinitionKeepsTheTitle() {
        let note = Note(sourceType: .text, rawText: """
        WiFi mengirim data lewat gelombang radio, bukan lewat kabel. Router \
        menerima data dari internet melalui kabel, lalu memancarkannya \
        sebagai gelombang ke sekitarnya. Frekuensi 2,4 GHz merambat lebih \
        jauh, tetapi lebih lambat.
        """)
        #expect(note.materialLabel != "GHz")
        #expect(note.materialLabel.hasPrefix("WiFi mengirim data"))
    }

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
