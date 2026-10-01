//
//  CapturedTextTests.swift
//  littlebrainTests
//

import Testing
@testable import littlebrain

@Suite("Atribusi yang ikut tersalin")
struct CapturedTextTests {

    // MARK: - What the sites actually append

    /// The shape that prompted the rule. Kompas writes this onto the
    /// clipboard after whatever was selected, and none of it was chosen by
    /// the person doing the selecting.
    @Test func theKompasFooterGoes() {
        let text = """
        RAM menentukan berapa banyak aplikasi yang bisa berjalan bersamaan.

        Artikel ini telah tayang di Kompas.com dengan judul "Beda RAM dan \
        penyimpanan", Klik untuk baca: https://tekno.kompas.com/read/12345
        """
        #expect(
            CapturedText.withoutAttribution(text)
            == "RAM menentukan berapa banyak aplikasi yang bisa berjalan bersamaan."
        )
    }

    @Test func aBareLinkOnItsOwnLineGoes() {
        let text = "Latency diukur dalam milidetik.\nhttps://example.com/artikel"
        #expect(
            CapturedText.withoutAttribution(text) == "Latency diukur dalam milidetik."
        )
    }

    @Test func aNamedSourceWithoutALinkGoes() {
        let text = "Throughput selalu sama atau lebih kecil daripada bandwidth.\nSumber: Kompas.com"
        #expect(
            CapturedText.withoutAttribution(text)
            == "Throughput selalu sama atau lebih kecil daripada bandwidth."
        )
    }

    /// Several of them stacked up, which is what actually arrives.
    @Test func everyTrailingAttributionLineGoes() {
        let text = """
        Packet loss adalah persentase paket yang tidak pernah sampai.

        Baca selengkapnya di sini
        Sumber: Detik.com
        https://inet.detik.com/read/999
        """
        #expect(
            CapturedText.withoutAttribution(text)
            == "Packet loss adalah persentase paket yang tidak pernah sampai."
        )
    }

    // MARK: - Source chips inside the text

    /// The shape read off a real share from Google's AI Mode: the pill after
    /// the first paragraph arrives as two lines, sitting between the paragraph
    /// and the heading that follows it.
    @Test func aChipBetweenTwoParagraphsGoes() {
        let text = """
        Sysadmin bertanggung jawab atas konfigurasi dan operasi server.

        Wikipedia
         +2
        Core Responsibilities
        """
        #expect(
            CapturedText.withoutAttribution(text) == """
            Sysadmin bertanggung jawab atas konfigurasi dan operasi server.

            Core Responsibilities
            """
        )
    }

    /// The second pill on that page sits at the very end, where it leaves a
    /// blank line the tail rule then clears.
    @Test func aChipAtTheEndGoes() {
        let text = "Troubleshooting menutup siklus perawatan.\n\nMacrium\n +5"
        #expect(
            CapturedText.withoutAttribution(text) == "Troubleshooting menutup siklus perawatan."
        )
    }

    /// A counter is only half the shape. With no name above it there is no
    /// chip, and nothing may be taken from the material.
    @Test func aCounterWithNothingAboveItTakesNothing() {
        #expect(CapturedText.withoutAttribution("+2\nCache menyimpan hasil sementara.")
                == "Cache menyimpan hasil sementara.")
    }

    // MARK: - The material itself is never touched

    /// The rule reads whole lines. A counter inside a sentence is arithmetic,
    /// not a chip.
    @Test func aPlusInsideASentenceStays() {
        let text = "Skornya naik +2 setelah percobaan kedua."
        #expect(CapturedText.withoutAttribution(text) == text)
    }


    /// It reads the tail and stops. A link in the middle belongs to whatever
    /// the user was reading, and the lines after it are material.
    @Test func aLinkInsideTheMaterialStays() {
        let text = """
        Dokumentasinya ada di https://developer.apple.com.
        Bagian yang penting adalah bagaimana scheduler membagi waktu.
        """
        #expect(CapturedText.withoutAttribution(text) == text)
    }

    /// "Sumber" without a colon is an ordinary Indonesian word, and the rule
    /// must not take a sentence that opens with it.
    @Test func anOrdinarySentenceSurvives() {
        let text = "Matahari adalah sumber energi utama dalam fotosintesis."
        #expect(CapturedText.withoutAttribution(text) == text)
    }

    @Test func textWithNoAttributionIsOnlyTrimmed() {
        #expect(CapturedText.withoutAttribution("  RAM itu memori sementara.\n\n") == "RAM itu memori sementara.")
    }

    // MARK: - The guard

    /// Material that is nothing but links comes back whole rather than empty.
    /// A dirty note is recoverable; a note the user never got is not.
    @Test func nothingButLinksIsKeptRatherThanErased() {
        let text = "https://example.com/satu\nhttps://example.com/dua"
        #expect(CapturedText.withoutAttribution(text) == text)
    }

    @Test func emptyTextStaysEmpty() {
        #expect(CapturedText.withoutAttribution("   \n  ").isEmpty)
    }
}
