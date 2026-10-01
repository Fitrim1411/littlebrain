//
//  EvalRunnerTests.swift
//  littlebrainTests
//

import Testing
import SwiftData
import Foundation
@testable import littlebrain

/// Stage 14: measuring card quality rather than guessing at it (15C).
///
/// This is not a pass/fail suite. It runs the ten cases from `EvalDataset.json`
/// through the real capture path and prints what came out, so a change to
/// `capture.txt` can be compared against the run before it. Scoring is by the
/// rubric in 15C.2, by a person.
///
/// Only the shape is asserted — the parts that are decidable in code. Whether
/// a card is *good* is exactly the judgement this exists to inform.
@Suite("Evaluasi kartu")
struct EvalRunnerTests {

    struct Dataset: Decodable {
        let cases: [Case]
        struct Case: Decodable {
            let id: String
            let tests: String
            let expect: String
            let text: String
        }
    }

    private func loadDataset() throws -> Dataset {
        let url = try #require(
            Bundle(for: BundleMarker.self).url(forResource: "EvalDataset", withExtension: "json"),
            "EvalDataset.json tidak ikut ke bundle tes"
        )
        return try JSONDecoder().decode(Dataset.self, from: Data(contentsOf: url))
    }

    /// The dataset is a deliverable in its own right: 15C.1 names the ten
    /// kinds of material that have to be covered, and a gap here means a whole
    /// class of failure goes unmeasured.
    @Test func theDatasetCoversEveryCaseTheSpecAsksFor() throws {
        let dataset = try loadDataset()
        #expect(dataset.cases.count >= 10)

        let ids = Set(dataset.cases.map(\.id))
        for required in [
            "1-indonesia-teknis", "2-inggris-teknis", "3-panjang",
            "4-sangat-pendek", "4b-satu-kata", "4c-kosong",
            "5-definisi", "6-konseptual", "7-sekali-pakai",
            "8-duplikat", "9-ocr-rusak", "10-campuran",
            // Added after a user shared real material and the app returned
            // nothing: a note defining UUID died on the echo rule, because a
            // question whose subject is one word scores a full repeat the
            // moment the answer names it — which every correct definition
            // does. Twelve cases had been measured for weeks and not one of
            // them asked "Apa itu X?", the most ordinary question there is
            // about the most ordinary material anyone shares.
            "11-istilah"
        ] {
            #expect(ids.contains(required), "Kasus \(required) hilang dari dataset")
        }

        for testCase in dataset.cases {
            #expect(!testCase.tests.isEmpty, "\(testCase.id) tidak menjelaskan apa yang diuji")
            #expect(!testCase.expect.isEmpty, "\(testCase.id) tidak menyebut hasil yang diharapkan")
        }
    }

    /// The cases that need no model at all: chunking and language routing run
    /// before it, and they must survive every one of these inputs.
    @Test func everyCaseSurvivesThePreModelPath() throws {
        let dataset = try loadDataset()
        for testCase in dataset.cases {
            let language = LanguageDetector.language(of: testCase.text)
            let chunks = TextChunker.chunks(of: testCase.text)

            if testCase.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                #expect(chunks.isEmpty, "\(testCase.id): teks kosong harus menghasilkan nol potongan")
            } else {
                #expect(!chunks.isEmpty, "\(testCase.id): materi tidak menghasilkan potongan apa pun")
                #expect(chunks.count <= TextChunker.maximumChunks)
            }
            #expect(language.languageCode != nil, "\(testCase.id): bahasa tidak terdeteksi")
        }
    }

    /// Runs the real path and prints the result for scoring. Needs the model,
    /// so it skips where there is none — the simulator reports itself ready
    /// and then fails every request.
    @Test @MainActor func runTheDatasetAndReportWhatCameOut() async throws {
        #if targetEnvironment(simulator)
        print("Dilewati — evaluasi butuh perangkat sungguhan.")
        return
        #else
        let dataset = try loadDataset()
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)

        var produced: [Card] = []
        var emptyCases = 0
        // The user asked for both formats on a note. This is the number that
        // says whether they got them, and it is the only way to find out —
        // `FormatBalancer` builds choices out of a note's own cards, so how
        // often it can is a property of the cards the model happened to write.
        var mixedCases = 0
        var choiceCases = 0
        var thrownAway: [Verifier.Discarded] = []

        print("\n=== EVALUASI \(dataset.cases.count) KASUS ===")
        print("instructions: \(AgentInstructions.version(of: "capture"))\n")

        for testCase in dataset.cases {
            let note = Note(sourceType: .text, rawText: testCase.text, summary: testCase.id)
            context.insert(note)
            try context.save()

            let clock = ContinuousClock()
            let started = clock.now
            Verifier.resetDiscarded()
            let outcome = await CaptureAgent(container: container).run(noteID: note.id)
            let elapsed = clock.now - started
            let rejected = Verifier.discarded
            thrownAway.append(contentsOf: rejected)

            print("--- \(testCase.id) [\(testCase.tests)]")
            print("    harapan : \(testCase.expect)")
            print("    hasil   : \(outcome.message)  (\(elapsed))")
            // Read back through a fresh context. The agent saves through its
            // own, and this one never sees those writes: the first run printed
            // "no cards" for a note that had just saved four, which is the one
            // thing this test exists to show.
            let cards = try savedCards(of: note.id, in: container)
            for card in cards {
                print("      [\(card.format)] \(card.question)")
                print("        -> \(card.answer)")
                if !card.options.isEmpty { print("        opsi: \(card.options)") }
            }
            if cards.isEmpty { print("      (tidak ada kartu)") }
            // The half that has never been visible. A count of rejections says
            // a rule fired; only the card says whether it should have.
            //
            // Trustworthy only when this test runs alone — `Verifier.discarded`
            // is one collector for the process, and a parallel suite writes
            // into it too. The counts above are unaffected; they are read back
            // from the store.
            for card in rejected {
                print("      DIBUANG [\(card.reason.rawValue)] \(card.question)")
                print("        -> \(card.answer)")
            }
            let hasChoice = cards.contains { $0.format == .multipleChoice }
            let hasFlashcard = cards.contains { $0.format == .flashcard }
            if hasChoice { choiceCases += 1 }
            if hasChoice && hasFlashcard { mixedCases += 1 }
            produced.append(contentsOf: cards)
            if cards.isEmpty { emptyCases += 1 }
        }

        report(
            produced, emptyCases: emptyCases, total: dataset.cases.count,
            mixedCases: mixedCases, choiceCases: choiceCases
        )
        reportDiscarded(thrownAway)
        #endif
    }

    /// The half of 15C.4 that a machine can decide.
    ///
    /// Rubric averages cannot carry this on their own: five runs of identical
    /// code scored 9,00 to 11,08, a spread of two points against a threshold
    /// about one point away. Anything smaller than that spread is invisible,
    /// and two experiments were read as a win and then a loss inside it.
    ///
    /// These four counts do not move with the model's mood. They are
    /// properties of the cards that survived, so a regression shows up as a
    /// number that stopped being zero rather than as an average that drifted.
    @MainActor
    /// Whether a question asks for a reason or a mechanism rather than a label.
    ///
    /// The rubric scores depth by hand (15C.2), and a hand-scored average
    /// drowns in the 2.08 point run-to-run noise that 15C.4 was written
    /// about. The question's own stem does not drown: it is counted, not
    /// judged, so a change to the schema guide can be compared between runs
    /// the way the ya/tidak count already is.
    ///
    /// **Not a rule, and deliberately not in `Verifier`.** A surface question
    /// can be an excellent card — "Berapa lama satu context switch?" is worth
    /// remembering — so nothing rejects on this. It is an instrument, and it
    /// lives with the other instruments.
    private func asksForReasoning(_ question: String) -> Bool {
        let words = question.lowercased()
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
        let phrase = words.joined(separator: " ")

        if words.contains(where: ["mengapa", "kenapa", "bagaimana", "why"].contains) {
            return true
        }
        // Indonesian asks for a cause with a noun far more often than with
        // "mengapa", and the first version of this counter missed all of it.
        // Found on the card the user was looking at while complaining that
        // her questions had no weight: "Apa yang menyebabkan kecepatan
        // internet Wi-Fi 2.4 GHz lebih rendah?" asks for a cause and was
        // being counted as a surface question, which would have read as the
        // schema guide having failed when it had not.
        if causalPhrases.contains(where: phrase.contains) { return true }
        // "How" alone is a mechanism; "how many" and "how long" are surface
        // facts wearing a reasoning stem.
        guard let how = words.firstIndex(of: "how") else { return false }
        let next = words.count > how + 1 ? words[how + 1] : ""
        return !["many", "much", "long", "often"].contains(next)
    }

    /// The instrument gets a test because it was wrong once, silently, in the
    /// direction that flatters the change it measures.
    ///
    /// It runs in the simulator — no model needed — so it guards the counter
    /// even on the runs where the evaluation itself is skipped.
    @Test func theReasoningCounterKnowsACauseFromALabel() {
        let reasoning = [
            "Mengapa sinyal 2.4 GHz menjangkau area yang jauh dari router?",
            "Bagaimana cache mempercepat pembacaan data?",
            "Apa yang menyebabkan kecepatan internet Wi-Fi 2.4 GHz lebih rendah?",
            "Apa dampak garbage collection pada waktu jalan program?",
            "Why is RAM faster than storage?",
            "How does a context switch work?"
        ]
        for question in reasoning {
            #expect(asksForReasoning(question), "tidak terhitung menanya sebab: \(question)")
        }

        let surface = [
            "Apa itu UUID?",
            "Berapa frekuensi Wi-Fi yang tersedia?",
            "Siapa yang mengelola memory?",
            "How many bits does a UUID hold?",
            "How long does a context switch take?"
        ]
        for question in surface {
            #expect(!asksForReasoning(question), "terhitung menanya sebab padahal bukan: \(question)")
        }
    }

    /// Whole phrases rather than words: "penyebab" alone would also catch
    /// "Sebutkan penyebab yang tercatat", which asks for a list.
    private let causalPhrases = [
        "yang menyebabkan", "penyebab", "apa sebab", "akibat dari",
        "apa akibat", "apa dampak", "berdampak", "apa pengaruh",
        "what causes", "what happens"
    ]

    private func report(
        _ cards: [Card], emptyCases: Int, total: Int, mixedCases: Int, choiceCases: Int
    ) {
        let guessable = cards.filter { Verifier.isGuessable($0.answer) }
        let repeatedOptions = cards.filter { card in
            !card.options.isEmpty
                && Set(card.options.map { $0.lowercased() }).count != card.options.count
        }
        // Through the rule, not through a copy of it. The copy that used to
        // stand here rebuilt the condition out of `echoRepeat` and
        // `echoNewWords` and left out the `echoMinimumAsked` guard, so it was
        // stricter than the rule it claimed to be checking. It failed the run
        // of 11 September on "Bagaimana Wi-Fi mengirimkan data?" — a card the
        // Verifier passes on purpose, because a three-word question cannot
        // carry a ratio. An instrument that reports a leak the rule never
        // allowed is the same defect `asksForReasoning` had, in the same file.
        let restating = cards.filter { card in
            Verifier.isRestatement(Verifier.echo(question: card.question, answer: card.answer))
        }
        let overlong = cards.filter { $0.question.count > Verifier.maximumQuestionLength }
        let reasoning = cards.filter { asksForReasoning($0.question) }

        print("""

            === RINGKASAN (15C.4) ===
            kasus berkartu       : \(total - emptyCases) dari \(total)
            kartu total          : \(cards.count)
            pilihan ganda        : \(cards.filter { $0.format == .multipleChoice }.count) dari \(cards.count)
            kasus ada MC         : \(choiceCases) dari \(total - emptyCases) yang berkartu
            kasus dua format     : \(mixedCases) dari \(total - emptyCases) yang berkartu
            menanya sebab/cara   : \(reasoning.count) dari \(cards.count)   (bandingkan antar-jalan)
            kartu ya/tidak       : \(guessable.count)   (harus 0)
            opsi kembar          : \(repeatedOptions.count)   (harus 0)
            jawaban mengulang    : \(restating.count)   (harus 0)
            pertanyaan > \(Verifier.maximumQuestionLength)     : \(overlong.count)   (harus 0)
            """)

        // Asserted, not merely printed. Each of these is a rule the Verifier
        // already enforces; a non-zero count here means it stopped working on
        // the real path, which no unit test would notice.
        #expect(guessable.isEmpty, "kartu ya/tidak lolos ke pengguna")
        #expect(repeatedOptions.isEmpty, "pilihan ganda beropsi kembar lolos")
        #expect(restating.isEmpty, "jawaban yang mengulang pertanyaannya lolos")
        #expect(overlong.isEmpty, "pertanyaan terlalu panjang untuk banner")
    }

    /// The rejected cards grouped by the rule that killed them, so a rule
    /// that is too strict shows up as a block of cards that look correct.
    ///
    /// Prints rather than asserts. Whether a thrown-away card deserved it is
    /// the same judgement the rubric exists for, and it is not decidable here.
    @MainActor
    private func reportDiscarded(_ cards: [Verifier.Discarded]) {
        guard !cards.isEmpty else { return }
        print("\n=== YANG DIBUANG (\(cards.count)) ===")
        let byReason = Dictionary(grouping: cards, by: \.reason)
        for (reason, group) in byReason.sorted(by: { $0.value.count > $1.value.count }) {
            let share = Double(group.count) / Double(cards.count) * 100
            print("\n--- \(reason.rawValue): \(group.count) (\(String(format: "%.0f", share))%)")
            for card in group {
                print("    \(card.question)")
                print("      -> \(card.answer)")
            }
        }
    }

    private func savedCards(of noteID: UUID, in container: ModelContainer) throws -> [Card] {
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Note>(predicate: #Predicate { $0.id == noteID })
        return try context.fetch(descriptor).first?.cards ?? []
    }
}

/// Locates the test bundle for resource loading.
private final class BundleMarker {}
