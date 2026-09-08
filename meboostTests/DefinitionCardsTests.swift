//
//  DefinitionCardsTests.swift
//  meboostTests
//

import Testing
import Foundation
@testable import meboost

@Suite("Kartu definisi dari materinya sendiri")
struct DefinitionCardsTests {

    // MARK: - The card the user asked for

    /// The material that started this: shared, processed, and returned without
    /// the one card the user wanted.
    @Test func theUUIDSentenceBecomesTheCardItAlwaysShouldHave() throws {
        let text = """
            UUID (Universally Unique Identifier) adalah kode 128-bit berupa rangkaian \
            36 karakter alfanumerik yang dijamin unik secara global.
            """
        let cards = DefinitionCards.extract(from: text)
        let card = try #require(cards.first)

        #expect(card.question == "Apa itu UUID?")
        #expect(card.answer.hasPrefix("kode 128-bit"))
        #expect(card.format == .flashcard)
    }

    /// The answer is a literal copy of the material, which is the whole
    /// argument for doing this in code: it cannot be invented.
    @Test func theAnswerIsTakenWordForWordFromTheMaterial() throws {
        let text = "Latency adalah waktu tempuh satu paket data dari pengirim ke penerima."
        let card = try #require(DefinitionCards.extract(from: text).first)
        #expect(text.contains(card.answer))
    }

    @Test func severalDefinitionsInOneNoteAllBecomeCards() {
        let text = """
            Latency adalah waktu tempuh satu paket dari pengirim ke penerima.
            Bandwidth adalah jumlah data yang bisa dikirim per satuan waktu.
            Throughput adalah jumlah data yang benar-benar sampai per satuan waktu.
            """
        let questions = DefinitionCards.extract(from: text).map(\.question)
        #expect(questions == ["Apa itu Latency?", "Apa itu Bandwidth?", "Apa itu Throughput?"])
    }

    /// Capped, so a glossary cannot crowd out everything the model found.
    @Test func aPageOfDefinitionsStopsAtTheLimit() {
        let text = (1...10)
            .map { "Istilah\($0) adalah sesuatu yang dijelaskan di materi ini." }
            .joined(separator: "\n")
        #expect(DefinitionCards.extract(from: text).count == DefinitionCards.limit)
    }

    /// Material often defines the same thing twice, loosely then precisely.
    @Test func theSameTermDefinedTwiceGivesOneCard() {
        let text = """
            Cache adalah tempat menyimpan data yang sering dipakai.
            Cache adalah lapisan penyimpanan cepat di antara dua lapisan lambat.
            """
        #expect(DefinitionCards.extract(from: text).count == 1)
    }

    // MARK: - Sentences that merely contain the word

    /// The guard that keeps this from turning every "adalah" into a card. A
    /// term is a name; a long left side is a clause doing ordinary work.
    @Test func aClauseIsNotADefinition() {
        #expect(DefinitionCards.split(
            "Yang membuat perangkat terasa lambat adalah penyimpanan yang jauh lebih lambat"
        ) == nil)
        #expect(DefinitionCards.split(
            "Salah satu penyebab utama sinyal melemah adalah dinding tebal di antara keduanya"
        ) == nil)
    }

    @Test func aMeaningTooShortToBeOneIsRefused() {
        #expect(DefinitionCards.split("RAM adalah memori") == nil)
    }

    @Test func aSentenceWithoutTheWordProducesNothing() {
        #expect(DefinitionCards.extract(from: "RAM menyimpan data selama ada daya.").isEmpty)
    }

    /// English material never contains the word, so nothing has to decide
    /// which language this is.
    @Test func englishMaterialIsUntouched() {
        let text = "A cache is a storage layer between a slow store and a fast consumer."
        #expect(DefinitionCards.extract(from: text).isEmpty)
    }

    @Test func emptyTextProducesNothing() {
        #expect(DefinitionCards.extract(from: "").isEmpty)
    }

    // MARK: - The cards still have to get past the Verifier

    /// Nothing here is exempt from the guard, only from the model. Checked end
    /// to end rather than asserted in prose.
    @Test @MainActor func anExtractedCardSurvivesTheVerifier() {
        let text = """
            UUID (Universally Unique Identifier) adalah kode 128-bit berupa rangkaian \
            36 karakter alfanumerik yang dijamin unik secara global.
            """
        let kept = Verifier.accept(
            DefinitionCards.extract(from: text),
            sourceText: text,
            language: Locale.Language(identifier: "id"),
            existing: []
        )
        #expect(kept.count == 1, "Kartu definisi harus lolos Verifier, dapat \(kept.count)")
        #expect(kept.first?.question == "Apa itu UUID?")
    }
}
