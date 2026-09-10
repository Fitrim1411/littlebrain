//
//  ScenarioBuilder.swift
//  littlebrain
//

import SwiftData
import Foundation
import OSLog

#if DEBUG
/// One tap per reasoning scenario (8B, 15B.2).
///
/// A demo fails on setup, not on the model. Reaching "twelve cards due and one
/// topic failing" by hand takes minutes of tapping, in front of an audience,
/// and one wrong tap leaves the agent with nothing to reason about — at which
/// point it looks like a random picker and the whole claim collapses.
///
/// Each builder puts the store into the exact state its scenario needs. All of
/// them start from `SeedData`, so what the agent is shown is the same four
/// weeks every time, and a demo can be run twice.
enum ScenarioBuilder {
    enum Scenario: String, CaseIterable, Identifiable {
        case chooseFromBacklog
        case conceptFailure
        case failedThreeTimes
        case bridgeFromMastered
        case shallowUnderstanding

        var id: String { rawValue }

        var title: String {
            switch self {
            case .chooseFromBacklog: return "8B.1 — 12 jatuh tempo, batas 3"
            case .conceptFailure: return "8B.2 — salah 3x setopik"
            case .failedThreeTimes: return "8B.3 — satu kartu gagal 3x"
            case .bridgeFromMastered: return "8B.4 — kartu penghubung"
            case .shallowUnderstanding: return "8B.9 — hafal tapi tak bisa membedakan"
            }
        }

        /// What to look for once it runs. Without this the demo shows a screen
        /// full of cards and no way to tell whether the agent did anything.
        var expectation: String {
            switch self {
            case .chooseFromBacklog:
                return "Agent harus memilih 3 dari 12, dan tidak boleh mengambil ketiganya dari topik \"perangkat\" yang sudah dikuasai."
            case .conceptFailure:
                return "Agent harus menyebut \"jaringan\" sebagai topik bermasalah, dan seluruh kartunya turun ke kotak 1 — termasuk yang belum jatuh tempo."
            case .failedThreeTimes:
                return "Satu kartu memori sudah gagal tiga kali berturut-turut. Lihat apakah agent memprioritaskannya, dan apakah alasannya menyebut kegagalan berulang itu."
            case .bridgeFromMastered:
                return "\"jaringan\" lemah, \"perangkat\" kuat. Yang dicari: agent memakai yang sudah dikuasai sebagai pijakan, bukan sekadar mengirim kartu tersulit."
            case .shallowUnderstanding:
                return "Topik \"fotosintesis\": flashcard selalu benar, pilihan ganda selalu salah. Agent harus melaporkannya dan condong ke pilihan ganda."
            }
        }
    }

    /// Builds the scenario and returns what to expect, so the caller shows the
    /// check alongside the result rather than leaving it to memory.
    @discardableResult
    static func build(_ scenario: Scenario, context: ModelContext) -> String {
        SeedData.install(context: context)

        switch scenario {
        case .chooseFromBacklog:
            makeDue(count: 12, context: context)
        case .conceptFailure:
            makeDue(count: 12, context: context)
            // The concept is failing whether or not those cards are due; that
            // is the whole point of 8B.2, so some are left in higher boxes
            // with dates in the future for the demotion to visibly reach.
            liftTopic("jaringan", toBox: 4, context: context)
        case .failedThreeTimes:
            makeDue(count: 12, context: context)
        case .bridgeFromMastered:
            makeDue(count: 12, context: context)
            liftTopic("perangkat", toBox: 5, context: context)
        case .shallowUnderstanding:
            makeDue(count: 12, context: context)
        }

        try? context.save()
        Invariants.assertInvariants(context: context)
        AppLog.scheduler.notice("Scenario built: \(scenario.rawValue, privacy: .public)")
        return scenario.expectation
    }

    /// Exactly `count` cards due now, the rest parked in the future.
    ///
    /// Spread across boxes and staggered by how long they have waited, because
    /// twelve identical cards give the agent nothing to choose on — and a
    /// choice with nothing to choose on is the demo failing quietly.
    private static func makeDue(count: Int, context: ModelContext) {
        let cards = ((try? context.fetch(FetchDescriptor<Card>())) ?? [])
            .filter { $0.state == .active }
            .sorted { $0.question < $1.question }

        for (index, card) in cards.enumerated() {
            if index < count {
                card.nextReviewAt = Date()
                    .addingTimeInterval(-Double(index + 1) * TimeScale.current.unit)
            } else {
                card.nextReviewAt = LeitnerScheduler.nextReviewDate(forBox: card.leitnerBox)
            }
        }
    }

    /// Puts a topic's cards somewhere a demotion can be seen falling from.
    private static func liftTopic(_ topic: String, toBox box: Int, context: ModelContext) {
        let cards = (try? context.fetch(FetchDescriptor<Card>())) ?? []
        for card in cards where card.note?.topic == topic && card.state == .active {
            card.leitnerBox = box
        }
    }
}
#endif
