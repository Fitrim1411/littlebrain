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
        let cards = DefinitionCards.extract(from: threeTerms)
        #expect(cards.count == 3)
        // The first term carries the choice card, so it is not asked twice.
        #expect(cards.map(\.question).contains("Apa itu Bandwidth?"))
        #expect(cards.map(\.question).contains("Apa itu Throughput?"))
    }

    // MARK: - The choice card, built from the material's own terms

    private let threeTerms = """
        Latency adalah waktu tempuh satu paket dari pengirim ke penerima.
        Bandwidth adalah jumlah data yang bisa dikirim per satuan waktu.
        Throughput adalah jumlah data yang benar-benar sampai per satuan waktu.
        """

    /// The format the user asked for on the material they share most. Both
    /// formats out of one note, and no second model call to get them.
    @Test func threeDefinitionsAlsoProduceAMultipleChoice() throws {
        let cards = DefinitionCards.extract(from: threeTerms)
        let choice = try #require(cards.first { $0.format == .multipleChoice })

        #expect(cards.contains { $0.format == .flashcard })
        #expect(choice.answer == "Latency")
        #expect(choice.question.contains("waktu tempuh satu paket"))
    }

    /// The whole point of the distractors: they are terms the user saved, not
    /// terms a model thought of.
    @Test func theWrongOptionsAreTheOtherTermsInTheSameMaterial() throws {
        let choice = try #require(
            DefinitionCards.extract(from: threeTerms).first { $0.format == .multipleChoice }
        )
        #expect(Set(choice.options) == ["Latency", "Bandwidth", "Throughput"])
        #expect(choice.options.count == Verifier.minimumOptions)
    }

    /// Two terms cannot fill three options, so the note stays flashcards.
    @Test func twoDefinitionsAreNotEnoughForAChoice() {
        let text = """
            Latency adalah waktu tempuh satu paket dari pengirim ke penerima.
            Bandwidth adalah jumlah data yang bisa dikirim per satuan waktu.
            """
        let cards = DefinitionCards.extract(from: text)
        #expect(cards.count == 2)
        #expect(cards.allSatisfy { $0.format == .flashcard })
    }

    /// The question quotes a whole meaning, so a long one will not fit a
    /// notification banner. The next term is tried instead.
    @Test func aTermWhoseMeaningIsTooLongIsSkippedForTheNextOne() throws {
        let text = """
            Latency adalah \(String(repeating: "waktu tempuh yang panjang ", count: 8)).
            Bandwidth adalah jumlah data yang bisa dikirim per satuan waktu.
            Throughput adalah jumlah data yang benar-benar sampai per satuan waktu.
            """
        let choice = try #require(
            DefinitionCards.extract(from: text).first { $0.format == .multipleChoice }
        )
        #expect(choice.answer == "Bandwidth")
        #expect(choice.question.count <= Verifier.maximumQuestionLength)
    }

    /// A meaning that says its own term hands the answer to the reader.
    @Test func aMeaningThatNamesItsOwnTermCannotBeAChoice() throws {
        let text = """
            Cache adalah tempat cache menyimpan data yang sering dipakai.
            Bandwidth adalah jumlah data yang bisa dikirim per satuan waktu.
            Throughput adalah jumlah data yang benar-benar sampai per satuan waktu.
            """
        let choice = try #require(
            DefinitionCards.extract(from: text).first { $0.format == .multipleChoice }
        )
        #expect(choice.answer != "Cache")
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

    /// The choice card is built to the Verifier's own numbers rather than to a
    /// copy of them, and this is what proves the two have not drifted: a
    /// mismatch in the option count or the length limit shows up here as a
    /// card that never reaches the user.
    @Test @MainActor func theExtractedChoiceSurvivesTheVerifier() throws {
        let kept = Verifier.accept(
            DefinitionCards.extract(from: threeTerms),
            sourceText: threeTerms,
            language: Locale.Language(identifier: "id"),
            existing: []
        )
        let choice = try #require(kept.first { $0.format == .multipleChoice })
        #expect(choice.options.count == Verifier.minimumOptions)
        #expect(kept.contains { $0.format == .flashcard })
    }
}
