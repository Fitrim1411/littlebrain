//
//  meboostApp.swift
//  meboost
//
//  Created by Fitri Maharani on 03/09/26.
//

import SwiftUI
import SwiftData

@main
struct meboostApp: App {
    private let container: Result<ModelContainer, Error>

    init() {
        container = Result { try AppSchema.makeContainer() }
    }

    var body: some Scene {
        WindowGroup {
            switch container {
            case .success(let container):
                ContentView()
                    .modelContainer(container)
            case .failure(let error):
                StorageErrorView(error: error)
            }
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
