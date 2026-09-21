//
//  VerifierTests.swift
//  littlebrainTests
//

import Testing
import Foundation
@testable import littlebrain

/// The guard that stands outside the model (17). These are the tests that
/// decide whether invented cards reach the user.
@Suite("Verifier")
@MainActor
struct VerifierTests {

    private let english = Locale.Language(identifier: "en")
    private let indonesian = Locale.Language(identifier: "id")

    private let source = """
        RAM holds data temporarily while an app runs, and its contents vanish when \
        the device is switched off. Storage keeps data permanently, even after the \
        device powers down. Adding RAM lets a device run more apps at once.
        """

    private func card(
        _ question: String = "What happens to RAM when the device is switched off?",
        answer: String = "Its contents vanish",
        format: GeneratedCardFormat = .flashcard,
        options: [String] = [],
        explanation: String = "RAM only holds data while there is power."
    ) -> GeneratedCard {
        GeneratedCard(
            format: format,
            question: question,
            answer: answer,
            explanation: explanation,
            options: options
        )
    }

    // MARK: - The anchor language (17.1)

    /// The bug that made the app look monolingual, kept as a test.
    ///
    /// The cards are written in the user's language; the material the model
    /// read is the English translation. Rule 1 matches words, and words do not
    /// survive translation — so every correct Indonesian card was thrown away
    /// as unsupported, and the only ones that got through were the ones the
    /// model happened to write in English. From the outside it looked like the
    /// model ignoring the language instruction. It was the guard, not the model.
    ///
    /// These two tests are the before and after. Neither needs the model or a
    /// language pack, so the guarantee holds on any machine.
    private var indonesianCard: GeneratedCard {
        card(
            "Apa yang terjadi pada isi RAM saat perangkat dimatikan?",
            answer: "Isinya hilang saat perangkat dimatikan.",
            explanation: "RAM hanya menyimpan data selama ada daya."
        )
    }

    /// The same material, translated back the way the app now does it.
    private var bilingualSource: String {
        source + """

        RAM menyimpan data sementara saat aplikasi berjalan, dan isinya hilang \
        saat perangkat dimatikan. Penyimpanan menyimpan data secara permanen, \
        bahkan setelah perangkat dimatikan.
        """
    }

    // MARK: - Yang disimpan harus yang sudah diperiksa

    /// The rules here compare options normalised; five places in the app
    /// compare them with `option == card.answer`. Storing the model's wording
    /// untouched let those two disagree, and a card that passed every rule
    /// then marked the right tap wrong.
    @Test func theOptionThatIsTheAnswerIsStoredAsTheAnswer() {
        let generated = GeneratedCard(
            format: .multipleChoice,
            question: "Berapa komponen utama MLflow yang disebutkan?",
            // Trailing full stop on the option, none on the answer: normalised
            // they match, character for character they do not.
            answer: "Empat",
            explanation: "Materinya menyebut empat komponen.",
            options: ["Empat.", " Tiga", "Lima"]
        )
        let source = "MLflow memiliki empat komponen utama. Tiga dan lima bukan jumlahnya."

        let card = try! #require(
            Verifier.accept(
                [generated], sourceText: source,
                language: Locale.Language(identifier: "id"), existing: []
            ).first
        )

