//
//  SampleNotes.swift
//  littlebrain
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

#if DEBUG
    /// Prefilled material for the stage 11 model check. Short on purpose:
    /// long enough to have a main idea worth summarising, short enough that
    /// a slow first run is not mistaken for a hang.
    static let shortMaterial = """
        RAM dan penyimpanan sering tertukar padahal fungsinya berbeda. RAM menyimpan \
        data sementara selama aplikasi berjalan, dan isinya hilang begitu perangkat \
        dimatikan. Penyimpanan menahan data secara permanen, bahkan setelah perangkat \
        mati. Itu sebabnya menambah RAM membuat perangkat sanggup menjalankan lebih \
        banyak aplikasi sekaligus, sedangkan menambah penyimpanan hanya membuatnya \
        muat menyimpan lebih banyak berkas.
        """

    /// The same material in English. Foundation Models supports 23 languages
    /// and Indonesian is not among them, so this is the version the model can
    /// actually read (3B).
    static let englishMaterial = """
        RAM and storage are often confused even though they do different jobs. RAM \
        holds data temporarily while an app is running, and its contents disappear \
        the moment the device is switched off. Storage keeps data permanently, even \
        after the device powers down. That is why adding RAM lets a device run more \
        apps at once, while adding storage only lets it hold more files.
        """
#endif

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

    /// Removes every seeded note *and the review history that belongs to it*.
    ///
    /// The history is the part that is easy to forget, and getting it wrong is
    /// invisible. `ReviewLog` is nullified rather than cascaded when its card
    /// goes, so it survives on purpose (15D.6) — which means deleting the
    /// notes by hand leaves the logs behind, still carrying their topic, still
    /// counted by `recallHistory`, still shaping what ScheduleAgent believes
    /// the user forgets. The seeded four weeks alone is 57 of them.
    ///
    /// Not debug-only, because the button that clears the samples is on the
    /// notes list where anyone can reach it.
    static func removeAll(context: ModelContext) {
        let notes = (try? context.fetch(FetchDescriptor<Note>())) ?? []
        let seeded = notes.filter(\.isSample)
        guard !seeded.isEmpty else { return }

        let removedLogs = remove(seeded, context: context)
        AppLog.queue.notice("Removed \(seeded.count) sample note(s) and \(removedLogs) log(s)")
    }

    /// Keeps one copy of each sample once iCloud brings in another (15J.5).
    ///
    /// A fresh install seeds into an empty store, and with sync a store is
    /// only empty until iCloud delivers — so a second device, or this one
    /// reinstalled, puts a second set beside the first. A copy is the same
    /// text, so the text is what matches them.
    ///
    /// The oldest stays, and every device picks the same one. Two devices each
    /// keeping their own copy would, between them, delete both.
    @discardableResult
    static func removeDuplicates(context: ModelContext) -> Int {
        let notes = (try? context.fetch(FetchDescriptor<Note>())) ?? []
        let copies = Dictionary(grouping: notes.filter(\.isSample), by: \.rawText).values.flatMap { same in
            same.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }.dropFirst()
        }
        guard !copies.isEmpty else { return 0 }

        remove(copies, context: context)
        AppLog.queue.notice("Removed \(copies.count) duplicate sample note(s)")
        return copies.count
    }

    /// Deletes notes and the review history of their cards — see `removeAll`
    /// for why the history has to go by hand.
    @discardableResult
    private static func remove(_ notes: [Note], context: ModelContext) -> Int {
        let cardIDs = Set(notes.flatMap { $0.cards.map(\.id) })
        let logs = (try? context.fetch(FetchDescriptor<ReviewLog>())) ?? []
        var removedLogs = 0
        for log in logs where cardIDs.contains(log.cardID) {
            context.delete(log)
            removedLogs += 1
        }
        for note in notes { context.delete(note) }
        try? context.save()
        return removedLogs
    }

