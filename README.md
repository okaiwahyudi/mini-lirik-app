![Mini Lirik di layar Windows: notch, jendela, minimal, dan taskbar](gambar/utama.png)

<h1 align="center">Mini Lirik</h1>

<p align="center">Putar lagu seperti biasa. Liriknya muncul sendiri dan mengikuti lagunya.</p>

<p align="center">
<img src="https://img.shields.io/github/v/release/okaiwahyudi/mini-lirik-app?label=versi" alt="Versi terbaru">
<img src="https://img.shields.io/badge/Windows-10%20%2F%2011-0b6bcb" alt="Windows 10 dan 11">
<img src="https://img.shields.io/badge/harga-gratis-0b6bcb" alt="Gratis">
</p>

<h3 align="center"><a href="https://github.com/okaiwahyudi/mini-lirik-app/releases/latest">⬇ Unduh Mini Lirik untuk Windows</a></h3>

<p align="center">Pilih <code>MiniLirik-Setup-….exe</code>. Tidak perlu akun atau hak admin.</p>

## Lirik di tempat yang kamu mau

<table>
<tr>
<td width="50%" valign="top"><img src="gambar/jendela.png" alt="Tampilan Jendela"><br><b>Jendela.</b> Sampul, lirik, dan tombol pemutar dalam satu kartu.</td>
<td width="50%" valign="top"><img src="gambar/minimal.png" alt="Tampilan Minimal"><br><b>Minimal.</b> Kartu tipis yang tetap terlihat saat kamu bekerja.</td>
</tr>
<tr>
<td width="50%" valign="top"><img src="gambar/taskbar.png" alt="Lirik di taskbar"><br><b>Taskbar.</b> Lirik berjalan di taskbar, tanpa jendela tambahan.</td>
<td width="50%" valign="top"><img src="gambar/notch.png" alt="Lirik di notch"><br><b>Notch.</b> Satu baris lirik di tepi atas layar.</td>
</tr>
</table>

Punya dua monitor? Tiap monitor bisa memakai tampilan yang berbeda.

## Layar penuh untuk bernyanyi

Kalau liriknya punya waktu per kata, kata-katanya menyala seperti karaoke. Ada lima tata letak: Panggung, Tengah, Sinema, Piringan, dan Poster.

<table>
<tr>
<td width="50%" valign="top"><img src="gambar/penuh-sinema.png" alt="Layar penuh Sinema"><br><b>Sinema</b></td>
<td width="50%" valign="top"><img src="gambar/penuh-piringan.png" alt="Layar penuh Piringan"><br><b>Piringan</b></td>
</tr>
<tr>
<td width="50%" valign="top"><img src="gambar/penuh-panggung.png" alt="Layar penuh Panggung"><br><b>Panggung</b></td>
<td width="50%" valign="top"><img src="gambar/penuh-poster.png" alt="Layar penuh Poster"><br><b>Poster</b></td>
</tr>
</table>

## Lirik tidak pas? Betulkan sekali saja

<img src="gambar/sinkron.png" alt="Panel Sinkronkan lirik" width="620">

- **Tekan "Tepat sekarang"** saat penyanyi mulai menyanyikan barisnya. Waktunya langsung tersimpan untuk lagu itu.
- **Liriknya salah atau tidak ada?** Pilih versi lain, atau tulis sendiri di editor. Hasilnya masuk ke folder **Lirik saya**, yang selalu didahulukan.

## Yang lain

- **Lirik besar di atas video YouTube** di browser.
- **Lirik cepat muncul.** Beberapa sumber dicari bersamaan. Lirik yang sudah ketemu disimpan di PC.
- **Huruf Latin** untuk lirik Jepang, Korea, dan lainnya (bawaannya mati).
- **Warna mengikuti sampul album**, atau pilih kaca gelap dan kaca terang.
- **Pembaruan otomatis** yang diperiksa tanda tangannya.

![Tema kaca gelap dan kaca terang](gambar/tema.png)

## Memasang

Perlu Windows 10 (versi 1809) atau lebih baru.

1. Unduh `MiniLirik-Setup-….exe` dari halaman [Releases](https://github.com/okaiwahyudi/mini-lirik-app/releases/latest).
2. Jalankan, lalu putar lagu di Apple Music, Spotify, atau YouTube.

> Windows bisa menampilkan peringatan SmartScreen, karena setup ini tidak punya sertifikat penerbit berbayar. Kode programnya bisa kamu periksa di repo ini.

## Bantu Mini Lirik berkembang

Suka? Beri ⭐ di kanan atas supaya lebih banyak orang menemukannya. Ada masalah atau ide? Tulis di [Issues](https://github.com/okaiwahyudi/mini-lirik-app/issues).

## In English

Mini Lirik shows synced lyrics on Windows for Apple Music, Spotify and YouTube: in the taskbar, a top notch, a small window or full screen. Free, no account needed. The app's interface is in Indonesian.

## Pembaruan

Mini Lirik memeriksa versi baru di halaman Releases sekali sehari. Versi baru diunduh, diperiksa tanda tangannya, lalu dipasang saat Mini Lirik dibuka berikutnya. Kalau versi baru gagal berjalan, versi sebelumnya dikembalikan. Matikan lewat **Pengaturan → Lainnya → Perbarui otomatis**.

## Sumber lirik

1. Folder **Lirik saya** di PC
2. Lirik yang sudah disimpan aplikasi Aeri di PC, kalau Aeri terpasang
3. [Unison](https://unison.betterlyrics.org), [LRCLIB](https://lrclib.net), lrc.cx, dan YouTube Music

Lirik adalah milik pencipta dan penerbitnya. Repo ini tidak berisi lirik.

## Data yang dikirim

- Judul, artis, album, durasi, dan ID video dikirim ke layanan pencari lirik dan sampul: Unison, LRCLIB, lrc.cx, YouTube Music, iTunes, Deezer, dan TheAudioDB.
- Teks lirik non-Latin (kecuali Korea) dikirim ke Google Translate hanya kalau Huruf Latin dinyalakan.
- Pembaruan aplikasi diperiksa ke GitHub, dan lirik tambahan ke folder Google Drive.
- Font tambahan diunduh dari Google Fonts kalau dipilih di Pengaturan.

Mini Lirik tidak memakai akun dan tidak mengumpulkan data pemakaian.

## Menjalankan dari kode

```powershell
powershell -STA -ExecutionPolicy Bypass -File .\otomatis\mini-lirik.ps1
```

`installer\buat-exe.ps1` membuat `MiniLirik.exe`. `installer\buat-setup.ps1` membuat setup.exe (perlu Inno Setup).

Dibuat oleh Okai Wahyudi. Lagu, artis, lirik, dan sampul pada gambar di halaman ini adalah contoh buatan sendiri.

Mini Lirik tidak berafiliasi dengan Apple, Spotify, Google, atau Aeri.
