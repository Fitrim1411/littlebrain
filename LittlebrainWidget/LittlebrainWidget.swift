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
}

struct DueCardProvider: TimelineProvider {
    func placeholder(in context: Context) -> DueCardEntry {
        DueCardEntry(
            date: Date(),
            card: WidgetCard(id: UUID(), question: "Apa yang diukur oleh latency?",
                             answer: "Waktu satu paket data sampai ke penerima.", leitnerBox: 2),
            remaining: 3, finishedForNow: false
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
        completion(Timeline(entries: [entry()], policy: .never))
    }

    /// The first card nobody has answered yet.
    ///
    /// Answers wait in the App Group queue until the app next opens, so the
    /// snapshot still lists a card the user just finished. Rather than invent
    /// a second piece of state to remember that, this reads the queue that
    /// already holds the answer — one source, and it is the same one the app
    /// will drain (3E).
    private func entry() -> DueCardEntry {
        let snapshot = WidgetStore.read()
        let answered = Set(AnswerQueue.all().map(\.cardID))
        let pending = snapshot.cards.filter { !answered.contains($0.id) }

        return DueCardEntry(
            date: Date(),
            card: pending.first,
            // What the app still owes, not what fits in the snapshot.
            remaining: max(0, snapshot.dueCount - answered.count),
            finishedForNow: pending.isEmpty && !snapshot.cards.isEmpty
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

    private func question(_ card: WidgetCard) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Kotak \(card.leitnerBox)")
                Spacer()
                if entry.remaining > 1 { Text("\(entry.remaining) menunggu") }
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

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                answerButton(card, remembered: true, label: "Ingat", symbol: "checkmark")
                answerButton(card, remembered: false, label: "Lupa", symbol: "arrow.uturn.left")
            }
        }
    }

    /// The answer is never shown here. A widget sits in the open on a home
    /// screen, and a card whose answer is visible before you try to recall it
    /// is not a review — recall is the part that does the work (2).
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
