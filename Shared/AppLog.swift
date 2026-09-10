//
//  AppLog.swift
//  littlebrain
//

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
}
