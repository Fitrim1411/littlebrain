//
//  NoteDetailView.swift
//  littlebrain
//

import SwiftUI
import SwiftData
import OSLog

/// One note: editable summary, its cards, and the text it came from (3D).
struct NoteDetailView: View {
    @Bindable var note: Note
    @Environment(\.modelContext) private var context
    @State private var editor: CardEdit?
    /// Shared by both text fields on purpose. Which one is being typed in
    /// does not matter here — the only thing the toolbar does is let go.
    @FocusState private var isTyping: Bool
    private var coordinator: CaptureCoordinator { .shared }

    var body: some View {
        List {
            // What happened to this note, and what to do about it.
            //
            // This screen showed nothing at all until stage 17: the outcome
            // lived only as a subtitle in the notes list, which meant the one
            // sentence naming the way out was on the screen with the least
            // room for it and absent from the screen it pointed at. A note
            // that produced no cards opened onto an empty "Kartu" section with
            // no explanation anywhere (20).
            if let outcome = coordinator.lastOutcome[note.id], outcome.needsAttention {
                Section {
                    Text(outcome.message)
                        .font(.callout)
                }
            }

            Section("Ringkasan") {
                TextField(
                    "Belum ada ringkasan",
                    text: $note.summary,
                    axis: .vertical
                )
                .lineLimit(1...6)
                .focused($isTyping)
            }

            // The one path with no judgement in it, asking for the user's.
            //
            // `DefinitionCards` cuts "X adalah Y" straight out of the material
            // with no model involved, which is why its answers can never be
            // invented — and also why it cannot tell a definition worth
            // keeping from an analogy. "Apa itu Dokter spesialis anak?" came
            // out of material about LLMs and passed every structural rule
            // there is. Deciding that needs the material understood, and the
            // only thing on the device that understands it is the model that
            // must not be asked to grade its own output (17).
            //
            // So it asks. Cheaply: measured at 5 cards across 13 materials,
            // this is under one tap per two notes, and the model's own cards
            // never appear here.
            if !waitingCards.isEmpty {
                Section {
                    ForEach(waitingCards) { card in
                        WaitingCardRow(
                            card: card,
                            approve: { approve(card) },
                            discard: { delete(card) }
                        )
                    }
                } header: {
                    Text("Menunggu persetujuan")
                } footer: {
                    Text("Kartu ini dipotong langsung dari materimu tanpa model, jadi kadang yang terambil bukan intinya. Yang kamu simpan masuk ke review; yang kamu buang hilang.")
                }
            }

            Section("Kartu") {
                ForEach(readyCards) { card in
                    Button {
                        editor = CardEdit(card: card)
                    } label: {
                        CardRow(card: card)
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button(role: .destructive) {
                            delete(card)
                        } label: {
                            Label("Hapus", systemImage: "trash")
                        }
                    }
                }
                Button {
                    editor = CardEdit(card: nil)
                } label: {
                    Label("Tambah kartu", systemImage: "plus")
                }
                // The other way out, and usually the cheaper one: the same
                // material produced 0, 1, 2, 2 and 1 cards across five runs
                // (EVAL.md), so asking again often works where the first
                // attempt came back empty. Only offered when there is nothing
                // to lose — a note that already has cards would only collect
                // more, which is a different request.
                // Offered whatever the note already holds, not only when it
                // holds nothing. The old gate was `note.cards.isEmpty`, and a
                // note whose material is wrong is the case that needs this
                // most while failing that test: it produced cards, they are
                // simply about the wrong thing.
                if coordinator.isProcessing(note.id) {
                    // The button used to simply vanish while the run was in
                    // flight, and nothing took its place — so a tap read as
                    // "nothing happened" for the half minute the model takes,
                    // and the obvious next move was to tap again. Same
                    // determinate bar the notes list already shows, named
                    // steps and all, rather than a spinner that says only
                    // that something is going on.
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text(coordinator.progress(for: note.id)?.label
                                 ?? "Sedang membuat kartu")
                        }
                        if let progress = coordinator.progress(for: note.id) {
                            ProgressView(value: progress.fraction)
                                .progressViewStyle(.linear)
                                .tint(.accentColor)
                        }
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                } else {
                    Button {
                        coordinator.retry(noteID: note.id, container: context.container)
                    } label: {
                        Label(
                            note.cards.isEmpty ? "Coba buat lagi" : "Buat kartu lagi",
                            systemImage: "arrow.clockwise"
                        )
                    }
                }
            }

            Section {
                TextField("Teksnya kosong", text: $note.rawText, axis: .vertical)
                    .font(.callout)
                    .lineLimit(3...20)
                    .focused($isTyping)
            } header: {
                Text("Teks asli")
            } footer: {
                // The dead end this closes was found in use, not in a test.
                // Dictating "fotosintesis" to Siri saved "photosynthetic":
                // the transcription happens in the system, and the app is
                // handed a finished String. Cards were then built faithfully
                // from the wrong word, so the note failed no check and offered
                // no way back — the material was fixed for good and the retry
                // button was hidden precisely because cards existed (20).
                Text("Kalau teksnya salah dengar atau kepotong, betulkan di sini lalu buat kartunya lagi. Kartu lama tetap ada — hapus yang tidak kamu pakai.")
            }

            Section("Sumber") {
                LabeledContent("Asal", value: sourceLabel)
                LabeledContent("Disimpan", value: note.createdAt.formatted(date: .abbreviated, time: .shortened))
                if let url = note.sourceURL {
                    Link(destination: url) {
                        Text(url.absoluteString)
                            .lineLimit(1)
                    }
                }
            }
        }
        .navigationTitle(note.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        // A way to put the keyboard down, and nothing more.
        //
        // Both fields write straight through their bindings, so the text is
        // already saved by the time this is tapped — leaving the screen saves
        // it just the same. What was missing is that a keyboard covering two
        // thirds of the screen hid "Buat kartu lagi", which is the button the
        // edit exists to reach.
        //
        // Placed on the keyboard rather than in the navigation bar so it sits
        // where the thumb already is, and so it cannot scroll away.
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button {
                    isTyping = false
                } label: {
                    Label("Selesai mengetik", systemImage: "checkmark")
                        .labelStyle(.iconOnly)
                }
                .tint(.green)
            }
        }
        .sheet(item: $editor) { edit in
            CardEditorView(note: note, card: edit.card)
        }
    }

    /// SwiftData does not promise an order for a to-many relationship, so
    /// without this the cards reshuffle between launches.
    private var sortedCards: [Card] {
        note.cards.sorted { ($0.leitnerBox, $0.question) < ($1.leitnerBox, $1.question) }
    }

    /// Cards that have not been let into the deck yet.
    private var waitingCards: [Card] {
        sortedCards.filter { $0.state == .pending }
    }

    /// Everything else, which is what the section has always shown. Filtered
    /// rather than assumed: a card can also be `snoozed` or `superseded`, and
    /// those belong in the list the way they always did.
    private var readyCards: [Card] {
        sortedCards.filter { $0.state != .pending }
    }

    /// Lets a card into the deck.
    ///
    /// Nothing else has to be told: every screen that shows a card filters on
    /// `.active`, and `HomeView` watches the set of active ids, so the
    /// reminders reschedule themselves the moment this saves.
    private func approve(_ card: Card) {
        let wasDue = card.nextReviewAt
        card.state = .active
        // The clock starts when the card is let in, not when it was cut. A
        // note approved three days later would otherwise arrive already
        // overdue, which is a review the user never postponed.
        card.nextReviewAt = LeitnerScheduler.nextReviewDate(forBox: card.leitnerBox)
        do {
            try context.save()
        } catch {
            // Put back exactly as it was rather than half let in: the row
            // stays where it was and the tap can be made again.
            card.state = .pending
            card.nextReviewAt = wasDue
            AppLog.queue.error("Card approve failed: \(error.localizedDescription)")
            return
        }
        AppLog.queue.notice("Card approved id=\(card.id)")
    }

    private var sourceLabel: String {
        switch note.sourceType {
        case .screenshot: return "Screenshot"
        case .text: return "Teks dibagikan"
        }
    }

    /// One card at a time, without touching the note (15D.6).
    private func delete(_ card: Card) {
        context.delete(card)
        do {
            try context.save()
        } catch {
            AppLog.queue.error("Card delete failed: \(error.localizedDescription)")
        }
        #if DEBUG
        Invariants.assertInvariants(context: context)
        #endif
    }
}

