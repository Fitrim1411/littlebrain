//
//  DebugPanelView.swift
//  littlebrain
//

import SwiftUI
import SwiftData
import Translation
import UIKit
import OSLog

#if DEBUG
extension Duration {
    /// Seconds with one decimal. Milliseconds were shown before and read as
    /// nonsense in Indonesian locale: 2299 renders as "2.299", which looks
    /// like 2.3 milliseconds rather than 2.3 seconds.
    var secondsLabel: String {
        let ms = Double(components.seconds) * 1000
            + Double(components.attoseconds) / 1_000_000_000_000_000
        return String(format: "%.1f detik", ms / 1000)
    }
}

/// Debug tools (15B.2). Moves into SettingsView at stage 9; the remaining
/// buttons are added as their stages land.
struct DebugPanelView: View {
    @Environment(\.modelContext) private var context
    @Query private var cards: [Card]
    @State private var lastAction: String?

    // Stage 11: proving the model answers at all.
    @State private var material = SampleNotes.shortMaterial
    @State private var summary: String?
    @State private var summaryError: String?
    @State private var isSummarizing = false
    @State private var elapsed: Duration?
    /// Which button produced `summary`; both write to the same field.
    @State private var summaryVia: String?
    private let provider = FoundationModelsProvider()

    // Indonesian material has to be translated before the model will read it.
    // Downloading the pack can only be triggered from a view, so it lives here
    // until stage 13 gives it a proper home in onboarding.
    @State private var translationReadiness: TranslationService.Readiness?
    @State private var downloadNote: String?
    @State private var showAppleTranslator = false
    private let indonesian = Locale.Language(identifier: "id")

    /// Same UserDefaults key as TimeScale.current. A plain @State copy goes
    /// stale — NavigationLink builds this view before the row is tapped —
    /// and @AppStorage also redraws the view when the value changes.
    @AppStorage(TimeScale.storageKey) private var scale: TimeScale = .production

    // Stage 15: loop 2, without waiting for BGAppRefreshTask — which iOS may
    // not grant for days on a fresh install.
    @State private var plan: ScheduleAgent.Plan?
    @State private var isPlanning = false

    // Stage 17: the demo has to be reachable in one tap, twice in a row.
    @State private var expectation: String?
    @State private var exported: URL?
    @State private var exportError: String?

