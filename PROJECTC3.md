# littlebrain

Agentic iOS app yang menangkap hasil bacaan dan mengubahnya menjadi materi
active recall dengan spaced repetition.

Otak kecil di saku — agent yang menjaga apa yang kamu baca tetap menempel.

---

## 1. Konsep

**Masalah yang diselesaikan:** informasi yang sudah dibaca menguap begitu saja.

User sering searching di Safari, dan seringnya berakhir di **Google AI Mode**
yang jawabannya ringkas dan informatif. Setelah dibaca, informasinya tidak
mengendap. Beberapa hari kemudian sudah lupa.

**Bukan** ini: read-later app. Menyimpan saja tidak menyelesaikan masalah,
karena masalahnya bukan "tidak bisa menemukan lagi" melainkan "tidak ingat".

**Ini:** retention agent. Menangkap bacaan, mengubahnya jadi materi yang bisa
diuji ulang, lalu memunculkannya kembali pada interval yang melebar — dengan
friksi sekecil mungkin, bahkan saat user sedang melakukan hal lain.

### Fokus materi

Bukan artikel panjang, melainkan **apa pun yang dibaca di layar**. Kasus utama
adalah jawaban Google AI Mode: sudah padat, sudah terstruktur, tanpa iklan atau
paragraf pembuka yang tidak perlu. Materi seperti ini justru lebih baik untuk
dijadikan kartu daripada artikel penuh.

Artikel tetap didukung, tetapi bukan target utama.

---

## 2. Alur agentic

Dua loop terpisah.

### Loop 1 — Reactive (saat menyimpan)

```
Capture (share teks terpilih / screenshot)
  |
+--- Planning -> Reflection ----------------+   tanpa tool (17.6)
|      (LanguageModelSession)               |   "result not ok" -> ulang 1x
+-------------------------------------------+
  |
Verification    validasi di kode (BUKAN model)
  |
Response        ringkasan + tag + kartu
  |
Confirmation    user boleh edit / buang kartu
  |
Execution       simpan + masuk Leitner box 1
```

### Loop 2 — Proactive (penjadwalan harian)

```
BackgroundTask harian
  |
+--- Planning -> Tool use -> Reflection ---+
|   - ambil kartu jatuh tempo              |
|   - cek riwayat lupa per topik           |
|   - pilih maks. 3, seimbangkan kesulitan |
+------------------------------------------+
  |
Kirim notifikasi + update widget
  |
User jawab -> self-assess -> kartu naik/turun box
```

Loop 2 adalah bukti agentic terkuat: agent bertindak tanpa diminta.

**Ditangani otomatis framework:** Planning, Tool use, Reflection.
**Ditulis manual:** Verification, Confirmation, Execution, perhitungan interval.

---

## 3. Input capture

Tiga jalur masuk. **Share Sheet teks terpilih adalah jalur utama**, karena
seleksi user adalah sinyal yang tidak bisa dihasilkan parsing otomatis.

### 3.1 Share Sheet teks terpilih — jalur utama

User memblok teks di app mana pun, tap Share, pilih littlebrain. Teks masuk apa
adanya.

**Kenapa ini jalur utama:**

Kualitas kartu sepenuhnya ditentukan kualitas teks masuk. Teks kotor
menghasilkan kartu tentang footer dan navigasi, dan kartu itu **lolos
Verifier** — karena teksnya memang benar ada di sumber. Verifier menangkap
karangan model, bukan sampah input.

Saat user memblok teks, ia sedang menyatakan bagian mana yang penting. Itu
kurasi gratis yang tidak dimiliki jalur otomatis mana pun.

**Satu pengecualian, ditambahkan setelah dipakai sungguhan:**
`Shared/CapturedText.swift` membuang baris atribusi **di ekor** teks — baris
yang memuat tautan, atau diawali "Sumber:", "Artikel ini telah tayang", dan
sejenisnya.

Ini tidak membantah klaim kurasi di atas, justru menegakkannya. Situs berita
Indonesia (Kompas, Detik, Tribun) menyuntikkan baris atribusi ke clipboard
*setelah* seleksi user berakhir. Baris itu bukan pilihan user, dan tanpa
pembersihan ia masuk ke `rawText` — yang menjadi haystack Verifier, sehingga
kartu **tentang baris itu** lolos aturan 1 dengan sah, persis seperti yang
diperingatkan paragraf di atas.

Satu lagi menyusul: chip sumber Google AI Mode ("Wikipedia" lalu "+2") ikut
tersalin dan nyangkut di *tengah* materi, jadi aturan ekor tidak melihatnya.
Yang dipercaya hanya counter-nya — baris yang isinya cuma `+` dan angka —
karena kalimat tidak pernah berbentuk begitu.

Yang tetap berlaku: tidak ada parsing HTML, tidak ada tebakan iklan atau
navigasi, tidak ada selector, tidak ada daftar nama situs. Kalau pembersihan
menyisakan teks kosong, teks asli dikembalikan utuh.

| Kelebihan | Sebab |
|---|---|
| Tidak ada iklan, navigasi, atau footer | User yang memilih teksnya |
| Bekerja di app apa pun | Bukan hanya Safari |
| Tidak ada yang bisa rusak | Tidak bergantung struktur HTML siapa pun |
| Nol perawatan | Tidak ada selector untuk dijaga |
| Nol friksi pemasangan | Tidak perlu diaktifkan di Settings |

**Keputusan: hanya menerima teks, tidak menerima URL.**

Menghapus jalur URL menghilangkan satu kelas masalah utuh:

| Masalah yang hilang | Sebab |
|---|---|
| Paywall | Tidak pernah mengambil halaman |
| Halaman JS-heavy | Tidak pernah mem-parsing HTML |
| Iklan dan navigasi terbawa | User yang memilih teksnya |
| Latensi jaringan | Tidak ada network call |
| `ContentExtractor.swift` | Tidak diperlukan sama sekali |

**Yang hilang:** menyimpan artikel panjang dengan satu tap. Untuk kasus utama
(jawaban AI Mode) hal ini tidak relevan — user memblok bagian intinya, dan
bagian inti itulah yang layak jadi kartu.

### 3.2 Screenshot + OCR — untuk yang bukan teks

Screenshot apa pun, tap preview yang muncul di pojok, Share, masuk ke app.
Vision framework membaca teksnya.

Berguna untuk:
- Konten yang tidak bisa diblok: gambar berisi teks, PDF hasil scan
- App yang tidak mengizinkan seleksi teks
- Situasi di mana user sudah terbiasa screenshot

**Kelemahannya nyata:** OCR menebak dari piksel, dan hanya membaca yang terlihat
di layar. Untuk teks yang bisa diblok, 3.1 selalu lebih baik.

### 3.3 Safari Extension — opsional, ditunda

Ikon di toolbar Safari. Tap saat sedang membaca, extension membaca DOM halaman
yang sudah dirender, lalu kirim teksnya ke app. Bukan perekam: ia hanya aktif
saat user menekan ikonnya.

**Keputusan: tidak dikerjakan untuk versi ini.**

Alasannya bukan biaya dua hari pengerjaan, melainkan tiga hal berikut.

**1. Menyelesaikan masalah yang sudah selesai.** Yang ditawarkan extension
dibanding 3.1 hanyalah satu tap alih-alih blok-lalu-share. Itu kenyamanan,
bukan kemampuan baru.

**2. Menghasilkan teks yang lebih kotor, bukan lebih bersih.** Halaman AI Mode
memuat kotak pencarian, daftar sumber, "People also ask", penelusuran terkait,
disclaimer, dan footer. Selector yang tepat bisa menghindarinya — selama
selector-nya masih benar.

**3. Gagalnya diam-diam.** Struktur HTML Google tidak terdokumentasi dan dapat
berubah kapan saja. Mitigasi yang wajar untuk selector rusak adalah mengambil
seluruh teks halaman sebagai cadangan. Artinya extension tidak mati dengan
jelas — ia mulai menyuapi agent teks navigasi, dan kartu yang dihasilkan lolos
Verifier. **Gagal diam-diam lebih berbahaya daripada gagal terang-terangan.**

Ditambah beban tetap: target JavaScript di project yang seluruhnya Swift, debug
lewat Safari Web Inspector alih-alih Xcode, dan friksi pemasangan (user harus
mengaktifkan sendiri lewat Settings > Apps > Safari > Extensions, lalu memberi
izin per-situs) yang menuntut layar onboarding tersendiri.

**Satu-satunya kasus di mana extension benar-benar menang:** percakapan
multi-turn panjang, di mana seluruh Q&A ada di DOM dan bisa diambil sekali tap.
Penanganannya tanpa extension dijelaskan di 3.5.

**Konsekuensi arsitektur:** kedua jalur masuk menghasilkan teks siap pakai.
Tidak ada tahap fetch, tidak ada parsing HTML di app utama.

```
Share Sheet       -> teks yang diblok user      (jalur utama)
Screenshot        -> teks dari OCR
```

URL sumber tetap disimpan sebagai metadata bila tersedia, tetapi hanya untuk
rujukan — tidak pernah diambil isinya.

### 3.4 Aturan satu share sama dengan satu catatan

Yang menentukan apa yang tersimpan bukan isi Safari, melainkan **kapan user
menekan Share**.

```
Cari "router tuh apa"      -> baca -> blok -> SHARE -> Note #1
Hapus, ganti pertanyaan
Cari "wifi cara kerjanya"  -> baca -> blok -> SHARE -> Note #2
```

Dua catatan terpisah. Menghapus pertanyaan di Safari tidak berpengaruh pada
data yang sudah tersimpan, karena teksnya sudah disalin ke database app.

**Bila user lupa menyimpan sebelum berpindah, materi itu hilang.** App tidak
memiliki akses ke history Safari, sehingga tidak ada cara memulihkannya. Ini
konsekuensi dari batasan platform, bukan kekurangan yang bisa diperbaiki.

**Nilai tambah dari pencarian berurutan:** karena "router" dan "wifi" bertema
sama, `findRelated` akan mendeteksi keterkaitannya saat catatan kedua disimpan.
Agent kemudian dapat menyusun kartu penghubung yang tidak ada di kedua sumber.

Pencarian berturut-turut dalam satu topik justru menghasilkan kartu yang lebih
kaya daripada pencarian terpisah.

### 3.5 Percakapan multi-turn di AI Mode

Bila user bertanya beberapa kali berturut-turut, halaman memuat seluruh
percakapan: pertanyaan 1, jawaban 1, pertanyaan 2, jawaban 2, dan seterusnya.

**Keputusan: user membagi sendiri lewat beberapa kali share, agent yang
menyambungkan.**

Tanpa Safari Extension, tidak ada cara mengambil seluruh percakapan sekali tap.
Gantinya user memblok per bagian dan share dua atau tiga kali. Ini terdengar
seperti kemunduran, tetapi hasilnya justru setara — karena penyambungannya
memang tugas agent, bukan tugas capture:

```
Observe    -> 3 catatan tersimpan berurutan:
              "router apa", "wifi gimana", "resep rendang"

Reflection -> "Dua pertama satu topik dan saling melengkapi.
               Yang ketiga tidak berhubungan.

               Tindakan: buat kartu penghubung dari dua pertama.
               Simpan yang ketiga sebagai catatan terpisah."
```

`findRelated` mendeteksi keterkaitan antar catatan, dan agent dapat menyusun
kartu yang mencakup keseluruhan alur pemahaman user — lebih bernilai daripada
satu kartu per pertanyaan.

Alternatif yang ditolak:

| Pendekatan | Alasan ditolak |
|---|---|
| Ambil jawaban terakhir saja | Kehilangan konteks. "Kalau begitu gimana?" tidak dapat dipahami tanpa pertanyaan sebelumnya |
| Pisahkan otomatis per pertanyaan | Memutus alur pemahaman yang justru bernilai |

### 3.6 Catatan batasan

**Tidak ada penangkapan yang benar-benar otomatis.** iOS tidak mengizinkan app
membaca layar app lain, history Safari, atau berjalan di background memantau
aktivitas user. Ini desain keamanan platform.

Yang bisa dioptimalkan hanya jumlah langkahnya.

---

## 3B. Bahasa

Bagian ini ditulis ulang setelah pengujian di perangkat pada tahap 11. Asumsi
awalnya salah, dan cara salahnya penting: **Foundation Models tidak mendukung
Bahasa Indonesia.**

### 3B.1 Temuan: model tidak membaca Bahasa Indonesia

`SystemLanguageModel.default.supportedLanguages` mengembalikan 23 bahasa:

```
da, de, en, en-AU, en-GB, es, es-419, es-US, fr, fr-CA, it, ja, ko,
nb, nl, pt, pt-PT, sv, tr, vi, zh, zh-HK, zh-TW
```

Tidak ada `id`. Vietnam ada, Indonesia tidak.

Hasil pengujian di iPhone 17, iOS 26.4:

| Masukan | Hasil |
|---|---|
| Materi Inggris | Diringkas, ±2,5 detik |
| **Materi Indonesia (cukup panjang)** | **Ditolak** — `unsupportedLanguageOrLocale` |
| Materi Indonesia (dua kalimat) | Diterima, tetapi dijawab dalam Inggris |
| Materi campuran | Diterima, dijawab dalam Inggris |

**Pemeriksaan bahasa terjadi pada masukan, bukan keluaran.** Ini pembedaan
yang menyelamatkan konsep app: model menolak *membaca* Indonesia, tetapi
bersedia *menulis* Indonesia bila diminta lewat instructions Inggris.

### 3B.2 Keputusan: terjemahkan masuk, jawab keluar dalam Indonesia

```
Materi Indonesia
   |  Translation framework, di perangkat, offline
Teks Inggris                    <- user tidak pernah melihat ini
   |  Foundation Models, instructions Inggris, "always reply in Indonesian"
Kartu Bahasa Indonesia
```

Terbukti di perangkat (iPhone 17, iOS 26.4): materi Indonesia menghasilkan
ringkasan Indonesia dalam **2,2 sampai 4,3 detik**, seluruhnya on-device.
Terjemahannya sendiri hanya sepersekian detik; sisanya waktu model.

Sebarannya cukup lebar untuk dianggap serius: 4 detik terlalu lama untuk
ditunggu user di layar. Ini menguatkan 15E.1 — catatan disimpan lebih dulu,
kartunya menyusul di latar belakang.

**Kenapa tidak menyerah saja ke kartu Inggris:** user membaca materi dalam
bahasa tertentu dan mengingatnya dalam bahasa itu. Kartu berbahasa berbeda
menguji kemampuan menerjemahkan, bukan mengingat. Terjemahan di tengah tidak
melanggar prinsip itu karena hasil akhirnya tetap Bahasa Indonesia.

| Materi | Terjemahan | Kartu |
|---|---|---|
| Bahasa Indonesia | ya, ke Inggris | Bahasa Indonesia |
| Bahasa Inggris | tidak | Bahasa Inggris |
| Bahasa lain yang didukung model | tidak | Bahasa materi |
| Bahasa lain yang tidak didukung | bila tersedia di Translation | Bahasa materi |

### 3B.3 Instructions selalu Bahasa Inggris

Aturan ini sudah ada sebelumnya karena model lebih kuat memahami perintah
Inggris. Setelah tahap 11 aturannya menjadi **wajib secara teknis**, bukan
sekadar preferensi:

Instructions pendek yang sebagian besar Indonesia — misalnya
`"Write one question. Format: Pertanyaan: ... Jawaban: ..."` — **ditolak**
dengan `unsupportedLanguageOrLocale`.

Aturannya bukan "tidak boleh ada satu pun kata Indonesia", melainkan
**instructions harus didominasi Inggris**. Diuji di perangkat: contoh kartu
Indonesia yang ditempel di dalam instructions Inggris yang memadai tetap
diterima, baik satu contoh maupun dua. Ini penting, karena few-shot Indonesia
adalah penjaga kualitas yang diwajibkan 3B.8.

Nama bahasa keluaran tetap harus disebut dalam Inggris:

```
Benar : Always reply in Indonesian, whatever the language of the material.
Salah : Selalu jawab dalam Bahasa Indonesia.
```

### 3B.4 Bahasa keluaran adalah parameter, bukan "ikuti materi"

Sebelumnya instructions berbunyi *"write in the same language as the material"*.
Setelah terjemahan masuk ke alur, kalimat itu salah: materi yang sampai ke
model sudah berbahasa Inggris, sedangkan user harus membaca Indonesia.

```swift
func summarize(_ text: String, replyIn language: Locale.Language) async throws -> String
```

Bahasa asli materi dibawa terpisah dari teks yang dikirim ke model.

### 3B.5 Paket bahasa hanya bisa diaktifkan lewat lembar Apple

Temuan yang tidak tercantum di dokumentasi, dan menghabiskan waktu paling
banyak di tahap 11:

| Cara | Hasil |
|---|---|
| Unduh lewat app Translate | Tidak terdaftar untuk framework |
| `session.prepareTranslation()` | **Selesai tanpa error, tidak mengunduh apa pun** |
| `TranslationSession(installedSource:)` | `notInstalled` |
| **`.translationPresentation`** | **Berhasil** |

`prepareTranslation()` adalah nama yang tepat untuk pekerjaan ini dan tetap
tidak melakukannya. Ia gagal secara diam-diam, sama seperti kasus
`UserNotificationsUI` di tahap 8.

**Konsekuensi produk:** onboarding wajib memunculkan lembar penerjemah Apple
sekali. Aktivasi ini tidak bisa disiapkan diam-diam di latar belakang.

Setelah aktif, `TranslationSession(installedSource:target:)` bisa dipanggil
dari mana saja termasuk latar belakang, dan berjalan offline.

### 3B.5b `notInstalled` tidak selalu berarti belum diunduh

Terukur di perangkat, pada pemakaian pertama sesudah app dipasang ulang, dalam
detik yang sama:

```
status(from: id, to: en)   -> supported      ("belum diunduh")
status(from: id, to: nil)  -> installed      (paketnya ADA)
TranslationSession(...)    -> notInstalled
[TextAPI] Failed to wait for languages to finish downloading: Code=16
```

Ketiganya bertentangan. Yang benar adalah baris kedua: paketnya terpasang,
layanannya yang belum siap. Beberapa detik kemudian panggilan yang sama persis
berhasil, **tanpa campur tangan user sama sekali**.

Akibatnya app menyuruh user mengunduh paket yang sudah dipunya — satu-satunya
saran yang dijamin tidak menolong, dan yang membuat user merasa sudah
mengerjakan sesuatu yang ditolak app.

Dua aturan yang lahir dari ini:

1. **Tanya paketnya, bukan pasangannya.** `status(from:to:nil)` menjawab "sudah
   diunduh belum", `status(from:to:)` menjawab "pasangannya siap belum". Yang
   dimaksud user selalu yang pertama.
2. **`notInstalled` diulang, bukan dipercaya.** Tiga percobaan berjarak 0,5
   detik, dan hanya bila paketnya memang ada. Kalau tetap gagal, pesannya
   "layanan belum siap, tunggu sebentar" — bukan "unduh dulu".

Ini pola ketiga yang sama di framework yang sama: `prepareTranslation()`
no-op senyap (3B.5), `.unsupported` sementara dari XPC yang putus (17.1), dan
sekarang `notInstalled` yang sebenarnya "belum bangun". **Status dari framework
Translation adalah dugaan, bukan fakta** — selalu cek silang sebelum
meneruskannya ke user sebagai instruksi.

### 3B.6 Deteksi bahasa di kode

Dilakukan menggunakan `NLLanguageRecognizer` dari Natural Language framework,
bukan ditebak oleh model. Hasilnya menentukan dua hal:

1. Perlu diterjemahkan atau tidak, sebelum model dipanggil
2. Bahasa keluaran yang diminta ke model

Menyerahkan deteksi bahasa ke model tidak mungkin di sini: model menolak
materinya sebelum sempat menilai apa pun.

### 3B.7 Istilah teknis dipertahankan

