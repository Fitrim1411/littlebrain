//
//  SettingsView.swift
//  meboost
//

import SwiftUI

/// What the user gets to decide (3F.3). The agent works inside these limits
/// and may suggest changing them, but never changes them itself (3F.2).
struct SettingsView: View {
    @State private var notificationsPerDay = ReviewSettings.notificationsPerDay
    @State private var cardsPerSession = ReviewSettings.cardsPerSession
    @State private var deliveryHours = ReviewSettings.deliveryHours
    @State private var isPaused = ReviewSettings.isPaused

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Jeda pengingat", isOn: $isPaused)
                        .onChange(of: isPaused) { _, paused in
                            ReviewSettings.isPaused = paused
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

                #if DEBUG
                Section("Pengembangan") {
                    NavigationLink {
                        DebugPanelView()
                    } label: {
                        Label("Panel debug", systemImage: "hammer")
                    }
                }
                #endif
            }
            .navigationTitle("Pengaturan")
        }
    }

    private func hourBinding(_ slot: Int) -> Binding<Int> {
        Binding(
            get: { deliveryHours.indices.contains(slot) ? deliveryHours[slot] : 12 },
            set: { hour in
                guard deliveryHours.indices.contains(slot) else { return }
                deliveryHours[slot] = hour
                ReviewSettings.deliveryHours = deliveryHours
            }
        )
    }
}

#Preview {
    SettingsView()
}
