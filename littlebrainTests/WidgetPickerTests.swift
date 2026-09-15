//
//  WidgetPickerTests.swift
//  littlebrainTests
//

import Foundation
import Testing

@testable import littlebrain

/// The widget could never show a multiple choice: `WidgetCard` had no options
/// field, so every card on the home screen was a flashcard whatever it
/// actually was. PROJECTC3 §4.2 asks for "medium (pertanyaan + pilihan)".
///
/// What decides whether a picker is shown is whether it *fits* — measured by
/// rendering candidate layouts at a medium widget's real size, not reasoned
/// about. See `WidgetCard.fitsAsPicker`.
@Suite("Pilihan ganda di widget")
struct WidgetPickerFitTests {

    private func card(options: [String]?) -> WidgetCard {
        WidgetCard(
            id: UUID(), question: "Apa yang diukur oleh latency?",
            answer: options?.first ?? "Waktu satu paket data sampai",
            leitnerBox: 1, source: "Dasar jaringan", options: options
        )
    }

    @Test("Tiga opsi pendek muat")
    func threeShortOptionsFit() {
        #expect(card(options: [
            "Waktu satu paket data sampai ke tujuan",
            "Jumlah data yang dikirim per detik",
            "Banyaknya perangkat yang terhubung"
        ]).fitsAsPicker)
    }

    @Test("Flashcard tidak pernah jadi picker")
    func aFlashcardIsNeverAPicker() {
        #expect(!card(options: nil).fitsAsPicker)
    }

    /// Measured: 45 characters fitted on one line, 53 truncated.
    @Test("Satu opsi kepanjangan membatalkan seluruh pickernya")
    func oneOverlongOptionCancelsTheWholePicker() {
        #expect(!card(options: [
            "Waktu satu paket data sampai ke tujuan",
            "Jumlah data yang dikirim per detik",
            "Banyaknya perangkat yang terhubung ke satu titik akses nirkabel"
        ]).fitsAsPicker)
    }

    /// Four options are common — the model writes them and the sample deck is
    /// full of them — and the first version of this rule rejected every one
    /// of them on a height budget nothing had measured.
    @Test("Empat opsi muat kalau pertanyaannya satu baris")
    func fourOptionsFitBesideAShortQuestion() {
        #expect(card(options: ["Satu", "Dua", "Tiga", "Empat"]).fitsAsPicker)
    }

    /// The rows are the budget: the question's lines plus one per option.
    @Test("Empat opsi tidak muat kalau pertanyaannya dua baris")
    func fourOptionsDoNotFitBesideALongQuestion() {
        let long = WidgetCard(
            id: UUID(),
            question: "Kenapa sinyal WiFi di ruangan yang jauh dari router bisa melemah drastis?",
            answer: "Satu", leitnerBox: 1, source: nil,
            options: ["Satu", "Dua", "Tiga", "Empat"]
        )
        #expect(long.questionLines == 2)
        #expect(!long.fitsAsPicker)
    }

    @Test("Tiga opsi tetap muat di sebelah pertanyaan dua baris")
    func threeOptionsStillFitBesideALongQuestion() {
        let long = WidgetCard(
            id: UUID(),
            question: "Kenapa sinyal WiFi di ruangan yang jauh dari router bisa melemah drastis?",
            answer: "Satu", leitnerBox: 1, source: nil,
            options: ["Satu", "Dua", "Tiga"]
        )
        #expect(long.fitsAsPicker)
    }

    @Test("Kurang dari tiga opsi bukan picker")
    func fewerThanThreeIsNotAPicker() {
        #expect(!card(options: ["Satu", "Dua"]).fitsAsPicker)
    }

    /// Every snapshot already sitting in the App Group was written without
    /// this key. A non-optional would fail to decode and blank the widget of
    /// everyone who updates, until the app next came forward.
    @Test("Snapshot lama tanpa field options tetap terbaca")
    func aSnapshotWrittenBeforeOptionsExistedStillDecodes() throws {
        let old = """
        {"cards":[{"id":"\(UUID().uuidString)","question":"Apa itu latency?",\
        "answer":"Waktu tempuh paket","leitnerBox":2,"source":"Jaringan"}],\
        "dueCount":1,"updatedAt":0}
        """
        let decoded = try JSONDecoder().decode(
            WidgetSnapshot.self, from: Data(old.utf8)
        )
        #expect(decoded.cards.count == 1)
        #expect(decoded.cards[0].options == nil)
        #expect(!decoded.cards[0].fitsAsPicker)
    }
}

/// `.serialized` because one pair of keys in the App Group holds the state,
/// and a parallel test writing it would read as the wrong card being judged.
@Suite("Vonis pilihan ganda di widget", .serialized)
struct WidgetChoiceTests {

    private let card = UUID()
    private let other = UUID()

    private func clean() { WidgetChoice.clear() }

    @Test("Sebelum dipilih, tidak ada vonis")
    func nothingIsJudgedUntilAnOptionIsTapped() {
        clean()
        #expect(WidgetChoice.current == nil)
        #expect(WidgetChoice.chosenOption(on: card) == nil)
    }

    @Test("Pilihan tercatat dengan opsinya")
    func theChoiceIsRecordedWithItsOption() {
        clean()
        WidgetChoice.choose(card, option: "Waktu tempuh paket")

        #expect(WidgetChoice.chosenOption(on: card) == "Waktu tempuh paket")
    }

    /// The snapshot is rewritten whenever the app runs, so the marker can name
    /// a card the widget has already moved past. A verdict shown against
    /// another card's options is worse than no verdict at all.
    @Test("Vonis satu kartu tidak bocor ke kartu lain")
    func averdictDoesNotLeakOntoTheNextCard() {
        clean()
        WidgetChoice.choose(card, option: "Waktu tempuh paket")

        #expect(WidgetChoice.chosenOption(on: other) == nil)
    }

    /// "Lanjut" is the only way past a verdict. Left behind, the marker would
    /// hold an answered card on the widget for good.
    @Test("Lanjut menghapus vonisnya")
    func continuingClearsTheVerdict() {
        clean()
        WidgetChoice.choose(card, option: "Waktu tempuh paket")
        WidgetChoice.clear()

        #expect(WidgetChoice.current == nil)
        #expect(WidgetChoice.chosenOption(on: card) == nil)
    }
}