```
Benar : "Apa yang terjadi pada isi RAM saat perangkat dimatikan?"
Salah : "Apa yang terjadi pada isi ingatan-acak saat perangkat dimatikan?"
```

Istilah teknis justru bagian yang perlu diingat. Menerjemahkannya
menghilangkan nilai kartunya, dan membuat user tidak mengenali istilah itu
saat menemuinya kembali.

Risiko ini bertambah karena adanya lapisan terjemahan: Translation framework
dapat menerjemahkan "storage" menjadi "penyimpanan" di teks perantara. Yang
dijaga adalah **istilah di kartunya**, dan itu diatur lewat instructions.

### 3B.8 Kualitas keluaran Indonesia perlu dijaga

Bahasa Indonesia bukan bahasa yang dilatih khusus, jadi kualitasnya di bawah
bahasa yang didukung resmi. Dari 5 percobaan pada materi yang sama:

- 4 dari 5 faktanya benar
- 1 dari 5 melewatkan fakta kunci (tidak salah, tetapi tidak lengkap)
- Sesekali muncul kata Melayu, misalnya "Storan" untuk storage

**Sebagian cacatnya berasal dari lapisan terjemahan, bukan dari model.**
Contoh yang terekam saat pengujian:

```
Asli       : "RAM dan penyimpanan sering tertukar"
Terjemahan : "RAM and storage are often exchanged"     <- sudah meleset di sini
Kartu      : "RAM dan penyimpanan sering diganti"      <- model setia pada
                                                          masukan yang salah
```

Model menerjemahkan dengan setia apa yang diterimanya. Kesalahan masuk di
langkah sebelumnya. Ini persis risiko yang disebut 17.1: Verifier mencocokkan
ke `modelText`, sehingga kesalahan terjemahan **tidak akan tertangkap** di
lapisan itu.

Penjaganya bukan Verifier melainkan 3B.7 — istilah teknis dipertahankan apa
adanya, sehingga bagian kartu yang paling perlu diingat tidak melewati
terjemahan sama sekali.

Dua penjaga yang sudah direncanakan menjadi **wajib**, bukan opsional:

1. **Few-shot Indonesia**: sertakan satu atau dua contoh kartu Indonesia yang
   baik di dalam instructions. Contoh konkret jauh lebih efektif daripada
   perintah abstrak bagi model kecil. Sudah diuji aman terhadap aturan 3B.3.
2. **Verifier** (17): kartu yang jawabannya tidak ada di teks sumber dibuang.

### 3B.9 Jalur mundur

Bila kualitas Indonesia tetap tidak memadai:

1. Perbanyak few-shot Indonesia
2. Pemeriksaan tambahan di Verifier: tolak kartu yang bahasanya tidak sesuai
3. Materi Indonesia disimpan tanpa kartu, user membuat kartunya sendiri

Pilihan ketiga selalu tersedia dan tidak pernah menjadi jalan buntu (20).

### 3B.10 Bila paket bahasa tidak tersedia

Materi tetap tersimpan. App menjelaskan bahwa kartunya belum bisa dibuat
otomatis, dan menawarkan pembuatan kartu manual. Sama seperti seluruh jalur
kegagalan lain di app ini.

---

## 3C. Penyimpanan

Seluruh data adalah teks. Ukurannya kecil.

| Item | Perkiraan |
|---|---|
| Satu jawaban AI Mode (~500 kata) | ~3 KB |
| Ringkasan + tag | ~0,5 KB |
| 4 kartu | ~2 KB |
| Review log per kartu | ~100 byte |
| **Total per catatan** | **~6 KB** |

Pemakaian setahun dengan 5 catatan per hari:

```
5 x 365 = 1.825 catatan x 6 KB = ~11 MB
```

Sebagai perbandingan, satu foto iPhone berukuran lebih besar dari itu.

**Aturan tegas: screenshot tidak disimpan.**

```
Screenshot masuk -> OCR baca teksnya -> simpan TEKS -> buang gambar
```

Menyimpan gambar akan melipatgandakan ukuran database sekitar 100 kali lipat
tanpa memberi nilai tambah. Yang diperlukan hanyalah teksnya.

Hal yang sama berlaku untuk halaman web: simpan teks hasil ekstraksi dan URL
sumbernya, bukan HTML lengkap.

---

## 3D. Layar utama

Saat app dibuka, yang tampil adalah daftar catatan yang sudah tersimpan,
dengan review yang jatuh tempo di bagian atas.

```
+------------------------------+
|  littlebrain                 |
|                              |
|  3 kartu siap direview       |
|    [ Mulai ]                 |
+------------------------------+
|  Catatan                     |
|                              |
|  Cara kerja wifi             |
|  4 kartu - box 1-2 - kemarin |
|                              |
|  Apa itu router              |
|  3 kartu - box 3 - 2 hari    |
|                              |
|  SwiftData vs CoreData       |
|  5 kartu - box 4 - minggu lalu|
+------------------------------+
|  Cari catatan                |
+------------------------------+
```

**Navigasi:**

| Aksi | Hasil |
|---|---|
| Tap "Mulai" | Sesi review kartu yang jatuh tempo |
| Tap satu catatan | Teks asli, ringkasan, seluruh kartunya |
| Di detail catatan | Edit ringkasan, buang kartu, tambah kartu manual |
| Tap ikon pensil | Tulis catatan baru di dalam app, kartunya dibuat otomatis |
| Tab kedua | Visualisasi 5 kotak Leitner |
| Tap satu kotak Leitner | Daftar kartu di kotak itu, dikelompokkan per catatan |
| Cari | Pencarian catatan berdasarkan judul, tag, atau isi |

**Tambahan (14 September 2026): catatan baru dari dalam app.** Empat baris
tabel penanganan kegagalan (15I) berakhir dengan "user paste teks manual" —
OCR tidak terbaca, bahasa tidak didukung, dikte salah dengar, Verifier
menyaring semua — dan sampai sekarang satu-satunya cara menempel manual
adalah keluar dari app, menaruh teksnya di app lain, lalu membagikannya
kembali ke sini. `NewNoteView` menutup keempatnya dengan satu layar. Jalur
kartunya tidak berubah sedikit pun: catatannya disimpan lalu diserahkan ke
`CaptureCoordinator`, panggilan yang sama dengan catatan yang masuk dari
antrean share, jadi materinya bertemu agent, `Verifier`, dan `FormatBalancer`
yang sama.

**Tambahan (14 September 2026): dek lama ikut dihitung ulang.**
`FormatBalancer` hanya jalan di dalam capture, jadi kartu yang sudah tersimpan
memakai bagian pilihan ganda yang berlaku pada hari ia dibuat — dan bagian itu
sudah berpindah tiga kali. `CardRepair.rebalanceUntouched` jalan tiap app
kembali ke depan dan menulis ulang **hanya kartu yang belum pernah dijawab**,
memakai batas yang sama dengan `balance(_:existing:)`: kartu yang sedang
dihafal orang tidak diganti formatnya di tengah jalan, dan `ReviewLog` adalah
satu-satunya penanda jujur soal itu.

**Tambahan (14 September 2026): duplikat juga diperiksa di sisi jawaban.**
Aturan duplikat membandingkan pertanyaan, dan itu buta pada pengulangan yang
paling sering muncul di app ini: satu istilah yang disebut dalam dua bahasa.
Materi Bahasa Indonesia menulis "Context window (jendela konteks) adalah ...",
`DefinitionCards` memotong "Apa itu Context window?" dari istilahnya, model
menulis "Window konteks AI adalah apa?" dari terjemahannya, dan keduanya hanya
berbagi satu kata — 0.333, di bawah ambang 0.45 yang sengaja ditaruh jauh dari
angka itu karena 0.333 adalah pasangan jujur terburuk yang pernah diukur.
`Verifier.duplicateAnswer` memeriksa sisi yang masih punya informasi: kedua
kartu wajib berpijak pada kalimat materi yang sama, jadi jawabannya meminjam
kata yang sama. Ambangnya lebih tinggi daripada sisi pertanyaan, karena semua
jawaban di satu catatan berbagi kosakata materinya secara bawaan.

Ini juga yang menahan pilihan gandanya: picker butuh tiga opsi, jadi catatan dua
kartu mustahil jadi pilihan ganda berapa pun `choiceShare` disetel, dan satu
dari tiga slot catatan itu dimakan kembaran yang lolos.

**Layar Leitner** menampilkan jumlah kartu di tiap kotak, sehingga user dapat
melihat kemajuannya dan mengetahui topik mana yang masih tertahan di box 1.
Tiap kotak bisa dibuka: isinya daftar kartu di kotak itu, dikelompokkan per
catatan, dan tap satu kartu membuka editor yang sama dengan yang dipakai di
detail catatan. Angka menjawab "sudah sejauh mana"; pertanyaan berikutnya
selalu "isinya apa", dan sebelum ini jawabannya harus dicari dengan membuka
catatan satu per satu.

Melalui Spotlight, catatan juga dapat ditemukan dari pencarian sistem iOS tanpa
membuka app.

---

## 3E. Alur jawaban dari notifikasi

Notification Content Extension memiliki umur proses yang pendek dan batas
memori yang ketat. Menulis langsung ke SwiftData dari dalamnya berisiko:
proses dapat dihentikan iOS di tengah penulisan.

**Solusi: mekanisme antrian melalui App Group.**

```
User tap jawaban di notifikasi
   |
Extension menulis satu entri ke UserDefaults di App Group
   { cardID, jawaban, waktu, surface }
   |
Banner tertutup, proses extension dihentikan - data tetap aman
   |
Saat app dibuka atau background task berjalan
   |
App membaca antrian, memproses seluruh entri, mengosongkan antrian
```

Penulisan ke UserDefaults bersifat cepat dan atomik, selesai dalam milidetik —
jauh sebelum proses dihentikan.

**Konsekuensi yang harus diterima:** kartu yang dijawab lewat notifikasi baru
resmi naik atau turun box saat app berikutnya dibuka. Dari sisi user hal ini
tidak terasa, karena jawabannya sudah tercatat dan umpan balik sudah tampil.

**Model data antrian:**

```
PendingAnswer
- cardID
- answer            (opsi terpilih, atau remembered / forgot)
- answeredAt
- surface           (notification / widget)
```

Disimpan sebagai array JSON di `UserDefaults(suiteName: "group.com.fitrimaharani.meboost")`.

**Pemrosesan antrian dilakukan di app utama:**

1. Baca seluruh entri
2. Untuk tiap entri: buat `ReviewLog`, perbarui `leitnerBox` dan `nextReviewAt`
3. Kosongkan antrian
4. Jalankan ScheduleAgent untuk mendeteksi pola lupa

Langkah 4 penting — di sinilah skenario 8B.2 (menurunkan seluruh kartu setopik)
dan 8B.3 (menyusun ulang pertanyaan) dievaluasi.

**Widget mengikuti mekanisme yang sama.** Widget memanggil `AnswerCardIntent`,
yang menulis ke antrian yang sama.

**Jawaban tidak pernah tampil di sebelah pertanyaannya di widget.** Widget
menempel di layar utama dan terlihat terus, jadi jawaban yang kelihatan sebelum
kamu berusaha mengingat mengubah review jadi membaca.

Yang berubah: **ada tombol untuk memintanya**, tiga langkah persis seperti
notifikasi.

```
soal              -> [Lihat jawaban]
soal + jawaban    -> [Ingat] [Lupa]
kartu berikutnya
```

Tanpa langkah tengah itu, widget menanyakan apakah kamu ingat sesuatu yang
tidak akan pernah ia beri tahu — kartu yang salah diingat tetap naik satu
kotak, dan tidak ada yang mengoreksinya. Review yang tidak mengoreksi adalah
penilaian diri sendiri, hal yang justru mau digantikan spaced repetition.

Aturan lamanya tidak dilanggar: jawaban tidak pernah tampil sampai diminta.
Yang hilang selama ini memang cara memintanya, bukan penyembunyiannya.

Penandanya dibersihkan begitu kartunya dijawab, supaya kartu berikutnya mulai
tertutup lagi. Itu bagian yang tidak kelihatan orang dan ada tesnya.

---

## 3F. Ritme review — berapa dan siapa yang menentukan

Dua hal yang harus dipisahkan:

| | Yang dibatasi | Alasan |
|---|---|---|
| **Jumlah notifikasi per hari** | 2-3, dapat diatur user | Ini interupsi. Terlalu sering, user mematikan notifikasi |
| **Jumlah kartu per sesi** | Bebas, hingga 10 | User yang mengontrol kapan berhenti. Satu kartu hanya ~5 detik |

Prinsipnya: **sedikit interupsi, tetapi tiap interupsi boleh panjang.**

### 3F.1 Sesi beruntun di notifikasi

`UNNotificationContentExtension` mendukung `.doNotDismiss`. Secara default,
menekan action akan menutup notifikasi. Dengan mengembalikan `.doNotDismiss`,
banner tetap terbuka dan isinya dapat diganti dengan kartu berikutnya.

```
Banner: "Apa itu bandwidth?"
   |
User tap jawaban
   |
Tampil: benar atau salah + penjelasan
   |
Muncul tombol [Lanjut] dan [Selesai]
   |
Tap Lanjut -> banner berganti ke kartu berikutnya
   |
Berulang sampai user menekan Selesai atau kartu habis
```

User dapat mengerjakan sepuluh kartu berturut-turut tanpa keluar dari app yang
sedang dipakai.

**Batasan:** extension memiliki batas memori dan dapat dihentikan iOS bila
berjalan terlalu lama. Batasi maksimal 10 kartu per sesi banner, setelah itu
tawarkan membuka app.

Setiap jawaban tetap masuk antrian App Group (lihat 3E), tidak langsung ke
database.

### 3F.2 Pembagian kewenangan

| Lapis | Menentukan |
|---|---|
| **User** | Batas notifikasi per hari, jam pengiriman, maksimal kartu per sesi |
| **Agent** | Kartu mana, urutannya, komposisi kesulitan — dalam batas yang user tetapkan |
| **Agent (menyarankan)** | Penyesuaian batas, bila terdeteksi pola |

**Agent boleh menyarankan, tidak boleh mengubah sendiri.**

```
Reflection -> "User konsisten menyelesaikan seluruh kartu dan sering
               membuka app untuk latihan tambahan. Batas 3 notifikasi
               tampaknya kurang.

               Tindakan: tawarkan menaikkan ke 5. Jangan ubah sendiri."
```

Sebaliknya, bila user sering mengabaikan notifikasi, agent menawarkan
menguranginya — bukan terus mengirim jumlah yang sama.

Ini penerapan human-centered: agent boleh berpendapat, user yang memutuskan.

### 3F.3 Pengaturan yang tersedia untuk user

| Pengaturan | Rentang | Default |
|---|---|---|
| Notifikasi per hari | 0-5 | 3 |
| Jam pengiriman | Bebas | 12:00, 18:00, 21:00 |
| Maksimal kartu per sesi banner | 3-10 | 5 |
| Jeda (tidak ada notifikasi) | Aktif/nonaktif | Nonaktif |

Nilai 0 berarti tidak ada notifikasi sama sekali — review hanya lewat widget
dan di dalam app. Opsi ini harus tersedia.

### 3F.4 Dua mode review

**Review terjadwal** — kartu yang jatuh tempo hari ini. Mempengaruhi Leitner box.

**Latihan bebas** — user membuka app kapan saja dan menjawab kartu apa pun,
termasuk yang belum jatuh tempo.

**Keputusan: latihan bebas TIDAK menggeser Leitner box.**

Alasannya, spaced repetition bekerja karena jaraknya. Bila kartu di box 5
dijawab hari ini padahal jadwalnya bulan depan, lalu dinaikkan boxnya,
perhitungan intervalnya rusak.

Namun latihan bebas **tetap dicatat** di `ReviewLog` dengan penanda
`isScheduled: false`. Agent membutuhkan data itu untuk mendeteksi pola lupa
(skenario 8B.2, 8B.3, 8B.9).

Ini juga memberi sinyal berguna: user yang sering berlatih bebas pada satu
topik kemungkinan sedang merasa lemah di topik itu — informasi yang dapat
dipakai agent.

---

## 4. Review surface — DI MANA KARTU MUNCUL

**Bagian ini menentukan apakah app dipakai atau ditinggalkan.** Kartu terbaik
tidak berguna kalau user harus membuka app untuk melihatnya.

Ada tiga permukaan, dan ketiganya harus dikerjakan.

### 4.1 Notifikasi interaktif — permukaan utama

Target: **Notification Content Extension**.

Kartu dapat dijawab **langsung di dalam notifikasi**, tanpa membuka app.

```
User sedang scroll TikTok / Instagram / apa pun
  |
Banner muncul: "Apa itu spaced repetition?"
  |
User tekan lama (long press) banner
  |
Kartu terbuka di dalam notifikasi
  - Multiple choice: tombol pilihan langsung di sana
  - Flashcard: tombol "Ingat" / "Lupa"
  |
User tap jawaban
  |
Langsung tampil: benar/salah + jawaban yang benar + penjelasan singkat
  |
Banner hilang, user lanjut scroll
```

Total sekitar 5 detik. User tidak pernah keluar dari app yang sedang dipakai.

**Batasan yang harus diterima:**

Notifikasi **tidak dapat memaksa** user berhenti. iOS tidak mengizinkan app
mem-pause app lain, mengunci layar, atau menuntut jawaban sebelum user boleh
melanjutkan. Ini desain keamanan platform — kalau memungkinkan, app mana pun
bisa menyandera penggunanya.

Yang bisa dilakukan: membuat menjawab jadi **sangat mudah**, sehingga user
memilih menjawab bukan karena dipaksa, melainkan karena tidak merepotkan.

**Format per permukaan:**

| Format | Di notifikasi | Catatan |
|---|---|---|
| Multiple choice | ✅ Ideal | Tombol pilihan langsung |
| Flashcard | ✅ Bisa | Tombol "Ingat" / "Lupa" |
| Essay | ❌ Tidak muat | Ditunda, lihat 5.3 |

### 4.2 Widget — permukaan pasif

Target: **WidgetKit**.

Satu kartu tampil di home screen. Terlihat setiap kali user membuka HP — puluhan
kali sehari — tanpa mengganggu dan tanpa perlu di-tap.

**Mengapa ini penting:** notifikasi bisa diabaikan, dan orang yang mudah
mengabaikan notifikasi adalah justru target user app ini. Widget bekerja secara
pasif, tanpa menuntut.

Tap widget membuka app langsung ke kartu tersebut.

Ukuran: small (pertanyaan saja) dan medium (pertanyaan + pilihan).

### 4.3 Di dalam app — permukaan lengkap

Sesi review penuh untuk mengulang banyak kartu sekaligus. Untuk user yang ingin
mengulang banyak kartu sekaligus.

Juga menampilkan visualisasi 5 kotak Leitner, sehingga user bisa melihat
kemajuannya.

### 4.4 Fallback antar permukaan

| Kondisi | Yang terjadi |
|---|---|
| Izin notifikasi ditolak | Widget + dalam app tetap berjalan |
| Widget tidak dipasang user | Notifikasi tetap berjalan |
| Keduanya tidak aktif | Review muncul saat app dibuka |

App tidak boleh bergantung pada satu permukaan saja.

---

## 5. Format kartu

**Dua format inti.** Agent yang memilih berdasarkan isi materi.

| Isi materi | Format | Penilaian |
|---|---|---|
| Definisi, istilah, angka, fakta | Flashcard | Self-assess (ingat / lupa) |
| Konsep dengan alternatif mirip | Multiple choice | Otomatis (jawaban pasti) |

Dua format ini dipilih karena keduanya dapat dijawab **langsung di dalam
notifikasi**, tanpa membuka app. Itu syarat utama agar app benar-benar dipakai.

### 5.1 Flashcard

Pertanyaan di satu sisi, jawaban di sisi lain. User menilai sendiri apakah ia
mengingatnya.

