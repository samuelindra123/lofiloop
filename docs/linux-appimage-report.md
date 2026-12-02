# Laporan Rekayasa Linux AppImage

## Status kualifikasi

LofiLoop 0.3.1 memakai jalur Linux yang sama dengan build 0.3.0 yang sudah dikualifikasi. Run [#46783889803](https://github.com/samuelindra123/lofiloop/actions/runs/46783889803) lulus pada head `0ddb266ddfb96025b9c56228b6615ca384a4079a`; post-merge run [#46786585631](https://github.com/samuelindra123/lofiloop/actions/runs/46786585631) lulus pada main `88d95a1c9a95a374ba4fe8f60665582100340685`. Tag v0.3.0 memakai commit yang sama, tetapi validasi release berhenti sebelum build/publish karena fetch tag ganda. Versi 0.3.1 memperbaiki workflow tersebut; release workflow akan mengulangi seluruh gate sebelum menerbitkan aset.

| Area | Status | Bukti |
| --- | --- | --- |
| Rust engine/CLI, lint, tests, deterministic media and failure matrix | PASS | [Run #46783889803](https://github.com/samuelindra123/lofiloop/actions/runs/46783889803), Linux job 143128768095 |
| AppImage structure, ELF, resources, desktop metadata | PASS | [Run #46783889803](https://github.com/samuelindra123/lofiloop/actions/runs/46783889803), Linux job 143128768095 |
| Packaged desktop frontend/IPC, native dialogs, video render, audio merge, recovery, cancellation and relaunch | PASS (extract-and-run) | E2E report in run #46783889803; startup 2.524 s, peak app RSS 283560 KiB, 17.3 s H.264/AAC output fully decoded, 8 s M4A merge fully decoded |
| Windows Rust/UI regression | PASS | Run #46783889803, job 143128768413 |
| Ubuntu 24.04 and Debian 13 container runtime | PASS | Run #46783889803, jobs 143135266500 and 143135266567 |
| Native AppImage FUSE launch | UNVERIFIED | GitHub-hosted runner did not expose usable `/dev/fuse`; extract-and-run passed |
| Windows installer/portable package | Gate is mandatory before publication | Release workflow builds and validates both before its isolated publishing job |
| MX Linux, physical desktop, laptop N5000 and hardware acceleration | UNVERIFIED | Requires owner hardware/distribution validation; historical N5000 figures are Windows 11 only |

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

## Baseline kompatibilitas yang diuji

- Build x86_64 `x86_64-unknown-linux-gnu` pada Ubuntu 22.04 menargetkan runtime minimum praktis glibc 2.35 dan WebKitGTK 4.1.
- AppImage bergantung pada GTK 3, WebKitGTK 4.1, OpenSSL, dan runtime desktop Linux yang tersedia di sistem. AppImage tidak berarti seluruh library sistem dibundel.
- Ubuntu 24.04 dan Debian 13 diperiksa dalam container CI dengan dependency runtime terpasang. Ini bukan pengujian desktop atau FUSE pada instalasi fisik.
- FUSE dan fallback `APPIMAGE_EXTRACT_AND_RUN=1` dilaporkan terpisah. Tidak ada klaim MX Linux atau hardware acceleration sebelum ada bukti yang sesuai.

## Kualifikasi media yang dijalankan di CI

Skrip menghasilkan pola uji lokal dari test source FFmpeg, tanpa musik berhak cipta atau dataset besar. Matriks CLI menguji video dengan/tanpa audio, audio senyap, keep/replace/duck, crossfade aktif/nonaktif, fade-out, perubahan resolusi/fps, loop berulang dan siklus parsial, serta beban 60 detik. Merge menguji dua dan lima trek pada format, sample rate, dan konfigurasi kanal berbeda, crossfade on/off, normalisasi, durasi, dan urutan nada.

Verifikator FFprobe memeriksa stream, codec, durasi, dimensi, fps, rasio aspek, sample rate, kanal, jumlah paket, urutan DTS, dan decode penuh. Kasus gagal mencakup input hilang/rusak, durasi/crossfade invalid, executable FFmpeg/FFprobe hilang, output tidak dapat ditulis, keluaran lama saat render gagal, pembatalan, dan pemulihan pekerjaan berikutnya.

WebDriver menjalankan AppImage yang dibangun, bukan `cargo run`. Tes GUI memeriksa frontend dan IPC, memilih fixture melalui dialog native, merender video, menggabungkan audio melalui UI, memeriksa hasil, membatalkan pekerjaan panjang, lalu membuka aplikasi kembali. Jika CI gagal sebelum tahap tersebut, status tes GUI harus ditulis sebagai BLOCKED/FAIL dan bukan PASS.

## Pengukuran dan batas bukti

CI mengukur AppImage 102492664 byte pada run #46783889803. WebDriver mencatat startup 2.524 s, peak RSS aplikasi 283560 KiB, render desktop 17.3 s selesai dalam 1.3705 s pada runner GitHub Actions. Angka tersebut tidak mewakili Intel Pentium Silver N5000. Runtime container Debian/Ubuntu lulus; bukan validasi desktop fisik.

## Checklist pemilik setelah rilis

1. Unduh AppImage dan `SHA256SUMS.txt` dari GitHub Release yang sama.
2. Jalankan `sha256sum -c SHA256SUMS.txt` di direktori unduhan.
3. Jalankan `chmod +x LofiLoop-0.3.1-linux-x86_64.AppImage` lalu `./LofiLoop-0.3.1-linux-x86_64.AppImage`.
4. Jika FUSE tidak tersedia, uji `APPIMAGE_EXTRACT_AND_RUN=1 ./LofiLoop-0.3.1-linux-x86_64.AppImage`.
5. Di laptop pemilik, buka video lokal dan file audio, lakukan satu render pendek dan merge dua lagu, lalu laporkan distro, versi WebKitGTK, RAM, dan hasil FUSE.
