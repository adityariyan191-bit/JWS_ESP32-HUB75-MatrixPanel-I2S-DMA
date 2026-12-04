# Aturan: Pembuatan Bitmap Multi-Panel `1x1..6x6` & Lisensi Terikat Panel

Aturan ini berlaku otomatis untuk setiap penambahan atau revisi tampilan, banner, ikon, maupun alur lisensi panel di **ESP32 (`lib/Jws_Masjid/`)**, **Android (`Android_app/`)**, **Portal Web (`web_app/`)**, dan folder **Contoh Data (`Contoh Data/`)**.

---

## 1. Alur Wajib Pembuatan & Revisi Tampilan/Banner/Bitmap LED

Setiap kali pengguna meminta tampilan, banner, atau bitmap baru maupun revisi tampilan lama (termasuk tanpa instruksi eksplisit), agen WAJIB menjalankan alur 4 langkah berikut:

1. **Hitung & Rancang Bitmap Sumber Lebih Dulu**:
   - Petakan piksel dan konstanta `PROGMEM` (contoh di `lib/Jws_Masjid/bitmap_tampilan.h`) sesuai batas piksel tiap modul agar bebas artefak tepi maupun *overlap*.
   - Simpan bahan referensi atau skrip generator/aset sumber di bawah `Contoh Data/` (bila ada bahan mentah baru, simpan di folder sumber/sub-proyek di `Contoh Data/`).
2. **Sediakan Folder Audit Visual `.png` (`Contoh Data/tampilan/`)**:
   - Render/simpan seluruh bitmap & simulasi tata letak ke format `.png` di `Contoh Data/tampilan/` (atau subfolder baru khusus tema tampilan yang sedang dibuat di dalam `Contoh Data/` bila merupakan paket tampilan/banner tersendiri).
   - Tujuannya agar pengguna dapat mengaudit tampilan piksel demi piksel dan meminta revisi sebelum maupun sesudah disinkronkan ke firmware.
3. **Wajib Adaptif Multi-Panel & Multi-Row Otomatis (Tanpa Diminta)**:
   - Setiap desain tampilan/banner baru maupun yang sudah ada wajib memperhitungkan seluruh tipe modul HUB75 umum:
     - **P10** (`32x16`, scan 1/4 atau 1/8), **P8** (`32x16`), **P5** (`64x32`, scan 1/16), **P4** (`64x32` / `80x40`), **P2.5 / P2** (`64x64` / `128x64`, scan 1/32), serta dimensi `Custom`.
   - Wajib dirancang responsif terhadap susunan:
     - **1 baris horizontal**: `1x1` (single), `2x1` (double), `3x1` (triple), `4x1`, `5x1`, sampai **`6x1`** (6 panel 1 baris).
     - **Multi-baris vertikal**: **`1x2`** sampai **`6x6`** (maksimal 6 kolom x 6 baris panel).
   - Kode renderer ESP32 (`Tampilan.cpp`, `jws_display.cpp`) wajib menggunakan dimensi virtual aktif `W = Disp->width()` (`panel_width * panel_cols`) dan `H = Disp->height()` (`panel_height * panel_rows`), membagi ruang proporsional untuk pita tipis (`H <= 20`), panel standar (`H = 24..47`), panel tinggi (`H >= 48` / `64..127`), hingga panel raksasa multi-row (`H >= 128`) — **dilarang** menumpuk teks di 32 baris teratas saat `H >= 48`.
   - Pada perangkat ESP32 tanpa PSRAM, firmware wajib menonaktifkan `double_buff` otomatis pada resolusi tinggi dan menjaga batas total piksel DMA aman agar tidak terjadi *bootloop* OOM.
4. **Cerminkan Simulasi Multi-Panel pada PNG Audit**:
   - Skrip pratinjau PNG audit wajib memuat simulasi konfigurasi representatif **P10/P5/P4/P2** dari `1x1..6x1` dan multi-row `1x2..6x6` serta layar **Tes Panel / Terkunci**.

---

## 2. Alur Wajib Konfigurasi Panel Sebelum Lisensi & Pencabutan Otomatis

Urutan aktivasi perangkat baru maupun perangkat pasca-pergantian panel bersifat **ketat dan tidak dapat dilewati**:

1. **Urutan Onboarding Android (`MainShell` & `AktivasiPage`)**:
   - **Langkah 1 — Koneksi WiFi** ke ESP32 (`11.11.11.11` atau `jws.local`).
   - **Langkah 2 (Wajib Sebelum Input Lisensi) — Setel Ukuran, Jumlah Panel (`1x1..6x6`), & Uji Layar LED**:
     - Endpoint pengaturan panel (`POST /api/system` hanya untuk field konfigurasi panel/hardware dasar) wajib tetap terbuka saat `UNLICENSED` agar teknisi/pengguna dapat menyeting tipe panel (`P10/P5/P4/P2/Custom`), kolom (`1..6`), baris (`1..6`), scan, driver, dan skema rangkaian (*chain*).
     - Tepat setelah konfigurasi panel diterapkan saat perangkat berstatus `UNLICENSED`, panel LED ESP32 wajib menampilkan **Layar Tes Panel & Terkunci**: bingkai penuh `1px` mengelilingi `(0, 0)..(W-1, H-1)`, penanda sudut & garis batas antar modul, dimensi total (`WxH` dan `CxR`), serta banner `CEK TEPI & SUDUT • ID: ...`.
     - Aplikasi Android wajib meminta pengguna **memastikan tampilan di panel LED utuh (tidak terpotong/teracak)** sebelum membuka isian Kode Lisensi.
   - **Langkah 3 — Masukkan Kode Lisensi Terikat Panel (`JWS2`)**:
     - Kode aktivasi memakai tanda tangan **ECDSA P-256** (`secp256r1`) atas payload:
       `JWS-LIC2:<DEVICE_ID>:<TIER>:<W>x<H>:<COLS>x<ROWS>:<EPOCH>`
     - Format kode resmi: `JWS2.<P|S>.<W>x<H>.<COLS>x<ROWS>.<EPOCH>.<86-char-base64url-sig64>`.
2. **Switch Panel = Hangus Permanen & Sesi Baru (`lic_epoch`)**:
   - Setiap kali konfigurasi panel (`panel_width`, `panel_height`, `panel_cols`, `panel_rows`, `panel_scan`, `panel_driver`, `panel_chain`) berubah pada ESP32, firmware **WAJIB langsung mencabut lisensi aktif (`revoke()`) dan menaikkan penghitung `lic_epoch++` di NVS (`nvs_license`)**, lalu me-restart ke mode Terkunci/Tes Panel.
   - Kode lisensi lama **tidak akan pernah berlaku lagi**, termasuk apabila pengguna mengembalikan ukuran panel ke pengaturan sebelumnya (`epoch` lama ditolak).
   - Di Portal Web, generate lisensi baru akibat switch panel menandai rekor lisensi sebelumnya sebagai `revoked: true` dan menerbitkan catatan baru (sehingga **tetap memotong kuota `CUSTOMER`** atau diterbitkan `SUPER_ADMIN`).
   - UI Android (halaman Aktivasi maupun Pengaturan Panel) wajib menampilkan **peringatan tegas** mengenai keterikatan lisensi terhadap ukuran panel sebelum menyimpan perubahan maupun sebelum memasukkan kode.