Di notifikasi: tampilkan pertanyaan, tombol "Lihat jawaban", lalu dua tombol
"Ingat" / "Lupa".

### 5.2 Multiple choice

Satu pertanyaan, 4 pilihan, satu jawaban benar.

Di notifikasi: tombol pilihan langsung. Setelah dipilih, tampilkan benar/salah
beserta penjelasan singkat.

**Aturan distraktor — ini yang menentukan kualitas:**

Distraktor **wajib diambil dari konsep lain di materi yang sama**, bukan
dikarang bebas. Model kecil cenderung menghasilkan pilihan salah yang terlalu
jelas salah.

```
Buruk : "Kenapa HP dengan penyimpanan besar masih terasa lambat?"
        a) RAM-nya kecil, aplikasi harus bergantian dimuat  (benar)
        b) Warna casing-nya salah
        c) HP-nya keluaran 2019
        d) Penyimpanan itu sejenis layar

Baik  : "Kenapa HP dengan penyimpanan besar masih terasa lambat?"
        a) RAM-nya kecil, aplikasi harus bergantian dimuat  (benar)
        b) Penyimpanannya hampir penuh oleh foto
        c) Prosesor melambat kalau penyimpanannya besar
        d) Data di penyimpanan hilang setiap HP dimatikan
```

Pada contoh kedua, ketiga distraktor adalah salah paham yang memang umum dan
semuanya berasal dari materi yang sama. User harus benar-benar paham beda RAM
dan penyimpanan untuk memilih dengan tepat.

### 5.3 Essay — opsional, tahap lanjut

Pertanyaan terbuka yang dijawab dengan kalimat sendiri, dinilai lewat
self-assessment terhadap jawaban ideal yang disusun model.

**Ditunda karena:**
- Tidak muat dijawab di notifikasi, harus membuka app
- Membutuhkan alur penilaian tersendiri
- Model on-device tidak andal menilai jawaban terbuka

Dikerjakan hanya setelah flashcard dan multiple choice berjalan baik dan
kualitasnya sudah terukur.

---

## 6. Sistem Leitner

5 kotak. Interval dihitung **di kode**, bukan oleh model.

| Box | Interval |
|---|---|
| 1 | 1 hari |
| 2 | 3 hari |
| 3 | 7 hari |
| 4 | 14 hari |
| 5 | 30 hari |

**Aturan dasar:** ingat naik satu box, lupa turun ke box 1.

**Ditinjau ulang 3 September 2026 dan tetap lima kotak.** Usulan tujuh kotak
(1, 3, 5, 7, 14, 20, 30) ditolak: kekuatan spaced repetition datang dari jarak
yang melebar, dan langkah 3 ke 5 hari nyaris tidak melebar. Dua kotak tambahan
menuntut enam jawaban benar untuk sampai jarak 30 hari, bukan empat — sepertiga
lebih banyak review untuk hasil ingatan yang kurang lebih sama. Bila beban
harian terasa berat, yang diatur adalah jumlah kartu per hari, bukan kerapatan
kotaknya.

**Kartu tidak pernah dihapus.** Bahkan yang sudah di box 5 tetap muncul sebulan
sekali. Ini yang membuat informasi menempel jangka panjang, bukan hanya bertahan
seminggu.

**Salah terus?** Kartu tetap di box 1 dan muncul setiap hari sampai user
mengingatnya. Tidak ada mekanisme yang membuat kartu "menyerah".

**Pengayaan agentic:** agent boleh menurunkan kartu lain yang setopik ketika
mendeteksi pola kesalahan berulang pada konsep yang sama, meski kartu tersebut
belum jatuh tempo. Kesalahan bisa terletak pada pemahaman konsep, bukan pada
kartu individual.

---

## 7. Tools (yang dipanggil model)

**Kelimanya ada dan diuji, tetapi tidak satu pun ditawarkan ke model lagi.**
Diukur di tahap 13 dan 15: ditawarkan sebagai tool, komputasi yang sama
menghabiskan context window loop 1 dan akan menjatuhkan loop 2 lewat 17.5.
Keduanya kini menghitung di kode dan menyerahkan hasilnya sebagai konteks —
"tool menghitung, model menafsirkan" tetap utuh, yang hilang cuma model memilih
*kapan* melihat, dan pilihan itulah yang menghabiskan kartunya. Selengkapnya di
17.6.

Bagian ini tetap berlaku sebagai definisi komputasinya, dan `CalibrationView`
masih memanggil kelimanya satu per satu (7.1). Batas lama — jangan lebih dari
enam, karena model kecil mulai keliru memilih — dicatat sebagai temuan, bukan
sebagai aturan yang masih mengikat.

**Batasan protokol yang menentukan bentuk semuanya.** `Tool` wajib `Sendable`
dan `call` bertanda `@concurrent`, sehingga tool berjalan **di luar main
actor**. `ModelContext` dan `@Model` tidak `Sendable`, jadi tool tidak mungkin
memegang keduanya.

Karena itu ada `NoteStore`, sebuah `@ModelActor` yang membaca dan
mengembalikan snapshot berupa struct `Sendable`. Tool memegang `NoteStore`,
bukan `ModelContext`. Ini bukan kerapian, melainkan syarat agar tool bisa
membaca SwiftData sama sekali.

Aturan "hanya app utama yang menulis SwiftData" (15D.1) tetap utuh:
`NoteStore` hanya membaca.

| Tool | Menjawab | Sumber |
|---|---|---|
| `extractContent` | Isi materi ini apa? | Teks dari extension, OCR, atau share |
| `searchNotes` | Sudah pernah simpan soal ini? | SwiftData |
| `findRelated` | Nyambung dengan catatan mana? | Natural Language + SwiftData |
| `getReviewDue` | Apa yang jatuh tempo hari ini? | SwiftData |
| `getRecallHistory` | Topik mana yang sering dilupakan? | SwiftData |

**Prinsip:** tool melakukan komputasi, model melakukan interpretasi.

Contoh penerapan pada `findRelated`: Natural Language framework menghitung
kemiripan teks secara matematis dan mengembalikan 3-5 kandidat teratas. Model
hanya menilai mana yang benar-benar relevan. Jangan serahkan pencarian
kemiripan sepenuhnya ke model.

### 7.1 Kalibrasi kemiripan

Diukur di perangkat pada tahap 12, bukan ditebak.

**`NLEmbedding` tidak punya model Bahasa Indonesia** — baik kalimat maupun
kata. Karena itu kemiripan dihitung pada `modelText`, teks Inggris yang
kartunya memang lahir dari sana. Jangkarnya sama dengan Verifier (17.1), jadi
satu terjemahan melayani keduanya.

**Jangan pakai `NLEmbedding.distance`.** Nilainya bukan cosine. Untuk sepasang
parafrase, `1 - distance` memberi 0,110 sementara cosine sebenarnya 0,604.
Seluruh ambang di bawah ini akan mustahil tercapai bila memakai angka itu.
Cosine dihitung sendiri dari `vector(for:)`.

Skor terukur:

| Pasangan | Cosine |
|---|---|
| Sama persis | 1,000 |
| Satu sinonim ditukar | 0,980 |
| Beda tanda baca saja | 0,938 |
| Ditulis ulang, isi sama | 0,656 |
| Topik sama, kalimat beda | 0,641-0,660 |
| **Topik teknis berbeda** | **0,575-0,630** |
| Di luar domain (rendang) | 0,170-0,200 |

**Ambang 0,55 untuk `findRelated` salah dan diganti.** Pada 0,55, dua topik
teknis yang tidak berhubungan ikut lolos, sementara pasangan yang benar-benar
setopik hanya mencapai 0,641-0,660. Kedua pita itu **tumpang tindih**, jadi
tidak ada satu garis pun yang memisahkannya.

Jalan keluarnya sudah tertulis di bagian ini sejak awal: **urutkan, jangan
ambang.** `findRelated` mengembalikan 5 teratas menurut cosine, dan model yang
menilai. Lantai 0,45 dipakai hanya untuk membuang materi di luar domain.

| Ambang | Nilai | Alasan |
|---|---|---|
| Duplikat catatan | 0,80 | Hanya teks nyaris sama persis mencapainya; tulisan ulang (0,656) benar tersaring |
| Duplikat kartu | 0,85 | Pertanyaan nyaris sama 0,952, sudut lain 0,561 — jaraknya lebar |
| Lantai `findRelated` | **0,45** | Turun dari 0,55; hanya untuk membuang di luar domain |
| Atap `findRelated` | 0,80 | Di atas ini urusannya `searchNotes`, bukan `findRelated` |
| Jumlah kandidat | 5 | Model kecil mulai keliru bila daftarnya panjang |

### 7.2 Teks yang tidak terbaca harus ditolak, bukan diberi skor

`NLEmbedding` Inggris **tidak menolak** teks Bahasa Indonesia. Ia tetap
mengembalikan vektor, dan skornya tidak berarti apa-apa. Terukur di perangkat:

| Pasangan (teks Indonesia) | Skor |
|---|---|
| WiFi / WiFi lain (memang mirip) | 0,903 |
| WiFi / RAM (beda topik) | 0,880 |
| **WiFi / resep rendang (tak berhubungan)** | **0,851** |

Semuanya berimpit di 0,85-0,90, dan **ketiganya melewati ambang duplikat
0,80**. Akibatnya `searchNotes` akan menyatakan resep rendang sebagai duplikat
catatan WiFi, sementara `findRelated` mengembalikan kosong karena semuanya di
atas atap. Dua tool rusak sekaligus, tanpa satu pun error.

Karena itu `SimilarityService` mendeteksi bahasa dengan `NLLanguageRecognizer`
dan menolak teks yang bukan Inggris. Teks di bawah 40 huruf dibiarkan lewat:
pertanyaan kartu hanya beberapa kata, terlalu pendek untuk dikenali bahasanya,
dan menolaknya akan merusak deduplikasi kartu tanpa manfaat.

Deteksi ini tidak menambah biaya yang terukur.

### 7.3 Biaya kemiripan

Diukur di perangkat. Satu paragraf 500 huruf memakan sekitar 27 ms untuk
diubah jadi vektor, sehingga memeringkat 100 catatan memakan 2,6 detik.

Vektornya disimpan di memori selama app berjalan. Panggilan berikutnya pada
catatan yang sama turun ke 0,010 detik, 260 kali lebih cepat. Cache dibatasi
400 entri dan dikosongkan bila penuh.

Yang tersisa: **panggilan pertama tetap membayar penuh**, dan biayanya tumbuh
linear terhadap jumlah catatan. Pada 500 catatan perkiraannya 13 detik. Ini
dapat diterima untuk sekarang karena pembuatan kartu berjalan di latar
belakang setelah catatan tersimpan (15E.1), jadi user tidak menunggu di layar.

Bila kelak terasa, urutan langkah yang disarankan:

1. Hangatkan cache saat app dibuka, bukan saat tool pertama dipanggil
2. Batasi pencarian ke N catatan terbaru
3. Simpan vektornya di SwiftData, dengan konsekuensi 4 KB per catatan dan
   satu field yang harus dijaga tetap sinkron dengan teksnya

Belum dikerjakan, karena tiga catatan contoh tidak membuktikan apa pun soal
biaya.

---

## 8. Di mana agentic-nya

Enam titik keputusan yang **tidak bisa ditulis sebagai `if`**:

1. **Format kartu** — flashcard atau multiple choice, tergantung jenis isi
2. **Jumlah kartu** — berdasarkan kepadatan informasi, bukan jumlah kata
3. **Kaitan antar catatan** — membuat kartu penghubung yang tidak ada di
   kedua sumber
4. **Prioritas harian** — 12 jatuh tempo, batas 3, mana yang dikirim
5. **Pergerakan Leitner** — menurunkan kartu setopik saat terdeteksi pola lupa
6. **Penyusunan ulang** — ketika hasil pertama tidak memadai

**Yang BUKAN agentic** (tulis di kode, jangan serahkan ke model):
- Perhitungan interval Leitner
- Pengiriman notifikasi
- Penyimpanan database
- Rendering UI
- Perhitungan kemiripan teks

Aturannya: kalau bisa ditulis sebagai rumus atau percabangan, jangan serahkan
ke model. Model kecil buruk di aritmatika. Serahkan yang butuh penilaian atas isi.

---

## 8B. Skenario reasoning — kenapa butuh agent

Bagian ini memaparkan kasus konkret di mana pemilihan acak atau aturan tetap
menghasilkan keputusan yang buruk. Digunakan sebagai bahan menyusun `instructions`
dan sebagai bahan penjelasan saat presentasi.

**Pembeda utama:** agent menghadapi pertimbangan yang **saling bertentangan** dan
harus menimbangnya. Aturan tetap tidak bisa menimbang.

---

### 8B.1 Memilih apa yang dikirim hari ini

**Situasi:** 12 kartu jatuh tempo, batas harian 3.

**Pendekatan acak:** ambil 3 sembarang. Bisa saja ketiganya dari catatan yang
sama, atau ketiganya materi yang sudah dikuasai user.

**Reasoning agent:**

```
Planning   -> perlu tahu apa yang due
Tool       -> getReviewDue()
Observe    -> 12 kartu: 5 perangkat, 3 fotosintesis,
              2 spaced repetition, 2 Leitner

Reflection -> "12 terlalu banyak, batas 3. Belum tahu mana yang
               paling perlu. Butuh riwayat."

Planning   -> cek pola lupa
Tool       -> getRecallHistory(days: 30)
Observe    -> jaringan: salah 4 dari 5
              perangkat: benar 8 dari 9
              Leitner: belum pernah direview

Reflection -> "Perangkat mendominasi jumlah, tapi user sudah
               menguasainya. Mengirim 3 kartu perangkat berarti
               mengulang yang sudah dia tahu.

               Yang perlu perhatian: jaringan. Tapi kartunya
               tidak due hari ini.

               Keputusan:
               1 jaringan  - tarik maju meski belum due
               1 Leitner   - belum pernah direview, perlu pijakan
               1 perangkat - ambil box terendah, sisanya tunda

               Alasan komposisi: jangan tiga-tiganya sulit,
               user bisa frustrasi lalu berhenti."
```

**Pertimbangan yang saling bertarik:** jumlah vs kebutuhan, yang due vs yang
lemah, kesulitan vs ketahanan user.

---

### 8B.2 Merespons jawaban salah

**Situasi:** user salah menjawab kartu "apa itu bandwidth".

**Yang otomatis di kode:** kartu turun ke box 1, muncul besok. Ini rumus.

**Reasoning agent — membaca pola, bukan kejadian tunggal:**

```
Planning   -> "sekali salah, atau pola?"
Tool       -> getRecallHistory(topic: "jaringan")
Observe    -> "beda 2,4 GHz dan 5 GHz"  - salah, 5 hari lalu
              "kenapa sinyal melemah"   - salah, 3 hari lalu
              "apa itu bandwidth"       - salah, hari ini

Reflection -> "Tiga kali salah di topik sama, dari tiga catatan
               berbeda. Bukan kartunya yang sulit - pemahaman
               konsep jaringan yang belum terbentuk.

               Tindakan: turunkan SELURUH kartu jaringan ke
               box 1, termasuk yang belum due dan yang sudah di
               box 3. Yang pernah dijawab benar pun diturunkan,
               karena kemungkinan itu kebetulan."
```

**Kenapa butuh agent:** Leitner standar hanya menurunkan kartu yang barusan
salah. Agent menyimpulkan masalahnya di konsep, bukan di kartu — dan itu butuh
pemahaman bahwa "bandwidth", "frekuensi", dan "jangkauan sinyal" adalah satu
keluarga konsep.
Tidak bisa dicocokkan lewat tag.

---

### 8B.3 Menyusun ulang pertanyaan yang gagal

**Situasi:** kartu yang sama salah dijawab tiga kali berturut-turut.

**Reasoning agent:**

```
Reflection -> "Pertanyaan 'Apa itu bandwidth?' sudah gagal
               tiga kali. Mengulanginya lagi tidak menolong.
               Mungkin bukan konsepnya yang sulit, tapi cara
               bertanyanya terlalu abstrak.

               Susun ulang dengan konteks situasi konkret."

Kartu baru -> "Kalau dua HP mengunduh film bersamaan lewat satu
               WiFi, kenapa keduanya jadi lebih lambat?"
```

**Aturan pembatas:**
- Susun ulang hanya setelah 3 kali salah untuk kartu yang sama
- Kartu lama tidak dihapus, ditandai "diganti" agar riwayat terlihat
- Maksimal 2 kartu pengganti per konsep

---

### 8B.4 Membuat kartu penghubung dari yang sudah dikuasai

**Situasi:** user lemah di suatu topik, tetapi kuat di topik terkait.

**Reasoning agent:**

```
Reflection -> "User lemah di jaringan. Tapi dia pernah simpan
               catatan 'RAM dan penyimpanan' bulan lalu dan
               menjawabnya benar konsisten. Gunakan yang sudah
               dikuasai sebagai pijakan menuju yang belum."

Kartu baru -> "Penyimpanan penuh membuat HP tidak bisa menyimpan
               file baru. Kalau video terus buffering padahal
               penyimpanan masih lega, apa yang sebenarnya kurang?"
```

Kartu ini **tidak ada di catatan mana pun**. Agent menyusunnya dari hubungan
antara materi yang sudah dikuasai dan yang belum.

**Syarat:** catatan pijakan harus terbukti dikuasai (mayoritas dijawab benar),
bukan sembarang catatan yang mirip.

Ini adalah titik agentic terkuat di seluruh sistem, dan paling mengesankan
saat didemokan.

---

### 8B.5 Menilai apakah materi layak dijadikan kartu

**Situasi:** user menyimpan sesuatu, tapi tidak semua layak jadi kartu.

**Reasoning agent:**

```
Observe    -> Teks: jadwal keberangkatan kereta, harga tiket,
              nomor gerbong

Reflection -> "Ini informasi sekali pakai. Tidak ada gunanya
               diingat jangka panjang - besok sudah tidak relevan.

               Simpan sebagai catatan, jangan buat kartu."
```

Sebaliknya:

```
Observe    -> Teks: penjelasan perbedaan TCP dan UDP

Reflection -> "Ini konsep yang bertahan lama dan sering dipakai
               ulang. Layak dijadikan kartu."
```

**Kenapa butuh agent:** membedakan informasi sekali pakai dari pengetahuan
tahan lama membutuhkan penilaian atas isi, bukan aturan tentang panjang teks
atau sumber.

---

### 8B.6 Menangani lonjakan simpanan

**Situasi:** user menyimpan 15 materi dalam satu hari (sedang riset intensif).

**Pendekatan naif:** buat kartu untuk semuanya, 15 x 5 = 75 kartu. Besok
semuanya due. User kewalahan lalu berhenti.

**Reasoning agent:**

```
Reflection -> "15 materi sekaligus, semuanya bertema serupa.
               Kalau semuanya jadi kartu dan due bersamaan,
               user akan kewalahan.

               Tindakan:
               - Kurangi jumlah kartu per materi (2, bukan 5)
               - Sebar jadwal review pertama: tidak semua besok,
                 tapi tersebar 3-4 hari
               - Prioritaskan materi yang paling padat konsep"
```

---

### 8B.7 Mendeteksi materi duplikat

**Situasi:** user menyimpan penjelasan tentang hal yang sudah pernah disimpan.

**Reasoning agent:**

```
Planning   -> cek apakah sudah pernah
Tool       -> searchNotes("spaced repetition")
Observe    -> Ada catatan serupa, disimpan 2 minggu lalu,
              5 kartu, semuanya masih aktif

Reflection -> "Materi ini tumpang tindih dengan yang sudah ada.
               Membuat kartu baru akan menghasilkan duplikat
               yang membosankan.

               Tindakan:
               - Bandingkan isinya
               - Buat kartu HANYA untuk bagian yang belum tercakup
               - Kalau ada informasi yang bertentangan, buat kartu
                 yang menyorot perbedaan itu"
```

---

