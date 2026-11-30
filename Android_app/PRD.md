# Product Requirements Document (PRD) — Aplikasi Android JWS MAS R.

> **Cakupan Dokumen:** PRD lengkap mencakup tujuan produk, pengguna & hak akses, arsitektur komunikasi perangkat, alur pengguna, spesifikasi kebutuhan fungsional per modul, struktur data & persistensi, kebutuhan non-fungsional, serta catatan gap implementasi aktual. **Spesifikasi desain visual (tata letak, warna, tipografi, ikonografi, dan wireframe) dikecualikan sesuai permintaan.**

---

## 1. Ringkasan Produk & Identitas Teknis

| Atribut | Nilai Terimplementasi di Kode |
| :--- | :--- |
| **Nama Produk** | `JWS MAS R.` (`JWS AL-BAROKAH DIGITAL` / `JWS P5 AL-Barokah`) |
| **Platform** | Android Native (Kotlin `2.0.21`, Java 11, ViewBinding) |
| **Package / Application ID** | `com.example.myapplication` |
| **Versi Aplikasi** | `versionCode: 1`, `versionName: "1.0"` |
| **Target & Minimum SDK** | `minSdk: 24` (Android 7.0), `compileSdk: 34`, `targetSdk: 34` |
| **Perangkat Target** | Controller Jadwal Waktu Sholat (JWS) LED Matrix berbasis **ESP32** + modul audio **DFPlayer Mini (SD Card)** |

### 1.1 Latar Belakang & Masalah yang Diselesaikan
Pengurus masjid/takmir membutuhkan cara praktis melalui ponsel Android untuk mengoperasikan papan informasi Jadwal Waktu Sholat (JWS) berbasis LED Matrix tanpa harus membongkar perangkat atau menggunakan antarmuka serial/web manual yang teknis. Aplikasi bertindak sebagai panel kendali lokal melalui jaringan WiFi (AP langsung dari ESP32 maupun jaringan lokal bersama/STA).

### 1.2 Tujuan Produk
1. Memungkinkan pengendalian perangkat JWS ESP32 secara lokal melalui koneksi WiFi (TCP Socket & HTTP REST API).
2. Menyediakan perhitungan jadwal waktu sholat standar Kementerian Agama RI & Lembaga Falakiyah NU serta penjelajahan jadwal multi-hari.
3. Memberikan kontrol terpusat atas durasi iqomah, pesan berjalan (running text), parameter panel LED, audio DFPlayer, alarm harian, dan pembaruan firmware OTA.
4. Membatasi fitur berisiko tinggi (update firmware OTA dan manajemen akun) hanya kepada pengguna berhak akses `Admin`.

### 1.3 Ruang Lingkup (Scope)
- **Dalam Ruang Lingkup (In-Scope):**
  - Autentikasi & manajemen akun multi-role lokal (`Admin`, `Manager`, `Operator`).
  - Pemindaian WiFi lokal, penyambungan langsung ke AP controller ESP32, dan network binding Android.
  - Sinkronisasi info perangkat (`/api/info`), konfigurasi (`/api/settings`), GPS lokasi, dan waktu RTC.
  - Pengaturan kecerahan panel LED, daya panel, dan reboot controller.
  - Kalkulasi waktu sholat harian & rentang 61 hari beserta konversi kalender Hijriah perkiraan.
  - Pengaturan durasi iqomah 5 waktu sholat.
  - Pengelolaan 5 slot teks panel (1 nama masjid/pesan utama + 4 info berjalan) disertai simulasi preview lokal.
  - Konfigurasi sistem perangkat (hotspot AP, mode station/jembatan WiFi, tipe PCB, dimensi/jumlah panel, scan mode, driver IC, buzzer).
  - Kontrol player & volume DFPlayer Mini (20 track) dan konfigurasi audio per waktu sholat.
  - Pengaturan alarm harian, jadwal audio otomatis, dan notifikasi buzzer.
  - Pembaruan firmware ESP32 Over-The-Air (OTA) dengan file `.bin` (khusus `Admin`).
- **Di Luar Ruang Lingkup (Out-of-Scope):**
  - Backend cloud / sinkronisasi akun lintas perangkat secara online.
  - Pembuatan/pengelolaan desain UI/UX visual.
  - Transfer atau unggah file MP3 ke SD Card DFPlayer dari aplikasi (aplikasi hanya memilih nomor track `1..20` yang sudah tersedia di SD Card).
  - Perhitungan/kompas Arah Kiblat aktif (saat ini masih placeholder).

---

## 2. Pengguna, Persona, & Matriks Hak Akses (RBAC)

Aplikasi mendefinisikan 3 role pengguna pada `UserManager.kt`:

| Role | Deskripsi | Hak Akses Terimplementasi |
| :--- | :--- | :--- |
| **Admin** (`Admin`) | Pengelola teknis utama / penanggung jawab perangkat | Akses **penuh**: seluruh modul operasional + `Firmware & Lisensi` (`nav_firmware`) + `Kelola Akun` (`nav_account_manager`). Akun awal bawaan: `Super@admin` / `admin1234`. |
| **Manager** (`Manager`) | Pengurus takmir yang mengatur konten & jadwal | Akses operasional: Dashboard, Koneksi WiFi, Pengaturan Sistem, Jadwal Shalat, Pengaturan Iqomah, Pesan Berjalan, Audio & MP3, Alarm Audio. Menu Firmware & Kelola Akun disembunyikan. |
| **Operator** (`Operator`) | Petugas harian masjid | Hak akses pada kode saat ini **identik dengan Manager** (`MainActivity` hanya membedakan `UserManager.isAdmin()` vs non-Admin). |

