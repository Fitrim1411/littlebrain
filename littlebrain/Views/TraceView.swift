//
//  TraceView.swift
//  littlebrain
//

import SwiftUI
import SwiftData

/// What the agent did, run by run (15H).
///
/// The only screen in the app where the agent is the subject rather than the
/// machinery. Everywhere else you see cards; here you see how many were
/// proposed, how many survived the Verifier, how long it took, and which
/// instructions produced them.
///
/// Deliberately not a transcript. `session.transcript` is large, mostly
/// uninteresting, and carries the user's material — which is never logged or
/// stored twice (16). What is here is the shape of the run.
struct TraceView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.locale) private var locale
    @Query(sort: \AgentTrace.startedAt, order: .reverse) private var traces: [AgentTrace]

    var body: some View {
        List {
            if traces.isEmpty {
                ContentUnavailableView(
                    "Belum ada jejak",
                    systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                    description: Text("Simpan sebuah catatan, dan jejak pemrosesannya muncul di sini.")
                )
            }

            ForEach(traces) { trace in
                Section {
                    row(trace)
                } header: {
                    header(trace)
                }
            }
        }
        .navigationTitle("Jejak agent")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !traces.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Hapus", role: .destructive, action: clearUnpinned)
                }
            }
        }
    }

    // MARK: - One run

    private func header(_ trace: AgentTrace) -> some View {
        HStack {
            Label {
                Text(trace.loop == "capture" ? "Loop 1 · tangkap" : "Loop 2 · jadwal")
            } icon: {
                Image(systemName: trace.loop == "capture" ? "tray.and.arrow.down" : "calendar")
            }
            Spacer()
            Text(trace.startedAt, format: .dateTime.day().month().hour().minute())
        }
        .font(.caption)
    }

    @ViewBuilder
    private func row(_ trace: AgentTrace) -> some View {
        Text(trace.outcome)
            .font(.callout.weight(.medium))

        LabeledContent("Lama") { Text(durationText(trace)) }
        LabeledContent {
            Text(cardCountText(trace))
        } label: {
            Text(trace.loop == "capture" ? "Kartu" : "Kartu jatuh tempo")
        }
        LabeledContent("Instructions", value: trace.instructionsVersion)

        toolRow(trace)

        // Loop 2's whole claim. "3 kartu dipilih" is not evidence of
        // reasoning; the reason for each one is.
        if !trace.reasons.isEmpty {
            DisclosureGroup("Alasan pemilihan") {
                ForEach(Array(trace.reasons.enumerated()), id: \.offset) { index, reason in
                    Text("\(index + 1). \(reason)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }

        Button {
            trace.isPinned.toggle()
            try? context.save()
        } label: {
            Label {
                Text(trace.isPinned ? "Disematkan — aman dari pembersihan" : "Sematkan untuk demo")
            } icon: {
                Image(systemName: trace.isPinned ? "pin.fill" : "pin")
            }
            .font(.footnote)
        }
    }

    /// The decimal separator follows the chosen language too: 2,2 reads as
    /// two point two in Indonesian and as a thousands group in English.
    private func durationText(_ trace: AgentTrace) -> String {
        let seconds = trace.duration.formatted(
            .number.precision(.fractionLength(1)).locale(locale)
        )
        return .inAppLanguage("\(seconds) detik")
    }

    private func cardCountText(_ trace: AgentTrace) -> String {
        trace.loop == "capture"
            ? .inAppLanguage("\(trace.cardsKept) lolos dari \(trace.cardsProposed) diusulkan")
            : .inAppLanguage("\(trace.cardsKept) dipilih dari \(trace.cardsProposed)")
    }

    /// The tool calls in order, or an explicit statement that there were none.
    ///
    /// An empty list is a finding, not a gap: both loops compute in code what
    /// tools used to fetch, because offering them cost loop 1 its cards (54
    /// calls against a budget of 2) and would put the user's own language into
    /// loop 2's prompt (17.5, 17.6). A blank row here would read as missing
    /// data instead of a decision.
    @ViewBuilder
    private func toolRow(_ trace: AgentTrace) -> some View {
        if trace.toolCalls.isEmpty {
            LabeledContent("Tool") {
                Text("tanpa tool — dihitung di kode")
                    .foregroundStyle(.secondary)
            }
        } else {
            LabeledContent("Tool", value: trace.toolCalls.joined(separator: " → "))
        }
    }

    /// Pinned runs survive, because the one worth showing is rarely the last
    /// one you made.
    private func clearUnpinned() {
        for trace in traces where !trace.isPinned {
            context.delete(trace)
        }
        try? context.save()
    }
}
