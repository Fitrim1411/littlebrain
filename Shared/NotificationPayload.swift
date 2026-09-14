//
//  NotificationPayload.swift
//  littlebrain
//

import Foundation

/// One card, flattened into what the banner needs to show it. The extension
/// must never look anything up: it gets everything in `userInfo` (15F).
struct NotificationCard: Codable, Sendable, Identifiable {
    let id: UUID
    let format: CardFormat
    let question: String
    let answer: String
    let explanation: String
    let options: [String]
    /// Which material the card came from, already shortened by the app.
    ///
    /// Optional, and that is the whole point of it being optional: reminders
    /// already handed to iOS carry the JSON the previous version wrote, and
    /// iOS keeps them until they fire. A required field would fail to decode
    /// every one of them, and a payload that will not decode shows "tidak ada
    /// kartu di notifikasi ini" for cards that are perfectly good.
    let source: String?
}

/// A run of cards for one banner session (3F.1). Capped so the extension
/// never runs long enough for iOS to stop it mid-session.
struct NotificationPayload: Codable, Sendable {
    static let maxCards = 10
    static let userInfoKey = "reviewSession"
    static let categoryIdentifier = "REVIEW_CARD"

    let cards: [NotificationCard]

    init(cards: [NotificationCard]) {
        self.cards = Array(cards.prefix(Self.maxCards))
    }

    /// Carried as JSON rather than a nested dictionary, so one decode either
    /// works or does not — no half-read payloads.
    func encoded() -> [String: Any] {
        guard let data = try? JSONEncoder().encode(self),
              let json = String(data: data, encoding: .utf8) else { return [:] }
        return [Self.userInfoKey: json]
    }

    static func decoded(from userInfo: [AnyHashable: Any]) -> NotificationPayload? {
        guard let json = userInfo[userInfoKey] as? String,
              let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(NotificationPayload.self, from: data)
    }
}
