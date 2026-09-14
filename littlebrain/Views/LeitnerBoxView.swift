//
//  LeitnerBoxView.swift
//  littlebrain
//

import SwiftUI
import SwiftData

/// The five boxes (3D, section 6), so progress is visible and it is obvious
/// which topics are still stuck in box 1.
struct LeitnerBoxView: View {
    @Query private var cards: [Card]

    var body: some View {
        NavigationStack {
            // Replaces the boxes rather than covering them; as an overlay it
            // printed on top of the five rows.
            Group {
                if active.isEmpty {
                    ContentUnavailableView(
                        "Belum ada kartu",
                        systemImage: "square.stack.3d.up",
                        description: Text("Buat kartu dari salah satu catatanmu dulu.")
                    )
                } else {
                    boxes
                }
            }
            .navigationTitle("Leitner")
        }
    }

    private var boxes: some View {
        List {
            Section {
                ForEach(LeitnerScheduler.firstBox...LeitnerScheduler.lastBox, id: \.self) { box in
                    // A count answers "how far am I", and the next question is
                    // always "with what" — which this screen used to leave to
                    // the user to work out by opening every note in turn.
                    NavigationLink {
                        LeitnerBoxDetail(box: box)
                    } label: {
                        row(for: box)
                    }
                }
            } footer: {
                Text("Kartu naik satu kotak setiap kamu mengingatnya, dan kembali ke kotak 1 kalau lupa. Kartu tidak pernah dibuang.")
            }

            // 3D asks this screen to show which topics are still stuck, not
            // just how many cards sit in each box.
            if !stuckInFirstBox.isEmpty {
                Section {
                    ForEach(stuckInFirstBox, id: \.title) { entry in
                        LabeledContent(entry.title, value: "\(entry.count) kartu")
                    }
                } header: {
                    Text("Masih di kotak 1")
                } footer: {
                    Text("Yang bertahan di sini adalah yang paling perlu kamu ulang.")
                }
            }
        }
    }

    /// Grouped by note, most stuck first.
    private var stuckInFirstBox: [(title: String, count: Int)] {
        let grouped = Dictionary(grouping: active.filter { $0.leitnerBox == LeitnerScheduler.firstBox }) {
            $0.note?.displayTitle ?? "Tanpa catatan"
        }
        return grouped
            .map { (title: $0.key, count: $0.value.count) }
            .sorted { $0.count == $1.count ? $0.title < $1.title : $0.count > $1.count }
    }

    private func row(for box: Int) -> some View {
        let count = count(inBox: box)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Kotak \(box)")
                    .font(.headline)
                Spacer()
                Text("\(count) kartu")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            ProgressView(value: Double(count), total: Double(largestBox))
                .tint(count == 0 ? .secondary : .accentColor)
            Text("Muncul lagi setelah \(intervalText(forBox: box))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var active: [Card] {
        cards.filter { $0.state == .active }
    }

    private func count(inBox box: Int) -> Int {
        active.filter { $0.leitnerBox == box }.count
    }

    /// Bars are relative to the fullest box, otherwise a handful of cards
    /// renders as five near-empty lines.
    private var largestBox: Int {
        max(1, (LeitnerScheduler.firstBox...LeitnerScheduler.lastBox).map(count(inBox:)).max() ?? 1)
    }

    private func intervalText(forBox box: Int) -> String {
        let days = LeitnerScheduler.days(forBox: box)
        return "\(days) \(TimeScale.current.unitName)"
    }
}

/// One box opened up: the cards inside it, grouped by the note they came from.
///
/// Also the only place in the app that shows a card without reviewing it.
/// `NoteDetailView` shows a note's cards, and review shows what is due; a
/// question like "what is still sitting in box 1" cut across both and had no
/// screen. Tapping a card opens the same editor the note screen uses, so a bad
/// card can be fixed from where it was noticed.
private struct LeitnerBoxDetail: View {
    let box: Int
    @Query private var cards: [Card]
    @State private var editor: CardEdit?

    var body: some View {
        Group {
            if groups.isEmpty {
                ContentUnavailableView(
                    "Kotak \(box) masih kosong",
                    systemImage: "tray",
                    description: Text(emptyExplanation)
                )
            } else {
                list
            }
        }
        .navigationTitle("Kotak \(box)")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editor) { edit in
            if let card = edit.card, let note = card.note {
                CardEditorView(note: note, card: card)
            }
        }
    }

    private var list: some View {
        List {
            ForEach(groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.cards) { card in
                        // A card whose note is gone cannot be edited — the
                        // editor writes through the note. `CardRepair` clears
                        // these at launch, so this is the window between one
                        // being made and the next launch, not a normal state.
                        if card.note == nil {
                            BoxCardRow(card: card)
                        } else {
                            Button {
                                editor = CardEdit(card: card)
                            } label: {
                                BoxCardRow(card: card)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    /// Grouped by note, the note with the most cards in this box first —
    /// which in box 1 is the topic that keeps being forgotten.
    private var groups: [(title: String, cards: [Card])] {
        let inBox = cards.filter { $0.state == .active && $0.leitnerBox == box }
        return Dictionary(grouping: inBox) { $0.note?.displayTitle ?? "Tanpa catatan" }
            .map { (title: $0.key, cards: $0.value.sorted { $0.question < $1.question }) }
            .sorted {
                $0.cards.count == $1.cards.count
                    ? $0.title < $1.title
                    : $0.cards.count > $1.cards.count
            }
    }

    /// Empty means two different things, and telling someone "no cards here"
    /// without saying which is a dead end (20).
    private var emptyExplanation: String {
        box == LeitnerScheduler.firstBox
            ? "Kartu baru selalu masuk ke kotak 1, jadi kotak ini kosong berarti belum ada kartu sama sekali. Buat dulu dari salah satu catatanmu."
            : "Kartu pindah ke sini setelah kamu mengingatnya \(box - 1) kali berturut-turut. Yang lupa kembali ke kotak 1."
    }
}

/// A card as this screen needs it: the question, what it answers, and when it
/// comes back. The box is the screen's title, so the row does not repeat it —
/// which is the one difference from the row on the note screen.
private struct BoxCardRow: View {
    let card: Card

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(card.question)
                .lineLimit(3)
            Text(card.answer)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Label(detail, systemImage: icon)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var icon: String {
        card.format == .flashcard ? "rectangle.on.rectangle" : "list.bullet"
    }

    private var detail: String {
        let format = card.format == .flashcard
            ? "Flashcard"
            : "Pilihan ganda · \(card.options.count) opsi"
        return "\(format) · \(due)"
    }

    private var due: String {
        guard let next = card.nextReviewAt else { return "belum pernah direview" }
        guard !LeitnerScheduler.isDue(next) else { return "siap direview" }
        // Pinned to Indonesian, same reason as the notes list: the rest of the
        // UI is hardcoded Indonesian and the device locale must not turn this
        // into "in 3 days".
        return "muncul \(next.formatted(.relative(presentation: .named).locale(Locale(identifier: "id_ID"))))"
    }
}

#Preview {
    LeitnerBoxView()
        .modelContainer(for: [Note.self, Card.self, ReviewLog.self], inMemory: true)
}
