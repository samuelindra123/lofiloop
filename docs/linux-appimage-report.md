# Laporan Rekayasa Linux AppImage

## Status kualifikasi

Implementasi ini menargetkan LofiLoop 0.3.0 dan membangun AppImage x86_64 di GitHub Actions pada Ubuntu 22.04. Pada saat branch ini disiapkan, kualifikasi CI belum dijalankan; tabel di bawah harus diperbarui dari run GitHub Actions sebelum dokumen ini dianggap sebagai laporan rilis.

| Area | Status sebelum CI | Bukti yang akan dicatat |
| --- | --- | --- |
| Rust engine dan CLI Linux | MENUNGGU CI | Run Uji: lint, tes workspace, build CLI, media smoke |
| AppImage dan embedded frontend | MENUNGGU CI | Run Uji: struktur, ELF, resource, desktop entry |
| Operasi desktop paket nyata | MENUNGGU CI | Run Uji: WebDriver, dialog native, IPC, render, merge, cancel, relaunch |
| Windows regression dan paket | MENUNGGU CI | Run Uji dan Rilis: build desktop, installer, ZIP portabel |
| Native AppImage FUSE | BELUM DIKETAHUI | Step FUSE mencatat PASS jika runner menyediakan `/dev/fuse`; selain itu UNVERIFIED |
| Debian 13 dan Ubuntu 24.04 | MENUNGGU CI | Container runtime checks, tidak dihitung sebagai qualification desktop fisik |
| MX Linux dan laptop N5000 | UNVERIFIED | Memerlukan uji fisik pemilik; angka historis N5000 berasal dari Windows 11 |

## Desain platform

- Rust memakai `std::process::Command` dan jalur `PathBuf`, tanpa shell untuk pekerjaan media. Nama `ffmpeg.exe`/`ffprobe.exe`, PowerShell, registry, dan `CREATE_NO_WINDOW` tetap berada pada cabang Windows.
- Konfigurasi dan data Linux mengikuti `XDG_CONFIG_HOME` dan `XDG_DATA_HOME`, dengan fallback `$HOME/.config` dan `$HOME/.local/share`.
- AppImage memakai resource Tauri untuk executable media dan lisensi. Resource di-resolve dari bundle dan hanya dibaca; konfigurasi, cache, pekerjaan sementara, dan hasil render berada di lokasi data atau output pengguna.
- Keluaran ditulis ke berkas sementara di direktori tujuan. Berkas akhir baru diganti setelah proses dan pemeriksaan keluaran berhasil; kegagalan/cancel menghapus hasil parsial.
- Tauri menjaga satu pekerjaan render/merge aktif per instance. FFmpeg stderr dikonsumsi selama proses, dan pembatalan menghentikan subprocess yang aktif.
- `libx264` menjadi jalur software. AAC memakai encoder native FFmpeg. QSV hanya dipilih sesudah uji inisialisasi satu frame berhasil, dengan fallback ke `libx264`.

## FFmpeg, sumber, dan lisensi

- FFmpeg 9.1 diunduh dari rilis upstream; tanda tangan OpenPGP diverifikasi memakai fingerprint yang dipatok di skrip build.
- x264 dibangun dari source package Ubuntu Jammy versi `2:0.163.3060+git5db6aa6-2build1`, diambil dari arsip source Ubuntu yang ditandatangani. Epoch paket (`2:`), versi, dan lisensi dicek sebelum build.
- FFmpeg dikonfigurasi dengan GPL untuk `libx264`, AAC native, filter `xfade`, `acrossfade`, `loudnorm`, serta muxer MP4/M4A. `libx264.so.163` disertakan dengan RPATH `$ORIGIN`; dependency ELF diperiksa.
- AppImage memuat teks GPL dan notice pihak ketiga. Paket rilis juga menyertakan source FFmpeg dan x264 yang dipakai, serta skrip dan informasi build.
- Build Windows yang ada tetap memakai arsip Gyan.dev dan pemeriksaan SHA-256 upstream. Karena paket tersebut adalah build GPL statis dengan beragam library eksternal, provenance dan sumber lengkap tiap dependency Windows perlu ditinjau terpisah sebelum menyatakan kepatuhan sumber Windows secara penuh.

