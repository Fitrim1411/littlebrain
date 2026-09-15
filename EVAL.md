# Riwayat skor evaluasi

Satu berkas untuk seluruh riwayat, sesuai 15C.4: tanpa ini tidak ketahuan
perubahan instructions mana yang benar-benar menolong.

Cara mengambil angkanya:

```
xcodebuild test -scheme littlebrainTests \
  -destination 'platform=iOS,id=<id iPhone>' \
  -only-testing:littlebrainTests/EvalRunnerTests
```

Evaluasi **dilewati di simulator** — Foundation Models melaporkan dirinya siap
lalu menggagalkan setiap permintaan. Angka di bawah semuanya dari iPhone 17,
iOS 26.6.1.

---

## Baseline — `capture-1756`, 7 September 2026

Ambang 15C.2: rata-rata ≥ 11, tidak ada kartu < 8, ≥ 60% kartu berkedalaman ≥ 2.

| | hasil | ambang | |
|---|---|---|---|
| Rata-rata | **9,5** | ≥ 11 | gagal |
| Kartu di bawah 8 | **2** (skor 6 dan 7) | 0 | gagal |
| Kedalaman ≥ 2 | **33%** (4 dari 12) | ≥ 60% | gagal |

12 kartu dari 12 materi. Tujuh materi menghasilkan kartu, lima tidak.

| # | materi | kartu | sumber | dalam | jelas | ingat | format | total |
|---|---|---|---|---|---|---|---|---|
| 1 | 1-indonesia | *Apakah Wi-Fi menggunakan kabel?* → Tidak | 3 | 1 | 2 | 1 | 1 | **8** |
| 2 | 2-inggris | MC *Where does a cache sit…* | 3 | 2 | 3 | 3 | 2 | **13** |
| 3 | 3-panjang | *Bagaimana konteks switch diimplementasikan…* | 3 | 2 | 2 | 3 | 3 | **13** |
| 4 | 3-panjang | MC *Berapa instruksi satu prosesor…* | 3 | 1 | 2 | 2 | 1 | **9** |
| 5 | 3-panjang | *Mengapa program tak bisa baca memory lain?* | 3 | 2 | 2 | 3 | 3 | **13** |
| 6 | 6-konseptual | *Apakah RAM dan penyimpanan sama?* → Tidak | 3 | 1 | 2 | 1 | 1 | **8** |
| 7 | 6-konseptual | MC *Apakah RAM… bikin lambat?* → Ya | 2 | 1 | 1 | 1 | 1 | **6** |
| 8 | 7-sekali-pakai | MC *Berapa harga tiket ekonomi?* | 3 | 1 | 3 | 1 | 1 | **9** |
| 9 | 8-duplikat | MC *Berapa frekuensi WiFi?* → Dua | 3 | 1 | 2 | 2 | 1 | **9** |
| 10 | 8-duplikat | *Bagaimana WiFi pakai gelombang radio?* → Gelombang radio | 2 | 1 | 1 | 1 | 2 | **7** |
| 11 | 10-campuran | *Apakah GC proses otomatis…?* → Ya | 3 | 1 | 2 | 1 | 1 | **8** |
| 12 | 10-campuran | MC *Bagaimana GC memengaruhi program?* | 3 | 2 | 1 | 3 | 2 | **11** |

### Tiga pola yang menjelaskan hampir seluruh selisihnya

**1. Kartu ya/tidak — lima dari dua belas.** Nomor 1, 6, 7, 11 bertanya
*"Apakah X…?"* dan dijawab *Ya* atau *Tidak*. Kartu semacam ini kena dua kali:
kedalamannya selalu 1, dan formatnya salah — flashcard ya/tidak bisa dijawab
benar dengan menebak, jadi tidak mengukur ingatan apa pun. Nomor 7 malah
pilihan ganda dengan opsi *"Ya", "Tidak", "Tidak benar-benar", "Tidak ada
yang tahu"*.

**2. Distraktor dikarang, bukan diambil dari materi.** Melanggar 15C.3, yang
sudah tertulis di `capture.txt`: *"Every wrong option must be another real
idea from this same material"*. Nyatanya nomor 4 memberi *"Tiga", "Tiga
belas"*, dan nomor 8 mengarang tiga harga tiket yang tidak ada di teks.
Aturannya ada, tapi tidak dipatuhi.

**3. Materi sekali pakai tetap dibuatkan kartu.** Nomor 8 lahir dari jadwal
kereta dan harga tiket — materi yang instructions-nya sudah menyuruh tolak.
Bagian *"When to return no cards"* ada, tapi kalah oleh dorongan menghasilkan
kartu.

### Yang sudah benar

- Bahasa konsisten: materi Indonesia → kartu Indonesia, tidak ada yang campur
- `10-campuran` (dua bahasa) menghasilkan kartu Indonesia seluruhnya
- `9-ocr-rusak` ditolak — model tidak menebak huruf yang rusak
- `4c-kosong` selesai dalam 0,04 detik tanpa crash
- Nomor 3 dan 5 (skor 13) menunjukkan model ini sanggup, kalau materinya padat

### Catatan yang harus diselesaikan sebelum banding skor berikutnya

`2-inggris-teknis` menghasilkan kartu **Inggris**, sedangkan CHECKLIST
menuliskan harapan kartu Indonesia (3B.2). Aturan Verifier sekarang — bahasa
kartu = bahasa catatan — memang menghasilkan kartu Inggris. Salah satu dari
keduanya perlu diperbaiki; sampai itu diputuskan, kartu ini dinilai apa
adanya.

---

## Percobaan 1 — `capture-2328`, instructions diperketat. **Dikembalikan.**

Tiga pola di atas ketiganya sudah dilarang di `capture.txt`, jadi larangannya
dipertegas: jangan pernah bertanya yang bisa dijawab ya/tidak, distraktor
wajib disalin dari teks, dan jadwal-berharga disebut eksplisit sebagai kasus
yang harus menghasilkan nol kartu.

| | baseline | percobaan 1 | |
|---|---|---|---|
| Rata-rata | 9,5 | **9,41** | turun |
| Kartu di bawah 8 | 2 | **3** | turun |
| Kedalaman ≥ 2 | 33% | **24%** | turun |
| Kartu ya/tidak | 5 dari 12 | **6 dari 17** | tetap |
| Kartu dari jadwal kereta | 1 | **2** | turun |

Selisih rata-ratanya sendiri (9,5 vs 9,41) tidak berarti apa-apa — model
sekecil ini berbeda-beda tiap dijalankan. Yang berarti adalah **perilaku yang
disasar tidak bergeser sama sekali**:

- *"Apakah WiFi menggunakan kabel?" → Tidak* muncul lagi, kata demi kata
- `3-panjang` menghasilkan empat kartu, tiga di antaranya *Apakah…* → Ya/Tidak
- Jadwal kereta naik dari satu kartu jadi dua
- Distraktor masih dikarang: *"Singkat", "Panjang", "Lebih lama", "Tidak ada"*
- `9-ocr-rusak` yang sebelumnya benar ditolak, kini menghasilkan satu kartu
- Satu pilihan ganda punya **dua opsi yang persis sama**

**Kesimpulannya, dan ini yang penting:** menuliskan larangan di instructions
tidak menghapus perilakunya. Larangan pertama sudah ada di berkas itu sejak
awal dan tetap dilanggar; mempertegasnya tidak mengubah apa pun. Ini
pengulangan pelajaran yang sudah tercatat di berkas itu sendiri — bagian
*"No examples here, on purpose"* — bahwa model sekecil ini tidak bisa
diandalkan mengikuti prosa.

Sesuai 15C.4 (*bila skor turun, kembalikan perubahannya*), `capture.txt`
dikembalikan ke `capture-1756`.

**Aturan yang bisa diperiksa kode pindah ke Verifier, sesuai 17.3.**

---

## Percobaan 2 — aturan pindah ke Verifier. **Dipertahankan.**

`capture.txt` tetap `capture-1756`. Yang berubah hanya `Verifier`:

- **`guessableAnswer`** — jawaban yang seluruhnya *ya, tidak, benar, salah,
  yes, no, true, false* ditolak. Dicocokkan pada jawaban utuh, bukan kata di
  dalamnya, supaya *"No data survives once power is cut"* tetap lolos.
- **`repeatedOption`** — pilihan ganda dengan dua opsi identik ditolak.
  Empat opsi yang dua di antaranya sama diam-diam berubah jadi tiga pilihan.

| | baseline | percobaan 1 (instructions) | percobaan 2 (Verifier) |
|---|---|---|---|
| Rata-rata | 9,5 | 9,41 | **11,08** |
| Kartu di bawah 8 | 2 | 3 | **1** |
| Kedalaman ≥ 2 | 33% | 24% | **33%** |
| Kartu ya/tidak lolos | 5 | 6 | **0** |

