# Checklist littlebrain

Centang tiap baris setelah selesai. Jangan lompat tahap.
Build (Cmd+R) setelah setiap tahap.

---

## Tahap 0 — Setup (30 menit)

### Xcode
- [x] File > New > Project > iOS > App
- [x] Product Name: `littlebrain`
- [x] Organization Identifier: `com.fitrimaharani`
- [x] Interface: SwiftUI, Language: Swift, Storage: None, Testing: None
- [x] Simpan di folder baru

### Konfigurasi
- [x] General > Minimum Deployments > iOS 26.0
- [x] General > Display Name: `littlebrain`
- [x] Signing & Capabilities > Team terisi
- [x] + Capability: **App Groups** → buat `group.com.fitrimaharani.meboost`
- [x] + Capability: **Siri**
- [x] + Capability: **Background Modes** → centang Background processing

### Info.plist
- [x] `Privacy - Photo Library Usage Description` = "Untuk membaca screenshot yang kamu simpan"
- [x] `Privacy - Speech Recognition Usage Description` = "Untuk memahami perintah suaramu"
- [x] `Permitted background task scheduler identifiers` (Array) → `com.fitrimaharani.meboost.review`

### Verifikasi
- [x] Colok iPhone 17, pilih device
- [x] Cmd+R → "Hello, world!" muncul di HP
- [x] Kalau muncul "Untrusted Developer": Settings > General > VPN & Device Management > Trust

### Dokumen
- [x] Salin `CLAUDE.md` ke folder yang ada `.xcodeproj`
- [x] Salin `PROJECTC3.md` ke folder yang sama
- [x] Buat folder `littlebrain/Agent/Instructions/`
- [x] Salin `capture.txt` dan `schedule.txt` ke folder itu

### VS Code
- [x] Buka folder project di VS Code
- [x] Terminal → `claude`
- [x] Cek Claude Code membaca CLAUDE.md (tanya: "apa isi PROJECTC3.md tahap 1?")

**Selesai kalau:** app kosong jalan di iPhone, Claude Code paham konteks.

---

## Tahap 1 — Model SwiftData (½ hari)

Prompt: *"Kerjakan tahap 1 saja: model SwiftData Note, Card, ReviewLog sesuai bagian 13 PROJECTC3.md. Jangan sentuh tahap lain."*

- [x] `Note.swift` — id, createdAt, sourceType, sourceURL, rawText, summary, tags, cards
- [x] `Card.swift` — format, question, answer, explanation, options, leitnerBox, nextReviewAt, state, instructionsVersion
- [x] `ReviewLog.swift` — cardID, reviewedAt, result, surface, isScheduled, topic
- [x] ModelContainer disiapkan dengan App Group container
- [x] `VersionedSchema` dipakai sejak awal (lihat 15J.1)
- [x] Cmd+R, app masih jalan

**Selesai kalau:** bisa simpan dan baca satu Note dummy.

---

## Tahap 2 — Debug mode (½ hari)

Prompt: *"Kerjakan tahap 2: TimeScale dan panel debug sesuai bagian 15B."*

- [x] `TimeScale.swift` — enum production/debug, unit 86400 vs 60
- [x] `LeitnerScheduler.swift` — hitung interval, selalu kali `TimeScale.current.unit`
- [x] `DebugPanelView.swift` dengan `#if DEBUG`
- [x] Tombol: toggle TimeScale, majukan 1 hari, reset ke box 1
- [x] `Invariants.swift` — assertInvariants(), aktif hanya debug
- [x] `AppLog.swift` — kategori OSLog

**Selesai kalau:** bisa toggle TimeScale, interval berubah.

**Kenapa sekarang:** semua pengujian Leitner butuh ini. Tanpa ini, tes box 5 butuh 30 hari.

---

## Tahap 3 — Share Extension (1 hari) — **jalur masuk utama**

Prompt: *"Kerjakan tahap 3: Share Extension yang menerima teks terpilih, tulis ke CaptureQueue."*

- [x] File > New > Target > Share Extension
- [x] App Groups ditambahkan ke target extension
- [x] `NSExtensionActivationRule` hanya menerima teks
- [x] `CaptureQueue.swift` — tulis PendingCapture ke UserDefaults App Group
- [x] App utama membaca antrian saat dibuka
- [x] Extension TIDAK membuka ModelContainer

### Uji
- [x] Buka Safari, blok teks, Share, pilih littlebrain
- [x] Buka app, teks muncul sebagai Note

**Selesai kalau:** teks dari Safari masuk ke app.

---

## Tahap 4 — OCR (½ hari)

Prompt: *"Kerjakan tahap 4: OCRService pakai Vision, terima gambar dari Share Extension."*

