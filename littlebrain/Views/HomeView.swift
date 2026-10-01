//
//  HomeView.swift
//  littlebrain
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
    @State private var session: ReviewSession?
    /// Set after the queue is drained, because draining is what discovers it.
    @State private var droppedQueue = false
    /// True while this activation has already been through `comeForward`.
    ///
    /// Both `.task` and `onChange(of: scenePhase)` fire on a cold launch, not
    /// just the first of them — measured on a device, two full passes 0.27
    /// seconds apart, each one refetching every note and every card. The work
    /// is idempotent, so the second pass was invisible until the format
    /// decision started logging its reasons and printed all five notes twice.
    ///
    /// Cleared when the app leaves `.active`, so coming back from the
    /// background still runs — that path is the one `comeForward` exists for.
    @State private var hasComeForward = false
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
            .navigationTitle("littlebrain")
            .searchable(text: $search, prompt: "Cari catatan")
            // An alert rather than a section, because the case this exists for
            // is a user who shared several things and now has *no* notes —
            // and an empty list replaces the sections entirely, so a section
            // would be invisible exactly when it is needed (20).
            .alert("Sebagian materi tidak terbaca", isPresented: $droppedQueue) {
                Button("Mengerti") { CaptureQueue.acknowledgeDroppedQueue() }
            } message: {
                Text("Antrean materi yang kamu bagikan rusak dan terpaksa dikosongkan. Kalau ada yang kamu bagikan tapi tidak muncul di sini, bagikan sekali lagi ya.")
            }
            .toolbar {
                NavigationLink {
                    SettingsView()
                } label: {
                    Label("Pengaturan", systemImage: "gearshape")
                }
                // The only way into this app used to be from outside it, and
                // that is fine for material you are already reading somewhere
                // else. It is no use at all for material you are holding — a
                // photocopy, a whiteboard, something someone said — which the
                // fallback table in PROJECTC3 answers four times over with
                // "paste it manually" and gave nowhere to do (20).
                NavigationLink {
                    NewNoteView()
                } label: {
                    Label("Catatan baru", systemImage: "square.and.pencil")
                }
            }
            .task {
                SampleNotes.insertIfNeeded(context: context)
                await comeForward()
            }
            // Deleting a note removes its cards from the store, but the
            // reminders already handed to iOS keep their copy of the card text
            // in `userInfo` and fire anyway — a notification asking about a
            // card that no longer exists. Rescheduling belongs to any change
            // in the card set, not only to the screen appearing, which is why
            // this watches the cards rather than the delete button: a card
            // removed from the note detail, or moved by a review, goes stale
            // in exactly the same way.
            .onChange(of: scheduleSignature) { _, _ in
                Task { await NotificationService.reschedule(for: cards) }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else {
                    hasComeForward = false
                    return
                }
                Task { await comeForward() }
            }
            .onChange(of: router.shouldStartReview) { _, wantsReview in
                guard wantsReview else { return }
                router.shouldStartReview = false
                guard !dueCards.isEmpty else { return }
                session = ReviewSession(cards: dueCards, isScheduled: true)
            }
            // An alert, not a confirmation dialog: iOS anchors the dialog to
            // whatever is at the bottom of the screen, which lands it half
            // behind the search field.
            .sheet(item: $session) { session in
                ReviewView(cards: session.cards, isScheduled: session.isScheduled)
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
                        Button("Mulai") {
                            session = ReviewSession(cards: dueCards, isScheduled: true)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 4)
                }
            }

            // How material actually gets in, on the screen where someone who
            // has never done it is standing.
            //
            // The sentence existed already, in `emptyState` — which the
            // samples make unreachable. They are seeded on first launch, so
            // the list is never empty, and the only instruction in the app was
            // shown to everyone except the person who needed it: a new user
            // saw three finished notes, assumed that was the app, and never
            // found the share sheet the whole thing runs on.
            //
            // Gone for good the moment they save something of their own.
            if hasOnlySamples {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Menambah materi sendiri", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                        Text("Blok teks di app mana pun — Safari, Notes, chat — lalu Bagikan → littlebrain. Screenshot juga bisa; tulisannya dibaca otomatis. Atau tap ikon pensil di kanan atas dan tulis sendiri.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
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
                        // A note whose generation failed had no way back: the
                        // coordinator has always had `retry`, and nothing in
                        // the UI ever called it. The row said what went wrong
                        // and then offered nothing to do about it (20).
                        if canRetry(note) {
                            Button {
                                CaptureCoordinator.shared.retry(
                                    noteID: note.id, container: context.container
                                )
                            } label: {
                                Label("Coba lagi", systemImage: "arrow.clockwise")
                            }
                            .tint(.accentColor)
                        }
                    }
                }
            }

            if !practiceCards.isEmpty {
                Section {
                    Button {
                        session = ReviewSession(cards: practiceCards, isScheduled: false)
                    } label: {
                        Label("Latihan bebas", systemImage: "shuffle")
                    }
                } footer: {
                    Text("Jawab kartu apa pun, termasuk yang belum jatuh tempo. Jadwal Leitner-nya tidak bergeser.")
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

    /// True until the user has saved a note of their own.
    private var hasOnlySamples: Bool {
        !notes.isEmpty && notes.allSatisfy(\.isSample)
    }

    /// A big number makes people give up before starting, so past 20 the
    /// count is hidden (15E.4).
    private var dueText: LocalizedStringKey {
        dueCount > 20 ? "Beberapa kartu siap direview" : "\(dueCount) kartu siap direview"
    }

    /// Free practice: anything still in rotation, in a different order every
    /// time, capped by the user's session limit (3F.3, 3F.4).
    private var practiceCards: [Card] {
        cards.filter { $0.state == .active }
            .shuffled()
            .prefix(ReviewSettings.cardsPerSession)
            .map { $0 }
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
            // Both ways in, and the one that needs no other app is a button
            // rather than a sentence.
            ContentUnavailableView {
                Label("Belum ada catatan", systemImage: "tray")
            } description: {
                Text("Blok teks di app lain lalu bagikan ke littlebrain, atau tulis materinya langsung di sini.")
            } actions: {
                NavigationLink("Tulis catatan sendiri") {
                    NewNoteView()
                }
                .buttonStyle(.borderedProminent)
            }
        } else if filteredNotes.isEmpty {
            // Not ContentUnavailableView.search: its wording follows the
            // device language, which is now the one thing this screen must not
            // do — the user picked a language and everything here obeys it.
            ContentUnavailableView(
                "Tidak ada hasil",
                systemImage: "magnifyingglass",
                description: Text("Tidak ada catatan yang cocok dengan \"\(search)\".")
            )
        }
    }

    /// Offered to any note that ended up with no cards.
    ///
    /// It used to require `lastOutcome == .failed`, and that was wrong twice
    /// over. A note whose cards were all rejected by the Verifier got no offer
    /// at all, so the only way out was deleting it and sharing the text again.
    /// And `lastOutcome` lives in memory, so after the app was relaunched even
    /// a failed note showed nothing: no cards, no reason, no button. Recovery
    /// depended on state that does not survive being closed (20).
    ///
    /// The note itself is the durable signal, and it is the honest one: a note
    /// with no cards is a note the app has not delivered on, whatever the
    /// reason was and whether or not anyone still remembers it.
    ///
    /// Worth spending the model on, and this is measured rather than assumed:
    /// the same material produced 0, 1, 2, 2 and 1 cards across five runs
    /// (EVAL.md). Asking again is often exactly the right move, and it stays a
    /// deliberate swipe rather than anything automatic.
    private func canRetry(_ note: Note) -> Bool {
        guard !CaptureCoordinator.shared.isProcessing(note.id) else { return false }
        return note.cards.isEmpty
    }

    /// What the scheduled reminders depend on: which cards are active, and
    /// when each is next due. A `Set` so a reordered query does not read as a
    /// change, and cheap enough to recompute — this is one person's cards.
    private var scheduleSignature: Set<String> {
        Set(
            cards.filter { $0.state == .active }
                .map { "\($0.id)@\($0.nextReviewAt?.timeIntervalSince1970 ?? -1)" }
        )
    }

    // MARK: - Delete

    private var deleteConfirmation: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private func deleteWarning(for note: Note) -> LocalizedStringKey {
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

    /// Through `SampleNotes.removeAll`, which takes the seeded review history
    /// with it. Deleting the notes here directly left the logs behind, and
    /// those logs keep telling ScheduleAgent which topics the user forgets —
    /// about cards that no longer exist.
    private func removeSamples() {
        SampleNotes.removeAll(context: context)
        #if DEBUG
        Invariants.assertInvariants(context: context)
        #endif
    }

    /// Everything that has to happen when the app arrives in front of the
    /// user, in one place.
    ///
    /// One function because there were two lists and they drifted. `.task`
    /// fires once, when the screen first appears; `onChange(of: scenePhase)`
    /// fires every time the app comes forward after that — which is the
    /// *usual* path, since sharing from Safari leaves the app in the
    /// background. `processPending` was in the first list and not the second,
    /// so text shared into an already-running app was drained out of the queue
    /// and then sat there: a note with no cards, nothing happening, and no way
    /// to tell it apart from one that had failed. It only started once
    /// something made the screen appear afresh, which from outside looks like
    /// an app that will not begin until poked (15E.1).
    ///
    /// Seeding the samples stays in `.task`: it belongs to a first run, not to
    /// every return from the background.
    private func comeForward() async {
        // Once per activation, whichever trigger gets here first. Set before
        // the first `await` so the other trigger cannot slip in behind it:
        // this is a `View`, so both run on the main actor and the check and
        // the set cannot be interleaved.
        guard !hasComeForward else { return }
        hasComeForward = true

        // First, and the position is the whole point. A multiple choice card
        // whose answer is not literally one of its options marks the right tap
        // wrong, and in DEBUG the invariant takes the app down the moment such
        // a card is answered. That happens in `AnswerImporter.drain` below,
        // which applies what the widget and the notification queued — so a
        // repair placed after it never runs. Measured the hard way: it was
        // one line lower, and the same card crashed the same way again.
        //
        // Cards written by the version that allowed this are still in the
        // store, and a rule added to `Verifier` today does not reach them. The
        // same is true of cards left waiting by the approval gate that was
        // tried and taken out again — see `CardRepair`.
        CardRepair.run(context: context)
        // Here rather than beside the seeding in `.task`: the second set comes
        // in from iCloud whenever it likes, not on first run.
        SampleNotes.removeDuplicates(context: context)

        CaptureImporter.drain(context: context)
        // Read after the drain, never before: reading the queue is what finds
        // a queue that cannot be read.
        droppedQueue = CaptureQueue.didDropQueue
        AnswerImporter.drain(context: context)
        ReviewService.wakeSnoozedCards(context: context)
        // Notes that arrived while the app was closed or backgrounded, and
        // notes whose generation was interrupted, are picked up here (15E.1).
        CaptureCoordinator.shared.processPending(context: context)
        // Loop 2's dependable half. `BGAppRefreshTask` may never fire — iOS
        // decides — so the plan is also made here, at most once a day, and it
        // reschedules the reminders itself. Falls back to a plain reschedule
        // on the days it decides to skip.
        if await ScheduleAgent.runDailyIfNeeded(container: context.container) == nil {
            await NotificationService.reschedule(for: cards)
        }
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
    @Environment(\.locale) private var locale
    /// Read so the row redraws the moment generation finishes.
    private var coordinator: CaptureCoordinator { CaptureCoordinator.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(note.displayTitle)
                    .lineLimit(1)
                if coordinator.isProcessing(note.id) {
                    ProgressView().controlSize(.mini)
                }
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

            // A determinate bar through named steps, rather than a spinner
            // that says only "something is happening" for half a minute.
            if let progress = coordinator.progress(for: note.id) {
                ProgressView(value: progress.fraction)
                    .progressViewStyle(.linear)
                    .tint(.accentColor)
            }
        }
    }

    private var subtitle: String {
        // Follows the language the user picked rather than the device's. This
        // was pinned to id_ID back when the UI was Indonesian and nothing else;
        // the pin would now print "2 hari lalu" under an English row.
        let age = note.createdAt.formatted(
            .relative(presentation: .named).locale(locale)
        )
        if let progress = coordinator.progress(for: note.id) {
            return "\(progress.label) · \(Int(progress.fraction * 100))%"
        }
        if coordinator.isProcessing(note.id) {
            return .inAppLanguage("Sedang membuat kartu · \(age)")
        }
        if let outcome = coordinator.lastOutcome[note.id], outcome.needsAttention {
            // Short form here. The full sentence, with what to do about it,
            // is on the note screen where there is room for it.
            return "\(outcome.shortMessage) · \(age)"
        }
        guard !note.cards.isEmpty else {
            return .inAppLanguage("Belum ada kartu · \(age)")
        }
        let boxes = note.cards.map(\.leitnerBox)
        guard let low = boxes.min(), let high = boxes.max() else { return age }
        let box = low == high ? "box \(low)" : "box \(low)-\(high)"
        return .inAppLanguage("\(note.cards.count) kartu · \(box) · \(age)")
    }
}

/// One sheet serves both kinds of session, so the two cannot fight over the
/// same presentation.
private struct ReviewSession: Identifiable {
    let id = UUID()
    let cards: [Card]
    let isScheduled: Bool
}

#Preview {
    HomeView()
        .modelContainer(for: [Note.self, Card.self, ReviewLog.self], inMemory: true)
}
