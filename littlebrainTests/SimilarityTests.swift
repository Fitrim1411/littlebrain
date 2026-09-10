//
//  SimilarityTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

/// Stage 12. These pin the calibration down: the numbers in
/// `SimilarityService.Threshold` came from measuring real text on device, and
/// these tests fail if the measurements stop holding.
@Suite("Kemiripan teks")
struct SimilarityTests {
    private let service = SimilarityService.shared

    private let ram = "RAM holds data temporarily while an app runs, and its contents vanish when the device is switched off."
    private let ramReworded = "While an app is running RAM keeps its data, but everything is lost the moment the device powers down."
    private let ramSynonym = "RAM holds data temporarily while an application runs, and its contents vanish when the device is switched off."
    private let leitner = "The Leitner system uses five boxes. A card moves up a box each time you recall it, and the interval widens."
    private let rendang = "Rendang is slow-cooked beef simmered in coconut milk with lemongrass, galangal and chilli until dry."

    private func requireEmbedding() async -> Bool {
        let available = await service.isAvailable
        if !available { print("Dilewati — embedding Inggris tidak ada di mesin ini.") }
        return available
    }

    @Test func identicalTextScoresOne() async throws {
        guard await requireEmbedding() else { return }
        let score = try #require(await service.similarity(ram, ram))
        #expect(score > 0.999)
    }

