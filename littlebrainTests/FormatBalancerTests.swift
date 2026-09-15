//
//  FormatBalancerTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

@MainActor
@Suite("Menyeimbangkan format kartu satu catatan")
struct FormatBalancerTests {

    private func flashcard(_ question: String, _ answer: String) -> Card {
        Card(format: .flashcard, question: question, answer: answer)
    }

    private func choice(_ question: String, _ answer: String, _ options: [String]) -> Card {
        Card(format: .multipleChoice, question: question, answer: answer, options: options)
    }

    private func formats(_ cards: [Card]) -> (choice: Int, flashcard: Int) {
        (
            cards.filter { $0.format == .multipleChoice }.count,
            cards.filter { $0.format == .flashcard }.count
        )
    }

    /// What a capture run actually looks like: a first pass writes a card or
    /// two, a later pass writes more.
    ///
    /// The cards from the earlier pass used to arrive as `existing` — pool
    /// only, never rewritten — so a note of four answers could reach a target
    /// of three pickers and was handed one. They are seconds old and nobody
    /// has reviewed them; only cards from *before* the run need that
    /// protection. `CaptureAgent` now tells the two apart by id.
    @Test("Kartu dari pass sebelumnya dalam satu capture ikut bisa jadi pilihan ganda")
    func cardsFromAnEarlierPassInTheSameRunCanBecomePickers() {
        func run() -> (earlier: [Card], newest: [Card]) {
            (
                [
                    flashcard("Apa yang dipancarkan router?", "gelombang radio"),
                    flashcard("Lewat apa router menerima data?", "kabel jaringan"),
                    flashcard("Apa satuan kecepatan internet?", "megabit per detik")
                ],
                [flashcard("Apa yang menembus tembok lebih baik?", "frekuensi rendah")]
            )
        }

        let asPool = run()
        let onlyTheNewest = FormatBalancer.balance(asPool.newest, existing: asPool.earlier)

        let asMine = run()
        let wholeRun = FormatBalancer.balance(asMine.earlier + asMine.newest)

        #expect(onlyTheNewest.toChoice == 1, "batch terakhir sendirian cuma bisa mengubah dirinya")
        #expect(wholeRun.toChoice == 3, "satu jalan capture penuh mencapai target semua-kecuali-satu")
        #expect(formats(asMine.earlier + asMine.newest).flashcard == 1)
    }

    // MARK: - Naik: flashcard jadi pilihan ganda

    @Test("Tiga flashcard berjawaban pendek jadi pilihan ganda semua")
    func threeShortFlashcardsAllBecomeChoices() {
        // One, two and three words. The target for three cards is three, and
        // all three answers are close enough in length to serve as each
        // other's options, so the target is actually met.
        //
        // This expected one picker until the length rule was asked of every
        // pair rather than of the answer alone. The two that stayed
        // flashcards were not held back by the share — they were held back by
        // a ratio with no floor, where a single word made three words look
        // three times too long. That was never the intent of the rule, and
        // "flashcard melulu" is the shape it took on a real deck.
        let cards = [
            flashcard("Apa yang dipancarkan router?", "gelombang radio"),
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa satuan kecepatan internet?", "megabit per detik")
        ]

        let changed = FormatBalancer.balance(cards)

        #expect(changed.toChoice == 3)
        #expect(changed.toFlashcard == 0)
        #expect(formats(cards) == (choice: 3, flashcard: 0))
    }

    @Test("Opsinya berisi jawabannya sendiri dan cukup banyak")
    func theOptionsHoldTheAnswerAndEnoughOthers() {
        let cards = [
            flashcard("Apa yang dipancarkan router?", "gelombang radio"),
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa satuan kecepatan internet?", "megabit per detik")
        ]

        FormatBalancer.balance(cards)

        let converted = try! #require(cards.first { $0.format == .multipleChoice })
        #expect(converted.options.count >= Verifier.minimumOptions)
        #expect(converted.options.contains(converted.answer))
        // Every wrong option is another card's answer — nothing invented.
        let answers = Set(cards.map(\.answer))
        #expect(converted.options.allSatisfy { answers.contains($0) })
    }