- [x] `OCRService.swift` — `VNRecognizeTextRequest`
- [x] `recognitionLevel = .accurate`
- [x] `recognitionLanguages = ["id-ID", "en-US"]`
- [x] Share Extension juga menerima gambar
- [x] **Gambar tidak disimpan**, hanya teksnya

### Uji
- [x] Screenshot Google AI Mode
- [x] Share ke app
- [x] Teks terbaca dengan benar

**Selesai kalau:** screenshot jadi teks di app.

---

## Tahap 5 — UI dasar (1 hari)

Prompt: *"Kerjakan tahap 5: HomeView, NoteDetailView, dan pembuatan kartu manual sesuai bagian 3D."*

- [x] `HomeView.swift` — daftar catatan, jumlah kartu due di atas
- [x] `NoteDetailView.swift` — teks asli, ringkasan, daftar kartu
- [x] Buat kartu manual (flashcard dan multiple choice)
- [x] Edit dan hapus kartu
- [x] Hapus catatan (kartu ikut, ReviewLog tidak — lihat 15D.6)
- [x] Pencarian catatan
- [x] `SampleNotes.swift` — 3-4 contoh untuk hari pertama

**Selesai kalau:** app berguna sebagai penyimpan catatan + flashcard manual, TANPA AI sama sekali.

**CHECKPOINT 1 — jangan lanjut kalau ini belum tercapai.**

---

## Tahap 6 — Review flow (1 hari)

Prompt: *"Kerjakan tahap 6: ReviewView, LeitnerBoxView, dan recordAnswer sesuai bagian 6."*

- [x] `ReviewView.swift` — tampilkan kartu, terima jawaban
- [x] Flashcard: lihat jawaban → tombol Ingat/Lupa
- [x] Multiple choice: 4 tombol → feedback + penjelasan
- [x] `recordAnswer(cardID:result:surface:isScheduled:)` — SATU fungsi untuk semua
- [x] Kartu naik/turun box sesuai aturan
- [x] `LeitnerBoxView.swift` — visualisasi 5 kotak
- [x] Feedback pakai ikon + teks, bukan warna saja

### Uji dengan debug mode
- [x] TimeScale = debug
- [x] Jawab benar 5 kali berturut → kartu sampai box 5
- [x] Jawab salah → turun ke box 1

Diverifikasi otomatis oleh `littlebrainTests` (9 tes):
`xcodebuild test -scheme littlebrainTests -destination 'platform=iOS Simulator,name=iPhone 17'`

**Selesai kalau:** siklus Leitner lengkap bisa diuji.

**CHECKPOINT 2**

---

## Tahap 7 — Notifikasi dasar (½ hari)

Prompt: *"Kerjakan tahap 7: NotificationService, jadwalkan pengingat harian."*

- [x] `NotificationService.swift`
- [x] Minta izin saat pertama kali relevan, bukan saat app pertama dibuka
- [x] Jadwalkan berdasarkan `nextReviewAt`
- [x] **Maksimal 64 notifikasi terjadwal** — jadwalkan harian saja
- [x] Tap notifikasi → buka app ke ReviewView

**Selesai kalau:** notifikasi muncul, tap membuka kartu yang benar.

---

## Tahap 8 — Notification Content Extension (1 hari)

Prompt: *"Kerjakan tahap 8: Notification Content Extension, kartu dijawab di banner. Lihat 3E dan 3F.1."*

- [x] File > New > Target > Notification Content Extension
- [x] App Groups ditambahkan ke target
- [x] `UNNotificationCategory` dengan identifier
- [x] `UNNotificationAction` untuk tiap opsi
- [x] **Isi kartu dikirim di `userInfo`** — extension jangan cari sendiri
- [x] Jawaban ditulis ke `AnswerQueue`, bukan SwiftData
- [x] `.doNotDismiss` untuk sesi beruntun
- [x] Tombol Lanjut / Selesai
- [x] Maksimal 10 kartu per sesi banner
- [x] Tombol jawaban minimal 44x44 poin

Sisi app sudah dikerjakan lebih dulu supaya bagian yang tidak bisa dites
otomatis sekecil mungkin: `Shared/AnswerQueue.swift`, `AnswerImporter`, dan
7 tes. Extension nanti tinggal menambah satu entri ke antrian.

### Uji
- [x] Buka app lain, picu notifikasi dari panel debug
- [x] Long press banner, jawab, feedback muncul
- [x] Tap Lanjut, kartu berikutnya muncul — diuji di perangkat, notifikasinya
      tidak tertutup di antara kartu
- [x] Buka app, jawaban terproses, box berubah

**Selesai kalau:** bisa jawab 3 kartu berturut tanpa keluar dari app lain.

**CHECKPOINT 3 — ini yang menentukan app dipakai atau tidak.**

