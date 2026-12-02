# Riwayat perubahan

Semua perubahan penting pada proyek ini dicatat di berkas ini.
Format mengikuti [Keep a Changelog](https://keepachangelog.com/id/1.1.0/),
dan proyek ini memakai [Semantic Versioning](https://semver.org/lang/id/).

## [0.3.1] — 2026-12-02

### Ditambahkan

- **Paket AppImage Linux x86_64** untuk aplikasi desktop Tauri, dengan frontend Svelte
  tertanam dan FFmpeg/FFprobe yang disertakan.
- **Jalur software lintas platform** dengan libx264 dan AAC bawaan; QSV hanya digunakan
  setelah inisialisasi perangkat berhasil dan kembali ke libx264 jika tidak tersedia.
- Pengaturan crossfade audio dan dukungan mematikan crossfade audio/video.
- Uji AppImage desktop dan multimedia deterministik pada GitHub Actions.

### Diperbaiki

- Validasi tag rilis tidak lagi mengambil ulang refs tag setelah checkout penuh, sehingga tag rilis yang sudah ada tidak ditimpa saat pemeriksaan ancestry.

- Lokasi konfigurasi dan data Linux mengikuti XDG, dan proses FFmpeg dapat dihentikan
  ketika pengguna membatalkan pekerjaan.
- Hasil render diterbitkan dari berkas sementara yang lengkap, sehingga hasil lama tidak
  diganti sebelum proses baru berhasil.
- Pemeriksa pembaruan memilih asset sesuai platform dan menggunakan perbandingan versi
  semantik.
- Verifikasi checksum FFmpeg Windows kini gagal tertutup jika checksum tidak tersedia atau
  bentuknya tidak sah.

### Catatan

- Versi 0.3.1 membawa fitur Linux yang sama. Tag v0.3.0 tetap dipertahankan karena workflow validasinya berhenti sebelum menerbitkan release; aset tidak pernah dipublikasikan.

- AppImage dibangun pada Ubuntu 22.04 x86_64. Persyaratan runtime dan distribusi yang lulus
  CI dicatat di README dan laporan rekayasa Linux.
- Build FFmpeg Linux menyertakan libx264 berlisensi GPL. Rilis menyertakan pemberitahuan
  lisensi serta arsip kode sumber FFmpeg dan x264 yang sesuai.
- Akselerasi perangkat keras dan performa pada laptop Pentium N5000 belum dianggap lulus
  sebelum ada pengukuran fisik.

[0.3.1]: https://github.com/samuelindra123/lofiloop/releases/tag/v0.3.1

## [0.2.3] — 2026-10-23

### Diperbaiki

- **Panjang loop memakai seluruh video, bukan sebagian.** Pada pilihan 60 fps, klip 10 detik
  dilaporkan berbatas 4 detik sehingga videonya terpotong — bukan diulang, melainkan
  dipangkas. Penyebabnya batas dihitung dari frame sumber lalu dibagi fps keluaran. Perubahan
  fps dipasang sebelum pemotongan frame, jadi aliran yang dipotong tetap sepanjang durasi
  klip: 10 detik pada 24 fps maupun 60 fps. Batas sekarang adalah durasi klip itu sendiri,
  dan tidak lagi berubah karena fps keluaran.
- Batas penggeser dibulatkan ke atas ke setengah detik. Sebelumnya dibulatkan ke bawah,
  sehingga klip 10,01 detik berhenti di 10 detik dan seluruh video tidak pernah bisa dipakai.
- Keterangan pada pilihan fps tidak lagi menyatakan bahwa fps memengaruhi panjang loop.

### Catatan

- Fps, resolusi, dan bitrate tetap bisa dipilih bebas. Pilihan di atas fps sumber tetap
  diizinkan, disertai keterangan bahwa frame-nya digandakan sehingga berkas lebih besar
  tanpa gerakan yang lebih halus.

[0.2.3]: https://github.com/samuelindra123/lofiloop/releases/tag/v0.2.3

## [0.2.2] — 2026-10-23

### Diperbaiki

- **Panjang loop tidak lagi salah dihitung saat fps keluaran dinaikkan.** Sebelumnya batas
  dihitung dari fps keluaran, sehingga klip 10 detik pada 24 fps dilaporkan berbatas 10 detik
  saat dipilih 60 fps — padahal frame yang tersedia tetap 240, yaitu isi 10 detik pada 24 fps.
  Akibatnya pesan galat menyarankan panjang yang sama dengan yang baru saja ditolak. Batas
  sekarang dihitung dari frame nyata klip pada fps sumber.
- Pesan galat menyebut fps sumber dan menjelaskan bahwa menaikkan fps keluaran di atas fps
  sumber tidak menambah panjang loop yang bisa dibuat.
- Nilai batas yang ditampilkan selalu diterima kembali saat dikirim, tanpa terpengaruh
  pembulatan frame di kedua sisi.

### Diubah

- **Pemeriksaan pembaruan tidak lagi memanggil GitHub setiap kali aplikasi dibuka.** Hasilnya
  disimpan dan dipakai ulang selama 24 jam. Tanpa jeda itu, membuka-tutup aplikasi berulang
  kali bisa menghabiskan jatah permintaan per alamat IP dari GitHub, dan setelah terlampaui
  seluruh permintaan dari alamat yang sama akan ditolak.
- **Tombol "Periksa pembaruan"** di bilah judul, untuk memeriksa tanpa membuka-tutup aplikasi.
- Kegagalan pemeriksaan tidak lagi diam. Alasannya ditampilkan saat pemeriksaan diminta
  pengguna; pemeriksaan otomatis yang gagal tetap dibiarkan tanpa kabar.
- Keterangan di bawah pilihan resolusi dan fps menjelaskan akibat tiap pilihan. Semua pilihan
  tetap bebas dipakai.

[0.2.2]: https://github.com/samuelindra123/lofiloop/releases/tag/v0.2.2

## [0.2.1] — 2026-10-23

### Diperbaiki

- **Panjang loop yang tidak muat dicegah sebelum render, bukan ditolak setelahnya.**
  Sebelumnya penggeser bisa mengirim nilai yang melebihi kemampuan klip, dan render baru
  berhenti setelah pekerjaan dikirim ke mesin. Nilai dari konfigurasi tersimpan juga ikut
  terbawa saat berkas video diganti, sehingga penggeser bisa berisi angka dari sesi lain.
  Sekarang batasnya dihitung mesin dari fps dan jumlah frame yang sebenarnya, penggeser
  dikunci ke batas itu, dan peringatan muncul di bawah penggeser sebelum apa pun dijalankan.
- **Pesan galat memakai satuan detik, bukan jumlah frame.** Antarmuka tidak pernah
  menampilkan frame, jadi angka frame tidak bisa dicocokkan dengan apa pun yang terlihat.
  Pesannya kini menyebut durasi klip, fps, panjang yang diminta, dan angka yang muat.
- **Folder kerja kosong tidak lagi ditinggalkan setelah pekerjaan gagal.** Folder yang
  berisi berkas antara tetap disimpan untuk diperiksa; folder yang kosong dihapus, karena
  tidak memberi petunjuk apa pun tentang penyebab kegagalan.

### Catatan

- Klip 10 detik pada 24 fps hanya bisa menghasilkan satu putaran sampai 10 detik. Batas itu
  berasal dari susunan unit loop: ekor dan kepala diambil dari dalam klip yang sama, jadi
  klip harus menyediakan panjang putaran sekaligus bahan crossfade-nya.

[0.2.1]: https://github.com/samuelindra123/lofiloop/releases/tag/v0.2.1

## [0.2.0] — 2026-10-23

### Ditambahkan

- **Pengaturan resolusi, fps, dan bitrate** pada halaman loop video. Hasilnya bisa dibuat
  lebih kecil untuk menghemat ruang, atau lebih besar untuk kualitas. Lebar mengikuti rasio
  aspek sumber sehingga gambar tidak pernah gepeng. Perkiraan ukuran berkas ditampilkan
  sebelum render dijalankan.
- **Penghitung waktu berjalan** di halaman loop video dan gabung lagu. Angkanya dihitung
  dari selisih waktu nyata, jadi tetap benar setelah jendela tidak aktif.
- **Notifikasi pembaruan** di dalam aplikasi. Saat dibuka, LofiLoop memeriksa rilis terbaru
  di GitHub dan menampilkan tawaran unduh kalau ada versi yang lebih baru. Pemasangan tetap
  dilakukan pengguna; aplikasi tidak menimpa dirinya sendiri.
- Laporan hasil kini menyertakan resolusi dan fps berkas keluaran, dibaca ulang dari berkasnya.
- Opsi `--height` dan `--fps` pada CLI.

### Diperbaiki

- **Jendela konsol tidak lagi muncul** saat memproses. Aplikasi meluncurkan `ffmpeg`,
  `ffprobe`, dan `powershell` sebagai proses anak; di aplikasi tanpa konsol, Windows membuat
  jendela baru untuk masing-masingnya. Proses sekarang diluncurkan dengan penanda
  `CREATE_NO_WINDOW`, dan keluarannya tetap terbaca seperti sebelumnya.

### Diubah

- Komentar di seluruh kode ditulis ulang agar tenang dan menjelaskan alasan, bukan mencatat
  kejadian.

### Catatan

- Resolusi dan fps hanya mengubah bentuk keluaran. Keduanya dipasang sebagai filter sebelum
  pemotongan frame, dan angka fps yang sama dipakai untuk menghitung nomor frame serta opsi
  `-r`; kalau keduanya berbeda, panjang unit loop menjadi tidak sesuai rencana.

[0.2.0]: https://github.com/samuelindra123/lofiloop/releases/tag/v0.2.0

## [0.1.1] — 2026-10-23

### Diperbaiki

- **Folder kerja tidak lagi tertinggal setelah pekerjaan selesai.** Sebelumnya setiap render
  meninggalkan berkas antara di `<hasil>.work` di sebelah berkas hasil — sekitar 1–2 GB per
  render — dan terus menumpuk. Sekarang folder itu dihapus setelah hasil jadi.
  Kalau pekerjaan gagal, isinya sengaja **disisakan** supaya bisa diperiksa.
- Penghapusan folder kerja tidak pernah bisa menggagalkan pekerjaan yang sudah berhasil:
  berkas yang masih terkunci dibiarkan, dan hasil tetap dilaporkan sukses.

### Diubah

- **Seluruh build berjalan di GitHub Actions.** Setiap dorongan ke `main` menjalankan
  `cargo fmt`, `cargo clippy`, `cargo test`, dan build frontend. Tag `v*` menghasilkan
  installer dan versi portabel, lalu menerbitkan rilis secara otomatis.
  Tidak ada lagi langkah build yang perlu dijalankan di komputer pengembang.

[0.1.1]: https://github.com/samuelindra123/lofiloop/releases/tag/v0.1.1

## [0.1.0] — 2026-10-23

Rilis pertama.

### Ditambahkan

- **Loop video** — mengulang klip pendek menjadi durasi berapa pun (1 jam sampai 8 jam) dengan
  crossfade antar putaran, lewat salinan stream sehingga tidak memproses ulang seluruh berkas.
- **Audio pengganti** — suara video bisa diganti, dicampur, atau dipertahankan; audio disamakan
  otomatis ke -14 LUFS.
- **Gabung banyak lagu** — menggabungkan berapa pun lagu menjadi satu berkas dengan transisi
  equal-power dan penyamaan volume antar lagu.
- **Aplikasi desktop** (Tauri + Svelte 5) dengan dua halaman, plus wizard pemasangan FFmpeg
  yang mengunduh dan memverifikasi SHA256 sendiri.
- **CLI** dengan seluruh kemampuan aplikasi, untuk pemakaian berulang dan pengujian.
- **Installer Windows** yang menyertakan FFmpeg dan ffprobe sekaligus, plus versi portabel.
- Skrip pengukuran sambungan audio dan video (`scripts/bench/`), serta pemeriksa hasil
  (`scripts/verify_output.py`).

### Catatan teknis

- Pengulangan audio memakai salinan paket AAC alih-alih encode ulang: 1 jam audio dalam 4 detik,
  dibanding 427 detik kalau di-encode penuh.
- Encoder AAC dipilih otomatis: `aac_mf` (MediaFoundation) kalau tersedia, karena terukur
  49 detik untuk 30 menit audio dibanding 105 detik encoder bawaan ffmpeg.
- Berkas antara saat menggabung lagu selalu PCM, supaya encode hanya terjadi sekali di akhir
  dan tidak berlipat untuk setiap tahap tambahan.

### Terverifikasi

- Video 1080p 1 jam: 104 detik, RAM puncak 29 MB.
- Sambungan video: rasio 1,05 (batas 1,5; loop mentah 10,9).
- Sambungan audio: kontinuitas 0,45–0,82 (batas 1,2; loop mentah 10,5).
- Gabung 2 lagu: 5,5 detik. Gabung 24 lagu: 72 detik.
- Installer diuji: dipasang tanpa suara, aplikasi berjalan memakai FFmpeg bawaannya tanpa FFmpeg
  di PATH, lalu dicopot bersih termasuk registry.

[0.1.0]: https://github.com/samuelindra123/lofiloop/releases/tag/v0.1.0