## Baseline kompatibilitas yang direncanakan

- Build x86_64 `x86_64-unknown-linux-gnu` pada Ubuntu 22.04 menetapkan runtime minimum praktis glibc 2.35 dan WebKitGTK 4.1.
- AppImage bergantung pada GTK 3, WebKitGTK 4.1, OpenSSL, dan runtime desktop Linux yang tersedia di sistem. AppImage tidak berarti seluruh library sistem dibundel.
- Ubuntu 24.04 dan Debian 13 diperiksa dalam container CI dengan dependency runtime terpasang. Ini bukan pengujian desktop atau FUSE pada instalasi fisik.
- FUSE dan fallback `APPIMAGE_EXTRACT_AND_RUN=1` dilaporkan terpisah. Tidak ada klaim MX Linux atau hardware acceleration sebelum ada bukti yang sesuai.

## Kualifikasi media yang dijalankan di CI

Skrip menghasilkan pola uji lokal dari test source FFmpeg, tanpa musik berhak cipta atau dataset besar. Matriks CLI menguji video dengan/tanpa audio, audio senyap, keep/replace/duck, crossfade aktif/nonaktif, fade-out, perubahan resolusi/fps, loop berulang dan siklus parsial, serta beban 60 detik. Merge menguji dua dan lima trek pada format, sample rate, dan konfigurasi kanal berbeda, crossfade on/off, normalisasi, durasi, dan urutan nada.

Verifikator FFprobe memeriksa stream, codec, durasi, dimensi, fps, rasio aspek, sample rate, kanal, jumlah paket, urutan DTS, dan decode penuh. Kasus gagal mencakup input hilang/rusak, durasi/crossfade invalid, executable FFmpeg/FFprobe hilang, output tidak dapat ditulis, keluaran lama saat render gagal, pembatalan, dan pemulihan pekerjaan berikutnya.

WebDriver menjalankan AppImage yang dibangun, bukan `cargo run`. Tes GUI memeriksa frontend dan IPC, memilih fixture melalui dialog native, merender video, menggabungkan audio melalui UI, memeriksa hasil, membatalkan pekerjaan panjang, lalu membuka aplikasi kembali. Jika CI gagal sebelum tahap tersebut, status tes GUI harus ditulis sebagai BLOCKED/FAIL dan bukan PASS.

## Pengukuran dan batas bukti

CI menyimpan ukuran AppImage, waktu startup, RSS aplikasi, waktu/CPU/RSS proses render, ukuran keluaran, serta puncak ukuran direktori fixture dan sementara. Angka tersebut adalah pengukuran runner GitHub, bukan proyeksi untuk Intel Pentium Silver N5000. Hasil, nilai terukur, run ID, URL workflow, dan SHA commit harus ditambahkan di sini setelah setiap acceptance gate diperiksa.

## Checklist pemilik setelah rilis

1. Unduh AppImage dan `SHA256SUMS.txt` dari GitHub Release yang sama.
2. Jalankan `sha256sum -c SHA256SUMS.txt` di direktori unduhan.
3. Jalankan `chmod +x LofiLoop-0.3.0-linux-x86_64.AppImage` lalu `./LofiLoop-0.3.0-linux-x86_64.AppImage`.
4. Jika FUSE tidak tersedia, uji `APPIMAGE_EXTRACT_AND_RUN=1 ./LofiLoop-0.3.0-linux-x86_64.AppImage`.
5. Di laptop pemilik, buka video lokal dan file audio, lakukan satu render pendek dan merge dua lagu, lalu laporkan distro, versi WebKitGTK, RAM, dan hasil FUSE.