> **Aturan Keamanan Akun Saat Ini:**
> - Pendaftaran akun baru melalui `RegisterActivity` hanya menyediakan pilihan role `Manager` dan `Operator` (tidak dapat membuat akun `Admin` baru dari UI).
> - Akun `Super@admin` dan akun yang sedang aktif digunakan tidak dapat dihapus melalui `AccountManagerFragment`.

---

## 3. Arsitektur Komunikasi & Protokol Perangkat

Aplikasi berkomunikasi langsung ke controller ESP32 melalui dua jalur protokol pada jaringan lokal (`android:usesCleartextTraffic="true"`):

### 3.1 Parameter Koneksi Default (`JwsProtocol`)
- **SSID Default AP Controller:** `AL_BAROKAH_JWS`
- **Password Default AP Controller:** `123456789`
- **IP Default:** `11.11.11.11` (disimpan persisten di `SharedPreferences` `"JwsSettings"` key `"ip_address"`)
- **Port TCP Default:** `137` (key `"port"`)
- **Timeout:** TCP connect `5000 ms`, socket read (`soTimeout`) `3000 ms`

### 3.2 Manajemen Koneksi WiFi & Network Binding
- Pada **Android 10+ (API >= 29)**: aplikasi memakai `WifiNetworkSpecifier` + `ConnectivityManager.requestNetwork` (transport `TRANSPORT_WIFI` tanpa `NET_CAPABILITY_INTERNET`), lalu menjalankan `connectivityManager.bindProcessToNetwork(network)` saat `onAvailable` agar seluruh permintaan HTTP dan TCP socket aplikasi diarahkan ke jaringan controller JWS tanpa diputus oleh sistem OS karena ketiadaan akses internet.
- Ketika WiFi controller terhubung (`onAvailable`), aplikasi otomatis memicu `fetchSettings()`, `fetchDeviceInfo()`, dan `testConnection()`.
- Ketika koneksi terputus (`onLost`) atau gagal (`onUnavailable`), binding dilepas (`bindProcessToNetwork(null)`), status WiFi & sinkronisasi di-reset.
- Pada **Android < 10 (API 24–28)**: belum ada implementasi penyambungan WiFi terprogram di `JwsViewModel` (hanya menampilkan status `"Menghubungkan ke $ssid (Legacy mode)"`).

### 3.3 Jalur 1 — TCP Socket (`JwsConnectionManager`)
Mengirim perintah teks berbasis baris (diakhiri `\n`). Mendukung `sendCommand()` (koneksi tunggal, jeda baca respons 50 ms) dan `sendBatch()` (1 koneksi untuk beberapa perintah dengan jeda 100 ms per perintah).

| Kategori | Perintah | Parameter / Format | Status Pemakaian di UI Aktif |
| :--- | :--- | :--- | :--- |
| **Lokasi & Waktu** | `YLA<double>` | Latitude | Dipakai (`DashboardFragment`) |
| | `YLO<double>` | Longitude | Dipakai (`DashboardFragment`) |
| | `YAL<double>` | Altitude | Terdefinisi di `JwsProtocol`, belum dipakai UI |
| | `YTZ<double>` | Timezone | Terdefinisi di `JwsProtocol`, belum dipakai UI |
| | `ZDT<ddmmyyhhmmss>` | Tanggal & jam RTC (tahun 2 digit) | Dipakai (`DashboardFragment`, `WaktuFragment`) |
| **Display & Panel** | `YBL<0..255>` | Kecerahan panel LED | Dipakai (`DashboardFragment`) |
| | `YPT<1..4>` | Tipe PCB (1=A, 2=B, 3=C, 4=D) | Dipakai (`SistemFragment`) |
| | `YPW<int>` | Lebar panel (px) | Dipakai (`SistemFragment`) |
| | `YPH<int>` | Tinggi panel (px) | Dipakai (`SistemFragment`) |
| | `YPC<int>` | Jumlah panel | Dipakai (`SistemFragment`) |
| | `YPS<0..3>` | Scan mode (0=`1/16`, 1=`1/8`, 2=`1/4`, 3=`1/32`) | Dipakai (`SistemFragment`) |
| | `YPD<0..3>` | Driver IC (0=`SHIFTREG`, 1=`FM6126A`, 2=`ICN2038S`, 3=`MBI5124`) | Dipakai (`SistemFragment`) |
| | `YS1<int>` / `YS2<int>` | Kecepatan teks 1 & 2 | Terdefinisi di `JwsViewModel`, belum dipakai UI |
| **Iqomah** | `YI1`, `YI4`, `YI5`, `YI6`, `YI7` | Durasi iqomah Subuh, Dzuhur, Ashar, Maghrib, Isya (menit, `0` = nonaktif) | Dipakai (`IqomahFragment`) |
| **Waktu Sholat** | `YIH`, `YCH`, `YSO`, `YSM` | Ikhtiyati, koreksi hijriah, lama sholat, lama jumat | Ada di `JwsViewModel`, belum ada UI di `WaktuFragment` |
| | `YK1`, `YK4`, `YK5`, `YK6`, `YK7` | Koreksi per waktu sholat (Subuh–Isya) | Ada di `JwsViewModel`, belum ada UI aktif |
| **Teks & Pesan** | `XNM<text>` | Nama masjid / pesan utama | Dipakai (`PesanFragment`) |
| | `XN1`..`XN4<text>` | Pesan berjalan slot 1..4 | Dipakai (`PesanFragment`) |
| | `XSM<text>` / `XJM<text>` | Teks sholat / teks Jumat | Terdefinisi di `JwsViewModel`, belum dipakai UI |
| **Audio & Kontrol** | `YMP<1..20>` | Putar track MP3 DFPlayer | Dipakai (`AudioFragment`, `AlarmFragment`) |
| | `YMS` | Hentikan pemutaran MP3 | Dipakai (`AudioFragment`) |
| | `YVO<0..30>` | Atur volume DFPlayer | Dipakai (`AudioFragment`) |
| | `YBZ<0\|1>` | Buzzer notifikasi on/off | Dipakai (`SistemFragment`, `AlarmFragment`) |
| | `ZBB<count>` | Bunyi beep | Terdefinisi di `JwsProtocol`, belum dipakai UI |
| | `ZPO` | Toggle daya panel LED | Dipakai (`DashboardFragment`) |
| | `ZRB` | Reboot controller ESP32 | Dipakai (`DashboardFragment`) |
| **Alarm & Jadwal** | `ALARM\|h:<h>\|m:<m>\|t:<trk>\|e:<0\|1>` | Konfigurasi alarm harian | Dipakai (`AlarmFragment`) |
| | `SCHED\|h:<h>\|m:<m>\|t:<trk>\|e:<0\|1>` | Konfigurasi jadwal audio otomatis | Dipakai (`AlarmFragment`) |