---

## Tahap 9 — Latihan bebas + Settings (½ hari)

Prompt: *"Kerjakan tahap 9: mode latihan bebas dan layar Settings sesuai 3F.3 dan 3F.4."*

- [x] Mode latihan bebas — kartu apa pun, `isScheduled: false`
- [x] **Latihan bebas TIDAK menggeser box**
- [x] `SettingsView.swift`
- [x] Notifikasi per hari (0-5, default 3)
- [x] Jam pengiriman
- [x] Maksimal kartu per sesi (3-10, default 5)
- [x] Mode jeda
- [x] Tunda kartu / tunda topik

**Selesai kalau:** bisa jawab kartu kapan saja tanpa merusak jadwal.

---

## Tahap 10 — Safari Extension — **DITUNDA, tidak dikerjakan**

Keputusan lengkapnya di PROJECTC3 3.3. Ringkasnya:

- Jalur masuk utama adalah **teks terpilih lalu Share** (tahap 3, sudah jadi)
- Yang ditawarkan extension hanya satu tap alih-alih blok-lalu-share
- Teks dari DOM justru lebih kotor: navigasi, sumber, "People also ask", footer
- Selector bergantung HTML Google yang bisa berubah, dan **gagalnya diam-diam**
- Menambah target JavaScript ke project yang seluruhnya Swift

Dua hari ini dipakai untuk tahap 11-15 (agent), bagian yang tidak punya
pengganti.

**Bila kelak dikerjakan,** wajib ada: selector berlapis dengan cadangan
terakhir, penanda `[Q]`/`[A]` untuk multi-turn, `SafariWebExtensionHandler.swift`
yang menulis ke CaptureQueue, dan `OnboardingView.swift` dengan tombol buka
Settings langsung.

---

## Tahap 11 — Foundation Models pertama (½ hari)

Prompt: *"Kerjakan tahap 11: AgentProvider protocol dan FoundationModelsProvider. Uji ringkasan sederhana."*

- [x] `AgentProvider.swift` — protocol + `AgentError`
- [x] `FoundationModelsProvider.swift`
- [x] Cek `SystemLanguageModel.default.availability` sekali saat app mulai
- [x] Uji: kirim satu teks, minta ringkasan
- [x] Tampilkan hasilnya di layar debug

### Tambahan yang muncul dari pengujian
- [x] `ModelAvailability.swift` — 5 status, tiap status punya langkah lanjutan
- [x] **Temuan: model tidak mendukung Bahasa Indonesia** (lihat 3B)
- [x] `TranslationService.swift` — materi Indonesia diterjemahkan dulu
- [x] Bahasa keluaran jadi parameter `summarize(_:replyIn:)`
- [x] Aktivasi paket bahasa lewat `.translationPresentation`
- [x] 11 tes baru, termasuk alur Indonesia ujung ke ujung

**Selesai kalau:** model merespons dengan ringkasan yang masuk akal.
**Terbukti di iPhone 17:** materi Indonesia -> ringkasan Indonesia, 2,2-4,3 detik.

---

## Tahap 12 — Tools (1-2 hari)

Prompt: *"Kerjakan tahap 12: lima tool sesuai bagian 7. Satu per satu, uji tiap tool sendiri."*

- [x] `SimilarityService.swift` — NLEmbedding, hitung kemiripan
- [x] **Kalibrasi ambang** — diukur di perangkat, lihat 7.1
- [x] `CalibrationView.swift` — skor antar catatan + panggil tiap tool
- [x] `NoteStore.swift` — @ModelActor, baca saja, kembalikan snapshot Sendable
- [x] `ExtractContentTool` — di `AgentTools.swift`
- [x] `SearchNotesTool` — ambang 0.80 (terbukti benar)
- [x] `FindRelatedTool` — 5 teratas, lantai 0.45 (bukan 0.55, lihat 7.1)
- [x] `ReviewDueTool`
- [x] `RecallHistoryTool`
- [x] Tiap tool bisa dipanggil sendiri dari panel debug

**Selesai kalau:** tiap tool mengembalikan data yang benar saat diuji terpisah.
**Terbukti:** 15 tes tool, tiap tool diuji sendiri termasuk masukan ngawur.

**Kalibrasi ambang sekarang**, jangan tunggu nanti.

---

## Tahap 13 — CaptureAgent (1 hari)

Prompt: *"Kerjakan tahap 13: CaptureAgent, loop 1. Pakai instructions dari Agent/Instructions/capture.txt."*

