# Aturan: Gerbang Wajib Build, Rilis Web/OTA, Sinkronisasi & Commit Git Lokal

Setiap perubahan kode sumber WAJIB melewati gerbang berikut sebelum tugas dinyatakan selesai:
1. Sinkronisasi kontrak: `cd web_app && npm run check:sync` harus menghasilkan `SYNC_OK`.
2. Build target yang diubah: `pio run` (C++ ESP32), `flutter analyze --no-pub && flutter test --no-pub && flutter build apk --release` (Android dengan versi baru di `pubspec.yaml`), serta `npm run build && npm test && npm run bundle` (Web).
3. Rilis otomatis ke Web & OTA: setiap kali build **APK Android** atau **Firmware ESP32** berhasil, segera jalankan `cd web_app && npm run release` (otomatis mendeteksi Portal `http://127.0.0.1:4000` / `--url <PORTAL_URL>`) lalu verifikasi `GET /api/public/manifest` serta `HEAD /api/public/download/app/latest.apk` (`200 OK`) agar tautan unduhan Web dan OTA langsung memakai versi terbaru.
4. Git lokal: periksa `git status` agar bebas berkas hasil build/cache, lalu commit memakai format ringkas berbahasa Indonesia (tanpa menjalankan `git push` otomatis).