### 3.4 Jalur 2 — HTTP REST API (`http://<ipAddress>/...`)

| Endpoint | Method | Timeout | Payload / Respons | Penggunaan |
| :--- | :--- | :--- | :--- | :--- |
| `/api/info` | `GET` | `3000 ms` | JSON: `version` (String), `uptime` (Long detik), `free_heap` (Long) | `DashboardFragment`, `FirmwareFragment`, `SistemFragment`, `WifiFragment` |
| `/api/settings` | `GET` | `5000 ms` | JSON: `latitude`, `longitude`, `kecerahan`, `buzzer` (`0`/`1`), `pcb_config`, `panel_width`, `panel_height`, `panel_count`, `panel_scan`, `panel_driver`, `ihyati`, `ch`, `SO`, `JM`, `iqom1/4/5/6/7`, `k1/4/5/6/7`, `n_masjid`, `info1..4` | `JwsViewModel.fetchSettings()` saat koneksi & di `SistemFragment` / `WifiFragment` / `DashboardFragment` |
| `/api/wifi/scan` | `GET` | `5000 ms` | JSON: `{ "networks": [{ "ssid": String, "rssi": Int, "secure": Boolean }] }` | `SistemFragment` (scan jaringan terdekat oleh ESP32 untuk mode STA) |
| `/api/wifi/config` | `POST` | Default | JSON Body: `ap_ssid`, `ap_pw`, `sta_ssid` (opsional), `sta_pw` (opsional) | `SistemFragment` (menyimpan AP/STA & restart ESP32) |
| `/api/ota` | `POST` | Default | `multipart/form-data`, part name=`"update"`, filename=`"firmware.bin"`, `application/octet-stream` | `FirmwareFragment` (upload binary firmware OTA) |

### 3.5 Auto-Discovery Perangkat
`JwsViewModel.discoverDevices()` mencoba melakukan resolusi nama host mDNS `jws.local` via `InetAddress.getByName("jws.local")`. Jika alamat IP ditemukan, nilai `ipAddress` diperbarui dan `fetchDeviceInfo()` dipanggil otomatis.

---

## 4. Alur Utama Pengguna (User Flows)

```mermaid
flowchart TD
    Start["Buka Aplikasi"] --> CheckLogin{"Sudah Login?"}
    CheckLogin -- "Tidak" --> Login["LoginActivity"]
    Login --> Reg["RegisterActivity (opsional: Manager/Operator)"]
    Reg --> Login
    Login -- "Valid" --> Main["MainActivity -> DashboardFragment"]
    CheckLogin -- "Ya" --> Main
    Main --> Wifi["1. Koneksi WiFi (WifiFragment)"]
    Wifi --> Scan["Scan WiFi HP & Pilih SSID JWS"]
    Scan --> Bind["Connect + Bind Process + Sync (/api/settings & /api/info & TCP test)"]
    Bind --> Ops["Gunakan Modul Operasional: Sistem, Jadwal Shalat, Iqomah, Pesan, Audio, Alarm"]
    Bind --> AdminCheck{"Role == Admin?"}
    AdminCheck -- "Ya" --> AdminMenu["Akses Firmware OTA & Kelola Akun"]
    Main --> Logout["Logout -> Hapus Session -> LoginActivity"]
```

---

## 5. Kebutuhan Fungsional (Functional Requirements)