- [x] `CardSchema.swift` — @Generable GeneratedCardSet
- [x] `TextChunker.swift` — pemotongan teks panjang (15G)
- [x] `CaptureAgent.swift` — session + tools + instructions
- [x] `LanguageDetector.swift` — menentukan perlu terjemahan atau tidak (3B.6)
- [x] Instructions dibaca dari file, dengan {{OUTPUT_LANGUAGE}}
- [x] Batas 3 tool, di bawah batas 6
- [x] **Proses di background** — `CaptureCoordinator`, catatan tersimpan dulu
- [x] Penanda "sedang membuat kartu" di HomeView
- [x] `AgentTrace.swift` — ringkasan, bukan transkrip
- [x] `Verifier.swift` — didahulukan dari tahap 14, karena aturan non-negotiable
      melarang keluaran model sampai ke UI tanpa diperiksa
- [x] `Note.modelText` + `modelLanguage` — jangkar Verifier (17.1)

**Selesai kalau:** simpan teks → kartu muncul otomatis dalam beberapa detik.

---

## Tahap 14 — Verifier + evaluasi (1 hari)

Prompt: *"Kerjakan tahap 14: Verifier sesuai bagian 17, dan EvalRunner sesuai 15C."*

### Verifier

- [x] Jawaban ada di teks sumber
- [x] **Jangkarnya materi dalam semua bahasa**, bukan `modelText` saja — versi
      lama membuang semua kartu Indonesia yang benar (17.1)
- [x] Multiple choice: minimal 3 opsi, jawaban ada di options
- [x] Pilihan ganda beropsi kembar ditolak (`repeatedOption`) — empat opsi
      yang dua di antaranya sama diam-diam jadi tiga pilihan
- [x] Pertanyaan di bawah 120 karakter
- [x] Maksimal 5 kartu
- [x] Semua gugur → simpan tanpa kartu, tawarkan manual
- [x] Bahasa kartu = bahasa catatan — dinilai per kartu atas tanya + jawab +
      penjelasan, dan diperiksa **sebelum** aturan sumber supaya lognya
      menyebut sebab yang benar kalau bug 17.1 terulang
- [x] Tidak duplikat dengan kartu lama — **tumpang-tindih kata 0,45**, bukan
      `SimilarityService`. Embedding tidak punya model Indonesia sama sekali
      dan pada pertanyaan pendek memberi 0,79 untuk kartu tak berhubungan (17.4)
- [x] Dedup antar kartu baru — aturan yang sama, ambang yang sama
- [x] Jawaban ya/tidak ditolak (`guessableAnswer`)
- [x] Jawaban yang mengulang pertanyaannya ditolak
      (`answerRepeatsQuestion` — ulang ≥ 0,7 **dan** kata baru ≤ 5,
      dikalibrasi pada 21 kartu sungguhan berlabel skor, nol positif palsu)

### Evaluasi

- [x] `EvalDataset.json` — 12 materi sesuai 15C.1, termasuk kasus ekstrem
- [x] `EvalRunnerTests.swift` — jalankan agent pada dataset
- [x] Dijalankan di perangkat — iPhone 17, iOS 26.6.1
- [x] Nilai manual dengan rubrik 15C.2, riwayat lengkap di `EVAL.md`
- [x] **Protokol 15C.4 diperbaiki, karena versi lamanya yang keliru.** Lima
      jalan pada kode identik memberi 9,00 sampai 11,08 — derau 2,08 poin
      untuk target yang jaraknya 1 poin. Menilai dari satu jalan menghasilkan
      dua kesimpulan yang dua-duanya salah
- [x] `EvalRunnerTests` **menegaskan** empat hitungan tiap jalan, bukan cuma
      mencetaknya: kartu ya/tidak, opsi kembar, jawaban mengulang, pertanyaan
      kepanjangan — semuanya wajib nol. Regresi muncul sebagai angka yang
      berhenti nol, bukan rata-rata yang bergeser sedikit

**Selesai kalau:** keempat hitungan nol, dan rubrik dinilai atas ≥3 jalan.

### Bug yang justru ditemukan oleh evaluasinya

- [x] **17.5 — judul catatan menjatuhkan seluruh prompt.** Delapan dari dua
      belas kasus tidak menghasilkan kartu sama sekali, semuanya
      `unsupportedLanguageOrLocale`. Bukan materinya: blok konteks di depan
      prompt mengutip judul catatan lain, dan judul itu Bahasa Indonesia.
      Setelah diperbaiki, 12 dari 12 sampai ke model
- [x] `EvalRunnerTests` membaca kartu lewat context baru — versi lama
      mencetak "tidak ada kartu" untuk catatan yang baru saja menyimpan empat

### Yang terbukti dan yang terbantah

- [x] **Larangan di instructions tidak menghapus perilakunya.** `capture.txt`
      melarang kartu ya/tidak sejak awal; larangannya dipertegas dan jalan
      berikutnya justru menghasilkan enam, naik dari lima. Dikembalikan