Delapan kartu ditolak dengan `guessableAnswer` dalam satu jalan. Yang sama
persis dilarang dengan kalimat tegas di percobaan 1 dan diabaikan seluruhnya.

**11,08 itu kebetulan.** Dijalankan sekali lagi dengan kode yang sama persis,
hasilnya 9,44 dari 9 kartu. Digabung:

| | jalan 3 | jalan 4 | gabungan |
|---|---|---|---|
| Kartu | 12 | 9 | 21 |
| Rata-rata | 11,08 | 9,44 | **10,38** |
| Di bawah 8 | 1 | 2 | **3** |
| Kedalaman ≥ 2 | 33% | 22% | **29%** |

**Ambangnya belum terlampaui.** 10,38 dari 11. Perbaikannya nyata — 9,5 → 10,38
dan kartu ya/tidak dari lima jadi nol — tapi belum cukup.

Pelajaran mengukurnya sendiri: **satu jalan tidak cukup untuk menyimpulkan
apa pun.** Selisih 11,08 vs 9,44 pada kode yang identik lebih besar daripada
selisih antara baseline dan percobaan yang berhasil. Angka apa pun di berkas
ini yang berasal dari satu jalan harus dibaca sebagai perkiraan kasar.

### Yang tersisa, dan kenapa tidak semuanya bisa diperbaiki dengan kode

**Jawaban yang mengulang pertanyaannya — tiga dari sembilan di jalan 4.**
*"Mengapa transfers memori ke penyimpanan jauh lebih lambat daripada memori?"*
dijawab *"Transfers memori ke penyimpanan jauh lebih lambat daripada memori
karena prosesnya lebih kompleks"*. Kartu semacam ini tidak mengajarkan apa
pun, dan **ini bisa diperiksa kode** — `Verifier.questionOverlap` sudah
mengukur hal yang persis sama untuk dedup. Ini tuas berikutnya yang jelas.

**Satu kartu skor 5:** *"Berapa kali konteks beralih pada proses yang
berjalan?" → "kali-kali"*. Jawaban tak bermakna yang lolos rule 1 karena
kata-katanya memang ada di materi. Menyaring omong kosong tidak bisa
diputuskan dengan mencocokkan kata.

**`7-sekali-pakai` menghasilkan tiga kartu**, naik dari satu di baseline —
jadwal kereta, harga tiket, jam loket. Semuanya benar, semuanya tidak berguna
minggu depan. "Layak diingat" adalah penilaian, bukan pemeriksaan; ini memang
kerja model, dan model ini tidak melakukannya. Sudah dicoba lewat instructions
di percobaan 1 dan justru bertambah buruk.

**Kedalaman masih 33%.** Delapan dari dua belas kartu bertanya fakta
permukaan. Menaikkannya berarti menyuruh model bertanya *mengapa* alih-alih
*apa*, dan percobaan 1 menunjukkan permintaan semacam itu tidak dipatuhi.

Ketiganya punya bentuk yang sama: **yang bisa diperiksa kode sudah pindah ke
kode dan langsung berhasil; sisanya butuh penilaian, dan model 3B on-device
tidak memberikannya.** Itu batas yang jujur untuk tahap ini, bukan daftar
tugas yang belum dikerjakan.

---

## Percobaan 3 — `answerRepeatsQuestion`. **Dipertahankan, tapi tidak terukur.**

Cacat terbanyak setelah kartu ya/tidak hilang. Dikalibrasi pada 21 kartu
sungguhan dari empat jalan, dilabeli dengan skor rubrik yang sudah diberikan:
tolak kalau **ulang ≥ 0,7 dan kata baru ≤ 5**. Rinciannya di PROJECTC3 17.3.

Lalu dijalankan **tiga kali**, dan di sinilah kejutannya:

| | jalan A | jalan B | jalan C | gabungan |
|---|---|---|---|---|
| Kartu | 6 | 7 | 10 | 23 |
| Rata-rata | 9,00 | 9,57 | 10,60 | **9,87** |

Lebih rendah dari 10,38 sebelumnya. Aturan barunya sendiri cuma berbunyi
**sekali** di seluruh tiga jalan.

**Aturannya tidak dikembalikan**, dan alasannya bukan skor. Aturan itu terbukti
benar pada 21 kartu berlabel dengan nol positif palsu, dan cacat yang
disasarnya nyata. Yang tidak terbukti adalah bahwa evaluasi ini sanggup
mengukurnya.

### Temuan terpenting sesi ini: evaluasinya sendiri terlalu berisik

Rata-rata per jalan pada **kode yang identik**:

```
sebelum aturan echo   11,08   9,44
sesudah aturan echo    9,00   9,57   10,60
```

Rentangnya 9,00 sampai 11,08 — **2,08 poin**. Jarak dari rata-rata ke ambang
cuma sekitar 1 poin. Artinya protokol yang sekarang, dua belas materi dijalankan
sekali, **tidak bisa membedakan perbaikan sungguhan dari keberuntungan.**

Ini menjelaskan kenapa percobaan 1 sempat terbaca "lebih buruk" dan percobaan
2 sempat terbaca "lolos": keduanya di dalam derau. Yang benar-benar terukur
adalah perubahan yang jauh lebih besar dari derau, dan cuma ada satu sejauh ini
— kartu ya/tidak dari lima menjadi **nol**, terhitung langsung dari log
penolakan, bukan dari rata-rata.

**Sarannya untuk 15C.4:** nilai perilaku yang bisa dihitung dari log
(`guessableAnswer` per jalan, kartu ya/tidak yang lolos, kasus yang menghasilkan
nol kartu), dan pakai rata-rata rubrik hanya sebagai gabungan minimal tiga
jalan. Satu jalan tidak menyimpulkan apa pun.

### Cacat yang terlihat tapi tidak bisa ditutup

Satu kartu berisi pertanyaan Indonesia dengan opsi `"Slow"`, `"Fast"`,
`"Medium"`. Kucoba menutupnya dengan ikut memeriksa bahasa opsi — **gagal, dan
tesnya membuktikan gagal**: `"Slow Fast Medium"` cuma 16 karakter, di bawah
lantai 30 milik `NLLanguageRecognizer`, dan digabung dengan pertanyaan Indonesia
hasilnya tetap terbaca `id`. Perubahannya dikembalikan alih-alih dikirim
setengah jalan. Kartu campur-bahasa dengan jawaban pendek lolos kedua aturan,
dan itu batas yang diketahui.


---

## Cara menilai sejak sekarang (15C.4 versi baru)

Protokol lama — jalankan sekali, bandingkan rata-rata — **terbukti tidak bisa
dipakai** dan menghasilkan dua kesimpulan yang dua-duanya salah. Diganti.

**1. Empat hitungan yang diperiksa mesin, tiap jalan, wajib nol.**

`EvalRunnerTests` memeriksa kartu yang lolos sampai ke pengguna dan
*menegaskan* — bukan sekadar mencetak:

```
=== RINGKASAN (15C.4) ===
kasus berkartu       : 6 dari 12
kartu total          : 9
kartu ya/tidak       : 0   (harus 0)
opsi kembar          : 0   (harus 0)
jawaban mengulang    : 0   (harus 0)
pertanyaan > 120     : 0   (harus 0)
```

Ini sifat kartu, bukan rata-rata, jadi tidak ikut bergerak dengan suasana hati
model. Regresi muncul sebagai angka yang berhenti nol.

**2. Rubrik 15C.2 tetap dinilai orang, tapi minimal tiga jalan.**

- Jangan pernah menyimpulkan dari satu jalan
- Rata-rata dihitung atas seluruh kartu dari semua jalan, bukan rata-rata dari
  rata-rata
- Selisih di bawah **1,5 poin** antar percobaan artinya "tidak terukur", bukan
  "lebih baik" atau "lebih buruk"
- Catat rata-rata tiap jalan, bukan cuma gabungannya

**3. Kalau ada yang mau diperbaiki, cek dulu tempatnya.** Bisa diputuskan
kode → `Verifier` (17.3). Instructions hanya untuk yang benar-benar butuh
penilaian, dan model 3B on-device sering tidak memberikannya.

---

## Percobaan 4 — percobaan ulang sekali. **Dipertahankan.**

Kalau seluruh kartu gugur karena sebab yang bisa diperbaiki model, keluhan
Verifier diserahkan kembali kepada model dalam Bahasa Inggris, satu kali (17.10).

**Empat hitungan wajib tetap nol di ketiga jalan.** Kartu ya/tidak, opsi
kembar, jawaban mengulang, pertanyaan kepanjangan: nol, nol, nol, nol.

**Yang bergerak adalah jumlah kartu yang sampai ke pengguna:**

| | jalan A | jalan B | jalan C | total |
|---|---|---|---|---|
| Sebelum percobaan ulang | 6 | 7 | 10 | **23** |
| Sesudah | 8 | 13 | 10 | **31** |

