# Workflow Detail 04: Sinkronisasi Protokol Lintas Target & Rilis OTA End-to-End

Gunakan workflow ini setiap kali:
- Menambah atau mengubah rute HTTP (`/api/...`), perintah TCP port `137`, field JSON (`/api/settings`, `/api/info`, `/api/config`, `/api/config/import`, `/api/audio`, `pendingConfig`), atau skema penyimpanan EEPROM/NVS/LittleFS.
- Menyiapkan rilis **Firmware ESP32 (`.bin`)** maupun **Aplikasi Android (`.apk`)** agar dapat diunduh langsung dari Portal Web & OTA.

---

## 1. Alur Perubahan Kontrak (1 Sesi Wajib Sinkron)
1. **Perbarui Firmware ESP32**: `lib/Jws_Masjid/WebHandler.cpp`, `storage_manager.*`, `Bagian_Remot_Wifi.cpp`, `web_sync.cpp`, `config.h`.
2. **Perbarui Aplikasi Android**: `Android_app/lib/models/jws_models.dart`, `lib/services/jws_protocol.dart`, `lib/services/jws_client.dart`, `lib/state/jws_controller.dart`.
3. **Perbarui Kontrak Bersama & Pemeriksa Portal Web**:
   - `web_app/shared/src/index.ts` (`PROTOCOL_VERSION`, interface DTO).
   - `web_app/backend/src/app.ts` & `app.test.ts` (sanitasi + unit test API).
   - `web_app/scripts/check-sync.mjs` (`requiredFirmwareEndpoints` wajib mencantumkan setiap endpoint `/api/` inti).
4. Jalankan validator kontrak:
   ```powershell
   cd web_app
   npm run check:sync
   ```
   Pastikan status keluar **`SYNC_OK`**.

---

## 2. Alur Rilis Firmware ESP32 & Aplikasi Android ke Portal Web
1. **Naikkan Versi (Sumber Kebenaran Tunggal — Wajib Naik Serentak)**:
   - Firmware: naikkan `FIRMWARE_VERSION` (mis. `"v1.7.33"`) **dan** `FIRMWARE_VERSION_CODE` (mis. `203`) di `lib/Jws_Masjid/config.h` secara bersamaan. Jika salah satu tertinggal, perbandingan kode versi OTA pada ESP32 & Android akan meleset.
   - Android: naikkan `version: X.Y.Z+BUILD` di `Android_app/pubspec.yaml` beserta fallback `versionName`/`versionCode` di `Android_app/lib/services/platform_bridge.dart` dan `Android_app/lib/state/jws_controller.dart`.
2. **Bangun Seluruh Biner Rilis (Dilarang Parsial)**:
   - **ESP32 (WAJIB seluruh 5 environment)**:
     ```powershell
     pio run -e esp32doit-devkit-v1 -e pcb_a -e pcb_b -e pcb_c -e pcb_d
     ```
     Pastikan kelima `.bin` (`esp32doit-devkit-v1` untuk target `all` + `pcb_a..d` untuk `PCB 1..4`) sukses dengan Flash `<= 90%`. **Dilarang keras** menerbitkan `pcb_a..d` tanpa `esp32doit-devkit-v1` (`all`), karena target `all` akan terjebak di versi lama!
   - **Android**: `flutter analyze --no-pub && flutter test --no-pub` lalu dengan Java 21 JBR jalankan `flutter build apk --release --obfuscate --split-debug-info=build/app/outputs/symbols` -> hasil `Android_app/build/app/outputs/flutter-apk/app-release.apk`.
   - **Portal Web**: `cd web_app && npm run build && npm test && npm run check:sync && npm run bundle`.
3. **Terbitkan Langsung ke Portal Web & OTA (Lokal & Publik)**:
   - **Portal Aktif Lokal / Disk Otomatis**:
     ```powershell
     cd web_app
     npm run release
     ```
     (`scripts/terbitkan-rilis.mjs` wajib menerbitkan kelima target firmware `all`, `1`, `2`, `3`, `4` + `.apk` ke Portal HTTP `http://127.0.0.1:4000` atau `DATA_DIR/db.json`, membandingkan setiap PCB secara terpisah di `latestFirmwareByPcb[pcbType]`, dan menandai `error` bila ada `.bin` PCB yang belum dikompilasi).
   - **Portal Jarak Jauh (Proxmox / Cloudflare) atau CI**:
     ```powershell
     node web_app/scripts/terbitkan-rilis.mjs --url https://jws.aljannah.my.id
     ```
     (Memakai akun admin atau `CI_PUBLISH_TOKEN` via `X-CI-Token`. `.github/workflows/ci-cd.yml` juga wajib mengunggah `pcb_a..d` **dan** `esp32doit-devkit-v1` sebagai `all`).
   - **Pengecekan Keterjangkauan Server Publik**: jika `https://jws.aljannah.my.id` gagal di-resolve / tidak terjangkau dari mesin kerja saat menjalankan rilis, agen **WAJIB** melaporkannya dengan jelas ke pengguna sehingga tidak ada asumsi server publik sudah ikut ter-update.
4. **Audit Verifikasi Titik Akhir Rilis & OTA (Wajib Lulus 100%)**:
   - Cek `GET /api/public/manifest` dan pastikan **semua kondisi berikut terpenuhi**:
     - `latestFirmware.version` & `latestFirmware.versionCode` == `config.h`.
     - **Setiap key** `latestFirmwareByPcb.all`, `'1'`, `'2'`, `'3'`, `'4'` == `config.h` (nol target tertinggal di versi lama).
     - `latestApp.versionName` & `latestApp.versionCode` == `pubspec.yaml`.
   - Uji `HEAD` pada setiap `downloadUrl` di `latestFirmwareByPcb` (`all`, `1..4`, memakai token admin/`X-CI-Token`) -> `HTTP 200 OK`, `content-length == sizeBytes`.
   - Uji `HEAD /api/public/download/app/latest.apk` -> `HTTP 200 OK`, `content-length` identik byte `.apk` hasil build, dan `x-checksum-sha256` valid.
5. **Jaminan Anti-Downgrade & Brankas Android (`Update Firmware JWS`)**:
   - Backend (`selectFirmwareForPcb`, `buildLatestFirmwareByPcb`) wajib memilih rilis `PUBLISHED` dengan `versionCode` tertinggi (bukan elemen pertama array).
   - Aplikasi Android wajib menyimpan `lastKnownDevicePcb` & `lastKnownDeviceVersionCode` di `SharedPreferences` agar saat pengguna pindah ke internet untuk mengunduh kapsul `.jwspkg`, target PCB tetap sesuai perangkat dan UI memberi peringatan keras bila rilis server atau brankas lebih lama daripada firmware di perangkat.
