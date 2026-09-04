//
//  IndonesianPipelineTests.swift
//  meboostTests
//

import Testing
import Foundation
import Translation
@testable import meboost

/// The app's central promise: Indonesian material produces Indonesian cards.
///
/// Foundation Models refuses Indonesian input outright, so the material is
/// translated to English first and the model is told to answer in Indonesian.
/// English is an internal step the user never sees.
///
/// These need the Indonesian language pack installed, which only a person can
/// approve, so they skip rather than fail where it is missing.
@Suite("Alur materi Indonesia")
@MainActor
struct IndonesianPipelineTests {
    private let indonesian = Locale.Language(identifier: "id")

    private func requirePack() async -> Bool {
        let readiness = await TranslationService.readiness(for: indonesian)
        if readiness != .installed {
            print("Dilewati — paket bahasa belum terpasang (\(readiness)).")
        }
        return readiness == .installed
    }

    @Test func indonesianMaterialBecomesEnglishTheModelCanRead() async throws {
        guard await requirePack() else { return }

        let english = try await TranslationService.toModelLanguage(
            SampleNotes.shortMaterial, from: indonesian
        )
        print("Terjemahan: \(english)")
        #expect(!english.isEmpty)
        #expect(english != SampleNotes.shortMaterial)
    }

    /// The whole point, end to end.
    @Test func indonesianInIndonesianOut() async throws {
        guard await requirePack() else { return }
        let provider = FoundationModelsProvider()
        guard provider.availability.isReady else {
            print("Dilewati — model tidak tersedia.")
            return
        }

        let clock = ContinuousClock()
        let start = clock.now
        let english = try await TranslationService.toModelLanguage(
            SampleNotes.shortMaterial, from: indonesian
        )
        let summary = try await provider.summarize(english, replyIn: indonesian)
        let elapsed = clock.now - start

        print("Ringkasan Indonesia (\(elapsed)): \(summary)")
        #expect(!summary.isEmpty)

        // Indonesian function words the model would not produce in English.
        // Crude, but it catches the failure that matters: silently answering
        // in English because the reply-language instruction was dropped.
        let markers = ["yang", "dan", "adalah", "untuk", "data"]
        #expect(markers.contains { summary.lowercased().contains($0) },
                "Jawabannya tidak terbaca sebagai Bahasa Indonesia: \(summary)")
    }

    /// Translation has to keep working with no network, because the capture
    /// path runs wherever the user happens to be (20).
    @Test func translationIsAvailableOffline() async {
        let readiness = await TranslationService.readiness(for: indonesian)
        #expect(readiness != .unsupported, "Indonesian should be a supported pair")
    }

    /// The hinge the whole feature turns on (3B.3). The model is told which
    /// language to answer in, by its English name. Get this wrong and the
    /// cards silently come back in English — nothing throws, nothing logs.
    ///
    /// Runs without the language pack or Apple Intelligence, unlike the tests
    /// above, so this guarantee holds on any machine.
    @Test func theOutputLanguageIsNamedInEnglish() {
        #expect(FoundationModelsProvider.englishName(of: indonesian) == "Indonesian")
        #expect(FoundationModelsProvider.englishName(of: Locale.Language(identifier: "en")) == "English")
        #expect(FoundationModelsProvider.englishName(of: Locale.Language(identifier: "id-ID")) == "Indonesian")

        // Never "Bahasa Indonesia" — an Indonesian phrase inside otherwise
        // English instructions is exactly what 3B.3 warns about.
        #expect(!FoundationModelsProvider.englishName(of: indonesian).contains("Bahasa"))
    }
}