        #expect(
            card.options.filter { $0 == card.answer }.count == 1,
            "jawaban dan opsinya masih dua string berbeda"
        )
        // Every option is stored trimmed, not just the matching one.
        #expect(card.options.allSatisfy { $0 == $0.trimmingCharacters(in: .whitespaces) })
        // And the answer keeps its own wording, since the notification, the
        // widget snapshot and the review feedback all show it.
        #expect(card.answer == "Empat")
    }

    @Test func anIndonesianCardIsRejectedByAnEnglishOnlyAnchor() {
        let kept = Verifier.accept([indonesianCard], sourceText: source, language: indonesian, existing: [])
        #expect(kept.isEmpty, "Kalau ini lolos, bug-nya sudah berubah bentuk")
    }

    @Test func anIndonesianCardSurvivesWhenTheMaterialIsThereInItsOwnLanguage() {
        let kept = Verifier.accept([indonesianCard], sourceText: bilingualSource, language: indonesian, existing: [])
        #expect(kept.count == 1, "Kartu Indonesia yang benar harus lolos")
    }

    /// The fix must not have bought its permissiveness by lowering the guard:
    /// an invented Indonesian card still has to be rejected.
    @Test func anInventedIndonesianCardIsStillRejected() {
        let invented = card(
            "Siapa yang merancang protokol DNS?",
            answer: "Paul Mockapetris pada tahun seribu sembilan ratus delapan puluh tiga.",
            explanation: "Bagian dari sejarah internet."
        )
        #expect(Verifier.accept([invented], sourceText: bilingualSource, language: indonesian, existing: []).isEmpty)
    }

    // MARK: - Rule 1: grounding

    @Test func aGroundedAnswerIsKept() {
        let kept = Verifier.accept([card()], sourceText: source, language: english, existing: [])
        #expect(kept.count == 1)
    }

    /// The measured failure this whole class exists for: given one word, the
    /// model produced fluent, plausible, entirely invented material (17.2).
    @Test func aninventedAnswerIsThrownAway() {
        let invented = card(
            "What does a router use to choose a path?",
            answer: "It uses IP addresses and DNS to pick the best route"
        )
        let kept = Verifier.accept([invented], sourceText: source, language: english, existing: [])
        #expect(kept.isEmpty, "Jawaban yang tidak ada di materi harus dibuang")
    }

    /// Grounding must not demand a literal copy. The model rewrites in its own
    /// words, and rejecting that would throw away correct cards.
    @Test func aRephrasedAnswerStillCounts() {
        let rephrased = card(answer: "The contents vanish once the device is switched off")
        let kept = Verifier.accept([rephrased], sourceText: source, language: english, existing: [])
        #expect(kept.count == 1, "Parafrase yang setia harus lolos")
    }

    // MARK: - Shape

    @Test func anEmptyQuestionOrAnswerIsRejected() {
        let empty = [card("", answer: "Its contents vanish"), card(answer: "   ")]
        #expect(Verifier.accept(empty, sourceText: source, language: english, existing: []).isEmpty)
    }

    /// A card that will not fit a notification banner is not usable (17).
    @Test func anOverlongQuestionIsRejected() {
        let long = card(String(repeating: "Why does RAM lose its contents? ", count: 8))
        #expect(Verifier.accept([long], sourceText: source, language: english, existing: []).isEmpty)
    }

    @Test func multipleChoiceNeedsAtLeastThreeOptions() {
        let thin = card(
            format: .multipleChoice,
            options: ["Its contents vanish", "They are kept"]
        )
        #expect(Verifier.accept([thin], sourceText: source, language: english, existing: []).isEmpty)
    }

    /// Exactly one correct answer, and the UI finds it by matching text — so
    /// the answer has to actually be among the options.
    @Test func multipleChoiceMustContainItsOwnAnswer() {
        let mismatched = card(
            format: .multipleChoice,
            options: ["They are kept", "They move to storage", "They are compressed"]
        )
        #expect(Verifier.accept([mismatched], sourceText: source, language: english, existing: []).isEmpty)
    }

    @Test func aValidMultipleChoiceCardIsKeptWithItsOptions() {
        let good = card(
            format: .multipleChoice,
            options: ["Its contents vanish", "They are kept", "They move to storage"]
        )
        let kept = Verifier.accept([good], sourceText: source, language: english, existing: [])
        #expect(kept.count == 1)
        #expect(kept.first?.options.count == 3)
    }

    /// Flashcards must not carry options, or the UI would render them as a
    /// multiple choice with no wrong answers.
    @Test func aFlashcardKeepsNoOptions() {
        let stray = card(options: ["Its contents vanish", "Something else"])
        let kept = Verifier.accept([stray], sourceText: source, language: english, existing: [])
        #expect(kept.first?.options.isEmpty == true)
    }

    // MARK: - Duplicates and limits

    @Test func aDuplicateOfAnExistingCardIsRejected() {
        let existing = Card(
            format: .flashcard,
            question: "What happens to RAM when the device is switched off?",
            answer: "Its contents vanish"
        )
        let kept = Verifier.accept([card()], sourceText: source, language: english, existing: [existing])
        #expect(kept.isEmpty)
    }

    /// Punctuation and case must not let a duplicate through.
    @Test func duplicateDetectionIgnoresPunctuationAndCase() {
        let existing = Card(
            format: .flashcard,
            question: "what happens to ram when the device is switched off",
            answer: "Its contents vanish"
        )
        let kept = Verifier.accept([card()], sourceText: source, language: english, existing: [existing])
        #expect(kept.isEmpty)
    }

    @Test func twoIdenticalCardsInOneBatchYieldOne() {
        let kept = Verifier.accept([card(), card()], sourceText: source, language: english, existing: [])
        #expect(kept.count == 1)
    }

    /// Nine differently worded questions used to share one answer here, and
    /// that fixture stopped measuring the cap the day `duplicateAnswer`
    /// arrived: nine questions with one answer are one card nine times, and
    /// the rule now says so before the cap is ever reached. Each card answers
    /// something of its own, so what survives is decided by
    /// `maximumCardsPerNote` and by nothing else.
    @Test func noMoreThanFiveCardsSurvive() {
        let asked = [
            ("What happens to RAM when the device is switched off?", "its contents vanish"),
            ("Where does an app keep working data while it runs?", "holds data temporarily"),
            ("Which memory loses everything without power?", "storage keeps permanently"),
            ("What kind of memory is temporary?", "the device switched off"),
            ("Why must unsaved work be written down before shutdown?", "powers down"),
            ("What disappears the moment a phone powers down?", "adding apps"),
            ("Which part of a device forgets on restart?", "lets it run once"),
            ("What holds information only while electricity flows?", "keeps data"),
            ("What is gone after a reboot?", "data while it runs"),
        ]
        let many = asked.map { card($0.0, answer: $0.1) }
        let kept = Verifier.accept(many, sourceText: source, language: english, existing: [])
        #expect(kept.count == Verifier.maximumCardsPerNote)
    }

    // MARK: - Rule 2: the card speaks the note's language (14)

    /// The check that would have caught 17.1 on the first run.
    ///
    /// Back then every correct Indonesian card was thrown away as
    /// `answerNotInSource`, which reads as a model wandering off topic. The
    /// cards that survived were the ones written in the wrong language — the
    /// guard was selecting for exactly what the user did not want, and the log
    /// said nothing about language at all.
    @Test func anEnglishCardOnAnIndonesianNoteIsRejected() {
        let strayEnglish = card(
            "What happens to RAM when the device is switched off?",
            answer: "Its contents vanish once the power is gone.",
            explanation: "RAM only holds data while there is power, so nothing survives."
        )
        let kept = Verifier.accept(
            [strayEnglish], sourceText: bilingualSource, language: indonesian, existing: []
        )
        #expect(kept.isEmpty, "Kartu Inggris di catatan Indonesia harus ditolak")
    }

    /// The mirror case, so the rule is not simply "reject English".
    @Test func anEnglishCardOnAnEnglishNoteIsKept() {
        let kept = Verifier.accept([card()], sourceText: source, language: english, existing: [])
        #expect(kept.count == 1)
    }

    /// Indonesian cards are full of English technical terms — `Sendable`,
    /// `actor`, `struct` — and the rule must not read those as English.
    /// Measured: ten such cards all came back `id 1.00`, Malay at 0.00.
    @Test func anIndonesianCardFullOfEnglishTermsSurvives() {
        let technical = card(
            "Apa yang ditandai protokol Sendable di Swift?",
            answer: "Tipe yang aman dikirim antar thread.",
            explanation: "Sendable adalah protokol penanda, tanpa anggota."
        )
        let material = """
            Sendable adalah protokol penanda di Swift. Ia menandai tipe yang aman \
            dikirim antar thread. Protokol penanda tidak punya anggota apa pun.
            """
        let kept = Verifier.accept(
            [technical], sourceText: material, language: indonesian, existing: []
        )
        #expect(kept.count == 1, "Istilah teknis Inggris tidak boleh membuat kartu id ditolak")
    }

    /// Too short to judge means let through, not guessed at. Guessing here
    /// would throw away correct cards, which is the damage the rule prevents.
    @Test func aCardTooShortToJudgeIsLetThrough() {
        let terse = card("Apa itu RAM?", answer: "Memori", explanation: "Sementara.")
        let material = "RAM adalah memori sementara di perangkat."
        let kept = Verifier.accept([terse], sourceText: material, language: indonesian, existing: [])
        #expect(kept.count == 1)
    }

    // MARK: - Rule 3: near-duplicates (14)

    /// The complaint this rule was built for: one piece of material about
    /// `Sendable` came back as several yes/no cards asking the same thing in
    /// slightly different words. Exact-match dedup saw nothing wrong with them.
    @Test func nearIdenticalQuestionsCollapseToOne() {
        let material = """
            Sendable adalah protokol penanda di Swift. Ia menandai tipe yang aman \
            dikirim antar thread.
            """
        let batch = [
            card("Apakah Sendable adalah protokol penanda di Swift?",
                 answer: "Ya, protokol penanda.",
                 explanation: "Protokol penanda tidak punya anggota apa pun."),
            card("Apakah Sendable merupakan protokol penanda?",
                 answer: "Ya, protokol penanda.",
                 explanation: "Protokol penanda tidak punya anggota apa pun."),
        ]
        let kept = Verifier.accept(batch, sourceText: material, language: indonesian, existing: [])
        #expect(kept.count == 1, "Dua pertanyaan yang sama harus jadi satu")
    }

    /// The other half of the guarantee, and the one that matters more: two
    /// genuinely different questions about the same material must both
    /// survive. A dedup rule that is too eager is worse than none.
    @Test func differentQuestionsAboutOneTopicAllSurvive() {
        let batch = [
            card("What happens to RAM when the device is switched off?",
                 answer: "Its contents vanish"),
            card("What does adding RAM let a device do?",
                 answer: "Run more apps at once"),
            card("How long does storage keep data?",
                 answer: "Permanently, even after the device powers down"),
        ]
        let kept = Verifier.accept(batch, sourceText: source, language: english, existing: [])
        #expect(kept.count == 3, "Tiga pertanyaan berbeda harus bertahan semua, dapat \(kept.count)")
    }

    /// The same rule against cards already on the note, not only within a batch.
    @Test func aNearDuplicateOfAnExistingCardIsRejected() {
        let existing = Card(
            format: .flashcard,
            question: "What happens to RAM when the device is switched off?",
            answer: "Its contents vanish"
        )
        let reworded = card(
            "What happens to RAM once the device is switched off again?",
            answer: "Its contents vanish"
        )
        let kept = Verifier.accept(
            [reworded], sourceText: source, language: english, existing: [existing]
        )
        #expect(kept.isEmpty)
    }

    // MARK: - The calibration itself

    /// The threshold is a measurement, so it is pinned like one. If someone
    /// changes the stopword list or the word rule, these fail before the
    /// duplicate rules quietly start throwing away correct cards.
    ///
    /// The gap the numbers leave is narrow, which is exactly why it is
    /// guarded. Overlap is arithmetic, not a model, so these hold everywhere
    /// — unlike the language rule beside them, whose numbers come from
    /// `NLLanguageRecognizer` (17.4).
    @Test func honestPairsStayWellBelowTheThreshold() {
        let goodEnglish = [
            "What happens to RAM when the device is switched off?",
            "What does adding RAM let a device do?",
            "How long does storage keep data?",
            "Which memory loses everything without power?",
            "Where does an app keep working data while it runs?",
        ]
        let goodIndonesian = [
            "Apa fungsi RAM saat aplikasi berjalan?",
            "Apa yang terjadi pada isi RAM saat perangkat dimatikan?",
            "Apa beda penyimpanan dengan RAM?",
            "Apa efek menambah RAM pada sebuah perangkat?",
        ]
        for group in [goodEnglish, goodIndonesian] {
            for i in group.indices {
                for j in group.indices where j > i {
                    let score = Verifier.questionOverlap(group[i], group[j])
                    #expect(score < Verifier.duplicateQuestionOverlap,
                            "Dua pertanyaan berbeda dinilai kembar: \(score)")
                }
            }
        }
    }

    @Test func blatantRestatementsLandAboveTheThreshold() {
        let pairs = [
            ("Apakah Sendable adalah protokol penanda di Swift?",
             "Apakah Sendable merupakan protokol penanda?"),
            ("Is Sendable a marker protocol in Swift?",
             "Is Sendable a marker protocol within Swift?"),
            ("What happens to RAM when the device is switched off?",
             "What happens to RAM once the device is switched off again?"),
        ]
        for (a, b) in pairs {
            let score = Verifier.questionOverlap(a, b)
            #expect(score >= Verifier.duplicateQuestionOverlap,
                    "Pengulangan terang-terangan lolos: \(score)")
        }
    }

    /// The rule must read the subject, not the asking. Before question words
    /// were stripped these two shared `what` and `device` and were called
    /// duplicates — the false positive that set the threshold.
    @Test func questionWordsDoNotMakeQuestionsAlike() {
        let score = Verifier.questionOverlap(
            "What happens to RAM when the device is switched off?",
            "What does adding RAM let a device do?"
        )
        #expect(score < Verifier.duplicateQuestionOverlap)
    }

    /// Stated so the limit is on the record rather than discovered later: the
    /// same fact asked from another angle is not caught, and cannot be by
    /// counting words. Fixing it needs a semantic measure that no Apple
    /// framework offers for Indonesian (17.4).
    @Test func aDifferentAngleOnOneFactIsNotCaught() {
        let score = Verifier.questionOverlap(
            "Apakah struct dengan properti Sendable ikut Sendable?",
            "Kapan sebuah struct otomatis menjadi Sendable?"
        )
        #expect(score < Verifier.duplicateQuestionOverlap,
                "Kalau ini mulai tertangkap, ambangnya turun tanpa diukur ulang")
    }

    // MARK: - Shape of what comes out

    /// Cards enter box 1 with a due date, so a saved note is reviewable
    /// immediately rather than sitting inert (6).
    @Test func keptCardsStartInBoxOneAndAreScheduled() {
        let kept = Verifier.accept([card()], sourceText: source, language: english, existing: [])
        let first = kept.first
        #expect(first?.leitnerBox == LeitnerScheduler.firstBox)
        #expect(first?.nextReviewAt != nil)
        #expect(first?.state == .active)
    }

    /// Which instructions produced a card, for tracing quality changes (15H.4).
    @Test func keptCardsRecordTheirInstructionsVersion() {
        let kept = Verifier.accept([card()], sourceText: source, language: english, existing: [])
        #expect(kept.first?.instructionsVersion.isEmpty == false)
    }

    @Test func anEmptyBatchIsFineAndYieldsNothing() {
        #expect(Verifier.accept([], sourceText: source, language: english, existing: []).isEmpty)
    }

    /// If every card is thrown away, the note is kept and the user is offered
    /// manual cards — never a dead end (20).
    @Test func everythingCanBeRejectedWithoutCrashing() {
        let junk = (0..<3).map { card("Invented question \($0)?", answer: "Something never mentioned anywhere") }
        #expect(Verifier.accept(junk, sourceText: source, language: english, existing: []).isEmpty)
    }

    // MARK: - Rule 4: an answer that can be guessed (14, EVAL.md)

    /// The rule the instructions could not enforce. Told in plain English
    /// never to write one, the model wrote six on the next run.
    @Test func aYesNoAnswerIsRejected() {
        for answer in ["Yes", "No", "Ya", "Tidak", "tidak.", "  Iya  ", "Benar"] {
            let kept = Verifier.accept(
                [card("Does RAM keep its contents without power?", answer: answer)],
                sourceText: source, language: english, existing: []
            )
            #expect(kept.isEmpty, "\(answer) lolos padahal bisa ditebak")
        }
    }

    /// Only the whole answer counts. A real answer that happens to contain
    /// "tidak" or "no" is a real answer.
    @Test func anAnswerThatMerelyContainsNoSurvives() {
        let kept = Verifier.accept(
            [card(answer: "No data survives once power is cut")],
            sourceText: source, language: english, existing: []
        )
        #expect(kept.count == 1)
    }

    // MARK: - Rule 5: options a reader can tell apart (15C.3)

    @Test func multipleChoiceWithARepeatedOptionIsRejected() {
        let kept = Verifier.accept(
            [card(
                answer: "Its contents vanish",
                format: .multipleChoice,
                options: ["Its contents vanish", "They are written to storage", "They are written to storage"]
            )],
            sourceText: source, language: english, existing: []
        )
        #expect(kept.isEmpty)
    }

    @Test func multipleChoiceWithDistinctOptionsSurvives() {
        let kept = Verifier.accept(
            [card(
                answer: "Its contents vanish",
                format: .multipleChoice,
                options: ["Its contents vanish", "They are written to storage", "They are kept permanently"]
            )],
            sourceText: source, language: english, existing: []
        )
        #expect(kept.count == 1)
    }

    // MARK: - Rule 6: the answer has to answer (14, EVAL.md)

    /// Every one of these is a real card from a device run, kept with its
    /// wording intact. Inventing examples here would prove nothing: the rule
    /// exists because of what this model actually writes.
    private let restatements: [(String, String)] = [
        ("Berapa banyak data yang dapat ditransfer per unit waktu pada bandwidth?",
         "Bandwidth adalah jumlah data yang dapat ditransfer per unit waktu."),
        ("Apakah latency adalah waktu yang dibutuhkan untuk satu paket data mencapai penerima dari pengirim?",
         "Latency adalah waktu yang dibutuhkan untuk satu paket data mencapai penerima dari pengirim."),
        ("Mengapa transfers memori ke penyimpanan jauh lebih lambat daripada memori?",
         "Transfers memori ke penyimpanan jauh lebih lambat daripada memori karena prosesnya lebih kompleks dan memakan waktu."),
        ("Mengapa sinyal Wi-Fi seringnya lemah di ruang jauh dari router?",
         "Sinyal Wi-Fi seringnya lemah di ruang jauh dari router karena gelombangnya tidak sampai ke keadaan yang utuh."),
        ("Bagaimana RAM memengaruhi jumlah aplikasi yang dapat berjalan secara bersamaan?",
         "Memungkinkan berapa banyak aplikasi yang dapat berjalan secara bersamaan.")
    ]

    /// Cards the rubric scored 11 or better. None of these may be lost.
    private let realAnswers: [(String, String)] = [
        ("What is a cache?", "A cache is a storage layer between a slow store and a fast consumer."),
        ("What happens to cached data if the source changes?", "Cached data can disagree with the source."),
        ("Where does a cache sit in a data system?", "Between a slow store and a fast consumer."),
        ("Mengapa perangkat dengan penyimpanan besar tetapi RAM kecil merasa lambat?",
         "Ketika RAM penuh, sistem memindahkan konten ke penyimpanan yang jauh lebih lambat."),
        ("Apa yang terjadi ketika RAM penuh?", "Sistem memindahkan beberapa konten ke penyimpanan."),
        ("Jenis gelombang apa yang digunakan Wi-Fi?", "Gelombang radio"),
        ("Berapa banyak frekuensi yang digunakan WiFi?", "Dua"),
        ("Berapa lama waktu yang dibutuhkan untuk paket data mencapai destinasi?", "Latency")
    ]

    /// The band the threshold sits in, asserted rather than restated in prose.
    /// A card that repeats 0.7 or more of the question is only kept when it
    /// brings more than five words of its own.
    @Test func theCalibrationHolds() {
        for (question, answer) in restatements {
            let measured = Verifier.echo(question: question, answer: answer)
            #expect(Verifier.isRestatement(measured), "lolos: \(measured)")
        }
        for (question, answer) in realAnswers {
            let measured = Verifier.echo(question: question, answer: answer)
            #expect(!Verifier.isRestatement(measured), "tertangkap padahal benar: \(measured)")
        }
    }

    /// The card from real material that this rule deleted: a UUID note came
    /// back with no cards at all and "Jawabannya cuma mengulang pertanyaannya".
    ///
    /// A question whose subject is one word scores 1.00 the moment the answer
    /// names it, which every correct definition does. The ratio was reading a
    /// correct answer as an echo.
    @Test func aShortDefinitionOfASingleWordTermSurvives() {
        let measured = Verifier.echo(
            question: "Apa itu UUID?", answer: "UUID adalah pengidentifikasi unik"
        )
        #expect(measured.repeated == 1.0, "ini memang mengulang seluruh kata tanyanya")
        #expect(measured.asked == 1, "dan seluruhnya cuma satu kata")
        #expect(!Verifier.isRestatement(measured))
    }

    /// The floor underneath it. Naming the term and stopping is still an echo,
    /// however short the question was.
    @Test func aTermRepeatedWithNothingAddedIsStillCaught() {
        let measured = Verifier.echo(question: "Apa itu UUID?", answer: "UUID adalah UUID")
        #expect(measured.added == 0)
        #expect(Verifier.isRestatement(measured))
    }

    /// A definition answered with the definition repeats the question almost
    /// entirely, and is still a good card. It survives on the words it adds,
    /// which is exactly why one number could not do this job.
    @Test func aDefinitionIsNotARestatement() {
        let kept = Verifier.accept(
            [card("What is RAM?",
                  answer: "RAM holds data temporarily while an app runs, and its contents vanish when the device is switched off.")],
            sourceText: source, language: english, existing: []
        )
        #expect(kept.count == 1)
    }

    /// The limit, kept as a passing test rather than left unsaid.
    ///
    /// "Bagaimana WiFi menggunakan gelombang radio?" answered "Gelombang
    /// radio" gives back only half the question, so it stays below the floor
    /// and survives — even though the question contains its own answer.
    /// Catching it needs a second rule, and one data point does not justify
    /// one.
    @Test func aQuestionThatContainsItsOwnAnswerIsNotAlwaysCaught() {
        let measured = Verifier.echo(
            question: "Bagaimana WiFi menggunakan gelombang radio?", answer: "Gelombang radio"
        )
        #expect(measured.repeated < Verifier.echoRepeat)
    }

    // MARK: - Rule 7: questions that ask which one wins

    /// The measured failure this rule exists for: a Pod is the *smallest*
    /// unit Kubernetes manages, and the model asked for the largest. Every
    /// other rule passes the card, because the answer really is in the
    /// material — only the direction is wrong.
    @Test func aReversedSuperlativeIsRejected() {
        #expect(Verifier.isReversibleComparison("Apa unit terbesar yang dikelola Kubernetes?"))
        #expect(Verifier.isReversibleComparison("What is the smallest unit Kubernetes manages?"))
        #expect(Verifier.isReversibleComparison("Bagian mana yang paling sering gagal?"))
    }

    /// The half the first version of this rule deliberately left out, and the
    /// evaluation run that followed produced both of these for real.
    @Test func aComparativeThatPicksAWinnerIsRejected() {
        #expect(Verifier.isReversibleComparison("Jenis frekuensi Wi-Fi yang lebih cepat?"))
        #expect(Verifier.isReversibleComparison(
            "Berapa frekuensi yang lebih cepat, 2.4 GHz atau 5 GHz?"
        ))
        #expect(Verifier.isReversibleComparison("Which is faster, RAM or storage?"))
    }

    /// The card that got past the first version of this rule, which looked
    /// for "yang lebih" and found the alternatives spelled out instead.
    @Test func aComparativeSpellingOutBothSidesIsRejected() {
        #expect(Verifier.isReversibleComparison(
            "Apakah frekuensi 2.4 GHz lebih cepat atau lebih lambat?"
        ))
        #expect(Verifier.isReversibleComparison("Mana yang lebih cepat atau lebih lambat?"))
    }

    /// Found on the answer side, twice, in two different runs: "Berapa jauh
    /// jangkauan frekuensi 2.4 GHz?" answered "Lebih jauh". Further than what?
    /// The rule had only ever read questions, so this walked straight past it.
    @Test func aComparativeAnswerWithNothingToCompareAgainstIsRejected() {
        #expect(Verifier.isBareComparative("Lebih jauh"))
        #expect(Verifier.isBareComparative("Lebih pendek"))
        #expect(Verifier.isBareComparative("Kurang cepat"))
        #expect(Verifier.isBareComparative("Faster"))
    }

    /// A comparison carrying its other half is a real answer.
    @Test func aComparativeThatNamesItsComparandSurvives() {
        #expect(!Verifier.isBareComparative("Lebih cepat daripada RAM"))
        #expect(!Verifier.isBareComparative("Faster than storage"))
        #expect(!Verifier.isBareComparative("Gelombang radio"))
        #expect(!Verifier.isBareComparative("Dua"))
        #expect(!Verifier.isBareComparative("Staleness"))
    }

    /// The guard on the distance. Both words are present and the question is
    /// a good one, because "atau" belongs to a list four words further on.
    @Test func aComparativeFarFromItsOrSurvives() {
        #expect(!Verifier.isReversibleComparison(
            "Mengapa lebih banyak RAM mengurangi swapping atau thrashing?"
        ))
    }

    /// The guard against the rule being greedy. "lebih" running through a
    /// question that asks *when* rather than *which* is an ordinary word, and
    /// `ter-` is an ordinary prefix.
    @Test func ordinaryQuestionsSurvive() {
        #expect(!Verifier.isReversibleComparison("Apa yang terjadi pada RAM saat perangkat dimatikan?"))
        #expect(!Verifier.isReversibleComparison("Mengapa Pod tercatat sebagai unit terpisah?"))
        #expect(!Verifier.isReversibleComparison("Kapan latency lebih penting daripada throughput?"))
        #expect(!Verifier.isReversibleComparison("What does a router do?"))
        #expect(!Verifier.isReversibleComparison("Why does more memory reduce swapping?"))
        #expect(!Verifier.isReversibleComparison("Why is RAM faster than storage?"))
    }

    // MARK: - Rule 8: answers that stop being true

    /// The measured failure: a train timetable produced "Berapa harga tiket
    /// kelas ekonomi untuk perjalanan dari Bandung ke Jakarta?", which every
    /// rule above accepts because the price really is in the material.
    @Test func pricesAndScheduleTimesAreRejected() {
        #expect(Verifier.isPerishable(question: "Berapa harganya?", answer: "Rp 150.000"))
        #expect(Verifier.isPerishable(question: "Berapa harganya?", answer: "Rp150.000"))
        #expect(Verifier.isPerishable(question: "How much?", answer: "$12.50"))
        #expect(Verifier.isPerishable(question: "Pukul berapa buka?", answer: "04.30"))
        #expect(Verifier.isPerishable(question: "Kapan berangkat?", answer: "Pukul 17.05"))
        #expect(Verifier.isPerishable(question: "Kapan saja?", answer: "05.30, 07.15 dan 09.40"))
    }

    /// The card the first version of this rule let through: its question said
    /// "waktu" where the schedule list said "time". A clock announces itself,
    /// so the answer alone decides and no word can be missing from a list.
    @Test func theCardThatEscapedTheScheduleWordList() {
        #expect(Verifier.isPerishable(question: "Apa waktu kereta terakhir?", answer: "17.05"))
    }

    /// The card that escaped the version after that one: a range joined by a
    /// word the marker list did not hold, so the answer looked like it carried
    /// something besides times.
    @Test func aRangeOfTimesIsStillATimetable() {
        #expect(Verifier.isPerishable(
            question: "Kapan waktu operasional kantor penjualan kereta api?",
            answer: "04.30 hingga 12.00"
        ))
        #expect(Verifier.isPerishable(question: "Kapan buka?", answer: "08.00 sampai 17.00"))
        #expect(Verifier.isPerishable(question: "When is it open?", answer: "09.00 to 17.00"))
    }

    /// "s/d" normalises to two single letters, and single letters were left out
    /// of the marker list on purpose — they would let far too much through.
    @Test func aSingleStrayWordStillMakesItNotATimetable() {
        #expect(!Verifier.isPerishable(question: "Kapan?", answer: "04.30 kemarin pagi"))
    }

    /// The card that escaped the version after that. "150.000" carries no
    /// currency at all — it could be a population — so this half has to read
    /// the question, which is the only place the word "harga" appears.
    @Test func aBareNumberAnsweringAPriceQuestionIsRejected() {
        #expect(Verifier.isPerishable(
            question: "Berapa harga tiket ekonomi untuk perjalanan Bandung-Jakarta pada hari Selasa?",
            answer: "150.000"
        ))
        #expect(Verifier.isPerishable(question: "Berapa biaya tiketnya?", answer: "150 ribu"))
    }

    // MARK: - Rule 9: "berapa" answered with a name

    /// The commonest defect in real output — eight of these across four device
    /// runs. The material defines a term, and the model turns the definition
    /// inside out until the question asks for a duration that has no answer.
    @Test func aQuantityQuestionAnsweredWithANameIsRejected() {
        #expect(Verifier.asksAQuantityWithoutOne(
            question: "Berapa jumlah data yang dapat ditransfer per unit waktu?",
            answer: "Bandwidth"
        ))
        #expect(Verifier.asksAQuantityWithoutOne(
            question: "Berapa banyak paket data yang tidak mencapai tujuan?",
            answer: "Packet Loss"
        ))
        #expect(Verifier.asksAQuantityWithoutOne(
            question: "Berapa banyak program yang dapat berjalan bersamaan?", answer: "RAM"
        ))
        #expect(Verifier.asksAQuantityWithoutOne(
            question: "How much data can be transferred per unit of time?", answer: "Bandwidth"
        ))
    }

    /// The card the first draft of this rule would have cost, kept as the
    /// reason the trigger is narrow.
    ///
    /// It sits in `realAnswers` above, under a heading saying none of those
    /// may be lost, and it asks "berapa lama" — a duration, which "Latency"
    /// answers badly but which the rule has no business judging. Narrowing to
    /// counting and amount left it alone, and settled the disagreement with
    /// the rubric without either side having to be wrong.
    @Test func theRubricScoredCardIsLeftAlone() {
        #expect(!Verifier.asksAQuantityWithoutOne(
            question: "Berapa lama waktu yang dibutuhkan untuk paket data mencapai destinasi?",
            answer: "Latency"
        ))
        // And when the rule does fire, it is fixable rather than final.
        #expect(CaptureAgent.correction(for: .quantityWithoutANumber) != nil)
    }

    /// The card that caught the greedy first draft: "permanently" is a real
    /// answer to how long, and duration questions are out of scope.
    @Test func durationQuestionsAnsweredInWordsSurvive() {
        #expect(!Verifier.asksAQuantityWithoutOne(
            question: "How long does storage keep data?",
            answer: "Permanently, even after the device powers down"
        ))
        #expect(!Verifier.asksAQuantityWithoutOne(
            question: "Berapa lama waktu yang diberikan setiap program?", answer: "Singkat"
        ))
    }

    /// Same shape, real number, and these are good cards. Number words matter
    /// as much as digits — "dua" and "one" carry no digit at all.
    @Test func aQuantityQuestionAnsweredWithANumberSurvives() {
        #expect(!Verifier.asksAQuantityWithoutOne(
            question: "Berapa banyak frekuensi utama yang digunakan router WiFi?", answer: "dua"
        ))
        #expect(!Verifier.asksAQuantityWithoutOne(
            question: "Berapa banyak instruksi yang dapat dilakukan prosesor?",
            answer: "Satu instruksi."
        ))
        #expect(!Verifier.asksAQuantityWithoutOne(
            question: "Berapa banyak bit dalam UUID?", answer: "128"
        ))
        #expect(!Verifier.asksAQuantityWithoutOne(
            question: "How many frequencies does WiFi use?", answer: "Two"
        ))
    }

    /// The rule must not reach questions that never asked for an amount.
    @Test func questionsThatAskSomethingElseAreUntouched() {
        #expect(!Verifier.asksAQuantityWithoutOne(
            question: "Apa itu bandwidth?", answer: "Jumlah data per satuan waktu"
        ))
        #expect(!Verifier.asksAQuantityWithoutOne(
            question: "Mengapa RAM penuh membuat perangkat lambat?",
            answer: "Sistem memindahkan isinya ke penyimpanan yang lebih lambat"
        ))
        #expect(!Verifier.asksAQuantityWithoutOne(
            question: "How does a router work?", answer: "It forwards packets between networks"
        ))
    }

    /// The shapes that look like money and time but are neither. A unit is
    /// what tells a measurement apart from a departure, and a number is only
    /// a price when something asked for one.
    @Test func measurementsAndPlainNumbersSurvive() {
        #expect(!Verifier.isPerishable(question: "Berapa lama?", answer: "1.50 mikrodetik"))
        #expect(!Verifier.isPerishable(question: "Berapa lama?", answer: "1.50 jam"))
        #expect(!Verifier.isPerishable(question: "Berapa yang hilang?", answer: "2 persen"))
        #expect(!Verifier.isPerishable(question: "Berapa bandwidth-nya?", answer: "100 Mbps"))
        #expect(!Verifier.isPerishable(question: "Berapa panjang UUID?", answer: "128"))
        #expect(!Verifier.isPerishable(
            question: "Apa itu throughput?",
            answer: "Data yang benar-benar sampai per satuan waktu"
        ))
    }

    /// A price question does not make every answer to it perishable: the
    /// reason a cache costs more is a concept, and it survives.
    @Test func aConceptualAnswerToAPriceQuestionSurvives() {
        #expect(!Verifier.isPerishable(
            question: "Mengapa harga SRAM lebih tinggi daripada DRAM?",
            answer: "Karena SRAM butuh 6 transistor per bit"
        ))
    }

    // MARK: - What the user is told when nothing survives (20)

    /// The dead end this replaced: "Kartunya tidak lolos pemeriksaan" named no
    /// cause and offered no next step, on the one screen where someone had
    /// just watched twenty seconds of work produce nothing.
    @Test func everyRejectionNamesACauseAndAWayForward() {
        for reason in Verifier.Rejection.allCases {
            let message = CaptureAgent.Outcome.allRejected(reason).message
            // Against the sentence itself, not a word inside it: the copy is
            // translated now, and matching "Tambah kartu" would only pass on
            // a device set to Indonesian.
            #expect(message.hasSuffix(CaptureAgent.Outcome.wayForward),
                    "\(reason) tidak menawarkan jalan keluar")
            #expect(!message.hasPrefix("."), "\(reason) tidak menyebut sebabnya")
        }
    }

    /// The list row gets the cause, the note screen gets the cause and the
    /// way out. Measured on a real screen: the full sentence as a list
    /// subtitle ran to four lines and buried every other note.
    @Test func theListRowGetsTheCauseWithoutTheInstruction() {
        for reason in Verifier.Rejection.allCases {
            let outcome = CaptureAgent.Outcome.allRejected(reason)
            #expect(!outcome.shortMessage.contains(CaptureAgent.Outcome.wayForward))
            #expect(outcome.shortMessage.count < outcome.message.count)
            #expect(outcome.message.hasPrefix(outcome.shortMessage), "sebabnya harus sama persis di dua tempat")
        }
    }

    /// Even when the cause cannot be named — no rejection was recorded at all
    /// — the way forward still is.
    @Test func anUnknownCauseStillOffersTheWayForward() {
        #expect(CaptureAgent.Outcome.allRejected(nil).message
            .hasSuffix(CaptureAgent.Outcome.wayForward))
    }

    /// The reason reported is the one that did the most damage, not whichever
    /// happened to be inserted first.
    @Test func theReportedCauseIsTheOneThatThrewAwayTheMost() {
        let verdict = Verifier.review(
            [
                card("Does RAM keep data without power?", answer: "No"),
                card("Is storage permanent?", answer: "Yes"),
                card("What is RAM made of?", answer: "Solid gold and hope")
            ],
            sourceText: source, language: english, existing: []
        )
        #expect(verdict.cards.isEmpty)
        #expect(verdict.dominant == .guessableAnswer)
        #expect(verdict.rejections[.guessableAnswer] == 2)
    }

    /// A note that produced cards reports nothing to fix.
    @Test func aSuccessfulBatchRecordsNoRejection() {
        let verdict = Verifier.review(
            [card()], sourceText: source, language: english, existing: []
        )
        #expect(verdict.cards.count == 1)
        #expect(verdict.dominant == nil)
    }

    // MARK: - "result not ok -> ulang" (2)

    /// Every complaint a model can act on gets words to act on. A rejection
    /// with no correction means the retry is skipped, so a new rule added
    /// later cannot quietly become a silent dead end again.
    @Test func fixableRejectionsCarryACorrectionAndOthersDoNot() {
        let fixable: Set<Verifier.Rejection> = [
            .guessableAnswer, .answerRepeatsQuestion, .answerNotInSource,
            .duplicateWithinBatch, .duplicateAnswer, .questionTooLong, .tooFewOptions,
            .answerNotAmongOptions, .repeatedOption, .wrongLanguage,
            .reversibleComparison, .perishableAnswer, .quantityWithoutANumber
        ]
        for reason in Verifier.Rejection.allCases {
            let correction = CaptureAgent.correction(for: reason)
            if fixable.contains(reason) {
                #expect(correction?.isEmpty == false, "\(reason) tidak punya kalimat perbaikan")
            } else {
                #expect(correction == nil, "\(reason) tidak bisa diperbaiki dengan mencoba lagi")
            }
        }
    }

    /// English, because the prompt is English and one Indonesian line in it
    /// makes the model refuse the whole request (17.5).
    @Test func correctionsAreWrittenInTheLanguageTheModelReads() {
        for reason in Verifier.Rejection.allCases {
            guard let correction = CaptureAgent.correction(for: reason) else { continue }
            #expect(
                LanguageDetector.language(of: correction).languageCode?.identifier == "en",
                "\(reason): kalimat perbaikan bukan Bahasa Inggris"
            )
        }
    }
    // MARK: - Ringkasan

    /// Found on a device, not in a test: Indonesian material came back with an
    /// English summary, which is the note's title on every screen.
    @Test("Ringkasan berbahasa lain ditolak")
    func aSummaryInTheWrongLanguageIsRefused() {
        let indonesian = Locale.Language(identifier: "id")
        #expect(!Verifier.isUsableSummary(
            "A cache keeps recently used data close by so the next request is faster.",
            language: indonesian
        ))
        #expect(Verifier.isUsableSummary(
            "Cache menyimpan data yang baru dipakai supaya permintaan berikutnya lebih cepat.",
            language: indonesian
        ))
    }

    /// Too short to judge is let through, the same call `isWrongLanguage`
    /// makes: guessing here would refuse correct ones.
    @Test("Ringkasan terlalu pendek dibiarkan lewat")
    func aSummaryTooShortToJudgeIsLetThrough() {
        #expect(Verifier.isUsableSummary("Cara kerja Wi-Fi", language: Locale.Language(identifier: "id")))
        #expect(!Verifier.isUsableSummary("   ", language: Locale.Language(identifier: "id")))
    }

}