#if DEBUG
    /// Debug panel entry: seeds the samples even when the store already has
    /// notes, so the first-run screen can be checked without reinstalling.
    static func insertForDebug(context: ModelContext) -> Int {
        // Replace rather than append: pressing the button twice used to leave
        // duplicate copies of every sample.
        //
        // Through `removeAll`, which takes the review history with it. See
        // there for why doing this by hand was a leak.
        removeAll(context: context)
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
                WiFi mengirim data lewat gelombang radio, bukan lewat kabel. Router menerima \
                data dari internet melalui kabel, lalu memancarkannya sebagai gelombang ke \
                sekitarnya, dan perangkatmu menangkapnya dengan antena kecil di dalamnya. \
                Gelombang itu bekerja di dua frekuensi utama. Frekuensi 2,4 GHz merambat lebih \
                jauh dan lebih tahan menembus tembok, tetapi lebih lambat dan lebih ramai karena \
                banyak alat lain memakainya. Frekuensi 5 GHz jauh lebih cepat, tetapi \
                jangkauannya pendek dan mudah terhalang dinding. Itu sebabnya sinyal di kamar \
                yang jauh dari router sering melemah: bukan kecepatan internetnya yang turun, \
                melainkan gelombangnya yang tidak sampai dengan utuh.
                """,
                summary: "Cara kerja WiFi",
                tags: [tag, "wifi"],
                cards: [
                    choice(
                        question: "Kenapa sinyal WiFi melemah di ruangan yang jauh dari router?",
                        options: [
                            "Gelombang radionya melemah karena jarak dan dinding",
                            "Kecepatan internet dari provider ikut menurun",
                            "Router membagi kuota ke tiap ruangan",
                            "Perangkat yang jauh diberi prioritas lebih rendah"
                        ],
                        correct: 0,
                        explanation: "Yang melemah gelombangnya, bukan kecepatan internetnya."
                    ),
                    flashcard(
                        question: "Apa bedanya frekuensi 2,4 GHz dan 5 GHz pada WiFi?",
                        answer: "2,4 GHz jangkauannya lebih jauh dan tahan menembus tembok, 5 GHz lebih cepat tapi jangkauannya pendek.",
                        explanation: "Selalu ada pertukaran antara jarak dan kecepatan."
                    )
                ]
            ),
            Note(
                sourceType: .text,
                rawText: """
                RAM dan penyimpanan sama-sama diukur dalam gigabyte, tetapi tugasnya berbeda. \
                RAM itu meja kerja: tempat data yang sedang dipakai diletakkan supaya bisa \
                diambil seketika, dan isinya hilang begitu perangkat dimatikan. Penyimpanan itu \
                lemari arsip: tempat foto, aplikasi, dan berkas disimpan permanen, tetap ada \
                meski perangkat mati. RAM jauh lebih cepat tetapi kapasitasnya kecil, sedangkan \
                penyimpanan jauh lebih besar tetapi lebih lambat diakses. Karena itu HP dengan \
                penyimpanan 512 GB tetap bisa terasa berat kalau RAM-nya kecil: lemarinya luas, \
                tetapi mejanya sempit, sehingga aplikasi harus bergantian dimuat dan ditutup.
                """,
                summary: "Beda RAM dan penyimpanan",
                tags: [tag, "perangkat"],
                cards: [
                    choice(
                        question: "Kenapa HP dengan penyimpanan besar masih bisa terasa lambat?",
                        options: [
                            "RAM-nya kecil, jadi aplikasi harus bergantian dimuat",
                            "Penyimpanannya terlalu penuh oleh foto",
                            "Prosesor ikut melambat kalau penyimpanannya besar",
                            "Data di penyimpanan hilang setiap HP dimatikan"
                        ],
                        correct: 0,
                        explanation: "Penyimpanan itu lemarinya, RAM itu mejanya. Meja sempit bikin kerja bolak-balik."
                    ),
                    flashcard(
                        question: "Apa yang terjadi pada isi RAM saat perangkat dimatikan?",
                        answer: "Hilang. RAM hanya menyimpan data selama perangkat menyala.",
                        explanation: "Itu bedanya dengan penyimpanan, yang isinya bertahan."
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