- [x] **Aturan yang sama, dipindah ke Verifier, langsung berhasil.** Kartu
      ya/tidak jadi nol; delapan ditolak dalam satu jalan. Ini satu-satunya
      perbaikan yang cukup besar untuk terukur di atas derau

### Batas terukur — bukan tugas yang belum dikerjakan

Keempatnya sudah diukur, ditulis di `EVAL.md`, dan sebagiannya dikunci sebagai
tes yang lulus. Tidak ada yang bisa dikerjakan tanpa alat yang berbeda, jadi
sengaja tidak ditulis sebagai kotak centang.

- **Dedup cuma menangkap pengulangan terang-terangan.** Fakta sama yang
  ditanya dari sudut lain (~0,286) lolos, dan tidak bisa ditangkap dengan
  menghitung kata.
- **Kartu campur bahasa dengan jawaban pendek lolos semua aturan** —
  pertanyaan Indonesia dengan opsi `"Slow"`, `"Fast"`, `"Medium"`. Memeriksa
  bahasa opsi sudah dicoba dan **tesnya membuktikan gagal**: 16 karakter, di
  bawah lantai 30 milik `NLLanguageRecognizer`. Dikembalikan, bukan dikirim
  setengah jalan.
- **Jawaban tak bermakna** yang kata-katanya kebetulan ada di materi. Satu
  kartu berskor 5. Menyaring omong kosong tidak bisa diputuskan kode.
- **Kedalaman 33% dari 60%, dan materi sekali pakai tetap dibuatkan kartu.**
  Keduanya penilaian, bukan pemeriksaan — persis yang gagal diperbaiki lewat
  instructions, dan justru memburuk saat dicoba.

Rata-rata rubrik terakhir 9,87-10,38 dari ambang lama 11. Angka itu berada di
dalam derau alat ukurnya sendiri, jadi dicatat apa adanya dan tidak dikejar
lebih jauh tanpa dataset yang lebih besar.

---

## Tahap 15 — ScheduleAgent (1 hari)

Prompt: *"Kerjakan tahap 15: ScheduleAgent, loop 2. Pakai instructions dari Agent/Instructions/schedule.txt."*

- [x] `ScheduleAgent.swift`
- [x] `BGAppRefreshTask` terdaftar — identifier sudah ada di Info.plist, tapi
      `UIBackgroundModes` cuma `processing`; `fetch` ditambahkan, tanpa itu
      permintaannya ditolak diam-diam
- [x] **Cadangan: hitung ulang saat app dibuka.** Satu fungsi dipakai kedua
      pemanggil supaya tidak bisa berbeda, dengan jeda sehari yang ikut
      `TimeScale` — kalau iOS tidak pernah membangunkan app, pengguna tidak
      kehilangan apa pun
- [x] Prioritisasi sesuai batas user (`ReviewSettings.cardsPerSession`)
- [x] Deteksi pola: salah 3x setopik → `ReviewService.demoteTopic` menurunkan
      seluruh kelompok, termasuk kartu belum jatuh tempo dan yang sudah di
      kotak 4
- [x] Deteksi flashcard benar + MC salah → `shallowTopic`
- [x] Alasan pemilihan disimpan di trace (`AgentTrace.reasons`)

### Keputusan yang mengubah rencana

- [x] **Tanpa tool, dan ini bukan pilihan gaya.** `schedule.txt` lama menyuruh
      "always call both tools". Kedua tool itu mengembalikan teks berbahasa
      pengguna — pertanyaan kartu dan nama topik — yang masuk transcript dan
      memicu 17.5 persis seperti pagi ini. Semuanya dihitung di kode
- [x] **Prompt-nya kebal bahasa secara konstruksi.** Kartu jadi nomor, topik
      jadi label `T1`, `T2`. Tidak ada satu pun kata pengguna yang sampai ke
      model, jadi 17.5 tidak mungkin terjadi di loop ini, dalam bahasa apa pun
- [x] Nomor, bukan UUID — model 3B mengarang UUID, dan nomor di luar jangkauan
      itu bukan apa-apa, bukan kartu orang lain
- [x] Alasan kembar diganti fakta kartunya sendiri. Terukur: diminta tiga
      kartu, model menulis kalimat yang sama tiga kali — benar untuk semuanya,
      jadi bukti untuk tidak satu pun

### Uji

- [x] Panel debug: siapkan 12 kartu jatuh tempo, kotak diacak merata
- [x] Jalankan ScheduleAgent — mengabaikan jeda sehari, bisa ditekan berulang
- [x] Tes di perangkat dengan 12 kartu **berbahasa Indonesia**: 3 terpilih,
      tidak ada yang kembar, dan alasannya bukan kalimat cadangan — yang
      membuktikan promptnya tidak ditolak. Penjaganya membuang 9 pilihan
      dalam jalan itu (4 di luar jangkauan, 2 kembar, 2 melebihi batas,
      1 terlalu banyak dari satu catatan)