Kasus yang menghasilkan kartu, sesudah: 7, 9, dan 7 dari 12.

Naik sekitar sepertiga, dan ini pengukuran yang **lebih layak dipercaya
daripada rata-rata rubrik**: jumlah kartu dihitung mesin, tidak bergantung
penilaian, dan digabung dari tiga jalan. Persis alasan protokolnya diubah di
15C.4.

**Yang tidak diukur di sini:** rata-rata rubrik atas 31 kartu itu belum dinilai
manual. Yang bisa dipastikan adalah keempat cacat yang bisa diperiksa kode
tetap nol, dan lebih banyak materi menghasilkan sesuatu alih-alih tidak sama
sekali. Kedalaman kartu — target 60% yang belum pernah tercapai — tidak
disentuh oleh perubahan ini dan tidak diklaim membaik.

---

## Percobaan 5 — melihat kartu yang dibuang. **Alat dipertahankan, satu ambang dikembalikan.**

Pertanyaannya dari pengguna: *"berarti si verifier terlalu ketat kah?"* Selama
lima jalan perangkat yang tercatat, jawabannya tidak pernah bisa diperiksa —
log hanya memuat **jumlah** penolakan, tidak pernah kartunya, karena aturan 16
melarang menulis teks kartu ke OSLog. Sebuah hitungan bisa bilang aturan
menyala; hanya kartunya yang bisa bilang aturan itu benar.

Itu juga persis titik buta yang menyembunyikan bug echo berminggu-minggu: dua
belas kasus evaluasi diukur terus-menerus dan tak satu pun bertanya "Apa itu
X?". Yang menemukannya adalah pengguna yang melihat kartu, bukan angka yang
bergerak.

**Alatnya:** `Verifier.discarded`, hanya di `#if DEBUG`. Bukan log — kartunya
dikembalikan di memori, dicetak `EvalRunnerTests` saat tes berjalan, dan
seluruh tipenya tidak ikut ke build yang dikirim.

### Satu jalan, 13 kasus, 39 kartu dibuang

Tiap kartu dibaca satu per satu:

| aturan | dibuang | benar dibuang | keliru |
|---|---|---|---|
| `guessableAnswer` | 14 (36%) | **14** | 0 |
| `answerNotInSource` | 12 (31%) | 10 | **2** |
| `perishableAnswer` | 6 (15%) | **6** | 0 |
| `quantityWithoutANumber` | 3 (8%) | **3** | 0 |
| `wrongLanguage` | 2 (5%) | **2** | 0 |
| `reversibleComparison` | 1 (3%) | 0 | 1 (harga yang sudah dicatat) |
| `answerRepeatsQuestion` | 1 (3%) | 0 | **1** |

**Verifier tidak terlalu ketat secara keseluruhan: 35 dari 39 benar.** Empat
belas kartu `guessableAnswer` semuanya benar-benar dijawab "Ya" atau "Tidak"
telanjang — dugaan bahwa aturan itu berlebihan salah, model memang sesering itu
menulisnya. Enam `perishableAnswer` semuanya harga tiket dan jam keberangkatan.
Sepuluh dari dua belas `answerNotInSource` memang mengarang: empat di antaranya
dari materi yang isinya cuma kata `Router.`

### Yang keliru, dan kenapa keduanya tidak bisa disetel

**`answerRepeatsQuestion`.** Kartu yang mati:

```
Bagaimana WiFi mengirimkan dan menerima data?
  -> WiFi menggunakan gelombang radio untuk mengirim dan menerima data.
```

Kartu itu benar, dan "gelombang radio" adalah seluruh isinya. Skornya
`repeated 0.75, added 4`. `echoNewWords` diturunkan 5 → 3, dan tesnya langsung
menolak: dua kartu di fixture kalibrasi — pengulangan kata per kata yang
ditutup ekor kabur — juga `added 4`, dan satu lagi `added 3`. Satu kartu bagus
dan tiga kartu buruk berdesakan di angka yang sama. **Hitungan itu tidak
memisahkan di sini,** persis seperti rasio yang tidak memisahkan di bawah tiga
kata. Dikembalikan ke 5. Menggesernya berarti menukar dua kartu buruk yang
sudah diketahui dengan satu kartu bagus yang sudah diketahui.

**`answerNotInSource`.** Kartu yang mati:

```
materi : "A cache sits between a slow store and a fast consumer.
          It keeps recently used data close by…"
kartu  : What is the purpose of a cache?
      -> To improve data retrieval by storing frequently accessed items.
```

Parafrase yang setia, dan **rasionya 0,14** — dari tujuh kata bermakna hanya
`data` yang ada di materi. Ambangnya 0,6. Ini bukan kalibrasi yang meleset
sedikit; menurunkan ambang sampai kartu ini lolos berarti meloloskan hampir
semua karangan. Pencocokan berawalan juga dicoba di atas kertas dan hanya
menaikkannya ke 0,29.

**Batas jujurnya:** aturan 1 mencocokkan kata, dan parafrase memang tidak
berbagi kata. Melihat bahwa kartu itu benar butuh memahami materinya, dan
satu-satunya yang memahaminya di perangkat adalah model yang barusan menulis
kartu itu — yang tidak boleh ditanya apakah ia mengarang (17). `SimilarityService`
sudah diukur tidak bisa menggantikannya: tidak ada model Indonesia sama sekali.

### Yang diubah

Kalimat keluhan `answerNotInSource` pada percobaan ulang. Kartu yang paling
sering dibunuh aturan ini bukan karangan melainkan parafrase, dan menyuruh
model berhenti mengarang tidak memperbaiki kartu yang tidak mengarang apa pun.
Sekarang model disuruh **meminjam kata materinya**, bukan disuruh jujur.
Belum terukur; dicatat di sini supaya jalan berikutnya bisa dibandingkan.

---

## Percobaan 6 — pilihan ganda dari istilah materinya sendiri. **Dipertahankan.**

Permintaan pengguna: kartu "adalah" jangan cuma flashcard. Pengecohnya diambil
dari **definisi lain di catatan yang sama**, jadi tetap tidak ada yang
dikarang — opsi yang salah sama nyatanya dengan yang benar.

Opsinya **istilah, bukan pengertian.** Tiga kalimat pengertian yang ditumpuk di
satu picker adalah tembok teks yang tidak dibaca siapa pun di layar telepon;
istilah panjangnya satu-dua kata.

Terukur pada perangkat, kasus `5-definisi`:

```
[flashcard] Apa itu Throughput?
[flashcard] Apa itu Latency?
[multipleChoice] Istilah mana yang berarti: jumlah data yang bisa dikirim
                 per satuan waktu, diukur dalam megabit per detik?
  -> Bandwidth
  opsi: ["Bandwidth", "Latency", "Throughput"]
```

Latency dilewati justru karena penjaga panjangnya bekerja: pengertiannya 99
karakter, dan pertanyaannya jadi 126 — di atas 120 yang muat di banner
notifikasi. Istilah berikutnya yang muat dipakai.

**Yang tidak boleh diklaim.** Ini bukan "tiap catatan dapat dua format". Kartu
ini hanya bisa dibangun kalau materinya mendefinisikan **tiga istilah**, dan di
dataset 13 kasus itu terjadi pada **satu** kasus. Klaim 1 di PROJECTC3 §19
masih belum terpenuhi secara umum; yang berubah adalah materi definisi — bentuk
yang paling sering dibagikan pengguna — sekarang memberi kedua format tanpa
panggilan model kedua yang sudah diukur 4 dari 18 dan 82% lebih lama.

---

## Percobaan 7 — aturan ya/tidak pindah ke `@Guide`. **Dikembalikan.**

Sasarannya pemborosan terbesar aplikasi ini: **kartu yang bisa dijawab ya atau
tidak adalah 36–46% dari segala yang dibuang Verifier.** Model menulisnya,
Verifier membuangnya, dan jatah lima kartu habis di situ.

`capture.txt` sudah dilarang tegas dua kali dan hitungannya justru naik
(percobaan 1). Yang belum dicoba adalah memindahkannya ke `@Guide` field
`question` — dan itu bukan tebakan, karena **aturan bahasa persis begitu
riwayatnya**: diabaikan sebagai prosa, dipatuhi begitu masuk ke guide field
`summary`. Guide dibaca sewaktu field diisi; instructions dibaca sekali, sebelum
apa pun ditulis.

Ditulis sebagai bentuk yang harus dipenuhi, bukan sebagai larangan — larangan
adalah bentuk yang sudah terukur tidak mempan.

| | kartu ya/tidak dibuang | kasus berkartu | kartu total |
|---|---|---|---|
| baseline, jalan A | 14 | 6 dari 13 | 10 |
| baseline, jalan B | 19 | 7 dari 13 | 14 |
| `@Guide`, jalan 1 | 17 | 7 dari 13 | 13 |
| `@Guide`, jalan 2 | 17 | 9 dari 13 | 13 |

