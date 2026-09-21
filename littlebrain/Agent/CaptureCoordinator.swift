//
//  CaptureCoordinator.swift
//  littlebrain
//

import SwiftData
import Foundation
import Observation
import OSLog

/// Runs the capture agent behind the user's back (15E.1).
///
/// The note is saved and on screen before this starts. Card generation takes
/// seconds — measured at 2 to 4 for a summary alone — which is far too long to
/// hold someone at a spinner for something they did not ask to wait for.
///
/// `@Observable` so the note list can show which notes are still in flight
/// without polling.
@MainActor
@Observable
final class CaptureCoordinator {
    static let shared = CaptureCoordinator()

    /// Notes currently being processed. The UI reads this to mark rows.
    private(set) var inFlight: Set<UUID> = []

    /// Where each in-flight note has got to, so the row can say which step is
    /// running rather than spinning silently for half a minute.
    private(set) var stage: [UUID: CaptureAgent.Stage] = [:]

    /// The last thing that happened, for the one note it happened to. Cleared
    /// once shown, so a failure is reported exactly once (20).
    private(set) var lastOutcome: [UUID: CaptureAgent.Outcome] = [:]

    private var tasks: [UUID: Task<Void, Never>] = [:]

    /// Notes already attempted this launch, successfully or not.
    ///
    /// Without this, a note that cannot be processed — Indonesian material
    /// with no language pack, say — is retried every single time the note
    /// list appears, not merely at launch. `HomeView.task` runs on every
    /// appearance, so returning to the list from any screen would spend
    /// another model call and show the same error again.
    ///
    /// Cleared by relaunching, which is the right moment to try again: that
    /// is when a missing language pack or a disabled Apple Intelligence may
    /// have been fixed.
    private var attempted: Set<UUID> = []

    private init() {}

    func isProcessing(_ noteID: UUID) -> Bool { inFlight.contains(noteID) }

    /// Starts generation for a note, unless it is already running.
    func process(noteID: UUID, container: ModelContainer) {
        guard tasks[noteID] == nil else { return }
        attempted.insert(noteID)
        inFlight.insert(noteID)

        stage[noteID] = .detectingLanguage

        tasks[noteID] = Task { [weak self] in
            let outcome = await CaptureAgent(container: container).run(noteID: noteID) { step in
                CaptureCoordinator.shared.stage[noteID] = step
            }
            guard let self, !Task.isCancelled else { return }
            self.finish(noteID: noteID, outcome: outcome)
        }
    }

    /// Picks up notes that have no cards and were never processed — after a
    /// crash, or a capture that arrived while the app was closed.
    func processPending(context: ModelContext) {
        let descriptor = FetchDescriptor<Note>()
        guard let notes = try? context.fetch(descriptor) else { return }

        let pending = notes.filter {
            $0.cards.isEmpty && $0.modelText.isEmpty && !$0.isSample && !attempted.contains($0.id)
        }
        for note in pending {
            process(noteID: note.id, container: context.container)
        }
        if !pending.isEmpty {
            AppLog.agent.notice("Resuming capture for \(pending.count) note(s)")
        }
    }

    func acknowledge(_ noteID: UUID) {
        lastOutcome[noteID] = nil
    }

    /// Deliberate retry, from a button rather than from appearing on screen.
    func retry(noteID: UUID, container: ModelContainer) {
        attempted.remove(noteID)
        lastOutcome[noteID] = nil
        process(noteID: noteID, container: container)
    }

#if DEBUG
    /// Tests need a coordinator that has not seen anything yet.
    func resetForTesting() {
        stage.removeAll()
        attempted.removeAll()
        lastOutcome.removeAll()
        inFlight.removeAll()
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
    }
#endif

    /// Readable label and rough progress for one note, or nil when idle.
    func progress(for noteID: UUID) -> (label: String, fraction: Double)? {
        guard let step = stage[noteID] else { return nil }
        return (step.label, step.fraction)
    }

    private func finish(noteID: UUID, outcome: CaptureAgent.Outcome) {
        inFlight.remove(noteID)
        stage[noteID] = nil
        tasks[noteID] = nil
        lastOutcome[noteID] = outcome

        switch outcome {
        case .created(let cards):
            AppLog.agent.notice("Capture created \(cards) card(s) for note=\(AppLog.tag(noteID), privacy: .public)")
        case .createdPartially(let cards, let dropped):
            AppLog.agent.notice("Capture created \(cards) card(s), dropped \(dropped) section(s)")
        case .skipped:
            AppLog.agent.notice("Capture skipped note=\(AppLog.tag(noteID), privacy: .public)")
        case .allRejected(let reason):
            AppLog.agent.notice(
                "Capture rejected every card note=\(AppLog.tag(noteID), privacy: .public) reason=\(reason?.rawValue ?? "none", privacy: .public)"
            )
        case .failed(let error):
            AppLog.agent.error("Capture failed note=\(AppLog.tag(noteID), privacy: .public): \(error.logLabel, privacy: .public)")
        }
    }
}

