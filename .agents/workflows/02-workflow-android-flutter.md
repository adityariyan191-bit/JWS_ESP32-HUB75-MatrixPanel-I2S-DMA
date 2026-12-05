# Workflow Detail 02: Pengembangan, OTA Self-Update, & Build Aplikasi Android Flutter

Panduan kerja terperinci bagi agen AI untuk seluruh pengembangan di `Android_app/` (`lib/`, `test/`, `android/`).

---

## 1. Arsitektur Lapisan Ketat (Searah)
1. `lib/models/` (`jws_models.dart`): model immutable (`JwsSettings`, `JwsPinoutConfig`, `JwsDeviceInfo`, `JwsAudioSettings`, `PortalManifest`), konversi RGB565 <-> `Color`, validasi pinout `JwsPinoutConfig.validate()`, dan helper `toConfigJson()`. **DILARANG** mengimpor `dart:io`, HTTP, atau widget UI (kecuali `package:flutter/material.dart` hanya untuk tipe `Color`).
2. `lib/utils/` (`prayer_calculator.dart`): hisab murni Kemenag RI, Hijriah, Pasaran Jawa, dan Kiblat tanpa `BuildContext` maupun IO.
3. `lib/services/` (`jws_protocol.dart`, `jws_client.dart`, `platform_bridge.dart`):
   - Seluruh komunikasi TCP `:137` dan HTTP `:80` / Portal HTTPS lewat `JwsClient` memakai satu instans `_http` (`HttpClient`) yang ditutup via `dispose()`.
   - Set `req.persistentConnection = false` untuk WebServer ESP32 lokal; streaming OTA `.bin` memakai chunk `32768 B` dan flush tiap `65536 B`.
   - Jembatan sistem Android lewat `PlatformBridge` ke `MainActivity.kt` (`MethodChannel` & `EventChannel`).
4. `lib/state/` (`auth_controller.dart`, `jws_controller.dart`):
   - Pengelola state (`ChangeNotifier`) + persistensi `SharedPreferences`.
   - Widget di `lib/pages/` & `lib/widgets/` **DILARANG** membuka `Socket`, `HttpClient`, atau `MethodChannel` langsung — semua harus lewat controller.
5. `lib/pages/` & `lib/widgets/`: antarmuka Material 3 (`#FDBA21` Terang/Gelap). Pecah komponen besar (> ~400 baris) ke `lib/widgets/` (contoh: `pinout_config_section.dart`, `app_update_sheet.dart`). Setiap widget/sub-halaman yang membaca controller (`bukaSubHalaman`/`Navigator.push`) WAJIB patuh pada `.agents/rules/08-reaktivitas-state-ui.md` (bungkus `ListenableBuilder`, optimistik + rollback di controller, `ValueKey` pada dropdown, sinkron draft via `addListener`).

---

## 2. Alur Autentikasi & Keamanan RBAC
- **Peran Android**: `Admin` (`UserRole.admin`), `Manager` (`UserRole.manager`), `Operator` (`UserRole.operator`).
- **Akun Lokal + Fallback Portal Web**:
  - Akun bawaan luring: `Super@admin` / `admin1234` (`super-admin-001`, tidak pernah memanggil API Portal dan tidak bisa dihapus/diturunkan perannya).
  - Login di `LoginPage` (`auth_pages.dart`) mendukung akun Portal Web (`admin@aljannah.id`, akun Customer/Programmer) lewat callback `portalLogin: widget.jws?.loginPortalAccount`:
    - `SUPER_ADMIN` & `PROGRAMMER` dipetakan ke `UserRole.admin`.
    - `CUSTOMER` dipetakan ke `UserRole.manager`.
    - Setelah verifikasi Portal berhasil, akun di-cache lokal ter-hash (`SHA-256 + salt`) sehingga sesi berikutnya tetap bisa masuk luring saat HP terhubung ke WiFi AP ESP32 tanpa internet.
- **Penjagaan Ganda UI, Bottom Navbar 5 Menu, & Riwayat Login**: sebelum perangkat terhubung dan teraktivasi (`isLicensed == true`), `MainShell` menampilkan `NavigationBar` bawah pra-koneksi (`Koneksi WiFi`, `Aktivasi Lisensi`, `Update Firmware JWS` Langkah 1, `Update Aplikasi OTA`) sambil mengunci seluruh menu setting/dasbor. Setelah aktif, 5 menu operasional utama (`Beranda`, `Jadwal`, `Pesan`, `Audio`, `WiFi`) tampil di **Bottom `NavigationBar`**, sedangkan menu lanjutan (`Durasi Iqomah`, `Alarm & Jadwal`, `Pengaturan Sistem`, `Update Firmware JWS`, `Kelola Akun`, `Update Aplikasi OTA`, `Keluar`) ditempatkan di `Drawer`. Riwayat akun berhasil masuk (`login_history_v1`) tersimpan di perangkat via `AuthController` untuk memudahkan pemilihan akun di `LoginPage`.

---

