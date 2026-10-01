//
//  ScheduleAgentTests.swift
//  littlebrainTests
//

import Testing
import SwiftData
import Foundation
@testable import littlebrain

/// The guard that stands outside loop 2 (17.3).
///
/// None of these need the model. The model's answer is a list of numbers and
/// labels, and every rule about what may be done with them is decidable here.
@Suite("Rencana ScheduleAgent")
@MainActor
struct ScheduleAgentTests {

    private func card(
        note: UUID = UUID(),
        topic: String = "jaringan",
        box: Int = 1,
        format: CardFormat = .flashcard
    ) -> CardSnapshot {
        CardSnapshot(
            id: UUID(), noteID: note, question: "Apa itu bandwidth?",
            answer: "Jumlah data per satuan waktu", topic: topic,
            leitnerBox: box, nextReviewAt: Date(), format: format
        )
    }

    private func generated(
        _ numbers: [Int],
        struggling: String = "",
        shallow: String = ""
    ) -> GeneratedSchedule {
        GeneratedSchedule(
            choices: numbers.map { GeneratedChoice(number: $0, reason: "Kotak rendah.") },
            strugglingTopic: struggling,
            shallowTopic: shallow
        )
    }

    private func accept(
        _ schedule: GeneratedSchedule,
        _ candidates: [CardSnapshot],
        limit: Int = 3
    ) -> ScheduleAgent.Plan {
        SchedulePlan.accept(
            schedule, candidates: candidates,
            topics: TopicLabels(cards: candidates), limit: limit
        )
    }

    // MARK: - Choosing by number

    @Test func chosenNumbersBecomeTheCardsAtThoseNumbers() {
        let candidates = (0..<5).map { _ in card(note: UUID()) }
        let plan = accept(generated([3, 1]), candidates)

        #expect(plan.cards.map(\.id) == [candidates[2].id, candidates[0].id])
        #expect(plan.reasons.count == plan.cards.count)
    }

    /// The reason numbers were chosen over identifiers. A model that invents
    /// one produces a number out of range, which is nothing — never someone
    /// else's card.
    @Test func numbersOutsideTheListAreDropped() {
        let candidates = (0..<3).map { _ in card(note: UUID()) }
        let plan = accept(generated([0, 4, 99, -1, 2]), candidates)

        #expect(plan.cards.count == 1)
        #expect(plan.cards.first?.id == candidates[1].id)
    }

    @Test func theSameCardChosenTwiceIsSentOnce() {
        let candidates = (0..<3).map { _ in card(note: UUID()) }
        #expect(accept(generated([2, 2, 2]), candidates).cards.count == 1)
    }

    @Test func theLimitIsNeverExceeded() {
        let candidates = (0..<8).map { _ in card(note: UUID()) }
        #expect(accept(generated([1, 2, 3, 4, 5]), candidates, limit: 3).cards.count == 3)
    }

    /// Variety, so a three-card session is not one long question about one
    /// note (schedule.txt, "Balance").
    @Test func noMoreThanTwoCardsComeFromOneNote() {
        let note = UUID()
        let candidates = [
            card(note: note), card(note: note), card(note: note), card(note: UUID())
        ]
        let plan = accept(generated([1, 2, 3, 4]), candidates, limit: 4)

        #expect(plan.cards.count == 3)
        #expect(plan.cards.filter { $0.noteID == note }.count == SchedulePlan.maximumPerNote)
    }

    @Test func everyChosenCardCarriesItsOwnReason() {
        let candidates = (0..<3).map { _ in card(note: UUID()) }
        let schedule = GeneratedSchedule(
            choices: [
                GeneratedChoice(number: 1, reason: "  Belum pernah benar.  "),
                GeneratedChoice(number: 2, reason: "   ")
            ],
            strugglingTopic: "", shallowTopic: ""
        )
        let plan = accept(schedule, candidates)

        // An empty reason is replaced with facts about that card, not with a
        // sentence that says nothing.
        #expect(plan.reasons[0] == "Belum pernah benar.")
        #expect(plan.reasons[1] == SchedulePlan.factual(candidates[1]))
    }

    @Test func anOverlongReasonIsCut() {
        let candidates = [card()]
        let schedule = GeneratedSchedule(
            choices: [GeneratedChoice(number: 1, reason: String(repeating: "a", count: 400))],
            strugglingTopic: "", shallowTopic: ""
        )
        #expect(accept(schedule, candidates).reasons.first?.count == SchedulePlan.maximumReasonLength)
    }

    /// The model repeated one sentence across every card on device. A reason
    /// true of all three is evidence for none.
    @Test func repeatedReasonsAreReplacedWithFactsAboutEachCard() {
        let candidates = [
            card(note: UUID(), topic: "jaringan", box: 2),
            card(note: UUID(), topic: "memori", box: 4)
        ]
        let schedule = GeneratedSchedule(
            choices: [
                GeneratedChoice(number: 1, reason: "Kartu ini penting."),
                GeneratedChoice(number: 2, reason: "kartu ini penting.")
            ],
            strugglingTopic: "", shallowTopic: ""
        )
        let plan = accept(schedule, candidates)

        #expect(plan.reasons[0] == "Kartu ini penting.", "yang pertama dipertahankan")
        #expect(plan.reasons[1] != plan.reasons[0])
        #expect(plan.reasons[1] == SchedulePlan.factual(candidates[1]))
        #expect(plan.reasons[1].contains("memori"))
    }

