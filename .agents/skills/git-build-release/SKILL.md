---
name: git-build-release
description: >-
  Digunakan sebelum menyelesaikan tugas perubahan kode untuk menjalankan seluruh gerbang build dan pengujian wajib, memperbarui graf pengetahuan Graphify, memeriksa kebersihan staging Git, serta melakukan commit ke Git lokal.
---

# Keahlian Git, Gerbang Build & Pembaruan Graphify

## Langkah Kerja
1. **Jalankan Gerbang Build Sesuai Target Berubah**:
   - Perubahan firmware ESP32: naikkan `FIRMWARE_VERSION` & `FIRMWARE_VERSION_CODE` serentak, lalu jalankan **seluruh 5 target** `pio run -e esp32doit-devkit-v1 -e pcb_a -e pcb_b -e pcb_c -e pcb_d` (Flash `<= 90%`) agar target `all` dan `PCB 1..4` tetap seragam.
   - Perubahan Android: naikkan versi di `Android_app/pubspec.yaml` + fallback `platform_bridge.dart`/`jws_controller.dart`, lalu jalankan `flutter analyze --no-pub`, `flutter test --no-pub`, dan `flutter build apk --release --obfuscate --split-debug-info=build/app/outputs/symbols` (pakai Java 21 JBR).
   - Perubahan Portal Web: `cd web_app && npm run build && npm test && npm run check:sync && npm run bundle`.
2. **Rilis Otomatis ke Web & OTA + Verifikasi Anti-Mismatch**:
   - Segera jalankan `cd web_app && npm run release` (atau `node scripts/terbitkan-rilis.mjs --url <PORTAL_URL>`).
   - Wajib pastikan `GET /api/public/manifest` menampilkan `version` & `versionCode` terbaru pada `latestFirmware`, **semua key** `latestFirmwareByPcb` (`all`, `1`, `2`, `3`, `4`), dan `latestApp`, plus `HEAD` tiap berkas `.jwspkg` serta `/api/public/download/app/latest.apk` berstatus `200 OK`. Bila Portal publik gagal dijangkau, laporkan jujur server mana saja yang ter-update.
3. **Periksa Kebersihan Staging Git**:
   - Jalankan `git status`. Dilarang me-commit `.pio/`, `.cache/`, `.clangd`, `compile_commands.json`, `node_modules/`, `dist/`, `deploy-bundle/`, `Android_app/build/`, `*.apk`, `.dart_tool/`, atau `*.tsbuildinfo`.
4. **Commit ke Git Lokal (Bahasa Indonesia)**:
   - Tahapkan hanya berkas sumber/konfigurasi/dokumentasi yang relevan lalu jalankan `git commit -m "<tipe>(<lingkup>): <ringkasan singkat berbahasa Indonesia>"`.
   - JANGAN menjalankan `git push` tanpa perintah eksplisit pengguna.
5. **Segarkan Graf Pengetahuan**:
   - Setelah commit, pastikan `graphify-out/` ikut terperbarui oleh hook pasca-commit atau perintah `graphify --update`.