/// The repeat the question rule is structurally blind to (14).
///
/// Every fixture here is the note from the screenshot of 14 September, kept
/// word for word: material that glosses its English term in Indonesian, and
/// the two cards it produced.
@Suite("Kartu kembar yang pertanyaannya beda")
@MainActor
struct DuplicateAnswerTests {

    private let indonesian = Locale.Language(identifier: "id")

    /// The real material, including the gloss that causes the whole problem.
    private let source = """
        Context window (jendela konteks) adalah kapasitas memori jangka pendek \
        atau jumlah maksimum teks, diukur dalam satuan token atau potongan kata, \
        yang dapat dibaca, diproses, dan diingat oleh model AI secara bersamaan \
        dalam satu waktu.
        """

    private func card(_ question: String, _ answer: String) -> GeneratedCard {
        GeneratedCard(
            format: .flashcard,
            question: question,
            answer: answer,
            explanation: "Diambil dari kalimat di materinya sendiri tentang jendela konteks.",
            options: []
        )
    }

    /// The measurement that says the question rule cannot be tuned into
    /// catching this, asserted through the rule itself rather than restated.
    ///
    /// 0.333 is the value `duplicateQuestionOverlap` was deliberately placed
    /// clear of: the calibration names it as the worst *honest* pair, so a
    /// threshold low enough to catch this twin deletes cards that differ.
    @Test func theTwoQuestionsScoreBelowTheDuplicateThreshold() {
        let overlap = Verifier.questionOverlap(
            "Apa itu Context window?", "Window konteks AI adalah apa?"
        )
        #expect(overlap < Verifier.duplicateQuestionOverlap)
        #expect(abs(overlap - 1.0 / 3.0) < 0.001)
    }