### FR-01: Autentikasi, Sesi, & Manajemen Akun
- **File terkait:** `LoginActivity.kt`, `RegisterActivity.kt`, `AccountManagerFragment.kt`, `UserManager.kt`, `User.kt`, `MainActivity.kt`.
- **Kebutuhan:**
  1. **Seed Super Admin:** Saat inisialisasi aplikasi, sistem memastikan akun default `Super@admin` (password `admin1234`, role `Admin`) selalu ada jika belum terdaftar.
  2. **Login:** Pengguna wajib mengisi `email` dan `password`. Jika cocok dengan data lokal, ID user disimpan ke `SharedPreferences` dan diarahkan ke `MainActivity`. Jika tidak cocok atau kosong, tampilkan pesan error.
  3. **Auto-Login / Session Guard:** `LoginActivity` langsung meneruskan ke `MainActivity` bila sesi sudah aktif. `MainActivity` mengalihkan ke `LoginActivity` bila sesi tidak ditemukan.
  4. **Registrasi Akun:** Form input menerima `name`, `email`, `password` (minimal 6 karakter), dan `role` (`Manager` atau `Operator`). Sistem menolak pendaftaran jika ada field kosong, password `< 6` karakter, atau email sudah terdaftar.
  5. **Kelola Akun (Admin Only):**
     - Guard ganda: menu disembunyikan di `MainActivity` untuk non-Admin dan `AccountManagerFragment` memverifikasi `UserManager.canManageAccounts()` serta menavigasi kembali jika bukan Admin.
     - Menampilkan daftar seluruh pengguna (`username`, `role | email`), tombol tambah akun (`RegisterActivity`), dan tombol hapus akun.
     - Validasi hapus: menolak penghapusan `Super@admin` dan menolak penghapusan akun yang sedang login.
  6. **Logout:** Menghapus `logged_in_user_id` dari `SharedPreferences` dan mengembalikan pengguna ke `LoginActivity`.
- **Kriteria Penerimaan (Acceptance Criteria):**
  - Login dengan `Super@admin` / `admin1234` berhasil dan menampilkan menu `Firmware & Lisensi` serta `Kelola Akun`.
  - Login dengan akun `Manager` atau `Operator` berhasil dan menyembunyikan kedua menu admin tersebut.
  - Upaya menghapus akun aktif atau `Super@admin` ditolak dengan pesan pemberitahuan.

### FR-02: Dashboard & Kontrol Cepat Perangkat
- **File terkait:** `DashboardFragment.kt`, `MainActivity.kt`.
- **Kebutuhan:**
  1. **Status Global & Dashboard:** Menampilkan status pengguna aktif, status konektivitas WiFi controller, status sinkronisasi data, dan status keaktifan perangkat dalam 3 kondisi adaptif:
     - *Belum terhubung WiFi:* mengarahkan user menghubungkan WiFi; tombol `Sinkronkan` dinonaktifkan.
     - *WiFi tersambung, belum sinkron:* mengarahkan user melakukan sinkronisasi data perangkat; tombol `Sinkronkan` aktif.
     - *Perangkat terhubung & data termuat:* menampilkan versi firmware dan uptime perangkat.
  2. **Jam & Jadwal Berikutnya:** Menampilkan jam lokal HP real-time (pembaruan tiap `1000 ms`, format `HH:mm`, `a`, tanggal lokal Indonesia) dan waktu sholat berikutnya berdasarkan koordinat GPS (fallback default Jakarta `-6.1751, 106.8272`, timezone `7.0` WIB).
  3. **Kontrol Cepat Perangkat:**
     - `Daya Panel`: mengirim perintah TCP `ZPO` untuk toggle daya panel LED.
     - `Reboot`: mengirim perintah TCP `ZRB` untuk merestart ESP32.
     - `Kecerahan LED`: slider `0%–100%` yang dikonversi linear ke nilai `0–255` dan mengirim `YBL<val>` saat slider dilepas (`onStopTrackingTouch`). Nilai tersinkronisasi balik dari `/api/settings` (`brightness`).
  4. **Lokasi & Sinkronisasi Cepat (`Sinkronkan`):**
     - Memeriksa/meminta izin `ACCESS_FINE_LOCATION` dan mengambil lokasi terakhir via `FusedLocationProviderClient`.
     - Saat ditekan dengan koneksi aktif (`isWifiConnected || isConnected`), berurutan menjalankan: kirim koordinat (`YLA`, `YLO`), kirim waktu RTC sekarang (`ZDT`), ambil `/api/settings`, ambil `/api/info`, dan lakukan `testConnection()`.
  5. **Pintasan Navigasi:** Akses cepat ke `Jadwal Shalat`, `Pesan Berjalan`, dan `Koneksi WiFi`.
- **Kriteria Penerimaan:**
  - Tombol `Sinkronkan` tidak dapat diklik sebelum WiFi atau perangkat terhubung.
  - Menggeser slider kecerahan hingga dilepas mengirim 1 perintah `YBL` dengan nilai `0..255`.

