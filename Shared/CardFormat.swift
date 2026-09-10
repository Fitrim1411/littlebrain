//
//  CardFormat.swift
//  littlebrain
//

import Foundation

/// Both formats exist because both can be answered inside a notification,
/// which is the whole point (section 5). In Shared because the notification
/// extension renders them without touching SwiftData.
enum CardFormat: String, Codable, CaseIterable, Sendable {
    case flashcard
    case multipleChoice
}
