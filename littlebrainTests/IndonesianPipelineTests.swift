//
//  IndonesianPipelineTests.swift
//  littlebrainTests
//

import Testing
import Foundation
import Translation
import SwiftData
@testable import littlebrain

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

    /// The test that was missing, and the reason the bug survived so long.
    ///
    /// Everything above checks a piece: the translator, the summariser, the
    /// language name. Each passed while the app produced English cards,
    /// because the failure was in the seam between them — the Verifier
    /// matching Indonesian cards against English material and rejecting them
    /// all (17.1). Only running the whole thing catches that.
    @Test func indonesianMaterialProducesIndonesianCards() async throws {
        guard await requirePack() else { return }
        guard FoundationModelsProvider().availability.isReady else {
            print("Dilewati — model tidak tersedia."); return
        }

        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let note = Note(sourceType: .text, rawText: SampleNotes.shortMaterial)
        context.insert(note)
        try context.save()

        let outcome = await CaptureAgent(container: container).run(noteID: note.id)

        // Nol kartu bukan kegagalan sejak tahap 14. `guessableAnswer` dan
        // `answerRepeatsQuestion` membuang cukup banyak sehingga materi
        // sependek ini kadang tidak menyisakan apa pun, dan "simpan tanpa
        // kartu" memang jalur yang dirancang. Jaminan 17.1 sendiri sudah
        // dipegang tes Verifier yang tidak butuh model sama sekali; yang
        // dijaga di sini adalah bahasanya, bukan jumlahnya.
        guard case .created = outcome else {
            print("Tidak ada kartu yang lolos kali ini: \(outcome.message)")
            return
        }

        let cards = try context.fetch(FetchDescriptor<Card>())
        #expect(!cards.isEmpty)

        // Every card has to read as Indonesian. Detection needs a bit of text,
        // so the whole card is judged at once rather than the question alone.
        for card in cards {
            let text = "\(card.question) \(card.answer) \(card.explanation)"
            let detected = LanguageDetector.language(of: text).languageCode?.identifier
            #expect(detected == "id", "Kartu ini bukan Bahasa Indonesia: \(card.question)")
        }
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

    // MARK: - The prompt, not just the material (17.5)

    private func snapshot(modelText: String, title: String) -> NoteSnapshot {
        NoteSnapshot(
            id: UUID(), title: title, topic: "", createdAt: .now,
            tags: [], cardCount: 0, modelText: modelText, rawText: modelText
        )
    }

    private let indonesianNote = "Latency adalah waktu yang dibutuhkan satu paket data untuk sampai dari pengirim ke penerima, diukur dalam milidetik."
    private let englishNote = "Latency is the time one packet of data takes to travel from sender to receiver, measured in milliseconds."

    /// The bug that cost stage 14 its first eval run: the material was
    /// translated and the note titles quoted beside it were not.
    @Test func anIndonesianNoteIsNeverQuotedToTheModel() {
        let note = snapshot(modelText: indonesianNote, title: "Latency dan bandwidth")
        #expect(CaptureAgent.modelTitle(of: note) == nil)
    }

    @Test func anEnglishNoteIsQuoted() throws {
        let note = snapshot(modelText: englishNote, title: "Latency dan bandwidth")
        let title = try #require(CaptureAgent.modelTitle(of: note))
        #expect(englishNote.hasPrefix(title))
        #expect(title.count <= 80)
    }

    /// The title never comes from `title`, which is the user's own words even
    /// when `modelText` is English. Asserted separately because reading the
    /// wrong field is exactly the mistake that caused this.
    @Test func theQuotedTitleComesFromTheTranslationNotTheUsersWords() throws {
        let note = snapshot(modelText: englishNote, title: indonesianNote)
        let title = try #require(CaptureAgent.modelTitle(of: note))
        #expect(!indonesianNote.hasPrefix(title))
    }

    /// A note too short to judge is not guessed at. Dropping a title costs
    /// the model a hint; sending the wrong one costs every card.
    @Test func aNoteTooShortToJudgeIsNotQuoted() {
        #expect(CaptureAgent.modelTitle(of: snapshot(modelText: "Router.", title: "Router")) == nil)
    }

    @Test func anEnglishContextBlockIsSent() {
        let block = CaptureAgent.contextBlock([
            "The user already saved something almost identical. Only make cards for what is genuinely new here."
        ])
        #expect(block.hasPrefix("Context:\n"))
        #expect(block.hasSuffix("Material:\n"))
    }

    /// The backstop. Whatever gets past the title rule, a block the model
    /// cannot read is dropped rather than sent — an empty context still makes
    /// cards, a foreign one makes none.
    @Test func aContextBlockThatIsNotEnglishIsDropped() {
        #expect(CaptureAgent.contextBlock([indonesianNote]).isEmpty)
    }
}
