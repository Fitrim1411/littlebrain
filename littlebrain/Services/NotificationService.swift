//
//  NotificationService.swift
//  littlebrain
//

import Foundation
import UserNotifications
import OSLog

/// Plain "tap to open" reminders. The version that can be answered inside the
/// banner is a separate target at stage 8 (4.1).
@MainActor
enum NotificationService {
    /// Fixed identifiers covering every slot the user could switch on, so
    /// rescheduling replaces the previous reminders instead of piling up
    /// against the 64 pending limit (15F).
    private static var identifiers: [String] {
        ReviewSettings.notificationsPerDayRange.map { "review-\($0)" }
    }

    /// Registered once at launch. Without the category the banner falls back
    /// to plain text and the content extension never runs.
    static func registerCategory() {
        let category = UNNotificationCategory(
            identifier: NotificationPayload.categoryIdentifier,
            actions: [],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    static func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Asked after the first review session, not on first launch: at that
    /// point the app has something worth reminding about and the user has
    /// seen what the reminder is for.
    @discardableResult
    static func requestAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            AppLog.notif.notice("Notification permission granted=\(granted)")
            return granted
        } catch {
            AppLog.notif.error("Permission request failed: \(error.localizedDescription)")
            return false
        }
    }

    /// Recomputed every time the app comes forward. Only the coming day is
    /// ever scheduled, so at most three requests are pending at once.
    /// `preferring` is loop 2's decision: the card ids it chose, in send
    /// order. Empty means nobody chose, and the Leitner order stands — which
    /// is what happens whenever the model is unavailable, so this parameter
    /// is an improvement on the default rather than a requirement for it.
    static func reschedule(for cards: [Card], preferring order: [UUID] = []) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        // Delivered ones too. A banner already sitting in Notification Center
        // carries its cards in `userInfo`, so after a note is deleted it will
        // still ask about cards that no longer exist — and answering it writes
        // to the queue for a card the importer can never find.
        center.removeDeliveredNotifications(withIdentifiers: identifiers)

        // The widget gets its copy from the same place and at the same moment
        // as the reminders, because they answer the same question — what is
        // due — and two sources for one answer drift (15F).
        //
        // **Above the guards below, and that is the point.** A widget is not a
        // reminder: it needs no permission, and it is the surface a user who
        // declined notifications is left with. Written underneath them it
        // froze in three separate ways — a paused reminder, a declined
        // permission, or simply nothing due left the last snapshot in place
        // forever, and a widget still offering a card that is no longer due
        // queues an answer that moves a box it should not have moved.
        //
        // `snapshot` filters to active-and-due, so "nothing due" writes an
        // empty snapshot rather than skipping the write.
        WidgetStore.write(snapshot(of: cards, preferring: order))
        WidgetRefresh.reload()

        guard !ReviewSettings.isPaused else {
            AppLog.notif.notice("Reminders paused by the user")
            return
        }
        guard await authorizationStatus() == .authorized else { return }

        let now = Date()
        let dates = reminderDates(for: cards, now: now)
        guard !dates.isEmpty else {
            AppLog.notif.notice("Nothing due, no reminders scheduled")
            return
        }

        var scheduled = 0
        for (index, date) in dates.enumerated() {
            let dueByThen = cards.filter {
                $0.state == .active && LeitnerScheduler.isDue($0.nextReviewAt, at: date)
            }
            guard !dueByThen.isEmpty else { continue }

            let content = UNMutableNotificationContent()
            content.title = "littlebrain"
            content.body = body(forDueCount: dueByThen.count)
            content.sound = .default
            content.categoryIdentifier = NotificationPayload.categoryIdentifier
            content.userInfo = payload(for: dueByThen, preferring: order).encoded()

            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, date.timeIntervalSince(now)),
                repeats: false
            )
            let request = UNNotificationRequest(
                identifier: "review-\(index)",
                content: content,
                trigger: trigger
            )
            do {
                try await center.add(request)
                scheduled += 1
            } catch {
                AppLog.notif.error("Scheduling failed: \(error.localizedDescription)")
            }
        }
        AppLog.notif.notice("Scheduled \(scheduled) reminders")
    }

#if DEBUG
    /// A notification with no category at all, so no content extension can be
    /// involved. If this one renders and the card one does not, the extension
    /// is the difference; if both are blank, the fault is elsewhere.
    static func sendPlainTestReminder() async -> String {
        guard await authorizationStatus() == .authorized else {
            return "Izin notifikasi belum diberikan."
        }
        let content = UNMutableNotificationContent()
        content.title = "Uji polos"
        content.body = "Kalau teks ini terbaca, notifikasi biasa tidak bermasalah."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "plain-test",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        )
        do {
            try await UNUserNotificationCenter.current().add(request)
            return "Notifikasi polos dikirim. Muncul dalam 5 detik."
        } catch {
            return "Gagal mengirim notifikasi polos."
        }
    }
