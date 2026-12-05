# Arsitektur Sistem Lisensi Perangkat, Manajemen Role (RBAC), dan Distribusi Firmware ESP32 JWS

Dokumen ini merupakan kelanjutan dari cetak biru firmware ESP32 JWS, yang berfokus pada:
1. **Proteksi Perangkat Keras & Lisensi Offline/Online** berbasis **Hardware ID (Chip ID / MAC Address)** dan **HMAC-SHA256**.
2. **Portal Web Terproteksi (Autentikasi & Role-Based Access Control)** untuk **Super Admin**, **Programmer**, dan **Customer**.
3. **Manajemen Rilis & Upgrade Firmware** yang dikontrol hak aksesnya.

---

## 1. Arsitektur Kriptografi Lisensi (Device-Bound Activation)

Agar satu kode aktivasi tidak bisa digandakan ke perangkat ESP32 lain, kode lisensi **wajib terikat pada identitas unik fisik chip ESP32**.

### 1.1 Identitas Unik Perangkat (`Device_ID`)
Setiap chip ESP32 memiliki eFuse MAC Address permanen bawaan pabrik (48-bit / 64-bit) yang dapat dibaca melalui fungsi `ESP.getEfuseMac()`.
* **Format Display untuk User:** Ubah nilai eFuse MAC menjadi format Hexadecimal yang mudah dibaca, misalnya: `JWS-A4CF12-89B0` (diambil dari 6 byte MAC Address).
* Saat perangkat pertama kali dinyalakan dalam kondisi **Belum Aktif (`UNLICENSED`)**:
  1. Firmware memblokir fungsi utama JWS (jadwal sholat tidak ditampilkan / tidak berjalan).
  2. Panel LED matriks menampilkan pesan berjalan secara terus-menerus:
     `"[PERANGKAT TERKUNCI] SILAKAN AKTIVASI LISENSI - ID: JWS-A4CF12-89B0"`
  3. Di Mode AP (Aplikasi Android / Web Lokal) maupun Mode STA (Web Online), hanya menu **Aktivasi Lisensi** yang terbuka; menu konfigurasi jadwal dan tampilan dikunci.

### 1.2 Standar Kriptografi Aktivasi (`HMAC-SHA256`)
Jangan gunakan hash `SHA-256` mentah tanpa kunci rahasia karena mudah ditebak polanya. Gunakan standar **HMAC-SHA256 (Hash-based Message Authentication Code)** dengan **Master Secret Key** yang hanya diketahui oleh Server Web dan tertanam di dalam firmware ESP32 (dilindungi dengan *Flash Encryption* ESP32).

#### Rumus Pembentukan Kode Aktivasi (Di Server Web):
$$\text{Raw\_Signature} = \text{HMAC\_SHA256}(\text{SECRET\_KEY}, \text{Device\_ID} + \text{":"} + \text{License\_Tier})$$

Agar mudah diketik oleh pengguna di aplikasi Android atau Web tanpa salah ketik, ambil **16 karakter pertama (64-bit)** atau **20 karakter pertama (80-bit)** dari hasil digest hex dalam huruf kapital, lalu format menjadi blok 4 karakter:
* **Contoh Input:**
  * `Device_ID`: `JWS-A4CF12-89B0`
  * `License_Tier`: `PRO` (atau `STD`)
  * `SECRET_KEY`: `KunciRahasiaServerJWS2026!@#` (Disimpan di `.env` Server & `secrets.h` ESP32)
* **Contoh Output Activation Code:**
  `9F3A-8C12-7E4B-D091`

### 1.3 Alur Verifikasi & Penyimpanan Lisensi di ESP32
Keunggulan metode **HMAC-SHA256** adalah ESP32 dapat memverifikasi keaslian kode **secara offline** tanpa harus terhubung ke internet setiap saat:

1. **Pendaftaran di Web:**
   * Customer atau Admin memasukkan `Device_ID` yang tampil di panel LED ke halaman Web Portal.
   * Server memvalidasi apakah `Device_ID` tersebut sah, mencatatnya di database, lalu menghitung `Activation_Code` menggunakan `HMAC-SHA256`.