### FR-03: Pemindaian & Koneksi WiFi Controller
- **File terkait:** `WifiFragment.kt`, `WifiAdapter.kt`, `JwsViewModel.kt`.
- **Kebutuhan:**
  1. Meminta runtime permission `ACCESS_FINE_LOCATION` dan `ACCESS_COARSE_LOCATION` sebelum memindai WiFi.
  2. Memindai SSID sekitar menggunakan `WifiManager.startScan()` dan `BroadcastReceiver` (`SCAN_RESULTS_AVAILABLE_ACTION`).
  3. Memfilter hasil scan tanpa SSID, mengurutkan dari kekuatan sinyal terkuat (`RSSI` tertinggi), dan memberi label kategori sinyal (`>= -50 dBm`: sinyal kuat, `>= -70 dBm`: sinyal sedang, `< -70 dBm`: sinyal lemah), status enkripsi (`WPA`/`WEP` vs terbuka), serta penanda apakah sandi sudah tersimpan lokal.
  4. **Penyambungan & Penyimpanan Sandi:** Jika jaringan terproteksi dan sandi sudah tersimpan di `SharedPreferences` `"WifiPasswords"`, langsung menyambung; jika belum, meminta input sandi melalui dialog dan menyimpannya ke `"WifiPasswords"`.
  5. **Auto-Bind & Auto-Sync:** Pada Android Q+, mengikat proses aplikasi ke jaringan WiFi controller dan langsung menjalankan `fetchSettings()`, `fetchDeviceInfo()`, serta `testConnection()`.
  6. Tombol `Cek dan Sinkronkan` hanya aktif saat `isWifiConnected == true` (tidak sedang memproses) untuk memicu ulang tes koneksi TCP dan pengambilan data HTTP.
- **Kriteria Penerimaan:**
  - Jaringan dengan SSID kosong tidak muncul pada daftar hasil scan.
  - Sandi WiFi yang berhasil diinput tersimpan lokal sehingga pemilihan ulang SSID yang sama tidak meminta sandi lagi.

### FR-04: Jadwal Shalat & Sinkronisasi Waktu RTC
- **File terkait:** `WaktuFragment.kt`, `PrayerTimeUtils.kt`.
- **Kebutuhan:**
  1. **Kalkulasi Waktu Sholat (Standar Kemenag RI / LF NU):**
     - Menghitung 7 waktu harian: `Imsak`, `Subuh`, `Terbit`, `Zuhur`, `Ashar`, `Maghrib`, `Isya`.
     - Parameter astronomis: sudut Subuh `-20°`, sudut Isya `-18°`, Imsak `10 menit` sebelum Subuh, Ashar Mazhab Syafi'i (`factor = 1.0`), Ikhtiyati `+2 menit` (Subuh, Zuhur, Ashar, Maghrib, Isya) dan `-2 menit` (Terbit).
  2. **Kalender Hijriah:** Menghitung perkiraan tanggal Hijriah dengan algoritma Kuwaiti (`gregorianToHijri`) beserta nama 12 bulan Hijriah.
  3. **Jelajah Jadwal 61 Hari:**
     - Mendukung penjelajahan tanggal dari `H-30` hingga `H+30`.
     - Navigasi: geser `-1 hari`, `+1 hari`, tombol cepat `-30 Hari`, `Hari Ini`, `+30 Hari`, dan daftar pemilih tanggal horizontal.
     - Upaya navigasi keluar rentang `[-30, +30]` ditolak dengan pesan batas rentang.
  4. **Status Waktu & Countdown:**
     - Untuk tanggal hari ini: waktu sholat yang baru masuk (`0 <= selisih < 30 menit`) berstatus `Sedang masuk`; waktu yang telah lewat berstatus `Sudah lewat`; sisanya `Belum tiba`.
     - Countdown real-time per detik (`- HH : MM : SS`) menuju waktu sholat berikutnya (atau Imsak hari berikutnya jika sudah lewat Isya).
     - Tanggal lampau semua bertanda `Sudah lewat`; tanggal mendatang semua bertanda `Belum tiba`.
  5. **Sinkronisasi Lokasi & Waktu RTC:**
     - Mengambil koordinat GPS HP (`Perbarui Lokasi`) dan menyinkronkan koordinat dari `/api/settings` bila nilainya bukan `0.0`.
     - Tombol `Sinkronkan Waktu` mengirim jam & tanggal HP ke RTC controller via `ZDT<ddmmyyhhmmss>`.
- **Kriteria Penerimaan:**
  - Mengubah tanggal ke `H+10` memperbarui tanggal Masehi, tanggal Hijriah, dan jam sholat yang dihitung untuk tanggal tersebut.
  - Menekan `-1 hari` pada `H-30` ditolak dan tidak melewati batas 30 hari.

### FR-05: Pengaturan Durasi Iqomah
- **File terkait:** `IqomahFragment.kt`.
- **Kebutuhan:**
  1. Mengatur durasi jeda Adzan ke Iqomah untuk 5 waktu sholat: `Subuh` (default `15`), `Dzuhur` (default `10`), `Ashar` (default `10`), `Maghrib` (default `7`), `Isya` (default `10`).
  2. Setiap waktu sholat memiliki toggle aktif/nonaktif (default aktif) dan kontrol stepper `-`/`+` dengan batas nilai `1` sampai `30` menit.
  3. Saat disimpan (`Save All Durations`), nilai dikirim berurutan dalam satu koneksi TCP batch (`YI1`, `YI4`, `YI5`, `YI6`, `YI7`). Jika toggle nonaktif, nilai yang dikirim adalah `0`.
  4. Menampilkan stempel waktu pengiriman terakhir (`HH:mm`).