/// Wraps the sheet target so one sheet handles both new and existing cards.
struct CardEdit: Identifiable {
    let id = UUID()
    let card: Card?
}

/// A card asking to be let in, with what it would ask and what it would
/// answer.
///
/// The answer is shown, and that is the point of the row. "Apa itu Dokter
/// spesialis anak?" is not obviously wrong until you see it answered out of
/// material about language models — the judgement this asks for takes a glance
/// only when there is something to glance at.
private struct WaitingCardRow: View {
    let card: Card
    let approve: () -> Void
    let discard: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(card.question)
                .fontWeight(.medium)
            Text(card.answer)
                .font(.callout)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button(action: approve) {
                    Label("Simpan", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .tint(.green)
                Button(role: .destructive, action: discard) {
                    Label("Buang", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
            }
            // Borderless, because a row in a List turns into one big button
            // otherwise and either tap fires whichever the row decided on.
            .buttonStyle(.borderless)
            .controlSize(.small)
        }
        .padding(.vertical, 4)
    }
}

private struct CardRow: View {
    let card: Card

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(card.question)
                .lineLimit(2)
            Label(subtitle, systemImage: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var icon: String {
        card.format == .flashcard ? "rectangle.on.rectangle" : "list.bullet"
    }

    private var subtitle: String {
        let format = card.format == .flashcard ? "Flashcard" : "Pilihan ganda"
        return "\(format) · box \(card.leitnerBox)"
    }
}
