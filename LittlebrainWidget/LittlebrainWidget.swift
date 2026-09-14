//
//  LittlebrainWidget.swift
//  LittlebrainWidget
//

import WidgetKit
import SwiftUI
import AppIntents

/// One due card on the home screen, answerable without opening the app (3E).
///
/// The widget reads nothing but the snapshot the main app leaves in the App
/// Group. It never opens the store — extensions do not, and that rule is what
/// keeps a single writer over one database (15D.1).
struct DueCardWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetRefresh.kind, provider: DueCardProvider()) { entry in
            DueCardView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Kartu hari ini")
        .description("Jawab satu kartu tanpa membuka aplikasi.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct DueCardEntry: TimelineEntry {
    let date: Date
    let card: WidgetCard?
    /// Still due after removing what has already been answered here.
    let remaining: Int
    /// True when there were cards but every one has been answered from the
    /// widget and the app has not caught up yet.
    let finishedForNow: Bool
    /// True when the answer to `card` has been asked for. See `WidgetReveal`.
    let revealed: Bool
}

struct DueCardProvider: TimelineProvider {
    func placeholder(in context: Context) -> DueCardEntry {
        DueCardEntry(
            date: Date(),
            card: WidgetCard(id: UUID(), question: "Apa yang diukur oleh latency?",
                             answer: "Waktu satu paket data sampai ke penerima.",
                             leitnerBox: 2, source: "Dasar jaringan"),
            remaining: 3, finishedForNow: false, revealed: false
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (DueCardEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DueCardEntry>) -> Void) {
        // `.never`: nothing here changes on a clock. The card list moves when
        // the app writes a new snapshot or when someone answers, and both call
        // `WidgetRefresh.reload`. A timed refresh would only redraw the same
        // card at a cost in battery.
        //
        // Revealing an answer moves on a tap too, not on a clock: it runs
        // `RevealAnswerIntent`, which reloads exactly like answering does.
        completion(Timeline(entries: [entry()], policy: .never))
    }

    /// The first card nobody has answered yet.
    ///
    /// Answers wait in the App Group queue until the app next opens, so the
    /// snapshot still lists a card the user just finished. Rather than invent
    /// a second piece of state to remember that, this reads the queue that
    /// already holds the answer — one source, and it is the same one the app
    /// will drain (3E).
    private func entry(now: Date = Date()) -> DueCardEntry {
        let snapshot = WidgetStore.read()
        let answered = Set(AnswerQueue.all().map(\.cardID))
        let pending = snapshot.cards.filter { !answered.contains($0.id) }
        let card = pending.first

        return DueCardEntry(
            date: now,
            card: card,
            // What the app still owes, not what fits in the snapshot.
            remaining: max(0, snapshot.dueCount - answered.count),
            finishedForNow: pending.isEmpty && !snapshot.cards.isEmpty,
            // Checked against the card actually on screen, never on its own.
            revealed: card.map { WidgetReveal.isRevealed($0.id) } ?? false
        )
    }
}

struct DueCardView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DueCardEntry

    var body: some View {
        if let card = entry.card {
            question(card)
        } else {
            empty
        }
    }

    /// The answer, once it has been asked for. Same three steps as the
    /// notification: question, answer, then whether you had it (3E).
    private func answerText(_ card: WidgetCard) -> some View {
        Text(card.answer)
            .font(family == .systemSmall ? .caption2 : .subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(family == .systemSmall ? 3 : 4)
            .minimumScaleFactor(0.7)
    }

    /// The step that was missing: asking to see it.
    private func revealButton(_ card: WidgetCard) -> some View {
        Button(intent: RevealAnswerIntent(cardID: card.id)) {
            Label("Lihat jawaban", systemImage: "eye")
                .font(.caption2.weight(.medium))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }

    private func question(_ card: WidgetCard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // In the line that is already there, rather than a line of its
            // own. The other two surfaces put this under the question; a small
            // widget is 155 points tall and the revealed state already leans
            // on `minimumScaleFactor` to fit, so a sixth line would be bought
            // out of the question itself.
            HStack {
                Text("Kotak \(card.leitnerBox)")
                if let source = card.source, !source.isEmpty {
                    Text("· \(source)")
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 4)
                if entry.remaining > 1 {
                    Text("\(entry.remaining) menunggu")
                        .layoutPriority(1)
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            Text(card.question)
                .font(family == .systemSmall ? .caption : .subheadline)
                .fontWeight(.medium)
                // Long questions shrink rather than disappear: a truncated
                // question cannot be answered, which makes the widget useless
                // for exactly the cards that need the most thought.
                .minimumScaleFactor(0.7)
                .lineLimit(family == .systemSmall ? 4 : 3)

            if entry.revealed {
                Divider()
                answerText(card)
            }

            Spacer(minLength: 0)

            // Ingat and Lupa only once the answer is on screen. Before that
            // they are asking about something the widget refuses to show, and
            // that is the whole of what was wrong here.
            if entry.revealed {
                HStack(spacing: 6) {
                    answerButton(card, remembered: true, label: "Ingat", symbol: "checkmark")
                    answerButton(card, remembered: false, label: "Lupa", symbol: "arrow.uturn.left")
                }
            } else {
                revealButton(card)
            }
        }
    }

    /// Reached only once the answer is on screen, so what these record is a
    /// recall the user has already checked.
    ///
    /// They used to be the first thing on the card, which made the widget ask
    /// whether you remembered something it would never tell you: a card
    /// misremembered was filed as remembered and moved up a box, and nothing
    /// ever corrected it.
    ///
    /// The rule that shape came from still holds — an answer is never on the
    /// widget until it is asked for, because a widget sits in the open and an
    /// answer already sitting there turns a review into reading (2). What was
    /// missing was the asking, not the hiding.
    private func answerButton(
        _ card: WidgetCard, remembered: Bool, label: String, symbol: String
    ) -> some View {
        Button(intent: AnswerCardIntent(cardID: card.id, remembered: remembered)) {
            Label(label, systemImage: symbol)
                .font(.caption2.weight(.medium))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(remembered ? .green : .orange)
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: entry.finishedForNow ? "checkmark.circle" : "tray")
                .font(.title3)
                .foregroundStyle(.secondary)
            Text(entry.finishedForNow ? "Sudah semua" : "Belum ada yang jatuh tempo")
                .font(.caption)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

@main
struct LittlebrainWidgetBundle: WidgetBundle {
    var body: some Widget {
        DueCardWidget()
    }
}