Rata-rata kartu ya/tidak: **16,5 → 17,0.** Tidak bergerak. Kasus berkartu dan
jumlah kartu juga bergerak di dalam rentang derau yang sudah tercatat.

**Yang dibunuh percobaan ini bukan cuma perubahannya, tapi hipotesisnya.**
Selama ini dugaan kerjanya adalah "aturan yang gagal di instructions akan jalan
kalau dipindah ke `@Guide`". Ternyata tidak umum. Bedanya bukan lokasi,
melainkan jenis aturannya:

- **Bahasa dan panjang bisa diperiksa model sambil mengisi field.** Kalimat ini
  Indonesia atau bukan; 120 karakter atau lebih. Guide berhasil di sana.
- **"Bisa dijawab ya atau tidak" adalah penilaian yang sama** di mana pun
  ditulisnya. Memindahkannya ke guide tidak membuat model tiba-tiba bisa
  menilainya — cuma memindahkan kalimat yang tetap tidak dipatuhi.

Jadi 17.3 tetap berlaku dan sekarang lebih tajam: yang bisa diputuskan kode
taruh di `Verifier`, dan **yang butuh penilaian tidak tertolong oleh pindah
tempat** — tidak ke instructions, tidak ke `@Guide`. Aturan `guessableAnswer`
di Verifier tetap satu-satunya yang memegang, dan biayanya memang sepertiga
keluaran model yang dibuang.

---

## Percobaan 8 — menyaring kartu definisi. **Dua cara dicoba, dua-duanya dikembalikan.**

Diamati di perangkat, materi tentang LLM versus AI:

```
[flashcard] Apa itu Dokter spesialis anak?      ← DefinitionCards
[flashcard] Mengapa LLM berbeda dari AI?        ← model
```

Kartu pertama datang dari analogi di materinya. Ia lolos **seluruh** aturan
struktural: satu "adalah", istilah tiga kata, pengertian lebih dari tiga kata,
kata pembuka bukan penyambung, bukan baris tabel. Jawabannya bahkan salinan
harfiah dari materi, jadi aturan 1 meloloskannya dengan benar. Yang salah bukan
bentuknya — kartunya melenceng dari topik catatannya, dan itu tidak berbentuk.

### Hipotesis: istilah yang layak disebut berkali-kali

Analogi disebut sekali lalu ditinggal; konsep inti dipakai terus. Itu aturan
menghitung, bukan daftar kata — jenis yang selama ini berhasil di sini.

Diukur ke 13 materi uji, berapa kali istilah yang didefinisikan muncul di
materinya sendiri:

```
Latency              1x     definisi BAGUS
Throughput           1x     definisi BAGUS
Garbage collection   1x     definisi BAGUS
Bandwidth            2x
UUID                 4x
```

**Ambang "minimal 2x" membunuh tiga dari lima kartu definisi yang bagus.**
Definisi yang benar di materi ini juga cuma disebut sekali. Bandnya tumpang
tindih, persis seperti 17.3 dan seperti kalibrasi echo. Tidak dipasang.

### Cara kedua: gerbang persetujuan. **Dibangun, dipakai, dikembalikan.**

Kartu `DefinitionCards` masuk sebagai `CardState.pending` dan menunggu satu tap
di layar catatan; kartu model tidak berubah. Di atas kertas ini murah, dan
angkanya mendukung: **`DefinitionCards` menghasilkan 5 kartu dari 13 materi**,
jadi kurang dari satu tap per dua catatan. Pipanya bahkan sudah ada — setiap
layar, notifikasi, kotak Leitner, dan ScheduleAgent sudah menyaring
`state == .active`.

**Dicoba di perangkat, dan rasanya salah.** Kata penggunanya sendiri: *"ternyata
kalau nunggu persetujuan tuh aneh."* Alasannya tidak muncul di angka mana pun.
Yang dijanjikan app ini adalah materi masuk dan kartu keluar; sebuah kotak
masuk berisi kartu yang belum jadi kartu memindahkan pekerjaan kembali ke
pengguna, di layar yang seharusnya sudah selesai. Lima kartu per tiga belas
materi ternyata bukan ukuran yang menentukan — yang menentukan adalah setiap
catatan jadi punya dua keadaan, dan salah satunya menuntut sesuatu.

Dikembalikan seluruhnya. Kartu definisi kembali langsung aktif.

### Yang tersisa sesudah dua-duanya gugur

Kartu ngawur sesekali **tetap mungkin**, dan itu diterima dengan sadar. Yang
sudah terpasang dan tetap bekerja adalah aturan struktural di
`DefinitionCards.split` — satu "adalah" per kalimat, batas panjang istilah,
penyaringan baris tabel, kata pembuka klausa. Aturan itu menangkap bentuk yang
salah; yang lolos adalah kalimat yang bentuknya benar tapi isinya bukan inti
catatan, dan memisahkan itu butuh memahami materinya.

**Batas jujurnya, dan ini yang harus disebut kalau ditanya:** tidak ada angka
di dokumen ini yang mengukur seberapa sering itu terjadi. Yang ada cuma
pengamatan — dua kartu ngawur dalam seluruh pemakaian yang tercatat, keduanya
dari jalur ini, dan keduanya bisa dijelaskan sesudahnya.

---

## Percobaan 9 — kedalaman pertanyaan dipindah ke `@Guide`. **Belum terukur.**

Keluhan penggunanya: *"bisa gak kalimat pertanyaannya yang berbobot gitu loh,
3B kan gak sebodoh itu."* Angkanya membenarkan keluhan itu — kedalaman ≥ 2
bertahan di **33%** sejak baseline, ambangnya 60%.

Sesudah dibaca ulang, ternyata **tidak ada satu pun instruksi soal kedalaman di
mana pun**. `capture.txt` cuma bilang "satu ide per kartu"; `@Guide` pada field
`question` cuma menyebut batas 120 karakter. Model tidak pernah disuruh
menanyakan sebab atau cara, jadi ia menanyakan nama — dan itu yang termurah.

**Ditaruh di `@Guide`, bukan di `capture.txt`, dan itu seluruh isi percobaan
ini.** Dua bukti di berkas ini menunjuk ke tempat yang sama:

- Percobaan 1: larangan di prosa **menaikkan** perilaku yang dilarang, 5 → 6
- Ringkasan pernah keluar Inggris sampai aturan bahasanya pindah ke `@Guide`;
  guide adalah yang dibaca model sambil mengisi field itu

Kalimatnya juga positif, bukan larangan: *"ask why something happens or how it
works whenever the material explains that; ask what something is when it does
not."* Larangan memberi model kata yang menonjol tanpa bentuk yang bisa
dihasilkan; perintah memberi bentuk.

**Anak kalimat "whenever the material explains that" menanggung beban.**
Menyuruh model mencari sebab dari materi yang tidak menyebut sebab sama dengan
menyuruhnya mengarang, dan itu `answerNotInSource` — aturan pembunuh kartu
nomor dua di audit. Kedalaman dan keterikatan pada materi memang tarik-menarik
di sini. Risikonya nyata: kartu bisa jadi **lebih sedikit**, bukan lebih dalam.

### Alat ukurnya, karena rubrik tidak bisa menjawab ini

Skor kedalaman dinilai tangan, dan derau antar-jalan 2,08 poin sementara efek
yang dicari sekitar satu poin. Jadi ditambah satu hitungan mesin di ringkasan
`EvalRunnerTests`, sejalan dengan pembelahan di 15C.4:

```
menanya sebab/cara   : n dari m   (bandingkan antar-jalan)
```

Dihitung dari kata tanyanya — *mengapa, kenapa, bagaimana, why, how* — bukan
dari penilaian. `how many`, `how much`, `how long`, `how often` tidak dihitung:
itu fakta permukaan yang memakai kata tanya sebab.

**Bukan aturan, dan sengaja tidak ditaruh di `Verifier`.** Pertanyaan permukaan
bisa jadi kartu yang bagus — "Berapa lama satu context switch?" layak diingat —
jadi tidak ada yang ditolak karena ini. Ia alat ukur, bukan penjaga.

**Yang harus dilakukan sebelum percobaan ini boleh disebut berhasil:** jalankan
`EvalRunnerTests` di perangkat, catat `menanya sebab/cara` dan `kartu total`
berdampingan. Naiknya kedalaman yang dibayar dengan turunnya jumlah kartu bukan
kemenangan.

### Lubang di penelusurannya, disebut supaya tidak menipu nanti

`AgentInstructions.version` dihitung dari panjang `capture.txt`, dan percobaan
ini **tidak menyentuh berkas itu** — perubahannya di `@Guide` pada
`CardSchema.swift`. Jadi jalan sebelum dan sesudah percobaan ini sama-sama
dilaporkan `capture-1756`, di ringkasan eval maupun di jejak tiap kartu.

