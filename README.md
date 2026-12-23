# Mini Lirik

Lirik otomatis untuk Windows. Mini Lirik membaca lagu yang sedang diputar di Apple Music, Spotify, YouTube (browser), atau Aeri, lalu menampilkan lirik yang mengikuti lagunya. Mini Lirik muncul sendiri saat lagu diputar.

Dibuat oleh Okai Wahyudi.

## Fitur

- Tampilan taskbar, notch, jendela, minimal, layar penuh, dan dua monitor
- Karaoke per kata kalau liriknya punya waktu per kata
- Folder **Lirik saya** untuk lirik buatan sendiri, selalu didahulukan
- Sinkronisasi lirik sendiri, dan pilihan versi lirik per lagu
- Huruf Latin untuk lirik Jepang, Korea, dan lainnya (bawaannya mati)
- Pembaruan otomatis yang diperiksa tanda tangannya

## Memasang

Perlu Windows 10 (versi 1809) atau lebih baru.

1. Unduh `MiniLirik-Setup-….exe` dari halaman [Releases](../../releases/latest).
2. Jalankan. Tidak perlu hak admin.
3. Setup ini tidak punya sertifikat penerbit berbayar, jadi Windows bisa menampilkan peringatan SmartScreen.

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

Mini Lirik tidak berafiliasi dengan Apple, Spotify, Google, atau Aeri.
