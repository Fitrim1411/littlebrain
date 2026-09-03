//
//  ContentView.swift
//  meboost
//
//  Created by Fitri Maharani on 03/09/26.
//

import SwiftUI
import SwiftData

/// Temporary storage check for stage 1. Replaced by HomeView in stage 5.
struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Note.createdAt, order: .reverse) private var notes: [Note]

    var body: some View {
        NavigationStack {
            List(notes) { note in
                VStack(alignment: .leading) {
                    Text(note.summary)
                    Text(note.createdAt, style: .time)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .overlay {
                if notes.isEmpty {
                    ContentUnavailableView("Belum ada catatan", systemImage: "tray")
                }
            }
            .navigationTitle("me.boost")
            .toolbar {
                Button("Tambah dummy", systemImage: "plus", action: addDummyNote)
                #if DEBUG
                NavigationLink {
                    DebugPanelView()
                } label: {
                    Label("Debug", systemImage: "hammer")
                }
                #endif
            }
        }
    }

    private func addDummyNote() {
        context.insert(
            Note(
                sourceType: .text,
                rawText: "Teks uji coba tahap 1.",
                summary: "Catatan dummy",
                tags: ["uji"]
            )
        )
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Note.self, Card.self, ReviewLog.self], inMemory: true)
}