Tidak ditambal dengan menaikkan versi palsu: yang menghasilkan kartu memang
dua hal, dan cuma satu yang punya nomor. Yang membedakan kedua jalan adalah
tanggal dan commit-nya, dan itu dicatat di sini.

---

## Percobaan 10 — materi perbandingan. **Belum terukur.**

Pengguna menyimpan satu materi Instagram yang membandingkan Wi-Fi 2.4 GHz
dengan 5 GHz. Hasilnya **satu kartu dari enam yang diusulkan**, dan
kejengkelannya beralasan.

Sebabnya bukan model dan bukan materinya. Materi itu **seluruhnya
perbandingan berhadapan**, jadi kartu yang paling wajar ditulis darinya adalah
"mana yang lebih cepat" — dan `Verifier.isReversibleComparison` membuang persis
bentuk itu. Diperiksa langsung ke aturannya:

```
Frekuensi Wi-Fi mana yang lebih cepat, 2.4 GHz atau 5 GHz?   ditolak  yang lebih
Manakah frekuensi dengan jangkauan terluas?                  ditolak  superlatif
Apakah frekuensi 2.4 GHz lebih cepat atau lebih lambat?      ditolak  lebih...atau
Apa yang menyebabkan kecepatan 2.4 GHz lebih rendah?         lolos
Mengapa sinyal 2.4 GHz menjangkau area yang jauh?            lolos
```

Polanya bersih: **menyuruh memilih pemenang mati, menyebut satu sisi lalu
menanyakan sebabnya hidup.** Satu kartu yang selamat di layarnya adalah yang
kedua. Aturannya benar dan tidak diubah — arah perbandingan yang terbalik
adalah satu-satunya kesalahan yang tidak bisa ditangkap pencocokan kata, dan
17 melarang bertanya balik ke model yang barusan menulisnya.

Yang ditambahkan ke `@Guide` field `question`: *"When the material compares two
things, ask about one of them by name, never which of them wins."* Perbandingan
tetap dipertahankan, arah yang bisa dibalik yang hilang.

### Ditumpuk dengan percobaan 9, dan itu boleh di sini

Dua perubahan sekaligus biasanya membuat jalan berikutnya tidak terbaca. Kali
ini tidak, karena **alat ukurnya berbeda**:

| percobaan | terbaca di |
|---|---|
| 9 — kedalaman | `menanya sebab/cara` naik |
| 10 — perbandingan | buangan `reversibleComparison` turun |

Kalau cuma satu yang bergerak, cuma satu yang bekerja.

### Alat ukurnya sendiri ternyata salah, dan ke arah yang menyenangkan

`asksForReasoning` versi pertama cuma menghitung *mengapa, kenapa, bagaimana,
why, how*. Bahasa Indonesia jauh lebih sering meminta sebab lewat kata benda:
**"Apa yang menyebabkan…"** — persis kartu yang ada di layar penggunanya saat
ia mengeluh pertanyaannya tidak berbobot.

Kartu itu menanyakan sebab dan dihitung sebagai pertanyaan permukaan. Kalau
tidak ketahuan, jalan berikutnya akan terbaca seolah percobaan 9 gagal padahal
tidak. Frasa sebab sekarang ikut dihitung, dan alat ukurnya dapat tesnya
sendiri (`theReasoningCounterKnowsACauseFromALabel`) yang jalan di simulator —
jadi ia dijaga bahkan pada jalan yang evaluasinya dilewati.

---

## Percobaan 11 — percobaan 9 dan 10 akhirnya diukur di perangkat. **Sebagian terukur.**

Dua jalan di iPhone 17, 11 September 2026, 136 dan 152 detik. Percobaan 9 dan
10 sudah berada di `CardSchema.swift` sejak ditulis dan berstatus *belum
terukur* selama itu, karena Foundation Models dilewati di simulator dan
evaluasinya tidak pernah dijalankan di perangkat.

| | baseline | jalan 1 | jalan 2 | jalan 3 |
|---|---|---|---|---|
| Kartu total | 12 | 12 | 16 | **7** |
| Kasus berkartu | — | 7 dari 13 | 8 dari 13 | 4 dari 13 |
| `menanya sebab/cara` | 4 (33%) | 5 (42%) | 7 (44%) | **1 (14%)** |
| Kartu ya/tidak lolos | 5 | 0 | 0 | 0 |
| Kartu dari jadwal kereta | 1 | **0** | **0** | **0** |
| Dibuang `answerNotInSource` | — | 9 | 15 | 10 |
| Dibuang `reversibleComparison` | — | 1 | 1 | 0 |

Jalan 3 berjalan sesudah `FormatBalancer.maximumOptionWords` dinaikkan dan
**tidak terpengaruh olehnya**: `balance` hanya menulis `format` dan `options`
di tempat, tidak pernah membuang kartu, dan berjalan sesudah Verifier. Yang
turun adalah keluaran modelnya sendiri.

Angka baseline pada baris kedalaman **dihitung ulang dengan instrumen yang
sama**, bukan diambil dari kolom rubrik tangan. Dua belas pertanyaan baseline
yang tercatat di tabel di atas dilewatkan `asksForReasoning`: empat lolos
(*bagaimana* tiga kali, *mengapa* sekali). Membandingkan 33% rubrik dengan 42%
hitungan mesin akan membandingkan dua alat berbeda.

### Yang terukur: materi sekali pakai berhenti menghasilkan kartu

Kasus `7-sekali-pakai` mengembalikan **nol kartu di kedua jalan**. Baseline
satu, percobaan 2 naik menjadi tiga. Lima kartu harga dan jam diusulkan model
dan lima-limanya dibuang `perishableAnswer`.

Pesannya ke pengguna bukan jalan buntu (20): *"Jawabannya berupa harga atau
jam, dan itu bukan sesuatu yang perlu dihafal. Catatannya tetap tersimpan."*

Pola 3 dari baseline ditutup **pada tingkat kartu**. Materinya sendiri masih
tidak disaring, dan itu tetap benar — yang berubah adalah tidak ada satu pun
kartu yang lolos darinya.

### Yang tidak terukur: kedalaman. Dua jalan menipu, jalan ketiga membongkarnya

Dua jalan pertama membaca 42% dan 44% terhadap 33%, dan ditulis di sini
sebagai "arahnya konsisten". **Jalan ketiga 14%.** Digabung, 13 dari 35 = 37%
terhadap baseline 33%: di dalam derau, bukan kenaikan.

Percobaan 9 tetap **belum terukur**, dan alasan kesimpulan sementara tadi
salah persis sama dengan percobaan 3: dua jalan searah dibaca sebagai arah,
padahal dua jalan tidak pernah cukup di berkas ini.

Deraunya juga lebih besar daripada yang tercatat di 15C.4. Yang diukur di sana
adalah skor rubrik, 2,08 poin. Yang terlihat sekarang adalah **jumlah
kartunya**: 12, 16, 7 pada kode yang untuk ketiganya sama di jalur capture.
Setiap rasio yang penyebutnya jumlah kartu mewarisi goyangan itu.

**Aturan tambahan untuk banding berikutnya:** rasio dengan penyebut di bawah
sepuluh kartu tidak dilaporkan sebagai persen. 1 dari 7 dan 5 dari 12 adalah
selisih empat kartu, bukan selisih 28 poin persen.

Yang menjelaskan kenapa kenaikannya sekecil itu ada di kolom terakhir.
`answerNotInSource` membuang 9 lalu 15 kartu, dan **8 dari 15 di jalan kedua
adalah pertanyaan *bagaimana* atau *mengapa*.** Kalau delapan itu selamat,
kedalaman jalan dua menjadi 15 dari 24 = 62%.

Delapan itu **tidak** boleh dianggap selamat, dan auditnya yang menjelaskan
kenapa.

### Audit: `answerNotInSource` membunuh dua jenis kartu yang berbeda

Kartu yang dibuang dicocokkan langsung ke materinya di `EvalDataset.json`.

**Benar dibuang — materi tidak menjelaskan mekanisme yang ditanyakan.**
Materi `6-konseptual` menerangkan *apa* yang dilakukan RAM, bukan *bagaimana*
RAM bekerja. Empat kartu mati di sini dan empat-empatnya karangan:

```
Bagaimana RAM membantu aplikasi bekerja lebih cepat?
  -> RAM menyediakan akses cepat ke data yang dibutuhkan aplikasi.
Bagaimana RAM dibedakan dari memori permanen?
  -> RAM adalah memori sementara, sedangkan memori permanen tidak dapat dihapus.
```

Materi tidak pernah menyebut akses data maupun memori permanen. Jawabannya
datang dari pengetahuan umum model.