    @Test func oneConceptNamedInTwoLanguagesYieldsOneCard() {
        let kept = Verifier.accept(
            [
                card("Apa itu Context window?", "kapasitas memori jangka pendek"),
                card("Window konteks AI adalah apa?", "kapasitas memori jangka pendek")
            ],
            sourceText: source, language: indonesian, existing: []
        )
        #expect(kept.count == 1)
        #expect(kept.first?.question == "Apa itu Context window?")
    }

    /// The reason is named, because the retry is told a different thing for
    /// this than for two questions that repeat each other.
    @Test func theReasonSaysItWasTheAnswer() {
        let verdict = Verifier.review(
            [
                card("Apa itu Context window?", "kapasitas memori jangka pendek"),
                card("Window konteks AI adalah apa?", "kapasitas memori jangka pendek")
            ],
            sourceText: source, language: indonesian, existing: []
        )
        #expect(verdict.rejections[.duplicateAnswer] == 1)
        #expect(verdict.rejections[.duplicateWithinBatch] == nil)
    }

    /// The same answer cut short is the same answer. Borrowed from the rule
    /// `FormatBalancer.options` already applies to distractors.
    @Test func anAnswerThatIsAnotherAnswerShortenedIsRejected() {
        let kept = Verifier.accept(
            [
                card("Apa itu Context window?", "kapasitas memori jangka pendek"),
                card("Window konteks AI adalah apa?", "kapasitas memori jangka")
            ],
            sourceText: source, language: indonesian, existing: []
        )
        #expect(kept.count == 1)
    }

