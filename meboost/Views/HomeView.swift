//
//  HomeView.swift
//  meboost
//

import SwiftUI
import SwiftData
import OSLog

/// Main screen (3D): what is due on top, notes below, search over everything.
struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Note.createdAt, order: .reverse) private var notes: [Note]
    @Query private var cards: [Card]
    @State private var search = ""
    @State private var pendingDelete: Note?
    @State private var isReviewing = false
    private let router = NotificationRouter.shared

    var body: some View {
        NavigationStack {
            // The empty state replaces the list instead of covering it —
            // as an overlay it printed on top of the sections still showing.
            Group {
                if filteredNotes.isEmpty {
                    emptyState
                } else {
                    noteList
                }
            }
            .navigationTitle("me.boost")
            .searchable(text: $search, prompt: "Cari catatan")
            .toolbar { DebugLink() }
            .task {
                CaptureImporter.drain(context: context)
                AnswerImporter.drain(context: context)
                SampleNotes.insertIfNeeded(context: context)
                await NotificationService.reschedule(for: cards)
            }
            .onChange(of: scenePhase) { _, phase in
                // Text shared while the app was backgrounded lands here.
                guard phase == .active else { return }
                CaptureImporter.drain(context: context)
                AnswerImporter.drain(context: context)
                Task { await NotificationService.reschedule(for: cards) }
            }
            .onChange(of: router.shouldStartReview) { _, wantsReview in
                guard wantsReview else { return }
                router.shouldStartReview = false
                isReviewing = !dueCards.isEmpty
            }
            // An alert, not a confirmation dialog: iOS anchors the dialog to
            // whatever is at the bottom of the screen, which lands it half
            // behind the search field.
            .sheet(isPresented: $isReviewing) {
                ReviewView(cards: dueCards)
            }
            .alert(
                "Hapus catatan ini?",
                isPresented: deleteConfirmation,
                presenting: pendingDelete
            ) { note in
                Button("Hapus catatan", role: .destructive) { delete(note) }
                Button("Batal", role: .cancel) {}
            } message: { note in
                Text(deleteWarning(for: note))
            }
        }
    }

    private var noteList: some View {
        List {
            if dueCount > 0 {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Label(dueText, systemImage: "tray.full")
                            .font(.headline)
                        Button("Mulai") { isReviewing = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("Catatan") {
                ForEach(filteredNotes) { note in
                    NavigationLink {
                        NoteDetailView(note: note)
                    } label: {
                        NoteRow(note: note)
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            pendingDelete = note
                        } label: {
                            Label("Hapus", systemImage: "trash")
                        }
                    }
                }
            }

            if notes.contains(where: \.isSample) {
                Section {
                    Button(role: .destructive, action: removeSamples) {
                        Text("Hapus catatan contoh")
                    }
                } footer: {
                    Text("Catatan bertanda Contoh disiapkan otomatis supaya kamu bisa langsung mencoba.")
                }
            }
        }
    }

    // MARK: - Due

    /// Most overdue first. The agent takes over the ordering at stage 15.
    private var dueCards: [Card] {
        cards
            .filter { $0.state == .active && LeitnerScheduler.isDue($0.nextReviewAt) }
            .sorted { ($0.nextReviewAt ?? .distantPast) < ($1.nextReviewAt ?? .distantPast) }
    }

    private var dueCount: Int { dueCards.count }

    /// A big number makes people give up before starting, so past 20 the
    /// count is hidden (15E.4).
    private var dueText: String {
        dueCount > 20 ? "Beberapa kartu siap direview" : "\(dueCount) kartu siap direview"
    }

    // MARK: - Search

    /// Filtered in memory: SwiftData predicates cannot reach into the tags
    /// array, and the note count here is in the thousands at most (3C).
    /// Every word has to appear somewhere, but not next to each other —
    /// "swift isolasi" should still find "Actor di Swift dan isolasi state".
    private var filteredNotes: [Note] {
        let terms = search.split(separator: " ").map(String.init)
        guard !terms.isEmpty else { return notes }
        return notes.filter { note in
            terms.allSatisfy { term in matches(note, term) }
        }
    }

    private func matches(_ note: Note, _ term: String) -> Bool {
        note.summary.localizedStandardContains(term)
            || note.rawText.localizedStandardContains(term)
            || note.tags.contains { $0.localizedStandardContains(term) }
    }

    @ViewBuilder
    private var emptyState: some View {
        if notes.isEmpty {
            ContentUnavailableView(
                "Belum ada catatan",
                systemImage: "tray",
                description: Text("Blok teks di app lain, lalu bagikan ke me.boost.")
            )
        } else if filteredNotes.isEmpty {
            // Not ContentUnavailableView.search: its wording follows the device
            // language, and the rest of this app is Indonesian.
            ContentUnavailableView(
                "Tidak ada hasil",
                systemImage: "magnifyingglass",
                description: Text("Tidak ada catatan yang cocok dengan \"\(search)\".")
            )
        }
    }

    // MARK: - Delete

    private var deleteConfirmation: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private func deleteWarning(for note: Note) -> String {
        let count = note.cards.count
        guard count > 0 else { return "Catatan ini belum punya kartu." }
        return "\(count) kartunya ikut terhapus. Riwayat review tetap disimpan."
    }

    /// Cards cascade, review logs do not — they lose their card and stay as
    /// history for the agent (15D.6).
    private func delete(_ note: Note) {
        context.delete(note)
        save()
    }

    private func removeSamples() {
        for note in notes where note.isSample {
            context.delete(note)
        }
        save()
    }

    private func save() {
        do {
            try context.save()
        } catch {
            AppLog.queue.error("Delete failed: \(error.localizedDescription)")
        }
        #if DEBUG
        Invariants.assertInvariants(context: context)
        #endif
    }
}

private struct NoteRow: View {
    let note: Note

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(note.displayTitle)
                    .lineLimit(1)
                if note.isSample {
                    Text("Contoh")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: Capsule())
                }
            }
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var subtitle: String {
        // Pinned to Indonesian: the rest of the UI is hardcoded Indonesian,
        // so the device locale must not turn this into "2 days ago".
        let age = note.createdAt.formatted(
            .relative(presentation: .named).locale(Locale(identifier: "id_ID"))
        )
        guard !note.cards.isEmpty else { return "Belum ada kartu · \(age)" }
        let boxes = note.cards.map(\.leitnerBox)
        guard let low = boxes.min(), let high = boxes.max() else { return age }
        let box = low == high ? "box \(low)" : "box \(low)-\(high)"
        return "\(note.cards.count) kartu · \(box) · \(age)"
    }
}

/// Debug entry point. Compiles to nothing in release builds.
private struct DebugLink: View {
    var body: some View {
        #if DEBUG
        NavigationLink {
            DebugPanelView()
        } label: {
            Label("Debug", systemImage: "hammer")
        }
        #else
        EmptyView()
        #endif
    }
}

#Preview {
    HomeView()
        .modelContainer(for: [Note.self, Card.self, ReviewLog.self], inMemory: true)
}
