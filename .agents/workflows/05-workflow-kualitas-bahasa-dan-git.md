# Workflow Detail 05: Standar Kualitas, Bahasa Indonesia, Graphify, & Git Lokal

Panduan operasional wajib bagi setiap agen AI sebelum memulai hingga menutup sesi perubahan pada monorepo **JWS Al-JANNAH**.

---

## 1. Fase Awal: Pahami Konteks Secara Hemat
1. Jika `graphify-out/graph.json` ada, prioritaskan pembacaan `graphify-out/GRAPH_REPORT.md` atau kueri `graphify query` untuk memahami relasi antarmodul sebelum membuka banyak berkas.
2. Cari simbol spesifik dengan `Select-String` (atau `rg`) sebelum membaca berkas. Baca hanya rentang baris relevan. Hindari membaca penuh `WebPage.h` (gunakan skrip Python dekompresi ke folder scratch bila perlu menyunting HTML) maupun direktori `lib/Adafruit-GFX-Library-master/Fonts/`.

---

## 2. Fase Eksekusi: Kualitas Kode, YAGNI, & Bahasa Indonesia Wajib
1. **Ringkas & Native Pertama (YAGNI)**:
   - Gunakan API standar SDK/platform (`dart:io`, Node bawaan, Arduino/ESP32 SDK, jembatan `MainActivity.kt`) sebelum mempertimbangkan pustaka eksternal.
   - Jangan membuat abstraksi untuk satu implementasi saja; ekstrak helper jika ada dua blok logika berulang.
2. **Bahasa Indonesia Wajib (`.agents/rules/05-bahasa-indonesia-wajib.md`)**:
   - Seluruh aturan, workflow, docstring, komentar (`//`, `///`, `#`, `;`, `/* ... */`), nama pengujian, pesan UI, dan pesan error pengguna wajib berbahasa Indonesia yang jelas.
   - Pertahankan pengecualian kontrak teknis (`/api/...`, perintah TCP `ZDT..VOL|`, key JSON kontrak bersama, API resmi SDK).
3. **Keamanan & Integritas Sistem**:
   - Validasi seluruh input di batas kepercayaan (`pins` ESP32, hash password SHA-256 + salt, token JWT Portal, verifikasi SHA-256 `.bin`/`.apk` OTA).
   - Jangan melemahkan asersi pengujian demi meluluskan build.

---

## 3. Fase Penutup: Verifikasi Faktual, Graphify, & Commit Lokal
1. **Gerbang Wajib Setelah Edit Terakhir**:
   - Jangan melaporkan hasil lulus bila ada penyuntingan sesudah pengujian berjalan — selalu jalankan ulang gerbang yang terdampak setelah edit terakhir.
   - Hanya laporkan nama simbol, berkas, perilaku, jumlah, dan hasil perintah yang benar-benar terlihat di keluaran alat sesi ini.
2. **Kebersihan Git & Commit Otomatis**:
   - Jalankan `git status --short` dan periksa tidak ada berkas terlarang yang masuk staging (`.pio/`, `.cache/`, `.clangd`, `compile_commands.json`, `node_modules/`, `dist/`, `deploy-bundle/`, `Android_app/build/`, `*.apk`, `.dart_tool/`, `*.tsbuildinfo`, maupun dokumen eksternal untracked milik pengguna).
   - Stage berkas sumber/konfigurasi/dokumentasi proyek lalu lakukan commit lokal berbahasa Indonesia:
     ```text
     <tipe>(<lingkup>): <ringkasan singkat berbahasa Indonesia>
     ```
     Contoh: `feat(esp32): tambah validasi pinout custom`, `fix(web): aktifkan bind 0.0.0.0 untuk akses LAN`.
   - Hook pasca-commit akan meluncurkan rebuild `graphify-out/`; bila diperlukan manual, jalankan `graphify --update`.
   - **DILARANG** menjalankan `git push`, `git reset --hard`, atau mengubah riwayat commit tanpa perintah eksplisit pengguna.
