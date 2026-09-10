//
//  DefinitionCardsTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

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

    // MARK: - Menandai kartu yang butuh persetujuan

    /// The gate depends on every card from here being recognisable. A new
    /// card shape added to `DefinitionCards` without the explanation would
    /// walk straight into the deck unapproved, and nothing else would notice.
    @Test @MainActor func everyCardCutFromTheMaterialIsRecognisable() {
        for generated in DefinitionCards.extract(from: threeTerms) {
            let card = Card(
                format: generated.format.cardFormat,
                question: generated.question,
                answer: generated.answer,
                explanation: generated.explanation,
                options: generated.options
            )
            #expect(DefinitionCards.made(card), "kartu \(generated.question) tidak dikenali")
        }
    }

    /// And the other direction, which is the one that would cost something:
    /// a model card mistaken for a cut one waits for a tap it never needed.
    @Test @MainActor func aCardTheModelWroteIsNotOneOfThese() {
        let card = Card(
            format: .flashcard,
            question: "Mengapa LLM berbeda dari AI?",
            answer: "LLM adalah satu jenis AI yang khusus memproses teks.",
            explanation: "Materinya menyebut LLM sebagai bagian dari AI, bukan penggantinya."
        )
        #expect(!DefinitionCards.made(card))
    }

    /// What being pending actually buys: the card exists, and nothing that
    /// shows cards to the user will pick it up until it is approved.
    @Test @MainActor func aCardWaitingForApprovalIsNotDue() {
        let waiting = Card(
            format: .flashcard, state: .pending,
            question: "Apa itu Dokter spesialis anak?",
            answer: "dokter yang menangani pasien anak",
            explanation: DefinitionCards.explanation,
            nextReviewAt: .distantPast
        )
        let approved = Card(
            format: .flashcard, state: .active,
            question: "Apa itu Bandwidth?",
            answer: "jumlah data yang bisa dikirim per satuan waktu",
            explanation: DefinitionCards.explanation,
            nextReviewAt: .distantPast
        )

        // The same filter every screen and the schedule agent apply.
        let due = [waiting, approved].filter {
            $0.state == .active && LeitnerScheduler.isDue($0.nextReviewAt)
        }

        #expect(due.count == 1)
        #expect(due.first?.question == "Apa itu Bandwidth?")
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

    /// Shipped material, and the card it produced: "Apa itu Berikut?". The
    /// sentence points at the comparison table underneath it, and every
    /// existing guard let it through — one word, four-word meaning, and
    /// "berikut" was not on the list.
    @Test func aSentenceThatPointsAtWhatFollowsIsNotADefinition() {
        #expect(DefinitionCards.split(
            "Berikut adalah perbandingan mendalam antara keduanya:"
        ) == nil)
        #expect(DefinitionCards.extract(from: dockerNote).isEmpty)
    }

    private let dockerNote = """
        Docker menggunakan teknologi kontainerisasi yang berbagi kernel sistem \
        operasi (OS) host, sedangkan Virtual Machine (VM) melakukan emulasi \
        perangkat keras dan menjalankan OS penuh di atasnya.
        Berikut adalah perbandingan mendalam antara keduanya:
        """

    /// Shipped material again, and the card it produced: "Apa itu Jika
    /// diibaratkan komputer?". The word list added for "Berikut" did not have
    /// "jika" in it and never would have — which is the argument for counting
    /// the marker instead of listing the words.
    @Test func aSentenceThatSaysAdalahThreeTimesIsNotOneDefinition() {
        #expect(DefinitionCards.split("""
            Jika diibaratkan komputer adalah sebuah restoran, maka perangkat \
            lunak adalah pelanggan, dan perangkat keras adalah dapur
            """) == nil)
    }

    /// The good half of the same note has to survive: one "adalah", a real
    /// term, a real meaning.
    @Test func theKernelDefinitionInTheSameNoteStillBecomesACard() throws {
        let card = try #require(DefinitionCards.extract(from: kernelNote).first)
        #expect(card.question == "Apa itu Kernel?")
    }

    private let kernelNote = """
        Kernel adalah inti dari sistem operasi (OS) yang bertindak sebagai \
        jembatan antara perangkat lunak dan perangkat keras komputer.
        Jika diibaratkan komputer adalah sebuah restoran, maka perangkat \
        lunak adalah pelanggan, dan perangkat keras adalah dapur.
        """

    /// The rule that needs no word list: a meaning ending in a colon is
    /// introducing what comes next, whatever the term happens to be.
    @Test func aMeaningEndingInAColonIntroducesRatherThanDefines() {
        #expect(DefinitionCards.split("Komponennya adalah sebagai berikut ini:") == nil)
    }

    /// The list only covers words that point at text. A real term that merely
    /// starts with one of them still has to work.
    @Test func aTermIsNotRefusedForContainingAListedWord() {
        #expect(DefinitionCards.split(
            "Caching adalah penyimpanan sementara untuk data yang sering dipakai"
        ) != nil)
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