    /// The whole point of preferring cosine over `NLEmbedding.distance`:
    /// on that call this pair reads 0.11, which no useful threshold survives.
    @Test func aSynonymSwapStaysNearlyIdentical() async throws {
        guard await requireEmbedding() else { return }
        let score = try #require(await service.similarity(ram, ramSynonym))
        #expect(score > SimilarityThreshold.duplicateNote,
                "Satu sinonim seharusnya masih terbaca duplikat, dapat \(score)")
    }

    /// Off-domain text has to fall well below anything else, because this is
    /// the one separation the embedding makes reliably.
    @Test func differentDomainsAreFarApart() async throws {
        guard await requireEmbedding() else { return }
        let score = try #require(await service.similarity(ram, rendang))
        #expect(score < SimilarityThreshold.relatedFloor,
                "Materi tak berhubungan seharusnya di bawah lantai, dapat \(score)")
    }

    /// A rewrite is not a duplicate. Measured at 0.656, comfortably under the
    /// 0.80 cut, which is what makes "sudah pernah simpan ini?" answerable.
    @Test func aRewriteIsNotADuplicate() async throws {
        guard await requireEmbedding() else { return }
        let score = try #require(await service.similarity(ram, ramReworded))
        #expect(score < SimilarityThreshold.duplicateNote,
                "Tulisan ulang seharusnya bukan duplikat, dapat \(score)")
    }

    @Test func duplicatesFindNearVerbatimOnly() async {
        guard await requireEmbedding() else { return }
        let notes = [ramSynonym, ramReworded, leitner, rendang]
        let hits = await service.duplicates(of: ram, among: notes)
        #expect(hits.count == 1)
        #expect(hits.first.map { notes[$0.index] } == ramSynonym)
    }

    @Test func rankingReturnsBestFirstAndDropsOffDomain() async {
        guard await requireEmbedding() else { return }
        let notes = [rendang, leitner, ramReworded]
        let ranked = await service.rank(ram, among: notes)

        #expect(ranked.first.map { notes[$0.index] } == ramReworded, "Yang paling mirip harus di depan")
        #expect(!ranked.contains { notes[$0.index] == rendang }, "Di luar domain harus tersaring")
        #expect(ranked.allSatisfy { $0.score < SimilarityThreshold.relatedCeiling })
    }

    /// The model gets a shortlist, never the whole store (7).
    @Test func rankingIsCapped() async {
        guard await requireEmbedding() else { return }
        let many = Array(repeating: ramReworded, count: 20)
        let ranked = await service.rank(ram, among: many)
        #expect(ranked.count <= SimilarityThreshold.candidateLimit)
    }

    @Test func emptyTextIsNotAMatchForAnything() async {
        guard await requireEmbedding() else { return }
        #expect(await service.similarity("", ram) == nil)
        #expect(await service.rank("", among: [ram]).isEmpty)
        #expect(await service.duplicates(of: "", among: [ram]).isEmpty)
    }

    /// Caching must not change answers. The cache exists purely for cost —
    /// measured at 2.6s for 100 notes cold, 0.01s warm — so a second call has
    /// to agree with the first exactly.
    @Test func cachingDoesNotChangeResults() async {
        guard await requireEmbedding() else { return }
        let notes = [rendang, leitner, ramReworded, ramSynonym]
        let first = await service.rank(ram, among: notes)
        let second = await service.rank(ram, among: notes)
        #expect(first == second)

        let firstScore = await service.similarity(ram, ramReworded)
        let secondScore = await service.similarity(ram, ramReworded)
        #expect(firstScore == secondScore)
    }

    /// The cache clears itself when it fills. Results after that must be the
    /// same as before, or eviction has become a correctness bug rather than a
    /// memory measure.
    @Test func resultsSurviveCacheEviction() async {
        guard await requireEmbedding() else { return }
        let expected = await service.similarity(ram, ramReworded)

        // Enough distinct strings to push past the cache limit.
        let filler = (0..<450).map { "Filler sentence number \($0) about unrelated matters." }
        _ = await service.rank(ram, among: filler)

        let after = await service.similarity(ram, ramReworded)
        #expect(after == expected, "Skor berubah setelah cache dibersihkan")
    }

    /// The embedding speaks English only, but it does not say so — given
    /// Indonesian prose it returns vectors whose scores are meaningless. A
    /// WiFi note and a rendang recipe measured 0.851, above the duplicate
    /// threshold, so unrelated notes would be declared the same. Text the
    /// embedding cannot read has to be refused, not scored.
    @Test func indonesianTextIsRefusedRatherThanScored() async {
        guard await requireEmbedding() else { return }
        let wifi = "WiFi mengirim data lewat gelombang radio, bukan lewat kabel. Router menerima data dari internet lalu memancarkannya sebagai gelombang."
        let rendang = "Rendang adalah daging sapi yang dimasak lama dalam santan dengan serai, lengkuas, dan cabai sampai kering."

        #expect(await service.similarity(wifi, rendang) == nil)
        #expect(await service.similarity(wifi, ram) == nil)
    }

    /// The consequence that matters: no false "you already saved this".
    @Test func unreadableTextNeverCountsAsADuplicate() async {
        guard await requireEmbedding() else { return }
        let wifi = "WiFi mengirim data lewat gelombang radio, bukan lewat kabel. Router menerima data dari internet lalu memancarkannya sebagai gelombang."
        let rendang = "Rendang adalah daging sapi yang dimasak lama dalam santan dengan serai, lengkuas, dan cabai sampai kering."

        #expect(await service.duplicates(of: wifi, among: [rendang, ram]).isEmpty)
        #expect(await service.rank(wifi, among: [rendang, ram]).isEmpty)
    }

    /// The guard must not over-refuse. A card question is a few words, too
    /// short to identify a language from, and card dedup depends on it.
    @Test func shortEnglishQuestionsStillCompare() async throws {
        guard await requireEmbedding() else { return }
        let a = "What happens to RAM when the device is switched off?"
        let b = "What happens to RAM contents when the device is turned off?"
        let score = try #require(await service.similarity(a, b))
        #expect(score > SimilarityThreshold.duplicateCard,
                "Pertanyaan yang nyaris sama harus terbaca duplikat, dapat \(score)")
    }

    @Test func thresholdsStayInAWorkableOrder() {
        #expect(SimilarityThreshold.relatedFloor < SimilarityThreshold.relatedCeiling)
        #expect(SimilarityThreshold.relatedCeiling == SimilarityThreshold.duplicateNote)
        #expect(SimilarityThreshold.duplicateCard > SimilarityThreshold.duplicateNote)
    }
}
