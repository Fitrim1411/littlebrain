//
//  TextChunker.swift
//  littlebrain
//

import Foundation

/// Splits material that will not fit in one pass (15G).
///
/// The limit is real, not theoretical: on device, a text of roughly 170,000
/// characters came back as `exceededContextWindowSize`. This keeps chunks far
/// under that, because the prompt also carries instructions and tool results.
nonisolated enum TextChunker {
    /// Sized against the window, not chosen for roundness. The on-device
    /// context holds roughly 16,000 characters and the instructions take about
    /// 5,400 of them before the material arrives. At 6,000 a chunk left too
    /// little for tool results and the run failed with
    /// `exceededContextWindowSize`; 3,000 leaves room for four of them.
    static let maximumChunkLength = 3_000

    /// More than this and the cards stop being about one thing (15G.2).
    static let maximumChunks = 3

    /// Text under this is one chunk regardless.
    static let minimumChunkLength = 500

    struct Chunk: Sendable, Equatable {
        let index: Int
        let text: String
        /// The tail of the previous chunk, so a chunk that opens with "this"
        /// or "the second one" still has its referent (15G.2).
        let leadIn: String

        /// What actually goes to the model.
        var promptText: String {
            leadIn.isEmpty ? text : leadIn + "\n\n" + text
        }
    }

    /// Splits on paragraph boundaries, never mid-sentence. Returns one chunk
    /// for anything that already fits, which is the common case.
    static func chunks(of text: String) -> [Chunk] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        guard trimmed.count > maximumChunkLength else {
            return [Chunk(index: 0, text: trimmed, leadIn: "")]
        }

        let chunks = split(trimmed)

        // Beyond the cap the remainder is dropped, deliberately: three
        // sections already produce more cards than one note should hold, and
        // silently processing ten would blow the five-card limit anyway.
        return chunks.prefix(maximumChunks).enumerated().map { index, text in
            Chunk(
                index: index,
                text: text,
                leadIn: index == 0 ? "" : Self.tail(of: chunks[index - 1])
            )
        }
    }

    /// Paragraph-aware splitting with no cap applied.
    private static func split(_ trimmed: String) -> [String] {
        let paragraphs = trimmed
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        var chunks: [String] = []
        var current = ""
        for paragraph in paragraphs {
            // A single paragraph longer than the limit is split by sentence
            // rather than dropped or truncated.
            if paragraph.count > maximumChunkLength {
                if !current.isEmpty { chunks.append(current); current = "" }
                chunks.append(contentsOf: sentences(of: paragraph))
                continue
            }
            if current.count + paragraph.count + 1 > maximumChunkLength, !current.isEmpty {
                chunks.append(current)
                current = paragraph
            } else {
                current = current.isEmpty ? paragraph : current + "\n" + paragraph
            }
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }

    /// True when material was cut short, so the caller can tell the user
    /// rather than leaving them to wonder (20).
    ///
    /// Measured against the actual split, not estimated from the length.
    /// Length cannot tell: five 3,500-character paragraphs total 17,500 and
    /// pack into five chunks rather than three, because none of them can pair
    /// up inside a 6,000 limit. An estimate said "not truncated" while two
    /// sections were being dropped in silence.
    static func wasTruncated(_ text: String) -> Bool {
        allChunkCount(of: text) > maximumChunks
    }

    /// How many chunks the material would make if nothing were capped.
    static func allChunkCount(of text: String) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maximumChunkLength else { return trimmed.isEmpty ? 0 : 1 }
        return split(trimmed).count
    }

    private static func sentences(of paragraph: String) -> [String] {
        var result: [String] = []
        var current = ""
        for sentence in paragraph.split(separator: ".", omittingEmptySubsequences: true) {
            let piece = sentence.trimmingCharacters(in: .whitespaces) + "."
            if current.count + piece.count > maximumChunkLength, !current.isEmpty {
                result.append(current)
                current = piece
            } else {
                current = current.isEmpty ? piece : current + " " + piece
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// The last couple of sentences of the previous chunk.
    private static func tail(of text: String) -> String {
        let sentences = text.split(separator: ".").suffix(2)
        guard !sentences.isEmpty else { return "" }
        return sentences.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: ". ") + "."
    }
}