extension CaptureAgent.Outcome {
    /// What the user is told. Never a bare failure — each names what they can
    /// do next (20).
    var message: String {
        switch self {
        case .created(let cards):
            return .inAppLanguage("\(cards) kartu siap.")
        case .createdPartially(let cards, let dropped):
            return .inAppLanguage("\(cards) kartu siap. \(dropped) bagian terakhir belum terbaca — bagi catatannya kalau mau semuanya.")
        case .skipped(let reason):
            // The model's own sentence, already in the language of the
            // material. Translating it here would translate it twice.
            return reason
        case .allRejected(let reason):
            return "\(Self.cause(reason)). \(Self.wayForward)"
        case .failed(let error):
            return error.errorDescription ?? .inAppLanguage("Belum berhasil membuat kartu.")
        }
    }

    /// The same news, short enough for a list row.
    ///
    /// `message` is written for the note screen, where there is room to say
    /// what happened and what to do about it. In the notes list it became four
    /// lines of subtitle under one title, which buried every other note on the
    /// screen — the fix for a dead end must not create a wall.
    ///
    /// The cause survives, the instruction does not: someone scanning the list
    /// needs to know which note came up empty, and the way forward is one tap
    /// away on the note itself.
    var shortMessage: String {
        switch self {
        case .created, .createdPartially, .failed:
            return message
        case .skipped:
            return .inAppLanguage("Tidak dijadikan kartu")
        case .allRejected(let reason):
            return Self.cause(reason)
        }
    }

    /// Why nothing survived, and what to do about it.
    ///
    /// This replaced "Kartunya tidak lolos pemeriksaan", which was true and
    /// useless: it named no cause and offered no next step, on the one screen
    /// where the user has just watched twenty seconds of work produce nothing.
    ///
    /// Every line ends with something the user can actually do. "Tambah kartu"
    /// is real and one tap away on the note screen, so pointing at it is not a
    /// consolation — it is the way through.
    /// The one tap that fixes it, named because it exists: "Tambah kartu" is
    /// on the note screen and always available (20).
    /// Computed rather than stored: a `let` is resolved once, and would keep
    /// the language the app happened to launch in.
    /// Internal, like `cause`: the tests check that every rejection ends with
    /// this sentence, and matching a word inside it would pass or fail on
    /// which language the device happens to be in.
    static var wayForward: String {
        .inAppLanguage("Catatannya tetap tersimpan — buka dan tap Tambah kartu untuk membuatnya sendiri.")
    }

    /// Internal rather than private: the agent trace says the same thing, and
    /// a second wording of it would be the version nobody remembers to update.
    static func cause(_ reason: Verifier.Rejection?) -> String {
        // One wrap around the whole switch rather than sixteen inside it.
        let key: String.LocalizationValue = switch reason {
        case .answerNotInSource:
            "Jawaban yang dibuat model tidak ada di materinya"
        case .wrongLanguage:
            "Kartunya keluar dalam bahasa yang berbeda dari catatanmu"
        case .guessableAnswer:
            "Kartunya cuma bisa dijawab ya atau tidak, jadi tidak mengukur ingatan"
        case .answerRepeatsQuestion:
            "Jawabannya cuma mengulang pertanyaannya"
        case .duplicateOfExisting:
            "Kartunya sama dengan yang sudah kamu punya"
        case .duplicateWithinBatch:
            "Kartunya mengulang satu sama lain"
        case .duplicateAnswer:
            "Ada dua kartu yang pertanyaannya beda tapi jawabannya sama"
        case .questionTooLong:
            "Pertanyaannya terlalu panjang untuk muat di notifikasi"
        case .tooFewOptions, .answerNotAmongOptions, .repeatedOption:
            "Pilihan gandanya tidak lengkap"
        case .emptyField:
            "Ada kartu yang kosong"
        case .reversibleComparison:
            "Kartunya menanyakan mana yang paling besar atau mana yang lebih cepat, dan arah perbandingan seperti itu sering terbalik"
        case .quantityWithoutANumber:
            "Pertanyaannya menanyakan berapa, tapi jawabannya nama sebuah istilah, bukan angka"
        case .perishableAnswer:
            "Jawabannya berupa harga atau jam, dan itu bukan sesuatu yang perlu dihafal"
        // Not a fault, and it only ever reaches the trace: a note cannot lose
        // every card this way, so `allRejected` can never name it. Saying
        // "tidak lolos pemeriksaan" for a cap the app itself set read as the
        // guard having objected to cards it never looked at.
        case .overCardLimit:
            "Sisanya melebihi batas \(Verifier.maximumCardsPerNote) kartu per catatan"
        case .none:
            "Kartunya tidak lolos pemeriksaan"
        }
        return .inAppLanguage(key)
    }

    /// Whether the user needs to do something. A skipped note is a decision,
    /// not a problem.
    var needsAttention: Bool {
        switch self {
        case .created: return false
        // Worth showing: cards exist, but part of the material was not read.
        case .createdPartially, .skipped, .allRejected, .failed: return true
        }
    }
}
