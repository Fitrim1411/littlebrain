//
//  BackgroundRefresh.swift
//  littlebrain
//

import BackgroundTasks
import SwiftData
import Foundation
import OSLog

/// The daily wake-up behind loop 2 (2).
///
/// `BGAppRefreshTask` is a request, never a promise. iOS decides when — or
/// whether — to run it, based on battery, charge state, and how often the user
/// opens the app. A new install may not be woken for days.
///
/// So this is the *opportunistic* half of the schedule, not the mechanism. The
/// half that always works is `ScheduleAgent.runDaily` being called when the
/// app comes forward. If the background task never fires, the user notices
/// nothing; if it does, their reminders are already chosen before they look.
@MainActor
enum BackgroundRefresh {
    /// Matches `BGTaskSchedulerPermittedIdentifiers` in Info.plist. A typo
    /// here throws at registration rather than failing quietly, which is the
    /// good outcome.
    static let identifier = "com.fitrimaharani.meboost.review"

    /// Earliest, not exact. Asking for four hours means "not before then".
    static let interval: TimeInterval = 4 * 60 * 60

    /// Registered once, during launch, before the app finishes starting —
    /// `BGTaskScheduler` requires that and traps if it happens later.
    ///
    /// **The queue is `.main`, and passing `nil` here would be a crash.**
    /// Apple's own header says it: *"queue: A queue for executing the task.
    /// Pass nil to use a default background queue."* The handler below reaches
    /// `ScheduleAgent` and `NotificationService`, both main-actor bound, so
    /// `assumeIsolated` off a background queue would trip its precondition the
    /// first time iOS granted a wake — a crash no test can reach, on a path
    /// that only runs when nobody is watching.
    static func register(container: ModelContainer) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            // Safe because of the queue above, and only because of it: work on
            // the main dispatch queue runs on the main actor's executor.
            MainActor.assumeIsolated {
                handle(task, container: container)
            }
        }
        AppLog.agent.notice("Background refresh registered")
    }

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: interval)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Not worth telling the user about: the in-app path covers this
            // completely, and the usual cause is a simulator or a device with
            // Background App Refresh switched off.
            AppLog.agent.error("Background refresh not scheduled: \(error.localizedDescription)")
        }
    }

    private static func handle(_ task: BGAppRefreshTask, container: ModelContainer) {
        // The next one is asked for first. A crash or an expiry below would
        // otherwise end the chain, and nothing would ever wake the app again.
        schedule()

        let work = Task {
            let plan = await ScheduleAgent.runDaily(container: container)
            task.setTaskCompleted(success: !plan.isEmpty)
        }
        task.expirationHandler = {
            work.cancel()
            AppLog.agent.notice("Background refresh expired before finishing")
        }
    }
}