    var body: some View {
        List {
            Section {
                let availability = provider.availability
                LabeledContent("Status") {
                    Text(availability.title)
                        .foregroundStyle(availability.isReady ? .green : .orange)
                }
                Text(availability.message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if availability.opensSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Buka Settings", destination: url)
                }

                TextEditor(text: $material)
                    .frame(minHeight: 110)
                    .font(.footnote)

                Button {
                    Task { await runSummary() }
                } label: {
                    if isSummarizing {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Sedang meringkas…")
                        }
                    } else {
                        Text("Ringkas langsung")
                    }
                }
                .disabled(isSummarizing || material.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let summary {
                    VStack(alignment: .leading, spacing: 6) {
                        if let summaryVia {
                            Text(summaryVia)
                                .font(.caption2)
                                .textCase(.uppercase)
                                .foregroundStyle(.secondary)
                        }
                        Text(summary)
                            .font(.callout)
                        if let elapsed {
                            Text(elapsed.secondsLabel)
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if let summaryError {
                    Text(summaryError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("Foundation Models")
            } footer: {
                Text("Mengirim teks apa adanya ke model, tanpa terjemahan. Materi Bahasa Indonesia akan ditolak di sini — itu memang temuannya, bukan kerusakan. Pakai tombol di bagian Terjemahan untuk jalur yang sebenarnya.")
            }

            Section {
                LabeledContent("Paket Indonesia") {
                    switch translationReadiness {
                    case .installed: Text("Terpasang").foregroundStyle(.green)
                    case .needsDownload: Text("Belum diunduh").foregroundStyle(.orange)
                    case .preparing: Text("Sedang bersiap").foregroundStyle(.orange)
                    case .unsupported: Text("Tidak didukung").foregroundStyle(.red)
                    case nil: Text("Memeriksa…").foregroundStyle(.secondary)
                    }
                }

                if translationReadiness != .installed {
                    Button("Aktifkan paket bahasa") { showAppleTranslator = true }
                }

                Button("Uji alur materi Indonesia") {
                    Task { await runIndonesianPipeline() }
                }
                .disabled(isSummarizing || translationReadiness != .installed)

                if let downloadNote {
                    Text(downloadNote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Terjemahan")
            } footer: {
                Text("Materi Indonesia ditolak model, jadi diterjemahkan ke Inggris dulu. Kartunya tetap Bahasa Indonesia. Paketnya diaktifkan lewat lembar penerjemah Apple, sekali saja, setelah itu berjalan offline.")
            }

            Section("Skala waktu") {
                Picker("Skala", selection: $scale) {
                    ForEach(TimeScale.allCases, id: \.self) { option in
                        Text(option.label).tag(option)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
                .onChange(of: scale) { _, newValue in
                    AppLog.scheduler.notice("TimeScale set to \(newValue.rawValue, privacy: .public)")
                }
            }

            Section("Interval per box") {
                ForEach(LeitnerScheduler.firstBox...LeitnerScheduler.lastBox, id: \.self) { box in
                    LabeledContent("Box \(box)") {
                        Text(intervalText(forBox: box))
                            .monospacedDigit()
                    }
                }
            }

            Section("Kartu") {
                LabeledContent("Jumlah kartu", value: "\(cards.count)")
                LabeledContent("Jatuh tempo", value: "\(dueCount)")
                ForEach(LeitnerScheduler.firstBox...LeitnerScheduler.lastBox, id: \.self) { box in
                    LabeledContent("Kotak \(box)", value: "\(count(inBox: box))")
                }
            }

            Section {
                Button("Semua kartu naik satu kotak") { answerAll(.remembered) }
                Button("Semua kartu turun ke kotak 1") { answerAll(.forgot) }
                Button("Jatuh tempokan semua sekarang", action: makeAllDue)
                Button("Majukan waktu 1 \(scale.unitName)", action: advanceOneDay)
                Button("Reset semua ke box 1", action: resetToFirstBox)
                    .foregroundStyle(.red)
            } header: {
                Text("Uji Leitner")
            } footer: {
                Text("Dua tombol teratas menjatuhtempokan seluruh kartu lalu menjawabnya lewat ReviewService yang sama seperti sesi biasa. Tekan \"naik satu kotak\" empat kali dan semua kartu sampai kotak 5. \"Jatuh tempokan\" dipakai kalau kamu mau mencoba sesi review sungguhan lewat tombol Mulai.")
            }

            Section {
                Button("Siapkan 12 kartu jatuh tempo", action: makeTwelveDue)
                    .disabled(cards.filter { $0.state == .active }.count < 12)

                Button {
                    Task { await runSchedule() }
                } label: {
                    if isPlanning {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Agent sedang memilih…")
                        }
                    } else {
                        Text("Jalankan ScheduleAgent")
                    }
                }
                .disabled(isPlanning || dueCount == 0)

                if let plan {
                    if plan.isEmpty {
                        Text("Tidak ada yang dipilih.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(plan.cards.enumerated()), id: \.element.id) { index, card in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(index + 1). \(card.question)")
                                .font(.footnote.weight(.medium))
                            Text(plan.reasons.indices.contains(index) ? plan.reasons[index] : "—")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("box \(card.leitnerBox) · \(card.topic.isEmpty ? "tanpa topik" : card.topic)")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    if let topic = plan.strugglingTopic {
                        Label("Topik bermasalah: \(topic) — seluruh kartunya diturunkan", systemImage: "arrow.down.circle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    if let topic = plan.shallowTopic {
                        Label("Hafal definisi tapi belum bisa membedakan: \(topic)", systemImage: "questionmark.circle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            } header: {
                Text("Loop 2 — penjadwalan")
            } footer: {
                Text("\(dueCount) kartu jatuh tempo sekarang. Agent hanya memilih kalau yang jatuh tempo lebih banyak daripada batas sesi (\(ReviewSettings.cardsPerSession)); di bawah itu semuanya dikirim tanpa memanggil model. Tombol ini mengabaikan jeda sehari, jadi bisa ditekan berkali-kali.")
            }

            Section {
                Button("Pasang riwayat 4 minggu", action: installSeed)

                ForEach(ScenarioBuilder.Scenario.allCases) { scenario in
                    Button(scenario.title) { buildScenario(scenario) }
                }

                if let expectation {
                    Text(expectation)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Skenario demo")
            } footer: {
                Text("Tiap tombol memasang ulang riwayat empat minggu lalu menyusun keadaan yang dibutuhkan skenarionya, jadi bisa ditekan berkali-kali dan hasilnya sama. Setelah itu jalankan ScheduleAgent di atas, dan bandingkan dengan kalimat harapan yang muncul.")
            }

            Section {
                NavigationLink {
                    TraceView()
                } label: {
                    Label("Jejak agent", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                }
                NavigationLink {
                    LogViewerView()
                } label: {
                    Label("Log", systemImage: "text.alignleft")
                }
                Button("Ekspor semuanya ke JSON", action: exportEverything)
                if let exported {
                    ShareLink(item: exported) {
                        Label("Bagikan \(exported.lastPathComponent)", systemImage: "square.and.arrow.up")
                    }
                }
                if let exportError {
                    Text(exportError)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("Lihat ke dalam")
            }

            Section("Catatan") {
                Button("Muat catatan contoh", action: loadSamples)
                NavigationLink {
                    CalibrationView()
                } label: {
                    Label("Kalibrasi & tool", systemImage: "slider.horizontal.3")
                }
            }

            Section {
                Button("Kirim notifikasi uji") {
                    Task { finish(await NotificationService.sendTestReminder(cards: dueCards)) }
                }
                Button("Kirim notifikasi polos") {
                    Task { finish(await NotificationService.sendPlainTestReminder()) }
                }
            } header: {
                Text("Notifikasi")
            } footer: {
                Text("Yang polos tidak memakai kategori kartu sama sekali, jadi tidak melibatkan extension. Dipakai untuk memisahkan mana yang bermasalah.")
            }

            if let lastAction {
                Section {
                    Text(lastAction)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Debug")
        .navigationBarTitleDisplayMode(.inline)
        .task { translationReadiness = await TranslationService.readiness(for: indonesian) }
        .translationPresentation(isPresented: $showAppleTranslator, text: material)
        .onChange(of: showAppleTranslator) { _, shown in
            // Apple's own sheet carries a download affordance. Re-check once
            // it closes, in case the pack landed that way.
            guard !shown else { return }
            Task {
                translationReadiness = await TranslationService.readiness(for: indonesian)
                downloadNote = translationReadiness == .installed
                    ? "Paket aktif. Terjemahan berjalan offline mulai sekarang."
                    : "Paket masih belum aktif. Di lembar Apple, pilih Indonesia lalu unduh bahasanya."
            }
        }
    }

    /// Timed, because "does it answer" and "does it answer fast enough to run
    /// in the background after a capture" are different questions (15E.1).
    private func runSummary() async {
        isSummarizing = true
        summary = nil
        summaryVia = nil
        summaryError = nil
        elapsed = nil
        defer { isSummarizing = false }

        let clock = ContinuousClock()
        let start = clock.now
        do {
            summary = try await provider.summarize(material, replyIn: indonesian)
            summaryVia = "Langsung, tanpa terjemahan"
            elapsed = clock.now - start
        } catch {
            summaryError = error.localizedDescription
        }
    }

    /// The whole point of the translation detour: Indonesian in, Indonesian
    /// out, with English only as an internal step the user never sees.
    private func runIndonesianPipeline() async {
        isSummarizing = true
        summary = nil
        summaryVia = nil
        summaryError = nil
        elapsed = nil
        defer { isSummarizing = false }

        let clock = ContinuousClock()
        let start = clock.now
        do {
            let english = try await TranslationService.toModelLanguage(material, from: indonesian)
            summary = try await provider.summarize(english, replyIn: indonesian)
            summaryVia = "Lewat terjemahan Indonesia → Inggris"
            elapsed = clock.now - start
        } catch {
            summaryError = error.localizedDescription
        }
    }

    /// Active only, like every other count of "due" in the app. Without the
    /// state filter this row included snoozed and rejected cards, so it read
    /// higher than the number of cards a session would ever show.
    private var dueCount: Int {
        cards.filter { $0.state == .active && LeitnerScheduler.isDue($0.nextReviewAt) }.count
    }

    private func intervalText(forBox box: Int) -> String {
        let days = LeitnerScheduler.days(forBox: box)
        switch scale {
        case .production: return "\(days) hari"
        case .debug: return "\(days) menit"
        }
    }

    /// Pulls every due date one unit closer instead of moving the clock,
    /// which the app cannot do.
    private func advanceOneDay() {
        let unit = TimeScale.current.unit
        for card in cards where card.nextReviewAt != nil {
            card.nextReviewAt = card.nextReviewAt?.addingTimeInterval(-unit)
        }
        finish("Maju 1 \(TimeScale.current.unitName). \(cards.count) kartu digeser.")
    }

    /// Walking a card from box 1 to box 5 otherwise means waiting 25 minutes
    /// even in debug scale (15I.1).
    private func makeAllDue() {
        let now = Date()
        for card in cards where card.state == .active {
            card.nextReviewAt = now
        }
        finish("\(cards.count) kartu dibuat jatuh tempo sekarang.")
    }

    private func resetToFirstBox() {
        for card in cards {
            card.leitnerBox = LeitnerScheduler.firstBox
            if card.state == .active {
                card.nextReviewAt = LeitnerScheduler.nextReviewDate(forBox: LeitnerScheduler.firstBox)
            }
        }
        finish("\(cards.count) kartu kembali ke box 1.")
    }

    private var dueCards: [Card] {
        cards.filter { $0.state == .active && LeitnerScheduler.isDue($0.nextReviewAt) }
    }

    private func count(inBox box: Int) -> Int {
        cards.filter { $0.state == .active && $0.leitnerBox == box }.count
    }

    /// One tap is one full round for every card: making them due first means
    /// the result never depends on what happened to be due beforehand — that
    /// two-step version left cards spread across different boxes. Answers go
    /// through ReviewService like any other surface, so this is not a shortcut
    /// around the single answer path (15D.4).
    private func answerAll(_ result: ReviewResult) {
        let now = Date()
        let active = cards.filter { $0.state == .active }
        for card in active {
            card.nextReviewAt = now
        }
        for card in active {
            ReviewService.recordAnswer(
                cardID: card.id,
                result: result,
                surface: .inApp,
                isScheduled: true,
                context: context
            )
        }
        let label = result == .remembered ? "naik" : "turun ke kotak 1"
        finish("\(active.count) kartu \(label).")
    }

    /// Twelve, because that is the number the stage asks for and because it is
    /// comfortably more than any session limit — the agent has to actually
    /// choose rather than send everything.
    private func makeTwelveDue() {
        let active = cards.filter { $0.state == .active }
        let now = Date()
        for (index, card) in active.enumerated() {
            // Spread across boxes and due dates so the choice has something to
            // be made on. All twelve identical would prove nothing.
            card.leitnerBox = (index % LeitnerScheduler.lastBox) + 1
            card.nextReviewAt = index < 12
                ? now.addingTimeInterval(-Double(index + 1) * TimeScale.current.unit)
                : LeitnerScheduler.nextReviewDate(forBox: card.leitnerBox, from: now)
        }
        finish("\(min(12, active.count)) kartu dijatuhtempokan, kotak diacak merata.")
    }

    private func runSchedule() async {
        isPlanning = true
        plan = nil
        defer { isPlanning = false }

        // The daily gate is cleared first: this button exists to be pressed
        // repeatedly, and silently doing nothing is the worst debug tool
        // there is.
        ScheduleAgent.lastPlannedAt = nil
        let result = await ScheduleAgent.runDaily(container: context.container)
        plan = result
        finish("ScheduleAgent memilih \(result.cards.count) kartu.")
    }

    private func installSeed() {
        expectation = nil
        finish(SeedData.install(context: context))
    }

    private func buildScenario(_ scenario: ScenarioBuilder.Scenario) {
        plan = nil
        expectation = ScenarioBuilder.build(scenario, context: context)
        finish("Skenario \(scenario.title) siap.")
    }

    private func exportEverything() {
        exportError = nil
        do {
            exported = try ExportService.write(context: context)
            finish("Ekspor JSON dibuat.")
        } catch {
            exported = nil
            exportError = "Ekspor gagal: \(error.localizedDescription)"
        }
    }

    private func loadSamples() {
        let count = SampleNotes.insertForDebug(context: context)
        finish("\(count) catatan contoh dimuat.")
    }

    private func finish(_ message: String) {
        // Explicit, so a debug action lands immediately instead of waiting on
        // autosave — otherwise "kenapa tidak berubah" is the first suspect.
        try? context.save()
        Invariants.assertInvariants(context: context)
        AppLog.scheduler.notice("Debug action: \(message, privacy: .public)")
        lastAction = message
    }
}

#Preview {
    NavigationStack {
        DebugPanelView()
    }
    .modelContainer(for: [Note.self, Card.self, ReviewLog.self], inMemory: true)
}
#endif