    @Test("Lima kartu memberi empat pilihan ganda, satu flashcard tersisa")
    func fiveCardsGiveFourChoices() {
        let cards = [
            flashcard("Satu?", "alfa"),
            flashcard("Dua?", "beta"),
            flashcard("Tiga?", "gama"),
            flashcard("Empat?", "delta"),
            flashcard("Lima?", "epsilon")
        ]

        let changed = FormatBalancer.balance(cards)

        #expect(changed.toChoice == 4)
        #expect(formats(cards) == (choice: 4, flashcard: 1))
    }

    @Test("Kartu yang sudah pilihan ganda tidak disentuh")
    func aCardThatIsAlreadyAChoiceIsLeftAlone() {
        let existing = choice("Istilah mana yang berarti: X?", "Bandwidth",
                              ["Bandwidth", "Latency", "Throughput"])
        let cards = [
            existing,
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa satuan kecepatan?", "megabit per detik")
        ]

        let changed = FormatBalancer.balance(cards)

        // The target for three cards is three, so the two flashcards are
        // converted and the card that was already a picker is not reopened.
        // That last part is the whole point of this test, and it is the
        // assertion in the middle: the options it arrived with are the
        // options it leaves with, whatever happens around it.
        #expect(changed == FormatBalancer.Changed(toChoice: 2, toFlashcard: 0))
        #expect(existing.options == ["Bandwidth", "Latency", "Throughput"])
        #expect(formats(cards) == (choice: 3, flashcard: 0))
    }

    // MARK: - Turun: tidak ada lagi

    /// A note of nothing but pickers used to have one brought back down, so
    /// that something on it still asked for an answer rather than a
    /// recognition. The share replaced that rule — see
    /// `multipleChoiceTarget` — and nothing is demoted any more.
    @Test("Pilihan ganda tidak pernah diturunkan lagi")
    func nothingIsEverBroughtBackDown() {
        let cards = [
            choice("Satu?", "alfa", ["alfa", "beta", "gama", "delta"]),
            choice("Dua?", "beta", ["beta", "alfa", "gama"])
        ]

        let changed = FormatBalancer.balance(cards)

        #expect(changed.toFlashcard == 0)
        #expect(formats(cards) == (choice: 2, flashcard: 0))
        #expect(cards[1].options == ["beta", "alfa", "gama"])
    }

    // MARK: - Batas yang harus disebut

    @Test("Dua kartu belum cukup untuk pilihan ganda")
    func twoCardsCannotYetMakeAChoice() {
        // The user asked for one of each on a two-card note. It cannot be
        // built from the note's own cards: three options need the answer plus
        // two others, and a two-card note has exactly one other. Inventing the
        // third is the one thing this path refuses to do, and dropping to two
        // options makes the card a coin toss — which is what the Verifier's
        // `guessableAnswer` rule exists to throw away.
        let cards = [
            flashcard("Apa yang dipancarkan router?", "gelombang radio"),
            flashcard("Lewat apa router menerima data?", "kabel")
        ]

        let changed = FormatBalancer.balance(cards)

        #expect(changed == .nothing)
        #expect(formats(cards) == (choice: 0, flashcard: 2))
    }

    @Test("Satu kartu tidak diapa-apakan")
    func aSingleCardIsLeftAlone() {
        let cards = [flashcard("Apa yang dipancarkan router?", "gelombang radio")]
        #expect(FormatBalancer.balance(cards) == .nothing)
        #expect(cards[0].format == .flashcard)
    }

    /// Three quarters, rounded up: "25% flashcard dan 75% multiple choice".
    @Test("Targetnya tiga perempat, dibulatkan ke atas")
    func theTargetIsThreeQuartersRoundedUp() {
        #expect(FormatBalancer.multipleChoiceTarget(for: 3) == 3)
        #expect(FormatBalancer.multipleChoiceTarget(for: 4) == 3)
        #expect(FormatBalancer.multipleChoiceTarget(for: 5) == 4)
        // Never zero, whatever the arithmetic says.
        #expect(FormatBalancer.multipleChoiceTarget(for: 1) == 1)
    }

