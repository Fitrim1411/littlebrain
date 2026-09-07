//
//  AgentProvider.swift
//  meboost
//

import Foundation

/// The app's one way in to the model (11).
///
/// A protocol over a single implementation, for two reasons that are not
/// abstraction for its own sake: tests must run where Apple Intelligence is
/// absent, and the manual fallback path (20) needs something to stand in.
///
/// `@MainActor` because `LanguageModelSession` is not `Sendable`. Inference
/// itself runs out of process, so this does not put model work on the main
/// thread — it only pins the handle to it.
@MainActor
protocol AgentProvider {
    var availability: ModelAvailability { get }

    /// Two or three sentences, written in `language`.
    ///
    /// Output language is a parameter rather than "same as the material"
    /// because the two can differ: Indonesian material reaches the model
    /// already translated into English, yet the user must read Indonesian.
    func summarize(_ text: String, replyIn language: Locale.Language) async throws -> String
}

/// Failures stated in the app's own terms, so the UI never switches over
/// Apple's error enum and every case carries something the user can act on.
enum AgentError: LocalizedError, Equatable {
    case unavailable(ModelAvailability)
    case emptyInput
    case textTooLong
    /// The model does not speak the language of the material. It supports 23
    /// languages and Indonesian is not among them — verified on device, not
    /// assumed (3B).
    case languageNotSupported
    /// Material needs translating first, but the language pack is not
    /// downloaded — and only the user can approve that download.
    case translationUnavailable
    /// The pack is on the device, but the translation service was not ready.
    /// Kept apart from `translationUnavailable` because the advice is the
    /// opposite: wait and retry, rather than go and download something.
    case translationNotReady
    /// Apple's safety filter refused the material.
    case refused
    case busy
    /// Anything else. Carries the case name only — never the model's
    /// `debugDescription`, which can quote the material back (16).
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let availability):
            return "\(availability.title). \(availability.message)"
        case .emptyInput:
            // The one case with genuinely nothing to generate from, so it says
            // what the note is rather than pretending a retry would help (20).
            return "Catatannya belum berisi teks apa pun. Tempel materinya dulu lewat share, atau tap Tambah kartu untuk menulis kartunya sendiri."
        case .textTooLong:
            return "Teksnya terlalu panjang untuk sekali proses. Coba bagi jadi beberapa bagian."
        case .languageNotSupported:
            return "Model belum bisa membaca bahasa materi ini. Simpan catatannya, lalu buat kartunya sendiri."
        case .translationUnavailable:
            return "Paket bahasa belum diunduh. Buka Pengaturan → Paket bahasa, unduh sekali, lalu coba lagi."
        case .translationNotReady:
            return "Paket bahasanya sudah ada, layanan terjemahan yang belum siap. Tunggu sebentar lalu coba lagi."
        case .refused:
            return "Materi ini ditolak filter keamanan Apple. Kartu manual tetap bisa dipakai."
        case .busy:
            return "Model sedang menangani permintaan lain. Coba lagi sebentar."
        case .failed:
            return "Belum berhasil memproses materi ini. Coba lagi, atau buat kartu manual."
        }
    }

    /// Short, content-free label for logs.
    var logLabel: String {
        switch self {
        case .unavailable: return "unavailable"
        case .emptyInput: return "emptyInput"
        case .textTooLong: return "textTooLong"
        case .languageNotSupported: return "languageNotSupported"
        case .translationUnavailable: return "translationUnavailable"
        case .translationNotReady: return "translationNotReady"
        case .refused: return "refused"
        case .busy: return "busy"
        case .failed(let reason): return reason
        }
    }

#if DEBUG
    /// Every case, kept beside the declarations so a new one is hard to add
    /// without noticing the tests that walk this list.
    static let allForTesting: [AgentError] = [
        .unavailable(.notEnabled), .emptyInput, .textTooLong,
        .languageNotSupported, .translationUnavailable, .translationNotReady,
        .refused, .busy, .failed("decodingFailure")
    ]
#endif
}
