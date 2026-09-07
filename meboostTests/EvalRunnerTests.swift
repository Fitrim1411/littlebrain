//
//  EvalRunnerTests.swift
//  meboostTests
//

import Testing
import SwiftData
import Foundation
@testable import meboost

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
            "8-duplikat", "9-ocr-rusak", "10-campuran"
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
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)

        print("\n=== EVALUASI \(dataset.cases.count) KASUS ===")
        print("instructions: \(AgentInstructions.version(of: "capture"))\n")

        for testCase in dataset.cases {
            let note = Note(sourceType: .text, rawText: testCase.text, summary: testCase.id)
            context.insert(note)
            try context.save()

            let clock = ContinuousClock()
            let started = clock.now
            let outcome = await CaptureAgent(container: container).run(noteID: note.id)
            let elapsed = clock.now - started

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
        }
        #endif
    }

    private func savedCards(of noteID: UUID, in container: ModelContainer) throws -> [Card] {
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<Note>(predicate: #Predicate { $0.id == noteID })
        return try context.fetch(descriptor).first?.cards ?? []
    }
}

/// Locates the test bundle for resource loading.
private final class BundleMarker {}
