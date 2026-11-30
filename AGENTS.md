# AGENTS.md — Aturan Kerja, Arsitektur, Desain, Build & Git

Aturan ini berlaku untuk seluruh monorepo **JWS Al-JANNAH** (Embedded ESP32 + Android Flutter + Web Portal).

---

## 1. Peta Direktori & Sumber Kebenaran

| Area | Lokasi | Peran |
| :--- | :--- | :--- |
| **Firmware Entry** | `src/main.cpp`, `platformio.ini` | Bootstrap PCB (`PCB_A..D`), Saklar GPIO `34` Single-Mode AP/STA, NVS + LittleFS, mDNS `jws.local`, loop non-blocking |
| **Modul JWS ESP32** | `lib/Jws_Masjid/` | `config.h`, `secrets.h`, `gpio_switch.*`, `storage_manager.*` (NVS + LittleFS `/jws_config.json`), `license_manager.*` (HMAC-SHA256), `jws_display.*`, `wifi_portal.*`, `web_sync.*`, `WebHandler.cpp`, `Bagian_Remot_Wifi.cpp`, `PRayer.cpp`, `Tampilan.cpp` |
| **Aplikasi Android** | `Android_app/` | Aplikasi Flutter (`lib/`), native Android bridge (`MainActivity.kt`), tes (`test/`), spesifikasi (`PRD.md`, `THEME_IMPLEMENTATION_SUMMARY.md`) |
| **Portal Web & Sync** | `web_app/` | Monorepo npm workspaces (`shared`, `backend`, `frontend`), PM2 (`ecosystem.config.cjs`), Nginx UI (`nginx/`), build-only bundler (`scripts/`) |
| **CI/CD GitHub Actions** | `.github/workflows/ci-cd.yml` | Cek sinkronisasi kontrak, build ESP32 + APK + Web bundle, deploy build-only ke Proxmox (PM2) |
| **Arsitektur & Graphify** | `ARCHITECTURE.md`, `graphify-out/` | Peta arsitektur lengkap, EEPROM map 2048B, dan knowledge graph kode (`GRAPH_REPORT.md`, `graph.json`, `graph.html`) |
| **Customizations & Skills** | `.agents/` | Definisi agen (`agents/`), aturan modular (`rules/`), dan runbook skills (`skills/`, `skills.json`) |

---

## 2. Aturan Agen Bekerja & Efisiensi

1. **Graphify & Locate Before Read**: Gunakan `graphify query` (jika `graphify-out/graph.json` ada) untuk menelusuri arsitektur/relasi modul, lalu cari simbol spesifik dengan `Select-String` (atau `rg`) sebelum membuka file. Baca hanya rentang baris yang relevan; hindari membaca penuh `WebPage.h`, file font `lib/Adafruit-GFX-Library-master/Fonts/`, atau file hasil generate kecuali memang mengeditnya.
2. **Batch Paralel**: Gabungkan pencarian/pembacaan/edit file yang saling independen dalam satu giliran untuk meminimalkan latensi.
3. **YAGNI & Zero Bloat**: Jangan menambah library pihak ketiga jika stdlib (`dart:io`, Arduino/ESP32 SDK) atau native platform bridge sudah mencukupi. Jangan membuat abstraksi/interface untuk satu implementasi saja.
4. **Satu Kontrak Lintas-Target**: Setiap perubahan endpoint HTTP, perintah TCP, field JSON, atau alamat EEPROM di firmware WAJIB langsung disinkronkan ke `Android_app/lib/models/jws_models.dart`, `jws_protocol.dart`, `jws_client.dart`, dan `web_app/shared/`/`scripts/check-sync.mjs` pada sesi yang sama.
5. **Verifikasi Faktual**: Dilarang mengklaim build/test lulus tanpa menjalankannya setelah edit terakhir.

---

## 3. Aturan Arsitektur & Kontrak Protokol

### 3.1 Arsitektur Embedded (ESP32)
- **Single-Active Mode & Saklar Fisik GPIO `34`**:
  - Dilarang memakai `WIFI_AP_STA` bersamaan. Mode dipilih saat boot lewat `MODE_SWITCH_PIN` (`GPIO 34`, debounce `100 ms`; butuh pull-up eksternal `10kΩ` ke `3.3V` bila memakai saklar SPST ke `GND`): `HIGH` = **Mode AP (`AL_JANNAH_JWS` / `11.11.11.11`)**, `LOW` = **Mode STA (Web Sync)**.
  - Perubahan saklar saat runtime (stabil `>= 150 ms`) menampilkan `"SWITCHING MODE..."`, menyimpan state ke NVS `sys_state`, lalu memanggil `ESP.restart()`.
  - `POST /api/wifi` dan `POST /api/wifi/config` hanya menyimpan SSID/password ke NVS `wifi_creds` dan mengembalikan `200 OK` — **DILARANG** langsung menghubungkan router atau memanggil `ESP.restart()`.
