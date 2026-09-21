//
//  ReviewView.swift
//  littlebrain
//

import SwiftUI
import SwiftData

/// A full review session inside the app (4.3).
struct ReviewView: View {
    /// Held in @State, not a plain `let`: the parent recomputes its due list
    /// on every answer, and a plain property would hand this view a shorter
    /// array mid-session — cards would be skipped and the session would end
    /// early. @State keeps the list the session started with.
    @State private var cards: [Card]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    /// Free practice answers any card, due or not, and never moves a box
    /// (3F.4). It is still logged — the agent needs the pattern.
    private let isScheduled: Bool

    init(cards: [Card], isScheduled: Bool = true) {
        _cards = State(initialValue: cards)
        _options = State(initialValue: cards.first?.options.shuffled() ?? [])
        self.isScheduled = isScheduled
    }

    @State private var index = 0
    @State private var revealed = false
    @State private var chosen: String?
    /// Shuffled per card. Both sample cards happen to keep the right answer
    /// first, and the agent will have its own habits — position must never
    /// be a clue.
    @State private var options: [String] = []
    @State private var remembered = 0
    @State private var forgot = 0
    @State private var canOfferReminders = false

    var body: some View {
        NavigationStack {
            Group {
                if index < cards.count {
                    question(cards[index])
                } else {
                    finished
                }
            }
            .navigationTitle(index < cards.count
                             ? Text("Kartu \(index + 1) dari \(cards.count)")
                             : Text("Selesai"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // Stopping early costs nothing: no streak, no penalty (16).
                    Button("Tutup") { dismiss() }
                }
                if index < cards.count {
                    ToolbarItem(placement: .primaryAction) {
                        stuckMenu(for: cards[index])
                    }
                }
            }
        }
    }

    // MARK: - Question

