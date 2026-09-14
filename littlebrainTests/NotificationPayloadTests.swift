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

    /// The banner says which material the card came from, so the source has
    /// to survive the same trip the question does.
    @Test("Nama materi ikut sampai ke banner")
    func theSourceSurvivesTheRoundTrip() throws {
        let payload = NotificationPayload(cards: [card(question: "Apa itu latency?", options: [])])
        let decoded = try #require(NotificationPayload.decoded(from: payload.encoded()))
        #expect(decoded.cards.first?.source == "Dasar jaringan")
    }

    /// Reminders already handed to iOS carry the JSON the previous version
    /// wrote, and iOS keeps them until they fire — days, at this app's
    /// intervals. A required `source` would fail to decode every one of them,
    /// and a payload that will not decode renders "tidak ada kartu di
    /// notifikasi ini" over cards that are perfectly good.
    @Test("Notifikasi lama tanpa nama materi tetap terbaca")
    func aPayloadWrittenBeforeTheSourceExistedStillDecodes() throws {
        let legacyCard = """
        {"id":"E621E1F8-C36C-495A-93FC-0C247A3E6E5F","format":"flashcard",\
        "question":"Apa itu latency?","answer":"Waktu tempuh paket.",\
        "explanation":"","options":[]}
        """

        let payload = try #require(
            NotificationPayload.decoded(
                from: [NotificationPayload.userInfoKey: "{\"cards\":[\(legacyCard)]}"]
            )
        )
        #expect(payload.cards.count == 1)
        #expect(payload.cards.first?.source == nil)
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
            options: options,
            source: "Dasar jaringan"
        )
    }
}
