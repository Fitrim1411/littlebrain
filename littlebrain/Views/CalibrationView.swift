//
//  CalibrationView.swift
//  littlebrain
//

import SwiftUI
import SwiftData
import OSLog

#if DEBUG
/// Stage 12: see the similarity numbers on your own notes, and call each tool
/// on its own (7.1).
///
/// The thresholds were calibrated against sample text. This screen exists so
/// they can be checked against the real store instead — the checklist is
/// emphatic that calibration happens now, not later.
struct CalibrationView: View {
    @Environment(\.modelContext) private var context
    @Query private var notes: [Note]

    @State private var scores: [Pair] = []
    @State private var toolOutput: String?
    @State private var runningTool: String?
    @State private var isScoring = false

    private struct Pair: Identifiable {
        let id = UUID()
        let left: String
        let right: String
        let score: Double?

        /// Which band the pair lands in, in the app's own terms.
        var verdict: (label: String, color: Color) {
            guard let score else { return ("tidak terbaca", .secondary) }
            if score >= SimilarityThreshold.duplicateNote { return ("duplikat", .red) }
            if score >= SimilarityThreshold.relatedFloor { return ("kandidat", .green) }
            return ("beda", .secondary)
        }
    }

    var body: some View {
        List {
            Section {
                LabeledContent("Catatan", value: "\(notes.count)")
                LabeledContent("Pasangan", value: "\(notes.count * (notes.count - 1) / 2)")
                Button(isScoring ? "Menghitung…" : "Hitung skor antar catatan") {
                    Task { await score() }
                }
                .disabled(isScoring || notes.count < 2)
            } header: {
                Text("Kalibrasi")
            } footer: {
                Text("Ambang: duplikat \(SimilarityThreshold.duplicateNote, format: .number.precision(.fractionLength(2))), kandidat mulai \(SimilarityThreshold.relatedFloor, format: .number.precision(.fractionLength(2))). Teks yang bukan Bahasa Inggris ditolak, bukan diberi skor — lihat 7.2.")
            }

            if !scores.isEmpty {
                Section("Skor") {
                    ForEach(scores) { pair in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(pair.score.map { String(format: "%.3f", $0) } ?? "—")
                                    .monospacedDigit()
                                    .font(.body.weight(.medium))
                                Spacer()
                                Text(pair.verdict.label)
                                    .font(.caption)
                                    .foregroundStyle(pair.verdict.color)
                            }
                            Text("\(pair.left) / \(pair.right)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                toolButton("extractContent") { _ in
                    try await ExtractContentTool(material: firstNoteText, budget: ToolBudget(limit: 6))
                        .call(arguments: .init(confirm: true))
                }
                toolButton("searchNotes") { store in
                    try await SearchNotesTool(store: store, similarity: .shared, budget: ToolBudget(limit: 6))
                        .call(arguments: .init(text: firstNoteText))
                }
                toolButton("findRelated") { store in
                    try await FindRelatedTool(store: store, similarity: .shared, excludingNoteID: nil, budget: ToolBudget(limit: 6))
                        .call(arguments: .init(text: firstNoteText))
                }
                toolButton("getReviewDue") { store in
                    try await ReviewDueTool(store: store).call(arguments: .init(limit: 20))
                }
                toolButton("getRecallHistory") { store in
                    try await RecallHistoryTool(store: store).call(arguments: .init(days: 30))
                }

                if let toolOutput {
                    Text(toolOutput)
                        .font(.caption)
                        .textSelection(.enabled)
                }
            } header: {
                Text("Tool")
            } footer: {
                Text("Tiap tool dipanggil sendiri dengan catatan pertama sebagai masukan, persis seperti yang akan dilakukan agent nanti.")
            }
        }
        .navigationTitle("Kalibrasi")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toolButton(
        _ name: String,
        run: @escaping @Sendable (NoteStore) async throws -> String
    ) -> some View {
        Button {
            Task { await callTool(name, run: run) }
        } label: {
            HStack {
                Text(name).monospaced()
                Spacer()
                if runningTool == name { ProgressView() }
            }
        }
        .disabled(runningTool != nil || notes.isEmpty)
    }

    private var firstNoteText: String {
        notes.first?.rawText ?? ""
    }

    private func callTool(
        _ name: String,
        run: @escaping @Sendable (NoteStore) async throws -> String
    ) async {
        runningTool = name
        toolOutput = nil
        defer { runningTool = nil }

        // The store is built from the container, not the view's context: a
        // tool runs off the main actor and cannot borrow this one (7).
        let store = NoteStore(modelContainer: context.container)
        do {
            toolOutput = try await run(store)
        } catch {
            toolOutput = "Gagal: \(error.localizedDescription)"
        }
    }

    private func score() async {
        isScoring = true
        defer { isScoring = false }

        let pairs = notes.map { (title: $0.displayTitle, text: $0.rawText) }
        var results: [Pair] = []
        for i in pairs.indices {
            for j in pairs.indices where j > i {
                let value = await SimilarityService.shared.similarity(pairs[i].text, pairs[j].text)
                results.append(Pair(left: pairs[i].title, right: pairs[j].title, score: value))
            }
        }
        scores = results.sorted { ($0.score ?? -1) > ($1.score ?? -1) }
    }
}
#endif