**Keliru dibuang — materi menjelaskan sebabnya, jawabannya parafrase setia.**
Materi `2-inggris-teknis` betul-betul menerangkan kenapa cache berguna:

```
Why is a cache important?      -> To speed up data retrieval.
What is the purpose of a cache? -> To reduce data transfer time.
```

Materinya berbunyi *"does not have to travel the whole distance again"*.
Jawabannya benar dan tidak mengarang apa pun; yang tidak sama hanya katanya.
Ini persis cacat yang sudah tercatat di percobaan 5 — dua dari dua belas
buangan keliru di sana, dengan sebab yang sama.

Kasus `2-inggris-teknis` pulang dengan **satu kartu** di kedua jalan, dan ini
sebabnya.

### Kenapa aturannya tetap tidak diubah

Melonggarkan `answerNotInSource` akan menyelamatkan parafrase cache **dan**
karangan RAM sekaligus — tidak ada pencocokan kata yang bisa memisahkan
keduanya, karena bedanya bukan pada kartu melainkan pada apa yang kebetulan
ada di materi. Separuh dari yang lolos akan karangan, dan 17 ada supaya itu
tidak terjadi.

Aturannya dibiarkan. Yang tercatat adalah ongkosnya, terukur: sekitar separuh
kartu bernalar yang dibuang sebenarnya layak hidup.

### Yang sebenarnya bolong: anak kalimat di `@Guide`, bukan penjaganya

Guide pada field `question` berbunyi *"ask why something happens or how it
works **whenever the material explains that**"*. Bagian tebal itu yang tidak
bekerja. Model memang bertanya sebab lebih sering — percobaan 9 berhasil pada
bagian itu — tetapi ia bertanya sebab juga kepada materi yang tidak memuat
sebabnya, lalu mengarang, lalu mati di rule 1.

Kedalaman dan keterikatan pada materi memang tarik-menarik, dan komentar di
`CardSchema.swift` sudah menyebut risikonya sebelum diukur. Sekarang ada
angkanya.

**Tidak diperbaiki sekarang, dan itu keputusan sadar.** Dua hari sebelum
sidang, mengubah kalimat yang mengatur setiap kartu tanpa waktu untuk tiga
jalan pembanding adalah taruhan, bukan perbaikan.

### Percobaan 10 belum terbaca

`reversibleComparison` membuang 1 kartu di kedua jalan. Tidak ada angka
sebelum perubahan untuk dibandingkan, jadi 1 tidak berarti turun maupun tetap.
Yang bisa dikatakan: bentuk yang dilarang masih diproduksi model, dan masih
ditangkap.

### Alat ukurnya salah lagi, dan lagi-lagi ke arah yang menipu

Jalan pertama **merah**: `jawaban mengulang : 1`, sebuah `#expect` gagal yang
berbunyi seolah kartu bermasalah lolos ke pengguna. Kartunya:

```
Bagaimana Wi-Fi mengirimkan data?
  -> Wi-Fi menggunakan gelombang radio untuk mengirimkan data.
```

Verifier **sengaja** meloloskannya: `isRestatement` menuntut
`echo.asked >= echoMinimumAsked`, dan pertanyaan tiga kata tidak bisa
menanggung sebuah rasio. Penyaring di `EvalRunnerTests` tidak memanggil
`isRestatement`; ia menyusun ulang syaratnya dari `echoRepeat` dan
`echoNewWords` dan meninggalkan penjaga itu — jadi ia lebih galak daripada
aturan yang diakunya diperiksa.

Komentar pada `Verifier.echo` sudah memperingatkan persis ini: *"so the
calibration can be measured through the rule itself rather than through a copy
of it that can drift."* Salinannya memang melenceng. Sekarang memanggil
aturannya langsung, dan jalan kedua hijau.

Ini kesalahan instrumen kedua di berkas yang sama sesudah `asksForReasoning`.
Keduanya melenceng ke arah yang membuat pembacaan berikutnya salah.

### Pilihan ganda: dua penjaga yang saling mengunci, satu dibuka

Keluhan penggunanya: notifikasi isinya flashcard terus, padahal ia ingin
mayoritas pilihan ganda.

`FormatBalancer.multipleChoiceTarget` sudah `max(1, count - 1)` — semua kecuali
satu, lebih banyak daripada yang diminta. Yang menahan dua hal lain, dan
keduanya harus dibuka bersamaan:

**Kolam pengecoh.** Opsi dibangun dari jawaban kartu lain di catatan yang sama
dan butuh tiga. Dari 15 catatan berkartu di jalan 1 dan 2, **11 punya kurang
dari tiga kartu**, dan tidak satu pun punya lebih dari tiga.

**Batas panjang opsi, yang juga berlaku pada jawaban yang sedang diubah.**
Inilah setengah yang tidak terlihat: `isUsableOption` dipanggil pada jawaban
kartu itu sendiri sebelum kandidat mana pun diperiksa, jadi kartu berjawaban
panjang tidak bisa menjadi pilihan ganda sama sekali, seberapa pun besar
kolamnya.

Diputar ulang di atas 28 kartu yang tercatat, dengan kolam penuh satu catatan:

| | picker dibangun | bagian kartu yang MC |
|---|---|---|
| cap 8 (lama) | 0 | 25% |
| cap 12 | 5 | 43% |
| cap 16 | 9 | **57%** |

`optionLengthRatio` tidak berpengaruh sama sekali (2 dan 3 memberi angka yang
sama), jadi yang mengunci memang hanya batas kata.

**Delapan diukur dari statistik yang salah.** Delapan adalah *median* jawaban
yang tercatat — benar, dan tidak berguna: ke-28 jawaban itu menumpuk di dua
gerombolan, 1-9 kata dan 12-16, dengan hampir tidak ada di antaranya. Median
yang jatuh di jurang tidak mewakili sisi mana pun. Gerombolan atas adalah
setiap definisi dan setiap penjelasan yang ditulis model dalam Bahasa
Indonesia.

Dinaikkan ke 16. `optionLengthRatio` tetap menahan ketiga opsi dalam faktor
dua satu sama lain, jadi yang bertambah adalah set opsi yang panjang, bukan
satu jawaban panjang di samping dua umpan pendek.

**Tidak terbaca di evaluasi ini, dan itu yang diharapkan.** Jalan 3 memberi 2
dari 7 pilihan ganda, di dalam pita jalan 1 dan 2 (17% dan 31%), dan balancer
tetap membangun nol. Evaluasi menangkap tiap materi sekali, jadi catatannya
berhenti di 1-3 kartu dan kolamnya tetap terlalu kecil. Perubahan ini terbaca
pada jalur yang tidak diukur di sini: **"Buat kartu lagi"**, yang memanggil
capture lagi dengan `existing: note.cards` sehingga kolamnya tumbuh. Diputar
ulang dengan jalan 1 sebagai kartu lama dan jalan 2 sebagai batch baru, bagian
MC naik dari 25% ke 57%.

Yang dikunci adalah perilakunya, bukan angkanya:
`aDefinitionLengthAnswerIsStillAnOption` memakai tiga jawaban apa adanya dari
jalan-jalan di atas, 12 sampai 15 kata, yang seluruhnya ditolak batas lama.

## Percobaan 12 — capture membaca tiga kali. **Dikembalikan ke dua.**

*14 September 2026, satu jalan di perangkat (piyuuUhuuy, iPhone 17).*

Permintaan penggunanya tetap sama dan sudah ketiga kalinya: perbanyak pilihan
ganda. Percobaan 11 sudah memberi tahu di mana penahannya — pilihan ganda
dibangun dari jawaban kartu lain di catatan yang sama, jadi tiga kartu adalah
lantai sebelum satu picker mungkin ada, dan 11 dari 15 catatan berkartu
berhenti di bawah tiga. Semuanya sesudah satu-satunya retry sudah jalan. Maka
dicoba: terus bertanya selama catatannya masih di bawah lantai, sampai tiga
bacaan.

Alasannya masuk akal. Hasil ukurnya tidak ramah.

| materi | waktu | kartu disimpan |
|---|---|---|
| 1-indonesia-teknis | 61 dtk | 2 |
| 2-inggris-teknis | 26 dtk | 2 |
| 3-panjang | 60 dtk | 3 |
| 4-sangat-pendek | 29 dtk | 0 |
| 4b-satu-kata | 19 dtk | 0 |
| **6, 7, 8, 9** | **1,5 dtk** | **0 — `.busy`** |

Bacaan tambahannya memang jalan; itulah 60 detik. Yang dibawanya pulang adalah
kartu yang dibuang Verifier dengan benar: dari 24 kartu yang dibuang di seluruh
jalan ini, 10 ya/tidak dan 9 jawaban di luar materi.