## 3. Native Bridge `MainActivity.kt` & Fitur Sistem Android
Seluruh fitur platform wajib lewat `MainActivity.kt` (tanpa menambah plugin pub pihak ketiga yang rapuh):
1. **WiFi Scan, Connect & Binding (`bindProcessToNetwork`)**: dukung `WifiNetworkSpecifier` (API 29+) dan `WifiManager` (API 24–28) agar akses `11.11.11.11` tidak bocor ke data seluler. Panggil `unbindWifi()` sebelum menghubungi Portal Web internet.
2. **Setup Awal & File Config (`jws_config.json`)**:
   - Simpan ekspor `.json` lewat `saveJsonFile` (`ACTION_CREATE_DOCUMENT`).
   - Impor `.json` lewat `pickBinFile()` + validasi ukuran `<= 256 KB` -> kirim ke `POST /api/config/import`.
   - Default PCB di model & form adalah **Tipe 2 (`PCB_B` / PCB Hijau)**.
3. **Update Aplikasi via OTA Langsung dari Server**:
   - UI tersedia untuk **semua peran** lewat Drawer (`MainShell`) -> `Update Aplikasi (v...)` dan tombol `Update OTA` di `FirmwarePage` (`app_update_sheet.dart`).
   - Alur kerja:
     1. Panggil `platform.unbindWifi()` lalu cek `GET /api/public/manifest` ke `_portalUrl`.
     2. Selesaikan URL unduhan lewat `resolvePortalAppDownloadUrl()` (jika server mengembalikan `127.0.0.1`/`localhost`, petakan ulang ke host/port `_portalUrl`).
     3. Unduh `.apk` ke `Directory.systemTemp/updates/` dengan progres byte, lalu verifikasi **SHA-256 streaming** (`sha256.bind(file.openRead()).first`).
     4. Luncurkan installer via `installApk` (`FileProvider` otoritas `${applicationId}.fileprovider`, `<paths>` di `res/xml/file_paths.xml`, izin `REQUEST_INSTALL_PACKAGES`). Pada Android 8+, jika `canRequestPackageInstalls()` belum aktif, arahkan ke `Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES` dan tampilkan panduan jelas ke pengguna.

---

## 4. Aset Ikon Launcher, Siklus Hidup, & Audit Layar
- **Ikon Aplikasi**: simpan ikon JWS Al-JANNAH di `res/mipmap-mdpi..xxxhdpi/ic_launcher.png` serta Adaptive Icon API 26+ (`res/mipmap-anydpi-v26/ic_launcher*.xml`, `res/values/ic_launcher_background.xml`, `res/drawable-mdpi..xxxhdpi/ic_launcher_foreground.png`).
- **Siklus Hidup**: selalu periksa `mounted` / `context.mounted` sesudah `await`, selalu `dispose()` controller/timer di widget dan `JwsController.dispose()` (`client.dispose()`), serta bersihkan receiver/sensor di `MainActivity.onDestroy()`.
- **Anti-Overflow Drawer & Halaman**: pastikan Drawer membungkus seluruh menu + aksi bawah (`Update Aplikasi`, `Keluar`) dalam **satu** `ListView` yang dapat digulir sehingga tidak pernah terpotong pada layar pendek atau lanskap `1024x768`.

---

## 5. Gerbang Uji & Build APK Rilis (Wajib Lulus 100%)
```powershell
cd Android_app
flutter analyze --no-pub
flutter test --no-pub --timeout 30s
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
flutter build apk --release
```
- `flutter analyze`: wajib `No issues found!`.
- `flutter test`: wajib `All tests passed!` (mencakup `responsive_layout_test.dart` pada `360x780` & `1024x768` tanpa *hit-test warning* maupun *RenderFlex overflow*).
- `build.gradle.kts` wajib mempertahankan `isMinifyEnabled = true` & `isShrinkResources = true` (R8 + `proguard-rules.pro`), menghasilkan `Android_app/build/app/outputs/flutter-apk/app-release.apk`.

---

## 6. Rilis Otomatis APK ke Portal Web & OTA (Wajib Setelah Build Sukses)

Setiap perubahan kode Android yang menghasilkan `app-release.apk` baru **WAJIB langsung diterbitkan** agar tautan download di Portal Web maupun fitur **Update Aplikasi (OTA)** tidak tertinggal versi lama:
1. Naikkan `version: X.Y.Z+BUILD` di `Android_app/pubspec.yaml` beserta nilai fallback di `lib/services/platform_bridge.dart` (`getAppVersionInfo`) dan `lib/state/jws_controller.dart`.
2. Jalankan `flutter analyze --no-pub && flutter test --no-pub --timeout 30s && flutter build apk --release`.
3. Segera terbitkan ke Portal Web & OTA:
   ```powershell
   cd web_app
   npm run release
   ```
   (Gunakan `--url <PORTAL_URL>` bila Portal berada di host/domain eksternal; tanpa `--url`, skrip otomatis mendeteksi Portal aktif pada `http://127.0.0.1:4000` atau fallback ke `DATA_DIR/db.json`).
4. Verifikasi `GET /api/public/manifest` (`latestApp.versionName` & `latestApp.versionCode` cocok dengan `pubspec.yaml`) dan `HEAD /api/public/download/app/latest.apk` (`200 OK`, `content-length` sama dengan `.apk` hasil build).
