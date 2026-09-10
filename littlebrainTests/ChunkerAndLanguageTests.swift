//
//  ChunkerAndLanguageTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

/// Stage 13. Both of these run before the model is ever called, so a mistake
/// here is invisible in the model's output and blamed on the model instead.
@Suite("Pemotongan dan bahasa")
struct ChunkerAndLanguageTests {

    private func paragraphs(_ count: Int, each length: Int = 400) -> String {
        (0..<count)
            .map { "Paragraph \($0). " + String(repeating: "word ", count: length / 5) }
            .joined(separator: "\n")
    }

    // MARK: - TextChunker

    @Test func shortTextIsOneChunkWithNoLeadIn() {
        let chunks = TextChunker.chunks(of: "RAM holds data temporarily while an app runs.")
        #expect(chunks.count == 1)
        #expect(chunks.first?.leadIn.isEmpty == true)
        #expect(chunks.first?.index == 0)
    }

    @Test func emptyOrBlankTextYieldsNothing() {
        #expect(TextChunker.chunks(of: "").isEmpty)
        #expect(TextChunker.chunks(of: "   \n\n  ").isEmpty)
    }

    @Test func longTextIsSplit() {
        let chunks = TextChunker.chunks(of: paragraphs(40))
        #expect(chunks.count > 1)
        #expect(chunks.count <= TextChunker.maximumChunks)
    }

    /// Every chunk has to fit, or splitting achieved nothing.
    @Test func noChunkExceedsTheLimit() {
        for chunk in TextChunker.chunks(of: paragraphs(40)) {
            #expect(chunk.text.count <= TextChunker.maximumChunkLength,
                    "Potongan \(chunk.index) kepanjangan: \(chunk.text.count)")
        }
    }

    /// A later chunk that opens with "this" or "the second one" needs its
    /// referent, or the cards it produces are about nothing (15G.2).
    @Test func laterChunksCarryContextFromTheOneBefore() {
        let chunks = TextChunker.chunks(of: paragraphs(40))
        guard chunks.count > 1 else { return }
        for chunk in chunks.dropFirst() {
            #expect(!chunk.leadIn.isEmpty, "Potongan \(chunk.index) tanpa konteks")
            #expect(chunk.promptText.contains(chunk.leadIn))
            #expect(chunk.promptText.contains(chunk.text))
        }
    }

    @Test func chunksAreNumberedInOrder() {
        let chunks = TextChunker.chunks(of: paragraphs(40))
        #expect(chunks.map(\.index) == Array(0..<chunks.count))
    }

    /// One paragraph longer than the whole limit must still be handled, not
    /// dropped and not truncated in the middle of a word.
    @Test func aSingleOverlongParagraphIsStillSplit() {
        let monster = String(repeating: "This sentence repeats itself endlessly. ", count: 400)
        let chunks = TextChunker.chunks(of: monster)
        #expect(!chunks.isEmpty)
        for chunk in chunks {
            #expect(chunk.text.count <= TextChunker.maximumChunkLength)
        }
    }

    /// Material beyond three sections is cut, and the caller has to be able to
    /// tell the user rather than leave them guessing (20).
    @Test func truncationIsDetectable() {
        #expect(!TextChunker.wasTruncated("short"))
        #expect(TextChunker.wasTruncated(paragraphs(80)))
    }

    /// Paragraphs that pack badly produce more chunks than their total length
    /// suggests: five 3,500-character paragraphs cannot pair up inside a 6,000
    /// limit, so each becomes its own chunk and two are dropped — while the
    /// total, 17,500, sits under the 18,000 a length-based estimate would use.
    @Test func truncationIsReportedWhenChunksAreDroppedNotJustWhenTextIsLong() {
        let awkward = (0..<5)
            .map { "Section \($0). " + String(repeating: "word ", count: 700) }
            .joined(separator: "\n")

        let chunks = TextChunker.chunks(of: awkward)
        #expect(chunks.count == TextChunker.maximumChunks, "Harusnya terpotong di batas")
        #expect(TextChunker.wasTruncated(awkward),
                "Materi terpotong tetapi tidak dilaporkan: \(awkward.count) huruf")
    }

    @Test func chunkingDoesNotLoseTheOpeningOfTheMaterial() {
        let text = "First distinctive sentence here. " + paragraphs(40)
        let first = TextChunker.chunks(of: text).first
        #expect(first?.text.contains("First distinctive sentence") == true)
    }

    // MARK: - LanguageDetector

    @Test func indonesianProseIsRecognised() {
        let text = "RAM menyimpan data sementara selama aplikasi berjalan, dan isinya hilang begitu perangkat dimatikan."
        #expect(LanguageDetector.language(of: text).languageCode?.identifier == "id")
    }

    @Test func englishProseIsRecognised() {
        let text = "RAM holds data temporarily while an app runs, and its contents vanish when the device is switched off."
        #expect(LanguageDetector.language(of: text).languageCode?.identifier == "en")
    }

    /// Too short to judge. Defaulting to Indonesian is deliberate: guessing
    /// English would send Indonesian material straight to a model that refuses
    /// it, while guessing Indonesian only costs a translation that is a no-op
    /// for English (3B.6).
    @Test func textTooShortToJudgeDefaultsToIndonesian() {
        #expect(LanguageDetector.language(of: "RAM.").languageCode?.identifier == "id")
        #expect(LanguageDetector.language(of: "").languageCode?.identifier == "id")
    }

    /// The distinction the whole translation path turns on (3B.1).
    @Test func onlyLanguagesTheModelSpeakAreReadable() {
        #expect(LanguageDetector.isReadableByModel(.init(identifier: "en")))
        #expect(LanguageDetector.isReadableByModel(.init(identifier: "de")))
        #expect(LanguageDetector.isReadableByModel(.init(identifier: "vi")))
        #expect(!LanguageDetector.isReadableByModel(.init(identifier: "id")),
                "Indonesia tidak didukung model — ini dasar seluruh jalur terjemahan")
        #expect(!LanguageDetector.isReadableByModel(.init(identifier: "th")))
    }

    /// Regional variants must resolve to their base language, or English
    /// material tagged en-GB would be sent through translation for nothing.
    @Test func regionalVariantsResolveToTheirBaseLanguage() {
        #expect(LanguageDetector.isReadableByModel(.init(identifier: "en-GB")))
        #expect(LanguageDetector.isReadableByModel(.init(identifier: "pt-BR")))
        #expect(!LanguageDetector.isReadableByModel(.init(identifier: "id-ID")))
    }

    @Test func confidenceIsHigherForCleanProseThanForFragments() {
        let clean = "RAM menyimpan data sementara selama aplikasi berjalan dan isinya hilang saat perangkat dimatikan."
        #expect(LanguageDetector.confidence(of: clean) > 0.5)
    }
}
