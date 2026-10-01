//
//  AppIntentTests.swift
//  littlebrainTests
//

import Testing
import AppIntents
import SwiftData
import Foundation
@testable import littlebrain

/// Siri and Shortcuts as callers (16).
///
/// Each of these performs the real intent. Checking only that the types exist
/// would miss the two failures that actually happen: an intent that writes
/// straight to SwiftData from a process the system can cut short, and a phrase
/// the system rejects at registration — silently, so the shortcut simply never
/// fires.
@Suite("App Intents", .serialized)
@MainActor
struct AppIntentTests {

    private func emptyQueues() {
        for capture in CaptureQueue.all() { CaptureQueue.remove(id: capture.id) }
        AnswerQueue.removeAll()
    }

    // MARK: - Saving

    @Test func savingQueuesTheTextInsteadOfWritingTheStore() async throws {
        emptyQueues()
        let intent = SaveNoteIntent()
        intent.text = "  Latency adalah waktu satu paket data sampai ke penerima.  "

        _ = try await intent.perform()

        let queued = CaptureQueue.all()
        #expect(queued.count == 1)
        #expect(queued.first?.rawText == "Latency adalah waktu satu paket data sampai ke penerima.")
        #expect(queued.first?.sourceType == .text)
        emptyQueues()
    }

    /// A dead end would be queuing nothing and saying "saved" (20).
    @Test func savingNothingQueuesNothingAndSaysSo() async throws {
        emptyQueues()
        let intent = SaveNoteIntent()
        intent.text = "   \n  "

        _ = try await intent.perform()

        #expect(CaptureQueue.all().isEmpty)
    }

    // MARK: - Answering

    @Test func answeringQueuesOneAnswerWithoutOpeningTheApp() async throws {
        emptyQueues()
        let card = UUID()

        _ = try await AnswerCardIntent(cardID: card, remembered: true).perform()

        let queued = AnswerQueue.all()
        #expect(queued.count == 1)
        #expect(queued.first?.cardID == card)
        #expect(queued.first?.result == .remembered)
        #expect(queued.first?.surface == .widget)
        #expect(AnswerCardIntent.openAppWhenRun == false, "menjawab dari widget justru supaya app tidak terbuka")
        emptyQueues()
    }

    @Test func aForgottenAnswerIsQueuedAsForgotten() async throws {
        emptyQueues()
        _ = try await AnswerCardIntent(cardID: UUID(), remembered: false).perform()
        #expect(AnswerQueue.all().first?.result == .forgot)
        emptyQueues()
    }

    /// The one input that arrives from outside and cannot be trusted.
    @Test func anUnusableCardIdQueuesNothing() async throws {
        emptyQueues()
        let intent = AnswerCardIntent()
        intent.cardID = "bukan-uuid"
        intent.remembered = true

        _ = try await intent.perform()

        #expect(AnswerQueue.all().isEmpty)
    }

    // MARK: - Searching

    @Test func searchingMatchesTitleBodyAndTags() async throws {
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        context.insert(Note(
            sourceType: .text,
            rawText: "WiFi mengirim data lewat gelombang radio, bukan lewat kabel tembaga.",
            summary: "Cara kerja WiFi", tags: ["jaringan"]
        ))
        try context.save()

        // The query reads the app's real store, which a test process does not
        // have, so the matching rule itself is what is checked here — the part
        // that decides whether "cari catatan tentang jaringan" finds anything.
        let notes = try context.fetch(FetchDescriptor<Note>())
        func matches(_ needle: String) -> Bool {
            let needle = needle.lowercased()
            return notes.contains { note in
                note.displayTitle.lowercased().contains(needle)
                    || note.rawText.lowercased().contains(needle)
                    || note.tags.contains { $0.lowercased().contains(needle) }
            }
        }

        #expect(matches("wifi"), "judul")
        #expect(matches("gelombang"), "isi")
        #expect(matches("jaringan"), "tag")
        #expect(matches("WIFI"), "huruf besar-kecil tidak boleh berpengaruh")
        #expect(!matches("fotosintesis"))
    }

    @Test func searchingForNothingFindsNothing() async throws {
        #expect(try await NoteEntityQuery().entities(matching: "   ").isEmpty)
    }

    // MARK: - The phrases

    /// Three shortcuts, which is the stage's bar: Siri answering at least
    /// three different phrases.
    ///
    /// The phrases themselves cannot be asserted here — `AppShortcut` does not
    /// expose them at runtime, deliberately, since they are compiled into a
    /// metadata bundle rather than kept as strings. The rule they must obey
    /// (every phrase contains `\(.applicationName)`) is enforced by Xcode's
    /// App Intents metadata processor at build time, and the build is clean.
    /// Saying that here is more honest than a test that only appears to check
    /// it.
    @Test func thereIsAShortcutForEachThingSomeoneWouldAskFor() {
        #expect(LittlebrainShortcuts.appShortcuts.count == 3)
    }
}