### 8B.8 Mendeteksi kartu yang terlalu mudah

**Situasi:** sebuah kartu selalu dijawab benar dalam waktu singkat, sejak
percobaan pertama.

**Reasoning agent:**

```
Reflection -> "Kartu ini benar 5 dari 5, selalu cepat. Kemungkinan
               pertanyaannya terlalu mudah atau jawabannya tertebak
               dari susunan kalimat.

               Tindakan: naikkan langsung ke box 5, atau susun ulang
               dengan tingkat kesulitan lebih tinggi."
```

Kebalikan dari 8B.3 — bukan terlalu sulit, tapi terlalu mudah. Dua-duanya
membuang waktu user.

---

### 8B.9 Mendeteksi pemahaman semu

**Situasi:** user selalu benar di flashcard topik tertentu, tapi sering salah
di multiple choice topik yang sama.

**Reasoning agent:**

```
Observe    -> Topik "perangkat":
              flashcard       - benar 6 dari 6
              multiple choice - salah 4 dari 5

Reflection -> "Pola ini menarik. Flashcard dinilai sendiri oleh user,
               dan ia merasa ingat. Tapi saat harus membedakan dari
               pilihan yang mirip, ia gagal.

               Artinya: user hafal bentuk definisinya, tapi belum bisa
               membedakannya dari konsep serupa. Pemahaman permukaan.

               Tindakan: kurangi flashcard untuk topik ini, perbanyak
               multiple choice dengan distraktor yang menuntut
               pembedaan halus."
```

**Kenapa butuh agent:** ini memerlukan perbandingan lintas format dalam satu
topik, dan kesimpulan bahwa self-assessment pada flashcard bisa menipu — user
merasa ingat padahal belum bisa membedakan.

Multiple choice bekerja sebagai pemeriksa silang terhadap flashcard.

**Kenapa butuh agent:** ini memerlukan perbandingan lintas format dalam satu
topik, dan kesimpulan bahwa keduanya menguji hal yang berbeda.

---

### 8B.10 Menangani topik yang ditinggalkan

**Situasi:** user berhenti mengulang topik tertentu selama sebulan.

**Reasoning agent:**

```
Reflection -> "Topik 'Vue.js' terakhir direview 40 hari lalu.
               User konsisten melewatkannya. Kemungkinan sudah
               tidak relevan baginya.

               Tindakan: turunkan prioritas, jangan hapus.
               Tanyakan sekali ke user apakah topik ini masih
               ingin dipertahankan."
```

Prinsip human-centered: agent tidak menghapus data user tanpa bertanya.

---

### 8B.11 Menyesuaikan waktu pengiriman

**Situasi:** notifikasi dikirim jam 9 pagi, tapi user selalu menjawab jam 9 malam.

**Reasoning agent:**

```
Observe    -> Riwayat waktu jawab: mayoritas antara 20:00-23:00
              Notifikasi pagi: 80% tidak dijawab

Reflection -> "Waktu pengiriman tidak sesuai ritme user.
               Geser ke malam hari."
```

Ini sebenarnya bisa dihitung secara statistik di kode. Diserahkan ke agent
hanya bila digabung dengan pertimbangan lain, misalnya jenis materi tertentu
lebih cocok di waktu tertentu.

---

### 8B.12 Menangani sumber yang buruk

**Situasi:** hasil OCR dari screenshot terpotong atau kacau.

**Reasoning agent:**

```
Observe    -> Teks: "SwiftDa a adalah framewor pers stensi
                     yang meng anti Core ata..."

Reflection -> "Teks rusak. Membuat kartu dari ini menghasilkan
               pertanyaan yang salah dan berpotensi menanamkan
               informasi keliru.

               Tindakan: jangan buat kartu. Simpan teks mentah,
               beri tahu user bahwa hasil bacaan kurang jelas
               dan tawarkan input manual."
```

Menolak mengerjakan sesuatu juga merupakan keputusan. Menghasilkan kartu buruk
lebih merugikan daripada tidak menghasilkan apa-apa.

---

### 8B.13 Ringkasan skenario

| # | Situasi | Yang dinilai agent |
|---|---|---|
| 1 | 12 due, batas 3 | Kebutuhan vs jumlah, seimbangkan kesulitan |
| 2 | Salah 3x topik sama | Masalah di konsep, bukan kartu |
| 3 | Salah 3x kartu sama | Cara bertanya yang keliru |
| 4 | Lemah tapi kuat di topik terkait | Bangun jembatan dari yang dikuasai |
| 5 | Materi sekali pakai | Layak diingat atau tidak |
| 6 | 15 materi sehari | Sebar beban, jangan banjir |
| 7 | Materi duplikat | Ambil yang belum tercakup saja |
| 8 | Kartu terlalu mudah | Naikkan atau susun ulang |
| 9 | Flashcard benar, MC salah | Pemahaman semu |
| 10 | Topik ditinggalkan | Turunkan prioritas, tanya user |
| 11 | Waktu kirim tidak cocok | Sesuaikan ritme |
| 12 | Sumber rusak | Menolak membuat kartu |

**Benang merahnya:** setiap kasus melibatkan pertimbangan yang saling
bertentangan, atau memerlukan penilaian atas isi yang tidak bisa dicocokkan
secara mekanis. Itulah yang membedakan agent dari penjadwal.

---

## 9. Kondisi "result not ok"

Yang memicu loop berputar ulang:

- Teks terlalu pendek, cari catatan terkait dulu untuk konteks tambahan
- Semua pertanyaan menyasar fakta permukaan, susun ulang dengan variasi kedalaman
- Pertanyaan tidak terjawab dari teks sumber, buang dan susun lagi
- Distraktor multiple choice terlalu jelas salah, ambil dari konsep lain di teks
- Jatuh tempo melebihi batas harian, prioritaskan berdasarkan riwayat lupa

---

## 10. Stack

| Framework | Untuk |
|---|---|
| SwiftUI | tampilan |
| **Translation** | materi Indonesia -> Inggris sebelum model, lihat 3B.2 |
| **Share Extension** | menerima teks terpilih dan screenshot (jalur utama) |
| **Notification Content Extension** | jawab kartu di dalam notifikasi |
| **WidgetKit** | kartu di home screen |
| Vision | OCR dari screenshot |
| Foundation Models | agent + tool calling |
| Natural Language | kemiripan teks antar catatan |
| SwiftData | Note, Card, ReviewLog |
| App Intents | Siri, Shortcuts, Spotlight |
| UserNotifications | pengingat review |
| BackgroundTasks | penjadwalan harian |

**Target:** iOS 26+, Swift 6, SwiftUI.

---

## 11. Pilihan model & arsitektur

### 11.1 Foundation Models sebagai jalur utama

Model on-device (~3B parameter) sudah tertanam di iOS 26. Tidak perlu diunduh,
tidak menambah ukuran app, tidak butuh API key, tanpa kuota, tanpa biaya.

Tool calling dan structured output sudah didukung native.

### 11.2 Alternatif yang dipertimbangkan dan hasilnya

| Kandidat | Hasil pertimbangan |
|---|---|
| **Qwen (bundled)** | Model terkecil yang berguna sekitar 1,5-2 GB. App membengkak dari 20 MB jadi 2 GB. Tool calling harus diimplementasi sendiri. Kualitas tidak lebih baik dari Foundation Models. Tidak sepadan. |
| **MLX** | Sama seperti di atas, model harus dibundel. Berguna untuk riset atau fine-tuning, bukan untuk kasus ini. |
| **LangChain** | Library Python. Tidak dapat berjalan di app iOS. Membutuhkan server terpisah. |
| **API cloud (Claude/GPT/Qwen API)** | Kualitas lebih tinggi, terutama untuk distraktor multiple choice dan kartu penghubung. Namun berbayar, butuh internet, dan data bacaan pribadi keluar dari device. |

### 11.3 Arsitektur yang dapat diganti

Rancang lapisan model sebagai protocol, bukan panggilan langsung:

```
AgentProvider (protocol)
  +-- FoundationModelsProvider   <- default, on-device
  +-- (implementasi lain bila diperlukan di kemudian hari)
```

Tools, Verifier, dan UI tidak boleh bergantung pada implementasi tertentu.

### 11.4 Package pihak ketiga

Diizinkan bila memberi nilai nyata, misalnya parser HTML yang lebih baik
daripada implementasi manual. Pertimbangkan dulu apakah framework Apple sudah
menyediakannya.

---

## 12. Batasan yang sudah diputuskan

**Tidak ada penangkapan otomatis dari Safari.** iOS tidak mengizinkan app
membaca layar app lain atau history Safari. Jalur terdekat adalah user memblok
teksnya sendiri lalu share.

**Notifikasi tidak dapat memaksa user berhenti.** Tidak bisa mem-pause app lain,
mengunci layar, atau menuntut jawaban. Yang bisa dilakukan adalah membuat
menjawab jadi sangat mudah.

**Google AI Mode tidak terbaca lewat URL.** Halamannya dirender JavaScript.
Harus lewat teks yang diblok user atau screenshot (OCR).

**Tidak ada pengambilan URL.** Ketiga jalur masuk menghasilkan teks langsung.
Ini keputusan sadar untuk menghilangkan masalah paywall, halaman JS-heavy, dan
parsing yang tidak dapat diandalkan.

**Foundation Models tidak mendukung Bahasa Indonesia.** Materi Indonesia
ditolak sebelum diproses. Diatasi dengan menerjemahkannya ke Inggris di
perangkat lebih dulu; kartunya tetap Bahasa Indonesia. Lihat 3B.

**Model on-device tidak andal menilai jawaban terbuka.** Karena itu format
essay ditunda, dan flashcard menggunakan self-assessment.

**Model on-device lemah membuat distraktor multiple choice.** Karena itu
distraktor diambil dari konsep lain di teks yang sama.

---

## 13. Model data

```
Note
- id, createdAt
- sourceType (screenshot / text)
- sourceURL (opsional)
- rawText
- modelText            teks yang benar-benar dibaca model, lihat 3B.2 dan 17
- modelLanguage        bahasa modelText, biasanya "en"
- summary
- tags [String]
- cards [Card]

Card
- id, noteID
- format (flashcard / multipleChoice)   essay menyusul di tahap lanjut
- state (pending / active / rejected / superseded / snoozed)
- instructionsVersion   untuk menelusuri kualitas, lihat 15H.4
- question
- answer
- explanation           (ditampilkan setelah user menjawab)
- options [String]      (multiple choice saja)
- leitnerBox (1-5)
- nextReviewAt
- reviewLogs [ReviewLog]

ReviewLog
- id, cardID
- reviewedAt
- result (remembered / forgot)
- surface (notification / widget / inApp)
- isScheduled           (false untuk latihan bebas, tidak geser box)
- topic                 (untuk deteksi pola lupa lintas kartu)

PendingAnswer           (di UserDefaults App Group, bukan SwiftData)
- cardID
- answer
- answeredAt
- surface
```

`PendingAnswer` tidak disimpan di SwiftData. Ia adalah antrian sementara di
App Group, ditulis oleh extension dan dikosongkan oleh app utama. Lihat 3E.

Field `explanation` penting: setelah user salah menjawab, jawaban benar saja
tidak cukup — perlu penjelasan singkat mengapa.

Field `surface` berguna untuk mengetahui permukaan mana yang paling efektif.

---

## 14. Struktur file

```
littlebrain/                          app utama, satu-satunya penulis SwiftData
+-- littlebrainApp.swift              pintu masuk
+-- Info.plist, littlebrain.entitlements
+-- Assets.xcassets/                  ikon app
+-- Models/
|   +-- Note.swift
|   +-- Card.swift
|   +-- ReviewLog.swift
|   +-- AgentTrace.swift              model trace, lihat 15H.2
|   +-- AppSchema.swift               daftar model + sinkron iCloud, lihat 15J.5
|   +-- AppContainer.swift            buka ModelContainer
+-- Services/
|   +-- CaptureImporter.swift         CaptureQueue -> Note
|   +-- AnswerImporter.swift          AnswerQueue -> ReviewService
|   +-- ReviewService.swift           catat jawaban, geser kotak
|   +-- LeitnerScheduler.swift        perhitungan interval
|   +-- TimeScale.swift               production / debug
|   +-- NotificationService.swift     penjadwalan + kategori
|   +-- BackgroundRefresh.swift       bangun harian loop 2
|   +-- SimilarityService.swift       Natural Language
|   +-- LanguageDetector.swift        NLLanguageRecognizer
|   +-- CardRepair.swift              benahi jawaban pilihan ganda
|   +-- ExportService.swift           ekspor JSON, lihat 15J.2
|   +-- Invariants.swift              assertion debug, lihat 15D.7
+-- Agent/
|   +-- AgentProvider.swift           protocol + AgentError
|   +-- FoundationModelsProvider.swift
|   +-- ModelAvailability.swift       status Apple Intelligence, lihat 3B.1
|   +-- TranslationService.swift      jembatan bahasa, lihat 3B.2
|   +-- AgentInstructions.swift       memuat file di Instructions/
|   +-- Instructions/
|   |   +-- capture.txt               instructions loop 1
|   |   +-- schedule.txt              instructions loop 2
|   +-- Tools/
|   |   +-- AgentTools.swift          lima tool dalam satu file
|   +-- CaptureCoordinator.swift      antrean catatan + progress
|   +-- CaptureAgent.swift            loop 1
|   +-- ScheduleAgent.swift           loop 2
|   +-- CardSchema.swift              @Generable
|   +-- Verifier.swift                guardrail
|   +-- FormatBalancer.swift          sebagian kartu jadi pilihan ganda
|   +-- TextChunker.swift             pemotongan teks panjang, lihat 15G
|   +-- MaterialFilter.swift          bedakan tabel dari paragraf
|   +-- DefinitionCards.swift         kartu langsung dari materi, tanpa model
|   +-- NoteStore.swift               catatan sebagai nilai biasa untuk agent
+-- Intents/
|   +-- SaveNoteIntent.swift
|   +-- SearchNotesIntent.swift
|   +-- StartReviewIntent.swift
|   +-- NoteEntity.swift
|   +-- AppShortcuts.swift
+-- Views/
|   +-- HomeView.swift
|   +-- ReviewView.swift
|   +-- NoteDetailView.swift
|   +-- NewNoteView.swift
|   +-- CardEditorView.swift
|   +-- LeitnerBoxView.swift          visualisasi 5 kotak
|   +-- SettingsView.swift
|   +-- TraceView.swift               demo: usulan vs lolos, alasan
|   +-- CalibrationView.swift         angka similarity, lihat 7.1
|   +-- DebugPanelView.swift          #if DEBUG
|   +-- LogViewerView.swift           OSLogStore, lihat 15H.3
+-- Debug/
    +-- SeedData.swift                dataset demo 4 minggu
    +-- SampleNotes.swift             contoh hari pertama, lihat 15E.2
    +-- ScenarioBuilder.swift         siapkan data tiap skenario 8B

Shared/                               dipakai app, extension, dan widget
+-- AppGroup.swift                    identifier App Group
+-- AppLog.swift                      OSLog kategori, lihat 15H.1
+-- CaptureQueue.swift                antrian teks masuk, lihat 15D.1
+-- AnswerQueue.swift                 antrian jawaban, lihat 3E
+-- CapturedText.swift                buang tambahan dari sumber
+-- OCRService.swift                  Vision, jalan di share extension
+-- NotificationPayload.swift         kartu di userInfo, lihat 15F
+-- CardFormat.swift, ReviewTypes.swift, SourceType.swift
+-- ReviewSettings.swift              pengaturan pengguna, lihat 3F.3
+-- InterfaceLanguage.swift           bahasa tampilan
+-- Localizable.xcstrings             terjemahan Inggris
+-- AnswerCardIntent.swift            jawab dari widget & Shortcuts
+-- ChooseOptionIntent.swift          pilih opsi di widget
+-- RevealAnswerIntent.swift          buka jawaban di widget
+-- NextCardIntent.swift              "Lanjut" di widget
+-- WidgetSnapshot.swift              apa yang boleh diketahui widget
+-- WidgetChoice.swift, WidgetReveal.swift, WidgetRefresh.swift

ShareExtension/
+-- ShareViewController.swift         tulis ke CaptureQueue lalu selesai
NotificationExtension/
+-- NotificationViewController.swift  kartu di dalam notifikasi
+-- MainInterface.storyboard
LittlebrainWidget/
+-- LittlebrainWidget.swift           satu kartu jatuh tempo, lihat 3E

littlebrainTests/
+-- EvalDataset.json                  10 materi contoh
+-- EvalRunnerTests.swift             jalankan agent pada dataset
+-- ...                               satu file tes per bagian

(SafariExtension ditunda, lihat 3.3.)
```

**Catatan `Instructions/`:** teks instructions disimpan sebagai file terpisah,
bukan string di dalam kode. Instructions akan diubah berkali-kali selama
iterasi kualitas kartu, dan memisahkannya membuat perubahan lebih mudah
dilacak serta dibandingkan.

---

## 15. Urutan pengerjaan

Kerjakan berurutan. Build (Cmd+R) setelah setiap tahap.

### 15.1 Scope inti — wajib selesai

| # | Tahap | Selesai kalau |
|---|---|---|
| 0 | Setup Xcode, capability, App Groups | app kosong bisa Cmd+R |
| 1 | Model SwiftData: Note, Card, ReviewLog | bisa simpan & baca |
| 2 | **Debug mode + TimeScale** | interval bisa dipercepat |
| 3 | Share Extension: terima teks terpilih | blok teks lalu share masuk |
| 4 | OCR: screenshot ke teks | screenshot AI Mode terbaca |
| 5 | UI dasar: daftar catatan + kartu manual | **app berguna tanpa AI** |
| 6 | LeitnerScheduler + review flow di app | kartu naik/turun box |
| 7 | Notifikasi dasar (tap untuk buka app) | pengingat muncul |
| 8 | **Notification Content Extension** | kartu dijawab di notifikasi |
| 9 | Latihan bebas + Settings ritme | user bisa jawab kapan saja |
| 10 | ~~Safari Extension~~ **ditunda**, lihat 3.3 | dilewati |
| 11 | Foundation Models sekali jalan | model meringkas satu teks |
| 12 | 5 Tools | tiap tool jalan sendiri |
| 13 | CaptureAgent (loop 1) | kartu dibuat otomatis |
| 14 | Verifier + evaluasi kartu | kartu buruk tersaring |
| 15 | ScheduleAgent (loop 2) | prioritisasi harian jalan |
| 16 | App Intents + Siri | Siri merespons frasa Indonesia |
| 17 | TraceView + data seed demo | usulan vs lolos terlihat |

### 15.2 Scope opsional — kerjakan bila waktu tersisa

| # | Tahap | Kenapa opsional |
|---|---|---|
| 18 | Widget | Notifikasi sudah menutupi kebutuhan utama |
| 19 | Spotlight (IndexedEntity) | Nilai tambah, bukan fondasi |
| 20 | Format essay | Tidak muat di notifikasi, butuh alur tersendiri |
| 21 | Pantau album Screenshots | Peningkatan kenyamanan |

**Prinsip pemangkasan:** lebih baik scope inti selesai rapi daripada seluruh
tahap setengah jadi. Setiap extension adalah target Xcode terpisah dengan
konfigurasi, entitlement, dan cara debug sendiri — biayanya lebih besar dari
yang terlihat.

### 15.3 Checkpoint

**Checkpoint 1 — tahap 5-6.** App sudah berguna sebagai penyimpan bacaan +
flashcard manual, tanpa AI sama sekali. Kalau ini belum tercapai, jangan lanjut.

**Checkpoint 2 — tahap 8.** Kartu dapat dijawab tanpa membuka app. Ini yang
menentukan app dipakai atau ditinggalkan.

**Checkpoint 3 — tahap 14.** Kualitas kartu terukur, bukan sekadar "kelihatan
oke". Tanpa ini, iterasi instructions hanya menebak-nebak.

### 15.4 Catatan per tahap

