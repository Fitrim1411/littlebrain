//
//  OCRService.swift
//  meboost
//

import Foundation
import Vision
import OSLog

/// Reads text out of a screenshot (3.2). Runs in the share extension, so the
/// image itself never reaches the app or the queue — only its text.
enum OCRService {
    enum Failure: Error {
        case noTextFound
    }

    /// nonisolated so the recognition never runs on the main actor (15F).
    nonisolated static func text(from imageData: Data) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [
            Locale.Language(identifier: "id-ID"),
            Locale.Language(identifier: "en-US")
        ]
        request.usesLanguageCorrection = true

        let observations = try await request.perform(on: imageData)
        let text = observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else { throw Failure.noTextFound }
        AppLog.capture.notice("OCR read \(observations.count) lines, length \(text.count)")
        return text
    }
}