2. **Input Kode ke ESP32 (Bisa via AP/Android atau STA/Web):**
   * **Cara 1 (Offline via Mode AP / Android):** User memasukkan `Activation_Code` di aplikasi Android saat terhubung ke hotspot ESP32 (`POST /api/activate`).
   * **Cara 2 (Online via Mode STA / Web):** Saat saklar di posisi STA dan ESP32 terhubung ke internet, ESP32 otomatis mengecek status aktivasi ke API Web (`GET /api/device/status?id=JWS-A4CF12-89B0`) dan menarik kode aktivasi secara otomatis (*Zero-Touch Activation*).
3. **Validasi Internal di ESP32:**
   * ESP32 menghitung ulang `HMAC-SHA256` menggunakan `Device_ID` miliknya sendiri dan `SECRET_KEY` internal.
   * Jika hasil kalkulasi ESP32 **cocok 100%** dengan `Activation_Code` yang dimasukkan:
     * Simpan `Activation_Code` dan flag `is_licensed = true` ke partisi **NVS** (`nvs_license`).
     * Tampilkan di panel LED: `"LISENSI AKTIF - TERIMA KASIH"`.
     * Buka kunci seluruh fitur JWS dan jalankan sistem secara normal.
4. **Keamanan Tingkat Lanjut (Anti-Clone & Anti-Dump):**
   * Aktifkan **ESP32 Flash Encryption** pada tahap produksi agar `SECRET_KEY` tidak bisa dibaca melalui `esptool.py read_flash`.
   * Gunakan *constant-time comparison* saat membandingkan string HMAC di C++ untuk mencegah *timing attack*.

---

## 2. Arsitektur Portal Web: Autentikasi & Role-Based Access Control (RBAC)

Halaman web tidak lagi terbuka secara publik. Seluruh pengunjung wajib melewati halaman **Login** atau **Register (Daftar Akun Baru)**.

### 2.1 Struktur Role & Matriks Hak Akses

Sistem dibagi menjadi **3 Role Utama** dengan pemisahan tanggung jawab yang tegas:

| Fitur / Hak Akses | Customer | Programmer | Super Admin |
| :--- | :---: | :---: | :---: |
| **Registrasi Akun Mandiri** | Ya (Default Role) | Tidak (Dibuat Admin) | Tidak (Seeded/DB) |
| **Daftarkan `Device_ID` Milik Sendiri** | Ya | Tidak | Ya (Semua Device) |
| **Generate Activation Code** | Ya (Sesuai kuota/pembelian) | Tidak | Ya (Unlimited / Override) |
| **Simulasi & Push Config JWS ke Web** | Ya (Hanya device miliknya) | Ya (Device testing) | Ya (Semua Device) |
| **Upload File Firmware Baru (`.bin`)** | Tidak | Ya | Ya |
| **Tulis Changelog & Versi Firmware** | Tidak | Ya | Ya |
| **Approve / Publish Rilis Firmware** | Tidak | Tidak (Status: *Draft*) | Ya (Status: *Published*) |
| **Download / OTA Upgrade Firmware** | Ya (Hanya versi yang diizinkan Admin) | Ya (Semua versi) | Ya (Semua versi) |
| **Manajemen User & Kuota Lisensi** | Tidak | Tidak | Ya |

### 2.2 Alur Kerja Tiap Role

1. **Programmer (Tim Developer Firmware):**
   * Login ke dashboard khusus Programmer.
   * Mengunggah file kompilasi firmware terbaru (`firmware_v1.2.0.bin`), menentukan target hardware (misal: `ESP32-P10-Single`, `ESP32-P5-RGB`), nomor versi (*Semantic Versioning*), dan catatan pembaruan (*changelog*).
   * Status firmware yang diunggah otomatis berstatus **`DRAFT / PENDING_REVIEW`** sehingga belum bisa diunduh oleh Customer sebelum disetujui Admin.