    /// The "buat kartu lagi" path: the twin can arrive one tap later.
    @Test func aTwinOfACardTheNoteAlreadyHasIsRejected() {
        let existing = Card(
            format: .flashcard,
            question: "Apa itu Context window?",
            answer: "kapasitas memori jangka pendek"
        )
        let kept = Verifier.accept(
            [card("Window konteks AI adalah apa?", "kapasitas memori jangka pendek")],
            sourceText: source, language: indonesian, existing: [existing]
        )
        #expect(kept.isEmpty)
    }

    /// The cost of the rule, kept as a test so it cannot grow quietly: two
    /// cards about different facts in one material must both survive, even
    /// though they share its vocabulary.
    @Test func twoDifferentFactsFromOneMaterialBothSurvive() {
        let kept = Verifier.accept(
            [
                card("Apa itu Context window?", "kapasitas memori jangka pendek"),
                card("Token dalam materi ini artinya apa?", "potongan kata")
            ],
            sourceText: source, language: indonesian, existing: []
        )
        #expect(kept.count == 2)
    }

    /// `duplicateAnswerMinimumWords`: one word is a correct answer to several
    /// honest questions about one subject, and containment would eat them all.
    @Test func aOneWordAnswerIsNeverJudgedARepeat() {
        let kept = Verifier.accept(
            [
                card("Apa satuan ukuran jendela konteks?", "token"),
                card("Apa yang diproses model secara bersamaan?", "token")
            ],
            sourceText: source, language: indonesian, existing: []
        )
        #expect(kept.count == 2)
    }