- [x] **Diuji di perangkat, pada catatan sungguhan milik pengguna** (Sentry,
      MLflow, BoT-SORT, Kubernetes): lima kartu dipilih dengan alasan
      masing-masing, dan **kedua temuan pola muncul** — topik bermasalah
      diturunkan seluruh kartunya (8B.2), dan satu topik dilaporkan hafal
      definisi tapi belum bisa membedakan (8B.7)

**Selesai kalau:** agent memilih dengan alasan, bukan acak.

---

## Tahap 16 — App Intents + Siri (1 hari)

Prompt: *"Kerjakan tahap 16: App Intents dan AppShortcutsProvider."*

- [x] `NoteEntity.swift` — nilai, bukan `@Model`. `Note` tidak `Sendable` dan
      sistem menyalin apa pun yang diberikan lintas proses
- [x] `SaveNoteIntent.swift` — menulis ke **antrean App Group**, bukan
      SwiftData. Intent bisa dijalankan saat app tidak hidup, dalam peluncuran
      yang sistem boleh potong kapan saja; menulis antrean itu milidetik,
      menyimpan catatan plus menjalankan agent puluhan detik
- [x] `SearchNotesIntent.swift` — satu-satunya yang menjawab tanpa membuka
      app. Menyebut jumlah dan judul saja, tidak pernah isi catatan — Siri
      bersuara, dan catatan yang dibacakan itu kebocoran dengan penonton (16)
- [x] `StartReviewIntent.swift` — lewat router yang sama dengan ketukan
      notifikasi, jadi satu jalan masuk. Nol kartu jatuh tempo tidak membuka
      sesi kosong, tapi bilang latihan bebas masih bisa
- [x] `AnswerCardIntent.swift` — `openAppWhenRun = false` disengaja: gunanya
      menjawab dari widget justru supaya app tidak terbuka
- [x] `AppShortcuts.swift` — 10 frasa Bahasa Indonesia untuk 3 intent
- [x] `AppContainer.swift` — satu container dipakai app dan intent. Dua
      container ke berkas yang sama akan punya cache sendiri-sendiri, dan
      catatan yang baru disimpan Siri tidak ada saat app melihat
- [x] 8 tes yang **menjalankan** intent-nya, bukan sekadar memastikan tipenya
      ada — termasuk teks kosong dan id kartu yang tidak bisa dibaca

### Butuh HP, tidak bisa kuuji sendiri

- [x] Uji tiap frasa lewat Siri — ucapkan tiga yang berbeda. **Ketiganya
      nyaut.** Yang ketahuan sekalian: dikte Siri mengubah "fotosintesis"
      jadi "photosynthetic". Transkripsinya terjadi di sistem, jadi app cuma
      menerima String yang sudah jadi — lihat batas yang diketahui di bawah
- [x] Cek muncul di app Shortcuts — empat aksi tampil, dikelompokkan
      Catatan (Cari, Simpan) dan Review (Jawab kartu, Mulai review).
      "All Shortcuts" kosong itu wajar: di sana hanya pintasan buatan sendiri.

**Selesai kalau:** Siri merespons minimal 3 frasa berbeda.

---

## Tahap 17 — TraceView + data demo (1 hari)

Prompt: *"Kerjakan tahap 17: TraceView, LogViewerView, ScenarioBuilder, SeedData."*

- [x] `TraceView.swift` — tiap jalan agent: lama, kartu diusulkan vs lolos,
      versi instructions, alasan pemilihan loop 2, dan tombol sematkan supaya
      jalan yang bagus selamat dari pembersihan
- [x] `LogViewerView.swift` — `OSLogStore` dibaca dari dalam app, disaring per
      kategori, disalin ke clipboard. Ada karena kegagalan yang perlu dibaca
      terjadi di extension dan di latar, menit setelah tidak ada yang melihat
- [x] `SeedData.swift` — 6 catatan, 24 kartu, 57 riwayat, empat minggu
- [x] `ScenarioBuilder.swift` — satu tombol per skenario 8B
- [x] `ExportService.swift` — ekspor JSON, lengkap dengan riwayat review dan
      jejak agent, dan bisa dibaca balik

### Uji demo

- [x] Skenario 8B.1: 12 due, batas 3
- [x] Skenario 8B.2: salah 3x setopik — dan kartunya sengaja dinaikkan ke
      kotak 4 dulu, supaya penurunannya kelihatan jatuh dari suatu tempat