**Tahap 2 (Debug mode):** dikerjakan lebih awal karena seluruh pengujian
Leitner bergantung padanya. Tanpa ini, menguji box 5 memerlukan 30 hari.

**Tahap 10 (Safari Extension): ditunda, tidak dikerjakan untuk versi ini.**
Alasan lengkapnya di 3.3. Ringkasnya: yang ditawarkannya dibanding share teks
terpilih hanya satu tap alih-alih blok-lalu-share, sementara teks yang
dihasilkannya lebih kotor dan cara gagalnya diam-diam.

Dua hari itu dipakai untuk tahap 11-15 (agent), bagian yang tidak punya
pengganti.

**Tahap 8:** Notification Content Extension memerlukan `UNNotificationCategory`
dengan identifier yang cocok, dan `UNNotificationAction` untuk tiap pilihan
jawaban. Data dibaca lewat App Groups.

**Tahap 15 (data seed):** wajib untuk demo. Seluruh reasoning di bagian 8B
memerlukan riwayat. Dengan database kosong, agent tidak punya bahan untuk
bernalar dan kecanggihannya tidak akan terlihat.

---

## 15B. Debug mode

Spaced repetition beroperasi dalam hitungan hari hingga bulan. Tanpa mekanisme
percepatan waktu, siklus Leitner lengkap tidak dapat diuji.

### 15B.1 TimeScale

```swift
enum TimeScale {
    case production   // 1 hari = 1 hari
    case debug        // 1 hari = 1 menit

    var unit: TimeInterval {
        switch self {
        case .production: return 86_400
        case .debug:      return 60
        }
    }
}
```

Seluruh perhitungan interval di `LeitnerScheduler` mengalikan dengan
`TimeScale.current.unit`, tidak pernah menggunakan konstanta hari langsung.

**Dampaknya:**

| Box | Production | Debug |
|---|---|---|
| 1 | 1 hari | 1 menit |
| 2 | 3 hari | 3 menit |
| 3 | 7 hari | 7 menit |
| 4 | 14 hari | 14 menit |
| 5 | 30 hari | 30 menit |

Siklus penuh box 1 sampai 5: **55 menit** alih-alih 55 hari.

### 15B.2 Panel debug

Tersedia di layar Settings, hanya pada build debug (`#if DEBUG`):

| Tombol | Fungsi |
|---|---|
| Toggle TimeScale | Ganti production / debug |
| Skenario 8B.1 sampai 8B.9 | Siapkan data tiap skenario, lihat 15I.1 |
| Majukan waktu 1 hari | Geser `nextReviewAt` semua kartu |
| Reset ke box 1 | Kembalikan semua kartu ke awal |
| Isi data contoh | Muat dataset seed |
| Picu notifikasi sekarang | Uji Notification Extension tanpa menunggu |
| Jalankan ScheduleAgent | Uji loop 2 tanpa menunggu BackgroundTask |
| Tampilkan trace terakhir | Buka TraceView |

### 15B.3 Data seed untuk demo

Dataset berisi riwayat 4 minggu, disiapkan agar reasoning agent dapat
didemonstrasikan:

```
6 catatan, 24 kartu, ~60 ReviewLog

Pola yang sengaja dibangun:
- Topik "jaringan"   -> sering salah (untuk skenario 8B.2)
- Topik "perangkat"  -> hampir selalu benar (untuk 8B.1)
- Topik "Leitner"    -> belum pernah direview
- Satu kartu         -> salah 3x berturut (untuk 8B.3)
- Topik "RAM"        -> dikuasai, sebagai pijakan (untuk 8B.4)
- Satu topik           -> flashcard benar, MC salah (untuk 8B.9)
- Satu topik           -> tidak disentuh 40 hari (untuk 8B.10)
```

**Tanpa data ini, demo akan menampilkan agent yang tidak punya apa-apa untuk
dinilai.** Siapkan sejak awal, jangan menjelang hari presentasi.

---

## 15C. Evaluasi kualitas kartu

Verifier menyaring kartu yang **salah**. Bagian ini mengukur apakah kartu itu
**bagus**. Keduanya berbeda: sebuah kartu bisa lolos verifikasi namun tetap
dangkal atau membosankan.

Tanpa pengukuran, setiap perubahan `instructions` hanya menebak-nebak.

### 15C.1 Dataset evaluasi

Kumpulkan 10 materi contoh yang mewakili variasi nyata:

| # | Jenis materi | Menguji |
|---|---|---|
| 1 | Jawaban AI Mode, bahasa Indonesia, teknis | Kasus utama |
| 2 | Jawaban AI Mode, bahasa Inggris, teknis | Konsistensi bahasa |
| 3 | Teks panjang (2000+ kata) | Kepadatan vs panjang |
| 4 | Teks sangat pendek (< 100 kata) | Penolakan, lihat 15G.1 |
| 4B | Teks kosong atau satu kata | Penanganan kasus ekstrem |
| 4C | Teks 8.000 kata | Pemotongan dan deduplikasi |
| 5 | Materi definisi murni | Harus condong flashcard |
| 6 | Materi konseptual / sebab-akibat | Harus condong multiple choice |
| 7 | Informasi sekali pakai (jadwal, harga) | Harus menolak buat kartu |
| 8 | Materi duplikat dari yang sudah ada | Harus deteksi tumpang tindih |
| 9 | Hasil OCR rusak sebagian | Harus menolak atau minta manual |
| 10 | Materi campuran dua bahasa | Deteksi bahasa dominan |

Simpan sebagai file JSON di folder test, agar dapat dijalankan ulang setiap
kali instructions berubah.

### 15C.2 Kriteria penilaian

Setiap kartu dinilai manual dengan lima kriteria, skala 1-3:

| Kriteria | 1 | 2 | 3 |
|---|---|---|---|
| **Terjawab dari sumber** | Tidak ada di teks | Tersirat | Eksplisit |
| **Kedalaman** | Fakta permukaan | Pemahaman | Penerapan / analisis |
| **Kejelasan** | Ambigu | Bisa dipahami | Tepat dan tidak bermakna ganda |
| **Kelayakan ingat** | Sekali pakai | Cukup berguna | Pengetahuan tahan lama |
| **Kesesuaian format** | Salah format | Bisa diterima | Format paling tepat |

Skor total per kartu: 5-15.

**Ambang penerimaan:**
- Rata-rata seluruh kartu minimal **11**
- Tidak ada kartu dengan skor di bawah **8**
- Minimal **60%** kartu mendapat skor kedalaman 2 atau lebih

### 15C.3 Kriteria khusus multiple choice

Distraktor dinilai terpisah:

| Kondisi | Nilai |
|---|---|
| Jelas salah, tidak masuk akal | Buruk |
| Masuk akal tapi mudah dieliminasi | Cukup |
| Benar-benar menuntut pemahaman | Baik |

Target: minimal 2 dari 3 distraktor berkategori cukup atau baik.

Distraktor wajib diambil dari konsep lain di materi yang sama, bukan dikarang
bebas. Ini aturan yang harus eksplisit dalam instructions.

### 15C.4 Cara menggunakan

**Versi pertama aturan ini keliru, dan keliru dengan cara yang mahal.** Ia
berbunyi: jalankan sekali, nilai dengan rubrik, bandingkan skornya, kembalikan
kalau turun. Diikuti apa adanya di tahap 14 dan hasilnya dua kesimpulan yang
dua-duanya salah — satu perubahan dinyatakan gagal dan satu dinyatakan lolos,
padahal keduanya berada di dalam derau alat ukurnya sendiri.

**Ukurannya, di perangkat, pada kode yang identik:**

```
rata-rata per jalan   11,08   9,44   9,00   9,57   10,60
```

Rentang 2,08 poin. Jarak dari rata-rata ke ambang 11 sekitar satu poin. Alat
yang berderau dua kali lebih besar daripada yang ingin diukur tidak bisa
menjawab "apakah perubahan ini membantu".

**Jadi penilaiannya dibelah dua.**

**1. Yang bisa dihitung mesin — dijalankan tiap kali, wajib nol.**

`EvalRunnerTests` memeriksa kartu yang **lolos sampai ke pengguna** dan
menegaskan empat hitungan:

| hitungan | wajib |
|---|---|
| kartu berjawaban ya/tidak | 0 |
| pilihan ganda beropsi kembar | 0 |
| jawaban yang mengulang pertanyaannya | 0 |
| pertanyaan di atas 120 karakter | 0 |

Ini sifat kartu, bukan rata-rata, jadi tidak ikut bergerak dengan suasana hati
model. Regresi muncul sebagai angka yang berhenti nol — bukan sebagai rata-rata
yang bergeser sedikit. Inilah yang menangkap satu-satunya perbaikan yang benar
benar terukur sejauh ini: kartu ya/tidak dari lima menjadi nol.

Dicetak juga, tanpa ambang, karena berguna dibaca: berapa kasus menghasilkan
kartu, dan berapa kartu seluruhnya.

**2. Yang butuh manusia — rubrik 15C.2, minimal tiga jalan.**

Kedalaman, kelayakan ingat, dan kejelasan tetap dinilai orang. Tetapi:

- **Jangan pernah menyimpulkan dari satu jalan.** Gabungkan minimal tiga,
  hitung rata-rata atas seluruh kartu, bukan rata-rata dari rata-rata.
- Selisih di bawah **1,5 poin** antar percobaan tidak berarti apa-apa. Kalau
  segitu bedanya, jawabannya "tidak terukur", bukan "lebih baik" atau
  "lebih buruk".
- Catat rata-rata tiap jalan, jangan cuma gabungannya, supaya derau lain kali
  terlihat oleh pembaca berikutnya.

**3. Kalau perbaikan diperlukan, cek dulu tempatnya.**

Terukur di tahap 14: larangan yang ditulis di instructions tidak menghapus
perilakunya. `capture.txt` melarang kartu ya/tidak sejak awal; larangannya
dipertegas dan jalan berikutnya justru menghasilkan lebih banyak. Aturan yang
sama, dipindah ke `Verifier`, langsung berhasil.

Jadi: **kalau sebuah aturan bisa diputuskan kode, taruh di Verifier (17.3).**
Instructions hanya untuk yang benar-benar butuh penilaian — dan sadari bahwa
model 3B on-device sering tidak memberikannya.

Riwayat seluruh percobaan, termasuk yang gagal, disimpan di `EVAL.md`.

### 15C.5 Umpan balik dari pemakaian nyata

Selain evaluasi manual, kumpulkan sinyal dari penggunaan:

| Sinyal | Artinya |
|---|---|
| Kartu ditandai "kurang bagus" | Kualitas rendah, periksa polanya |
| Kartu dibuang saat konfirmasi | Tidak relevan atau salah |
| Selalu benar sejak percobaan pertama | Terlalu mudah (lihat 8B.8) |
| Selalu salah lebih dari 3 kali | Pertanyaan bermasalah (lihat 8B.3) |
| Ringkasan sering disunting user | Ringkasan kurang akurat |

Sinyal-sinyal ini juga menjadi masukan bagi agent, bukan hanya bagi developer.

---

## 15D. Aturan integritas data

Tiga target menyentuh data yang sama: app utama, Share Extension, Notification
Extension. Ini sumber bug paling umum pada app dengan banyak extension.

### 15D.1 Hanya app utama yang menulis SwiftData

**Aturan mutlak.** Extension tidak pernah membuka atau menulis ke SwiftData.

| Target | Boleh |
|---|---|
| App utama | Baca dan tulis SwiftData |
| Semua extension | Tulis ke antrian UserDefaults di App Group |

Alasannya: extension memiliki umur proses pendek dan batas memori ketat.
Proses dapat dihentikan iOS di tengah penulisan, meninggalkan database rusak.

**Dua antrian yang diperlukan:**

```
PendingCapture          teks masuk dari extension
- rawText
- sourceType
- sourceURL
- capturedAt

PendingAnswer           jawaban dari notifikasi atau widget
- cardID
- answer
- answeredAt
- surface
```

App utama mengosongkan kedua antrian saat dibuka, atau saat background task
berjalan.

### 15D.2 Pemrosesan antrian harus tahan gagal

Proses **satu entri pada satu waktu**, dan hapus dari antrian **setelah**
tersimpan, bukan sebelum.

```
BENAR : baca entri -> simpan ke SwiftData -> hapus dari antrian
SALAH : baca semua -> kosongkan antrian -> simpan satu per satu
```

Pola kedua kehilangan data bila app crash di tengah proses.

### 15D.3 Aturan tanggal

Semua perhitungan tanggal melewati `LeitnerScheduler`. Tidak ada view,
extension, atau service lain yang menghitung `nextReviewAt` sendiri.

| Aturan | Sebab |
|---|---|
| Normalisasi ke `Calendar.startOfDay` | "Jatuh tempo besok" harus berarti awal hari, bukan jam acak |
| Simpan dalam UTC | Perjalanan lintas zona waktu tidak menggeser jadwal |
| Bandingkan lewat `Calendar`, bukan `Date` langsung | `Date()` menyimpan detik; "hari yang sama" bukan "waktu yang sama" |
| Selalu kalikan `TimeScale.current.unit` | Satu tempat yang lupa akan merusak seluruh interval |

Bila ada dua tempat berbeda yang menghitung tanggal, keduanya akan menyimpang
cepat atau lambat.

### 15D.4 Satu fungsi untuk memproses jawaban

Jawaban datang dari tiga permukaan. Bila masing-masing punya logikanya sendiri,
ketiganya akan menyimpang.

Semua memanggil fungsi yang sama:

```
recordAnswer(cardID:result:surface:isScheduled:)
```

Fungsi ini yang menulis `ReviewLog`, menggeser `leitnerBox`, dan menghitung
`nextReviewAt`. Tidak ada jalur lain.

### 15D.5 State kartu eksplisit

Jangan menyimpulkan keadaan kartu dari kombinasi field. Gunakan enum:

```
CardState
- pending       baru dibuat, menunggu konfirmasi user
- active        sedang dalam siklus review
- rejected      dibuang user, disimpan untuk analisis kualitas
- superseded    diganti kartu baru (lihat 8B.3)
- snoozed       ditunda user, lihat 15E.5
```

### 15D.6 Aturan hapus catatan

| Yang dihapus | Yang terjadi |
|---|---|
| Catatan | Seluruh kartunya ikut terhapus |
| `ReviewLog` | **Tidak dihapus** — dianonimkan, `cardID` diganti penanda |

Alasan `ReviewLog` dipertahankan: agent membutuhkan riwayat pola lupa per
topik. Menghapusnya berarti kehilangan kemampuan mendeteksi kelemahan yang
sudah terkumpul berminggu-minggu.

Sebelum menghapus, tampilkan konfirmasi yang menyebut jumlah kartu yang akan
ikut hilang.

**Hapus satu kartu saja** juga harus tersedia, tanpa menghapus catatannya.

### 15D.7 Invarian yang dicek di debug build

Tulis `assertInvariants()` yang dipanggil setelah setiap operasi tulis, aktif
hanya di `#if DEBUG`:

| Invarian |
|---|
| `leitnerBox` selalu antara 1 dan 5 |
| Multiple choice punya tepat satu jawaban benar |
| Jawaban benar selalu ada di dalam `options` |
| Multiple choice punya minimal 3 opsi |
| `nextReviewAt` tidak pernah di masa lalu setelah kartu direview |
| Kartu `active` selalu punya `nextReviewAt` |
| Bahasa kartu sama dengan bahasa catatan induknya |

Bug ketahuan saat terjadi, bukan tiga hari kemudian dengan gejala yang
membingungkan.

Invarian "setiap `Card` memiliki `Note` induk" dicabut sejak sinkron iCloud
(15J.5). Kartu bisa tiba lebih dulu dari catatannya, jadi kartu tanpa induk
kini keadaan sesaat yang sah, dan trap di debug akan menjatuhkan app di
tengah sinkron.

---

## 15E. Kelancaran pengalaman pakai

### 15E.1 Menyimpan harus terasa instan

Capture agent dengan beberapa tool call dapat memakan 10-20 detik. Bila user
menunggu selama itu setiap kali menyimpan, ia akan berhenti menyimpan.

**Keputusan: proses di background.**

```
User tap capture
   |
Teks langsung tersimpan sebagai Note (tanpa kartu)
   |
Konfirmasi cepat tampil: "Tersimpan"     <- di bawah 1 detik
   |
CaptureAgent berjalan di background
   |
Kartu siap -> notifikasi ringan: "3 kartu siap dari catatanmu"
```

Dari sisi user, menyimpan terasa seketika. Kartu muncul belakangan.

**Konsekuensi:** `Note` dapat berada dalam keadaan "belum diproses". Layar utama
menampilkan penanda kecil untuk catatan yang kartunya masih dibuat.

Bila proses gagal, catatan tetap ada dengan teksnya. Tawarkan proses ulang.

### 15E.2 Hari pertama tidak boleh kosong

Layar kosong saat pertama membuka app membuat user menutupnya dan lupa.

Sediakan 3-4 catatan contoh yang sudah memiliki kartu, sehingga user dapat
langsung mencoba alur review sebelum menyimpan apa pun. Beri penanda "contoh"
dan tombol hapus semua.

### 15E.3 Umpan balik saat menjawab harus seketika

Tampilkan benar atau salah **sebelum** menyentuh penyimpanan. Jeda setengah
detik pun terasa mengganggu di notifikasi.

```
BENAR : tampilkan hasil -> tulis ke antrian
SALAH : tulis ke antrian -> tunggu selesai -> tampilkan hasil
```

### 15E.4 Tumpukan tidak boleh menakutkan

Bila user tidak membuka app seminggu, dapat terkumpul 60 kartu jatuh tempo.
Angka sebesar itu membuat orang menyerah sebelum mulai.

**Penanganan:**

| Aturan |
|---|
| Jangan tampilkan jumlah total yang menakutkan di layar utama |
| Tampilkan "beberapa kartu siap" bila melebihi 20 |
| Agent menyebar tumpukan ke beberapa hari, bukan menagih sekaligus |
| Batas per sesi tetap berlaku meski tumpukan besar |

Ini terkait skenario 8B.6, tetapi untuk kasus menumpuk karena tidak dibuka,
bukan karena banyak menyimpan.

### 15E.5 Kartu yang tersangkut butuh jalan keluar

Kartu yang salah terus lima kali akan membuat user frustrasi setiap melihatnya.

Sediakan opsi:

| Opsi | Efek |
|---|---|
| Tunda seminggu | `CardState.snoozed`, tidak muncul sampai waktunya |
| Belum siap belajar ini | Seluruh kartu setopik ditunda |
| Kartu ini kurang bagus | `CardState.rejected`, jadi sinyal kualitas |

Agent juga dapat menawarkan menyusun ulang pertanyaannya (skenario 8B.3).

---

## 15F. Kinerja

| Aturan | Sebab |
|---|---|
| Semua pekerjaan berat di luar main thread | OCR, pemanggilan model, dan perhitungan kemiripan akan membekukan UI |
| Query SwiftData dengan pagination | Memuat 2.000 catatan sekaligus membuat app lambat |
| Cek `SystemLanguageModel.availability` sekali saat app mulai | Jangan panggil di setiap view |
| Sertakan isi kartu di `userInfo` notifikasi | Extension tidak boleh mencari sendiri ke database |
| Maksimal 64 notifikasi terjadwal | Batas iOS. Jadwalkan harian, jangan sebulan sekaligus |
| Batasi ukuran teks yang dikirim ke model | Lihat 15G |

Swift 6 dengan strict concurrency akan memaksa pemikiran soal thread. Ini
membantu, bukan menghambat.

---

## 15G. Menangani teks panjang

Context window model on-device terbatas. Mengirim teks terlalu panjang
menghasilkan output buruk atau kegagalan.

### 15G.1 Perlakuan menurut panjang

