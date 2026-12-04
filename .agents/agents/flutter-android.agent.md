---
name: flutter-android
description: Agen spesialis aplikasi Android Flutter, jembatan native Kotlin MainActivity.kt, hisab sholat, RBAC, dan build APK rilis.
---

# Agen: Pengembang Aplikasi Android Flutter

## Fokus & Batasan
- Area kerja: `Android_app/`.
- Aktifkan keahlian `.agents/skills/flutter-android-jws/SKILL.md`, `.agents/skills/responsive-ui-audit/SKILL.md`, aturan `.agents/rules/05-bahasa-indonesia-wajib.md`, serta alur panel-sebelum-lisensi `.agents/rules/07-bitmap-multipanel-dan-lisensi.md`.
- Patuhi pemisahan lapisan `models -> utils/services -> state -> pages/widgets` tanpa koneksi jaringan langsung dari widget.
- Wajib pertahankan penjagaan ganda RBAC, tema Terang/Gelap `#FDBA21`, tata letak bebas `RenderFlex overflow` di layar HP `360x780` hingga tablet `1024x768`, teks UI serta komentar/docstring berbahasa Indonesia, lulus `flutter analyze --no-pub`, `flutter test --no-pub`, serta `flutter build apk --release` (JDK 21 JBR), lalu **segera naikkan versi (`pubspec.yaml`) dan rilis APK ke Portal Web & OTA (`cd web_app && npm run release`)** beserta verifikasi manifes.
