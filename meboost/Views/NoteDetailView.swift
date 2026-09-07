//
//  NoteDetailView.swift
//  meboost
//

import SwiftUI
import SwiftData
import OSLog

/// One note: editable summary, its cards, and the text it came from (3D).
struct NoteDetailView: View {
    @Bindable var note: Note
    @Environment(\.modelContext) private var context
    @State private var editor: CardEdit?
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
                if note.cards.isEmpty && !coordinator.isProcessing(note.id) {
                    Button {
                        coordinator.retry(noteID: note.id, container: context.container)
                    } label: {
                        Label("Coba buat lagi", systemImage: "arrow.clockwise")
                    }
                }
            }

            Section("Teks asli") {
                Text(note.rawText)
                    .font(.callout)
                    .textSelection(.enabled)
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
        .sheet(item: $editor) { edit in
            CardEditorView(note: note, card: edit.card)
        }
    }

    /// SwiftData does not promise an order for a to-many relationship, so
    /// without this the cards reshuffle between launches.
    private var sortedCards: [Card] {
        note.cards.sorted { ($0.leitnerBox, $0.question) < ($1.leitnerBox, $1.question) }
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