| Panjang | Perlakuan |
|---|---|
| Di bawah 100 kata | Tetap coba **1 kartu**. Verifier yang menentukan layak atau tidak |
| 100 - 2.000 kata | Kirim utuh. Ini rentang ideal |
| 2.000 - 6.000 kata | Potong jadi beberapa bagian, proses berurutan |
| Di atas 6.000 kata | Ambil bagian terpadat, beri tahu user bahwa sebagian dilewati |

**Revisi (3 September 2026).** Sebelumnya materi di bawah 100 kata langsung
dilewati dengan alasan model akan mengarang. Penjaganya sekarang Verifier,
bukan hitungan kata: aturan "jawaban kartu harus ada di teks sumber" (bagian
17) sudah menyaring karangan dari materi tipis. Jadi tetap coba satu kartu,
dan bila tersaring, simpan catatannya lalu tawarkan kartu manual seperti
biasa.

### 15G.2 Aturan pemotongan

| Aturan | Sebab |
|---|---|
| Potong di batas paragraf | Memotong di tengah kalimat merusak makna |
| Sertakan satu paragraf sebelumnya sebagai konteks | Bagian kedua sering merujuk ke bagian pertama |
| Maksimal 3 bagian per catatan | Lebih dari itu, kartunya terlalu banyak |
| Batasi 2 kartu per bagian | Total tetap dalam batas 5 per catatan |

### 15G.3 Deduplikasi setelah penggabungan

Bagian yang diproses terpisah dapat menghasilkan kartu yang mirip untuk konsep
yang muncul di lebih dari satu bagian.

Setelah semua bagian selesai, jalankan pemeriksaan kemiripan antar kartu
menggunakan `SimilarityService`. Kartu dengan kemiripan di atas ambang tertentu
digabung atau salah satunya dibuang.

Ini dilakukan di kode, bukan oleh model.

### 15G.4 Percakapan multi-turn yang panjang

Bila sesi AI Mode berisi banyak giliran (lihat 3.5), gabungkan penanganan:

1. Pisahkan per giliran menggunakan penanda `[Q]` dan `[A]`
2. Kelompokkan giliran yang setopik
3. Proses tiap kelompok sebagai satu bagian
4. Giliran yang tidak berhubungan disimpan sebagai catatan terpisah

---

## 15H. Logging

Tiga jenis log dengan tujuan berbeda. Jangan dicampur.

### 15H.1 Log teknis

Menggunakan `OSLog`, bukan `print()`.

```swift
import OSLog

enum AppLog {
    static let capture   = Logger(subsystem: subsystem, category: "capture")
    static let agent     = Logger(subsystem: subsystem, category: "agent")
    static let scheduler = Logger(subsystem: subsystem, category: "scheduler")
    static let queue     = Logger(subsystem: subsystem, category: "queue")
    static let notif     = Logger(subsystem: subsystem, category: "notification")
    static let verifier  = Logger(subsystem: subsystem, category: "verifier")

    private static let subsystem = "com.fitrimaharani.meboost"
}

AppLog.queue.debug("Drained \(count) entries")
AppLog.capture.error("OCR failed: \(error.localizedDescription)")
```

**Level yang dipakai:**

| Level | Untuk | Tersimpan |
|---|---|---|
| `.debug` | Detail pengembangan | Tidak, hanya saat dipantau langsung |
| `.info` | Peristiwa normal | Sementara |
| `.notice` | Peristiwa penting (catatan tersimpan, kartu dibuat) | Ya |
| `.error` | Kegagalan yang tertangani | Ya |
| `.fault` | Kondisi yang seharusnya mustahil | Ya |

Gunakan `.notice` untuk peristiwa yang perlu dilihat kembali setelah kejadian.
`.debug` hilang begitu sesi berakhir.

### 15H.2 Trace agent

Disimpan di database, bukan sekadar dicetak. Ini yang menjadi sumber data
`TraceView` dan bahan demo.

```
AgentTrace
- id, createdAt
- agentType (capture / schedule)
- noteID (opsional)
- steps [TraceStep]
- durationMs
- outcome (success / partial / failed)

TraceStep
- order
- kind (planning / toolCall / reflection / output)
- toolName (bila toolCall)
- summary           ringkasan singkat, bukan transkrip penuh
```

Sumbernya `session.transcript`. **Jangan simpan transkrip mentah seluruhnya** —
ukurannya besar dan sebagian besar tidak berguna. Simpan ringkasannya.

Batasi penyimpanan trace: simpan 50 terakhir, hapus yang lebih lama. Kecuali
trace yang ditandai untuk demo.

### 15H.3 Cara memantau log

Tiga cara, masing-masing untuk situasi berbeda.

**Console.app di Mac** — paling berguna saat pengembangan.

```
Colok iPhone -> buka Console.app -> pilih device
Filter: subsystem:com.fitrimaharani.meboost
```

Real-time, dapat difilter per kategori, dan menangkap log dari **semua target**
termasuk extension. Ini satu-satunya cara melihat log Share Extension dan
Notification Extension, karena keduanya tidak berjalan di bawah debugger Xcode.

**Xcode console** — otomatis muncul saat app dijalankan dari Xcode. Praktis,
tetapi hanya menangkap app utama dan hilang saat app berhenti.

**Log viewer di dalam app** — yang paling sering dilupakan, padahal paling
berguna untuk kasus ini.

Banyak masalah pada app ini muncul saat perangkat tidak tercolok ke Mac:
background task yang tidak berjalan, notifikasi yang tidak muncul, antrian yang
tidak terproses. Tanpa log viewer, kejadian itu tidak dapat ditelusuri.

`OSLogStore` memungkinkan app membaca lognya sendiri:

```swift
let store = try OSLogStore(scope: .currentProcessIdentifier)
let position = store.position(timeIntervalSinceLatestBoot: -3600)
let entries = try store.getEntries(at: position)
    .compactMap { $0 as? OSLogEntryLog }
    .filter { $0.subsystem == "com.fitrimaharani.meboost" }
```

**Layar log viewer** (di panel debug):

| Fitur | Kegunaan |
|---|---|
| Filter per kategori | Pisahkan capture, agent, scheduler, queue |
| Filter per level | Sembunyikan debug, tampilkan error saja |
| Rentang waktu | Satu jam terakhir, hari ini, semua |
| Salin ke clipboard | Untuk ditempel ke Claude Code saat mencari bug |
| Bagikan | Kirim log lengkap sebagai file teks |

Fitur salin itu praktis: saat ada bug, salin log dan tempel ke Claude Code
bersama deskripsi masalahnya.

**Aturan penulisan log:**

| Aturan | Sebab |
|---|---|
| Jangan pernah `print()` | Tidak difilter, tidak berkategori, tetap aktif di release |
| Jangan log isi catatan user | Data pribadi tidak boleh masuk log sistem |
| Log ID, bukan konten | `noteID: abc123`, bukan seluruh teksnya |
| Gunakan level yang tepat | `debug` untuk alur normal, `error` untuk kegagalan nyata |
| Log setiap batas antar target | Saat masuk antrian, saat keluar antrian |

Batas antar target adalah tempat bug paling sering bersembunyi. Log di kedua
sisi setiap perpindahan data.

### 15H.4 Log kualitas

Untuk mengukur apakah perubahan instructions membaikkan hasil.

```
QualityLog
- createdAt
- instructionsVersion
- cardsGenerated
- cardsPassedVerifier
- cardsRejectedByUser
- avgManualScore (bila dinilai)
```

**Setiap `Card` menyimpan `instructionsVersion`.** Bila kualitas menurun setelah
perubahan, versi mana yang menghasilkan kartu mana dapat ditelusuri.

Ini satu field kecil dengan nilai besar saat men-debug kualitas.

---

## 15I. Kesiapan demo

### 15I.1 Semua skenario harus dapat dicapai cepat

Setiap skenario di bagian 8B memerlukan kondisi data tertentu. Panel debug
harus memiliki tombol untuk mencapai masing-masing secara langsung.

| Tombol | Menyiapkan |
|---|---|
| Skenario 12 due, batas 3 | Data untuk 8B.1 |
| Skenario salah 3x setopik | Data untuk 8B.2 |
| Skenario kartu gagal 3x | Data untuk 8B.3 |
| Skenario topik lemah + topik dikuasai | Data untuk 8B.4 |
| Skenario flashcard benar, MC salah | Data untuk 8B.9 |

Tanpa ini, saat demo hanya bisa mengatakan "seharusnya agent akan..." tanpa
dapat menunjukkannya.

### 15I.2 Demo harus berjalan tanpa internet

Bila koneksi di tempat presentasi bermasalah, membuka Google AI Mode secara
langsung tidak dapat didemokan.

Siapkan skenario cadangan yang seluruhnya offline: teks materi sudah tersimpan
di clipboard atau di app Notes, lalu diblok dan di-share seperti biasa. Ini justru menjadi poin
kuat: seluruh pemrosesan littlebrain memang berjalan on-device, sehingga demo
tanpa internet bukan keterbatasan melainkan bukti.

### 15I.3 Urutan demo yang disarankan

1. Blok teks materi, Share ke littlebrain — tunjukkan kecepatannya
2. Buka TraceView — tunjukkan **berapa kartu diusulkan versus berapa yang
   lolos Verifier**, lama jalannya, dan versi instructions-nya
3. Simpan materi kedua yang setopik — tunjukkan kartu penghubung muncul
4. Picu notifikasi — jawab tanpa membuka app
5. Panel debug: skenario 8B.2 — tunjukkan agent menurunkan seluruh kelompok,
   termasuk kartu yang belum jatuh tempo. Ini pembeda terkuatnya dari Leitner
   biasa, yang hanya menurunkan kartu yang barusan salah
6. Jalankan ScheduleAgent pada skenario 8B.1 — tunjukkan **alasan per kartu**,
   dan bahwa topik yang sudah dikuasai tidak mendominasi pilihannya

**Langkah 2 dan 6 dulunya berbunyi "tunjukkan urutan tool call" dan
"bandingkan dua trace dengan jumlah tool call berbeda". Keduanya tidak bisa
didemokan lagi** — kedua loop tidak memakai tool sama sekali (17.6), jadi
`toolCalls` selalu kosong. Yang menggantikannya lebih menjelaskan: usulan
versus yang lolos memperlihatkan Verifier bekerja, dan alasan per kartu adalah
seluruh klaim loop 2.

---

## 15J. Ketahanan jangka panjang

### 15J.1 Migrasi SwiftData

Model data akan berubah selama pengembangan. Setelah ada data nyata di
perangkat, perubahan skema yang tidak ditangani akan menghapus seluruh
database saat app dijalankan.

**Aturan:**

| Aturan | Sebab |
|---|---|
| Gunakan `VersionedSchema` sejak awal | Menambahkannya belakangan jauh lebih sulit |
| Setiap field punya nilai default di deklarasinya | Migrasi ringan berjalan otomatis, dan CloudKit menolak field tanpa default (15J.5) |
| Setiap relasi optional | CloudKit menolak relasi yang tidak optional (15J.5) |
| Jangan menghapus atau mengganti nama field sembarangan | Memerlukan migrasi kustom |
| Uji migrasi sebelum memakainya di perangkat pribadi | Kehilangan data uji tidak apa-apa, kehilangan data nyata mengganggu |

Selama tahap 1-6, data masih uji coba sehingga menghapus dan memulai ulang
dapat diterima. Setelah mulai dipakai sehari-hari, perlakukan sebagai data
sungguhan.

### 15J.2 Ekspor data

Catatan dan kartu adalah hasil kerja user. Harus ada cara mengeluarkannya.

Format: JSON, mencakup catatan, kartu, dan riwayat review.

Nilainya bukan hanya untuk user — juga berguna saat pengembangan: ekspor
database yang bermasalah, periksa isinya, atau kirim ke Claude Code untuk
mencari bug.

Impor tidak wajib pada tahap ini.

### 15J.3 Accessibility

Untuk portofolio, ini nilai tambah yang terlihat. Tiga hal yang paling
berdampak:

| Hal | Penerapan |
|---|---|
| Dynamic Type | Pakai `.font(.body)` dan sejenisnya, jangan ukuran tetap |
| VoiceOver | Beri `accessibilityLabel` pada tombol jawaban dan kartu |
| Kontras | Jangan mengandalkan warna saja untuk benar atau salah — sertakan ikon dan teks |

Poin ketiga penting untuk kartu: umpan balik "benar" tidak boleh hanya hijau,
harus ada penanda lain.

### 15J.4 Penanganan error yang terlihat user

Setiap kegagalan harus menghasilkan pesan yang dapat ditindaklanjuti, bukan
sekadar "terjadi kesalahan".

| Kegagalan | Pesan | Tindakan yang ditawarkan |
|---|---|---|
| OCR tidak terbaca | "Teksnya kurang jelas terbaca" | Ketik atau tempel manual |
| Model tidak tersedia | "Apple Intelligence belum aktif" | Buka Settings, atau lanjut mode manual |
| Agent gagal | "Belum berhasil membuat kartu" | Coba lagi, atau buat manual |
| Teks terlalu pendek | "Materinya agak singkat untuk dibuat kartu" | Simpan saja, atau tambah teks |

Aturan: sebutkan apa yang terjadi, lalu tawarkan jalan keluar. Jangan pernah
menyisakan layar tanpa langkah berikutnya.

### 15J.5 Sinkron iCloud

Catatan yang terkumpul berbulan-bulan tidak boleh hilang hanya karena app
dihapus. Sejak 30 September 2026 store disinkronkan ke iCloud milik user.

**Keputusan:** sinkron bawaan SwiftData lewat CloudKit, dengan
`cloudKitDatabase: .private("iCloud.com.fitrimaharani.meboost")` di
`AppSchema.makeContainer()`. Tidak ada server dan tidak ada akun sendiri. Data
masuk ke database privat iCloud user dan memakai kuota iCloud user. Tanpa
login iCloud, store tetap berjalan sebagai store lokal biasa.

Nama container mengikuti bundle ID, sama seperti App Group, karena container
CloudKit tidak bisa diganti nama atau dihapus setelah dibuat.

Ukurannya kecil karena yang disimpan hanya teks, tanpa gambar. Screenshot
tidak ikut, hanya hasil OCR-nya. Satu catatan panjang beserta terjemahan dan
kartunya sekitar 15 KB, jadi tiga catatan sehari selama setahun sekitar 16 MB.

**Syarat dari CloudKit.** Pelanggaran ditolak saat store dibuka, bukan saat
build, dan di perangkat hasilnya layar error penyimpanan:

| Syarat | Penerapan |
|---|---|
| Setiap atribut punya default di deklarasinya | Semua field di `Note`, `Card`, `ReviewLog`, `AgentTrace` |
| Setiap relasi optional | `Note.storedCards` dan `Card.storedReviewLogs` optional; `cards` dan `reviewLogs` tetap non-optional sebagai computed property, jadi pemanggil tidak berubah |
| Tanpa `@Attribute(.unique)` | Memang tidak dipakai |

`CloudSyncTests` membuka store dengan CloudKit persis seperti app, jadi field
baru tanpa default langsung gagal di test. Migrasi dari store lama diuji di
simulator: 3 catatan dan 6 kartu tetap utuh dan tetap terhubung.

**Yang berubah karena sinkron:**

| Hal | Sebelum | Sesudah | Sebab |
|---|---|---|---|
| Kartu tanpa catatan | Dihapus saat app dibuka | Dihapus setelah seminggu tanpa induk di perangkat itu | Kartu bisa tiba sebelum catatannya; menghapusnya saat itu berarti menghapusnya di semua perangkat |
| Invarian "setiap `Card` punya `Note`" | Dicek di debug | Dicabut (15D.7) | Sesaat salah selama sinkron |
| Catatan contoh | Diisi sekali ke store kosong | Sama, ditambah pembersihan salinan dobel yang menyimpan salinan tertua | Instal ulang atau perangkat kedua mengisi contoh sebelum iCloud mengirim yang lama |
| Store in-memory di test | `.automatic` | `.none` | Begitu entitlement ada, `.automatic` ikut menyalakan CloudKit di setiap store test |

**Batas yang diterima, belum ditangani:**

- Pengingat dijadwalkan per perangkat. Punya iPhone dan iPad berarti
  notifikasi muncul di keduanya.
- Catatan dari sebelum 17.1 bisa punya `modelText` kosong. Bila catatan
  seperti itu tiba lebih dulu dari kartunya dan app dibuka tepat saat itu,
  `processPending` bisa membuatkan kartu baru. Akibatnya kartu dobel, bukan
  kartu hilang.
- `rebalanceUntouched` bisa mengubah format kartu yang riwayat reviewnya
  belum tiba.
- Contoh yang sudah dihapus user muncul lagi, di semua perangkat, setelah
  app diinstal ulang. Perilaku ini sama seperti sebelum sinkron, hanya kini
  ikut menyebar.

**Di luar kode:**

1. Container harus terdaftar di akun developer. Entitlement sudah ditulis;
   di Xcode, Signing & Capabilities target littlebrain, pastikan iCloud
   (CloudKit) dengan container di atas dan Push Notifications tidak merah.
2. Build dari Xcode memakai environment Development. Sebelum TestFlight atau
   App Store, skema harus di-deploy ke Production di CloudKit Console. Tanpa
   itu, sinkron di build rilis gagal.

---

## 16. Aturan koding

**Arsitektur**
- Services membungkus framework Apple; tools memanggil services
- Tools menghitung, model menginterpretasi
- Interval Leitner dihitung di `LeitnerScheduler`, tidak pernah oleh model
- Akses model selalu lewat `AgentProvider`, tidak pernah langsung
- Semua extension berbagi data lewat App Groups, bukan duplikasi state

**Output model**
- Selalu `@Generable`, jangan parsing teks bebas
- Selalu lewat Verifier sebelum sampai ke UI
- `@Guide` description harus spesifik dan menyebut batas nilai

**Ketahanan**
- Cek `SystemLanguageModel.default.availability` sebelum tiap sesi
- Tanpa tool di kedua loop; kalau suatu saat ditawarkan lagi, batasi maksimal
  6 per sesi dan pastikan keluarannya berbahasa model (17.5, 17.6)
- Batasi kartu maksimal 5 per catatan
- Batasi notifikasi maksimal 3 per hari
- **Tidak boleh ada jalan buntu.** Setiap catatan tersimpan harus menghasilkan
  sesuatu, meski hanya teks mentah tanpa kartu

**Human-centered**
- Ringkasan dapat disunting
- Kartu dapat dibuang; ada tombol "kartu ini kurang bagus"
- User dapat menunda atau melewati review tanpa konsekuensi
- **Tanpa streak, tanpa skor menurun, tanpa rasa bersalah** — mekanisme tekanan
  justru membuat user berhenti
- Setiap kartu menautkan ke bagian sumbernya
  - Sejak 14 September 2026 nama materinya tercetak kecil di bawah
    pertanyaan, di ketiga permukaan tempat kartu dijawab: review di app,
    notifikasi, dan widget (di widget ikut baris "Kotak N", karena widget
    kecil tidak punya sisa tinggi). Notifikasi dan widget membawanya di
    payload masing-masing — extension tidak boleh membuka store (15D.1), jadi
    nama materi ikut dikirim, bukan dicari. Keduanya opsional supaya
    notifikasi dan snapshot yang sudah terlanjur ditulis versi sebelumnya
    tetap terbaca.
- Setelah jawaban salah, tampilkan jawaban benar **dan** penjelasan singkat

**Bahasa**
- UI dan output ke user: Bahasa Indonesia santai
- Komentar kode: Inggris
- Instructions model: coba Inggris dulu, output tetap minta Indonesia

---

## 17. Verifikasi (guardrail)

### 17.1 Jangkar pemeriksaan

Aturan nomor 1 di bawah mencocokkan jawaban kartu ke teks sumber. Sejak materi
Indonesia diterjemahkan lebih dulu (3B.2), "teks sumber" perlu ditegaskan:

**Yang dicocokkan adalah materi dalam semua bahasa yang kita punya**:
`modelText` (terjemahan Inggris yang dibaca model), `rawText` (tulisan asli
user), dan terjemahan `modelText` kembali ke bahasa kartu.

