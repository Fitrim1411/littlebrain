//
//  SeedData.swift
//  meboost
//

import SwiftData
import Foundation
import OSLog

#if DEBUG
/// Four weeks of history that never happened (15B.3).
///
/// Every reasoning scenario in 8B depends on a *pattern* — a topic failed
/// repeatedly, a topic mastered, a topic never touched. A fresh install has
/// none, so an agent demoed on it has nothing to reason about and looks like a
/// random picker. This builds the patterns deliberately, so what the agent
/// says can be checked against what it was shown.
///
/// Debug only, and it says so: every note carries `SampleNotes.tag`, so a real
/// capture is never mistaken for seeded data and `insertIfNeeded` will not add
/// its own samples on top.
enum SeedData {
    /// What 15B.3 asks for, and what the counts are checked against.
    static let expectedNotes = 6
    static let expectedCards = 24

    /// Ages are in *days as the app currently defines them*, so a demo in
    /// debug mode compresses four weeks into twenty-eight minutes exactly like
    /// everything else (15B.1). The only dates not computed here are
    /// `nextReviewAt`, which stays with `LeitnerScheduler` like every other
    /// review date in the app (15D.3).
    private static func daysAgo(_ days: Double) -> Date {
        Date().addingTimeInterval(-days * TimeScale.current.unit)
    }

    /// Wipes anything previously seeded and lays down the full four weeks.
    /// Returns what was made, so the caller can say it rather than claim it.
    @discardableResult
    static func install(context: ModelContext) -> String {
        clear(context: context)

        var cards = 0
        var logs = 0
        for blueprint in blueprints() {
            let note = Note(
                sourceType: .text,
                rawText: blueprint.material,
                summary: blueprint.summary,
                tags: [SampleNotes.tag, blueprint.topic]
            )
            context.insert(note)

            for card in blueprint.cards {
                card.note = note
                context.insert(card)
                cards += 1
                for entry in blueprint.history(for: card) {
                    context.insert(entry)
                    logs += 1
                }
            }
        }

        try? context.save()
        Invariants.assertInvariants(context: context)
        AppLog.scheduler.notice("Seeded \(cards) cards and \(logs) logs")
        return "\(blueprints().count) catatan, \(cards) kartu, \(logs) riwayat."
    }

    /// Only what this seeded. A note the user actually saved is never touched.
    static func clear(context: ModelContext) {
        let notes = (try? context.fetch(FetchDescriptor<Note>())) ?? []
        let seeded = notes.filter { $0.tags.contains(SampleNotes.tag) }
        let seededCardIDs = Set(seeded.flatMap { $0.cards.map(\.id) })

        // Logs are nullified rather than cascaded when a card goes (15D.6), so
        // they would otherwise pile up across repeated seeds and quietly skew
        // the very history this exists to control.
        let logs = (try? context.fetch(FetchDescriptor<ReviewLog>())) ?? []
        for log in logs where seededCardIDs.contains(log.cardID) {
            context.delete(log)
        }
        for note in seeded { context.delete(note) }
        try? context.save()
    }

    // MARK: - The patterns

    /// One note, its cards, and how each card's history should read.
    private struct Blueprint {
        let topic: String
        let summary: String
        let material: String
        let cards: [Card]
        /// Results oldest-first, per card index. `nil` means never reviewed.
        let results: (Int) -> [(daysAgo: Double, result: ReviewResult)]

        func history(for card: Card) -> [ReviewLog] {
            guard let index = cards.firstIndex(where: { $0.id == card.id }) else { return [] }
            return results(index).map { entry in
                ReviewLog(
                    cardID: card.id,
                    reviewedAt: SeedData.daysAgo(entry.daysAgo),
                    result: entry.result,
                    surface: .notification,
                    isScheduled: true,
                    topic: topic,
                    card: card
                )
            }
        }
    }

    private static func blueprints() -> [Blueprint] {
        [networking(), devices(), leitner(), memory(), photosynthesis(), spacedRepetition()]
    }