    @Test func reasonsThatDifferAreLeftAlone() {
        let candidates = [card(note: UUID()), card(note: UUID())]
        let schedule = GeneratedSchedule(
            choices: [
                GeneratedChoice(number: 1, reason: "Belum pernah dijawab benar."),
                GeneratedChoice(number: 2, reason: "Topiknya paling sering lupa.")
            ],
            strugglingTopic: "", shallowTopic: ""
        )
        #expect(accept(schedule, candidates).reasons
            == ["Belum pernah dijawab benar.", "Topiknya paling sering lupa."])
    }

    /// The scaffolding must never reach the user. Measured on device: the
    /// model answered "Card T5 overdue 0d. Box 5, flashcard" for a card in
    /// box 4 — a label they cannot read, beside a number that was wrong.
    @Test func aReasonThatRecitesTheLabelsIsReplacedWithFacts() {
        let candidates = [card(topic: "fotosintesis", box: 4)]
        let schedule = GeneratedSchedule(
            choices: [GeneratedChoice(
                number: 1,
                reason: "Card T5 overdue 0d. Topic T5 forgotten 16 of 20. Box 5, flashcard."
            )],
            strugglingTopic: "", shallowTopic: ""
        )
        let reason = try? #require(accept(schedule, candidates).reasons.first)

        #expect(reason?.contains("T5") == false)
        #expect(reason == SchedulePlan.factual(candidates[0]))
        #expect(reason?.contains("fotosintesis") == true)
    }

    /// A real Indonesian sentence is left alone, including one that happens to
    /// contain those letters inside a word.
    @Test func anOrdinaryReasonIsNotMistakenForScaffolding() {
        let candidates = [card()]
        let schedule = GeneratedSchedule(
            choices: [GeneratedChoice(number: 1, reason: "Topiknya paling sering terlupakan bulan ini.")],
            strugglingTopic: "", shallowTopic: ""
        )
        #expect(accept(schedule, candidates).reasons.first == "Topiknya paling sering terlupakan bulan ini.")
    }

    /// The label has to follow the scale, because the arithmetic does. In
    /// debug mode a unit is a minute, and a note saved an hour ago was being
    /// described as "menunggu 82 hari".
    @Test func theWaitIsNamedInWhateverAUnitCurrentlyIs() {
        let waiting = CardSnapshot(
            id: UUID(), noteID: UUID(), question: "Apa itu bandwidth?",
            answer: "Jumlah data per satuan waktu", topic: "jaringan",
            leitnerBox: 2,
            nextReviewAt: Date().addingTimeInterval(-3 * TimeScale.current.unit),
            format: .flashcard
        )
        // Pinned to Indonesian because this test is about the words: the unit
        // named has to be the unit the arithmetic used.
        let previous = ReviewSettings.interfaceLanguage
        ReviewSettings.interfaceLanguage = .indonesian
        defer { ReviewSettings.interfaceLanguage = previous }
        let reason = SchedulePlan.factual(waiting)

        #expect(reason.contains("menunggu 3 \(TimeScale.current.unitName)"))
        #expect(reason.contains("Kotak 2"))
        #expect(reason.contains("jaringan"))
    }

    // MARK: - Topics as labels

    @Test func labelsAreHandedOutInOrderAndResolveBack() {
        let candidates = [
            card(topic: "jaringan"), card(topic: "jaringan"),
            card(topic: "memori"), card(topic: "")
        ]
        let topics = TopicLabels(cards: candidates)

        #expect(topics.label(for: candidates[0]) == "T1")
        #expect(topics.label(for: candidates[2]) == "T2")
        #expect(topics.label(for: candidates[3]) == "T0")
        #expect(topics.topic(forLabel: "T2") == "memori")
        #expect(topics.topic(forLabel: "t1") == "jaringan")
    }

    /// A label nobody handed out resolves to nothing, so an invented finding
    /// demotes no one. This is the whole point of labelling.
    @Test func aLabelThatWasNeverHandedOutResolvesToNothing() {
        let topics = TopicLabels(cards: [card(topic: "jaringan")])

        #expect(topics.topic(forLabel: "T9") == nil)
        #expect(topics.topic(forLabel: "T0") == nil)
        #expect(topics.topic(forLabel: "jaringan") == nil)
        #expect(topics.topic(forLabel: "") == nil)
    }

    @Test func aStrugglingTopicIsReportedByName() {
        let candidates = [card(topic: "jaringan"), card(note: UUID(), topic: "memori")]
        let plan = accept(generated([1], struggling: "T2", shallow: "T1"), candidates)

        #expect(plan.strugglingTopic == "memori")
        #expect(plan.shallowTopic == "jaringan")
    }

    @Test func anInventedFindingIsIgnored() {
        let candidates = [card(topic: "jaringan")]
        let plan = accept(generated([1], struggling: "T7", shallow: "networking"), candidates)

        #expect(plan.strugglingTopic == nil)
        #expect(plan.shallowTopic == nil)
    }

    // MARK: - Demoting a whole topic (8B.2)

    /// Standard Leitner would move only the card just missed. This is the
    /// difference the agent buys.
    @Test func demotingATopicMovesEveryCardOnIt() throws {
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)

        let networking = Note(sourceType: .text, rawText: "materi", tags: ["jaringan"])
        let memory = Note(sourceType: .text, rawText: "materi", tags: ["memori"])
        context.insert(networking)
        context.insert(memory)

        let onTopic = (3...5).map { box in
            Card(format: .flashcard, state: .active, question: "q\(box)", answer: "a", leitnerBox: box)
        }
        let elsewhere = Card(format: .flashcard, state: .active, question: "lain", answer: "a", leitnerBox: 4)
        for card in onTopic { card.note = networking }
        elsewhere.note = memory
        for card in onTopic + [elsewhere] { context.insert(card) }
        try context.save()

        let moved = ReviewService.demoteTopic("jaringan", context: context)

        #expect(moved == 3)
        #expect(onTopic.allSatisfy { $0.leitnerBox == LeitnerScheduler.firstBox })
        #expect(elsewhere.leitnerBox == 4, "kartu topik lain tidak boleh ikut turun")
    }

    @Test func demotingAnUnknownOrEmptyTopicChangesNothing() throws {
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)

        #expect(ReviewService.demoteTopic("", context: context) == 0)
        #expect(ReviewService.demoteTopic("   ", context: context) == 0)
        #expect(ReviewService.demoteTopic("tidak ada", context: context) == 0)
    }

    // MARK: - The real path (perangkat saja)

    /// The reason the prompt is numbers and labels rather than questions and
    /// topic names, proven rather than argued.
    ///
    /// Every card here is Indonesian. If any of it reached the model, the
    /// request would come back `unsupportedLanguageOrLocale` and the plan
    /// would be the Leitner fallback — which is exactly what 17.5 looked like
    /// from the outside, and exactly what this test would miss if it only
    /// checked that *something* came back. So it checks the reasons: the
    /// fallback writes a fixed sentence, and the model does not.
    @Test func indonesianCardsReachTheModelWithoutTrippingSeventeenFive() async throws {
        #if targetEnvironment(simulator)
        print("Dilewati — loop 2 butuh perangkat sungguhan.")
        #else
        guard FoundationModelsProvider().availability.isReady else {
            print("Dilewati — model tidak tersedia."); return
        }

        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)

        let topics = ["jaringan", "memori", "penyimpanan"]
        let questions = [
            "Apa yang membedakan latency dari bandwidth?",
            "Mengapa isi RAM hilang saat perangkat dimatikan?",
            "Bagaimana router meneruskan paket antar jaringan?",
            "Apa yang terjadi ketika RAM penuh?"
        ]
        for index in 0..<12 {
            let note = Note(
                sourceType: .text,
                rawText: "Materi belajar tentang \(topics[index % topics.count]).",
                tags: [topics[index % topics.count]]
            )
            context.insert(note)
            let card = Card(
                format: index.isMultiple(of: 3) ? .multipleChoice : .flashcard,
                state: .active,
                question: questions[index % questions.count],
                answer: "Jawaban singkat dalam Bahasa Indonesia.",
                explanation: "Penjelasan singkat dalam Bahasa Indonesia.",
                options: index.isMultiple(of: 3)
                    ? ["Jawaban singkat dalam Bahasa Indonesia.", "Pilihan kedua", "Pilihan ketiga"]
                    : [],
                leitnerBox: (index % LeitnerScheduler.lastBox) + 1
            )
            card.note = note
            card.nextReviewAt = Date().addingTimeInterval(-Double(index + 1) * TimeScale.current.unit)
            context.insert(card)
        }
        try context.save()

        let plan = await ScheduleAgent(container: container).run(limit: 3)

        print("Dipilih \(plan.cards.count):")
        for (index, reason) in plan.reasons.enumerated() { print("  \(index + 1). \(reason)") }

        // A limit, not a quota. `run(limit:)` promises at most this many, and
        // one device run returned two from twelve due with nothing dropped by
        // the guard — the model simply chose fewer. Asserting exactly three
        // was asserting something the agent never offered, and it failed on a
        // run where nothing was wrong.
        //
        // Topping the plan up to the limit was the other way out and was not
        // taken: the padded cards would need a reason, the only one available
        // is `fallbackReason`, and the last check in this test reads that
        // reason as "the model refused the prompt". Filling the plan would
        // have blinded the test to the thing it exists for.
        #expect((1...3).contains(plan.cards.count), "kosong, atau melebihi batasnya")
        #expect(
            Set(plan.cards.map(\.id)).count == plan.cards.count,
            "kartu yang sama tidak boleh dikirim dua kali"
        )
        #expect(
            plan.reasons.allSatisfy { $0 != ScheduleAgent.fallbackReason },
            "jatuh ke cadangan — model menolak promptnya, periksa 17.5"
        )
        #endif
    }
}
