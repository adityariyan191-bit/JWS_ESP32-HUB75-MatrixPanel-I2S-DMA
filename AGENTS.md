# AGENTS.md — Aturan Kerja, Arsitektur, Desain, Build & Git

Aturan ini berlaku untuk seluruh monorepo **JWS Al-JANNAH** (Firmware ESP32 + Android Flutter + Portal Web).

---

## 1. Peta Direktori & Sumber Kebenaran

| Area | Lokasi | Peran |
| :--- | :--- | :--- |
| **Titik Masuk Firmware** | `src/main.cpp`, `platformio.ini` | Inisialisasi PCB (`PCB_A..D` + Custom GPIO `5`, bawaan `DEFAULT_PCB=2` PCB Hijau), awal nyala Mode AP lalu Mode STA sesudah config WiFi & restart (fallback `GPIO 0`), NVS + LittleFS, mDNS `jws.local`, loop non-blokir |
| **Modul JWS ESP32** | `lib/Jws_Masjid/` | `config.h`, `secrets.h`, `gpio_switch.*`, `storage_manager.*` (NVS + LittleFS `/jws_config.json`), `license_manager.*` (`ECDSA P-256` terikat panel), `jws_display.*`, `wifi_portal.*`, `web_sync.*`, `WebHandler.cpp`, `Bagian_Remot_Wifi.cpp`, `PRayer.cpp`, `Tampilan.cpp` |
| **Aplikasi Android** | `Android_app/` | Aplikasi Flutter (`lib/`), jembatan native Android (`MainActivity.kt`), pengujian (`test/`), spesifikasi (`PRD.md`, `THEME_IMPLEMENTATION_SUMMARY.md`) |
| **Portal Web & Sinkron** | `web_app/` | Monorepo npm workspaces (`shared`, `backend`, `frontend`), PM2 (`ecosystem.config.cjs`), Nginx UI (`nginx/`), pemaket hasil build (`scripts/`) |
| **CI/CD GitHub Actions** | `.github/workflows/ci-cd.yml` | Pemeriksaan sinkronisasi kontrak, build ESP32 + APK + bundel Web, deploy hasil build ke Proxmox (PM2) |
| **Arsitektur & Graphify** | `ARCHITECTURE.md`, `graphify-out/` | Peta arsitektur lengkap, peta EEPROM 2048B, serta graf pengetahuan kode (`GRAPH_REPORT.md`, `graph.json`, `graph.html`) |
| **Kustomisasi & Workflow** | `.agents/` | Definisi agen (`agents/`), aturan modular (`rules/`), panduan operasional terperinci (`workflows/`), dan keahlian (`skills/`, `skills.json`) |

---

## 2. Aturan Agen Bekerja, Bahasa, & Efisiensi

1. **Bahasa Indonesia Wajib (`.agents/rules/05-bahasa-indonesia-wajib.md`)**:
   - Seluruh aturan agen, dokumentasi, komentar kode (`#`, `;`, `//`, `///`, `/* ... */`), docstring, nama pengujian, teks UI, pesan error pengguna, dan penamaan simbol baru sebisa mungkin wajib memakai **Bahasa Indonesia** yang jelas (kecuali kata kunci sintaks, API resmi SDK/framework, rute `/api/...`, perintah TCP, serta field JSON kontrak lintas-target yang harus identik).
2. **Ikuti Workflow Spesifik (`.agents/rules/06-ikuti-workflow-spesifik.md`, `07-bitmap-multipanel-dan-lisensi.md`, & `08-reaktivitas-state-ui.md`)**:
   - Sebelum menyunting kode, tampilan/bitmap LED, UI interaktif Android/Web, atau melakukan rilis, wajib baca workflow terkait di `.agents/workflows/`: `01-workflow-firmware-esp32.md`, `02-workflow-android-flutter.md`, `03-workflow-portal-web-devops.md`, `04-workflow-rilis-ota-dan-sinkronisasi.md`, `05-workflow-kualitas-bahasa-dan-git.md`, serta `.agents/rules/07-bitmap-multipanel-dan-lisensi.md` (alur bitmap PROGMEM -> folder PNG audit `Contoh Data/tampilan/` -> adaptif multi-panel `P10/P5/P4/P2` `1x1..6x6` otomatis + setting panel sebelum lisensi) dan `.agents/rules/08-reaktivitas-state-ui.md` (self-listening sub-halaman `bukaSubHalaman`, update optimistik + rollback, sinkronisasi state seketika).