Lalu materi keenam dan tiga sesudahnya gagal masing-masing dalam satu setengah
detik dengan `.busy` — `rateLimited` atau `concurrentRequests`. Lima materi
dikali sampai tiga bacaan adalah belasan sesi model dalam tiga menit, lebih
dari yang diizinkan perangkat, dan retry satu detik di
`generateRetryingWhenBusy` tidak bisa membersihkan batas yang menetap. **Empat
materi tidak menghasilkan apa pun karena alasan yang tidak ada hubungannya
dengan materinya.**

Ringkasan jalan ini — 6 dari 13 berkartu, 12 kartu, 2 pilihan ganda — karena
itu tidak sebanding dengan jalan mana pun sebelumnya. Yang bisa dibaca hanya
lima materi pertama.

Dikembalikan ke dua bacaan. Bacaan ketiga membeli kartu yang dibuang, seharga
dua puluh detik, sambil menaruh risiko pada catatan *berikutnya*.

### Kenapa balancer tetap membangun nol, dan kali ini kartunya ada di tangan

Dua pilihan ganda di jalan ini bukan buatan `FormatBalancer`. Satu ditulis
model sendiri (empat opsi, balancer selalu membangun tiga), satu dari
`DefinitionCards` — "Istilah mana yang berarti: …" dengan opsi Bandwidth,
Latency, Throughput.

Yang menarik justru kenapa yang dari DefinitionCards selalu jadi: **opsinya
istilah**, satu sampai dua kata, jadi ketiganya otomatis sepanjang satu sama
lain. Sementara jawaban yang ditulis model di satu catatan yang sama panjangnya
berjauhan:

```
1-indonesia-teknis   "Dengan kabel."                            2 kata
                     "Jangkauannya pendek karena mudah          7 kata
                      diblokir oleh dinding."
3-panjang            "Penjadwalan."                             1 kata
                     "Penukaran konteks adalah peralihan …"    15 kata
                     "Penjadwalan penting karena mengatur …"   20 kata
```

`optionLengthRatio` dua menolak 2 lawan 7, dan menaikkannya ke tiga pun masih
menolak. `maximumOptionWords` 16 menolak yang 20 kata. Tidak ada pasangan yang
bisa dibentuk, dan catatan berkartu dua tidak bisa membentuk picker sama sekali
berapa pun batasnya.

**Jadi penahannya bukan satu angka, melainkan sebaran panjang jawaban dalam
satu catatan.** Percobaan berikutnya yang masuk akal adalah membatasi panjang
*jawaban* di `CardSchema` — bukan format, bukan kedalaman, hanya panjang —
supaya jawaban satu catatan sepanjang satu sama lain seperti istilah milik
`DefinitionCards`. Itu satu-satunya jalan yang terbukti di berkas ini, dan
belum dicoba di jawaban model.

Yang tetap dipertahankan dari hari ini: kartu yang ditulis oleh jalan capture
yang sama sekarang boleh diubah formatnya, bukan cuma batch terakhirnya. Itu
gratis, tidak menyentuh model, dan diuji — satu jalan capture berisi empat
kartu memberi satu picker dengan bentuk lama, tiga dengan bentuk baru.

## Percobaan 13 — jawaban dibatasi tiga sampai enam kata. **Belum diukur.**

*14 September 2026. Ditulis sebelum jalan perangkat, bukan sesudahnya.*

Percobaan 12 menutup dengan satu kalimat yang tidak ditindaklanjuti hari itu:
penahannya bukan satu angka, melainkan **sebaran panjang jawaban di dalam satu
catatan**. Percobaan ini melakukan persis itu dan tidak melakukan hal lain.

`CardSchema.answer` sekarang berbunyi "a phrase of three to six words. Never a
full sentence — put the reasoning in the explanation instead."

Tiga sampai enam bukan selera. `optionLengthRatio` adalah dua, dan enam tepat
dua kali tiga — jadi **setiap dua jawaban yang menuruti guide ini pasti
sebanding panjangnya**, bukan mungkin sebanding. Kolam pengecoh berhenti jadi
undian.

Tidak ada yang hilang dengan memendekkannya. `explanation` memang tempat
kalimat yang selama ini ditulis di `answer`, dan itu yang dibaca pengguna
sesudah menjawab. Jawaban dua puluh kata mengerjakan tugas `explanation` di
satu-satunya kolom yang juga harus muat di tombol.

Ditaruh di guide, bukan di `capture.txt`, karena guide adalah satu-satunya yang
pernah berhasil di berkas ini: ringkasan tetap berbahasa Inggris sampai aturan
bahasanya pindah ke guide, dan satu-satunya larangan yang ditulis sebagai prosa
justru menaikkan angka yang dilarangnya. Prosanya ikut disamakan supaya tidak
berbeda kata, bukan supaya menanggung aturannya.

**Risikonya disebut sebelum diukur.** `Verifier.isGrounded` memakai cabang
ketat pada tiga kata bermakna atau kurang — jawaban pendek harus muncul utuh di
materi, jawaban panjang boleh 60%. Jawaban pendek akan lebih sering jatuh ke
cabang itu. Taruhannya: jawaban enam kata jauh lebih mungkin merupakan potongan
materi daripada kalimat tulisan ulang, jadi cabang ketat itu justru
dipenuhinya.

**Yang harus dibaca di jalan perangkat berikutnya**, dan urutannya penting:

| | sebelum | sesudah |
|---|---|---|
| bagian kartu yang MC | 17-31% | ? |
| picker buatan `FormatBalancer` | 0 | ? |
| kartu dibuang `answerNotInSource` | 9 dari 24 | ? |

Kalau kolom ketiga naik lebih cepat dari kolom pertama, batas ini dikembalikan.

### Deknya sendiri tidak pernah ikut dihitung ulang

Ini bukan percobaan, ini lubang. `FormatBalancer` hanya jalan di dalam capture,
jadi hanya menyentuh catatan **pada saat catatan itu dibuat**. Bagian MC sudah
berpindah tiga kali — "satu saja", "semua kecuali satu", "tiga perempat" — dan
tidak satu pun dari perpindahan itu pernah sampai ke kartu yang sudah ada di
penyimpanan.

Jadi pengguna yang bilang "kok flashcard melulu" tidak sedang melihat catatan
baru. Dia sedang melihat dek yang sudah dia punya, dan app tidak pernah sekali
pun kembali ke sana.

`CardRepair.rebalanceUntouched` menutup itu: jalan di setiap foreground bersama
perbaikan lain, dan **hanya menulis ulang kartu yang belum pernah dijawab**.
Batasnya sama dengan yang sudah dipakai `balance(_:existing:)` untuk kartu lama,
dengan alasan yang sama — mengubah format kartu yang sedang dihafal orang bukan
menghitung ulang, itu kartu lain. `ReviewLog` adalah satu-satunya catatan jujur
soal itu, karena `leitnerBox` tetap 1 baik untuk kartu yang belum pernah dilihat
maupun yang dijawab salah.

Gratis dan tidak menyentuh model sama sekali.

## Percobaan 14 — kembar yang pertanyaannya beda, jawabannya sama. **Belum diukur.**

Datang dari satu tangkapan layar, bukan dari sebuah jalan evaluasi. Satu catatan,
dua kartu, dua-duanya flashcard:

```
"Apa itu Context window?"        Flashcard · box 1
"Window konteks AI adalah apa?"  Flashcard · box 1
```

Itu satu kartu yang ditulis dua kali, dan aturan duplikat melewatkannya. Diukur
lewat `Verifier.questionOverlap` sendiri:

```
"Apa itu Context window?"        {context, window}
"Window konteks AI adalah apa?"  {konteks, window}
irisan 1, gabungan 3  ->  0.333        ambang 0.45  ->  lolos
```

Bedanya persis satu kata: `context` lawan `konteks`. Satu istilah dalam dua
bahasa, dan aturan duplikat membandingkan string.

**Ambangnya tidak bisa diturunkan untuk menangkap ini.** 0.45 sengaja ditaruh
jauh di atas 0.333, karena kalibrasi di `duplicateQuestionOverlap` menyebut
0.333 sebagai **pasangan jujur terburuk** — dua kartu yang benar-benar berbeda.
Menurunkannya sampai menangkap kembar ini berarti mulai membuang kartu yang
memang beda. Sisi pertanyaan sudah habis informasinya.

Dan ini bukan kasus langka, ini bentuk normal di app ini. Materi Bahasa
Indonesia menuliskan istilah Inggrisnya dalam kurung — *"Context window (jendela
konteks) adalah ..."* — lalu `DefinitionCards` memotong "Apa itu Context
window?" dari istilahnya, dan model menulis pertanyaannya dari terjemahannya.
Dua sumber, satu materi, satu kartu.

