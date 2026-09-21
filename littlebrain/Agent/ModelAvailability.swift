//
//  ModelAvailability.swift
//  littlebrain
//

import Foundation
import FoundationModels

/// Whether the on-device model can be used, in this app's own terms (20).
///
/// Apple reports three separate reasons for being unavailable and they need
/// three different responses: one is permanent, one is a Settings toggle, one
/// resolves itself. Collapsing them into a single "not available" would leave
/// the user with no next step.
///
/// `nonisolated` because availability is read from the capture path too, which
/// does not run on the main actor.
nonisolated enum ModelAvailability: Equatable, Sendable {
    case ready
    /// Hardware cannot run the model. Nothing the user can do.
    case deviceNotEligible
    /// Supported, but Apple Intelligence is switched off.
    case notEnabled
    /// Switched on, weights still downloading. Resolves on its own.
    case downloading
    /// A reason added after this was written. `UnavailableReason` is not
    /// frozen, so Swift requires this case to exist.
    case unknown

    static var current: ModelAvailability {
        switch SystemLanguageModel.default.availability {
        case .available:
            return .ready
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return .deviceNotEligible
            case .appleIntelligenceNotEnabled: return .notEnabled
            case .modelNotReady: return .downloading
            @unknown default: return .unknown
            }
        }
    }

    var isReady: Bool { self == .ready }

    /// Content-free identifier for logs (16).
    var logLabel: String {
        switch self {
        case .ready: return "ready"
        case .deviceNotEligible: return "deviceNotEligible"
        case .notEnabled: return "appleIntelligenceNotEnabled"
        case .downloading: return "modelNotReady"
        case .unknown: return "unknown"
        }
    }

    var title: String {
        switch self {
        case .ready: return .inAppLanguage("Apple Intelligence siap")
        case .deviceNotEligible: return .inAppLanguage("Perangkat ini belum mendukung")
        case .notEnabled: return .inAppLanguage("Apple Intelligence belum aktif")
        case .downloading: return .inAppLanguage("Model masih diunduh")
        case .unknown: return .inAppLanguage("Model belum bisa dipakai")
        }
    }

    /// Says what happened, then what to do about it. Never a dead end.
    var message: String {
        switch self {
        case .ready:
            return .inAppLanguage("Kartu bisa dibuat otomatis.")
        case .deviceNotEligible:
            return .inAppLanguage("Kartu tetap bisa kamu buat sendiri dari halaman catatan.")
        case .notEnabled:
            return .inAppLanguage("Nyalakan di Settings > Apple Intelligence & Siri, lalu kembali ke sini.")
        case .downloading:
            return .inAppLanguage("Tunggu unduhannya selesai, lalu coba lagi. Sementara itu kartu manual tetap bisa dipakai.")
        case .unknown:
            return .inAppLanguage("Kartu tetap bisa kamu buat sendiri dari halaman catatan.")
        }
    }

    /// Only one reason is fixable from Settings; offering the button for the
    /// others would send the user somewhere that cannot help.
    var opensSettings: Bool { self == .notEnabled }
}