3. **Graphify & Cari Simbol Terlebih Dahulu**: Gunakan `graphify query` (jika `graphify-out/graph.json` ada) untuk menelusuri arsitektur/relasi modul, lalu cari simbol spesifik dengan `Select-String` (atau `rg`) sebelum membuka berkas. Baca hanya rentang baris yang relevan; hindari membaca penuh `WebPage.h`, berkas font `lib/Adafruit-GFX-Library-master/Fonts/`, atau berkas hasil generate kecuali memang menyuntingnya.
4. **Batch Paralel**: Gabungkan pencarian, pembacaan, dan penyuntingan berkas yang saling independen dalam satu giliran untuk meminimalkan latensi.
5. **Ringkas Tanpa Mengada-Ada (YAGNI)**: Jangan menambah pustaka pihak ketiga jika pustaka standar (`dart:io`, Arduino/ESP32 SDK) atau jembatan native platform sudah mencukupi. Jangan membuat abstraksi untuk satu implementasi saja.
6. **Satu Kontrak Lintas-Target**: Setiap perubahan endpoint HTTP, perintah TCP, field JSON, atau alamat EEPROM di firmware WAJIB langsung disinkronkan ke `Android_app/lib/models/jws_models.dart`, `jws_protocol.dart`, `jws_client.dart`, dan `web_app/shared/`/`scripts/check-sync.mjs` pada sesi yang sama.
7. **Verifikasi Faktual**: Dilarang mengklaim build/uji lulus tanpa menjalankannya setelah penyuntingan terakhir.

---

## 3. Aturan Arsitektur & Kontrak Protokol

### 3.1 Arsitektur Firmware (ESP32)
- **Mode Tunggal Aktif (Awal Mode AP -> Konfigurasi WiFi -> Restart -> Mode STA)**:
  - Dilarang memakai `WIFI_AP_STA` bersamaan. Saat awal nyala (belum ada `sta_ssid` atau `sta_mode == false`), ESP32 selalu menyala dalam **Mode AP (`<Nama Masjid/Mushola>_JWS-XXXXXX-XXXX` / `11.11.11.11`, fallback `AL_JANNAH_JWS`)**.
  - `POST /api/wifi` dan `POST /api/wifi/config` menyimpan kredensial router (`sta_ssid`, `sta_pw`, `has_creds = true`, `sta_mode = true`) ke NVS `wifi_creds` dan mengembalikan `200 OK` (hanya restart bila `restart_now` diminta atau lewat `POST /api/wifi/mode`, `ZRB`/`ZST`, atau cabut-colok daya).
  - Setelah direstart dengan kredensial valid (`sta_mode = true`), ESP32 otomatis masuk **Mode STA (Sinkron Web)**. Bila kredensial baru gagal tersambung `>= 45 detik` (`sta_ok == false`), ESP32 otomatis fallback ke Mode AP agar tidak terkunci. Tombol fisik `BOOT` (`GPIO 0`, tahan `>= 3 detik` saat STA) atau `POST /api/wifi/mode` (`ZAP`) juga dapat memulihkan Mode AP kapan saja.
- **Penyimpanan Terpisah (NVS + LittleFS + Cermin EEPROM)**:
  - **NVS (`Preferences`)**: `wifi_creds` (kredensial AP/STA + `has_creds`, `sta_mode`, `sta_ok`), `sys_state` (`last_mode`, `boot_count`), `nvs_license` (`is_licensed`, `tier`, `act_code`), `cloud_cfg` (`cloud_url`, `auto_ota`), `hw_cfg` (pin GPIO kustom bila `pcb_config == 5`; bawaan firmware `DEFAULT_PCB = 2` PCB Hijau).
  - **LittleFS (`/jws_config.json`)**: seluruh parameter sholat, iqomah, pesan RGB565, konfigurasi panel HUB75, GPIO kustom, serta `cfg_ver` (`uint64_t`) via `ArduinoJson` (ganti nama atomik `.tmp` + `POST /api/config/import` + cadangan `loadDefaultConfig()`).