**Sisi jawabannya masih punya informasi.** Kedua kartu wajib lolos rule 1, jadi
dua-duanya harus berpijak pada kalimat yang sama di materi yang sama — kembar
meminjam kata yang sama dua kali. `Verifier.duplicateAnswer` membandingkan itu:
irisan kata bermakna pada jawaban, plus cabang subset yang sudah dipakai
`FormatBalancer.options` untuk distraktor ("jawaban yang sama dipotong pendek").

Ambangnya 0.6, **lebih tinggi** dari sisi pertanyaan dan itu disengaja.
Pertanyaan tinggal subjeknya setelah `questionWords` dibuang, jadi berbagi
separuh kata sudah mencurigakan. Jawaban semuanya keluar dari satu materi dan
berbagi kosakatanya secara bawaan, jadi ambang rendah di sini jauh lebih
berbahaya. Belum ada korpus pasangan jawaban untuk mengkalibrasinya seperti
0.45 dikalibrasi; 0.6 diambil dari ujung ketat rentang yang masuk akal.

**Dan ini juga sebab flashcard-nya, bukan cuma sebab pertanyaan ngawurnya.**
Catatan itu berhenti di 2 kartu. Picker butuh tiga opsi — jawaban benar plus dua
jawaban lain — jadi **catatan 2 kartu mustahil jadi pilihan ganda**. Itu
aritmatika, bukan setelan, dan tiga kali memindahkan `choiceShare` tidak pernah
menyentuhnya. Satu dari tiga slot catatan itu dimakan kembaran yang lolos.
`CaptureAgent.minimumCards` sudah 3, dan perulangan ulangnya sekarang punya
alasan yang benar untuk minta lagi: `correction(for: .duplicateAnswer)` bilang
jawabannya yang sama, bukan pertanyaannya.

**Yang harus dibaca di jalan perangkat berikutnya:**

| | sebelum | sesudah |
|---|---|---|
| catatan yang berhenti di bawah 3 kartu | 11 dari 15 | ? |
| kartu dibuang `duplicateAnswer` | — | ? |
| bagian kartu yang MC | 17-31% | ? |

Kalau kolom kedua besar tapi kolom pertama tidak turun, aturannya membuang kartu
tanpa memberi gantinya, dan 0.6 dinaikkan.

**Batasnya disebut sekarang, bukan nanti.** Yang tertangkap: kembar yang
meminjam kata materinya — yang justru didorong oleh `isGrounded` dan oleh batas
tiga sampai enam kata pada `CardSchema.answer`. Yang lolos: fakta yang sama
dijawab dengan dua rangkaian kata yang benar-benar berbeda. Menghitung kata
tidak bisa melihat itu, dalam bahasa mana pun — batas jujur yang sama yang sudah
ditulis aturan pertanyaannya sendiri.

## Percobaan 15 — batas panjang opsi diangkat ke 26. **Terukur di perangkat.**

*15 September 2026. Ini percobaan pertama di berkas ini yang angkanya datang
dari dek penggunanya sendiri, bukan dari replay atau dari median.*

Dua percobaan sebelumnya memindahkan `maximumOptionWords` — empat ke delapan,
delapan ke enam belas — dan dua-duanya berdebat dari data yang tidak ada di HP
siapa pun: yang pertama dari tebakan soal tombol notifikasi yang ternyata tidak
pernah memotong apa pun, yang kedua dari median 28 jawaban yang jatuh di dua
gerombolan dengan lubang di tengahnya.

Yang tidak pernah ada: **seberapa jauh jawaban di dek nyata melewati batasnya.**
`Rebalance short` cuma bilang berapa banyak yang ditolak, tidak berapa panjang.

### Cara mengukurnya lebih penting daripada angkanya

Barisnya dibikin menyebut panjang, lalu satu kali buka app di perangkat, lewat
`idevicesyslog` dengan kabel. Sepuluh detik.

```
answerTooLong=1 (17w)  notEnoughDistractors=2 (5w 10w)
answerTooLong=1 (18w)  notEnoughDistractors=1 (14w)
answerTooLong=3 (24w 24w 26w)
answerTooLong=2 (21w 26w)
                       notEnoughDistractors=1 (9w)
```

Lima catatan kekurangan picker. Tujuh kartu ditolak karena panjang: 17, 18, 21,
24, 24, 26, 26. Empat ditolak karena kolamnya: 5, 9, 10, 14 — semuanya di bawah
batas lama, jadi panjang bukan penahannya dan menaikkan batas tidak menyentuh
mereka.

### Yang dibeli dan yang tidak

Dihitung per catatan, bukan disimpulkan dari totalnya:

| catatan | kartu | sesudah 26 | sebabnya |
|---|---|---|---|
| C | 3 | 0 → 3 picker | 24/24/26 sebanding satu sama lain, rasio 1,08 |
| B | 3 | 0 → 1-2 picker | 18 dan 14 sebanding, rasio 1,29 |
| A | 3 | 0 → 1 picker | 17 lawan 5 gagal rasio; yang 10w dapat dua pengecoh |
| D | 2 | 0 → 0 | dua kartu, picker butuh tiga opsi |
| E | 2 | 0 → 0 | sama |

Tiga dari lima. Dua yang tidak bergerak dua-duanya **catatan dua kartu**, dan
itu aritmatika: tiga opsi butuh jawaban plus dua jawaban lain. Tidak ada angka
di berkas ini yang menjangkaunya — yang menjangkaunya `CaptureAgent.minimumCards`
dan percobaan 14.

Dua puluh enam adalah jawaban terpanjang di dek itu, jadi tidak ada lagi kartu
yang sudah tersimpan yang tertolak oleh batas ini. Ini batas untuk dek **lama**
dan bukan untuk apa pun yang lain: `CardSchema.answer` sekarang menuntun jawaban
baru ke tiga sampai enam kata, jadi kartu yang ditulis hari ini tidak pernah
mendekatinya.

### Diukur pada perangkat yang sama, satu jam sesudahnya

Dipasang lewat `devicectl`, bukan lewat Xcode — Cmd+R sebelumnya tidak sampai ke
HP dan lognya terbaca identik, yang mana justru bukti alatnya bekerja: batas 26
tidak mungkin menghasilkan `answerTooLong=3 (24w 24w 26w)`, dan itu yang
memberitahu bahwa binernya masih yang lama.

| | sebelum | sesudah |
|---|---|---|
| catatan yang kekurangan picker | 5 | **4** |
| kartu ditolak `answerTooLong` | 7 | **0** |
| picker baru dari `FormatBalancer` | 0 | **4** |

`answerTooLong` hilang seluruhnya. Penahannya pindah **habis** ke
`notEnoughDistractors`, yang tepat kondisi yang ditulis sebagai aturan
pengembalian di atas: batas ini tidak perlu diangkat lagi, yang perlu ditambah
jumlah kartu per catatan.

Per catatan, dibandingkan dengan yang diramalkan sebelum diukur:

| catatan | diramalkan | terjadi |
|---|---|---|
| C | 3 picker | **hilang dari daftar** — targetnya terpenuhi, 3 picker |
| A | 1 picker | **1 picker** (`wanted 3, built 1`) |
| B | 1-2 picker | **0** — ramalannya salah |
| D | 0 | 0 |
| E | 0 | 0 |

Catatan B keliru diramalkan: 18w dan 14w memang sebanding satu sama lain, tapi
picker butuh **tiga** opsi dan kartu ketiga di catatan itu sudah jadi picker
dengan jawaban yang tidak sebanding panjangnya. Dua opsi bukan picker. Yang
diajarkan kesalahan ini: `optionLengthRatio` diperiksa terhadap **setiap**
pasangan yang masuk, bukan terhadap pasangan yang kebetulan diperhatikan.

`Rebalanced 4 unreviewed card(s) into multiple choice` — 3 dari C, 1 dari A.

**Batasnya disebut sekarang.** Sampelnya lima catatan yang mencatat kekurangan,
bukan seluruh penyimpanan, jadi jawaban lama berisi dua puluh tujuh kata masih
tidak akan berubah format. Dan harganya keterbacaan: picker catatan C akan
menyodorkan tiga jawaban masing-masing sekitar dua puluh lima kata.
Mengembalikannya satu angka.

### Catatan sampingan: log ini menemukan dua bug yang sudah lama ada

Bukan percobaan, tapi bagian dari harga alatnya, jadi dicatat di sini.

`comeForward` jalan dua kali setiap app dibuka — `.task` dan
`onChange(of: scenePhase)` dua-duanya nyala pada cold launch, terukur berjarak
0,27 detik, masing-masing menarik ulang seluruh catatan dan seluruh kartu.
Kerjanya idempoten, jadi tidak pernah terlihat sampai baris ini mencetak kelima
catatan dua kali.

Dan ID catatan terbaca `<private>` di perangkat. Aturan 16 mengizinkan ID; OSLog
yang menyensornya kalau tidak ditandai public. Tiga baris yang menyebut catatan
yang sama tidak satu pun bisa dipakai memastikannya.
