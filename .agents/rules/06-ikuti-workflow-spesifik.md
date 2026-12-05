# Aturan: Wajib Ikuti Workflow Spesifik Target

Sebelum menyunting kode, konfigurasi, atau UI di monorepo **JWS Al-JANNAH**, agen AI WAJIB membaca dokumen workflow yang sesuai di `.agents/workflows/` serta keahlian terkait di `.agents/skills/`:

| Bidang Pekerjaan | Workflow Wajib Dibaca | Keahlian Terkait |
| :--- | :--- | :--- |
| Firmware ESP32 (`src/`, `lib/Jws_Masjid/`, `platformio.ini`) | `.agents/workflows/01-workflow-firmware-esp32.md` | `esp32-jws-firmware`, `protocol-sync-guard` |
| Aplikasi Android (`Android_app/`) | `.agents/workflows/02-workflow-android-flutter.md` | `flutter-android-jws`, `responsive-ui-audit` |
| Portal Web & DevOps (`web_app/`, `.github/`) | `.agents/workflows/03-workflow-portal-web-devops.md` | `web-portal-deploy`, `responsive-ui-audit` |
| Reaktivitas State & Pembaruan UI Seketika | `.agents/rules/08-reaktivitas-state-ui.md` | `flutter-android-jws`, `web-portal-deploy` |
| Rilis Firmware/APK, OTA, atau Ubah Kontrak API/TCP/JSON | `.agents/workflows/04-workflow-rilis-ota-dan-sinkronisasi.md` | `protocol-sync-guard`, `git-build-release` |
| Pembuatan Gambar/Banner/Bitmap LED & Lisensi Panel | `.agents/rules/07-bitmap-multipanel-dan-lisensi.md` | `esp32-jws-firmware`, `protocol-sync-guard` |
| Eksplorasi, Kualitas Kode, Bahasa Indonesia, & Git | `.agents/workflows/05-workflow-kualitas-bahasa-dan-git.md` | `graphify`, `git-build-release` |

Setiap perubahan lintas target (misal menambah endpoint HTTP ESP32 atau field JSON) WAJIB menyelesaikan sinkronisasi ketiga target sebelum menyatakan selesai.