- [x] Skenario 8B.4: kartu penghubung
- [x] Skenario 8B.3 dan 8B.9 sekalian, karena polanya memang ada di seed
- [x] **Polanya diuji, bukan diasumsikan.** 13 tes memastikan "jaringan"
      memang lebih sering salah, "perangkat" memang selalu benar, "leitner"
      memang belum pernah direview, satu kartu memori memang gagal tiga kali
      **berturut-turut dan yang terakhir**, fotosintesis memang benar di
      flashcard dan salah di pilihan ganda, dan satu topik memang tak
      disentuh 40 hari
- [x] Seed dipasang dua kali tidak menggandakan riwayat — "salah tiga kali
      berturut" diam-diam jadi enam kalau tidak dijaga
- [x] Catatan sungguhan milik pengguna selamat dari seed dan dari pembersihan
- [x] Uji ujung-ke-ujung di perangkat: skenario 8B.1 dibangun, ScheduleAgent
      dijalankan, dan **tidak boleh mengambil tiga-tiganya dari topik yang
      sudah dikuasai** — itu kesalahan yang dibuat pemilih acak

### Kotak yang tidak bisa dipenuhi, dan kenapa

- **~~Dua input berbeda → jumlah tool call berbeda~~ — tidak berlaku
  lagi.** Kedua loop tidak memakai tool sama sekali: loop 1 karena tool
      menghabiskan context window-nya (54 panggilan melawan budget 2), loop 2
      karena keluaran tool berbahasa pengguna dan memicu 17.5. `toolCalls`
      selalu kosong, jadi tidak ada yang bisa berbeda. Yang menggantikannya
      di TraceView: jumlah kartu diusulkan vs lolos, lama jalan, dan alasan
      pemilihan — ketiganya memang berbeda antar input, dan lebih menjelaskan
      daripada menghitung panggilan

**Selesai kalau:** semua skenario bisa dicapai dalam satu tap.

---

## Scope opsional

Hanya kalau waktu tersisa:

- [x] **Widget (WidgetKit)** — satu kartu jatuh tempo di layar utama, dijawab
      lewat `AnswerCardIntent` tanpa membuka app. Membaca snapshot yang
      ditinggalkan app di App Group, tidak pernah membuka store (15D.1).
      Jawabannya tidak ditampilkan: widget duduk terbuka di layar utama, dan
      kartu yang jawabannya terlihat sebelum kamu berusaha mengingat bukan
      review lagi
- [ ] Spotlight (IndexedEntity)
- [ ] Format essay
- [x] ~~Pantau album Screenshots~~ — **tidak akan dikerjakan.** Butuh
      `NSPhotoLibraryUsageDescription`, dan izin itu dibuang justru karena
      tidak ada kode yang memakainya (18). Screenshot masuk lewat Share
      Extension, dan 15 melarang menyimpannya
- [x] **Accessibility: VoiceOver, Dynamic Type** — diaudit, tidak butuh kerja.
      Nol `.system(size:)` di seluruh codebase, jadi Dynamic Type ikut setelan
      pengguna gratis. Tidak ada tombol berikon telanjang: semuanya `Label`
      atau teks, yang dibacakan VoiceOver apa adanya. Baris kotak Leitner
      sudah `.accessibilityElement(children: .combine)`
- [ ] **Sinkron iCloud** (15J.5) — kode, entitlement, dan test selesai
      30 Sep 2026. Migrasi store lama lolos di simulator. Yang tersisa butuh
      HP dan akun developer:
  - [ ] Signing & Capabilities: iCloud (CloudKit) dan Push Notifications
        tidak merah, container `iCloud.com.fitrimaharani.meboost` tercentang
  - [ ] Build ke HP yang sudah ada datanya: catatan lama tetap ada
  - [ ] Catatan lama muncul di CloudKit Console (Development, zone
        `com.apple.coredata.cloudkit.zone`)
  - [ ] Hapus app, pasang lagi: catatan kembali, contoh tidak dobel
  - [ ] Sebelum TestFlight: deploy skema ke Production

---

## Batas yang diketahui, terlihat saat dipakai sungguhan

- **Kartu bisa benar bentuknya tapi salah faktanya.** Terukur: materi
  Kubernetes menghasilkan *"Apa unit terbesar yang dikelola Kubernetes?"* →
  *"Pod"*, padahal Pod yang terkecil. Kasus ini sekarang ditolak —
  bukan karena Verifier tahu faktanya, tapi karena pertanyaan bersuperlatif
  bisa dibalik tanpa jawabannya kelihatan salah (`reversibleComparison`,
  dites dengan kalimat persis ini). Kesalahan fakta yang bentuknya tidak bisa
  dibalik tetap lolos, begitu juga "What is faster, X or Y". Verifier menjaga
  bentuk, bukan kebenaran
