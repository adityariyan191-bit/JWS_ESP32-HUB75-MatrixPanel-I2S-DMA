# Aturan: Gerbang Wajib Build, Sinkronisasi & Commit Git Lokal

Setiap perubahan kode sumber WAJIB melewati gerbang berikut sebelum tugas dinyatakan selesai:
1. Sinkronisasi kontrak: `cd web_app && npm run check:sync` harus menghasilkan `SYNC_OK`.
2. Build target yang diubah: `pio run` (C++ ESP32), `flutter analyze --no-pub && flutter test --no-pub && flutter build apk --release` (Android), serta `npm run build && npm test && npm run bundle` (Web).
3. Git lokal: periksa `git status` agar bebas berkas hasil build/cache, lalu commit memakai format ringkas berbahasa Indonesia (tanpa menjalankan `git push` otomatis).
