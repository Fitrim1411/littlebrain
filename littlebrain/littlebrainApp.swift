//
//  littlebrainApp.swift
//  littlebrain
//
//  Created by Fitri Maharani on 03/09/26.
//

import SwiftUI
import SwiftData
import UserNotifications
import OSLog

@main
struct littlebrainApp: App {
    private let container: Result<ModelContainer, Error>
    /// Held for the life of the app; the notification centre keeps only a
    /// weak reference to its delegate.
    private let notificationDelegate = NotificationDelegate()

    /// Read straight out of the App Group rather than passed down, so the
    /// picker in Settings and this root are looking at one value. Changing it
    /// redraws the whole tree; nothing has to be relaunched.
    @AppStorage(ReviewSettings.interfaceLanguageKey, store: AppGroup.defaults)
    private var interfaceLanguage: InterfaceLanguage = .system

    init() {
        // The same container the App Intents read from. Two containers onto
        // one file would each hold their own cache, and a note saved by Siri
        // would not be there when the app looked (15D.1).
        container = AppContainer.shared
        UNUserNotificationCenter.current().delegate = notificationDelegate
        NotificationService.registerCategory()
        // Checked once at launch (11): the reason the model is unavailable
        // decides what the capture path can offer, and it does not change
        // while the app is running.
        AppLog.agent.notice("Apple Intelligence: \(ModelAvailability.current.logLabel, privacy: .public)")

        // Registered here and nowhere else: BGTaskScheduler requires every
        // identifier to be claimed before launch finishes, and traps if one
        // arrives later. Only possible when the store opened — with no
        // container there is nothing for the task to plan.
        if case .success(let container) = container {
            BackgroundRefresh.register(container: container)
            BackgroundRefresh.schedule()
        }
    }

    var body: some Scene {
        WindowGroup {
            // Wrapped so the locale lands on both branches: the failure screen
            // is text too, and it is the one screen a confused user reads.
            Group {
                switch container {
                case .success(let container):
                    RootView()
                        .modelContainer(container)
                case .failure(let error):
                    StorageErrorView(error: error)
                }
            }
            .environment(\.locale, interfaceLanguage.locale)
        }
    }
}

/// Notes and the Leitner boxes are the two top-level screens (3D).
private struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Catatan", systemImage: "note.text") }
            LeitnerBoxView()
                .tabItem { Label("Leitner", systemImage: "square.stack.3d.up") }
        }
    }
}

/// Storage can fail (App Group missing, migration refused). Say what happened
/// instead of crashing on launch.
private struct StorageErrorView: View {
    let error: Error

    var body: some View {
        ContentUnavailableView {
            Label("Penyimpanan tidak bisa dibuka", systemImage: "externaldrive.badge.xmark")
        } description: {
            Text("Coba buka ulang app. Kalau tetap gagal, hapus app dan pasang lagi.\n\n\(error.localizedDescription)")
        }
    }
}
