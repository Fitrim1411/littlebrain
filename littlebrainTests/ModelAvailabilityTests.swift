//
//  ModelAvailabilityTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

/// Stage 11. The model itself cannot be asserted on — it may be absent on the
/// machine running these — but the rule around it can: every state the user
/// can land in has to say what happened and offer a way forward (20).
@Suite("Ketersediaan model", .serialized)
struct ModelAvailabilityTests {
    /// Two tests below are about the wording itself rather than about a rule,
    /// so they pin the language instead of reading whatever the simulator is
    /// set to. Restored afterwards, and the suite is serialized so the two
    /// cannot overlap on the one shared preference.
    private func inIndonesian<T>(_ body: () -> T) -> T {
        let previous = ReviewSettings.interfaceLanguage
        ReviewSettings.interfaceLanguage = .indonesian
        defer { ReviewSettings.interfaceLanguage = previous }
        return body()
    }


    private static let allStates: [ModelAvailability] = [
        .ready, .deviceNotEligible, .notEnabled, .downloading, .unknown
    ]

    /// The simulator reports `.ready` and then fails every request: its model
    /// assets are absent (`com.apple.modelcatalog` has no underlying assets).
    /// So availability alone cannot gate these — the platform has to.
    ///
    /// Worth knowing beyond the tests: `.ready` is a claim, not a guarantee,
    /// which is why every call site still handles failure (20).
    private static var canActuallyRunTheModel: Bool {
        #if targetEnvironment(simulator)
        print("Dilewati — simulator melaporkan siap tetapi asetnya tidak ada.")
        return false
        #else
        return true
        #endif
    }

    @Test func everyStateExplainsItself() {
        for state in Self.allStates {
            #expect(!state.title.isEmpty, "\(state) has no title")
            #expect(!state.message.isEmpty, "\(state) has no message")
        }
    }

    /// The failing states are the ones that must not dead-end: each names
    /// something the user can still do.
    @Test func failingStatesOfferAWayForward() {
        inIndonesian {
            for state in Self.allStates where !state.isReady {
                let offersManualCards = state.message.contains("manual")
                    || state.message.contains("sendiri")
                #expect(state.opensSettings || offersManualCards,
                        "\(state) leaves the user with nothing to do")
            }
        }
    }

    /// Sending someone to Settings only helps for the one reason Settings can
    /// fix. Ineligible hardware and a running download both ignore it.
    @Test func onlyTheFixableStateSendsUserToSettings() {
        #expect(ModelAvailability.notEnabled.opensSettings)
        for state in Self.allStates where state != .notEnabled {
            #expect(!state.opensSettings, "\(state) should not offer Settings")
        }
    }

    @Test func readyIsTheOnlyUsableState() {
        #expect(ModelAvailability.ready.isReady)
        for state in Self.allStates where state != .ready {
            #expect(!state.isReady)
        }
    }

    /// Reading availability must never trap, whatever the host reports.
    /// Prints the real value so a run tells us what this machine has.
    @Test func availabilityIsReadableOnThisMachine() {
        let current = ModelAvailability.current
        print("Apple Intelligence di mesin ini: \(current) — \(current.title)")
        #expect(Self.allStates.contains(current))
    }

    /// The stage 11 definition of done: the model answers. Skips itself where
    /// Apple Intelligence is absent, so the suite still runs on any machine.
    ///
    /// Note the material is English. That is the finding, not an oversight —
    /// see `indonesianMaterialIsRejected`.
    @Test @MainActor func theModelActuallyAnswers() async throws {
        let provider = FoundationModelsProvider()
        guard Self.canActuallyRunTheModel, provider.availability.isReady else {
            print("Dilewati — model tidak bisa dijalankan di mesin ini.")
            return
        }

        let clock = ContinuousClock()
        let start = clock.now
        let summary = try await provider.summarize(SampleNotes.englishMaterial, replyIn: Locale.Language(identifier: "en"))
        let elapsed = clock.now - start

        let material = SampleNotes.englishMaterial
        print("Ringkasan (\(summary.count) huruf dari \(material.count), \(elapsed)): \(summary)")
        #expect(!summary.isEmpty)
        // Handing the material straight back is a real defect and it does
        // happen — measured on device, one run in several. It is reported
        // rather than asserted, because a quality that varies run to run
        // belongs in the evaluation, pooled across runs (15C.4), not in a
        // suite where one bad roll turns the build red and teaches everyone
        // to ignore it.
        if summary == material {
            print("PERINGATAN: ringkasan sama persis dengan materinya, model menyalin.")
        }
        // Loosely bounded rather than "shorter than the input": the material
        // here is only ~60 words, and two or three faithful sentences about it
        // can legitimately run longer. What must not happen is the model
        // rambling — that would be a real regression.
        #expect(summary.count < material.count * 2,
                "Keluarannya melebar, bukan meringkas: \(summary.count) vs \(material.count)")
    }

    /// Foundation Models supports 23 languages and Indonesian is not one of
    /// them, so material long enough to be identified is refused outright.
    /// This test pins that down: it is the constraint the whole language
    /// decision (3B) now rests on, and it must fail loudly if Apple ever
    /// adds Indonesian — that would be good news worth acting on.
    @Test @MainActor func indonesianMaterialIsRejected() async {
        let provider = FoundationModelsProvider()
        guard Self.canActuallyRunTheModel, provider.availability.isReady else {
            print("Dilewati — model tidak bisa dijalankan di mesin ini.")
            return
        }

        do {
            let summary = try await provider.summarize(SampleNotes.shortMaterial, replyIn: Locale.Language(identifier: "id"))
            Issue.record("Bahasa Indonesia sekarang diterima: \(summary)")
        } catch let error as AgentError {
            #expect(error == .languageNotSupported)
        } catch {
            Issue.record("Galat tak terduga: \(error)")
        }
    }

    @Test func errorsCarryNoMaterial() {
        #expect(AgentError.allForTesting.count == 9, "Ada case baru yang belum diuji")
        for error in AgentError.allForTesting {
            #expect(error.errorDescription?.isEmpty == false)
            // Log labels reach OSLog, so they must stay identifiers (16).
            #expect(!error.logLabel.contains(" "))
        }
    }

    /// Dua galat yang mudah tertukar, dan sarannya berlawanan: yang satu
    /// menyuruh mengunduh, yang lain menyuruh menunggu. Terukur di perangkat —
    /// layanan terjemahan melempar `notInstalled` pada pemakaian pertama
    /// sesudah app dipasang ulang, padahal paketnya ada. Menyuruh user
    /// mengunduh yang sudah dipunya adalah satu-satunya saran yang pasti
    /// tidak menolong.
    @Test func aMissingPackAndASleepingServiceSayDifferentThings() {
        inIndonesian {
            let missing = AgentError.translationUnavailable.errorDescription ?? ""
            let notReady = AgentError.translationNotReady.errorDescription ?? ""

            #expect(missing.localizedCaseInsensitiveContains("unduh"))
            #expect(!notReady.localizedCaseInsensitiveContains("unduh"),
                    "Jangan suruh mengunduh paket yang sudah terpasang")
            #expect(missing != notReady)
        }
    }
}
