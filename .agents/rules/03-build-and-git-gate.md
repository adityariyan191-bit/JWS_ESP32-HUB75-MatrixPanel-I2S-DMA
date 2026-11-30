# Rule: Mandatory Build, Sync & Git Local Commit Gate

Setiap perubahan kode sumber WAJIB melalui gerbang berikut sebelum tugas dinyatakan selesai:
1. Sinkronisasi kontrak: `cd web_app && npm run check:sync` harus `SYNC_OK`.
2. Build target yang diubah: `pio run` (C++), `flutter analyze && flutter test && flutter build apk --release` (Android), `npm run build && npm test && npm run bundle` (Web).
3. Git lokal: cek `git status` agar bebas file build/cache, lalu commit memakai Conventional Commits (tanpa `git push` otomatis).