    /// Four cards and up keep a flashcard without a rule to make them: three
    /// quarters of four is three. At three cards the rounding takes the last
    /// one, which is what was asked for.
    @Test("Empat kartu menyisakan satu flashcard dengan sendirinya")
    func fourCardsKeepOneFlashcardOnTheirOwn() {
        let cards = [
            flashcard("Apa yang dipancarkan router?", "gelombang radio"),
            flashcard("Lewat apa router menerima data?", "kabel jaringan"),
            flashcard("Apa satuan kecepatan internet?", "megabit per detik"),
            flashcard("Apa yang menembus tembok?", "frekuensi rendah")
        ]

        FormatBalancer.balance(cards)

        #expect(formats(cards) == (choice: 3, flashcard: 1))
    }

    // MARK: - Kualitas opsi

    @Test("Jawaban sepanjang kalimat tidak dijadikan opsi")
    func asentenceLongAnswerIsNotMadeIntoAnOption() {
        // Exactly the failure `DefinitionCards` refused to build: a meaning is
        // a sentence, and three of them stacked in a picker is a wall of text.
        let long = "WiFi menggunakan gelombang radio untuk mengirim dan menerima data ke perangkat di sekitarnya"
        let cards = [
            flashcard("Bagaimana WiFi bekerja?", long),
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa satuan kecepatan?", "megabit per detik")
        ]

        FormatBalancer.balance(cards)

        // The long one cannot become a choice, and cannot be an option either.
        #expect(cards[0].format == .flashcard)
        for card in cards where card.format == .multipleChoice {
            #expect(!card.options.contains(long))
        }
    }

