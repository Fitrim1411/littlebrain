//
//  WidgetRevealTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

/// The widget was a flashcard with no way to see the answer.
///
/// It showed a question and "Ingat"/"Lupa" underneath, so it asked whether you
/// remembered something it would never tell you — a card you had
/// misremembered was filed as remembered and moved up a box, and nothing ever
/// corrected it. The notification has had the middle step since 3E; these
/// cover the same three steps on the home screen.
///
/// `.serialized` because one key in the App Group holds the state, and a
/// parallel test writing it would read as the wrong card being revealed.
@Suite("Lihat jawaban di widget", .serialized)
struct WidgetRevealTests {

    private let card = UUID()
    private let next = UUID()

    private func clean() { WidgetReveal.clear() }

    @Test("Sebelum diminta, tidak ada jawaban yang tampil")
    func nothingIsShownUntilItIsAskedFor() {
        clean()
        #expect(WidgetReveal.revealedCardID == nil)
        #expect(!WidgetReveal.isRevealed(card))
    }

    @Test("Meminta jawaban satu kartu menampilkannya")
    func askingForAnAnswerShowsIt() {
        clean()
        WidgetReveal.reveal(card)

        #expect(WidgetReveal.isRevealed(card))
    }

    /// The snapshot is rewritten whenever the app runs, so the marker can name
    /// a card the widget has already moved past. An answer shown beside a
    /// different card's question is worse than showing none.
    @Test("Penanda kartu lain tidak membuka jawaban kartu ini")
    func aMarkerForAnotherCardDoesNotOpenThisOne() {
        clean()
        WidgetReveal.reveal(card)

        #expect(!WidgetReveal.isRevealed(next))
    }

    @Test("Sesudah dibersihkan, penandanya hilang")
    func clearingRemovesTheMarker() {
        clean()
        WidgetReveal.reveal(card)
        WidgetReveal.clear()

        #expect(WidgetReveal.revealedCardID == nil)
        #expect(!WidgetReveal.isRevealed(card))
    }

    /// The one a person cannot check and a test can. If answering left the
    /// marker behind, the card that follows would arrive with its answer
    /// already on screen — free, unasked for, and exactly what the widget is
    /// built not to do.
    @Test("Menjawab kartu tidak mewariskan jawabannya ke kartu berikutnya")
    func answeringDoesNotHandTheNextCardItsAnswer() async throws {
        clean()
        AnswerQueue.removeAll()
        defer { AnswerQueue.removeAll(); clean() }

        WidgetReveal.reveal(card)
        _ = try await AnswerCardIntent(cardID: card, remembered: true).perform()

        #expect(!WidgetReveal.isRevealed(next), "kartu berikutnya terbuka sendiri")
        #expect(WidgetReveal.revealedCardID == nil)
    }

    /// And the intent behind the button, end to end: it is the only thing that
    /// opens an answer, and it opens exactly the card it was given.
    @Test("Intent Lihat jawaban membuka kartu yang diminta")
    func theRevealIntentOpensTheCardItWasGiven() async throws {
        clean()
        defer { clean() }

        _ = try await RevealAnswerIntent(cardID: card).perform()

        #expect(WidgetReveal.isRevealed(card))
        #expect(!WidgetReveal.isRevealed(next))
    }

    /// A malformed id cannot be allowed to open something arbitrary, and it
    /// arrives from Shortcuts where anyone can type one.
    @Test("Id kartu yang rusak tidak membuka apa pun")
    func anUnusableCardIdOpensNothing() async throws {
        clean()
        defer { clean() }

        var intent = RevealAnswerIntent()
        intent.cardID = "bukan-uuid"
        _ = try await intent.perform()

        #expect(WidgetReveal.revealedCardID == nil)
    }

    @Test("Menjawab kartu tetap masuk antrean seperti biasa")
    func answeringStillQueuesTheAnswer() async throws {
        clean()
        AnswerQueue.removeAll()
        defer { AnswerQueue.removeAll(); clean() }

        WidgetReveal.reveal(card)
        _ = try await AnswerCardIntent(cardID: card, remembered: false).perform()

        let queued = try #require(AnswerQueue.all().first { $0.cardID == card })
        #expect(queued.result == .forgot)
        #expect(queued.surface == .widget)
    }
}