- **Lisensi Perangkat Asimetris (`ECDSA P-256`) Terikat Panel (`JWS2`)**:
  - `Device_ID` deterministik dari `ESP.getEfuseMac()` (`JWS-XXXXXX-XXXX`). Sandi WiFi AP bawaan diturunkan unik per unit (`JWS@XXXXXXXX` memakai `JWS_WIFI_AP_SECRET` terpisah). Kode aktivasi resmi (`JWS2.<P|S>.<W>x<H>.<C>x<R>.<EPOCH>.<sig86>`) **hanya** dapat ditandatangani Private Key server Portal Web; firmware & APK hanya menanam **Public Key** `secp256r1`. Perubahan ukuran/jumlah/baris panel otomatis mencabut lisensi (`revoke()`) dan menaikkan `lic_epoch++` di NVS sehingga kode lama tidak berlaku lagi meski kembali ke ukuran awal. Saat `UNLICENSED`, panel menampilkan **Layar Tes Panel & Terkunci**, pengaturan panel lewat `POST /api/system` (field panel saja) tetap terbuka agar pengguna memverifikasi panel utuh sebelum aktivasi, sementara konfigurasi operasional lainnya mengembalikan `403`. Aktivasi lewat `POST /api/activate` (Mode AP) atau `GET /api/device/status` dengan `X-JWS-Proof` (Mode STA).
- **Kanal Jaringan Ganda, TLS Pinning, & OTA Terenkripsi (`JWSPKG02`)**:
  - **TCP Port `137`** (`Bagian_Remot_Wifi.cpp`): perintah baris (`\n`) untuk kendali waktu-nyata & sinkronisasi cepat (`ZDTddMMyyHHmmss`, `ZPO`, `ZRB`, `ZAP`, `ZST`, `ZBB<n>`, `YBL<0..255>`, `YMD<0..9>`, `YBZ<0|1>`, `YI1/4/5/6/7`, `YMP<1..20>`, `YMS`, `VOL|<0..30>`, `YTW|...`).
  - **HTTP Port `80`** (`WebHandler.cpp`): konfigurasi terstruktur, ekspor/impor config v2, OTA lokal & Cloud OTA/Sinkron (`GET/POST /api/settings`, `GET/POST /api/config`, `GET /api/config/export`, `POST /api/config/import`, `GET /api/info`, `POST /api/system`, `GET /api/wifi/scan`, `GET /api/scan`, `POST /api/wifi/config`, `POST /api/wifi`, `POST /api/wifi/mode`, `POST /api/activate`, `GET/POST /api/audio`, `POST /api/play`, `POST /api/stop`, `POST /api/volume`, `POST /api/ota`, `GET/POST /api/cloud`, `POST /api/cloud/ota`, `POST /api/cloud/sync`). Cloud STA HTTPS memverifikasi sertifikat lewat Root CA `cloud_ca.h` (`ISRG Root X1` & `GTS Root R4`).
  - **Kapsul Terenkripsi (`ota_capsule.*`)**: `/api/ota` dan Cloud OTA STA hanya menerima kapsul `JWSPKG02` (AES-256-CTR + `plainSha256` + tanda tangan asimetris **ECDSA P-256**), dekripsi streaming ke flash OTA, lalu tolak `.bin` polos, `JWSPKG01` lama, maupun unit `UNLICENSED` (`403`).
- **Peta EEPROM (Kritis — `EEPROM.begin(2048)` — Jangan Tumpang Tindih)**:
  - `0..35`: `struct_prm` + `Iqomah[1,4,5,6,7]` + koreksi `k1,k4,k5,k6,k7`.
  - `100..239` + `240`: `info1` + `MessageStyle` (`i1`).
  - `250..389` + `390`: `info2` + `MessageStyle` (`i2`).
  - `400..539` + `540`: `info3` + `MessageStyle` (`i3`).
  - `550..619` + `620`: `n_masjid` + `MessageStyle` (`pesan`).
  - `630..699` + `700`: `teks_sholat` + `MessageStyle` (`shl`).
  - `710..779` + `780`: `teks_jumat` + `MessageStyle` (`jum`).
  - `800..830` (`ap_ssid`), `850..912` (`ap_pw`), `920` (`hide_ssid`), `940` (`default_pcb`), `950` (`active_pcb`), `960..964` (lebar/tinggi/jumlah/scan/driver panel), `966` (`display_mode` `0..5`).
  - `1100`: `AudioConfig PrmAudio` (`q/t/a/i`, `al_*`, `sc_*`, `vol`).
  - `1200..1303`: `sta_ssid` & `sta_pw`.
  - `1350..1512`: `cloud_url` (128 B), `device_id` (32 B), `auto_ota` (1 B).
  - **Catatan**: Gunakan `POST /api/settings` atau `/api/config` untuk pesan (hindari perintah lama `XNM`/`XN1..4` yang offset-nya bertabrakan).

