//
//  AgentTrace.swift
//  littlebrain
//

import Foundation
import SwiftData

/// What the agent did, in summary (15H.2).
///
/// Deliberately not the transcript. `session.transcript` is large, mostly
/// uninteresting, and contains the material itself — which must never be
/// logged or stored twice (16). What matters for the demo and for diagnosis is
/// the shape of the run: which tools were called, in what order, how long it
/// took, and what came out.
///
/// Defaults for CloudKit, as on `Note` (15J.5).
@Model
final class AgentTrace {
    var id: UUID = UUID()
    var noteID: UUID = UUID()
    var startedAt: Date = Date()
    /// Seconds. Stored rather than computed so a trace stays true after the
    /// fact.
    var duration: Double = 0
    /// "capture" or "schedule".
    var loop: String = "capture"
    /// Tool names in call order, e.g. ["extractContent", "findRelated"].
    var toolCalls: [String] = []
    var cardsProposed: Int = 0
    var cardsKept: Int = 0
    /// Which instructions produced this (15H.4).
    var instructionsVersion: String = ""
    /// One line, in the app's own words. Never model output verbatim.
    var outcome: String = ""
    /// Loop 2 only: why each chosen card was chosen, in send order.
    ///
    /// The one place model text is stored rather than summarised, and it earns
    /// that: "3 kartu dipilih" is not evidence of reasoning, and the reason is
    /// the whole claim loop 2 makes. Trimmed and capped by `SchedulePlan`
    /// before it arrives, never shown in a notification.
    var reasons: [String] = []
    /// Marked traces survive the 50-entry cap, for the demo.
    var isPinned: Bool = false

    init(
        id: UUID = UUID(),
        noteID: UUID,
        startedAt: Date = Date(),
        duration: Double = 0,
        loop: String = "capture",
        toolCalls: [String] = [],
        cardsProposed: Int = 0,
        cardsKept: Int = 0,
        instructionsVersion: String = "",
        outcome: String = "",
        reasons: [String] = [],
        isPinned: Bool = false
    ) {
        self.id = id
        self.noteID = noteID
        self.startedAt = startedAt
        self.duration = duration
        self.loop = loop
        self.toolCalls = toolCalls
        self.cardsProposed = cardsProposed
        self.cardsKept = cardsKept
        self.instructionsVersion = instructionsVersion
        self.outcome = outcome
        self.reasons = reasons
        self.isPinned = isPinned
    }

    /// How many cards the Verifier threw away — the number that says most
    /// about instruction quality (15C).
    var cardsRejected: Int { max(0, cardsProposed - cardsKept) }
}

@MainActor
enum AgentTraceStore {
    /// Keeps storage bounded without losing anything deliberately marked.
    static let limit = 50

    static func record(_ trace: AgentTrace, context: ModelContext) {
        context.insert(trace)
        prune(context: context)
        try? context.save()
    }

    private static func prune(context: ModelContext) {
        let descriptor = FetchDescriptor<AgentTrace>(
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)]
        )
        guard let traces = try? context.fetch(descriptor) else { return }
        let disposable = traces.filter { !$0.isPinned }
        guard disposable.count > limit else { return }
        for trace in disposable.dropFirst(limit) { context.delete(trace) }
    }
}