- **Kriteria Penerimaan:**
  - Stepper tidak dapat turun di bawah `1` atau naik di atas `30`.
  - Jika toggle Maghrib dimatikan, perintah yang dikirim untuk Maghrib adalah `YI60\n`.

### FR-06: Pesan Berjalan & Nama Masjid
- **File terkait:** `PesanFragment.kt`.
- **Kebutuhan:**
  1. Mengelola 5 slot teks terpisah:
     - Slot 0 (`Utama`): Nama masjid / pesan utama (`XNM` / field `n_masjid`).
     - Slot 1–4 (`Info 1`..`Info 4`): Pesan berjalan (`XN1`..`XN4` / field `info1`..`info4`).
  2. **Sinkronisasi Slot:** Otomatis mengisi array slot lokal saat `isDataLoaded` bernilai `true`; menyediakan tombol `Muat Ulang` per slot dari cache `ViewModel` dan tombol `Kosongkan` untuk mengosongkan editor slot aktif.
  3. **Validasi & Penghitung Karakter:** Menampilkan jumlah karakter teks real-time. Pengiriman ke panel ditolak jika teks kosong (`isBlank()`).
  4. **Simulasi Preview Lokal:** Menyediakan simulasi sebelum kirim berupa pilihan warna teks (7 preset + custom Hue slider `0–360°`), ukuran font (`12–48sp`, default `28sp`), kecepatan gerak (`1–100%`, default `50%`), 4 efek animasi (`Geser Kiri`, `Diam / Statis`, `Berkedip`, `Geser Atas`), dan tombol `Ulangi Preview`.
  5. **Pengiriman ke Controller:** Tombol kirim mengirim pesan slot aktif via TCP (`XNM` atau `XN1..4`). *Catatan: parameter warna, ukuran font, kecepatan, dan jenis efek simulasi hanya bersifat preview lokal dan tidak dikirim ke ESP32.*
- **Kriteria Penerimaan:**
  - Menekan kirim saat kolom pesan kosong/hanya spasi membatalkan pengiriman dan menampilkan pesan peringatan.
  - Berpindah antar-tab mempertahankan teks yang sudah diketik pada masing-masing slot di sesi halaman tersebut.

### FR-07: Pengaturan Sistem, Jaringan Controller, & Panel LED
- **File terkait:** `SistemFragment.kt`.
- **Kebutuhan:**
  1. Saat halaman dibuka, otomatis memanggil `fetchSettings()` dan `fetchDeviceInfo()` serta mengisi form dari data perangkat (`buzzer`, `pcb_config`, `panel_width`, `panel_height`, `panel_count`, `panel_scan`, `panel_driver`).
  2. **Auto-Discovery:** Tombol `Cari Otomatis` melakukan lookup mDNS `jws.local`.
  3. **Konfigurasi Hotspot AP & Mode Jembatan (STA):**
     - Input Hotspot AP controller: `ap_ssid` (default `AL_BAROKAH_JWS`) dan `ap_pw` (default `123456789`). Validasi: SSID wajib terisi dan password AP minimal `8` karakter.
     - Scan WiFi sekitar oleh ESP32 melalui `GET /api/wifi/scan`, menampilkan daftar SSID di dropdown, disertai input password opsional untuk mode STA.
     - Tombol `Hubungkan & Restart` mengirim JSON ke `POST /api/wifi/config` untuk menyimpan dan merestart controller.
  4. **Konfigurasi Hardware Panel LED & Buzzer:**
     - Switch buzzer (`YBZ1`/`YBZ0`).
     - Tipe PCB: `PCB Tipe A` (`1`), `PCB Tipe B` (`2`), `PCB Tipe C` (`3`), `PCB Tipe D` (`4`) -> `YPT`.
     - Preset panel LED otomatis mengisi lebar, tinggi, dan scan mode:
       - `Custom (Manual)`
       - `P10 (32x16) - 1/4 Scan`
       - `P5 (64x32) - 1/16 Scan`
       - `P10 (32x16) - 1/8 Scan`
     - Input manual numerik: Lebar px (`YPW`, fallback `128`), Tinggi px (`YPH`, fallback `16`), Jumlah Panel (`YPC`, fallback `2`).
     - Dropdown Scan Mode (`YPS`: `1/16`=0, `1/8`=1, `1/4`=2, `1/32`=3) dan Driver IC (`YPD`: `SHIFTREG`=0, `FM6126A`=1, `ICN2038S`=2, `MBI5124`=3).
     - Tombol simpan mengirim seluruh parameter panel sekaligus via `sendBatch()`.
- **Kriteria Penerimaan:**
  - Password AP kurang dari 8 karakter atau SSID kosong ditolak sebelum request HTTP dikirim.
  - Memilih preset `P5 (64x32) - 1/16 Scan` otomatis mengisi lebar `64`, tinggi `32`, dan scan `1/16`.

