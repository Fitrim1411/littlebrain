//
//  SimilarityService.swift
//  littlebrain
//

import NaturalLanguage
import Foundation
import OSLog

/// Thresholds, kept outside the actor so callers can read them without
/// awaiting. Plain numbers, safe anywhere.
///
/// Calibrated on device against the sample notes, not guessed (7.1).
///
/// ```
/// sama persis                 1.000
/// satu sinonim ditukar        0.980
/// beda tanda baca             0.938
/// ditulis ulang               0.656
/// topik sama, kata beda   0.641-0.660
/// topik teknis lain       0.575-0.630   <- tumpang tindih
/// di luar domain          0.170-0.200
/// ```
nonisolated enum SimilarityThreshold {
    /// "Have I saved this before?" Only near-verbatim text reaches this; a
    /// rewrite of the same material sits at 0.656 and correctly misses.
    static let duplicateNote = 0.80

    /// Two cards asking the same thing. Near-identical questions score 0.952
    /// and a different angle on one concept scores 0.561, so the gap is wide
    /// and this value is not delicate.
    static let duplicateCard = 0.85

    /// Only to exclude other domains — deliberately far below anything that
    /// could be called related. See `SimilarityService.rank`.
    static let relatedFloor = 0.45

    /// Above this it is a duplicate, and belongs to `searchNotes`.
    static let relatedCeiling = 0.80

    /// The model gets a shortlist, not the whole store (7).
    static let candidateLimit = 5
}

/// A position in the input array, with its score. Sendable so results can
/// cross back out of the actor; callers map indices to their own objects.
struct SimilarityMatch: Sendable, Equatable {
    let index: Int
    let score: Double
}

/// How alike two pieces of text are, computed rather than judged (7).
///
/// Three findings from calibrating this on device shaped everything here.
///
/// **English only.** `NLEmbedding` has no Indonesian model at all — neither
/// sentence nor word. So comparisons run on `Note.modelText`, the English the
/// cards were actually made from, which is the same anchor the Verifier uses
/// (17.1). One translation serves both.
///
/// **Not `NLEmbedding.distance`.** That call returns a figure whose `1 - d`
/// crushes related text down to ~0.11 while the true cosine of the same pair
/// is 0.60. Thresholding on it would have left every tool silently returning
/// nothing. Cosine is computed here from the vectors instead.
///
/// **An actor, because `NLEmbedding` is not `Sendable`.** Holding it in a
/// `static let` was shared mutable state and a Swift 6 error in waiting. The
/// API deals in `String` and `Int` so nothing non-`Sendable` crosses the
/// boundary — which also keeps SwiftData models on their own actor.
actor SimilarityService {
    static let shared = SimilarityService()

    /// Built once per instance. Expensive to load, immutable afterwards.
    private let embedding = NLEmbedding.sentenceEmbedding(for: .english)

    /// Measured on device: one 500-character paragraph costs about 27ms to
    /// vectorise, so ranking 100 notes took 2.8 seconds. The same notes are
    /// compared again on every agent call, so they are worth keeping.
    ///
    /// In memory rather than in SwiftData: 512 doubles per note is 4KB, and
    /// storing it would mean a schema field that has to stay in step with the
    /// text it describes.
    private var vectorCache: [String: [Double]] = [:]
    private static let cacheLimit = 400

    /// Refuses text the embedding does not actually speak.
    ///
    /// This guard is not defensive tidiness. Measured on device: given
    /// Indonesian prose the English embedding does not return `nil`, it
    /// returns vectors whose scores are meaningless — a WiFi note and a
    /// rendang recipe came out at 0.851, above the duplicate threshold. So
    /// `duplicates` would call unrelated notes the same, and `rank` would
    /// return nothing because everything sat above the ceiling. Both tools
    /// break, and neither breaks loudly.
    private func vector(for text: String) -> [Double]? {
        if let cached = vectorCache[text] { return cached }
        guard Self.isEnglish(text) else {
            AppLog.agent.error("Similarity refused non-English text, length \(text.count)")
            return nil
        }
        guard let vector = embedding?.vector(for: text) else { return nil }
        // Crude eviction: the cache exists to make one session's repeated
        // comparisons cheap, not to be a long-lived store.
        if vectorCache.count >= Self.cacheLimit { vectorCache.removeAll(keepingCapacity: true) }
        vectorCache[text] = vector
        return vector
    }

    /// False on a device without the English embedding, where callers return
    /// nothing rather than guessing (20).
    var isAvailable: Bool { embedding != nil }

    /// Cosine similarity, -1...1 in theory and roughly 0.15...1.0 in practice
    /// for prose. `nil` when either text has no vector — empty strings, or an
    /// unavailable embedding.
    func similarity(_ a: String, _ b: String) -> Double? {
        guard let v1 = vector(for: a), let v2 = vector(for: b) else { return nil }
        return Self.cosine(v1, v2)
    }

    /// The shortlist the model judges (7): ranked, capped, and floored so
    /// obviously unrelated material never reaches it.
    ///
    /// Ranking rather than thresholding is deliberate. Calibration showed the
    /// bands overlap: two notes on the same topic score 0.641-0.660 while two
    /// unrelated technical topics reach 0.575-0.630. No single cut separates
    /// them, so the tool computes and the model interprets.
    func rank(
        _ query: String,
        among texts: [String],
        floor: Double = SimilarityThreshold.relatedFloor,
        ceiling: Double = SimilarityThreshold.relatedCeiling,
        limit: Int = SimilarityThreshold.candidateLimit
    ) -> [SimilarityMatch] {
        guard let queryVector = vector(for: query) else { return [] }

        let scored = texts.enumerated().compactMap { index, text -> SimilarityMatch? in
            guard let vector = vector(for: text) else { return nil }
            let score = Self.cosine(queryVector, vector)
            guard score >= floor, score < ceiling else { return nil }
            return SimilarityMatch(index: index, score: score)
        }

        return Array(scored.sorted { $0.score > $1.score }.prefix(limit))
    }

    /// Anything at or above `threshold`. Separate from `rank` because the
    /// question differs: not "what relates to this" but "do I already have it".
    func duplicates(
        of query: String,
        among texts: [String],
        threshold: Double = SimilarityThreshold.duplicateNote
    ) -> [SimilarityMatch] {
        guard let queryVector = vector(for: query) else { return [] }

        return texts.enumerated()
            .compactMap { index, text -> SimilarityMatch? in
                guard let vector = vector(for: text) else { return nil }
                let score = Self.cosine(queryVector, vector)
                return score >= threshold ? SimilarityMatch(index: index, score: score) : nil
            }
            .sorted { $0.score > $1.score }
    }

    /// Short text cannot be identified reliably, so anything under this is
    /// let through rather than refused — a card question is a few words, and
    /// refusing those would break card dedup for no gain.
    private static let minimumLengthToJudgeLanguage = 40

    private nonisolated static func isEnglish(_ text: String) -> Bool {
        guard text.count >= minimumLengthToJudgeLanguage else { return true }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let language = recognizer.dominantLanguage else { return true }
        return language == .english
    }

    private nonisolated static func cosine(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count else { return 0 }
        var dot = 0.0, normA = 0.0, normB = 0.0
        for (x, y) in zip(a, b) {
            dot += x * y
            normA += x * x
            normB += y * y
        }
        let magnitude = (normA * normB).squareRoot()
        guard magnitude > 0 else { return 0 }
        return dot / magnitude
    }
}
