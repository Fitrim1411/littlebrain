//
//  SampleNotes.swift
//  meboost
//

import Foundation
import SwiftData
import OSLog

/// Three notes that already have cards, so the first launch is not an empty
/// screen (15E.2). Marked with a tag the user can wipe in one tap.
@MainActor
enum SampleNotes {
    /// `nonisolated` so `Note.isSample` can read it from any context.
    nonisolated static let tag = "contoh"
    private static let seededKey = "didSeedSampleNotes"

    /// Seeded once, and only into a genuinely empty store — a real capture
    /// should never find sample notes sitting next to it.
    static func insertIfNeeded(context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: seededKey) else { return }

        let existing = (try? context.fetchCount(FetchDescriptor<Note>())) ?? 1
        guard existing == 0 else {
            UserDefaults.standard.set(true, forKey: seededKey)
            return
        }

        for note in makeNotes() { context.insert(note) }
        do {
            try context.save()
            UserDefaults.standard.set(true, forKey: seededKey)
            AppLog.queue.notice("Seeded 3 sample notes")
        } catch {
            AppLog.queue.error("Sample seed failed: \(error.localizedDescription)")
        }
        #if DEBUG
        Invariants.assertInvariants(context: context)
        #endif
    }

#if DEBUG
    /// Debug panel entry: seeds the samples even when the store already has
    /// notes, so the first-run screen can be checked without reinstalling.
    static func insertForDebug(context: ModelContext) -> Int {
        // Replace rather than append: pressing the button twice used to leave
        // duplicate copies of every sample.
        let stored = (try? context.fetch(FetchDescriptor<Note>())) ?? []
        for note in stored where note.isSample { context.delete(note) }
        let notes = makeNotes()
        for note in notes { context.insert(note) }
        try? context.save()
        return notes.count
    }
#endif

    // MARK: - Content

    private static func makeNotes() -> [Note] {
        [
            Note(
                sourceType: .text,
                rawText: """
                Sistem Leitner adalah metode pengulangan berjarak yang memakai lima kotak. \
                Kartu baru masuk ke kotak satu dan ditanyakan setiap hari. Begitu kamu berhasil \
                menjawabnya, kartu naik satu kotak dan jarak munculnya melebar: tiga hari, tujuh \
                hari, empat belas hari, lalu tiga puluh hari. Kalau kamu lupa, kartu langsung \
                turun ke kotak satu berapa pun posisinya sebelumnya. Idenya sederhana: materi \
                yang sudah menempel tidak perlu sering diulang, sedangkan yang mudah lupa harus \
                muncul lagi besok. Kartu tidak pernah dibuang. Bahkan yang sudah sampai kotak \
                lima tetap muncul sebulan sekali supaya ingatannya tidak lepas.
                """,
                summary: "Cara kerja sistem Leitner",
                tags: [tag, "leitner"],
                cards: [
                    flashcard(
                        question: "Apa yang terjadi pada kartu ketika kamu lupa jawabannya?",
                        answer: "Kartu turun ke kotak satu, berapa pun kotaknya sebelumnya.",
                        explanation: "Turun langsung ke kotak satu, bukan turun satu tingkat."
                    ),
                    choice(
                        question: "Berapa jarak review kartu yang ada di kotak tiga?",
                        options: ["Tujuh hari", "Tiga hari", "Empat belas hari", "Satu hari"],
                        correct: 0,
                        explanation: "Urutan intervalnya 1, 3, 7, 14, dan 30 hari dari kotak satu sampai lima."
                    )
                ]
            ),
            Note(
                sourceType: .text,
                rawText: """
                Actor adalah tipe referensi di Swift yang melindungi state-nya dari akses \
                bersamaan. Hanya satu tugas yang boleh menyentuh isi sebuah actor pada satu \
                waktu, sehingga data race tidak mungkin terjadi tanpa perlu mengunci sendiri. \
                Karena aksesnya bisa menunggu giliran, pemanggilan dari luar actor harus memakai \
                await. Ini berbeda dari class biasa yang membiarkan banyak thread menulis ke \
                properti yang sama, berbeda dari Task yang menjalankan pekerjaan secara terpisah, \
                dan berbeda pula dari queue yang mengurutkan eksekusi. MainActor adalah actor \
                global khusus yang menjamin kodenya berjalan di thread utama, tempat seluruh \
                pembaruan tampilan harus dilakukan.
                """,
                summary: "Actor di Swift dan isolasi state",
                tags: [tag, "swift"],
                cards: [
                    choice(
                        question: "Apa itu actor di Swift?",
                        options: [
                            "Tipe yang mengisolasi state dari akses bersamaan",
                            "Fungsi yang menjalankan kode di thread terpisah",
                            "Penanda agar fungsi dapat ditunggu hasilnya",
                            "Antrian yang mengurutkan eksekusi tugas"
                        ],
                        correct: 0,
                        explanation: "Pilihan salahnya diambil dari konsep lain di materi yang sama: Task, await, dan queue."
                    ),
                    flashcard(
                        question: "Kenapa membaca properti actor dari luar harus pakai await?",
                        answer: "Karena aksesnya menunggu giliran — hanya satu tugas boleh menyentuh state actor pada satu waktu.",
                        explanation: "Menunggu giliran inilah yang membuat data race tidak mungkin terjadi."
                    )
                ]
            ),
            Note(
                sourceType: .text,
                rawText: """
                SwiftData adalah pembungkus modern di atas Core Data yang memakai makro alih-alih \
                file model visual. Entitas ditulis sebagai class Swift biasa yang ditandai @Model, \
                sehingga skema dan kode tinggal di satu tempat. Relasi dideklarasikan dengan \
                @Relationship berikut aturan hapusnya, dan pengambilan data dilakukan lewat @Query \
                yang langsung memperbarui tampilan SwiftUI ketika datanya berubah. Core Data masih \
                ada di bawahnya, jadi format penyimpanannya sama dan keduanya bisa dipakai \
                berdampingan. Yang hilang adalah editor model grafis dan sebagian kendali tingkat \
                rendah, misalnya menyusun fetch request yang rumit.
                """,
                summary: "Beda SwiftData dan Core Data",
                tags: [tag, "swiftdata"],
                cards: [
                    flashcard(
                        question: "Apa yang menggantikan file .xcdatamodeld di SwiftData?",
                        answer: "Class Swift bertanda @Model — skemanya ditulis langsung di kode.",
                        explanation: "Skema dan kode jadi satu tempat, tidak lagi terpisah di editor visual."
                    ),
                    flashcard(
                        question: "Apa fungsi @Query di SwiftData?",
                        answer: "Mengambil data dan memperbarui tampilan SwiftUI otomatis saat datanya berubah.",
                        explanation: "Tidak perlu memuat ulang sendiri setelah menyimpan."
                    )
                ]
            )
        ]
    }

    // MARK: - Card factories

    private static func flashcard(question: String, answer: String, explanation: String) -> Card {
        Card(
            format: .flashcard,
            state: .active,
            instructionsVersion: "sample",
            question: question,
            answer: answer,
            explanation: explanation,
            nextReviewAt: LeitnerScheduler.firstReviewDate()
        )
    }

    private static func choice(question: String, options: [String], correct: Int, explanation: String) -> Card {
        Card(
            format: .multipleChoice,
            state: .active,
            instructionsVersion: "sample",
            question: question,
            answer: options[correct],
            explanation: explanation,
            options: options,
            nextReviewAt: LeitnerScheduler.firstReviewDate()
        )
    }
}