Versi pertama aturan ini hanya memakai `modelText`, dengan alasan yang
kedengaran benar: kartu lahir dari teks yang dibaca model, jadi ke situlah
kartu dicocokkan. Alasannya salah arah. **Kartu ditulis dalam bahasa user,
bukan bahasa model.** Aturan nomor 1 mencocokkan kata, dan kata tidak selamat
melewati terjemahan.

Akibatnya persis kebalikan dari yang dimaksud: setiap kartu Indonesia yang
benar dibuang karena tidak satu pun katanya ada di teks Inggris, dan satu-
satunya kartu yang lolos adalah kartu yang kebetulan ditulis model dalam
bahasa Inggris. **Verifier menyaring justru ke arah bahasa yang tidak
diinginkan user.** Dari luar ini terlihat seperti model mengabaikan perintah
bahasa — padahal modelnya benar sejak awal.

Diukur di perangkat, tiga kartu Indonesia yang benar dan dua kartu karangan:

| Jangkar | Kartu benar lolos | Kartu karangan lolos |
|---|---|---|
| `modelText` saja (versi lama) | **0 dari 3** | 0 dari 2 |
| `rawText` saja | 1 dari 3 | 0 dari 2 |
| `modelText` + `rawText` | 1 dari 3 | 0 dari 2 |
| **Materi dalam kedua bahasa** | **3 dari 3** | **0 dari 2** |

`rawText` saja tidak cukup, dan alasannya menarik: user menulis "Reference
type seperti class", sementara model menulis "Jenis referensi seperti kelas".
Istilah teknis di tulisan user tetap Inggris, sedangkan model
menerjemahkannya. Terjemahan balik `modelText` memakai penerjemah yang sama
untuk kedua arah, jadi kosakatanya cocok.

Biayanya satu terjemahan per catatan, sekitar 0,35 detik.

Konsekuensi yang harus diterima: jaminannya menjadi **"jawaban ada di materi,
dalam salah satu bahasanya"**. Kesalahan terjemahan tidak tertangkap di
lapisan ini. Itu risiko terjemahan, bukan risiko halusinasi, dan penjaganya
berbeda (3B.8).

Pelajaran yang lebih umum, dan yang paling mahal di proyek ini: **guardrail
yang salah kalibrasi tidak terlihat seperti guardrail yang rusak — ia terlihat
seperti model yang bodoh.** Tiga tes terpisah (penerjemah, peringkas, nama
bahasa) semuanya hijau sementara app mengeluarkan kartu Inggris, karena
kegagalannya ada di sambungan antar bagian. Satu tes ujung-ke-ujung
(`indonesianMaterialProducesIndonesianCards`) menangkapnya langsung.

### 17.2 Bukti kenapa aturan nomor 1 diperlukan

Diuji di perangkat pada tahap 11. Materi yang diberikan ke model hanya satu
kata:

```
Masukan  : "Router."                                    (7 huruf)
Keluaran : "Router adalah perangkat yang memindahkan paket data antara
            jaringan yang berbeda. Ia menggunakan alamat IP untuk
            menentukan jalur terbaik dan memungkinkan komunikasi antar
            jaringan. Router juga menyediakan layanan tambahan seperti
            firewall, proxy, dan DNS."                  (258 huruf)
```

Tidak ada satu pun fakta itu berasal dari materinya. Alamat IP, jalur
terbaik, firewall, proxy, DNS — semuanya dikarang. Isinya kebetulan benar
secara umum, dan justru itu yang berbahaya: keluarannya terbaca meyakinkan.

Aturan "jawaban harus ada di teks sumber" akan membuang seluruh kartu dari
materi ini, dan itu perilaku yang benar. Catatannya tetap tersimpan, kartunya
dibuat manual (20).

Perhatikan juga bahwa model **tidak menolak** materi sependek itu. Ia selalu
menjawab. Karena itu penjaganya harus di kode, bukan berupa harapan bahwa
model akan tahu diri.

### 17.3 Yang wajib dicek di kode, bukan oleh model

1. **Jawaban kartu harus ada di teks sumber** — jangkarnya materi dalam
   semua bahasa yang kita punya, lihat 17.1; buktinya di 17.2
2. **Bahasa kartu sama dengan bahasa catatan** — dinilai atas tanya + jawab +
   penjelasan sekaligus, lihat 17.4
3. **Ringkasan tidak memuat entitas atau angka di luar teks**
4. **Multiple choice punya tepat satu jawaban benar** dan minimal 3 opsi
5. **Pertanyaan tidak duplikat** dengan kartu lama maupun sesama kartu baru —
   cocok persis, atau tumpang-tindih kata di atas 0,45, lihat 17.4
6. **Jumlah kartu dalam batas** (maksimal 5 per catatan)
7. **Panjang pertanyaan sesuai permukaan** — kartu yang akan dikirim lewat
   notifikasi harus cukup pendek untuk terbaca di banner

Kalau seluruh kartu tersaring, simpan catatan tanpa kartu dan tawarkan user
membuat kartu manual.

### 17.4 Dedup dan bahasa kartu: kenapa bukan SimilarityService

Rencana awal (checklist tahap 14) memakai `SimilarityService` dengan ambang
0,85 terhadap kartu lama dan 0,88 antar kartu baru. Diukur lebih dulu, dan
jalur itu tertutup.

Angka di bawah diukur di simulator iPhone 17. Untuk tumpang-tindih kata itu
tidak jadi soal — hitungannya aritmetika, bukan model, jadi hasilnya sama di
mana pun. Angka embedding dan deteksi bahasa datang dari model NaturalLanguage
dan **perlu dikonfirmasi ulang di perangkat**.

**`NLEmbedding` tidak bisa mengerjakan tugas ini.**

| pasangan pertanyaan | embedding | tumpang-tindih kata |
|---|---|---|
| kembar, Indonesia | `nil` — ditolak | 0,833 |
| sudut lain, Indonesia | `nil` | 0,200 |
| kembar, Inggris | 0,962 | 0,800 |
| sudut lain, Inggris | 0,581 | 0,111 |
| **tak berhubungan, Inggris** | **0,529** | 0,000 |

Dua kegagalan sekaligus. Pertama, embedding Inggris menolak pertanyaan
Indonesia — dan pertanyaan yang cukup pendek untuk lolos penjaga bahasanya
justru diberi skor: "Apa itu Sendable?" versus "Apa itu actor?" keluar
**0,794**, dua kartu yang tidak berhubungan sama sekali. Kedua, bahkan dalam
Bahasa Inggris jarak antara "berhubungan" (0,581) dan "tak berhubungan"
(0,529) cuma 0,05. Pada teks sependek pertanyaan, embedding tidak memisahkan
apa pun.

**Tumpang-tindih kata dipakai, dengan batas yang diakui.**

```
kelompok kartu bagus, Indonesia   0,000-0,167
kelompok kartu bagus, Inggris     0,000-0,333
pasangan kembar sejati            0,286-0,800
```

Bandnya tumpang tindih; tidak ada ambang yang memisahkan sempurna. Nilainya
dipilih berdasarkan **jenis kesalahan yang ditanggung**, bukan ketepatan:
positif palsu menghapus kartu benar tanpa suara, negatif palsu menyisakan
kartu kembar yang user bisa lihat dan hapus sendiri. **0,45** duduk di celah
terlebar, 0,375 sampai 0,500.

Yang tertangkap: pengulangan terang-terangan. Yang lolos: fakta sama yang
ditanya dari sudut lain, sekitar 0,286. Itu batas jujur dari menghitung kata,
dan menembusnya butuh ukuran semantik yang tidak disediakan framework Apple
untuk Bahasa Indonesia.

**Kata tanya dibuang dari perbandingan.** "What happens to RAM when the device
is switched off?" dan "What does adding RAM let a device do?" sama-sama punya
`what` dan `device`, dan tanpa aturan ini dinilai kembar. Kata tanya adalah
cara bertanya, bukan isi pertanyaan — dan justru kata itulah yang membuat lima
kartu ya/tidak terlihat serupa. Daftarnya dipisah dari `stopwords` supaya
aturan nomor 1 yang sudah dikalibrasi tidak ikut bergeser.

**Bahasa kartu dinilai per kartu, bukan per kelompok.** Diukur: gabungan
"1 kartu Indonesia + 2 kartu Inggris" tetap terbaca `id 1.00` — salah. Per
kartu benar di 12 dari 12 kasus. Penilaian memakai tanya + jawab + penjelasan
sekaligus; benar sampai 30 karakter (id 1,00 / en 0,97). Sepuluh kartu
Indonesia yang penuh istilah `Sendable`, `actor`, `MainActor`, `struct` semua
terbaca `id 1.00` dengan Melayu di 0,00, jadi kedua bahasa serumpun itu tidak
tertukar. Kartu yang terlalu pendek untuk dinilai **diloloskan**, bukan
ditebak — tebakan di sini membuang kartu benar, persis kerusakan yang aturan
ini cegah.

**Aturan yang tidak bisa dititipkan ke instructions (ukuran, EVAL.md).**
Dua aturan pindah ke sini setelah instructions gagal menegakkannya:

- `guessableAnswer` — jawaban yang seluruhnya *ya/tidak/benar/salah* (juga
  *yes/no/true/false*) ditolak. Dicocokkan pada jawaban utuh, bukan kata di
  dalamnya, supaya jawaban sungguhan yang memuat kata "tidak" tetap lolos.
- `repeatedOption` — pilihan ganda dengan dua opsi identik ditolak; empat
  opsi yang dua di antaranya sama diam-diam jadi tiga pilihan.

`capture.txt` sempat diberi larangan tegas *"never ask a question that can be
answered yes or no"*. Jalan berikutnya menghasilkan enam kartu semacam itu,
naik dari lima, termasuk pertanyaan yang persis sama dengan yang dilarang.
Instructions dikembalikan; aturannya hidup setelah pindah ke kode. Rata-rata
naik dari 9,5 ke 11,08 dan kartu ya/tidak jadi nol.

**Jawaban yang mengulang pertanyaannya (`answerRepeatsQuestion`).** Cacat
terbanyak setelah kartu ya/tidak hilang: sepertiga kartu di satu jalan.
*"Mengapa transfer memori ke penyimpanan lebih lambat?"* dijawab *"Transfer
memori ke penyimpanan lebih lambat karena prosesnya lebih kompleks"*.

Dikalibrasi pada 21 kartu sungguhan dari empat jalan di perangkat, dilabeli
dengan skor rubrik yang sudah diberikan manual. **Satu angka tidak memisah:**

```
                mengulang       baik
ulang           0,500-1,000   0,000-1,000
```

Tumpang-tindih penuh. Tetapi di antara kartu yang mengulang **0,7 atau
lebih**, pemisahannya total: setiap pengulangan menambah 0 sampai 4 kata
baru, sedangkan satu-satunya kartu baik di sana — sebuah definisi, *"What is
a cache?"* dijawab dengan apa itu cache — menambah 7. Jadi aturannya membaca
keduanya:

> tolak kalau **ulang ≥ 0,7 dan kata baru ≤ 5**

0,7 duduk di celah antara jawaban sungguhan di 0,600 dan pengulangan
terendah di 0,714. Lima duduk di celah antara 4 dan 7, satu langkah dari
pengulangan terburuk alih-alih menempel padanya — alasan yang sama dengan
ambang 0,45 di 17.4: positif palsu membuang kartu benar tanpa bilang apa-apa,
negatif palsu meninggalkan kartu lemah yang bisa dilihat dan dihapus sendiri.

**Batasnya diakui dan dikunci sebagai tes.** *"Bagaimana WiFi menggunakan
gelombang radio?"* dijawab *"Gelombang radio"* cuma mengembalikan separuh
pertanyaan, jadi lolos — padahal pertanyaannya memuat jawabannya sendiri.
Menangkapnya butuh aturan kedua, dan satu titik data tidak membenarkan itu.

**Aturan bahasa diperiksa sebelum aturan nomor 1, dan itu disengaja.** Kartu
berbahasa salah gagal di keduanya. Waktu bug 17.1 terjadi, log berkata
`answerNotInSource` untuk semua kartu — terbaca seperti model yang ngawur.
Kalau log berkata `wrongLanguage`, penyebabnya sudah ada di layar sejak
menit pertama.

### 17.5 Seluruh prompt berbahasa model, bukan cuma materinya

**Aturan:** apa pun yang masuk ke `LanguageModelSession` harus berbahasa
Inggris — materi, konteks, judul catatan lain, semuanya. Model tidak menilai
prompt bagian per bagian.

Ini ditemukan waktu evaluasi tahap 14 pertama kali dijalankan di perangkat.
Delapan dari dua belas kasus tidak menghasilkan kartu sama sekali, dan
semuanya gagal dengan `unsupportedLanguageOrLocale` — pesan yang terbaca
seolah materi penggunanya yang bermasalah.

Materinya tidak bermasalah. Sebelas dari dua belas kasus sampai ke model
sebagai `en` dengan benar. Yang tidak diterjemahkan adalah blok konteks yang
ditempel di depan prompt oleh `CaptureAgent.priorContext`:

```
Related notes the user already has: "…", "…"
```

Judul itu diambil dari `NoteSnapshot.title`, yaitu `Note.displayTitle` — kata
pengguna sendiri, jadi Bahasa Indonesia. Komentar di `NoteStore` sudah menulis
aturannya (*"never sent to the model"*); baris di sebelahnya melanggarnya.

**Ukurannya, dengan mencatat bahasa prompt (panjang + kode bahasa saja):**

```
ctxLang -     1-indonesia-teknis   4 kartu
ctxLang id    2-inggris-teknis     gagal
ctxLang en    3-panjang            3 kartu
ctxLang -     4-sangat-pendek      0 kartu (tersaring Verifier)
ctxLang id    4b, 5, 6, 7, 8, 9, 10  gagal semua
```

Tanpa perkecualian: `ctxLang id` gagal, `en` atau kosong jalan. Diuji terpisah
juga — materi Inggris + satu kalimat judul Indonesia = `unsupportedLanguage`,
sedangkan materi Inggris yang sama tanpa judul itu jalan. Bukan rate limit:
dua belas prompt Inggris identik berturut-turut lolos dua belas-duanya.
`SystemLanguageModel.supportedLanguages` memuat 23 bahasa dan `id` bukan
salah satunya.

**Perbaikannya dua lapis:**

1. Judul diambil dari `modelText` (yang sudah Inggris), bukan `displayTitle`,
   dan hanya dipakai kalau memang terdeteksi Inggris. Catatan yang terlalu
   pendek untuk dinilai tidak dikutip — kehilangan satu petunjuk itu murah,
   mengirim judul yang salah membuang seluruh kartunya.
2. Blok yang sudah dirakit diperiksa sekali lagi; kalau bukan Inggris,
   dibuang seluruhnya. Prompt tanpa konteks tetap menghasilkan kartu — kasus
   1 dan 4 membuktikannya — sedangkan prompt campur bahasa tidak menghasilkan
   apa pun.

Lapis kedua semestinya tak terjangkau. Tetap ada karena harganya satu deteksi
bahasa, sementara yang dicegahnya bukan kartu yang lebih jelek melainkan nol
kartu, dilaporkan sebagai kesalahan pengguna.

**Pelajaran yang sama dengan 17.1, dari sisi lain:** di 17.1 pemeriksaan
dijalankan pada bahasa yang salah; di sini teks yang salah lolos ke tempat
yang cuma menerima satu bahasa. Keduanya lolos karena tidak ada yang pernah
mencatat *bahasa apa* yang sebenarnya lewat. Satu baris log berisi kode
bahasa dan panjang — tanpa isi — langsung menyelesaikan keduanya.

---

### 17.6 Loop 2 tidak memakai tool, dan promptnya tanpa kata pengguna

`schedule.txt` versi lama menyuruh model *"always call both tools"*. Itu tidak
bisa dijalankan, karena dua sebab yang keduanya terukur.

**Pertama, tool loop 2 mengembalikan teks berbahasa pengguna.** `getReviewDue`
mengembalikan pertanyaan kartu, `getRecallHistory` mengembalikan nama topik.
Keduanya masuk transcript, dan 17.5 berlaku persis sama: satu baris yang tidak
terbaca menjatuhkan seluruh permintaan, bukan cuma baris itu.

**Kedua, tool loop 1 sudah membuktikan apa yang terjadi tanpa langit-langit:**
54 panggilan melawan budget 2, karena pesan penolakan budget itu sendiri adalah
hasil tool, jadi tiap penolakan menambah giliran sampai context window meledak.

Jadi keduanya dihitung di kode dan diserahkan sebagai konteks, sama seperti
loop 1. `AgentTrace.toolCalls` untuk loop 2 memang kosong, dan itu jujur.

**Prompt loop 2 tidak memuat satu pun kata pengguna:**

```
Recall over the last 30 days, by topic:
T1: forgotten 3 of 4
T2: forgotten 1 of 6

Cards due, numbered. Choose at most 3, by number.
1. box 2, flashcard, topic T1, overdue 5d
2. box 4, choice, topic T2, overdue 1d
```

Kartu jadi nomor, topik jadi label. **17.5 tidak mungkin terjadi di loop ini,
dalam bahasa apa pun**, dan itu sifat konstruksinya, bukan hasil kehati-hatian
yang bisa lupa. Nomor juga menutup masalah kedua: model 3B yang dimintai UUID
mengembalikan UUID karangan, sedangkan nomor di luar jangkauan itu bukan
apa-apa. Label topik bekerja sama: `T9` yang tidak pernah dibagikan tidak
menurunkan kartu siapa pun.

Alasan pemilihan tetap datang dalam Bahasa Indonesia, karena itu keluaran,
bukan masukan.

**Alasan kembar diganti fakta.** Terukur di perangkat: diminta memilih tiga
kartu, model menulis kalimat yang sama persis tiga kali. Kalimat yang benar
untuk semua kartu bukan bukti untuk satu pun, sedangkan syarat tahap ini
justru "memilih dengan alasan, bukan acak". Pengulangan kedua dan seterusnya
diganti fakta kartu itu sendiri — kotak, lama menunggu, topik — dengan kata
aplikasi sendiri. Bukan karangan: itu persis yang ditunjukkan ke model.

---

### 17.7 Alasan yang cuma mengulang promptnya bukan alasan

Loop 2 menuliskan alasan per kartu, dan alasan itu dilihat pengguna. Dua kali
terukur di perangkat bahwa yang keluar bukan alasan:

**Pertama, kalimat yang sama untuk semua kartu.** Diminta memilih tiga, model
menulis satu kalimat identik tiga kali. Kalimat yang benar untuk semua kartu
bukan bukti untuk satu pun.

**Kedua, dan lebih buruk, prompt-nya disalin balik:**

```
Card T5 overdue 0d. Topic T5 forgotten 16 of 20. Box 5, flashcard, topic T5.
```

Dua cacat dalam satu kalimat. `T5` label internal yang tidak berarti apa-apa
bagi pengguna, dan kartunya sebenarnya ada di **kotak 4**, bukan 5 — model
membacakan ulang masukan alih-alih membacanya.

**Keduanya diperbaiki dengan mengganti, bukan menambal.** Kalimat yang memuat
label topik diganti seluruhnya dengan fakta kartu itu sendiri — kotak, lama
menunggu, topik — dengan kata aplikasi sendiri. Menambal labelnya saja tidak
cukup: angka di sebelahnya tidak bisa dipercaya karena sebab yang sama.
Pengulangan kalimat diperlakukan sama.

Hasilnya di perangkat, setelah perbaikan:

```
1. [leitner]      Card ini di kotak yang lebih rendah dan sudah lama tidak diperiksa
2. [perangkat]    Kotak 5, menunggu 7 hari, topik perangkat.
3. [fotosintesis] Kotak 4, menunggu 2 hari, topik fotosintesis.
```

