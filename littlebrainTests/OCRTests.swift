//
//  OCRTests.swift
//  littlebrainTests
//

import Testing
import Foundation
import UIKit
import Vision
@testable import littlebrain

/// The second entry route (3.2), which until now had no test at all.
///
/// Sharing a screenshot is the one path that cannot be checked by reading
/// code: it depends on which languages Vision actually installed on *this*
/// device. `recognitionLanguages` is a request, not a guarantee — an
/// unsupported tag is a real possibility, and the failure would arrive as a
/// generic "gagal membaca" in the share sheet with nothing to point at.
///
/// So these render text into an image and read it back, the same way a
/// screenshot does.
@Suite("OCR")
struct OCRTests {

    /// Renders text the way a screenshot would hold it: dark on white, at a
    /// size a phone actually produces.
    private func image(_ lines: [String], fontSize: CGFloat = 34) -> Data {
        let size = CGSize(width: 900, height: CGFloat(lines.count) * fontSize * 1.6 + 80)
        let renderer = UIGraphicsImageRenderer(size: size)
        let png = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize),
                .foregroundColor: UIColor.black
            ]
            for (index, line) in lines.enumerated() {
                let y = 40 + CGFloat(index) * fontSize * 1.6
                line.draw(at: CGPoint(x: 40, y: y), withAttributes: attributes)
            }
        }.pngData()
        return png ?? Data()
    }

    /// The one that would have caught a silent break: `id-ID` is asked for by
    /// name, and Vision is free not to have it. If this fails, the fix is to
    /// drop the tag — not to leave the request asking for something the
    /// device will refuse.
    @Test func theRequestedLanguagesAreOnesVisionHas() throws {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        let supported: [Locale.Language] = request.supportedRecognitionLanguages
        let codes = Set(supported.map(\.maximalIdentifier))

        print("Vision mendukung \(supported.count) bahasa: \(supported.map(\.maximalIdentifier).sorted().joined(separator: ", "))")

        // English is the floor. Without it, nothing below is meaningful.
        #expect(codes.contains { $0.hasPrefix("en") })

        for asked in OCRService.recognitionLanguages {
            #expect(
                codes.contains { $0.hasPrefix(asked.languageCode?.identifier ?? "??") },
                "OCRService meminta \(asked.maximalIdentifier), yang tidak ada di mesin ini"
            )
        }
    }

    @Test func englishTextIsRead() async throws {
        let text = try await OCRService.text(from: image(["The mitochondria is the powerhouse"]))
        #expect(text.lowercased().contains("mitochondria"))
    }

    /// The material this app is actually given. Indonesian is not a language
    /// Vision recognises by name, but its Latin script is read by the English
    /// model — this pins down how well, so a regression is visible.
    @Test func indonesianTextIsRead() async throws {
        let text = try await OCRService.text(from: image([
            "Fotosintesis mengubah cahaya matahari",
            "menjadi energi kimia di dalam kloroplas."
        ]))
        print("OCR Indonesia membaca: \(text.count) karakter")
        #expect(text.lowercased().contains("fotosintesis"))
        #expect(text.lowercased().contains("kloroplas"))
    }

    /// A blank image must throw the failure the share sheet knows how to
    /// explain, not return an empty string that becomes an empty note.
    @Test func aBlankImageThrowsRatherThanReturningNothing() async throws {
        await #expect(throws: OCRService.Failure.self) {
            _ = try await OCRService.text(from: image([""]))
        }
    }

    /// Not a crash, and not an empty string that would be saved as a note.
    @Test func unusableDataThrows() async throws {
        await #expect(throws: (any Error).self) {
            _ = try await OCRService.text(from: Data([0x00, 0x01, 0x02]))
        }
    }
}
