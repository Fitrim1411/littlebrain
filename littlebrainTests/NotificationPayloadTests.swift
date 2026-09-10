//
//  NotificationPayloadTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

/// The banner gets everything it needs in `userInfo` and never looks anything
/// up (15F). If this round trip breaks, the extension renders nothing — and
/// that failure is invisible from Xcode.
struct NotificationPayloadTests {

    @Test func aSessionSurvivesTheRoundTrip() throws {
        let payload = NotificationPayload(cards: [
            card(question: "Apa itu actor di Swift?", options: ["Isolasi state", "Thread terpisah", "Antrian"]),
            card(question: "Apa yang terjadi saat lupa?", options: [])
        ])

        let decoded = try #require(NotificationPayload.decoded(from: payload.encoded()))

        #expect(decoded.cards.count == 2)
        #expect(decoded.cards.first?.question == "Apa itu actor di Swift?")
        #expect(decoded.cards.first?.options.count == 3)
        #expect(decoded.cards.last?.format == .flashcard)
    }

    /// 3F.1: the extension is stopped if it runs too long, so a session is
    /// capped rather than trusted to be small.
    @Test func aSessionIsCappedAtTenCards() {
        let payload = NotificationPayload(cards: (0..<30).map { _ in card(question: "Q", options: []) })
        #expect(payload.cards.count == NotificationPayload.maxCards)
    }

    @Test func rubbishUserInfoDecodesToNothingRatherThanCrashing() {
        #expect(NotificationPayload.decoded(from: [:]) == nil)
        #expect(NotificationPayload.decoded(from: [NotificationPayload.userInfoKey: "bukan json"]) == nil)
        #expect(NotificationPayload.decoded(from: ["kunci lain": "{}"]) == nil)
    }

    @Test func theCategoryMatchesWhatTheExtensionDeclares() {
        // Info.plist of NotificationExtension carries the same string; if the
        // two drift apart the banner silently stays plain.
        #expect(NotificationPayload.categoryIdentifier == "REVIEW_CARD")
    }

    private func card(question: String, options: [String]) -> NotificationCard {
        NotificationCard(
            id: UUID(),
            format: options.isEmpty ? .flashcard : .multipleChoice,
            question: question,
            answer: options.first ?? "Jawaban",
            explanation: "Penjelasan",
            options: options
        )
    }
}
