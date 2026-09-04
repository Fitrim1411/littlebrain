//
//  SimilarityTests.swift
//  meboostTests
//

import Testing
import Foundation
@testable import meboost

/// Stage 12. These pin the calibration down: the numbers in
/// `SimilarityService.Threshold` came from measuring real text on device, and
/// these tests fail if the measurements stop holding.
@Suite("Kemiripan teks")
struct SimilarityTests {

    private let ram = "RAM holds data temporarily while an app runs, and its contents vanish when the device is switched off."
    private let ramReworded = "While an app is running RAM keeps its data, but everything is lost the moment the device powers down."
    private let ramSynonym = "RAM holds data temporarily while an application runs, and its contents vanish when the device is switched off."
    private let leitner = "The Leitner system uses five boxes. A card moves up a box each time you recall it, and the interval widens."
    private let rendang = "Rendang is slow-cooked beef simmered in coconut milk with lemongrass, galangal and chilli until dry."

    private func requireEmbedding() -> Bool {
        if !SimilarityService.isAvailable { print("Dilewati — embedding Inggris tidak ada di mesin ini.") }
        return SimilarityService.isAvailable
    }

    @Test func identicalTextScoresOne() throws {
        guard requireEmbedding() else { return }
        let score = try #require(SimilarityService.similarity(ram, ram))
        #expect(score > 0.999)
    }

    /// The whole point of preferring cosine over `NLEmbedding.distance`:
    /// on that call this pair reads 0.11, which no useful threshold survives.
    @Test func aSynonymSwapStaysNearlyIdentical() throws {
        guard requireEmbedding() else { return }
        let score = try #require(SimilarityService.similarity(ram, ramSynonym))
        #expect(score > SimilarityService.Threshold.duplicateNote,
                "Satu sinonim seharusnya masih terbaca duplikat, dapat \(score)")
    }

    /// Off-domain text has to fall well below anything else, because this is
    /// the one separation the embedding makes reliably.
    @Test func differentDomainsAreFarApart() throws {
        guard requireEmbedding() else { return }
        let score = try #require(SimilarityService.similarity(ram, rendang))
        #expect(score < SimilarityService.Threshold.relatedFloor,
                "Materi tak berhubungan seharusnya di bawah lantai, dapat \(score)")
    }

    /// A rewrite is not a duplicate. Measured at 0.656, comfortably under the
    /// 0.80 cut, which is what makes "sudah pernah simpan ini?" answerable.
    @Test func aRewriteIsNotADuplicate() throws {
        guard requireEmbedding() else { return }
        let score = try #require(SimilarityService.similarity(ram, ramReworded))
        #expect(score < SimilarityService.Threshold.duplicateNote,
                "Tulisan ulang seharusnya bukan duplikat, dapat \(score)")
    }

    @Test func duplicatesFindNearVerbatimOnly() {
        guard requireEmbedding() else { return }
        let notes = [ramSynonym, ramReworded, leitner, rendang]
        let hits = SimilarityService.duplicates(of: ram, among: notes, text: { $0 })
        #expect(hits.count == 1)
        #expect(hits.first?.item == ramSynonym)
    }

    @Test func rankingReturnsBestFirstAndDropsOffDomain() {
        guard requireEmbedding() else { return }
        let notes = [rendang, leitner, ramReworded]
        let ranked = SimilarityService.rank(ram, among: notes, text: { $0 })

        #expect(ranked.first?.item == ramReworded, "Yang paling mirip harus di depan")
        #expect(!ranked.contains { $0.item == rendang }, "Di luar domain harus tersaring")
        #expect(ranked.allSatisfy { $0.score < SimilarityService.Threshold.relatedCeiling })
    }

    /// The model gets a shortlist, never the whole store (7).
    @Test func rankingIsCapped() {
        guard requireEmbedding() else { return }
        let many = Array(repeating: ramReworded, count: 20)
        let ranked = SimilarityService.rank(ram, among: many, text: { $0 })
        #expect(ranked.count <= SimilarityService.Threshold.candidateLimit)
    }

    @Test func emptyTextIsNotAMatchForAnything() {
        guard requireEmbedding() else { return }
        #expect(SimilarityService.similarity("", ram) == nil)
        #expect(SimilarityService.rank("", among: [ram], text: { $0 }).isEmpty)
        #expect(SimilarityService.duplicates(of: "", among: [ram], text: { $0 }).isEmpty)
    }

    @Test func thresholdsStayInAWorkableOrder() {
        #expect(SimilarityService.Threshold.relatedFloor < SimilarityService.Threshold.relatedCeiling)
        #expect(SimilarityService.Threshold.relatedCeiling == SimilarityService.Threshold.duplicateNote)
        #expect(SimilarityService.Threshold.duplicateCard > SimilarityService.Threshold.duplicateNote)
    }
}