#endif

#if DEBUG
    /// Delivery hours are hours away, and a reminder nobody can trigger is a
    /// reminder nobody can test (15I.1).
    static func sendTestReminder(cards: [Card] = []) async -> String {
        var status = await authorizationStatus()
        if status == .notDetermined {
            _ = await requestAuthorization()
            status = await authorizationStatus()
        }
        guard status == .authorized else {
            return "Izin notifikasi belum diberikan. Buka Settings untuk menyalakannya."
        }

        let content = UNMutableNotificationContent()
        content.title = "littlebrain"
        content.body = "Notifikasi uji. Tekan lama untuk menjawab di sini."
        content.sound = .default
        content.categoryIdentifier = NotificationPayload.categoryIdentifier
        content.userInfo = payload(for: cards).encoded()
        let request = UNNotificationRequest(
            identifier: "review-test",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        )
        do {
            try await UNUserNotificationCenter.current().add(request)
            return "Notifikasi uji dikirim. Muncul dalam 5 detik."
        } catch {
            AppLog.notif.error("Test reminder failed: \(error.localizedDescription)")
            return "Gagal mengirim notifikasi uji."
        }
    }
#endif

    /// What the reminder settings are worth, given the permission behind them.
    ///
    /// The gap this closes: `reschedule` returns silently when permission is
    /// missing (it must — there is nothing it can do), and the only offer to
    /// turn reminders on appears in `ReviewView` and only while the status is
    /// `.notDetermined`. Deny once and that button never comes back, iOS never
    /// asks again, and `SettingsView` goes on showing a full panel — pause
    /// toggle, reminders per day, delivery hours — every control of which is
    /// inert. A control panel for a feature that is off, saying nothing about
    /// being off, is the largest dead end in the app (20).
    ///
    /// A pure function of the status so it can be tested without touching
    /// `UNUserNotificationCenter`, exactly like `reminderDates`.
    static func permission(for status: UNAuthorizationStatus) -> ReminderPermission {
        switch status {
        // Provisional delivers quietly rather than not at all, so reminders
        // do arrive; saying they will not would be wrong.
        case .authorized, .provisional, .ephemeral:
            return .granted
        case .notDetermined:
            return .canAsk("Pengingat belum dinyalakan, jadi kartunya menunggu tanpa ada yang memberitahumu.")
        case .denied:
            return .mustOpenSettings("Notifikasi untuk littlebrain dimatikan, jadi pengaturan di bawah ini belum berpengaruh. Nyalakan lewat Pengaturan iOS.")
        @unknown default:
            return .granted
        }
    }

    /// Whether reminders can arrive, and what the user can do when they cannot.
    enum ReminderPermission: Equatable {
        case granted
        /// iOS has not been asked yet, so the app can still ask in place.
        case canAsk(String)
        /// iOS will not ask again. Only the Settings app can undo this.
        case mustOpenSettings(String)

        var message: String? {
            switch self {
            case .granted: return nil
            case .canAsk(let text), .mustOpenSettings(let text): return text
            }
        }
    }

    static func cancelAll() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    /// Internal, and the scale is a parameter, so the slot arithmetic can be
    /// tested without touching UNUserNotificationCenter or global settings.
    static func reminderDates(
        for cards: [Card],
        now: Date,
        scale: TimeScale = TimeScale.current,
        perDay: Int = ReviewSettings.notificationsPerDay,
        hours: [Int] = ReviewSettings.activeHours
    ) -> [Date] {
        guard perDay > 0 else { return [] }
        let dueDates = cards
            .filter { $0.state == .active }
            .compactMap(\.nextReviewAt)
        guard let earliest = dueDates.min() else { return [] }

        switch scale {
        case .debug:
            // Fixed delivery hours are meaningless when a day lasts a minute.
            return [max(earliest, now.addingTimeInterval(10))]
        case .production:
            let slots = deliverySlots(after: max(earliest, now), hours: hours)
            return Array(slots.prefix(perDay))
        }
    }

    private static func deliverySlots(after date: Date, hours: [Int]) -> [Date] {
        let calendar = Calendar.current
        var slots: [Date] = []
        for dayOffset in 0...1 {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: date) else { continue }
            for hour in hours {
                guard let slot = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day),
                      slot > date else { continue }
                slots.append(slot)
            }
        }
        return slots.sorted()
    }

    /// What the widget may know: the cards due now, in the order loop 2 chose,
    /// and how many there are in total.
    ///
    /// Written even when nothing is due — an empty snapshot is what clears a
    /// widget still showing yesterday's card, and a widget that lies is worse
    /// than one that says there is nothing to do.
    private static func snapshot(of cards: [Card], preferring order: [UUID]) -> WidgetSnapshot {
        let due = cards.filter { $0.state == .active && LeitnerScheduler.isDue($0.nextReviewAt) }
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        let sorted = due.sorted { left, right in
            let leftRank = rank[left.id] ?? Int.max
            let rightRank = rank[right.id] ?? Int.max
            guard leftRank == rightRank else { return leftRank < rightRank }
            return (left.nextReviewAt ?? .distantPast) < (right.nextReviewAt ?? .distantPast)
        }
        let shown = sorted.prefix(WidgetSnapshot.maximumCards).map {
            WidgetCard(
                id: $0.id, question: $0.question, answer: $0.answer,
                leitnerBox: $0.leitnerBox, source: $0.note?.materialLabel,
                // Only a picker carries them. Sending a flashcard's empty
                // array would make `fitsAsPicker` ask its question of
                // something that was never a picker to begin with.
                options: $0.format == .multipleChoice ? $0.options : nil
            )
        }
        logPickerFit(of: shown, outOf: due.count)
        return WidgetSnapshot(cards: shown, dueCount: due.count, updatedAt: Date())
    }

    /// Why the widget is showing what it is showing.
    ///
    /// The widget is handed three cards out of everything due, and a picker
    /// appears only when one of those three fits. When none does, the widget
    /// looks broken and is not — so the reason has to be readable rather than
    /// guessed at, which is the same thing `FormatBalancer` learned about its
    /// own silence.
    ///
    /// Reason codes and lengths, never the question or the option text (16).
    private static func logPickerFit(of shown: [WidgetCard], outOf due: Int) {
        let fitting = shown.filter(\.fitsAsPicker).count
        let reasons = shown.filter { !$0.fitsAsPicker }.map { card -> String in
            guard let options = card.options else { return "flashcard" }
            guard WidgetSnapshot.pickerOptions.contains(options.count) else {
                return "optionCount=\(options.count)"
            }
            let longest = options.map(\.count).max() ?? 0
            if longest > WidgetSnapshot.maximumOptionCharacters {
                return "optionTooLong=\(longest)c"
            }
            return "tooManyRows=\(card.questionLines)+\(options.count)"
        }
        .sorted()
        .joined(separator: " ")
        let detail = reasons.isEmpty ? "semua muat" : reasons

        AppLog.queue.notice(
            """
            Widget picker fit: \(fitting) of \(shown.count) shown, \(due) due \
            — \(detail, privacy: .public)
            """
        )
    }

    /// Everything the banner needs travels with it, so the extension never
    /// has to search for anything (15F). Capped by the user's session limit.
    private static func payload(for cards: [Card], preferring order: [UUID] = []) -> NotificationPayload {
        let limit = min(ReviewSettings.cardsPerSession, NotificationPayload.maxCards)
        // The agent's order first, then everything it did not rank, still by
        // due date. Cards it chose that are no longer in this batch simply do
        // not appear — a stale plan degrades to the old behaviour instead of
        // dropping the reminder.
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        let session = cards
            .sorted { left, right in
                let leftRank = rank[left.id] ?? Int.max
                let rightRank = rank[right.id] ?? Int.max
                guard leftRank == rightRank else { return leftRank < rightRank }
                return (left.nextReviewAt ?? .distantPast) < (right.nextReviewAt ?? .distantPast)
            }
            .prefix(limit)
            .map {
                NotificationCard(
                    id: $0.id,
                    format: $0.format,
                    question: $0.question,
                    answer: $0.answer,
                    explanation: $0.explanation,
                    options: $0.options.shuffled(),
                    // Read here rather than in the extension, which may not
                    // touch the store at all (15D.1).
                    source: $0.note?.materialLabel
                )
            }
        return NotificationPayload(cards: session)
    }

    /// 15E.4: a big number makes people give up before starting.
    private static func body(forDueCount count: Int) -> String {
        count > 20 ? "Beberapa kartu siap direview." : "\(count) kartu siap direview."
    }
}

/// Set when a reminder is tapped, read by HomeView to open the session.
@Observable
@MainActor
final class NotificationRouter {
    static let shared = NotificationRouter()
    var shouldStartReview = false
    private init() {}
}

@MainActor
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        AppLog.notif.notice("Reminder tapped")
        NotificationRouter.shared.shouldStartReview = true
    }

    /// Shown even while the app is open, otherwise a reminder cannot be seen
    /// at all during testing without backgrounding first.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
