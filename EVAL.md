# Riwayat skor evaluasi

Satu berkas untuk seluruh riwayat, sesuai 15C.4: tanpa ini tidak ketahuan
perubahan instructions mana yang benar-benar menolong.

Cara mengambil angkanya:

```
xcodebuild test -scheme meboostTests \
  -destination 'platform=iOS,id=<id iPhone>' \
  -only-testing:meboostTests/EvalRunnerTests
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