### 3.2 Arsitektur Aplikasi Android (Flutter)
- **Arah Ketergantungan Ketat**:
  - `lib/models/` — model data murni + konversi JSON & RGB565 (tanpa UI/IO).
  - `lib/utils/` — logika murni (hisab `PrayerCalculator`, Hijriah/Pasaran, Kiblat) tanpa `BuildContext`/IO.
  - `lib/services/` — `JwsProtocol`, `JwsClient` (`dart:io` Socket + HttpClient), `PlatformBridge` (`MethodChannel` / `EventChannel`).
  - `lib/state/` — `AuthController` (RBAC, sesi, tema, login fallback Portal Web) & `JwsController` (status perangkat, `SharedPreferences`).
  - `lib/pages/` & `lib/widgets/` — UI murni; DILARANG membuka `Socket`, `HttpClient`, atau `MethodChannel` langsung dari widget.
- **Jembatan Native (`MainActivity.kt`)**:
  - Pemindaian WiFi, sambungan (`WifiNetworkSpecifier` API 29+ & cadangan `WifiManager` API 24–28), `bindProcessToNetwork`, mDNS `jws.local`, GPS `LocationManager`, pemilih `.bin`/`.json`, ekspor config SAF (`saveJsonFile`), OTA APK in-app (`FileProvider` + `REQUEST_INSTALL_PACKAGES` + streaming SHA-256), dan sensor kompas wajib lewat `MainActivity.kt`.

### 3.3 Arsitektur Portal Web (`web_app/`)
- Monorepo npm workspaces (`shared`, `backend`, `frontend`): backend Express TypeScript -> `dist/` (nol addon C++ native, bind default `HOST=0.0.0.0:4000` untuk akses LAN + Nginx lokal, persistensi atomik di `DATA_DIR/db.json` + `uploads/`), frontend React + Vite (topbar SaaS 3 zona + `.account-popover` + `AuthPortalView` + riwayat login perangkat `jws_saved_accounts` + `host: true`) -> `frontend/dist/`.
- **Autentikasi RBAC 3 Peran & Alur Rilis**: `CUSTOMER` (kuota bawaan `0` — pendaftaran/generate ulang kode `JWS2` pasca switch panel memotong kuota atau diterbitkan `SUPER_ADMIN`, rekor lama ditandai `revoked: true`; dapat kirim `pendingConfig` ke Mode STA & unduh firmware `PUBLISHED`), `PROGRAMMER` (unggah `.bin` awal berstatus `DRAFT`), `SUPER_ADMIN` (setujui `DRAFT -> PUBLISHED`, kelola akun/kuota, terbitkan/cabut lisensi `ECDSA`, harga paket, Cloudflare, rilis APK & armada perangkat). Rahasia server dimuat lewat `.env` (`LICENSE_PRIVATE_KEY_FILE`, `OTA_ENC_SECRET`, `DEVICE_SYNC_KEY`, `JWT_SECRET`).
- **Endpoint Mode STA**: `GET /api/device/status?id=...` (aktivasi tanpa sentuh), `GET /api/firmware/check`, `GET /api/public/manifest`, `GET /api/public/download/app/latest.apk`, serta `POST /api/public/device/sync` (kirim telemetri + tarik `pendingConfig`).
- Server Proxmox hanya menerima hasil build (`web_app/deploy-bundle` via `npm run bundle`) dan dijalankan langsung dengan PM2 (`ecosystem.config.cjs`) di belakang Nginx UI + Cloudflare.

---

## 4. Aturan Desain UI/UX, Perangkat Keras & Keamanan

### 4.1 Desain UI/UX Android & Web
- **Palet Tema (`lib/theme/app_theme.dart`)**:
  - Utama: `#FDBA21` (`onPrimary: #0F172A` untuk kontras WCAG AA).
  - Terang: Latar `#F8FAFC`, Permukaan `#FFFFFF`, Teks `#1E293B`, Sekunder `#64748B`, Garis `#E2E8F0`.
  - Gelap: Latar `#0F172A`, Permukaan `#1E293B`, Teks `#F8FAFC`, Sekunder `#94A3B8`, Garis `#334155`.
  - Status (`AppStatusColors`): Sukses, Bahaya, Info, Peringatan; dukung tombol tema Terang/Gelap persisten.
