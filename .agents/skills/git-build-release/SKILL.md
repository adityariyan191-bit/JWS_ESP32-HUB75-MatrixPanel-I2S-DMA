---
name: git-build-release
description: >-
  Digunakan sebelum menyelesaikan tugas perubahan kode untuk menjalankan seluruh gerbang build dan pengujian wajib, memperbarui graf pengetahuan Graphify, memeriksa kebersihan staging Git, serta melakukan commit ke Git lokal.
---

# Keahlian Git, Gerbang Build & Pembaruan Graphify

## Langkah Kerja
1. **Jalankan Gerbang Build Sesuai Target Berubah**:
   - Perubahan firmware ESP32: `pio run` (direktori root)
   - Perubahan Android: naikkan versi di `Android_app/pubspec.yaml` + fallback `platform_bridge.dart`/`jws_controller.dart` (untuk rilis APK), lalu jalankan `flutter analyze --no-pub`, `flutter test --no-pub`, `flutter build apk --release` (pakai Java 21 JBR)
   - Perubahan Portal Web: `cd web_app && npm run build && npm test && npm run check:sync && npm run bundle`
2. **Rilis Otomatis ke Web & OTA Setelah Build APK / Firmware Sukses**:
   - Segera jalankan `cd web_app && npm run release` (atau `--url <PORTAL_URL>`) agar APK/kapsul `.jwspkg` terbaru langsung memperbarui tautan unduhan Web dan endpoint OTA (`/api/public/manifest` + `/api/public/download/app/latest.apk`).
3. **Periksa Kebersihan Staging Git**:
   - Jalankan `git status`. Dilarang me-commit `.pio/`, `.cache/`, `.clangd`, `compile_commands.json`, `node_modules/`, `dist/`, `deploy-bundle/`, `Android_app/build/`, `*.apk`, `.dart_tool/`, atau `*.tsbuildinfo`.
4. **Commit ke Git Lokal (Bahasa Indonesia)**:
   - Tahapkan hanya berkas sumber/konfigurasi/dokumentasi yang relevan lalu jalankan `git commit -m "<tipe>(<lingkup>): <ringkasan singkat berbahasa Indonesia>"`.
   - JANGAN menjalankan `git push` tanpa perintah eksplisit pengguna.
5. **Segarkan Graf Pengetahuan**:
   - Setelah commit, pastikan `graphify-out/` ikut terperbarui oleh hook pasca-commit atau perintah `graphify --update`.
