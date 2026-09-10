//
//  MaterialFilterTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

@Suite("Menyaring baris tabel dari materi")
struct MaterialFilterTests {

    /// The note that prompted this, as it was actually shared: two lines of
    /// prose and a comparison table pasted underneath. The model read all of
    /// it and returned no cards.
    private let dockerNote = """
        Docker menggunakan teknologi kontainerisasi yang berbagi kernel sistem \
        operasi (OS) host, sedangkan Virtual Machine (VM) melakukan emulasi \
        perangkat keras dan menjalankan OS penuh di atasnya.
        Berikut adalah perbandingan mendalam antara keduanya:
        Fitur\tDocker (Container)\tVirtual Machine (VM)
        Arsitektur\tBerbagi kernel OS host, terisolasi di tingkat proses.\tMemiliki OS tamu (Guest OS) sendiri di atas Hypervisor.
        Ukuran File\tSangat kecil (biasanya dalam ukuran Megabyte/MB).\tSangat besar (biasanya dalam ukuran Gigabyte/GB).
        Waktu Boot\tInstan, dalam hitungan detik.\tLambat, membutuhkan waktu beberapa menit.
        """

    // MARK: - Telling a row from a sentence

    @Test func aTabbedRowIsATableRow() {
        #expect(MaterialFilter.isTableRow("Fitur\tDocker (Container)\tVirtual Machine (VM)"))
    }

    @Test func columnsSeparatedBySpacesAreATableRowToo() {
        #expect(MaterialFilter.isTableRow("Waktu Boot   Instan, dalam hitungan detik."))
    }

    @Test func aPlainSentenceIsNotATableRow() {
        #expect(!MaterialFilter.isTableRow(
            "Kernel adalah inti dari sistem operasi yang menjembatani perangkat lunak dan keras."
        ))
    }

    /// The whole reason the gap is three and not two: a double space is an
    /// ordinary typing slip, and losing a sentence to one would be worse than
    /// keeping a table row.
    @Test func aDoubleSpaceIsATypingSlipRatherThanAColumn() {
        #expect(!MaterialFilter.isTableRow("Kernel adalah inti dari  sistem operasi komputer."))
    }

    /// Headings carry the subject — "Arsitektur", "Ukuran File" — and the
    /// model needs them. Only rows go.
    @Test func aHeadingIsKept() {
        #expect(!MaterialFilter.isTableRow("Berikut adalah perbandingan mendalam antara keduanya:"))
        #expect(!MaterialFilter.isTableRow("Arsitektur"))
    }

    @Test func anIndentedLineIsNotATableRow() {
        #expect(!MaterialFilter.isTableRow("    Kernel menjembatani perangkat lunak dan perangkat keras."))
    }

    // MARK: - What the model is left with

    /// Measured on the note as shared: 607 characters in, 245 out. That
    /// number is also why there is no length floor in `withoutTableRows` — a
    /// floor at one chunk's worth of prose would have handed this table
    /// straight back.
    @Test func theTableGoesAndTheProseStays() {
        let prose = MaterialFilter.withoutTableRows(dockerNote)
        #expect(prose.contains("Docker menggunakan teknologi kontainerisasi"))
        #expect(prose.contains("Berikut adalah perbandingan mendalam"))
        #expect(!prose.contains("Hypervisor"))
        #expect(!prose.contains("Megabyte"))
        #expect(prose.count < dockerNote.count / 2)
    }

    @Test func proseWithoutATableIsUntouched() {
        let text = """
            Kernel adalah inti dari sistem operasi yang bertindak sebagai jembatan.
            Fungsi utamanya adalah pengelolaan CPU, RAM, dan perangkat masukan.
            """
        #expect(MaterialFilter.withoutTableRows(text) == text)
    }

    /// The dead end this must not create: a note that is nothing but a table
    /// would come back empty, and an empty note fails before the model reads
    /// it. Handing the table back keeps today's behaviour instead.
    @Test func materialThatIsOnlyATableComesBackWhole() {
        let table = """
            Fitur\tDocker\tVM
            Ukuran\tKecil\tBesar
            """
        #expect(MaterialFilter.withoutTableRows(table) == table)
    }

    @Test func emptyTextSurvives() {
        #expect(MaterialFilter.withoutTableRows("").isEmpty)
    }

    // MARK: - And the scissors stop cutting rows up

    /// A cell that happens to say "adalah" would otherwise give a term made of
    /// table furniture.
    @Test func aTableRowDoesNotBecomeADefinitionCard() {
        let text = """
            Istilah\tKernel adalah inti sistem operasi\tCatatan tambahan di sini
            """
        #expect(DefinitionCards.extract(from: text).isEmpty)
    }

    /// The prose in the same note still works, so the filter has not taken the
    /// material with the table.
    @Test func aDefinitionOutsideTheTableStillBecomesACard() throws {
        let text = """
            Kernel adalah inti dari sistem operasi yang menjembatani perangkat lunak dan keras.
            Fitur\tDocker\tVM
            """
        let card = try #require(DefinitionCards.extract(from: text).first)
        #expect(card.question == "Apa itu Kernel?")
    }
}