- **Konektivitas Lokal-Utama**: Seluruh kendali harus berjalan luring tanpa internet (`usesCleartextTraffic="true"` untuk `11.11.11.11` & `jws.local`).
- **Standar Desain Layar Penuh & Lintas-Layar (Wajib)**: Setiap pembuatan halaman baru atau perubahan UI di Web maupun Android WAJIB mematuhi `.agents/rules/04-responsive-ui-and-viewport.md` dan keahlian `responsive-ui-audit` — memanfaatkan layar penuh (`100dvh` & lebar adaptif hingga monitor `1920px+`), navigasi mobile rapi, nol scroll horizontal, nol elemen menumpuk, dan teruji di HP (`360px`), Tablet (`768px`), Laptop (`1366px`), serta Desktop (`1920px`).

### 4.2 Keamanan & Hak Akses (RBAC)
- Peran Android: `Admin` (penuh), `Manager` (operasional + sistem/WiFi/panel), `Operator` (operasional harian masjid).
- **Penjagaan Ganda**: Sebelum perangkat terhubung & berlisensi aktif, `MainShell` mengunci seluruh menu pengaturan/dasbor dan hanya membuka `Koneksi WiFi`, `Aktivasi Lisensi` (wajib didahului **Setel & Tes Panel LED** serta konfirmasi panel tidak terpotong), `Update Aplikasi OTA`, serta Langkah 1 `Update Firmware JWS` di `NavigationBar` bawah. Setelah aktif, 5 menu utama (`Beranda`, `Jadwal`, `Pesan`, `Audio`, `WiFi`) tampil di Bottom `NavigationBar` dan menu lanjutan ada di `Drawer`; mengubah panel di `SistemPage` menampilkan peringatan keras bahwa lisensi akan hangus permanen. Sembunyikan menu terlarang RBAC di `MainShell` DAN blokir akses langsung di dalam widget halaman (`FirmwarePage`, `AccountManagerPage`, `SistemPage`). Riwayat login perangkat (`login_history_v1`) disimpan di `AuthController`.
- Kata sandi akun lokal APK di-hash memakai `HMAC-SHA256` iterasi 10.000 putaran (`v2:`) + salt acak (`AuthController`), tanpa menanamkan `licenseSecret` ataupun kunci dekripsi OTA di APK. Akun `Super@admin` dan akun yang sedang masuk dilarang dihapus; pendaftaran publik hanya boleh membuat `Manager` atau `Operator`.

### 4.3 Desain Perangkat Keras ESP32
- **Perulangan Non-Blokir**: Jangan taruh `delay()` panjang di `loop()` atau handler tampilan (`Tampilan.cpp`).
- **Abstraksi Pin**: Selalu baca pin melalui `ACTIVE_PIN.*`; periksa `if (ACTIVE_PIN.RELAY != -1)` sebelum `pinMode`/`digitalWrite`.
- **Umpan Balik & Daya**: Simpan konfigurasi penting harus memberi bunyi `beep()` (jika buzzer aktif) dan menjaga batas kecerahan malam (`23:00–03:30`).

---

## 5. Aturan Kode Sumber, Bahasa, & Modularisasi

1. **Bahasa Indonesia Konsisten**: Terapkan `.agents/rules/05-bahasa-indonesia-wajib.md` untuk seluruh penulisan kode baru, komentar `#`/`;`/`//`/`///`/`/* */`, catatan konfigurasi, docstring, teks antarmuka, serta dokumentasi.
2. **Tanggung Jawab Tunggal & Ukuran Modul**:
   - 1 berkas = 1 ranah fitur/tanggung jawab; pecah widget sub-komponen ke widget privat di berkas sama atau `lib/widgets/` bila halaman melewati ~400 baris.
   - Fungsi ringkas dengan pengembalian dini (*early return*); hindari duplikasi blok UI maupun parser.
3. **C++ ESP32 (`src/`, `lib/Jws_Masjid/`)**:
   - Deklarasi di `.h`, implementasi di `.cpp`. Hindari duplikasi definisi global.
   - Minimalkan `String` dinamis di jalur berulang `loop()`; utamakan `snprintf`/buffer tetap dan `StaticJsonDocument` berukuran terukur.
   - Jaga pemakaian **Flash <= 90%** (partisi aplikasi ~1.3 MB, sudah termasuk TLS `WiFiClientSecure` untuk Cloud OTA HTTPS) agar pembaruan OTA tetap aman.
