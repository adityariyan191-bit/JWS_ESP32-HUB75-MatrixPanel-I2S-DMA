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
1. **Naikkan Versi (Saat Rilis Biner Baru)**:
   - Firmware: naikkan `FIRMWARE_VERSION` & `FIRMWARE_VERSION_CODE` di `lib/Jws_Masjid/config.h` (serta placeholder UI Portal / fixture tes jika relevan).
   - Android: naikkan `version: X.Y.Z+BUILD` di `Android_app/pubspec.yaml` dan fallback default di `platform_bridge.dart` / `jws_controller.dart` bila perlu.
2. **Bangun Biner Rilis**:
   - ESP32: `pio run` -> hasil `.pio/build/esp32doit-devkit-v1/firmware.bin`.
   - Android: `flutter analyze --no-pub && flutter test --no-pub` lalu dengan Java 21 JBR jalankan `flutter build apk --release --obfuscate --split-debug-info=build/app/outputs/symbols` -> hasil `Android_app/build/app/outputs/flutter-apk/app-release.apk`.
   - Portal Web: `cd web_app && npm run build && npm test && npm run check:sync && npm run bundle`.
3. **Terbitkan Langsung ke Portal Web & OTA (Wajib Segera Setelah Build APK/Firmware Lulus)**:
   - **Portal Aktif Lokal / Disk Otomatis**:
     ```powershell
     cd web_app
     npm run release
     ```
     (`scripts/terbitkan-rilis.mjs` otomatis mendeteksi Portal HTTP yang sedang berjalan di `http://127.0.0.1:4000` agar RAM server dan `DATA_DIR/db.json` langsung terbarui tanpa restart, atau fallback ke `DATA_DIR/db.json` bila offline; hanya mengunggah `.apk` atau `.bin` -> kapsul `.jwspkg` yang berubah SHA-256/versinya).
   - **Portal Jarak Jauh (Proxmox / Cloudflare) atau CI**:
     ```powershell
     node web_app/scripts/terbitkan-rilis.mjs --url https://jws.aljannah.my.id
     ```
     (Server Portal otomatis mengenkripsi `.bin` unggahan menjadi `.jwspkg` lalu menghapus biner mentah dari disk; memakai akun admin atau token `CI_PUBLISH_TOKEN` via header `X-CI-Token`).
4. **Verifikasi Titik Akhir Rilis & OTA**:
   - Cek `GET /api/health` -> `latestFirmware` & `latestApp` sesuai versi terbaru.
   - Cek `GET /api/public/manifest` -> `downloadUrl` & `sha256` tersedia.
   - Cek `HEAD /api/public/download/app/latest.apk` -> HTTP `200 OK`, `content-length` identik byte `.apk` hasil build, dan `x-checksum-sha256` valid.
   - Pastikan **Update Firmware JWS** di Android mengunduh kapsul `.jwspkg` ke brankas privat `fw_vault` saat HP online, memverifikasi kapsul terenkripsi `JWSPKG02` (AES-256-CTR + tanda tangan `ECDSA P-256`), lalu mengirimkannya secara luring ke ESP32 setelah WiFi AP tersambung & lisensi aktif.
