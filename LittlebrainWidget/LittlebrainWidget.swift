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
                // Read here because a widget is its own process: nothing is
                // inherited from the app, and the App Group is where the two
                // of them agree on which language this is.
                .environment(\.locale, ReviewSettings.interfaceLanguage.locale)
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
    /// The option tapped on `card`, when it is a picker that has been
    /// answered and is showing its verdict. See `WidgetChoice`.
    let chosen: String?
}

struct DueCardProvider: TimelineProvider {
    func placeholder(in context: Context) -> DueCardEntry {
        DueCardEntry(
            date: Date(),
            card: WidgetCard(id: UUID(), question: "Apa yang diukur oleh latency?",
                             answer: "Waktu satu paket data sampai ke penerima.",
                             leitnerBox: 2, source: "Dasar jaringan", options: nil),
            remaining: 3, finishedForNow: false, revealed: false, chosen: nil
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

        // A card being shown a verdict stays put, even though answering it is
        // exactly what put it in `answered`. That is the half of a picker
        // that teaches: without it the card would vanish under the tap and
        // never say which option was the right one. It lasts until "Lanjut"
        // clears the marker (`WidgetChoice`, `NextCardIntent`).
        let judged = WidgetChoice.current.flatMap { choice in
            snapshot.cards.first { $0.id == choice.cardID }
        }
        let card = judged ?? pending.first

        return DueCardEntry(
            date: now,
            card: card,
            // What the app still owes, not what fits in the snapshot.
            remaining: max(0, snapshot.dueCount - answered.count),
            // Not finished while a verdict is still on screen: the cards are
            // answered, but the last one has not been read yet.
            finishedForNow: pending.isEmpty && !snapshot.cards.isEmpty && judged == nil,
            // Checked against the card actually on screen, never on its own.
            revealed: card.map { WidgetReveal.isRevealed($0.id) } ?? false,
            chosen: card.flatMap { WidgetChoice.chosenOption(on: $0.id) }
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

    /// True when this card is shown as a picker rather than a flashcard.
    ///
    /// Medium only. A small widget is 155 points square and its question
    /// already leans on `minimumScaleFactor` to fit; three options below it
    /// would leave nothing for the question they are about.
    private func showsPicker(_ card: WidgetCard) -> Bool {
        family == .systemMedium && card.fitsAsPicker
    }

    /// One option, coloured once it has been answered.
    ///
    /// Green on the answer and orange on whatever was taken instead — the
    /// same two colours "Ingat" and "Lupa" carry here, in the notification
    /// and in the app, so a glance means the same thing on every surface.
    /// Never colour alone (15J.3): the symbol beside it says it too.
    private func optionRow(_ option: String, on card: WidgetCard) -> some View {
        let verdict = verdictColour(option, on: card)
        let symbol = verdictSymbol(option, on: card)
        return Button(intent: ChooseOptionIntent(cardID: card.id, option: option)) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 9))
                }
                Text(option)
                    .lineLimit(1)
                    // The bound in `fitsAsPicker` is measured at the default
                    // text size. Someone reading at a larger one gets the
                    // option shrunk rather than cut off, because half an
                    // option cannot be chosen between.
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .font(.caption2)
            .foregroundStyle(verdict ?? Color.primary)
            // Three, not five. The worst a card can be is a two-line
            // question beside four options, and five points of padding
            // pushed the question off; three fits it with room left.
            .padding(.vertical, 3)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(verdict.map { AnyShapeStyle($0.opacity(0.22)) }
                          ?? AnyShapeStyle(.fill.secondary))
            )
        }
        .buttonStyle(.plain)
        .disabled(entry.chosen != nil)
    }

    /// Green on the answer, orange on what was taken instead, nothing on the
    /// rest — and nothing at all until a choice has been made.
    private func verdictColour(_ option: String, on card: WidgetCard) -> Color? {
        guard let chosen = entry.chosen else { return nil }
        if option == card.answer { return .green }
        return option == chosen ? .orange : nil
    }

    /// The symbol beside it. Every option gets one once the card is answered,
    /// including the ones that were neither right nor picked: an empty circle
    /// beside two marked rows reads as "not this one" without needing colour
    /// to say it (15J.3).
    private func verdictSymbol(_ option: String, on card: WidgetCard) -> String? {
        guard let chosen = entry.chosen else { return nil }
        if option == card.answer { return "checkmark.circle.fill" }
        return option == chosen ? "xmark.circle.fill" : "circle"
    }

    /// The picker, and the one line above it that changes once it is answered.
    ///
    /// The verdict and "Lanjut" share a row, and that is a height decision
    /// rather than a taste one: a medium widget leaves about 123 points for
    /// content, three options cost about 72 of them, and a verdict line plus
    /// a button of its own would not fit in what is left. Sharing the row the
    /// question was using costs nothing, and a question that has already been
    /// answered is not what the eye needs any more.
    private func picker(_ card: WidgetCard) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let chosen = entry.chosen {
                let correct = chosen == card.answer
                HStack(spacing: 6) {
                    Label {
                        Text(correct ? "Benar" : "Belum tepat")
                    } icon: {
                        Image(systemName: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(correct ? Color.green : Color.orange)
                    Spacer(minLength: 0)
                    // Plain rather than `.bordered`. A bordered control is
                    // about twice the height of a line of text, and this row
                    // stands in for the question's first line — at that
                    // height it pushed a fourth option off the bottom of the
                    // widget, which is how it was found.
                    Button(intent: NextCardIntent()) {
                        Label("Lanjut", systemImage: "chevron.right")
                            .font(.caption2.weight(.medium))
                            .labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
                }
            } else {
                Text(card.question)
                    .font(.caption)
                    .fontWeight(.medium)
                    .minimumScaleFactor(0.7)
                    // What `fitsAsPicker` budgeted for. Asking for two here
                    // when the budget bought one is what lets the layout
                    // squeeze the question instead of the empty space below
                    // the options.
                    .lineLimit(card.questionLines)
                    // Both of these, and neither is decoration. Without
                    // `fixedSize` the question is handed one line's height
                    // and truncates inside it, with empty space still sitting
                    // under the options it could have wrapped into — measured,
                    // twice, because removing `minimumScaleFactor` instead
                    // does not fix it.
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            ForEach(card.options ?? [], id: \.self) { option in
                optionRow(option, on: card)
            }
        }
    }

    private func question(_ card: WidgetCard) -> some View {
        VStack(alignment: .leading, spacing: showsPicker(card) ? 5 : 8) {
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

            if showsPicker(card) {
                // The question lives inside `picker`, because the row it sits
                // on is the row the verdict takes over once answered.
                picker(card)
                Spacer(minLength: 0)
            } else {
                flashcard(card)
            }
        }
    }

    @ViewBuilder
    private func flashcard(_ card: WidgetCard) -> some View {
        Group {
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
        _ card: WidgetCard, remembered: Bool, label: LocalizedStringKey, symbol: String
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