4. **Flutter/Dart & Kotlin (`Android_app/`)**:
   - Nol temuan pada `flutter analyze --no-pub`.
   - Selalu periksa `mounted` / `context.mounted` sebelum memakai `BuildContext` sesudah `await`.
   - Selalu panggil `dispose()` controller/timer/animasi di `State.dispose()` dan lepaskan receiver/callback/sensor di `MainActivity.onDestroy()`.
   - Pertahankan komentar/docstring penting dan pastikan berbahasa Indonesia.
5. **Pengujian**: Setiap perubahan hisab sholat, format protokol, serialisasi JSON, atau RBAC wajib disertai pengujian unit/widget di `Android_app/test/` dengan judul & catatan berbahasa Indonesia.

---

## 6. Cara Membangun, Menjalankan, & Gerbang Build (Wajib)

### 6.1 Firmware ESP32 (Direktori kerja: root repositori)
- **Gerbang Kompilasi Semua Target (Wajib Semua 5 Environment)**:
  ```powershell
  pio run -e esp32doit-devkit-v1 -e pcb_a -e pcb_b -e pcb_c -e pcb_d
  ```
  Seluruh biner (`esp32doit-devkit-v1` -> `all` + `pcb_a..d` -> `1..4`) WAJIB dibangun dalam **satu sesi** dari `FIRMWARE_VERSION` & `FIRMWARE_VERSION_CODE` yang identik (Flash wajib `<= 90%`). Dilarang membiarkan target `all` tertinggal di versi lama saat `pcb_a..d` naik versi.
- **Unggah USB**: `pio run -t upload` (deteksi port serial otomatis oleh PlatformIO)
- **Monitor Serial**: `pio device monitor -b 115200`
- **Firmware OTA**: Naikkan `FIRMWARE_VERSION` & `FIRMWARE_VERSION_CODE` di `lib/Jws_Masjid/config.h` secara serentak, bangun kelima environment PlatformIO di atas, lalu segera jalankan `cd web_app && npm run release` agar kapsul `.jwspkg` terbaru untuk `all` dan `PCB 1..4` langsung terbit di Portal Web & Cloud OTA.

### 6.2 Android Flutter (Direktori kerja: `Android_app/`)
- **Unduh Paket**: `flutter pub get`
- **Analisis Statis & Gerbang Pengujian**:
  - `flutter analyze --no-pub` (wajib 0 temuan)
  - `flutter test --no-pub` (wajib 100% lulus)
- **Naikkan Versi Sebelum Rilis APK**: naikkan `version: X.Y.Z+BUILD` di `Android_app/pubspec.yaml` **beserta** fallback `versionName`/`versionCode` di `Android_app/lib/services/platform_bridge.dart` dan `Android_app/lib/state/jws_controller.dart` agar tidak ada mismatch versi saat membandingkan rilis Portal Web & OTA.
- **Gerbang Build APK** (pakai JBR Java 21 Android Studio + obfuscation simbol Dart & signing Release Keystore `key.properties` bila tersedia):
  ```powershell
  $env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
  $env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
  flutter build apk --release --target-platform android-arm,android-arm64 --obfuscate --split-debug-info=build/app/outputs/symbols
  ```
- **Rilis Otomatis Web & OTA (Wajib Setelah Build APK Lulus)**:
  - Segera setelah `flutter build apk --release` berhasil, **WAJIB langsung terbitkan APK & seluruh target firmware ke Portal Web & OTA**:
    ```powershell
    cd web_app
    npm run release
    ```
    (Untuk server jarak jauh/Proxmox: `node scripts/terbitkan-rilis.mjs --url https://jws.aljannah.my.id`. Skrip otomatis mengunggah APK serta kapsul `all`, `PCB A..D`, lalu menguji endpoint publik).
- **Jalankan di Perangkat**: `flutter run`

### 6.3 Monorepo Portal Web (Direktori kerja: `web_app/`)
- **Pasang & Gerbang Build**: `npm ci` (atau `npm install`), `npm run build`, `npm test`, `npm run check:sync`, `npm run bundle`, serta `npm run release` untuk merilis `.bin`/APK ke Portal Web & OTA (otomatis mendeteksi server lokal `:4000` atau memakai `--url <PORTAL_URL>`, lihat `.agents/workflows/04-workflow-rilis-ota-dan-sinkronisasi.md`).
- **Deploy PM2 Native di Server**: hanya kirim folder `deploy-bundle/`, lalu jalankan `npm install --omit=dev && pm2 startOrReload ecosystem.config.cjs --env production`.