### FR-08: Kontrol Audio & MP3 (DFPlayer Mini)
- **File terkait:** `AudioFragment.kt`.
- **Kebutuhan:**
  1. **Pemutar Audio Manual (Uji Track):**
     - Navigasi track `1..20` (`Prev`, `Next` dengan wrap-around, serta klik langsung dari daftar 20 track).
     - `Play`: mengirim `YMP<track>`. Saat aktif, menekan tombol `Play/Pause` atau `Stop` mengirim `YMS` (protokol DFPlayer tidak mendukung pause, sehingga dihentikan).
     - Daftar 20 track (`Audio 001`–`Audio 020`) dengan label deskripsi default statis (Qori Al-Quran, Tarkhim, Adzan Makkah, Iqomah, dll.).
  2. **Kontrol Volume:** Slider `0..30` (default `20`), mengirim perintah TCP `YVO<vol>\n` saat slider dilepas.
  3. **Konfigurasi Audio Per Waktu Sholat:**
     - Untuk 5 waktu sholat (`Subuh`, `Dzuhur`, `Ashar`, `Maghrib`, `Isya`), masing-masing memiliki pengaturan track (`1..20`) dan toggle aktif/nonaktif untuk 3 fase: `Qori` (default track 1, nonaktif), `Adzan` (default track 3, aktif), dan `Iqomah` (default track 4, aktif).
  4. **Simpan Pengaturan Audio:** *Catatan kondisi kode aktual:* tombol `Save Audio Settings` baru menampilkan toast status tanpa mengirim perintah/payload ke ESP32 (lihat Bagian 8).

### FR-09: Alarm Audio & Jadwal Otomatis
- **File terkait:** `AlarmFragment.kt`.
- **Kebutuhan:**
  1. **Alarm Harian:** Toggle aktif/nonaktif (default nonaktif), pengatur jam (`00–23`, default `04`), menit (`00–59`, default `00`), track audio (`1–20`, default `1`), dan tombol uji putar audio (`YMP<track>`).
  2. **Jadwal Audio Otomatis:** Toggle aktif/nonaktif (default nonaktif), pengatur jam (`00–23`, default `06`), menit (`00–59`, default `00`), track audio (`1–20`, default `1`), dan tombol uji putar audio (`YMP<track>`).
  3. **Buzzer Notifikasi:** Switch (default aktif) yang langsung mengirim `YBZ1` atau `YBZ0` setiap statusnya diubah.
  4. **Simpan Semua Pengaturan:** Mengirim dua perintah TCP: `ALARM|h:<hour>|m:<min>|t:<track>|e:<0|1>` dan `SCHED|h:<hour>|m:<min>|t:<track>|e:<0|1>`.

### FR-10: Pembaruan Firmware OTA & Info Sistem (Admin Only)
- **File terkait:** `FirmwareFragment.kt`.
- **Kebutuhan:**
  1. Menampilkan versi firmware (`version`, fallback `"v1.2.0"`) dan waktu berjalan (`uptime` diformat `HH:mm:ss`) dari `GET /api/info`.
  2. Memilih file biner firmware (`.bin`) melalui file picker sistem (`Intent.ACTION_GET_CONTENT`, MIME `application/octet-stream`), mengekstrak nama file tampilan, dan mengaktifkan tombol `Mulai Update`.
  3. **Proses Upload OTA:**
     - Validasi `ipAddress` tidak kosong.
     - Mengunggah file secara streaming (buffer `4096` byte) via HTTP `POST http://<ip>/api/ota` dengan format `multipart/form-data` (field `"update"`, filename `"firmware.bin"`).
     - Memperbarui progres unggahan (`0–100%`), menampilkan status pemasangan ke flash setelah unggah selesai, dan menonaktifkan tombol pilih/upload selama proses berlangsung.
     - Pada status HTTP 200 OK, mereset pilihan file dan memberi tahu pengguna bahwa ESP32 akan restart otomatis.

---

## 6. Model Data & Persistensi Lokal

| Penyimpanan | Lokasi / Key | Data yang Disimpan | Sifat & Catatan |
| :--- | :--- | :--- | :--- |
| **Akun Pengguna** | `SharedPreferences("MyApplicationAuthPrefs")` -> `users_list_v2` | JSON Array objek user (`id`, `username`, `email`, `password`, `role`, `avatarResId`) | Lokal di perangkat; password tersimpan plaintext. |
| **Sesi Login** | `SharedPreferences("MyApplicationAuthPrefs")` -> `logged_in_user_id` | UUID user yang sedang login | Dihapus saat logout. |
| **Koneksi Controller** | `SharedPreferences("JwsSettings")` | `ip_address` (default `11.11.11.11`), `port` (default `137`) | Persisten lintas sesi. |
| **Sandi WiFi Tersimpan** | `SharedPreferences("WifiPasswords")` | Pasangan `SSID -> password` | Dipakai untuk auto-connect pada `WifiFragment`. |
| **State Runtime Controller** | `JwsViewModel` (`LiveData`) | Parameter dari `/api/settings` & `/api/info`, status WiFi & sinkronisasi | In-memory per lifecycle `MainActivity`; dimuat ulang saat sinkronisasi. |

---

## 7. Kebutuhan Non-Fungsional (Non-Functional Requirements)

1. **Konektivitas Offline / Lokal-First:** Seluruh fitur pengendalian harus dapat berjalan tanpa koneksi internet karena perangkat controller beroperasi dalam mode WiFi AP lokal (`NET_CAPABILITY_INTERNET` dinonaktifkan pada `NetworkRequest`).
2. **Keamanan Transpor Lokal & RBAC:**
   - Komunikasi lokal menggunakan HTTP cleartext & TCP socket (`usesCleartextTraffic="true"`).
   - Menu administratif (`nav_firmware`, `nav_account_manager`) wajib tersembunyi dari role non-Admin.