    @Test("Jawaban yang cuma potongan jawaban lain tidak jadi pengecoh")
    func anAnswerThatIsAnotherAnswerCutShortIsNotADistractor() {
        // "gelombang" is not a wrong answer to "apa yang dipancarkan router?"
        // — it is the right one, shortened. Marking it wrong teaches the
        // wrong thing.
        let cards = [
            flashcard("Apa yang dipancarkan router?", "gelombang radio"),
            flashcard("Apa bentuk sinyalnya?", "gelombang"),
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa satuan kecepatan?", "megabit per detik")
        ]

        FormatBalancer.balance(cards)

        let converted = try! #require(cards.first {
            $0.format == .multipleChoice && $0.answer == "gelombang radio"
        })
        #expect(!converted.options.contains("gelombang"))
    }

    @Test("Jawaban delapan kata masih boleh jadi opsi")
    func aneightWordAnswerIsStillAnOption() {
        // The old bound was four, and it came from a button that turns out not
        // to exist — the widget never renders options at all.
        let cards = [
            flashcard("Apa itu cache?", "penyimpanan sementara untuk data yang sering dipakai ulang"),
            flashcard("Apa itu RAM?", "memori kerja yang isinya hilang saat daya dimatikan"),
            flashcard("Apa itu disk?", "penyimpanan tetap yang bertahan setelah perangkat dimatikan")
        ]

        let changed = FormatBalancer.balance(cards)

        #expect(changed.toChoice == 3, "jawaban sepanjang ini seharusnya sudah muat")
    }

    @Test("Jawaban sepanjang definisi masih boleh jadi opsi")
    func aDefinitionLengthAnswerIsStillAnOption() {
        // Verbatim from the two device runs of 11 September, twelve to fifteen
        // words each. Every one of them was refused by the old eight-word
        // bound, and the refusal fell on the answer being converted as much as
        // on the candidates — so a note of answers like these produced no
        // picker at all, whatever else it held. An Indonesian definition does
        // not fit in eight words, and definitions are most of what the model
        // writes.
        let cards = [
            flashcard(
                "Apa itu UUID?",
                "kode 128-bit berupa rangkaian 36 karakter alfanumerik yang dijamin unik secara global"
            ),
            flashcard(
                "Apa itu Latency?",
                "waktu yang dibutuhkan satu paket data untuk sampai dari pengirim ke penerima, diukur dalam milidetik"
            ),
            flashcard(
                "Bagaimana RAM memengaruhi aplikasi yang berjalan bersamaan?",
                "RAM menentukan berapa banyak aplikasi yang dapat berjalan secara bersamaan tanpa menggesek satu sama lain."
            )
        ]

        let changed = FormatBalancer.balance(cards)

        #expect(changed.toChoice == 3, "jawaban sepanjang definisi seharusnya muat sejak bound dinaikkan ke 16")
    }

    @Test("Jawaban di tengah tidak menjamin dua opsi yang berjauhan")
    func aMiddlingAnswerDoesNotVouchForTwoOptionsFarApart() {
        // Measured on a device, then screenshotted: five words, ten words and
        // seventeen words stacked in one picker. Each candidate was within
        // the ratio *of the answer*, and the answer sat between them, so the
        // set spread to a factor of three without any single check failing.
        //
        // The ratio has to be asked of the pair that ends up side by side,
        // not of the pair that happens to include the answer.
        let long = "pendekatan dalam pengembangan kecerdasan buatan yang "
            + "menempatkan kebutuhan, nilai, dan keselamatan manusia sebagai "
            + "pusat dari perancangan teknologi"
        let cards = [
            flashcard(
                "Bagaimana HCAI memastikan transparansi?",
                "Dengan membuat keputusan atau rekomendasi yang dapat dipahami oleh pengguna"
            ),
            flashcard("Apa tujuan HCAI?", "Memperkuat kemampuan dan produktivitas manusia"),
            flashcard("Apa itu HCAI?", long)
        ]

        FormatBalancer.balance(cards)

        for card in cards where card.format == .multipleChoice {
            let lengths = card.options.map { $0.split(separator: " ").count }
            let longest = lengths.max() ?? 0
            let shortest = lengths.min() ?? 1
            #expect(
                longest <= max(shortest, FormatBalancer.optionLengthFloor)
                    * FormatBalancer.optionLengthRatio,
                "opsi terpanjang \(longest) kata di sebelah yang \(shortest) kata"
            )
        }
    }

    @Test("Opsi yang panjangnya jauh berbeda tidak dipakai")
    func anOptionOfAVeryDifferentLengthIsNotUsed() {
        // A long answer beside two short ones is guessable without reading any
        // of them, which wastes the card as surely as a yes/no question does.
        let long = "penyimpanan sementara untuk data yang sering dipakai"
        let cards = [
            flashcard("Apa itu cache?", long),
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa bentuk sinyalnya?", "radio"),
            flashcard("Apa satuan kecepatannya?", "megabit")
        ]

        FormatBalancer.balance(cards)

        for card in cards where card.format == .multipleChoice {
            let lengths = card.options.map { $0.split(separator: " ").count }
            let longest = lengths.max() ?? 0
            let shortest = lengths.min() ?? 1
            #expect(
                longest <= shortest * FormatBalancer.optionLengthRatio,
                "opsinya bisa ditebak dari panjangnya saja"
            )
        }
    }

    @Test("Opsi kembar tidak pernah terbentuk")
    func repeatedOptionsAreNeverBuilt() {
        // Two cards can answer the same thing in different words. The Verifier
        // would reject the card for `repeatedOption`; this never builds it.
        let cards = [
            flashcard("Apa yang dipancarkan router?", "gelombang radio"),
            flashcard("Sinyal apa yang dipakai?", "Gelombang Radio."),
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa satuan kecepatan?", "megabit per detik")
        ]

        FormatBalancer.balance(cards)

        for card in cards where card.format == .multipleChoice {
            let keys = card.options.map { Verifier.normalise($0) }
            #expect(Set(keys).count == keys.count)
        }
    }

    @Test("Jawaban kosong tidak jadi opsi")
    func anEmptyAnswerIsNotAnOption() {
        let cards = [
            flashcard("Satu?", "alfa"),
            flashcard("Dua?", "   "),
            flashcard("Tiga?", "gama"),
            flashcard("Empat?", "delta")
        ]

        FormatBalancer.balance(cards)

        for card in cards where card.format == .multipleChoice {
            #expect(card.options.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
        }
    }

    // MARK: - Yang dibangun harus lolos penjaganya sendiri

    @Test("Kartu hasil bentukan lolos Verifier")
    func aBuiltCardPassesTheVerifier() {
        // The balancer runs after the Verifier, so nothing re-checks its work
        // on the real path. This asserts what that skipped check would have
        // said, by sending the built card back through the whole rule set.
        let source = """
            Router memancarkan gelombang radio ke sekitarnya. Router menerima \
            data dari internet lewat kabel. Kecepatan internet diukur dalam \
            megabit per detik.
            """
        let cards = [
            flashcard("Apa yang dipancarkan router?", "gelombang radio"),
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa satuan kecepatan internet?", "megabit per detik")
        ]

        FormatBalancer.balance(cards)
        let converted = try! #require(cards.first { $0.format == .multipleChoice })

        let kept = Verifier.accept(
            [
                GeneratedCard(
                    format: .multipleChoice,
                    question: converted.question,
                    answer: converted.answer,
                    explanation: converted.explanation,
                    options: converted.options
                )
            ],
            sourceText: source,
            language: Locale.Language(identifier: "id"),
            existing: []
        )

        #expect(kept.count == 1, "kartu bentukan FormatBalancer ditolak Verifier")
    }

    // MARK: - Kartu yang sudah ada di catatan

    /// The hole this was built to close. Capture retries when the first pass
    /// keeps too few cards, and the retry used to call `balance` with only the
    /// cards it had just made. A note holding one card from the first pass and
    /// two from the second had three answers to draw on and got no picker at
    /// all, which is exactly the "cuma dapat flashcard" the user reported.
    @Test("Jawaban dari pass sebelumnya ikut jadi pengecoh")
    func answersFromAnEarlierPassCanSupplyTheOptions() {
        let earlier = [flashcard("Apa yang dipancarkan router?", "gelombang radio")]
        let fresh = [
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa satuan kecepatan internet?", "megabit")
        ]

        let changed = FormatBalancer.balance(fresh, existing: earlier)

        #expect(changed.toChoice > 0, "tiga jawaban tersedia tapi tidak ada pilihan ganda dibuat")
        let converted = fresh.first { $0.format == .multipleChoice }
        #expect(converted?.options.count == Verifier.minimumOptions)
        // The older card's answer is one of the wrong ones.
        #expect(converted?.options.contains("gelombang radio") == true)
    }

    /// Without `existing` the same two cards can build nothing. This is the
    /// before-and-after of the fix, in one test.
    @Test("Dua kartu baru saja tetap tidak cukup tanpa yang lama")
    func theSameTwoCardsAloneStillBuildNothing() {
        let fresh = [
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa satuan kecepatan internet?", "megabit")
        ]

        #expect(FormatBalancer.balance(fresh) == .nothing)
    }

    /// An older card is one the user may already have been reviewing. Counting
    /// it is fair; rewriting it is not.
    @Test("Kartu lama tidak pernah ditulis ulang")
    func anOlderCardIsNeverRewritten() {
        let earlier = [
            flashcard("Apa yang dipancarkan router?", "gelombang radio"),
            flashcard("Apa satuan kecepatan internet?", "megabit")
        ]
        let fresh = [flashcard("Lewat apa router menerima data?", "kabel")]

        FormatBalancer.balance(fresh, existing: earlier)

        #expect(formats(earlier) == (choice: 0, flashcard: 2))
    }

    /// The flashcard that survives is counted across the whole note, so a note
    /// whose only flashcard is an old one may turn every new card into a
    /// picker — and must still leave that old one alone.
    @Test("Flashcard yang tersisa boleh yang lama")
    func theSurvivingFlashcardMayBeTheOlderOne() {
        let earlier = [flashcard("Apa yang dipancarkan router?", "gelombang radio")]
        let fresh = [
            flashcard("Lewat apa router menerima data?", "kabel"),
            flashcard("Apa satuan kecepatan internet?", "megabit")
        ]

        FormatBalancer.balance(fresh, existing: earlier)

        #expect(formats(fresh + earlier) == (choice: 2, flashcard: 1))
        #expect(earlier[0].format == .flashcard)
    }

    /// A note already full of pickers, plus one more. One of them used to be
    /// brought down so the note kept a flashcard, and the card it fell on had
    /// to be the new one — an older card is one the user may already be
    /// reviewing. Nothing is demoted any more, so what is worth pinning here
    /// is that an older card is still never rewritten.
    @Test("Pilihan ganda lama juga dibiarkan apa adanya")
    func anOlderPickerIsLeftAloneAsWell() {
        let earlier = [choice("Apa yang dipancarkan router?", "gelombang radio",
                              ["gelombang radio", "kabel", "megabit"])]
        let fresh = [choice("Lewat apa router menerima data?", "kabel",
                            ["kabel", "gelombang radio", "megabit"])]

        let changed = FormatBalancer.balance(fresh, existing: earlier)

        #expect(changed == .nothing)
        #expect(fresh[0].format == .multipleChoice)
        #expect(earlier[0].format == .multipleChoice)
    }
}
