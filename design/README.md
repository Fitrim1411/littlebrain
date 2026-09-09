# design

Bahan visual dan presentasi. Tidak ikut ke build app.

| Berkas | Isi |
|---|---|
| `meboost-hifi.html` | Sumber lembar hi-fi. Dirender ke `../meboost-hifi.png` |
| `bekal-presentasi.html` | Bekal presentasi: narasi, urutan demo, jawaban pertanyaan juri |
| `figma-plugin/` | Plugin Figma yang menggambar 10 layar + 16 link prototype |
| `peta-codebase.html` | Peta 67 file sumber: apa isinya, kenapa ada, jawaban pertanyaan juri |

Lembar lo-fi ada di `../meboost-lofi.png`, diagram alur di `../meboost-app-flow.drawio`.

## Merender ulang hi-fi

```sh
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  --headless --disable-gpu --force-device-scale-factor=2 \
  --window-size=1240,4289 --screenshot=meboost-hifi.png \
  design/meboost-hifi.html
```

Tinggi jendela harus disesuaikan kalau isinya berubah: halaman itu menulis
`scrollHeight`-nya sendiri ke `document.title`, jadi bacalah lewat `--dump-dom`
dulu, lalu pakai angkanya di `--window-size` (dalam CSS px — PNG-nya keluar dua
kali lipat karena `--force-device-scale-factor=2`).

## Menjalankan plugin Figma

Butuh **Figma desktop**, di dalam file design (bukan halaman home, bukan FigJam):

1. Ikon Figma → Plugins → Development → **Import plugin from manifest…**
2. Pilih `figma-plugin/manifest.json`
3. Plugins → Development → **me.boost hi-fi**
4. `Shift + 1` untuk zoom ke hasilnya

Dijalankan berulang kali aman — tiap kali menggambar set baru di sebelah kanan
yang lama, tidak menimpa.