    private func question(_ card: Card) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Question and caption are one block, spaced tighter than the
                // 24 that separates the parts of this screen — the caption
                // belongs to the question, not beside it.
                VStack(alignment: .leading, spacing: 6) {
                    Text(card.question)
                        .font(.title3.weight(.semibold))

                    // Every card points back at where it came from (16), and
                    // it sits under the question rather than over it: this is
                    // a caption on the question, and putting it first made it
                    // read like a heading the question belonged to.
                    if let source = card.note?.materialLabel {
                        Label("Materi: \(source)", systemImage: "note.text")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

                switch displayFormat(of: card) {
                case .flashcard:
                    flashcard(card)
                case .multipleChoice:
                    multipleChoice(card)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
    }

    /// A multiple choice card with nothing to choose from cannot be answered,
    /// and a screen with no way forward is a dead end (16). Until the Verifier
    /// lands at stage 14, fall back to the flashcard flow.
    private func displayFormat(of card: Card) -> CardFormat {
        card.format == .multipleChoice && card.options.count < 2 ? .flashcard : card.format
    }

    @ViewBuilder
    private func flashcard(_ card: Card) -> some View {
        if revealed {
            VStack(alignment: .leading, spacing: 16) {
                Text(card.answer)
                    .font(.body)
                if !card.explanation.isEmpty {
                    Text(card.explanation)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Text("Tadi kamu ingat jawabannya?")
                .font(.callout)
                .foregroundStyle(.secondary)

            // The widget's colours and the widget's symbols. These two words
            // were blue and grey here and green and orange everywhere else,
            // which made the same judgement look like a different one
            // depending on where the card happened to turn up.
            //
            // `.borderedProminent` stays. The widget and the notification use
            // `.bordered` because two words in a corner of a home screen are
            // not the main thing there — on a full review screen they are the
            // only thing being asked, and a faint button is the wrong weight
            // for it. Same colours, same symbols, weight to suit the surface.
            // Ingat on the left, the side the widget and the notification
            // both put it on. This screen had it on the right, so the same
            // judgement was a different thumb movement depending on where the
            // card turned up — and the cost of getting that wrong is not
            // cosmetic: a mis-tap files a card you knew as one you forgot and
            // drops it to box one.
            HStack(spacing: 12) {
                Button {
                    answer(card, .remembered)
                    advance()
                } label: {
                    Label("Ingat", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)

                Button {
                    answer(card, .forgot)
                    advance()
                } label: {
                    Label("Lupa", systemImage: "arrow.uturn.left")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }
            .controlSize(.large)
        } else {
            Button("Lihat jawaban") { revealed = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func multipleChoice(_ card: Card) -> some View {
        VStack(spacing: 10) {
            ForEach(options, id: \.self) { option in
                let verdict = verdictTint(for: option, on: card)
                Button {
                    choose(option, on: card)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: marker(for: option, on: card))
                            .foregroundStyle(verdict ?? Color.accentColor)
                        // `.frame(alignment:)` places the block; the lines
                        // inside it still follow the button style, and the
                        // built-in ones centre them. A wrapped option came
                        // out with its second line floating in the middle.
                        Text(option)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .buttonStyle(OptionButtonStyle(verdict: verdict))
                .disabled(chosen != nil)
            }
        }

        if let chosen {
            let correct = chosen == card.answer
            VStack(alignment: .leading, spacing: 12) {
                // Icon and words, never colour alone (15J.3).
                Label {
                    Text(correct ? "Benar" : "Belum tepat")
                } icon: {
                    Image(systemName: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                }
                .font(.headline)
                .foregroundStyle(correct ? Color.green : Color.orange)

                if !correct {
                    Text("Jawabannya: \(card.answer)")
                }
                if !card.explanation.isEmpty {
                    Text(card.explanation)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                (isScheduled
                 ? Text("Kartu ini sekarang di kotak \(card.leitnerBox).")
                 : Text("Latihan bebas, jadwalnya tidak bergeser."))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Button("Lanjut", action: advance)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
            }
            .padding(.top, 8)
        }
    }

    /// The colour that goes with `marker`, or nothing until a choice is made.
    ///
    /// Green for the answer and orange for the option taken over it — the same
    /// two colours the widget and the notification give "Ingat" and "Lupa", so
    /// a glance means the same thing wherever the card turned up.
    ///
    /// `NotificationViewController.makeButton` says options carry no verdict
    /// and so take no colour, and that holds right up until one is tapped.
    /// After that the options are the verdict: one of them is the answer and
    /// one of them was chosen instead. Nothing is spent colouring those.
    ///
    /// Never colour alone (15J.3). The symbol says it, the word under it says
    /// it again, and this is the third telling rather than the only one.
    private func verdictTint(for option: String, on card: Card) -> Color? {
        guard let chosen else { return nil }
        if option == card.answer { return .green }
        return option == chosen ? .orange : nil
    }

    /// Marks the correct option and the one the user picked, so the feedback
    /// reads without relying on colour.
    private func marker(for option: String, on card: Card) -> String {
        guard let chosen else { return "circle" }
        if option == card.answer { return "checkmark.circle.fill" }
        return option == chosen ? "xmark.circle.fill" : "circle"
    }

    /// A card answered wrong five times running becomes something the user
    /// dreads seeing. Every one of these is a way out (15E.5).
    private func stuckMenu(for card: Card) -> some View {
        Menu {
            Button("Tunda kartu ini seminggu", systemImage: "clock") {
                ReviewService.snooze(card, context: context)
                advance()
            }
            Button("Belum siap belajar topik ini", systemImage: "tray.and.arrow.down") {
                ReviewService.snoozeTopic(of: card, context: context)
                advance()
            }
            Button("Kartu ini kurang bagus", systemImage: "hand.thumbsdown", role: .destructive) {
                ReviewService.reject(card, context: context)
                advance()
            }
        } label: {
            Label("Opsi kartu", systemImage: "ellipsis.circle")
        }
    }

    // MARK: - Finished

    private var finished: some View {
        ContentUnavailableView {
            Label("Sesi selesai", systemImage: "checkmark.circle")
        } description: {
            Text(summary)
        } actions: {
            // The first moment a reminder actually means something: the user
            // has just seen what they would be reminded of.
            if canOfferReminders {
                Button("Nyalakan pengingat") {
                    Task {
                        let granted = await NotificationService.requestAuthorization()
                        canOfferReminders = false
                        // Permission is not a schedule. Every answer in this
                        // session already asked for a reschedule, but each one
                        // returned early on a permission that did not exist
                        // yet — and nothing asks again until the app next
                        // comes forward. Without this, the user who just
                        // switched reminders on gets none today.
                        guard granted else { return }
                        let all = (try? context.fetch(FetchDescriptor<Card>())) ?? []
                        await NotificationService.reschedule(for: all)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            Button("Tutup") { dismiss() }
        }
        .task {
            canOfferReminders = await NotificationService.authorizationStatus() == .notDetermined
        }
    }

    private var summary: LocalizedStringKey {
        guard remembered + forgot > 0 else { return "Tidak ada kartu yang dijawab." }
        guard forgot > 0 else { return "\(remembered) kartu diingat. Semuanya naik satu kotak." }
        return "\(remembered) diingat, \(forgot) lupa. Yang lupa kembali ke kotak 1 dan muncul lagi besok."
    }

    // MARK: - Answering

    private func choose(_ option: String, on card: Card) {
        chosen = option
        answer(card, option == card.answer ? .remembered : .forgot)
    }

    /// The counters move first so the screen updates before storage is
    /// touched (15E.3).
    private func answer(_ card: Card, _ result: ReviewResult) {
        switch result {
        case .remembered: remembered += 1
        case .forgot: forgot += 1
        }
        ReviewService.recordAnswer(
            cardID: card.id,
            result: result,
            surface: .inApp,
            isScheduled: isScheduled,
            context: context
        )
    }

    private func advance() {
        revealed = false
        chosen = nil
        index += 1
        options = index < cards.count ? cards[index].options.shuffled() : []
    }
}

/// One multiple choice option, shaped the way the notification shapes it.
///
/// `.bordered` is a capsule on iOS 26. A capsule is a fine shape around one
/// short phrase and a bad one around five lines: the radius grows with the
/// height, so an option that wraps turns into a lozenge whose curve closes
/// in on the text it is holding. The notification has never had that
/// problem, because UIKit's `.bordered()` is a rounded rectangle with a
/// fixed corner — the same text, side by side, reads calmly there and
/// badly here.
///
/// So the corner is fixed here too, and the rest is taken from
/// `NotificationViewController.makeButton`: the same 10 by 12 insets, the
/// same untinted label. Blue was never a decision — it is what a bordered
/// button does to its title — and a whole option set in accent colour is a
/// wall of blue to read past.
private struct OptionButtonStyle: ButtonStyle {
    /// Green for the answer, orange for the option chosen over it, nothing
    /// before a choice. The fill takes it faintly while the symbol takes it
    /// fully — the notification's split, for the reason the notification
    /// gives: a whole sentence in accent colour is a wall to read past, and
    /// these options run to five lines.
    var verdict: Color?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
            .frame(minHeight: 44, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(verdict?.opacity(0.2) ?? Color(.secondarySystemFill))
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
