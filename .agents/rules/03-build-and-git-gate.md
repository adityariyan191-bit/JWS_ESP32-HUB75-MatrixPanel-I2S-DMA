# Aturan: Gerbang Wajib Build, Rilis Web/OTA, Sinkronisasi & Commit Git Lokal

Setiap perubahan kode sumber WAJIB melewati gerbang berikut sebelum tugas dinyatakan selesai:
1. **Sinkronisasi kontrak**: `cd web_app && npm run check:sync` harus menghasilkan `SYNC_OK`.
2. **Build lengkap sesuai target berubah**:
   - **ESP32**: naikkan `FIRMWARE_VERSION` & `FIRMWARE_VERSION_CODE` di `lib/Jws_Masjid/config.h` secara bersamaan, lalu wajib bangun **seluruh 5 target** `pio run -e esp32doit-devkit-v1 -e pcb_a -e pcb_b -e pcb_c -e pcb_d` (Flash `<= 90%`) agar target `all` dan `1..4` memakai versi & `versionCode` identik.
   - **Android**: naikkan `version: X.Y.Z+BUILD` di `Android_app/pubspec.yaml` beserta fallback di `platform_bridge.dart` & `jws_controller.dart`, lalu jalankan `flutter analyze --no-pub`, `flutter test --no-pub`, dan `flutter build apk --release --target-platform android-arm,android-arm64 --obfuscate --split-debug-info=build/app/outputs/symbols` (Java 21 JBR).
   - **Portal Web**: `cd web_app && npm run build && npm test && npm run check:sync && npm run bundle`.
3. **Rilis otomatis & Verifikasi Manifes Menyeluruh**:
   - Segera jalankan `cd web_app && npm run release` (atau `node scripts/terbitkan-rilis.mjs --url <PORTAL_URL>` untuk server jarak jauh/Proxmox).
   - Wajib verifikasi `GET /api/public/manifest` bahwa `latestFirmware`, **semua key** `latestFirmwareByPcb` (`all`, `1`, `2`, `3`, `4`), dan `latestApp` cocok `version`/`versionCode`-nya tanpa ada satu pun PCB tertinggal di versi lama, plus `HEAD` setiap kapsul firmware (dengan token admin/`X-CI-Token`) & `HEAD /api/public/download/app/latest.apk` (`200 OK`, `content-length` + `x-checksum-sha256` cocok).
   - Jika Portal Web produksi (`https://jws.aljannah.my.id`) tidak terjangkau dari lingkungan dev, nyatakan secara eksplisit dalam laporan akhir agar pengguna tahu mana server yang sudah diperbarui dan mana yang masih perlu deploy/CI.
4. **Anti-Downgrade Brankas & Seleksi Server**:
   - Server Portal wajib mengurutkan rilis `PUBLISHED` berdasarkan `versionCode` tertinggi (bukan indeks array).
   - Aplikasi Android wajib menyimpan `lastDevicePcb` & `lastDeviceVersionCode` terakhir, menampilkan peringatan di Langkah 1 bila rilis server <= versi perangkat atau bila `all` tertinggal dari rilis spesifik, dan mengizinkan pembaruan kapsul kapan saja versi server lebih baru dari isi brankas.
5. **Git lokal**: periksa `git status` agar bebas berkas hasil build/cache, lalu commit memakai format ringkas berbahasa Indonesia (tanpa menjalankan `git push` otomatis).