- **Persistensi Terpisah (NVS + LittleFS + Mirror EEPROM)**:
  - **NVS (`Preferences`)**: `wifi_creds` (AP/STA kredensial + `has_creds`), `sys_state` (`last_mode`, `boot_count`), `nvs_license` (`is_licensed`, `tier`, `act_code`), `cloud_cfg` (`cloud_url`, `auto_ota`).
  - **LittleFS (`/jws_config.json`)**: seluruh parameter sholat, iqomah, pesan RGB565, dan konfigurasi panel HUB75 via `ArduinoJson` (atomik `.tmp` rename + fallback `loadDefaultConfig()`).
- **Lisensi Perangkat (`HMAC-SHA256`)**:
  - `Device_ID` deterministik dari `ESP.getEfuseMac()` (`JWS-XXXXXX-XXXX`). Bila `UNLICENSED`, panel LED terkunci pada banner aktivasi dan endpoint mutasi (`POST /api/config`, `/api/settings`, `/api/audio`) mengembalikan `403`. Aktivasi lewat `POST /api/activate` (Mode AP) atau Zero-Touch `GET /api/device/status` (Mode STA).
- **Dual Network Channel**:
  - **TCP Port `137`** (`Bagian_Remot_Wifi.cpp`): perintah baris (`\n`) untuk kontrol real-time & sinkronisasi cepat (`ZDTddMMyyHHmmss`, `ZPO`, `ZRB`, `ZBB<n>`, `YBL<0..255>`, `YBZ<0|1>`, `YI1/4/5/6/7`, `YMP<1..20>`, `YMS`, `VOL|<0..30>`).
  - **HTTP Port `80`** (`WebHandler.cpp`): konfigurasi terstruktur, OTA lokal & Cloud OTA/Sync (`GET/POST /api/settings`, `GET/POST /api/config`, `GET /api/info`, `POST /api/system`, `GET /api/wifi/scan`, `GET /api/scan`, `POST /api/wifi/config`, `POST /api/wifi`, `POST /api/activate`, `GET/POST /api/audio`, `POST /api/play`, `POST /api/stop`, `POST /api/volume`, `POST /api/ota`, `GET/POST /api/cloud`, `POST /api/cloud/ota`, `POST /api/cloud/sync`).
- **Peta EEPROM (Kritis — `EEPROM.begin(2048)` — Jangan Tumpang Tindih)**:
  - `0..35`: `struct_prm` + `Iqomah[1,4,5,6,7]` + koreksi `k1,k4,k5,k6,k7`.
  - `100..239` + `240`: `info1` + `MessageStyle` (`i1`).
  - `250..389` + `390`: `info2` + `MessageStyle` (`i2`).
  - `400..539` + `540`: `info3` + `MessageStyle` (`i3`).
  - `550..619` + `620`: `n_masjid` + `MessageStyle` (`pesan`).
  - `630..699` + `700`: `teks_sholat` + `MessageStyle` (`shl`).
  - `710..779` + `780`: `teks_jumat` + `MessageStyle` (`jum`).
  - `800..830` (`ap_ssid`), `850..912` (`ap_pw`), `920` (`hide_ssid`), `940` (`default_pcb`), `950` (`active_pcb`), `960..964` (panel width/height/count/scan/driver).
  - `1100`: `AudioConfig PrmAudio` (`q/t/a/i`, `al_*`, `sc_*`, `vol`).
  - `1200..1303`: `sta_ssid` & `sta_pw`.
  - `1350..1512`: `cloud_url` (128 B), `device_id` (32 B), `auto_ota` (1 B).
  - **Catatan**: Gunakan `POST /api/settings` atau `/api/config` untuk pesan (hindari perintah legacy `XNM`/`XN1..4` yang offset-nya bertabrakan).