    /// 8B.2 — forgotten again and again, across different cards. The pattern
    /// the agent is supposed to read as a concept problem rather than four
    /// unlucky cards.
    private static func networking() -> Blueprint {
        Blueprint(
            topic: "jaringan",
            summary: "Latency, bandwidth, dan throughput",
            material: """
                Latency adalah waktu yang dibutuhkan satu paket data untuk sampai dari \
                pengirim ke penerima, diukur dalam milidetik. Bandwidth adalah jumlah data \
                yang bisa dikirim per satuan waktu, diukur dalam megabit per detik. \
                Throughput adalah jumlah yang benar-benar sampai, dan hampir selalu lebih \
                kecil daripada bandwidth karena ada tabrakan, antrean, dan pengiriman ulang.
                """,
            cards: [
                flashcard("Apa yang diukur oleh latency?",
                          "Waktu satu paket data sampai dari pengirim ke penerima.",
                          "Diukur dalam milidetik, bukan dalam megabit.", box: 1),
                flashcard("Kenapa throughput hampir selalu di bawah bandwidth?",
                          "Karena ada tabrakan, antrean, dan pengiriman ulang.",
                          "Bandwidth itu kapasitas, throughput itu yang benar-benar sampai.", box: 1),
                choice("Satuan apa yang dipakai untuk bandwidth?",
                       ["Megabit per detik", "Milidetik", "Gigabyte", "Hertz"], 0,
                       "Bandwidth itu laju, jadi satuannya data per waktu.", box: 1),
                choice("Mana yang menjelaskan throughput?",
                       ["Jumlah yang benar-benar sampai",
                        "Kapasitas maksimum jalur",
                        "Waktu tempuh satu paket",
                        "Jumlah perangkat yang tersambung"], 0,
                       "Yang benar-benar sampai, bukan yang seharusnya bisa.", box: 1)
            ],
            results: { _ in
                // Wrong far more often than right, spread across four weeks so
                // it reads as a standing weakness rather than one bad evening.
                [(24, .forgot), (17, .forgot), (11, .remembered), (6, .forgot), (2, .forgot)]
            }
        )
    }

    /// 8B.1 — mastered. Sending three of these would fill the day with what
    /// the user already knows, which is the mistake a random picker makes.
    /// Also the footing for 8B.4: a bridge card is only allowed to lean on a
    /// topic the user has actually proven.
    private static func devices() -> Blueprint {
        Blueprint(
            topic: "perangkat",
            summary: "Beda RAM dan penyimpanan",
            material: """
                RAM menyimpan data sementara selama aplikasi berjalan, dan isinya hilang \
                begitu perangkat dimatikan. Penyimpanan menahan data secara permanen, bahkan \
                setelah perangkat mati. Menambah RAM membuat perangkat sanggup menjalankan \
                lebih banyak aplikasi sekaligus, sedangkan menambah penyimpanan hanya membuat \
                perangkat muat menyimpan lebih banyak berkas.
                """,
            cards: [
                flashcard("Apa yang terjadi pada isi RAM saat perangkat dimatikan?",
                          "Hilang. RAM hanya menyimpan data selama ada daya.",
                          "Itu bedanya dengan penyimpanan, yang isinya bertahan.", box: 5),
                flashcard("Apa yang didapat perangkat dari menambah RAM?",
                          "Sanggup menjalankan lebih banyak aplikasi sekaligus.",
                          "Menambah penyimpanan hanya menambah muatan berkas.", box: 5),
                choice("Kenapa perangkat berpenyimpanan besar masih bisa terasa lambat?",
                       ["RAM-nya kecil, aplikasi harus bergantian dimuat",
                        "Penyimpanannya terlalu penuh oleh foto",
                        "Prosesor melambat kalau penyimpanan besar",
                        "Data penyimpanan hilang tiap perangkat mati"], 0,
                       "Penyimpanan itu lemarinya, RAM itu mejanya.", box: 4),
                choice("Mana yang bertahan setelah perangkat dimatikan?",
                       ["Isi penyimpanan", "Isi RAM", "Keduanya", "Tidak ada"], 0,
                       "Permanen versus sementara, itu satu-satunya bedanya di sini.", box: 5)
            ],
            results: { _ in
                [(26, .remembered), (19, .remembered), (12, .remembered),
                 (5, .remembered), (1, .remembered)]
            }
        )
    }

