//
//  LeitnerBoxView.swift
//  meboost
//

import SwiftUI
import SwiftData

/// The five boxes (3D, section 6), so progress is visible and it is obvious
/// which topics are still stuck in box 1.
struct LeitnerBoxView: View {
    @Query private var cards: [Card]

    var body: some View {
        NavigationStack {
            // Replaces the boxes rather than covering them; as an overlay it
            // printed on top of the five rows.
            Group {
                if active.isEmpty {
                    ContentUnavailableView(
                        "Belum ada kartu",
                        systemImage: "square.stack.3d.up",
                        description: Text("Buat kartu dari salah satu catatanmu dulu.")
                    )
                } else {
                    boxes
                }
            }
            .navigationTitle("Leitner")
        }
    }

    private var boxes: some View {
        List {
            Section {
                ForEach(LeitnerScheduler.firstBox...LeitnerScheduler.lastBox, id: \.self) { box in
                    row(for: box)
                }
            } footer: {
                Text("Kartu naik satu kotak setiap kamu mengingatnya, dan kembali ke kotak 1 kalau lupa. Kartu tidak pernah dibuang.")
            }

            // 3D asks this screen to show which topics are still stuck, not
            // just how many cards sit in each box.
            if !stuckInFirstBox.isEmpty {
                Section {
                    ForEach(stuckInFirstBox, id: \.title) { entry in
                        LabeledContent(entry.title, value: "\(entry.count) kartu")
                    }
                } header: {
                    Text("Masih di kotak 1")
                } footer: {
                    Text("Yang bertahan di sini adalah yang paling perlu kamu ulang.")
                }
            }
        }
    }

    /// Grouped by note, most stuck first.
    private var stuckInFirstBox: [(title: String, count: Int)] {
        let grouped = Dictionary(grouping: active.filter { $0.leitnerBox == LeitnerScheduler.firstBox }) {
            $0.note?.displayTitle ?? "Tanpa catatan"
        }
        return grouped
            .map { (title: $0.key, count: $0.value.count) }
            .sorted { $0.count == $1.count ? $0.title < $1.title : $0.count > $1.count }
    }

    private func row(for box: Int) -> some View {
        let count = count(inBox: box)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Kotak \(box)")
                    .font(.headline)
                Spacer()
                Text("\(count) kartu")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            ProgressView(value: Double(count), total: Double(largestBox))
                .tint(count == 0 ? .secondary : .accentColor)
            Text("Muncul lagi setelah \(intervalText(forBox: box))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var active: [Card] {
        cards.filter { $0.state == .active }
    }

    private func count(inBox box: Int) -> Int {
        active.filter { $0.leitnerBox == box }.count
    }

    /// Bars are relative to the fullest box, otherwise a handful of cards
    /// renders as five near-empty lines.
    private var largestBox: Int {
        max(1, (LeitnerScheduler.firstBox...LeitnerScheduler.lastBox).map(count(inBox:)).max() ?? 1)
    }

    private func intervalText(forBox box: Int) -> String {
        let days = LeitnerScheduler.days(forBox: box)
        return TimeScale.current == .production ? "\(days) hari" : "\(days) menit"
    }
}

#Preview {
    LeitnerBoxView()
        .modelContainer(for: [Note.self, Card.self, ReviewLog.self], inMemory: true)
}
