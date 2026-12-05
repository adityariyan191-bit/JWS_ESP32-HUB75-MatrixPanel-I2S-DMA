---
name: flutter-android-jws
description: >-
  Digunakan saat mengembangkan, menguji, atau membangun aplikasi Android Flutter di Android_app/, termasuk jembatan native Kotlin MainActivity.kt, hisab waktu sholat, RBAC, klien TCP/HTTP JWS, atau cache OTA Portal.
---

# Keahlian Aplikasi Android Flutter JWS

## Prosedur
1. **Patuhi Lapisan Arsitektur**:
   - Jaga `lib/models/` dan `lib/utils/` bebas dari widget UI Flutter maupun operasi IO.
   - Salurkan seluruh socket, HTTP, dan pemanggilan `MethodChannel` melalui `lib/services/` serta `lib/state/`.
   - Simpan operasi API sistem Android (pindai/hubungkan WiFi/`bindProcessToNetwork`, GPS, pemilih `.bin`, kompas, unduhan APK) di `Android_app/android/app/src/main/kotlin/com/albarokah/jws_al_barokah/MainActivity.kt`.
2. **Keamanan RBAC, Siklus Hidup & Bahasa Indonesia**:
   - Terapkan penjagaan ganda pada `FirmwarePage`, `AccountManagerPage`, dan `SistemPage`.
   - Selalu periksa `mounted` / `context.mounted` setelah `await` dan panggil `dispose()` pada timer maupun controller.
   - Tulis seluruh komentar, docstring, teks antarmuka pengguna, serta nama tes dalam Bahasa Indonesia (`.agents/rules/05-bahasa-indonesia-wajib.md`).
3. **Reaktivitas, Pemeriksaan Responsif & Anti-Overflow**:
   - Patuhi `.agents/rules/08-reaktivitas-state-ui.md`: semua halaman, kartu, dialog, dan sub-halaman (`bukaSubHalaman`) wajib memakai `ListenableBuilder` sendiri, aksi cepat melakukan pembaruan optimistik + rollback di `JwsController`, dan `DropdownButtonFormField` memakai `ValueKey` dinamis.
   - Gunakan `LayoutBuilder`, `Wrap`, `Flexible`, dan `SingleChildScrollView` agar bebas galat `RenderFlex overflow` pada layar HP kompak (`360x780`) hingga tablet/lanskap (`1024x768`).
   - Pastikan pengujian widget memverifikasi semua halaman pada ukuran layar kecil maupun besar.
4. **Analisis Statis & Pengujian**:
   ```powershell
   cd Android_app
   flutter analyze --no-pub
   flutter test --no-pub
   ```
   Wajib lulus dengan **0 issue** dan **100% tes berhasil**.
5. **Bangun APK Rilis & Terbitkan Otomatis ke Portal Web + OTA** (wajib Java 21 JBR Android Studio untuk AGP 8.11 + Kotlin 2.2):
   ```powershell
   $env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
   $env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
   flutter build apk --release --target-platform android-arm,android-arm64
   ```
   Pastikan versi di `Android_app/pubspec.yaml` (`version: X.Y.Z+BUILD`), `lib/services/platform_bridge.dart`, dan `lib/state/jws_controller.dart` sudah dinaikkan, verifikasi berkas `Android_app/build/app/outputs/flutter-apk/app-release.apk`, lalu **langsung terbitkan ke Web & OTA**:
   ```powershell
   cd ..\web_app
   npm run release
   ```
   Verifikasi `GET /api/public/manifest` (`latestApp.versionName`) dan `HEAD /api/public/download/app/latest.apk` (`200 OK`) agar link download Web & OTA Android langsung memakai APK terbaru.