    /// Never reviewed at all. The agent has no footing on these, which is its
    /// own kind of priority — and a different one from "often forgotten".
    private static func leitner() -> Blueprint {
        Blueprint(
            topic: "leitner",
            summary: "Cara kerja sistem Leitner",
            material: """
                Sistem Leitner memakai lima kotak. Kartu baru masuk ke kotak satu dan \
                ditanyakan setiap hari. Begitu dijawab benar, kartu naik satu kotak dan jarak \
                munculnya melebar: tiga hari, tujuh hari, empat belas hari, lalu tiga puluh \
                hari. Kalau lupa, kartu langsung turun ke kotak satu berapa pun posisinya \
                sebelumnya. Kartu tidak pernah dibuang.
                """,
            cards: [
                flashcard("Apa yang terjadi pada kartu ketika kamu lupa jawabannya?",
                          "Turun ke kotak satu, berapa pun kotaknya sebelumnya.",
                          "Turun langsung ke kotak satu, bukan turun satu tingkat.", box: 1),
                flashcard("Berapa lama jarak review kartu di kotak lima?",
                          "Tiga puluh hari.",
                          "Urutannya 1, 3, 7, 14, lalu 30 hari.", box: 1),
                choice("Berapa jarak review kartu yang ada di kotak tiga?",
                       ["Tujuh hari", "Tiga hari", "Empat belas hari", "Satu hari"], 0,
                       "Interval kotak satu sampai lima: 1, 3, 7, 14, 30.", box: 1),
                choice("Apa yang terjadi pada kartu yang sudah sampai kotak lima?",
                       ["Tetap muncul sebulan sekali", "Dibuang dari sistem",
                        "Berhenti muncul selamanya", "Kembali ke kotak satu"], 0,
                       "Kartu tidak pernah dibuang, hanya melebar jaraknya.", box: 1)
            ],
            results: { _ in [] }
        )
    }

    /// 8B.3 — one card failed three times running. Asking it a fourth time in
    /// the same words is the thing the agent is meant to notice.
    private static func memory() -> Blueprint {
        Blueprint(
            topic: "memori",
            summary: "Garbage collection",
            material: """
                Garbage collection adalah proses otomatis membebaskan memori yang sudah tidak \
                dipakai. Kolektor menelusuri setiap objek yang masih bisa dijangkau program, \
                dan apa pun yang tidak terjangkau dianggap sampah. Memorinya dikembalikan ke \
                sistem. Prosesnya bisa menghentikan program sesaat, jadi bahasa yang butuh \
                waktu tanggap ketat sering menghindarinya.
                """,
            cards: [
                flashcard("Bagaimana kolektor memutuskan sebuah objek itu sampah?",
                          "Objek yang tidak bisa dijangkau lagi oleh program.",
                          "Keterjangkauan, bukan umur objeknya.", box: 1),
                flashcard("Kenapa bahasa dengan waktu tanggap ketat menghindari garbage collection?",
                          "Karena prosesnya bisa menghentikan program sesaat.",
                          "Jeda yang tidak bisa diprediksi adalah masalahnya.", box: 3),
                choice("Apa yang dilakukan kolektor pada objek yang tidak terjangkau?",
                       ["Mengembalikan memorinya ke sistem", "Menyalinnya ke penyimpanan",
                        "Menandainya sebagai hanya-baca", "Menjalankannya sekali lagi"], 0,
                       "Dibebaskan, bukan dipindahkan.", box: 3),
                choice("Apa yang ditelusuri kolektor?",
                       ["Objek yang masih bisa dijangkau program", "Semua berkas di penyimpanan",
                        "Antrean jaringan", "Daftar aplikasi terpasang"], 0,
                       "Menelusuri yang hidup, sisanya sampah.", box: 3)
            ],
            results: { index in
                // The first card is the one that keeps failing, three times in
                // a row and most recently. The rest of the topic is fine, so
                // this reads as one bad question rather than a weak concept —
                // the distinction 8B.3 turns on.
                index == 0
                    ? [(15, .forgot), (8, .forgot), (2, .forgot)]
                    : [(20, .remembered), (9, .remembered)]
            }
        )
    }

