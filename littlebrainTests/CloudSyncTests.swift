//
//  CloudSyncTests.swift
//  littlebrainTests
//

import Testing
import Foundation
import SwiftData
@testable import littlebrain

/// The store syncs through the user's iCloud (15J.5), and CloudKit refuses a
/// schema it cannot mirror: a property with no default, a relationship that is
/// not optional. It refuses when the store opens — which on a device is the
/// storage error screen, not a failed build. This opens one the same way.
@Suite("Sinkron iCloud")
struct CloudSyncTests {

    @Test func theSchemaOpensWithCloudKitMirroring() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "cloud-\(UUID().uuidString).store")
        defer { try? FileManager.default.removeItem(at: url) }

        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = ModelConfiguration(
            schema: schema,
            url: url,
            cloudKitDatabase: .private(AppSchema.cloudKitContainer)
        )
        _ = try ModelContainer(
            for: schema,
            migrationPlan: AppMigrationPlan.self,
            configurations: configuration
        )
    }

    /// A reinstalled phone seeds the samples into its empty store, then iCloud
    /// delivers the set it already had. One set has to go, and it has to be
    /// the same one on every device.
    @MainActor
    @Test func aSecondSetOfSamplesIsRemovedAndTheOldestKept() throws {
        let container = try ModelContainer(
            for: Note.self, Card.self, ReviewLog.self, AgentTrace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let context = ModelContext(container)
        let text = "Sistem Leitner adalah metode pengulangan berjarak yang memakai lima kotak."
        let older = Note(createdAt: Date(timeIntervalSince1970: 0), sourceType: .text, rawText: text, tags: [SampleNotes.tag])
        let newer = Note(createdAt: Date(), sourceType: .text, rawText: text, tags: [SampleNotes.tag])
        let another = Note(sourceType: .text, rawText: "Sampel lain, teksnya beda.", tags: [SampleNotes.tag])
        // The user's own note, word for word the same, is not a sample copy.
        let own = Note(sourceType: .typed, rawText: text)
        for note in [older, newer, another, own] { context.insert(note) }
        try context.save()
        let keptIDs: Set = [older.id, another.id, own.id]

        #expect(SampleNotes.removeDuplicates(context: context) == 1)
        #expect(Set(try context.fetch(FetchDescriptor<Note>()).map(\.id)) == keptIDs)
        #expect(SampleNotes.removeDuplicates(context: context) == 0)
    }
}
