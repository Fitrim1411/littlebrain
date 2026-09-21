//
//  CardEditorView.swift
//  littlebrain
//

import SwiftUI
import SwiftData
import OSLog

/// Writes a card by hand, in both formats (section 5). One form for new and
/// existing cards: `card` is nil when creating.
struct CardEditorView: View {
    let note: Note
    let card: Card?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var format: CardFormat
    @State private var question: String
    @State private var answer: String
    @State private var explanation: String
    @State private var options: [String]
    @State private var correct: Int

    /// Section 5.2 asks for four choices, so an empty card starts with four.
    init(note: Note, card: Card?) {
        self.note = note
        self.card = card
        let existing = card?.options ?? []
        _format = State(initialValue: card?.format ?? .flashcard)
        _question = State(initialValue: card?.question ?? "")
        _answer = State(initialValue: card?.format == .multipleChoice ? "" : (card?.answer ?? ""))
        _explanation = State(initialValue: card?.explanation ?? "")
        _options = State(initialValue: existing.count >= 3 ? existing : ["", "", "", ""])
        _correct = State(initialValue: existing.firstIndex(of: card?.answer ?? "") ?? 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Format", selection: $format) {
                    Text("Flashcard").tag(CardFormat.flashcard)
                    Text("Pilihan ganda").tag(CardFormat.multipleChoice)
                }
                .pickerStyle(.segmented)

                Section("Pertanyaan") {
                    TextField("Apa yang ditanyakan?", text: $question, axis: .vertical)
                        .lineLimit(1...4)
                }

                if format == .flashcard {
                    Section("Jawaban") {
                        TextField("Jawabannya", text: $answer, axis: .vertical)
                            .lineLimit(1...4)
                    }
                } else {
                    Section {
                        ForEach(options.indices, id: \.self) { index in
                            HStack {
                                Button {
                                    correct = index
                                } label: {
                                    Image(systemName: correct == index ? "checkmark.circle.fill" : "circle")
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(correct == index
                                                    ? Text("Jawaban benar")
                                                    : Text("Tandai jawaban benar"))
                                TextField("Pilihan \(index + 1)", text: $options[index])
                            }
                        }
                    } header: {
                        Text("Pilihan")
                    } footer: {
                        Text("Tandai satu jawaban benar. Pilihan salah sebaiknya diambil dari konsep lain di materi yang sama, bukan dikarang.")
                    }
                }

                Section {
                    TextField("Kenapa jawabannya begitu?", text: $explanation, axis: .vertical)
                        .lineLimit(1...4)
                } header: {
                    Text("Penjelasan")
                } footer: {
                    Text("Ditampilkan setelah kartu dijawab. Boleh dikosongkan.")
                }

                // A greyed-out Simpan with no reason is a dead end.
                if let validationHint {
                    Section {
                        Label(validationHint, systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(card == nil ? Text("Kartu baru") : Text("Edit kartu"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan", action: save).disabled(!isValid)
                }
            }
        }
    }

    // MARK: - Validation

    private var trimmedOptions: [String] {
        options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private var isValid: Bool { validationHint == nil }

    /// Mirrors the debug invariants (15D.7), so a hand-written card can never
    /// break them: unique options mean the answer appears exactly once. Says
    /// what is missing rather than only disabling the button.
    private var validationHint: LocalizedStringKey? {
        guard !question.trimmed.isEmpty else { return "Isi pertanyaannya dulu." }
        switch format {
        case .flashcard:
            return answer.trimmed.isEmpty ? "Isi jawabannya." : nil
        case .multipleChoice:
            let choices = trimmedOptions
            guard choices.count >= 3 else { return "Butuh minimal 3 pilihan." }
            guard choices.allSatisfy({ !$0.isEmpty }) else { return "Semua pilihan harus terisi." }
            guard Set(choices).count == choices.count else { return "Ada dua pilihan yang sama persis." }
            guard choices.indices.contains(correct) else { return "Tandai satu jawaban benar." }
            return nil
        }
    }

    // MARK: - Save

    private func save() {
        let target = card ?? Card(format: format, question: "", answer: "")
        target.format = format
        target.question = question.trimmed
        target.explanation = explanation.trimmed

        switch format {
        case .flashcard:
            target.answer = answer.trimmed
            target.options = []
        case .multipleChoice:
            target.options = trimmedOptions
            target.answer = trimmedOptions[correct]
        }

        if card == nil {
            context.insert(target)
            target.note = note
            target.state = .active
            // Written by hand, not by the model — tracked for 15H.4.
            target.instructionsVersion = "manual"
            target.nextReviewAt = LeitnerScheduler.firstReviewDate()
        }

        do {
            try context.save()
        } catch {
            AppLog.queue.error("Card save failed: \(error.localizedDescription)")
        }
        #if DEBUG
        Invariants.assertInvariants(for: target)
        #endif
        dismiss()
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

#Preview {
    CardEditorView(note: Note(sourceType: .text, rawText: "Contoh"), card: nil)
        .modelContainer(for: [Note.self, Card.self, ReviewLog.self], inMemory: true)
}