### 3.3 Arsitektur Web Portal (`web_app/`)
- Monorepo npm workspaces (`shared`, `backend`, `frontend`): backend Express TypeScript -> `dist/` (zero native C++ addons, persistensi atomik di `DATA_DIR/db.json` + `uploads/`), frontend React + Vite -> `frontend/dist/`.
- **Autentikasi RBAC 3 Role & Workflow Rilis**: `CUSTOMER` (daftar Device_ID, generate `Activation_Code` HMAC-SHA256 sesuai kuota, push `pendingConfig` ke Mode STA, unduh firmware `PUBLISHED`), `PROGRAMMER` (upload `.bin` awal berstatus `DRAFT`), `SUPER_ADMIN` (approve `DRAFT -> PUBLISHED`, manajemen user/kuota, revoke/override lisensi, pricing, Cloudflare, & fleet).
- **Endpoint Mode STA**: `GET /api/device/status?id=...` (Zero-Touch Activation), `GET /api/firmware/check`, serta `POST /api/public/device/sync` (pengiriman telemetry + penarikan `pendingConfig`).
- Server Proxmox hanya menerima hasil build (`web_app/deploy-bundle` via `npm run bundle`) dan dijalankan native dengan PM2 (`ecosystem.config.cjs`) di belakang Nginx UI + Cloudflare.

### 3.2 Arsitektur Android App (Flutter)
- **Dependency Direction Ketat**:
  - `lib/models/` — model data murni + konversi JSON & RGB565 (tanpa UI/IO).
  - `lib/utils/` — logika murni (hisab `PrayerCalculator`, Hijriah/Pasaran, Qibla) tanpa `BuildContext`/IO.
  - `lib/services/` — `JwsProtocol`, `JwsClient` (`dart:io` Socket + HttpClient), `PlatformBridge` (`MethodChannel` / `EventChannel`).
  - `lib/state/` — `AuthController` (RBAC, sesi, tema) & `JwsController` (state perangkat, `SharedPreferences`).
  - `lib/pages/` & `lib/widgets/` — UI murni; DILARANG membuka `Socket`, `HttpClient`, atau `MethodChannel` langsung dari widget.
- **Native Bridge (`MainActivity.kt`)**:
  - WiFi scan, connect (`WifiNetworkSpecifier` API 29+ & fallback `WifiManager` API 24–28), `bindProcessToNetwork`, mDNS `jws.local`, GPS `LocationManager`, picker `.bin` (ukuran byte akurat), dan sensor kompas wajib lewat `MainActivity.kt` tanpa menambah plugin pihak ketiga yang rapuh.

---

## 4. Aturan Desain UI/UX, Hardware & Keamanan

### 4.1 Desain UI/UX Android
- **Palet Tema (`lib/theme/app_theme.dart`)**:
  - Primary: `#FDBA21` (`onPrimary: #0F172A` untuk kontras WCAG AA).
  - Light: Bg `#F8FAFC`, Surface `#FFFFFF`, Text `#1E293B`, Muted `#64748B`, Border `#E2E8F0`.
  - Dark: Bg `#0F172A`, Surface `#1E293B`, Text `#F8FAFC`, Muted `#94A3B8`, Border `#334155`.
  - Status (`AppStatusColors`): Success, Danger, Info, Warning; dukung toggle Light/Dark persisten.
- **Konektivitas Lokal-First**: Seluruh kontrol harus berjalan offline tanpa internet (`usesCleartextTraffic="true"` untuk `11.11.11.11` & `jws.local`).
- **Standar Desain Full-Screen & Lintas-Layar (Wajib)**: Setiap pembuatan halaman baru atau perubahan UI di Web maupun Android WAJIB mematuhi `.agents/rules/04-responsive-ui-and-viewport.md` dan skill `responsive-ui-audit` — memanfaatkan viewport penuh (`100dvh` & lebar fluid hingga monitor `1920px+`), navigasi mobile rapi, nol horizontal overflow, nol elemen menumpuk, dan teruji di HP (`360px`), Tablet (`768px`), Laptop (`1366px`), dan Desktop (`1920px`).

### 4.2 Keamanan & RBAC
- Role: `Admin` (penuh), `Manager` (operasional + sistem/WiFi/panel), `Operator` (operasional harian masjid).
- **Double Guard**: Sembunyikan menu terlarang di `MainShell` DAN blokir akses langsung di dalam widget halaman (`FirmwarePage`, `AccountManagerPage`, `SistemPage`).
- Password akun wajib di-hash (`SHA-256` + salt acak). Akun `Super@admin` dan akun yang sedang login dilarang dihapus; registrasi publik hanya boleh membuat `Manager` atau `Operator`.

### 4.3 Desain Embedded
- **Non-Blocking Loop**: Jangan taruh `delay()` panjang di `loop()` atau handler tampilan (`Tampilan.cpp`).
- **Abstraksi Pin**: Selalu baca pin melalui `ACTIVE_PIN.*`; cek `if (ACTIVE_PIN.RELAY != -1)` sebelum `pinMode`/`digitalWrite`.
- **Feedback & Daya**: Simpan konfigurasi penting harus memberi feedback `beep()` (jika buzzer aktif) dan menjaga batas kecerahan malam (`23:00–03:30`).

---

