//
//  SettingsView.swift
//  littlebrain
//

import SwiftUI
import SwiftData
import Translation
import UserNotifications

/// What the user gets to decide (3F.3). The agent works inside these limits
/// and may suggest changing them, but never changes them itself (3F.2).
struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @State private var notificationsPerDay = ReviewSettings.notificationsPerDay
    @State private var cardsPerSession = ReviewSettings.cardsPerSession
    @State private var deliveryHours = ReviewSettings.deliveryHours
    @State private var isPaused = ReviewSettings.isPaused

    /// The same key the app root observes, so picking here redraws everything
    /// at once. Only the app's own text moves — cards keep the language of the
    /// material they came from.
    @AppStorage(ReviewSettings.interfaceLanguageKey, store: AppGroup.defaults)
    private var interfaceLanguage: InterfaceLanguage = .system

    #if DEBUG
    @AppStorage(ReviewSettings.debugToolsKey, store: AppGroup.defaults)
    private var debugToolsEnabled = false
    #endif

    /// Nil until read, so nothing flashes a warning it may take back. Re-read
    /// when the app comes forward: the usual way this changes is the user
    /// leaving for the Settings app and coming back.
    @State private var permission: NotificationService.ReminderPermission?
    @Environment(\.scenePhase) private var scenePhase

    // The language pack. Indonesian material is translated before the model
    // reads it, so without this nothing gets cards at all — and the pack is
    // authorised per install, so a reinstall silently switches it back off.
    @State private var translationReadiness: TranslationService.Readiness?
    @State private var showTranslator = false
    private let materialLanguage = Locale.Language(identifier: "id")

    /// Apple's sheet needs something to show. A sentence about the app rather
    /// than a lorem line, since the user reads it.
    private let sampleText = "Paket bahasa ini dipakai untuk membaca materi berbahasa Indonesia."

    var body: some View {
        List {
            // First, because every control under it depends on this being
            // settled. Placed here rather than in `ReviewView` because that
            // screen only ever offers it once, before iOS has been asked —
            // and the state worth warning about is the one that comes after.
            if let permission, permission != .granted {
                Section {
                    switch permission {
                    case .canAsk:
                        Text("Pengingat belum dinyalakan, jadi kartunya menunggu tanpa ada yang memberitahumu.")
                            .font(.callout)
                        Button("Nyalakan pengingat") { Task { await ask() } }
                    case .mustOpenSettings:
                        Text("Notifikasi untuk littlebrain dimatikan, jadi pengaturan di bawah ini belum berpengaruh. Nyalakan lewat Pengaturan iOS.")
                            .font(.callout)
                        // iOS will not show the prompt a second time, so the
                        // Settings app is the only way back.
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            Link("Buka Pengaturan iOS", destination: url)
                        }
                    case .granted:
                        EmptyView()
                    }
                }
            }

            Section {
                Toggle("Jeda pengingat", isOn: $isPaused)
                    .onChange(of: isPaused) { _, paused in
                        ReviewSettings.isPaused = paused
                        applyToReminders()
                    }
            } footer: {
                Text("Kartu tetap menunggu, cuma tidak ada yang mengingatkan.")
            }

            Section {
                Stepper(
                    "Pengingat per hari: \(notificationsPerDay)",
                    value: $notificationsPerDay,
                    in: ReviewSettings.notificationsPerDayRange
                )
                .onChange(of: notificationsPerDay) { _, count in
                    ReviewSettings.notificationsPerDay = count
                    applyToReminders()
                }
            } header: {
                Text("Pengingat")
            } footer: {
                Text(notificationsPerDay == 0
                     ? "Nol berarti tidak ada notifikasi sama sekali. Review tetap bisa lewat app."
                     : "Sedikit interupsi, tapi tiap interupsi boleh panjang.")
            }

            if notificationsPerDay > 0 && !isPaused {
                Section("Jam pengiriman") {
                    ForEach(0..<notificationsPerDay, id: \.self) { slot in
                        Picker("Pengingat \(slot + 1)", selection: hourBinding(slot)) {
                            ForEach(0..<24, id: \.self) { hour in
                                Text(String(format: "%02d.00", hour)).tag(hour)
                            }
                        }
                    }
                }
            }

            Section {
                Stepper(
                    "Maksimal \(cardsPerSession) kartu",
                    value: $cardsPerSession,
                    in: ReviewSettings.cardsPerSessionRange
                )
                .onChange(of: cardsPerSession) { _, count in
                    ReviewSettings.cardsPerSession = count
                }
            } header: {
                Text("Per sesi")
            } footer: {
                Text("Berlaku untuk kartu yang dikirim lewat notifikasi dan untuk latihan bebas. Di dalam app kamu tetap bisa menghabiskan semuanya.")
            }

            Section {
                Picker("Bahasa tampilan", selection: $interfaceLanguage) {
                    Text("Ikuti iOS").tag(InterfaceLanguage.system)
                    // Verbatim: a language names itself the same way whichever
                    // language is currently showing.
                    Text(verbatim: "Bahasa Indonesia").tag(InterfaceLanguage.indonesian)
                    Text(verbatim: "English").tag(InterfaceLanguage.english)
                }
                .onChange(of: interfaceLanguage) { _, _ in
                    // A reminder's text is written when it is scheduled, not
                    // when it fires, so the banners iOS is already holding
                    // still carry the old language until they are rebuilt.
                    applyToReminders()
                    WidgetRefresh.reload()
                }
            } header: {
                Text("Tampilan")
            } footer: {
                Text("Hanya mengubah teks aplikasi. Kartu tetap dalam bahasa materinya, dan yang sudah dibuat tidak ditulis ulang.")
            }

            Section {
                LabeledContent("Bahasa Indonesia") {
                    switch translationReadiness {
                    case .installed:
                        Text("Terpasang").foregroundStyle(.green)
                    case .needsDownload:
                        Text("Belum diunduh").foregroundStyle(.orange)
                    case .preparing:
                        Text("Sedang bersiap").foregroundStyle(.orange)
                    case .unsupported:
                        Text("Tidak didukung").foregroundStyle(.secondary)
                    case nil:
                        ProgressView()
                    }
                }

                if translationReadiness == .preparing {
                    Button("Periksa lagi") {
                        Task {
                            translationReadiness = nil
                            translationReadiness = await TranslationService.readiness(for: materialLanguage)
                        }
                    }
                }

                if translationReadiness == .needsDownload {
                    // Only Apple's own sheet installs the pack. `prepareTranslation()`
                    // returns without error and downloads nothing — a silent no-op,
                    // measured on device (3B).
                    Button("Unduh paket bahasa") { showTranslator = true }
                }
            } header: {
                Text("Paket bahasa")
            } footer: {
                switch translationReadiness {
                case .installed:
                    Text("Materi Bahasa Indonesia diterjemahkan di perangkat sebelum dibaca model, lalu kartunya kembali ke Bahasa Indonesia. Semuanya offline.")
                case .preparing:
                    // Terukur: terjadi pada pemakaian pertama sesudah app
                    // dipasang ulang, dan pulih sendiri dalam hitungan detik.
                    Text("Paketnya sudah ada di perangkat, layanan terjemahannya yang belum siap. Ini biasa terjadi sesaat setelah app dipasang ulang, dan hilang sendiri. Tidak perlu mengunduh apa pun.")
                default:
                    Text("Model belum bisa membaca Bahasa Indonesia langsung, jadi materinya diterjemahkan dulu di perangkat. Tanpa paket ini, catatan Bahasa Indonesia tidak menghasilkan kartu. Cukup diunduh sekali.")
                }
            }

            Section {
                NavigationLink {
                    TraceView()
                } label: {
                    Label("Jejak agent", systemImage: "chart.bar.doc.horizontal")
                }
            } header: {
                Text("Agent")
            } footer: {
                Text("Untuk tiap catatan yang diproses: berapa kartu diusulkan, berapa yang lolos pemeriksaan, dan berapa lama.")
            }

            #if DEBUG
            Section {
                Toggle("Alat debug", isOn: $debugToolsEnabled)
                if debugToolsEnabled {
                    NavigationLink {
                        DebugPanelView()
                    } label: {
                        Label("Panel debug", systemImage: "hammer")
                    }
                }
            } header: {
                Text("Pengembangan")
            } footer: {
                Text("Kalau dimatikan, panel debug dan tombol demo di halaman catatan ikut hilang, jadi app-nya persis seperti yang dipakai orang.")
            }
            #endif
        }
        .navigationTitle("Pengaturan")
        .task { translationReadiness = await TranslationService.readiness(for: materialLanguage) }
        .task { await readPermission() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await readPermission() }
        }
        .translationPresentation(isPresented: $showTranslator, text: sampleText)
        .onChange(of: showTranslator) { _, shown in
            // Apple's sheet carries the download button. Re-check once it
            // closes rather than assuming the user went through with it.
            guard !shown else { return }
            Task { translationReadiness = await TranslationService.readiness(for: materialLanguage) }
        }
    }

    /// Rebuilds the reminders so a setting means something the moment it is
    /// changed.
    ///
    /// Written into `ReviewSettings` alone, none of these settings touched
    /// what iOS is already holding: today's banners are pending inside the
    /// system, so "Jeda pengingat" left them to fire anyway, dropping the
    /// count to zero did not remove them, and a new hour applied only from the
    /// next launch. `reschedule` is what makes any of it real, and it reads
    /// every one of these settings itself.
    private func readPermission() async {
        permission = NotificationService.permission(for: await NotificationService.authorizationStatus())
    }

    /// Asking is not scheduling: every earlier reschedule returned early on a
    /// permission that did not exist, and nothing asks again until the app
    /// next comes forward.
    private func ask() async {
        _ = await NotificationService.requestAuthorization()
        await readPermission()
        applyToReminders()
    }

    private func applyToReminders() {
        let cards = (try? context.fetch(FetchDescriptor<Card>())) ?? []
        Task { await NotificationService.reschedule(for: cards) }
    }

    private func hourBinding(_ slot: Int) -> Binding<Int> {
        Binding(
            get: { deliveryHours.indices.contains(slot) ? deliveryHours[slot] : 12 },
            set: { hour in
                guard deliveryHours.indices.contains(slot) else { return }
                deliveryHours[slot] = hour
                ReviewSettings.deliveryHours = deliveryHours
                applyToReminders()
            }
        )
    }
}

#Preview {
    SettingsView()
}
