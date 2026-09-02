//
//  Card.swift
//  meboost
//

import Foundation
import SwiftData

/// Card formats that can be answered inside a notification. See section 5.
enum CardFormat: String, Codable, CaseIterable {
    case flashcard
    case multipleChoice
}

/// Explicit card state — never inferred from a combination of fields (15D.5).
enum CardState: String, Codable, CaseIterable {
    case pending
    case active
    case rejected
    case superseded
    case snoozed
}

@Model
final class Card {
    var id: UUID
    var format: CardFormat
    var state: CardState
    /// Which instructions version produced this card (15H.4).
    var instructionsVersion: String
    var question: String
    var answer: String
    /// Shown after the user answers.
    var explanation: String
    /// Multiple choice only; includes the correct answer.
    var options: [String]
    /// Leitner box 1-5. Interval math lives in LeitnerScheduler only.
    var leitnerBox: Int
    var nextReviewAt: Date?

    var note: Note?

    /// Deleting a card keeps its logs; the log is anonymized instead (15D.6).
    @Relationship(deleteRule: .nullify, inverse: \ReviewLog.card)
    var reviewLogs: [ReviewLog]

    init(
        id: UUID = UUID(),
        format: CardFormat,
        state: CardState = .pending,
        instructionsVersion: String = "",
        question: String,
        answer: String,
        explanation: String = "",
        options: [String] = [],
        leitnerBox: Int = 1,
        nextReviewAt: Date? = nil,
        note: Note? = nil,
        reviewLogs: [ReviewLog] = []
    ) {
        self.id = id
        self.format = format
        self.state = state
        self.instructionsVersion = instructionsVersion
        self.question = question
        self.answer = answer
        self.explanation = explanation
        self.options = options
        self.leitnerBox = leitnerBox
        self.nextReviewAt = nextReviewAt
        self.note = note
        self.reviewLogs = reviewLogs
    }
}