2. **Super Admin (Pengelola Bisnis & Sistem):**
   * Memiliki kendali penuh atas sistem.
   * Mengatur kuota lisensi atau menyetujui aktivasi perangkat milik Customer.
   * Mereview firmware yang diunggah Programmer, mengubah statusnya menjadi **`PUBLISHED`**, serta mengatur aturan akses (*Release Channel*: `Stable`, `Beta`, atau khusus `Customer VIP` tertentu).
   * Dapat memblokir/mencabut (*revoke*) lisensi perangkat jika terjadi pelanggaran.
3. **Customer (Pembeli / Pengurus Masjid):**
   * Mendaftar akun baru melalui halaman **Register** (verifikasi email/WhatsApp opsional).
   * Masuk ke dashboard Customer, menambahkan perangkat baru dengan menginput `Device_ID` yang tertera pada panel LED JWS.
   * Mendapatkan `Activation_Code` untuk mengaktifkan perangkatnya.
   * Mengatur simulasi tampilan JWS di web dan mengirimkannya ke ESP32 saat mode STA aktif.
   * Melihat daftar pembaruan firmware yang tersedia untuk tipe perangkatnya, lalu mengunduh file `.bin` (atau memicu *OTA Update* saat ESP32 online).

---

## 3. Manajemen Versi & Distribusi Upgrade Firmware

Agar proses *upgrade* firmware aman dan tidak membuat perangkat pelanggan mati suri (*bricked*), terapkan aturan berikut:

### 3.1 Metadata Firmware di Database
Setiap file `.bin` yang diunggah Programmer wajib disertai metadata:
* `version_code` (Integer naik bertahap, misal: `100`, `101`, `102`) dan `version_name` (String, misal: `"1.0.2"`).
* `hardware_variant` (String, misal: `"JWS_HUB12_1PANEL"`, `"JWS_HUB75_RGB"`).
* `sha256_checksum` (Hash file `.bin` yang dihitung otomatis oleh server saat upload untuk verifikasi integritas saat download/OTA).
* `min_licensed_tier` (Menentukan apakah firmware ini untuk lisensi `STANDARD` atau `PRO`).
* `status` (`DRAFT`, `PUBLISHED`, `DEPRECATED`).

### 3.2 Mekanisme Download & Upgrade oleh Customer
Customer memiliki dua opsi untuk memperbarui firmware berdasarkan versi yang mereka miliki saat ini:
1. **Manual Download (`.bin`) untuk Flash Lokal:**
   * Customer memilih perangkat terdaftar di dashboard web.
   * Sistem mengecek versi firmware perangkat saat ini dan menampilkan versi terbaru yang berstatus `PUBLISHED` dan diizinkan oleh Admin.
   * Customer mengunduh file `.bin` (endpoint terproteksi JWT/Session Token agar link download tidak bisa disebar bebas).
2. **Remote OTA (Over-The-Air) saat Mode STA (Opsional / Fase Lanjut):**
   * Saat saklar ESP32 berada di posisi **STA (Online)**, ESP32 mengecek endpoint `GET /api/firmware/check?device_id=...&current_version=100`.
   * Jika Admin telah mengizinkan versi `102` untuk perangkat tersebut, ESP32 mengunduh `.bin` melalui HTTPS, memverifikasi `sha256_checksum`, lalu melakukan *self-update* menggunakan library `HTTPUpdate.h`.

---

## 4. AI Rules untuk Pengembangan Lanjutan (Firmware + Web)

Gunakan aturan tambahan berikut bersama dokumen arsitektur sebelumnya saat meminta AI men-generate kode untuk fitur lisensi dan portal web:

```text
# ADDITIONAL AI RULES: LICENSING & WEB PORTAL

1. FIRMWARE LICENSE GUARD (ESP32):
   - Buat modul terpisah `license_manager.h/.cpp` menggunakan library `mbedtls/md.h` (bawaan ESP-IDF/Arduino ESP32) untuk kalkulasi HMAC-SHA256.
   - Ambil `Device_ID` secara deterministik dari `ESP.getEfuseMac()`.
   - Sebelum fungsi rendering jadwal sholat dijalankan di `loop()`, wajib cek `licenseManager.isActivated()`.
   - Jika `false`, paksa panel LED menampilkan teks berjalan berisi status terkunci dan `Device_ID` perangkat.
   - Sediakan endpoint `POST /api/activate` di Mode AP dan auto-check activation di Mode STA.
   - Simpan status aktivasi di NVS (`Preferences`) terpisah dari konfigurasi JWS agar saat config di-reset, status lisensi tetap aktif.

2. WEB PORTAL AUTHENTICATION & RBAC:
   - Implementasikan sistem autentikasi berbasis Session / JWT dengan password hashing `bcrypt` atau `argon2`.
   - Terapkan middleware RBAC pada setiap route API dan halaman:
     * `/programmer/*` -> Hanya role `PROGRAMMER` dan `SUPER_ADMIN`.
     * `/admin/*` -> Hanya role `SUPER_ADMIN`.
     * `/dashboard/*` -> Role `CUSTOMER`, `PROGRAMMER`, dan `SUPER_ADMIN`.
   - Endpoint download file `.bin` wajib memverifikasi kepemilikan `Device_ID` dan status lisensi aktif milik Customer sebelum melakukan streaming file.

3. FIRMWARE RELEASE WORKFLOW:
   - Saat Programmer mengunggah `.bin`, hitung `SHA-256` file secara otomatis di backend dan simpan dengan status awal `DRAFT`.
   - File dengan status `DRAFT` tidak boleh muncul di API maupun UI Customer sampai role `SUPER_ADMIN` mengubah statusnya menjadi `PUBLISHED`.
```

---

## 5. Langkah Verifikasi & Pengujian Keamanan

### Tahap 1: Verifikasi Penguncian Perangkat (*Unlicensed Lock State*)
* **Langkah:** Flash firmware baru ke ESP32 yang NVS-nya masih kosong (`erase_flash`). Nyalakan di Mode AP maupun Mode STA.
* **Pass Criteria:**
  * [ ] Jadwal sholat tidak tampil; panel LED hanya menampilkan pesan belum teraktivasi beserta `Device_ID` unik chip tersebut.
  * [ ] Endpoint perubahan konfigurasi JWS (`POST /api/config`) mengembalikan respon `403 Forbidden (Device Not Licensed)`.

### Tahap 2: Verifikasi Generasi & Validasi Kode Aktivasi (`HMAC-SHA256`)
* **Langkah:**
  1. Masukkan `Device_ID` ESP32 A ke Web Portal untuk mendapatkan `Activation_Code`.
  2. Masukkan kode tersebut ke ESP32 A (uji baik via Mode AP maupun Mode STA).
  3. Coba masukkan kode milik ESP32 A tersebut ke perangkat ESP32 B yang memiliki MAC Address berbeda.
* **Pass Criteria:**
  * [ ] ESP32 A menerima kode, menampilkan notifikasi aktivasi berhasil, membuka kunci fitur JWS, dan tetap aktif setelah kabel daya dicabut-pasang.
  * [ ] ESP32 B menolak kode aktivasi milik ESP32 A (`401 Invalid Activation Code`) dan tetap dalam kondisi terkunci.

### Tahap 3: Verifikasi Pemisahan Hak Akses Web (*RBAC*)
* **Langkah:** Buat 3 akun pengujian dengan masing-masing role (`Customer`, `Programmer`, `Super Admin`) dan coba akses URL/API lintas role.
* **Pass Criteria:**
  * [ ] Akun `Customer` ditolak (`403 Forbidden`) saat mengakses halaman upload firmware atau panel manajemen user.
  * [ ] Akun `Programmer` bisa mengunggah file `.bin`, namun file tersebut **tidak muncul** di halaman download `Customer` sebelum di-publish oleh `Super Admin`.
  * [ ] Setelah `Super Admin` mengubah status rilis menjadi `PUBLISHED`, `Customer` yang memiliki lisensi valid dapat melihat dan mengunduh firmware upgrade tersebut.