## 5. Aturan Source Code & Modularisasi

1. **Single Responsibility & Ukuran Modul**:
   - 1 file = 1 domain fitur/tanggung jawab; pecah widget sub-komponen ke private widget di file yang sama atau `lib/widgets/` bila halaman melewati ~400 baris.
   - Fungsi ringkas dengan *early return*; parameterisasi varian berulang (hindari copy-paste blok UI atau parser).
2. **Embedded C++ (`src/`, `lib/Jws_Masjid/`)**:
   - Deklarasi di `.h`, implementasi di `.cpp`. Hindari duplikasi definisi global.
   - Minimalkan penggunaan `String` dinamis di jalur berulang `loop()`; utamakan `snprintf`/buffer tetap dan `StaticJsonDocument` berukuran terukur.
   - Jaga pemakaian **Flash <= 90%** (app partition ~1.3 MB, sudah termasuk TLS `WiFiClientSecure` untuk Cloud OTA HTTPS) agar update OTA tetap aman.
3. **Flutter/Dart & Kotlin (`Android_app/`)**:
   - Nol issue pada `flutter analyze --no-pub`.
   - Selalu cek `mounted` / `context.mounted` sebelum memakai `BuildContext` sesudah `await`.
   - Selalu `dispose()` controller/timer/animasi di `State.dispose()` dan lepaskan receiver/callback/sensor di `MainActivity.onDestroy()`.
   - Pertahankan komentar/docstring non-trivial yang sudah ada.
4. **Pengujian**: Setiap perubahan pada hisab sholat, format protokol, serialisasi JSON, atau RBAC wajib disertai unit/widget test di `Android_app/test/`.

---

## 6. Cara Membuat, Mengeksekusi, & Build Gate (Wajib)

### 6.1 Embedded ESP32 (CWD: root repository)
- **Compile / Build Gate**: `pio run`
- **Upload USB**: `pio run -t upload` (default `COM15` di `platformio.ini`)
- **Serial Monitor**: `pio device monitor -b 115200`
- **Firmware OTA**: Naikkan `FIRMWARE_VERSION` di `lib/Jws_Masjid/WebHandler.cpp`, jalankan `pio run`, lalu gunakan `.pio/build/esp32doit-devkit-v1/firmware.bin`.

### 6.2 Android Flutter (CWD: `Android_app/`)
- **Ambil Dependensi**: `flutter pub get`
- **Static Analysis & Test Gate**:
  - `flutter analyze --no-pub` (wajib 0 issues)
  - `flutter test --no-pub` (wajib 100% pass)
- **Build APK Gate** (gunakan JBR Java 21 Android Studio agar kompatibel dengan AGP 8.11 + Kotlin 2.2):
  ```powershell
  $env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
  $env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
  flutter build apk --release
  ```
- **Jalankan di Device**: `flutter run`

### 6.3 Web Portal Monorepo (CWD: `web_app/`)
- **Install & Build Gate**: `npm ci` (atau `npm install`), `npm run build`, `npm test`, `npm run check:sync`, `npm run bundle`
- **Deploy Native PM2 di Server**: hanya kirim folder `deploy-bundle/`, lalu jalankan `npm install --omit=dev && pm2 startOrReload ecosystem.config.cjs --env production`

> **Aturan Keras**: Jangan menyatakan tugas selesai sebelum seluruh gate yang relevan dengan file yang diubah (`pio run` untuk C++, `flutter analyze` + `flutter test` + `flutter build apk` untuk Android, dan `npm run build` + `npm test` + `npm run check:sync` + `npm run bundle` + audit viewport responsif untuk Web/UI) benar-benar lulus.

---

## 7. Aturan Git Lokal & Commit Otomatis

1. **Commit Wajib Setelah Perubahan**: Setelah perubahan kode selesai **dan** build/test gate lulus, agen WAJIB melakukan commit ke repository Git lokal sebelum mengakhiri tugas.
2. **Kebersihan Staging**: Periksa `git status` sebelum commit. DILARANG meng-commit file build, cache, log sementara, atau artefak besar (`.pio/`, `.cache/`, `.clangd`, `compile_commands.json`, `Android_app/build/`, `*.apk`, `.dart_tool/`).
3. **Format Pesan Commit** (Conventional Commits):
   - `<type>(<scope>): <ringkasan singkat>`
   - Contoh: `feat(android): tambah preview LED`, `fix(esp32): perbaiki offset audio`, `chore(rules): tambah AGENTS.md`, `test(android): tambah uji RBAC`.
4. **Keamanan Git**: Jangan jalankan `git push`, `git reset --hard`, atau ubah riwayat commit lama tanpa perintah eksplisit user.