- **Materi berat kadang tetap nol kartu.** Pada materi Sentry 3.002 huruf,
  satu dari lima jalan tetap kosong meski sudah ada percobaan ulang. Jalan
  keluarnya ada dan disebutkan: Tambah kartu di layar catatan
- **Menolak izin notifikasi dulu mematikan seluruh loop review, diam-diam.**
  `reschedule` memang harus pulang tanpa berbuat apa-apa tanpa izin, tapi satu-
  satunya tawaran menyalakan pengingat ada di `ReviewView` dan hanya muncul
  selagi statusnya `.notDetermined`. Sekali "Don't Allow", tombolnya tidak
  pernah kembali, iOS tidak bertanya lagi, dan Pengaturan tetap menampilkan
  panel lengkap — jeda, jumlah per hari, jam kirim — yang seluruhnya mati.
  Ditutup: Pengaturan sekarang membaca statusnya dan menawarkan jalan keluar
  yang benar untuk tiap keadaan
- **Antrean App Group tidak menjamin tulisannya sampai.**
  `UserDefaults(suiteName:)` mengembalikan nil kalau App Group tidak
  terjangkau, jadi `defaults?.set` tidak melakukan apa pun **dan tidak
  melempar apa pun** — panggilannya bertipe `Void` dan harfiah tidak bisa
  gagal. Share sheet dulu bilang "Tersimpan di littlebrain" atas dasar itu.
  Ditutup: `CaptureQueue.enqueue` sekarang membaca ulang entrinya dan
  mengembalikan `Bool`, dan share sheet memeriksanya sebelum bilang tersimpan
- **Dikte Siri bisa salah dengar istilah, dan app tidak bisa mencegahnya.**
  Terukur: "fotosintesis" tersimpan sebagai "photosynthetic". Transkripsi
  terjadi di sistem sebelum app melihat apa pun, jadi kartunya dibangun dengan
  setia dari kata yang salah dan **tidak gagal satu pemeriksaan pun**. Itu
  yang membuatnya buntu: tombol Coba lagi justru disembunyikan karena kartunya
  ada. Ditutup — teks asli sekarang bisa dibetulkan di layar catatan, dan
  kartunya bisa diminta ulang berapa pun kartu yang sudah ada
- **Parafrase yang setia bisa ikut terbuang.** Aturan 1 mencocokkan kata, dan
  parafrase memang tidak berbagi kata. Terukur: materi berbunyi *"keeps
  recently used data close by"* menghasilkan *"To improve data retrieval by
  storing frequently accessed items"* — benar isinya, dan **rasionya 0,14**
  terhadap ambang 0,6. Satu jalan perangkat kehilangan seluruh kartu satu
  catatan karena ini. Bukan ambang yang meleset: menurunkannya sampai kartu
  itu lolos berarti meloloskan hampir semua karangan. Melihat bahwa kartu itu
  benar butuh memahami materinya, dan satu-satunya yang memahaminya di
  perangkat adalah model yang barusan menulisnya (EVAL.md, percobaan 5)
- **Sepertiga keluaran model habis di kartu ya/tidak.** 36–46% dari segala
  yang dibuang Verifier. Sudah dicoba dilarang di instructions (dua kali) dan
  dipindah ke `@Guide` (percobaan 7); tidak satu pun menggeser hitungannya.
  Aturannya memegang, tapi biayanya nyata

## Sebelum presentasi

- [ ] **Tutup Kamera dan apa pun yang memakai mikrofon.** Foundation Models
      menolak berjalan selama keduanya aktif, jadi merekam layar dengan mic
      menyala akan mematikan seluruh pembuatan kartu di tengah demo
- [ ] HP tidak terkunci dan layar tidak tidur — tes dan build lewat Wi-Fi
      berhenti diam-diam kalau HP terkunci
- [ ] Data seed terpasang
- [ ] Semua skenario 8B bisa didemokan
- [ ] Skenario cadangan tanpa internet disiapkan
- [ ] Baterai HP penuh
- [ ] Mode Do Not Disturb MATI (notifikasi harus muncul)
- [ ] Urutan demo dilatih (lihat 15I.3)
- [ ] Bisa menjelaskan tiap file di codebase

---

## Estimasi total

| Bagian | Hari |
|---|---|
| Tahap 0-6 (fondasi tanpa AI) | 4-5 |
| Tahap 7-9 (permukaan review) | 2 |
| Tahap 11-15 (agent) | 4-5 |
| Tahap 16-17 (integrasi + demo) | 2 |
| **Total** | **12-14 hari** |

Tahap 10 sudah dipotong. Kalau waktunya masih sempit, potong dari scope
opsional (Widget, Siri). Jangan potong tahap 5, 6, 8, atau 14.