3. **Kinerja & Timeout Jaringan:**
   - Operasi jaringan TCP dan HTTP wajib dieksekusi di `Dispatchers.IO` agar tidak memblokir UI thread.
   - Timeout koneksi TCP maksimal `5000 ms` (read `3000 ms`); HTTP `/api/info` `3000 ms`; `/api/settings` & `/api/wifi/scan` `5000 ms`.
4. **Kompatibilitas OS & Izin:**
   - Mendukung Android 7.0 (API 24) hingga Android 14 (API 34).
   - Penanganan runtime permission untuk lokasi (wajib Android untuk pemindaian WiFi dan GPS) dengan fallback pesan yang jelas bila ditolak.
5. **Integritas Lifecycle:** Seluruh `NetworkCallback` WiFi dan animator preview dibersihkan pada `onCleared()` / `onDestroyView()` untuk mencegah kebocoran memori dan crash pembaruan UI saat fragment tidak aktif.

---

## 8. Gap Implementasi & Risiko Teknis (Hasil Audit Kode Aktual)

Berikut temuan kesenjangan antara kebutuhan produk yang tampak di aplikasi dengan implementasi kode saat ini yang perlu menjadi item prioritas tindak lanjut:

| No | Area / File | Kondisi Saat Ini di Kode | Dampak & Rekomendasi |
| :--- | :--- | :--- | :--- |
| 1 | **Simpan Audio Sholat** (`AudioFragment.kt`) | Tombol `btnSaveAudio` hanya menampilkan toast `"Menyimpan konfigurasi audio..."` tanpa mengirim perintah TCP/HTTP dan belum tersimpan lokal. | Perubahan konfigurasi Qori/Adzan/Iqomah tidak tersimpan ke ESP32. Perlu definisi endpoint HTTP/perintah TCP & sinkronisasi read-back. |
| 2 | **Read-Back State ke UI** (`IqomahFragment`, `AlarmFragment`, `AudioFragment`) | `JwsViewModel` sudah mem-parsing `iqom1..7`, `k1..7`, `ihyati`, `ch`, `SO`, `JM`, namun `IqomahFragment`, `AlarmFragment`, dan `AudioFragment` belum meng-observe nilai tersebut dan form edit untuk `k1..7`, `ihyati`, `ch`, `SO`, `JM` belum tersedia di `WaktuFragment`. | UI tidak mencerminkan konfigurasi aktual yang tersimpan di ESP32 saat halaman dibuka. |
| 3 | **Arah Kiblat** (`WaktuFragment.kt`) | Tombol `btnQibla` hanya menampilkan toast `"Fitur arah kiblat segera hadir"`. | Lengkapi fitur kompas/kalkulasi sudut kiblat atau sembunyikan tombol hingga siap rilis. |
| 4 | **WiFi Android < 10** (`JwsViewModel.kt`) | `connectToWifi` pada `SDK_INT < Build.VERSION_CODES.Q` hanya mengubah status teks tanpa menyambungkan WiFi, padahal `minSdk = 24`. | Pengguna Android 7–9 tidak bisa menyambung otomatis dari dalam aplikasi (harus manual via Pengaturan WiFi OS atau lengkapi legacy flow). |
| 5 | **Timezone Statis WIB** (`DashboardFragment.kt`, `WaktuFragment.kt`) | `PrayerTimeUtils.calculatePrayerTimes(..., 7.0)` memakai timezone hardcoded `7.0` (WIB). | Jadwal sholat tidak akurat untuk wilayah WITA (`+8`) dan WIT (`+9`) serta protokol `YTZ` belum dipakai dari UI. |
| 6 | **Keamanan & RBAC Internal** (`UserManager.kt`, `FirmwareFragment.kt`, `WifiFragment.kt`) | Password akun & sandi WiFi disimpan plaintext di `SharedPreferences`; `FirmwareFragment` belum memblokir akses langsung via NavController seperti `AccountManagerFragment`; Manager dan Operator belum punya pembedaan izin; `UserManager.updateUser` belum ada UI-nya. | Terapkan hashing password / `EncryptedSharedPreferences`, tambah guard role di `FirmwareFragment`, dan perjelas matriks izin Manager vs Operator. |
| 7 | **Upload OTA `available()`** (`FirmwareFragment.kt`) | Menggunakan `inputStream.available()` untuk menghitung `totalLength` HTTP `setFixedLengthStreamingMode`. | Pada beberapa `ContentProvider` Android, `available()` tidak menjamin ukuran total file sebenarnya. Gunakan `OpenableColumns.SIZE` atau `AssetFileDescriptor.length`. |
| 8 | **Kode Legacy & Pengujian** | Terdapat fragment tidak terpakai (`SettingsFragment`, `LoginFragment`, `ReflowFragment`, `SlideshowFragment`, `TransformFragment`) serta belum ada unit test untuk `PrayerTimeUtils`, `JwsProtocol`, dan `UserManager`. | Bersihkan kode legacy agar pemeliharaan jelas dan tambahkan unit test pada logika kalkulasi sholat, protokol perintah, dan RBAC. |
