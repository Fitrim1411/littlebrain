//
//  AppLog.swift
//  littlebrain
//

import Foundation
import OSLog

/// Technical logs (15H.1). Never log note content or card text — IDs, counts
/// and lengths only.
/// `nonisolated` because logging happens off the main actor too: OCR, the
/// share extension, and later the agent.
nonisolated enum AppLog {
    private static let subsystem = "com.fitrimaharani.meboost"

    static let capture = Logger(subsystem: subsystem, category: "capture")
    static let agent = Logger(subsystem: subsystem, category: "agent")
    static let scheduler = Logger(subsystem: subsystem, category: "scheduler")
    static let queue = Logger(subsystem: subsystem, category: "queue")
    static let notif = Logger(subsystem: subsystem, category: "notification")
    static let verifier = Logger(subsystem: subsystem, category: "verifier")

    /// A note or card id, shortened and marked public for a log line.
    ///
    /// Rule 16 permits ids — it is note *content* that must never be logged —
    /// but OSLog redacts every non-numeric interpolation unless told not to,
    /// so `note=\(noteID)` read back from a device as `note=<private>` and no
    /// line could be tied to the note it was about. Measured on a real run:
    /// every one of `Capture start`, `Capture done` and `Capture created`
    /// named the same note and none of them said which.
    ///
    /// Eight characters rather than thirty-six. What the id has to do here is
    /// tell one note's lines apart from another's inside a run, and a full
    /// UUID spends half the width of the log viewer saying it.
    ///
    /// Callers still write `privacy: .public` themselves: this returns a
    /// `String`, and a bare `String` is private again by default.
    static func tag(_ id: UUID) -> String {
        String(id.uuidString.prefix(8))
    }
}