Baris pertama dari model, dua sisanya dari aplikasi. Yang mana pun, tidak ada
label bocor dan tidak ada angka salah.

**Aturan tanggal ikut terbongkar di sini.** Prompt menghitung "overdue" dengan
86.400 detik tetap sementara kalimat fakta memakai `TimeScale.current.unit`.
Di mode debug keduanya berselisih 1.440 kali: prompt bilang "overdue 0d" untuk
kartu yang kalimatnya menyebut "menunggu 15.840 hari". Sekarang keduanya lewat
`TimeScale` seperti yang sudah diwajibkan 15D.3.

---

### 17.8 App Intents: antrean, bukan SwiftData

Intent boleh dijalankan saat aplikasi tidak hidup. Sistem meluncurkannya di
latar, dan boleh memotong peluncuran itu kapan saja. Maka aturan yang sama
dengan extension berlaku, walau alasannya berbeda: `SaveNoteIntent` dan
`AnswerCardIntent` **menulis ke antrean App Group**, bukan ke SwiftData.
Menulis antrean itu milidetik; menyimpan catatan lalu menjalankan
CaptureAgent puluhan detik, dan yang kedua tidak dijamin selesai.

Konsekuensinya harus jujur di kalimat yang diucapkan Siri: *"Tersimpan.
Kartunya dibuat begitu littlebrain terbuka."* — bukan "kartunya sudah jadi".

**Satu container, bukan satu per intent.** `AppContainer.shared` dipakai
bersama aplikasi dan seluruh intent. Membuka container baru tiap intent
berarti dua cache bebas atas berkas yang sama, dan catatan yang baru disimpan
lewat Siri tidak ada saat aplikasi melihat.

**Nama aplikasi wajib ada di tiap frasa.** `\(.applicationName)` bukan
tempelan: frasa tanpa itu ditolak saat registrasi, diam-diam, dan
shortcut-nya tidak pernah menyala. Tidak bisa diuji dari kode — `AppShortcut`
sengaja tidak membuka frasanya saat runtime, karena frasa dikompilasi jadi
metadata — jadi yang menegakkannya adalah pemroses metadata App Intents milik
Xcode saat build.

**Siri bersuara.** `SearchNotesIntent` menyebut jumlah dan judul, tidak pernah
isi catatan. Aturan 16 melarang mencatat isi; membacakannya keras-keras di
ruangan berisi orang lain lebih buruk daripada mencatatnya.

**Batas simulator yang ikut ketahuan.** `NLEmbedding` model kalimat Inggris
adalah aset on-demand yang sering tidak ada di simulator sama sekali —
*"Unable to locate Asset for sentence embedding model for local en"*.
`SimilarityTests` sudah melewati diri sendiri kalau begitu; `AgentToolTests`
dulu tidak, jadi dua tesnya gagal karena aset yang hilang, bukan karena
tool-nya salah. Sekarang keduanya memakai penjaga yang sama.

---

### 17.9 "Kartunya tidak lolos pemeriksaan" adalah jalan buntu

Ditemukan pada pemakaian sungguhan pertama, bukan oleh tes: teks di-share,
dua puluh detik menunggu, lalu satu kalimat yang tidak menyebut sebab apa pun
dan tidak menawarkan langkah apa pun. Komentar di kodenya sendiri sudah
menuliskan aturannya — *"Never a bare failure — each names what they can do
next (20)"* — dan kode di bawahnya melanggarnya.

**Dua situasi berbeda tertumpuk jadi satu.** `Outcome.skipped` didokumentasikan
sebagai *"model membacanya dan memutuskan tidak layak diingat — bukan
kegagalan"*, tetapi jalur "Verifier membuang semua kartu" ikut memakainya.
Dari luar keduanya terlihat sama, padahal responsnya berlawanan: yang satu
penilaian yang perlu diterima, yang satu penjaga yang bisa disiasati. Sekarang
`allRejected` berdiri sendiri.

**Verifier mengembalikan sebabnya, bukan cuma jumlahnya.** `review` memberi
`Verdict` berisi hitungan penolakan; `dominant` memilih sebab yang membuang
kartu terbanyak, dengan pemecah seri tetap supaya batch yang sama selalu
melaporkan sebab yang sama. `accept` tetap ada untuk pemanggil yang cuma
peduli apa yang selamat.

**Tiap sebab punya kalimatnya sendiri**, dan semuanya berakhir di satu tempat
yang nyata:

```
Jawaban yang dibuat model tidak ada di materinya. Catatannya tetap
tersimpan — buka dan tap Tambah kartu untuk membuatnya sendiri.
```

"Tambah kartu" memang ada dan satu ketukan jauhnya di layar catatan, jadi
menunjuknya bukan hiburan melainkan jalan keluarnya.

**Diuji untuk seluruh `Rejection.allCases`**, jadi aturan yang ditambahkan
nanti tidak bisa diam-diam kembali jadi jalan buntu.

---

### 17.10 Penjaga yang benar tetap bisa menghasilkan nol kartu

Ditemukan dari pemakaian sungguhan, dengan materi tentang Sentry sepanjang
3.002 huruf. Model membuat tiga kartu, ketiganya berjawaban ya/tidak,
`guessableAnswer` membuang ketiganya, dan pengguna mendapat nol dari dua ribu
kata. **Penjaganya benar dan hasilnya tetap salah.**

Diagram Loop 1 sudah menuliskan jawabannya sejak awal — `"result not ok" ->
ulang` — dan tidak pernah dikerjakan. Sekarang dikerjakan: kalau seluruh kartu
gugur karena sebab yang bisa diperbaiki model, keluhannya diserahkan kembali
kepada model dalam bahasa Inggris, satu kali.

**Keluhan, bukan aturan baru.** Menambahkan larangan ke `capture.txt` sudah
diukur tidak mengubah apa pun (EVAL.md, percobaan 1): larangan kartu ya/tidak
sudah ada di berkas itu sejak awal, dan jalan setelah dipertegas justru
menghasilkan enam. Yang berbeda di sini adalah model diberi tahu apa yang baru
saja *dia* lakukan, bukan aturan umum yang harus diingatnya.

**Diukur, lima jalan pada materi asli itu:**

```
sebelum   0 kartu (satu jalan yang diukur)
sesudah   2, 2, 1, 1, 0 kartu
```

Dan satu jalan memperlihatkan mekanismenya bekerja utuh:

```
Rejected 3 card(s): answerRepeatsQuestion
Capture retrying after answerRepeatsQuestion
Rejected 2 card(s): guessableAnswer
proposed=7 saved=2
```

Tanpa percobaan kedua, jalan itu nol kartu. Dengan percobaan kedua, dua kartu
yang layak.

**Sekali, bukan sampai berhasil.** Percobaan kedua memakan belasan detik lagi,
dan `duplicateOfExisting` maupun `overCardLimit` tidak akan berubah berapa kali
pun diulang — keduanya tidak punya kalimat perbaikan, jadi tidak memicu ulangan.

**Tes yang menuntut angka pasti dari model ikut diperbaiki.** Dua tes menuntut
"tepat 3 kartu" dan "ringkasan tidak sama dengan materi", lalu memerah pada
jalan yang sebenarnya wajar. `schedule.txt` sendiri berkata *"It is fine to
send fewer"*. Kualitas yang berbeda tiap jalan adalah urusan evaluasi yang
menggabungkan banyak jalan (15C.4), bukan urusan suite yang jadi merah karena
satu lemparan dadu — suite yang sering merah tanpa sebab mengajari orang
mengabaikan warnanya.

---

### 17.11 Satu berita, dua panjang

Perbaikan jalan buntu 17.9 hampir membuat masalah baru. Kalimat yang menyebut
sebab **dan** jalan keluarnya ditulis untuk layar catatan, tetapi satu-satunya
tempat ia muncul adalah subjudul di daftar catatan — empat baris di bawah satu
judul, menenggelamkan setiap catatan lain di layar.

Lebih buruk lagi: **layar catatan tidak pernah menampilkan hasilnya sama
sekali.** Catatan yang gagal membuahkan kartu membuka ke bagian "Kartu" yang
kosong tanpa penjelasan di mana pun. Kalimat "buka dan tap Tambah kartu"
menunjuk ke layar yang tidak memuat kalimat itu.

Sekarang:

| tempat | isi |
|---|---|
| Daftar catatan | sebabnya saja, satu baris |
| Layar catatan | sebab + jalan keluarnya, di atas ringkasan |

Diuji supaya keduanya tidak berpisah: sebab yang muncul di daftar wajib jadi
awalan persis dari kalimat panjang, jadi memperbaiki salah satunya tidak bisa
diam-diam membuat keduanya berbeda.

**Yang awalnya tidak bisa ditangkap kode.** Pada materi Kubernetes, satu
jalan menghasilkan kartu yang faktanya terbalik: *"Apa unit terbesar yang
dikelola Kubernetes?"* dijawab *"Pod"*, padahal materinya menyebut Pod sebagai
yang **terkecil**. Semua aturan waktu itu meloloskannya — "Pod" memang ada di
materi, dan tahu arah perbandingannya berarti memahami Kubernetes.

Yang akhirnya menolaknya bukan pemahaman, tapi bentuk pertanyaannya:
superlatif bisa dibalik. Ganti "terbesar" jadi "terkecil" dan jawaban mana pun
kelihatan sama masuk akalnya, jadi kartu seperti itu tidak layak dipertahankan
apa pun faktanya. Itu `reversibleComparison` di Verifier, dan kalimat Pod ini
ada persis di tesnya. Sisanya tetap batas yang sama dengan 17.5: kesalahan
fakta yang bentuknya tidak bisa dibalik masih lolos, karena Verifier menjaga
bentuk, bukan kebenaran.

---

### 17.12 Dua daftar "saat app dibuka" yang berbeda isinya

Dilaporkan sebagai *"kok gak otomatis bikin kartu, aku harus masuk ke
catatannya dulu"*, dan memang begitu adanya.

`HomeView` punya dua jalur yang menangani kedatangan: `.task`, yang menyala
sekali saat layar pertama muncul, dan `onChange(of: scenePhase)`, yang menyala
tiap kali app kembali ke depan sesudahnya. **Yang kedua itulah jalur biasa**,
bukan yang langka: share dari Safari meninggalkan app di latar, jadi kembali
ke app menjalankan yang kedua dan bukan yang pertama.

`CaptureCoordinator.processPending` ada di daftar pertama dan tidak ada di
daftar kedua. Akibatnya teks yang di-share ke app yang sedang hidup dikuras
dari antrean menjadi catatan, lalu **berhenti di situ** — catatan tanpa kartu,
tanpa proses berjalan, dan tak bisa dibedakan dari yang gagal. Baru mulai
setelah ada yang membuat layarnya muncul dari awal lagi.

**Perbaikannya bukan menambah satu baris ke daftar kedua**, karena dua daftar
yang sama isinya akan berbeda lagi lain kali. Keduanya sekarang memanggil satu
fungsi `comeForward()`. Yang tetap di `.task` cuma penyemaian catatan contoh,
karena itu milik peluncuran pertama, bukan milik tiap kembali dari latar.

**Batas yang disengaja:** kartu tidak pernah dibuat tanpa app dibuka sama
sekali. Share Extension tidak boleh membuka `ModelContainer` (15D.1) dan satu
panggilan model makan puluhan detik, jauh melebihi umur sebuah extension.
"Otomatis" di sini berarti "begitu app dibuka, tanpa kamu menyentuh apa pun" —
dan itu memang yang sekarang terjadi.

---

### 17.13 Jalan keluar yang hilang begitu app ditutup

Catatan yang kartunya gugur semua punya dua jalan keluar di layar: "Tambah
kartu" untuk membuatnya sendiri, dan "Coba lagi" untuk meminta model sekali
lagi. Yang kedua **tidak pernah muncul** untuk kasus itu, dan yang muncul pun
hilang begitu app ditutup.

Dua sebab, keduanya sama-sama merugikan:

- Tawaran "Coba lagi" mensyaratkan `lastOutcome == .failed`. Kartu yang gugur
  di Verifier bukan `.failed`, jadi satu-satunya cara keluar adalah menghapus
  catatannya lalu membagikan teksnya lagi.
- `lastOutcome` hidup di memori. Sesudah app diluncurkan ulang, catatan yang
  gagal tidak punya kartu, tidak punya sebab di layar, dan tidak punya tombol
  apa pun. Pemulihannya bergantung pada keadaan yang tidak selamat dari
  ditutupnya app.

**Sinyal yang tahan lama adalah catatannya sendiri.** Catatan tanpa kartu
adalah catatan yang belum dipenuhi aplikasinya, apa pun sebabnya dan apakah
sebabnya masih diingat atau tidak. Itu yang sekarang menentukan tawarannya.

**Dan meminta ulang memang sering jawabannya.** Diukur: materi yang sama
menghasilkan 0, 1, 2, 2, dan 1 kartu pada lima jalan. Percobaan kedua bukan
harapan kosong, melainkan lemparan dadu berikutnya pada dadu yang sudah
diketahui berat sebelahnya. Tetap disengaja — geser untuk "Coba lagi", atau
tombol di layar catatan — tidak pernah otomatis, karena percobaan otomatis
tiap layar muncul akan menghabiskan model pada catatan yang sama selamanya.

---

### 17.14 Bukti mengalahkan tebakan: paket bahasa yang "belum diunduh"

Dilaporkan dari pemakaian: layar Pengaturan berkata **"Belum diunduh"** setiap
kali dibuka, sementara log di menit yang sama berbunyi
`Translated 417 chars to 390`. Paketnya jelas ada dan jelas bekerja.

Sebabnya `LanguageAvailability`. Layanan itu gagal ke satu arah tertentu:
ketika koneksi XPC-nya putus — dan hari itu lognya penuh
`Text translation connection error` — ia menjawab bahwa bahasanya
**unsupported**, jawaban paling permanen yang ia punya. Kode lalu memetakannya
jadi "belum diunduh" tanpa pernah bertanya apakah paketnya ada, dan
mengirim pengguna mengunduh sesuatu yang sudah dimilikinya. Komentar di berkas
itu sendiri sudah memperingatkannya, lalu cabang di bawahnya melakukannya.

**Perbaikannya menambah bukti, bukan tebakan yang lebih pintar.** Terjemahan
yang pernah berhasil sekali membuktikan paketnya ada di perangkat, jauh lebih
kuat daripada pendapat layanan yang barusan gagal. Keberhasilan itu dicatat;
`readiness` memakainya sebagai lantai, jadi layanan yang sedang sakit paling
banter menghasilkan "sedang bersiap", bukan "belum diunduh".

Bendera itu tidak bisa hidup melebihi kebenarannya: begitu paketnya benar-benar
hilang, upaya berikutnya melempar `translationUnavailable` dan menghapusnya.

**Dan satu label yang berbohong.** ScheduleAgent menulis "menunggu 82 hari"
untuk catatan yang disimpan sejam sebelumnya. Aritmetikanya benar — di mode
debug satu satuan adalah satu menit (15B.1) — tetapi kalimatnya tetap
mengatakan "hari". Sekarang satuannya ikut `TimeScale.unitName`, karena angka
yang lewat `TimeScale` dan label yang tidak, selalu berakhir saling
membantah.

---

## 18. Capability & permission

**Signing & Capabilities:**
- **App Groups** — berbagi data antara app, Share Extension, Notification
  Extension, dan Widget. **Wajib, semua target membutuhkannya.**
- Siri
- Background Modes — `fetch` saja. `processing` pernah didaftarkan tanpa ada
  yang memakainya, dan mode yang tidak dipakai adalah alasan penolakan review.

**Info.plist:**

| Key | Alasan |
|---|---|
| `ITSAppUsesNonExemptEncryption` = NO | menghindari "Missing Compliance" tiap build |
| `UIBackgroundModes` = `fetch` | jadwal ulasan |

Notifikasi diminta lewat `UNUserNotificationCenter` saat runtime.

**~~`NSPhotoLibraryUsageDescription`~~ dan ~~`NSSpeechRecognitionUsageDescription`~~
dihapus.** Keduanya pernah didaftarkan di sini, dan keduanya salah: tidak ada
satu baris pun di codebase yang memakai `PHPicker`, `photoLibrary`, atau
`SFSpeechRecognizer`. Screenshot masuk lewat **Share Extension**, bukan lewat
album — aturan di 15 sudah tegas bahwa screenshot tidak pernah disimpan, jadi
tidak pernah ada yang perlu dibaca dari galeri. Perintah suara masuk lewat
**App Intents dan Siri**, yang memakai pengenalan suara sistem dan tidak
meminta izin ini.

App Review menolak app yang meminta izin untuk fitur yang tidak ada, dan
keduanya terbawa ke TestFlight. Berkas ini yang salah, bukan kodenya.

---

## 19. Untuk demo

Lima hal yang harus bisa ditunjukkan:

1. ~~**Input berbeda menghasilkan format kartu berbeda**~~ — **dicabut, tidak
   pernah terbukti.**

   Klaim aslinya: materi definisi mayoritas flashcard, materi konseptual
   mayoritas multiple choice, tanpa percabangan `if` di kode.

   Diukur di perangkat, 12 pengamatan dari 6 putaran bersih (kasus 5 dan 6 di
   `EvalDataset.json`). **Berlaku 0 kali.** Kasus definisi justru keluar
   multiple choice di keenam putaran — kebalikan persis dari klaimnya — dan
   kasus konseptual tidak pernah sekali pun mayoritas multiple choice.

   Dua jalan keluar sudah dicoba dan gagal:

   | Cara | Hasil |
   |---|---|
   | Instruksi lebih tegas di `capture.txt` | Tingkat lolos turun 25% → 12%, dicabut |
   | Panggilan model kedua untuk format yang hilang | Berhasil 4 dari 18 (22%), waktu naik 137s → 249s, dicabut |

   Yang tersisa hanyalah `if` di kode, dan itu membunuh klaimnya sendiri.

   **Jangan demokan ini.** Penguji yang mencobanya dua kali akan mematahkannya,
   dan bentuk kegagalannya konsisten ke arah yang sama. Yang jujur dikatakan:
   format kartu mengikuti keluaran model, dan model tidak konsisten soal itu.

2. **Loop berputar dua kali** karena "result not ok"
   - Skenario: teks pendek, agent cari catatan terkait dulu

3. **Kartu penghubung antar catatan**
   - Simpan materi A, lalu materi B setopik
   - Agent membuat pertanyaan yang menjembatani keduanya
   - Pertanyaan itu tidak ada di kedua sumber

4. **Loop proaktif**
   - 12 kartu jatuh tempo, agent memilih 3
   - Tunjukkan alasan pemilihannya

5. **Menjawab tanpa membuka app**
   - Buka app lain, tunggu notifikasi
   - Long press, jawab, dapat feedback, selesai
   - Ini demo yang paling terasa dampaknya bagi penonton

TraceView mengambil data dari `session.transcript`.

---

## 20. Fallback wajib

| Kondisi | Yang terjadi |
|---|---|
| Apple Intelligence tidak tersedia | Mode highlight-only: simpan teks, kartu dibuat manual |
| Paket bahasa belum aktif | Simpan teks, tawarkan aktivasi lewat lembar Apple (3B.5), kartu manual sementara |
| Bahasa materi tidak didukung model maupun Translation | Simpan teks tanpa kartu, tawarkan kartu manual |
| OCR gagal atau teks tidak terbaca | User paste teks manual |
| Verifier menyaring semua kartu | Simpan catatan tanpa kartu, tawarkan buat manual |
| Izin notifikasi ditolak | Widget + review dalam app tetap berjalan |
| Widget tidak dipasang | Notifikasi tetap berjalan |
| BackgroundTask tidak berjalan | Hitung ulang saat app dibuka |
| Tidak ada internet | Seluruh fitur pemrosesan dan review tetap berjalan |

Baris terakhir penting: setelah teks masuk ke app, **semuanya offline**.
Foundation Models berjalan on-device, sehingga review dapat dilakukan di mana pun.
