<p align="center"><img src="docs/icon.png" width="112" alt="Ikon Lumen"></p>
<h1 align="center">Lumen</h1>
<p align="center">Notch MacBook-mu, akhirnya berguna.</p>
<p align="center">
  <a href="https://github.com/spicythur/lumen/releases/latest/download/Lumen.dmg"><b>Unduh Lumen.dmg</b></a> ·
  <a href="https://spicythur.github.io/lumen/">Situs</a>
</p>

Lumen mengubah notch MacBook jadi pusat kecil yang tenang. Arahkan kursor ke notch, dan dia melebar.

## Fitur

- **Lagu & lirik:** Spotify, Apple Music, dan YouTube / YouTube Music / SoundCloud di Chrome, Brave, atau Edge. Lirik sinkron dari [LRCLIB](https://lrclib.net) dengan efek karaoke per kata.
- **Kalender & cuaca:** acara hari ini dan cuaca dari [Open-Meteo](https://open-meteo.com).
- **Cermin:** kamera depan untuk cek penampilan sebelum meeting.
- **Shelf & AirDrop:** simpan file sementara, kirim lewat AirDrop, kompres ZIP, ubah format gambar.
- **Apps:** sampai 8 pintasan aplikasi favorit.
- **Timer & stopwatch:** hitung mundur tampil di samping notch.
- **Clipboard:** 30 teks terakhir. Kata sandi dari password manager tidak disimpan.
- **Kontrol:** volume, kecerahan, lampu keyboard, mode gelap, jaga layar tetap menyala, kunci layar, screenshot.
- **Aktivitas di samping notch:** HUD volume/kecerahan, ngecas, baterai lemah, AirPods tersambung, unduhan, intip lagu baru, lirik di bawah notch.
- **Tampilan:** tema Hitam atau Kaca, 15 warna aksen, warna sistem, atau warna sendiri. Mode mini. Menghormati *Reduce Motion*.

## Pasang

1. Unduh [Lumen.dmg](https://github.com/spicythur/lumen/releases/latest/download/Lumen.dmg), buka, lalu seret **Lumen** ke **Applications**.
2. Buka Lumen. Karena belum ditandatangani dengan Apple Developer ID, macOS akan memblokirnya sekali. Buka **Pengaturan Sistem → Privasi & Keamanan**, lalu klik **Tetap Buka**.
3. Kalau masih tidak bisa: `xattr -dr com.apple.quarantine /Applications/Lumen.app`

Butuh macOS 14 atau lebih baru. Jalan di Apple Silicon dan Intel. Paling cocok di MacBook ber-notch; di Mac lain Lumen membuat notch virtual di menu bar.

## Build sendiri

```sh
./build.sh          # build/Lumen.app (universal)
./build.sh install  # pasang ke /Applications
./build.sh dmg      # build/Lumen.dmg
```

Hanya butuh Xcode Command Line Tools (`xcode-select --install`). Tidak ada dependensi pihak ketiga.

## Privasi

Tidak ada akun, iklan, atau pelacakan. Yang terhubung ke internet hanya: judul & artis lagu ke LRCLIB (lirik), lokasi kira-kira ±1 km ke Open-Meteo (cuaca), dan gambar cover lagu. Kamera, clipboard, kalender, dan file hanya diproses di Mac-mu.

## Lisensi

[MIT](LICENSE)
