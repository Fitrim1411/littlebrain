//
//  ReminderScheduleTests.swift
//  littlebrainTests
//

import Testing
import UserNotifications
import Foundation
import SwiftData
@testable import littlebrain

/// Only the slot arithmetic is covered here. Whether iOS actually delivers a
/// banner is not something a test can answer.
@MainActor
struct ReminderScheduleTests {

    @Test func nothingDueMeansNoReminders() throws {
        let context = try makeContext()
        #expect(NotificationService.reminderDates(for: [], now: Date(), scale: .production, perDay: 3, hours: [12, 18, 21]).isEmpty)

        // A card with no due date is not scheduled either.
        let card = makeCard(in: context, dueAt: nil)
        #expect(NotificationService.reminderDates(for: [card], now: Date(), scale: .production, perDay: 3, hours: [12, 18, 21]).isEmpty)
    }

    @Test func productionRemindersLandOnDeliveryHours() throws {
        let context = try makeContext()
        let now = Date()
        let card = makeCard(in: context, dueAt: now)

        let dates = NotificationService.reminderDates(for: [card], now: now, scale: .production, perDay: 3, hours: [12, 18, 21])

        #expect(dates.count == 3)
        #expect(dates == dates.sorted())
        #expect(dates.allSatisfy { $0 > now })
        let hours = dates.map { Calendar.current.component(.hour, from: $0) }
        #expect(hours.allSatisfy { [12, 18, 21].contains($0) })
    }

    /// 15F: at most three pending requests, nowhere near the iOS limit of 64.
    @Test func neverMoreThanThreeAreScheduled() throws {
        let context = try makeContext()
        let now = Date()
        let cards = (0..<40).map { offset in
            makeCard(in: context, dueAt: now.addingTimeInterval(Double(offset) * 60))
        }

        let dates = NotificationService.reminderDates(for: cards, now: now, scale: .production, perDay: 3, hours: [12, 18, 21])
        #expect(dates.count <= 3)
    }

    @Test func debugScaleFiresSoonRatherThanAtNoon() throws {
        let context = try makeContext()
        let now = Date()
        let card = makeCard(in: context, dueAt: now)

        let dates = NotificationService.reminderDates(for: [card], now: now, scale: .debug, perDay: 3, hours: [12, 18, 21])

        // One reminder, seconds away — fixed hours are useless when a day
        // lasts a minute.
        #expect(dates.count == 1)
        let delay = try #require(dates.first).timeIntervalSince(now)
        #expect(delay > 0 && delay < 60)
    }

    @Test func aCardDueTomorrowIsNotRemindedAboutToday() throws {
        let context = try makeContext()
        let now = Date()
        let tomorrow = now.addingTimeInterval(24 * 3600)
        let card = makeCard(in: context, dueAt: tomorrow)

        let dates = NotificationService.reminderDates(for: [card], now: now, scale: .production, perDay: 3, hours: [12, 18, 21])
        #expect(dates.allSatisfy { $0 > tomorrow })
    }

    /// 3F.3: zero is a real choice, and it must mean silence.
    @Test func zeroRemindersPerDayMeansNone() throws {
        let context = try makeContext()
        let card = makeCard(in: context, dueAt: Date())
        let dates = NotificationService.reminderDates(
            for: [card], now: Date(), scale: .production, perDay: 0, hours: [12, 18, 21]
        )
        #expect(dates.isEmpty)
    }

    @Test func theUsersOwnHoursAreUsed() throws {
        let context = try makeContext()
        let now = Date()
        let card = makeCard(in: context, dueAt: now)

        let dates = NotificationService.reminderDates(
            for: [card], now: now, scale: .production, perDay: 2, hours: [7, 23]
        )

        #expect(dates.count == 2)
        let hours = dates.map { Calendar.current.component(.hour, from: $0) }
        #expect(hours.allSatisfy { [7, 23].contains($0) })
    }

    // MARK: - Helpers

    private func makeContext() throws -> ModelContext {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return ModelContext(try ModelContainer(for: schema, configurations: configuration))
    }

    private func makeCard(in context: ModelContext, dueAt: Date?) -> Card {
        let card = Card(
            format: .flashcard,
            state: .active,
            question: "Pertanyaan uji",
            answer: "Jawaban uji",
            nextReviewAt: dueAt
        )
        context.insert(card)
        return card
    }

    // MARK: - The permission the settings screen depends on

    /// Every control on the settings screen is inert without this, and the
    /// screen used to say nothing about it. The one offer to switch reminders
    /// on lives in `ReviewView` and only appears while iOS has not been asked,
    /// so a single "Don't Allow" ended the review loop permanently and in
    /// silence (20).
    @Test func aDeniedPermissionSendsTheUserToSettings() {
        let permission = NotificationService.permission(for: .denied)
        #expect(permission != .granted)
        if case .mustOpenSettings(let message) = permission {
            #expect(!message.isEmpty)
        } else {
            Issue.record("izin ditolak harus mengarahkan ke Pengaturan iOS")
        }
    }

    /// iOS has not been asked yet, so the app can still ask in place rather
    /// than sending the user out to Settings for nothing.
    @Test func anUnaskedPermissionIsAskedInTheApp() {
        guard case .canAsk = NotificationService.permission(for: .notDetermined) else {
            Issue.record("izin yang belum ditanyakan harus bisa ditanyakan di dalam app")
            return
        }
    }

    /// Provisional delivers quietly rather than not at all. Warning that
    /// reminders will not arrive would simply be false.
    @Test func everyStatusThatDeliversIsLeftAlone() {
        for status in [UNAuthorizationStatus.authorized, .provisional, .ephemeral] {
            #expect(
                NotificationService.permission(for: status) == .granted,
                "\(status) mengantarkan notifikasi, jadi tidak boleh diperingatkan"
            )
        }
    }

    @Test func onlyTheBrokenStatesCarryAMessage() {
        #expect(NotificationService.permission(for: .authorized).message == nil)
        #expect(NotificationService.permission(for: .denied).message != nil)
        #expect(NotificationService.permission(for: .notDetermined).message != nil)
    }
}
