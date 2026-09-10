//
//  LogViewerView.swift
//  littlebrain
//

import SwiftUI
import OSLog

#if DEBUG
/// The app's own logs, on the device, without Console.app (15H.3).
///
/// The reason this exists rather than "just plug in a Mac": the failures worth
/// reading happen in the extensions and in the background, minutes after
/// anyone was watching. `OSLogStore` can be read from inside the app, so the
/// evidence is available where the bug was seen.
///
/// Everything here is already content-free by construction — the logging rule
/// is IDs, counts and lengths only (16) — so showing it, and copying it, adds
/// no exposure.
struct LogViewerView: View {
    @State private var entries: [Entry] = []
    @State private var category: String = Category.all
    @State private var isLoading = false
    @State private var failure: String?
    @State private var copied = false

    struct Entry: Identifiable {
        let id = UUID()
        let date: Date
        let category: String
        let level: OSLogEntryLog.Level
        let message: String

        var tint: Color {
            switch level {
            case .error, .fault: return .red
            case .debug: return .secondary
            default: return .primary
            }
        }
    }

    private enum Category {
        static let all = "semua"
        static let known = ["capture", "agent", "scheduler", "queue", "notification", "verifier"]
    }

    var body: some View {
        List {
            Section {
                Picker("Kategori", selection: $category) {
                    Text(Category.all).tag(Category.all)
                    ForEach(Category.known, id: \.self) { Text($0).tag($0) }
                }
                Button(isLoading ? "Membaca…" : "Muat ulang") {
                    Task { await load() }
                }
                .disabled(isLoading)

                if !visible.isEmpty {
                    Button(copied ? "Tersalin" : "Salin \(visible.count) baris", action: copy)
                }
            } footer: {
                Text("Sejak \(Self.window) menit terakhir. Log aplikasi ini tidak pernah memuat isi catatan atau teks kartu — hanya ID, jumlah, dan panjang (16).")
            }

            if let failure {
                Section {
                    Label(failure, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .font(.footnote)
                }
            }

            if visible.isEmpty && !isLoading && failure == nil {
                ContentUnavailableView(
                    "Belum ada log",
                    systemImage: "text.alignleft",
                    description: Text("Lakukan sesuatu di app, lalu muat ulang.")
                )
            }

            ForEach(visible) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(entry.category)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(entry.date, format: .dateTime.hour().minute().second())
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Text(entry.message)
                        .font(.caption.monospaced())
                        .foregroundStyle(entry.tint)
                }
            }
        }
        .navigationTitle("Log")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    /// How far back to read, in minutes. Longer is slower, and the store is
    /// scanned from that position on every load.
    ///
    /// Explicitly `nonisolated`: under `SWIFT_DEFAULT_ACTOR_ISOLATION =
    /// MainActor` this would otherwise be main-actor bound, and `read()` runs
    /// off the main actor on purpose. An immutable `Int` is safe to share, so
    /// this is the isolation being stated correctly rather than suppressed.
    nonisolated private static let window = 30

    private var visible: [Entry] {
        category == Category.all ? entries : entries.filter { $0.category == category }
    }

    private func load() async {
        isLoading = true
        failure = nil
        copied = false
        defer { isLoading = false }

        do {
            entries = try await Self.read()
        } catch {
            // Reading one's own log store needs an entitlement that a
            // development build has and a sandboxed extension does not, so
            // this can genuinely fail. Say which, rather than showing nothing.
            failure = "Log tidak bisa dibaca: \(error.localizedDescription)"
            entries = []
        }
    }

    /// Off the main actor: scanning the store is not instant, and this screen
    /// stays scrollable while it runs.
    private nonisolated static func read() async throws -> [Entry] {
        try await Task.detached(priority: .userInitiated) {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let since = store.position(date: Date().addingTimeInterval(-Double(window) * 60))
            let subsystem = Bundle.main.bundleIdentifier ?? "com.fitrimaharani.meboost"

            return try store.getEntries(at: since)
                .compactMap { $0 as? OSLogEntryLog }
                .filter { $0.subsystem == subsystem }
                .map {
                    Entry(
                        date: $0.date, category: $0.category,
                        level: $0.level, message: $0.composedMessage
                    )
                }
                .reversed()
        }.value
    }

    private func copy() {
        UIPasteboard.general.string = visible
            .map { "\($0.date.formatted(.iso8601)) [\($0.category)] \($0.message)" }
            .joined(separator: "\n")
        copied = true
    }
}
#endif
