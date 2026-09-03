//
//  DebugPanelView.swift
//  meboost
//

import SwiftUI
import SwiftData
import OSLog

#if DEBUG
/// Debug tools (15B.2). Moves into SettingsView at stage 9; the remaining
/// buttons are added as their stages land.
struct DebugPanelView: View {
    @Environment(\.modelContext) private var context
    @Query private var cards: [Card]
    @State private var lastAction: String?

    /// Same UserDefaults key as TimeScale.current. A plain @State copy goes
    /// stale — NavigationLink builds this view before the row is tapped —
    /// and @AppStorage also redraws the view when the value changes.
    @AppStorage(TimeScale.storageKey) private var scale: TimeScale = .production

    var body: some View {
        List {
            Section("Skala waktu") {
                Picker("Skala", selection: $scale) {
                    ForEach(TimeScale.allCases, id: \.self) { option in
                        Text(option.label).tag(option)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .onChange(of: scale) { _, newValue in
                    AppLog.scheduler.notice("TimeScale set to \(newValue.rawValue, privacy: .public)")
                }
            }

            Section("Interval per box") {
                ForEach(LeitnerScheduler.firstBox...LeitnerScheduler.lastBox, id: \.self) { box in
                    LabeledContent("Box \(box)") {
                        Text(intervalText(forBox: box))
                            .monospacedDigit()
                    }
                }
            }

            Section("Kartu") {
                LabeledContent("Jumlah kartu", value: "\(cards.count)")
                LabeledContent("Jatuh tempo", value: "\(dueCount)")
                Button("Majukan waktu 1 hari", action: advanceOneDay)
                Button("Jatuh tempokan semua sekarang", action: makeAllDue)
                Button("Reset semua ke box 1", action: resetToFirstBox)
                    .foregroundStyle(.red)
            }

            Section {
                Button("Jawab semua jatuh tempo: Ingat") { answerAllDue(.remembered) }
                Button("Jawab semua jatuh tempo: Lupa") { answerAllDue(.forgot) }
            } header: {
                Text("Jawab otomatis")
            } footer: {
                Text("Lewat ReviewService yang sama seperti sesi biasa, jadi box dan ReviewLog-nya sungguhan. Tercatat sebagai jawaban di dalam app.")
            }

            Section("Catatan") {
                Button("Muat catatan contoh", action: loadSamples)
            }

            if let lastAction {
                Section {
                    Text(lastAction)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Debug")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var dueCount: Int {
        cards.filter { LeitnerScheduler.isDue($0.nextReviewAt) }.count
    }

    private func intervalText(forBox box: Int) -> String {
        let days = LeitnerScheduler.days(forBox: box)
        switch scale {
        case .production: return "\(days) hari"
        case .debug: return "\(days) menit"
        }
    }

    /// Pulls every due date one unit closer instead of moving the clock,
    /// which the app cannot do.
    private func advanceOneDay() {
        let unit = TimeScale.current.unit
        for card in cards where card.nextReviewAt != nil {
            card.nextReviewAt = card.nextReviewAt?.addingTimeInterval(-unit)
        }
        finish("Maju 1 hari. \(cards.count) kartu digeser.")
    }

    /// Walking a card from box 1 to box 5 otherwise means waiting 25 minutes
    /// even in debug scale (15I.1).
    private func makeAllDue() {
        let now = Date()
        for card in cards where card.state == .active {
            card.nextReviewAt = now
        }
        finish("\(cards.count) kartu dibuat jatuh tempo sekarang.")
    }

    private func resetToFirstBox() {
        for card in cards {
            card.leitnerBox = LeitnerScheduler.firstBox
            if card.state == .active {
                card.nextReviewAt = LeitnerScheduler.nextReviewDate(forBox: LeitnerScheduler.firstBox)
            }
        }
        finish("\(cards.count) kartu kembali ke box 1.")
    }

    /// Walking six cards from box 1 to box 5 by hand is 24 taps. This goes
    /// through ReviewService like any other surface, so nothing here is a
    /// shortcut around the single answer path (15D.4).
    private func answerAllDue(_ result: ReviewResult) {
        let due = cards.filter { $0.state == .active && LeitnerScheduler.isDue($0.nextReviewAt) }
        for card in due {
            ReviewService.recordAnswer(
                cardID: card.id,
                result: result,
                surface: .inApp,
                isScheduled: true,
                context: context
            )
        }
        let label = result == .remembered ? "Ingat" : "Lupa"
        finish("\(due.count) kartu dijawab \(label).")
    }

    private func loadSamples() {
        let count = SampleNotes.insertForDebug(context: context)
        finish("\(count) catatan contoh dimuat.")
    }

    private func finish(_ message: String) {
        // Explicit, so a debug action lands immediately instead of waiting on
        // autosave — otherwise "kenapa tidak berubah" is the first suspect.
        try? context.save()
        Invariants.assertInvariants(context: context)
        AppLog.scheduler.notice("Debug action: \(message, privacy: .public)")
        lastAction = message
    }
}

#Preview {
    NavigationStack {
        DebugPanelView()
    }
    .modelContainer(for: [Note.self, Card.self, ReviewLog.self], inMemory: true)
}
#endif