    // MARK: - Penomoran bawaan materi

    /// The options arrive lettered because the material was lettered, and
    /// `ReviewView` shuffles them — so the letters land out of order and a
    /// sound card reads as D, B, A, C down the page.
    @Test func letteringFromTheMaterialComesOffTheOptions() {
        let plain = Verifier.unnumbered(
            answer: "B. Menghubungkan perangkat tanpa kabel.",
            options: [
                "A. Menyebarkan koneksi internet.",
                "B. Menghubungkan perangkat tanpa kabel.",
                "C. Mengatur aliran data.",
                "D. Menyimpan data."
            ]
        )
        #expect(plain.answer == "Menghubungkan perangkat tanpa kabel.")
        #expect(plain.options == [
            "Menyebarkan koneksi internet.",
            "Menghubungkan perangkat tanpa kabel.",
            "Mengatur aliran data.",
            "Menyimpan data."
        ])
    }

    /// Answer and options have to move together: five places decide whether
    /// the user picked correctly with `option == card.answer`.
    @Test func theStrippedAnswerStillMatchesItsOwnOption() {
        let plain = Verifier.unnumbered(
            answer: "2) delapan",
            options: ["1) empat", "2) delapan", "3) enam belas"]
        )
        #expect(plain.options.filter { $0 == plain.answer }.count == 1)
    }

    /// One option beginning "A. " is a sentence, not a list. Two is a list.
    @Test func aLoneLetterAtTheStartIsLeftAlone() {
        let plain = Verifier.unnumbered(
            answer: "A. Smith menulisnya",
            options: ["A. Smith menulisnya", "Ada yang lain", "Bukan siapa-siapa"]
        )
        #expect(plain.answer == "A. Smith menulisnya")
        #expect(plain.options.first == "A. Smith menulisnya")
    }

    /// A decimal is a number the material meant to say, not an enumeration.
    @Test func aDecimalIsNotAnEnumeration() {
        let plain = Verifier.unnumbered(
            answer: "3.5 GHz",
            options: ["2.4 GHz", "3.5 GHz", "5.0 GHz"]
        )
        #expect(plain.options == ["2.4 GHz", "3.5 GHz", "5.0 GHz"])
    }
}
