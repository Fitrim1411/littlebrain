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
    /// The material is shown as blocks and edited as a field. They cannot be
    /// the same view: a `TextField` renders every line at the same pitch, so a
    /// list arrives as one wall (17.14).
    @State private var isEditingText = false
    @Environment(\.locale) private var locale
    #if DEBUG
    /// What the last demo send reported, so a refused permission says so
    /// instead of the button doing nothing.
    @State private var notificationResult: String?
    @AppStorage(ReviewSettings.debugToolsKey, store: AppGroup.defaults)
    private var debugToolsEnabled = false
    #endif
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

            Section {
                TextField(
                    "Belum ada ringkasan",
                    text: editableSummary,
                    axis: .vertical
                )
                .lineLimit(1...6)
                .focused($isTyping)
            } header: {
                Text("Ringkasan")
            } footer: {
                // Said once the edit has happened, because that is when it
                // becomes true — and because it is the answer to "why is my
                // title back" before anyone has to ask it.
                if note.summaryEdited {
                    Text("Ringkasanmu sendiri. Ini yang dipakai sebagai nama materi di bawah pertanyaan, dan membuat kartu lagi tidak akan menimpanya.")
                }
            }

            Section("Kartu") {
                ForEach(sortedCards) { card in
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
                            if let step = coordinator.progress(for: note.id)?.label {
                                Text(step)
                            } else {
                                Text("Sedang membuat kartu")
                            }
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
                        Label {
                            Text(note.cards.isEmpty ? "Coba buat lagi" : "Buat kartu lagi")
                        } icon: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
            }

            Section {
                if isEditingText {
                    TextField("Teksnya kosong", text: $note.rawText, axis: .vertical)
                        .font(.callout)
                        .lineLimit(3...20)
                        .focused($isTyping)
                        // Otherwise "Ubah" swaps in a field that looks like
                        // what it replaced and nothing appears to happen.
                        .task { isTyping = true }
                } else {
                    originalText
                }
            } header: {
                HStack {
                    Text("Teks asli")
                    Spacer()
                    Button(isEditingText ? "Selesai" : "Ubah") {
                        isEditingText.toggle()
                        if !isEditingText { isTyping = false }
                    }
                    .font(.footnote)
                }
                .textCase(nil)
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

            #if DEBUG
            // A reminder carries the cards that are most overdue, and a note
            // made a minute ago is the least overdue there is — so the note
            // you just made is exactly the one that never reaches the banner.
            // These send this note's own cards, for showing the thing rather
            // than waiting for it. Hidden unless the debug tools are switched
            // on in Settings, so a demo does not carry them.
            if debugToolsEnabled {
                Section {
                    Button("Kirim catatan ini ke notifikasi") {
                        Task {
                            notificationResult = await NotificationService
                                .sendTestReminder(cards: sortedCards)
                        }
                    }
                    .disabled(note.cards.isEmpty)
                    Button("Tampilkan catatan ini di widget") {
                        notificationResult = NotificationService.showOnWidget(cards: sortedCards)
                    }
                    .disabled(note.cards.isEmpty)
                } header: {
                    Text("Pengembangan")
                } footer: {
                    if let notificationResult {
                        Text(notificationResult)
                    } else {
                        Text("Notifikasi dan widget sama-sama mengambil kartu yang paling lama menunggu, jadi catatan yang baru dibuat tidak akan muncul di keduanya. Dua tombol ini mengirim kartu catatan ini sendiri.")
                    }
                }
            }
            #endif

            Section("Sumber") {
                LabeledContent("Asal") { Text(sourceLabel) }
                LabeledContent("Disimpan") {
                    Text(note.createdAt.formatted(
                        Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale)
                    ))
                }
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
        // The green checkmark above the keyboard is the other way out, and it
        // only knows how to drop focus. Without this it would leave the wall
        // on screen and "Selesai" still showing.
        .onChange(of: isTyping) { _, typing in
            if !typing { isEditingText = false }
        }
    }

    /// The material, one block per line it actually has.
    ///
    /// Shared text keeps its line breaks and loses everything else — Safari
    /// hands the extension a single uniform run, no bold and no list — so the
    /// breaks are the only structure left to show. Spacing them apart is what
    /// separates four bullet points from one paragraph; spacing every
    /// *wrapped* line would not, which is why this is a stack of `Text` and
    /// not a `lineSpacing` on one.
    @ViewBuilder
    private var originalText: some View {
        // A blank line is the second thing the source sends, and it means more
        // than a line break does: it is where the intro ends and the list
        // begins. Flattening the two into one gap threw that away.
        let blocks = note.rawText
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .split(whereSeparator: \.isEmpty)

        if blocks.isEmpty {
            Text("Teksnya kosong")
                .font(.callout)
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 22) {
                // Lines repeat — two bullets can read the same — so position
                // is the identity, not the text.
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(block.enumerated()), id: \.offset) { _, line in
                            Text(line)
                        }
                    }
                }
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Writes through to the note like a plain binding, and marks the summary
    /// as the user's on the way.
    ///
    /// The flag is what makes the note's own name outrank the subject read out
    /// of its material, and what stops the next capture run from replacing it.
    /// Guarded on the value actually changing: SwiftUI writes a binding on
    /// events that are not edits, and a summary that was only focused is not
    /// a summary that was written.
    private var editableSummary: Binding<String> {
        Binding(
            get: { note.summary },
            set: { typed in
                guard typed != note.summary else { return }
                note.summary = typed
                // Emptying it hands the summary back rather than freezing it
                // empty: with the flag left standing, no capture run would
                // ever write one again and the note would keep its first line
                // as a title for good.
                note.summaryEdited = !typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        )
    }

    /// SwiftData does not promise an order for a to-many relationship, so
    /// without this the cards reshuffle between launches.
    private var sortedCards: [Card] {
        note.cards.sorted { ($0.leitnerBox, $0.question) < ($1.leitnerBox, $1.question) }
    }

    private var sourceLabel: LocalizedStringKey {
        switch note.sourceType {
        case .screenshot: return "Screenshot"
        case .text: return "Teks dibagikan"
        case .typed: return "Ditulis sendiri"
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
        // Only the format name is words; the rest is a number and a separator.
        let format: String = card.format == .flashcard
            ? .inAppLanguage("Flashcard")
            : .inAppLanguage("Pilihan ganda")
        return "\(format) · box \(card.leitnerBox)"
    }
}
