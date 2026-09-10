//
//  CaptureQueueTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

/// The way into this app, and until now the only queue without tests of its
/// own — `AnswerQueue` and `QueuedAnswer` both had them.
///
/// Shares the real App Group suite with the app, exactly as `AnswerQueueTests`
/// does, so every test starts by emptying it and the suite runs serially.
@Suite(.serialized)
struct CaptureQueueTests {

    init() { CaptureQueue.removeAll() }

    @Test func anEntrySurvivesTheRoundTrip() {
        let capture = PendingCapture(rawText: "Materi yang dibagikan.", sourceType: .text)
        #expect(CaptureQueue.enqueue(capture))

        let stored = CaptureQueue.all()
        #expect(stored.count == 1)
        #expect(stored.first?.id == capture.id)
        #expect(stored.first?.rawText == capture.rawText)
        #expect(stored.first?.sourceType == .text)
    }

    /// Order matters: material is processed in the order it was shared.
    @Test func severalCapturesKeepTheirOrder() {
        let first = PendingCapture(rawText: "Yang pertama dibagikan.", sourceType: .text)
        let second = PendingCapture(rawText: "Yang kedua dibagikan.", sourceType: .screenshot)
        CaptureQueue.enqueue(first)
        CaptureQueue.enqueue(second)

        #expect(CaptureQueue.all().map(\.id) == [first.id, second.id])
    }

    @Test func removingOneLeavesTheRest() {
        let kept = PendingCapture(rawText: "Yang tetap di antrean.", sourceType: .text)
        let taken = PendingCapture(rawText: "Yang sudah jadi catatan.", sourceType: .text)
        CaptureQueue.enqueue(kept)
        CaptureQueue.enqueue(taken)

        CaptureQueue.remove(id: taken.id)
        #expect(CaptureQueue.all().map(\.id) == [kept.id])
    }

    @Test func theSourceURLSurvivesTheRoundTrip() throws {
        let url = try #require(URL(string: "https://example.com/artikel"))
        CaptureQueue.enqueue(
            PendingCapture(rawText: "Materi dari web.", sourceType: .text, sourceURL: url)
        )
        #expect(CaptureQueue.all().first?.sourceURL == url)
    }

    // MARK: - The failure the share sheet used to lie about

    /// `enqueue` reports whether the entry is really there, and this is what
    /// `ShareViewController` now checks before saying "Tersimpan di littlebrain".
    @Test func enqueueReportsSuccessWhenTheEntryIsReallyThere() {
        let capture = PendingCapture(rawText: "Materi yang tersimpan.", sourceType: .text)
        #expect(CaptureQueue.enqueue(capture))
        #expect(CaptureQueue.all().contains { $0.id == capture.id })
    }

    // MARK: - A queue that cannot be read

    /// The recovery is right — a queue that cannot be decoded would block
    /// every future capture — but it used to happen in silence.
    @Test func anUnreadableQueueIsClearedAndReported() throws {
        let defaults = try #require(AppGroup.defaults)
        defaults.set(Data("bukan JSON".utf8), forKey: "pendingCaptures")

        #expect(CaptureQueue.all().isEmpty)
        #expect(CaptureQueue.didDropQueue, "pengguna harus bisa diberi tahu")

        // And the next capture works, rather than hitting the same bad blob.
        let capture = PendingCapture(rawText: "Materi sesudah antrean rusak.", sourceType: .text)
        #expect(CaptureQueue.enqueue(capture))
        #expect(CaptureQueue.all().map(\.id) == [capture.id])
    }

    /// Told once, not on every launch.
    @Test func theDropIsReportedOnceAndThenForgotten() throws {
        let defaults = try #require(AppGroup.defaults)
        defaults.set(Data("bukan JSON".utf8), forKey: "pendingCaptures")
        _ = CaptureQueue.all()
        #expect(CaptureQueue.didDropQueue)

        CaptureQueue.acknowledgeDroppedQueue()
        #expect(!CaptureQueue.didDropQueue)
    }

    /// An ordinary empty queue is not a dropped one.
    @Test func anEmptyQueueRaisesNothing() {
        #expect(CaptureQueue.all().isEmpty)
        #expect(!CaptureQueue.didDropQueue)
    }
}
