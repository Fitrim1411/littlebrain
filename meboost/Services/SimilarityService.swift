//
//  SimilarityService.swift
//  meboost
//

import NaturalLanguage
import Foundation
import OSLog

/// How alike two pieces of text are, computed rather than judged (7).
///
/// Two findings from calibrating this on device shaped everything here.
///
/// **English only.** `NLEmbedding` has no Indonesian model at all — neither
/// sentence nor word. So comparisons run on `Note.modelText`, the English the
/// cards were actually made from, which is the same anchor the Verifier uses
/// (17.1). One translation serves both.
///
/// **Not `NLEmbedding.distance`.** That call returns a figure whose `1 - d`
/// crushes related text down to ~0.11 while the true cosine of the same pair
/// is 0.60. Thresholding on it would have made every tool return nothing.
/// Cosine is computed here from the vectors instead.
nonisolated enum SimilarityService {

    /// Calibrated on device against the sample notes, not guessed (7).
    ///
    /// ```
    /// sama persis                 1.000
    /// beda tanda baca             0.938
    /// satu sinonim ditukar        0.980
    /// ditulis ulang               0.656
    /// topik sama, kata beda   0.641-0.660
    /// topik teknis lain       0.575-0.630   <- tumpang tindih
    /// di luar domain          0.170-0.200
    /// ```
    enum Threshold {
        /// "Have I saved this before?" Only near-verbatim text reaches this;
        /// a rewrite of the same material sits at 0.656 and correctly misses.
        static let duplicateNote = 0.80

        /// Two cards asking the same thing. Near-identical questions score
        /// 0.952 and a different angle on one concept scores 0.561, so the
        /// gap here is wide and the exact value is not delicate.
        static let duplicateCard = 0.85

        /// Only to exclude other domains. Deliberately far below anything
        /// that could be called related — see `rank(_:among:)`.
        static let relatedFloor = 0.45

        /// Above this it is a duplicate, and belongs to `searchNotes`.
        static let relatedCeiling = 0.80

        /// The model gets a shortlist, not the whole store (7).
        static let candidateLimit = 5
    }

    /// Loaded once. Building the embedding is expensive and it is immutable.
    private static let embedding = NLEmbedding.sentenceEmbedding(for: .english)

    /// True when comparisons are possible at all. False on a device without
    /// the English embedding, where callers fall back to returning nothing
    /// rather than guessing (20).
    static var isAvailable: Bool { embedding != nil }

    /// Cosine similarity, -1...1 in theory and roughly 0.15...1.0 in practice
    /// for prose. `nil` when either text has no vector — empty strings, or an
    /// unavailable embedding.
    static func similarity(_ a: String, _ b: String) -> Double? {
        guard let embedding,
              let v1 = embedding.vector(for: a),
              let v2 = embedding.vector(for: b)
        else { return nil }
        return cosine(v1, v2)
    }

    /// The shortlist the model judges (7): ranked, capped, and floored so
    /// obviously unrelated material never reaches it.
    ///
    /// Ranking rather than thresholding is deliberate. Calibration showed the
    /// bands overlap: two notes on the same topic score 0.641-0.660 while two
    /// unrelated technical topics reach 0.575-0.630. No single cut separates
    /// them, so the tool computes and the model interprets.
    static func rank<T>(
        _ query: String,
        among candidates: [T],
        text: (T) -> String,
        floor: Double = Threshold.relatedFloor,
        ceiling: Double = Threshold.relatedCeiling,
        limit: Int = Threshold.candidateLimit
    ) -> [(item: T, score: Double)] {
        guard let embedding, let queryVector = embedding.vector(for: query) else { return [] }

        let scored: [(item: T, score: Double)] = candidates.compactMap { candidate in
            guard let vector = embedding.vector(for: text(candidate)) else { return nil }
            let score = cosine(queryVector, vector)
            guard score >= floor, score < ceiling else { return nil }
            return (candidate, score)
        }

        return Array(scored.sorted { $0.score > $1.score }.prefix(limit))
    }

    /// Anything at or above `duplicateNote`. Separate from `rank` because the
    /// question is different: not "what relates to this" but "do I already
    /// have this".
    static func duplicates<T>(
        of query: String,
        among candidates: [T],
        text: (T) -> String,
        threshold: Double = Threshold.duplicateNote
    ) -> [(item: T, score: Double)] {
        guard let embedding, let queryVector = embedding.vector(for: query) else { return [] }

        return candidates
            .compactMap { candidate -> (item: T, score: Double)? in
                guard let vector = embedding.vector(for: text(candidate)) else { return nil }
                let score = cosine(queryVector, vector)
                return score >= threshold ? (candidate, score) : nil
            }
            .sorted { $0.score > $1.score }
    }

    private static func cosine(_ a: [Double], _ b: [Double]) -> Double {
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
