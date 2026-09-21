//
//  NewNoteView.swift
//  littlebrain
//

import SwiftUI
import SwiftData
import OSLog

/// Writing material in by hand, for when there is nothing to share from.
///
/// The way in has always been the share sheet (3.1), which assumes the material
/// is already on the phone and already selectable. Four rows of the fallback
/// table in PROJECTC3 assume the opposite and every one of them ends in "user
/// paste teks manual" — OCR that came back unreadable, a language the model
/// cannot take, a dictation heard wrong, a Verifier that kept nothing. Until
/// now the only way to paste manually was to leave the app, put the text in
/// another one, and share it back (20).
///
/// Nothing about card generation is different here. The note is inserted and
/// handed to `CaptureCoordinator`, which is the same call `HomeView` makes for
/// a note that arrived from the share queue — so the material meets the same
/// agent, the same `Verifier`, and the same `FormatBalancer` that decides how
/// many of its cards become multiple choice.
struct NewNoteView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    /// Shown in place rather than as an alert: the text is still on screen and
    /// still the user's to save again (20).
    @State private var failure: LocalizedStringKey?
    @FocusState private var isTyping: Bool

    var body: some View {
        Form {
            Section {
                TextField("Tempel atau tulis materinya", text: $text, axis: .vertical)
                    .lineLimit(8...30)
                    .focused($isTyping)
            } footer: {
                Text("Kartunya dibuat otomatis begitu disimpan — flashcard dan pilihan ganda, lewat jalur yang sama seperti materi yang kamu bagikan dari app lain.")
            }

            if let failure {
                Section {
                    Text(failure)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Catatan baru")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Simpan", action: save)
                    .disabled(material.isEmpty)
            }
        }
        // The keyboard comes up on its own: this screen has one field and
        // exists only to be typed in.
        .task { isTyping = true }
    }

    private var material: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Insert, save, then start generation — in that order, because the
    /// coordinator looks the note up by id in a context of its own.
    ///
    /// Saved first and generated after, never the other way round: the note is
    /// on the list within the second it takes to tap Simpan, and the cards
    /// arrive under it while the user is already looking at something else.
    /// Holding the screen until the model finishes would be thirty seconds of
    /// spinner for work nobody asked to wait for (15E.1).
    private func save() {
        let note = Note(sourceType: .typed, rawText: material)
        context.insert(note)
        do {
            try context.save()
        } catch {
            // Taken back out for the reason `CaptureImporter` does the same: a
            // note left inserted rides along on whatever saves next.
            context.delete(note)
            failure = "Catatannya belum tersimpan. Coba tap Simpan sekali lagi."
            AppLog.queue.error("Manual note save failed: \(error.localizedDescription)")
            return
        }
        // Length, never content (16).
        AppLog.queue.notice("Manual note saved, chars=\(material.count)")
        CaptureCoordinator.shared.process(noteID: note.id, container: context.container)
        dismiss()
    }
}

#Preview {
    NavigationStack {
        NewNoteView()
    }
    .modelContainer(for: [Note.self, Card.self, ReviewLog.self], inMemory: true)
}