### 6.4 Protokol Wajib Rilis End-to-End & Anti-Mismatch Versi OTA
1. **Sinkronisasi Semua PCB (`all` + `1..4`)**: Rilis firmware baru WAJIB memperbarui `latestFirmware` **dan setiap entri** `latestFirmwareByPcb` (`all`, `1`, `2`, `3`, `4`) ke `version` dan `versionCode` yang sama.
2. **Audit Verifikasi Pasca-Rilis Wajib**: Setelah `npm run release`, pastikan **seluruh** pengecekan berikut lulus tanpa kecuali:
   - `GET /api/public/manifest` -> `latestFirmware.version` & `latestFirmware.versionCode` == `config.h`; **setiap** key `latestFirmwareByPcb.all`, `'1'`, `'2'`, `'3'`, `'4'` == `config.h`; `latestApp.versionName` & `latestApp.versionCode` == `pubspec.yaml`.
   - `HEAD` ke setiap `downloadUrl` di `latestFirmwareByPcb` (`all`, `1..4`, sertakan header auth admin/`X-CI-Token` karena unduhan kapsul diproteksi) -> `200 OK` dengan `content-length > 0`.
   - `HEAD /api/public/download/app/latest.apk` -> `200 OK`, `content-length` identik byte `.apk` hasil build, dan `x-checksum-sha256` valid.
3. **Kejujuran Target Server Rilis**: Jika `PORTAL_URL` produksi (mis. `https://jws.aljannah.my.id`) tidak dapat dijangkau dari mesin dev saat rilis lokal, agen WAJIB menyatakan secara jujur dalam laporan akhir bahwa rilis baru baru terbit di server lokal (`127.0.0.1:4000`) dan perlu deploy/sinkron ulang ke server publik (atau `git push` + CI/CD atas izin pengguna).
4. **Kontrak Anti-Downgrade Aplikasi & Server**: Backend wajib memilih rilis `PUBLISHED` dengan `versionCode` tertinggi per target PCB; aplikasi Android wajib mempertahankan `lastDevicePcb` & `lastDeviceVersionCode` di `SharedPreferences` saat ponsel berpindah ke jaringan internet, serta memperingatkan pengguna di Langkah 1 bila rilis server atau isi brankas masih lebih lama daripada perangkat.

> **Aturan Keras**: Jangan menyatakan tugas selesai sebelum seluruh gerbang yang relevan dengan berkas terubah (`pio run -e esp32doit-devkit-v1 -e pcb_a -e pcb_b -e pcb_c -e pcb_d` untuk C++, `flutter analyze` + `flutter test` + `flutter build apk` + rilis Portal Web & verifikasi lengkap seluruh entri `/api/public/manifest` + `HEAD` tiap kapsul `.jwspkg` & `latest.apk` untuk Android/Firmware, serta `npm run build` + `npm test` + `npm run check:sync` + `npm run bundle` + audit layar responsif untuk Web/UI) benar-benar lulus.

---

## 7. Aturan Git Lokal & Commit Otomatis

1. **Commit Wajib Setelah Perubahan**: Setelah perubahan kode selesai **dan** gerbang build/uji lulus, agen WAJIB melakukan commit ke repositori Git lokal sebelum mengakhiri tugas.
2. **Kebersihan Staging**: Periksa `git status` sebelum commit. DILARANG me-commit berkas hasil build, cache, log sementara, atau artefak besar (`.pio/`, `.cache/`, `.clangd`, `compile_commands.json`, `Android_app/build/`, `*.apk`, `.dart_tool/`).
3. **Format Pesan Commit (Bahasa Indonesia)**:
   - `<tipe>(<lingkup>): <ringkasan singkat berbahasa Indonesia>`
   - Contoh: `feat(android): tambah pratinjau panel LED`, `fix(esp32): perbaiki offset audio`, `chore(aturan): tambah kewajiban bahasa Indonesia`, `test(android): tambah uji hak akses RBAC`.
4. **Keamanan Git**: Jangan jalankan `git push`, `git reset --hard`, atau ubah riwayat commit lama tanpa perintah eksplisit pengguna.
