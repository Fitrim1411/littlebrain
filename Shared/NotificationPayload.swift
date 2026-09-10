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
