//
//  WidgetRevealTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

/// The widget used to take an answer and never say whether it was right.
///
/// You recalled a card in your head, tapped "Ingat", and the box moved. A card
/// you had misremembered was filed as remembered, and nothing ever corrected
/// it — which is self-assessment, the thing spaced repetition replaces.
///
/// The answer now sits above the *next* question rather than in place of it.
/// The first attempt held the next card back for fifteen seconds, which was
/// wrong for how the widget is used: someone with a spare minute taps through
/// several in a row, and a countdown between them makes that a wait.
@Suite("Jawaban yang muncul sesudah tap di widget")
struct WidgetRevealTests {

    private let card = WidgetCard(
        id: UUID(),
        question: "Apa yang dipancarkan router?",
        answer: "gelombang radio",
        leitnerBox: 2
    )

    private func answer(
        _ card: WidgetCard,
        _ result: ReviewResult = .remembered,
        secondsAgo: TimeInterval,
        surface: ReviewSurface = .widget,
        now: Date
    ) -> PendingAnswer {
        PendingAnswer(
            cardID: card.id,
            result: result,
            answeredAt: now.addingTimeInterval(-secondsAgo),
            surface: surface
        )
    }

    @Test("Jawaban yang barusan ditap muncul")
    func theAnswerJustTappedIsShown() {
        let now = Date()
        let checked = WidgetReveal.current(
            answers: [answer(card, secondsAgo: 1, now: now)], cards: [card], now: now
        )

        #expect(checked?.card == card)
        #expect(checked?.remembered == true)
    }

    @Test("\"Lupa\" juga dapat jawabannya")
    func forgettingGetsTheAnswerToo() {
        // The half that matters more: a card you could not recall is the one
        // you most need to see answered.
        let now = Date()
        let checked = WidgetReveal.current(
            answers: [answer(card, .forgot, secondsAgo: 1, now: now)], cards: [card], now: now
        )

        #expect(checked?.remembered == false)
    }

    @Test("Sesudah jendelanya lewat, jawabannya hilang")
    func theAnswerRetiresWhenItsWindowPasses() {
        let now = Date()
        let stale = answer(card, secondsAgo: WidgetReveal.window + 1, now: now)

        #expect(WidgetReveal.current(answers: [stale], cards: [card], now: now) == nil)
    }

    /// The boundary itself, since the provider dates its second timeline entry
    /// exactly here. If this were inclusive the widget would render a reveal
    /// at the very moment it is meant to stop showing one.
    @Test("Tepat di batas jendelanya sudah hilang")
    func theWindowEndIsExclusive() {
        let now = Date()
        let edge = answer(card, secondsAgo: WidgetReveal.window, now: now)
        let checked = WidgetReveal.current(
            answers: [edge], cards: [card], now: now
        )

        #expect(checked == nil)
        // And the entry the provider would schedule lands on that same moment.
        let justBefore = try! #require(
            WidgetReveal.current(
                answers: [answer(card, secondsAgo: WidgetReveal.window - 1, now: now)],
                cards: [card], now: now
            )
        )
        #expect(justBefore.until.timeIntervalSince(now) <= 1)
    }

    @Test("Jawaban dari notifikasi tidak membajak layar utama")
    func ananswerFromANotificationDoesNotTakeOverTheHomeScreen() {
        // The notification has its own reveal. Reporting it here would be
        // answering a question nobody asked on the home screen.
        let now = Date()
        let elsewhere = answer(card, secondsAgo: 1, surface: .notification, now: now)

        #expect(WidgetReveal.current(answers: [elsewhere], cards: [card], now: now) == nil)
    }

    @Test("Yang paling baru yang menang")
    func theMostRecentAnswerWins() {
        let now = Date()
        let other = WidgetCard(
            id: UUID(), question: "Lewat apa router menerima data?",
            answer: "kabel", leitnerBox: 1
        )
        let answers = [
            answer(card, secondsAgo: 8, now: now),
            answer(other, secondsAgo: 2, now: now)
        ]

        let checked = WidgetReveal.current(answers: answers, cards: [card, other], now: now)
        #expect(checked?.card == other)
    }

    /// The snapshot is capped, so the card just answered can be missing from
    /// it. Better no reveal than a crash or a blank one.
    @Test("Kartu yang tidak ada di snapshot tidak dipaksakan")
    func aCardMissingFromTheSnapshotIsNotForced() {
        let now = Date()
        let checked = WidgetReveal.current(
            answers: [answer(card, secondsAgo: 1, now: now)], cards: [], now: now
        )

        #expect(checked == nil)
    }

    /// A clock that moved between the tap and the read. Without the lower
    /// bound this would pin the answer up on every refresh for the whole
    /// window of a timestamp that never arrives.
    @Test("Cap waktu dari masa depan diabaikan")
    func aTimestampFromTheFutureIsIgnored() {
        let now = Date()
        let ahead = answer(card, secondsAgo: -30, now: now)

        #expect(WidgetReveal.current(answers: [ahead], cards: [card], now: now) == nil)
    }

    /// What makes showing it safe at all: it is always a card already
    /// answered, so it can never be the card being asked underneath it. The
    /// view relies on this and cannot check it.
    @Test("Yang ditampilkan selalu kartu yang sudah dijawab")
    func whatIsShownIsAlwaysACardAlreadyAnswered() {
        let now = Date()
        let next = WidgetCard(
            id: UUID(), question: "Lewat apa router menerima data?",
            answer: "kabel", leitnerBox: 1
        )
        // Only the first has been answered; `next` is what the widget asks.
        let answers = [answer(card, secondsAgo: 2, now: now)]

        let checked = try! #require(
            WidgetReveal.current(answers: answers, cards: [card, next], now: now)
        )

        #expect(answers.contains { $0.cardID == checked.card.id })
        #expect(checked.card.id != next.id)
    }

    @Test("Antrean kosong berarti tidak ada yang ditampilkan")
    func anEmptyQueueShowsNothing() {
        #expect(WidgetReveal.current(answers: [], cards: [card], now: Date()) == nil)
    }
}
