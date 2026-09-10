//
//  LeitnerScheduler.swift
//  littlebrain
//

import Foundation

/// The only place review dates are computed (15D.3). No view, extension or
/// other service calculates `nextReviewAt` on its own.
/// `nonisolated`: this is arithmetic over dates, and the agent's tools read it
/// off the main actor. Nothing here touches shared mutable state — the scale
/// it multiplies by lives in UserDefaults, which is thread-safe.
nonisolated enum LeitnerScheduler {
    static let firstBox = 1
    static let lastBox = 5

    /// Days per box (section 6), scaled by TimeScale at call time.
    private static let daysPerBox: [Int] = [1, 3, 7, 14, 30]

    static func days(forBox box: Int) -> Int {
        daysPerBox[clamp(box) - 1]
    }

    static func interval(forBox box: Int) -> TimeInterval {
        Double(days(forBox: box)) * TimeScale.current.unit
    }

    /// Remembered moves up one box, forgot drops to box 1. A card never
    /// gives up: wrong answers keep it in box 1, due every day.
    static func nextBox(current box: Int, result: ReviewResult) -> Int {
        switch result {
        case .remembered: return min(clamp(box) + 1, lastBox)
        case .forgot: return firstBox
        }
    }

    /// In production the due date lands on the start of the day, so "due
    /// tomorrow" means the morning rather than a random hour. Debug mode
    /// keeps minute precision, otherwise the compressed scale rounds away.
    static func nextReviewDate(forBox box: Int, from date: Date = Date()) -> Date {
        let due = date.addingTimeInterval(interval(forBox: box))
        switch TimeScale.current {
        case .production: return utcCalendar.startOfDay(for: due)
        case .debug: return due
        }
    }

    /// A new card is due immediately — the first review is what earns it a
    /// box. Kept here so no view computes a review date on its own (15D.3).
    static func firstReviewDate(from date: Date = Date()) -> Date { date }

    /// A card the user is tired of comes back in a week (15E.5), on the same
    /// time scale as everything else.
    static func snoozeDate(from date: Date = Date()) -> Date {
        date.addingTimeInterval(7 * TimeScale.current.unit)
    }

    static func isDue(_ date: Date?, at now: Date = Date()) -> Bool {
        guard let date else { return false }
        return date <= now
    }

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        // Dates are stored in UTC so crossing time zones does not shift schedules.
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }

    private static func clamp(_ box: Int) -> Int {
        min(max(box, firstBox), lastBox)
    }
}