    /// 8B.9 — right on the definition, wrong when asked to tell it apart. The
    /// user recognises the words without holding the idea.
    private static func photosynthesis() -> Blueprint {
        Blueprint(
            topic: "fotosintesis",
            summary: "Fotosintesis dan respirasi",
            material: """
                Fotosintesis mengubah cahaya, air, dan karbon dioksida menjadi glukosa dan \
                oksigen. Respirasi seluler melakukan kebalikannya: memecah glukosa memakai \
                oksigen untuk melepas energi, dan menghasilkan karbon dioksida serta air. \
                Tumbuhan melakukan keduanya. Fotosintesis hanya berjalan saat ada cahaya, \
                sedangkan respirasi berjalan sepanjang waktu.
                """,
            cards: [
                flashcard("Apa yang dihasilkan fotosintesis?",
                          "Glukosa dan oksigen.",
                          "Masukannya cahaya, air, dan karbon dioksida.", box: 4),
                flashcard("Kapan respirasi seluler berjalan pada tumbuhan?",
                          "Sepanjang waktu, siang maupun malam.",
                          "Fotosintesis yang butuh cahaya, bukan respirasi.", box: 4),
                choice("Mana yang membedakan respirasi dari fotosintesis?",
                       ["Respirasi memecah glukosa, fotosintesis membentuknya",
                        "Respirasi hanya terjadi pada hewan",
                        "Keduanya menghasilkan oksigen",
                        "Respirasi butuh cahaya, fotosintesis tidak"], 0,
                       "Arahnya berlawanan: satu menyusun, satu memecah.", box: 1),
                choice("Tumbuhan di ruangan gelap sepanjang hari akan tetap melakukan apa?",
                       ["Respirasi", "Fotosintesis", "Keduanya", "Tidak keduanya"], 0,
                       "Yang berhenti tanpa cahaya cuma fotosintesis.", box: 1)
            ],
            results: { index in
                // Flashcards right, choices wrong. Same topic, same weeks.
                index < 2
                    ? [(21, .remembered), (13, .remembered), (4, .remembered)]
                    : [(21, .forgot), (13, .forgot), (4, .forgot)]
            }
        )
    }

    /// 8B.10 — nothing for forty days. Not forgotten, abandoned; and the right
    /// response is to ask rather than to bury the user in it.
    private static func spacedRepetition() -> Blueprint {
        Blueprint(
            topic: "pengulangan",
            summary: "Kenapa pengulangan berjarak bekerja",
            material: """
                Ingatan meluruh paling cepat tepat setelah belajar, lalu melambat. Mengulang \
                pada saat hampir lupa memaksa otak menariknya kembali, dan penarikan itulah \
                yang menguatkan, bukan pembacaan ulangnya. Karena itu jarak ulangan melebar \
                setiap kali berhasil: yang sudah kuat tidak perlu sering ditanya.
                """,
            cards: [
                flashcard("Apa yang sebenarnya menguatkan ingatan saat mengulang?",
                          "Penarikan kembali, bukan pembacaan ulangnya.",
                          "Usaha mengingat itu sendiri yang bekerja.", box: 2),
                flashcard("Kapan ingatan meluruh paling cepat?",
                          "Tepat setelah belajar, lalu melambat.",
                          "Karena itu ulangan pertama diberi jarak paling pendek.", box: 2),
                choice("Kenapa jarak ulangan melebar setiap kali berhasil?",
                       ["Yang sudah kuat tidak perlu sering ditanya",
                        "Supaya kartunya cepat habis",
                        "Karena kartu lama lebih sulit",
                        "Supaya notifikasinya berkurang"], 0,
                       "Melebar mengikuti kekuatan ingatannya.", box: 2),
                choice("Kapan waktu terbaik mengulang satu kartu?",
                       ["Saat hampir lupa", "Segera setelah belajar",
                        "Setelah benar-benar lupa", "Kapan saja, sama saja"], 0,
                       "Hampir lupa: cukup sulit untuk menguatkan, belum hilang.", box: 2)
            ],
            results: { _ in [(48, .remembered), (44, .remembered), (41, .remembered)] }
        )
    }

    // MARK: - Card factories

    /// `nextReviewAt` comes from `LeitnerScheduler` like every other review
    /// date in the app, so seeded cards land on the same schedule a real card
    /// would (15D.3). The box is what the seeded history implies.
    private static func flashcard(
        _ question: String, _ answer: String, _ explanation: String, box: Int
    ) -> Card {
        Card(
            format: .flashcard, state: .active, instructionsVersion: "seed",
            question: question, answer: answer, explanation: explanation,
            leitnerBox: box, nextReviewAt: LeitnerScheduler.nextReviewDate(forBox: box)
        )
    }

    private static func choice(
        _ question: String, _ options: [String], _ correct: Int, _ explanation: String, box: Int
    ) -> Card {
        Card(
            format: .multipleChoice, state: .active, instructionsVersion: "seed",
            question: question, answer: options[correct], explanation: explanation,
            options: options,
            leitnerBox: box, nextReviewAt: LeitnerScheduler.nextReviewDate(forBox: box)
        )
    }
}
#endif
