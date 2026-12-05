# Arsitektur Sistem, AI Rules, dan Rencana Verifikasi Firmware ESP32 JWS

Dokumen ini berisi cetak biru teknis (*blueprint*), aturan instruksi untuk AI (*AI Code Generation Rules*), serta prosedur pengujian dan verifikasi bertahap untuk sistem **Jadwal Waktu Sholat (JWS) berbasis ESP32** dengan dukungan konfigurasi ganda (**Mode AP / Android** dan **Mode STA / Web Online**) yang dikontrol menggunakan **saklar fisik GPIO**.

---

## 1. Ringkasan Alur Kerja Sistem

Sistem dirancang menggunakan pendekatan **Single-Active Mode dengan Clean Restart** agar penggunaan memori (RAM) tetap optimal, stabil untuk *rendering* panel LED matriks, dan bebas dari konflik *network stack*.

```
[BOOT / POWER ON]
       │
       ▼
[Baca Status Pin GPIO Saklar] ──► (Debounce 100ms)
       │
       ├──► Posisi HIGH / OFF ──► [MODE AP (Offline / Lokal)]
       │                           ├─ Nyalakan Hotspot Wi-Fi ESP32
       │                           ├─ Muat JWS Config terakhir dari NVS/LittleFS
       │                           ├─ Jalankan Web/API Server Lokal untuk Android
       │                           ├─ Fitur: Scan Wi-Fi sekitar & Simpan SSID/Pass ke Flash
       │                           └─ Jalankan Render Panel LED JWS secara normal
       │
       └──► Posisi LOW / ON ───► [MODE STA (Online / Web Sync)]
                                   ├─ Baca SSID & Password tersimpan dari Flash
                                   ├─ Tampilkan status "Connecting..." di Panel LED
                                   ├─ Terhubung ke Internet ──► Tampilkan "Online / Ready"
                                   ├─ Terima & Validasi Payload Config dari Web/Server
                                   ├─ Simpan Config baru ke NVS/LittleFS (Commit)
                                   └─ Terapkan langsung ke Panel LED JWS

[KAPAN SAJA SAAT RUNTIME]
       │
       ▼
[Deteksi Perubahan Posisi Saklar GPIO]
       │
       └──► Simpan State Terakhir ──► Panggil ESP.restart()
```

---

## 2. Arsitektur Penyimpanan Persisten (Non-Volatile Storage)

Agar konfigurasi tetap bertahan saat ESP32 di-*restart* atau kehilangan daya listrik, penyimpanan dibagi ke dalam tiga *namespace* atau berkas terpisah menggunakan **NVS (`Preferences.h`)** atau **LittleFS (`LittleFS.h`)**:

| Kategori Data | Metode Penyimpanan | Parameter / Struktur Data | Waktu Penulisan |
| :--- | :--- | :--- | :--- |
| **Kredensial Wi-Fi** | NVS (`wifi_creds`) | `ssid` (String), `password` (String), `has_creds` (bool) | Saat user menekan "Simpan Wi-Fi" di Mode AP |
| **State Sistem** | NVS (`sys_state`) | `last_mode` (uint8: `0=AP`, `1=STA`), `boot_count` (uint32) | Sesaat sebelum `ESP.restart()` dipanggil |
| **Konfigurasi JWS** | LittleFS (`/jws_config.json`) | Koordinat (lat/lon), metode hisab, koreksi waktu tiap sholat, iqomah, teks berjalan, kecerahan panel | Saat update diterima dari Web (STA) atau Android (AP) |

> **Catatan Desain:** Pemisahan kredensial Wi-Fi (NVS) dan konfigurasi JWS (LittleFS JSON) mencegah kerusakan seluruh pengaturan apabila terjadi kegagalan penulisan pada salah satu bagian.

---

## 3. Spesifikasi Transisi Saklar GPIO & State Machine

### 3.1 Konfigurasi Hardware Saklar
* **Pin GPIO:** Gunakan pin yang aman saat *boot* (hindari GPIO 0, 2, 12, 15 yang merupakan *strapping pins*). Rekomendasi: **GPIO 32, GPIO 33, GPIO 25, atau GPIO 26**.
* **Mode Pin:** `INPUT_PULLUP` (Saklar menghubungkan pin ke `GND`).
  * `HIGH` (Saklar terbuka) = **Mode AP (Operasional Normal / Setting Lokal)**
  * `LOW` (Saklar tertutup ke GND) = **Mode STA (Sync Online ke Web)**

### 3.2 Logika Debounce & Restart Aman
1. Saat `setup()`, sistem membaca kondisi awal saklar selama 100 ms untuk memastikan pembacaan stabil sebelum menginisialisasi modul Wi-Fi.
2. Nilai pembacaan awal disimpan dalam variabel `initialSwitchState`.
3. Di dalam `loop()`, sistem memantau perubahan status pin menggunakan *timer* non-blocking (`millis()`).
4. Jika status pin berubah dari `initialSwitchState` dan bertahan stabil selama **minimal 150 ms**:
   * Tampilkan pesan singkat di panel LED (opsional): `"SWITCHING MODE..."`.
   * Pastikan tidak ada operasi tulis Flash yang sedang berjalan.
   * Panggil `ESP.restart()`.

---

## 4. Aturan Instruksi untuk AI (*AI Code Generation Rules*)

Salin dan gunakan blok aturan berikut sebagai *system prompt* atau instruksi utama ketika meminta AI menulis atau memodifikasi kode firmware ESP32:

```markdown
# ROLE & OBJECTIVE
Bertindaklah sebagai Senior Embedded Firmware Engineer untuk ESP32. Buatkan firmware C++ (Arduino Framework / PlatformIO) untuk sistem Jadwal Waktu Sholat (JWS) dengan perpindahan mode AP dan STA berbasis saklar fisik GPIO.

# STRICT ARCHITECTURAL RULES
1. SINGLE MODE PER BOOT (NO WIFI_AP_STA):
   - Jangan gunakan mode WIFI_AP_STA secara bersamaan.
   - Mode operasi ditentukan sepenuhnya saat boot berdasarkan pembacaan pin saklar GPIO.
   - Setiap perubahan posisi saklar selama runtime (setelah debounce 150ms) wajib memicu `ESP.restart()` agar stack jaringan bersih.

2. NON-VOLATILE PERSISTENCE:
   - Gunakan `Preferences` (NVS) untuk menyimpan `ssid` dan `password`.
   - Gunakan `LittleFS` (format JSON via `ArduinoJson`) untuk menyimpan seluruh konfigurasi JWS (`/jws_config.json`).
   - Buat fungsi `loadDefaultConfig()` sebagai fallback otomatis jika file JSON belum ada atau korup saat parsing.

3. MODE AP BEHAVIOR (SAKLAR = HIGH):
   - Aktifkan `WiFi.mode(WIFI_AP)` dengan SSID default (misal: `JWS-CONFIG-AP`).
   - Jalankan Asynchronous Web Server (`ESPAsyncWebServer`) dengan endpoint:
     * `GET /api/scan` -> Melakukan `WiFi.scanNetworks()` dan mengembalikan daftar SSID + RSSI dalam format JSON.
     * `POST /api/wifi` -> Menerima `ssid` dan `password`, menyimpannya ke NVS, dan mengembalikan respon HTTP 200 OK. **DILARANG** langsung menghubungkan ke Wi-Fi router atau me-restart ESP32 pada endpoint ini; perpindahan mode hanya boleh terjadi melalui saklar fisik GPIO.
     * `GET /api/config` & `POST /api/config` -> Membaca dan menyimpan konfigurasi JWS secara lokal.
   - Panel LED tetap menjalankan tampilan jadwal sholat menggunakan konfigurasi terakhir yang tersimpan di LittleFS.

4. MODE STA BEHAVIOR (SAKLAR = LOW):
   - Baca `ssid` dan `password` dari NVS. Jika kosong, tampilkan pesan error `"NO WIFI CREDS"` pada panel LED dan hentikan proses koneksi.
   - Aktifkan `WiFi.mode(WIFI_STA)` dan hubungkan ke router.
   - Tampilkan status koneksi secara visual pada panel LED:
     * Saat menghubungkan: `"CONNECTING WIFI..."`
     * Saat terhubung: `"ONLINE - READY"` (disertai alamat IP atau status server)
     * Saat gagal/timeout (>20 detik): `"WIFI FAILED"`
   - Hubungkan ke server web (via HTTP Polling / WebSocket / MQTT) untuk menerima payload konfigurasi JWS terbaru.
   - Validasi integritas JSON sebelum menimpa `/jws_config.json`. Setelah berhasil disimpan, muat ulang konfigurasi ke RAM dan tampilkan konfirmasi `"CONFIG UPDATED"` di panel LED.

5. NON-BLOCKING EXECUTION & MODULARITY:
   - Pisahkan kode menjadi modul/file header yang rapi:
     * `config.h` (Definisi pin GPIO, konstanta, struktur data JWS)
     * `storage_manager.h/.cpp` (Operasi NVS & LittleFS)
     * `gpio_switch.h/.cpp` (Pembacaan saklar, debounce, trigger restart)
     * `wifi_portal.h/.cpp` (Handler Mode AP, Wi-Fi Scan, API Server)
     * `web_sync.h/.cpp` (Handler Mode STA & sinkronisasi server)
     * `jws_display.h/.cpp` (Kontrol panel LED matriks & status notifikasi)
   - Dilarang menggunakan `delay()` di dalam `loop()`. Gunakan `millis()` untuk seluruh penjadwalan tugas agar refresh rate panel LED tetap stabil tanpa flicker.
```

---

## 5. Rencana Pengujian & Verifikasi Bertahap

Lakukan pengujian secara berurutan dari Tahap 1 hingga Tahap 6. Jangan melanjutkan ke tahap berikutnya sebelum kriteria kelulusan (*Pass Criteria*) pada tahap saat ini terpenuhi.

### Tahap 1: Verifikasi Penyimpanan Persisten (NVS & LittleFS)
* **Tujuan:** Memastikan kredensial Wi-Fi dan konfigurasi JWS tidak hilang setelah perangkat di-*restart* atau diputus dari sumber listrik.
* **Langkah Pengujian:**
  1. Jalankan firmware dan simpan data dummy `ssid = "TestWiFi"`, `password = "12345678"` ke NVS serta nilai kecerahan panel `brightness = 80` ke `/jws_config.json`.
  2. Tekan tombol **EN/RST** pada board ESP32.
  3. Cabut kabel daya (USB/Adaptor) selama **10 detik**, lalu hubungkan kembali.
  4. Amati output pada Serial Monitor saat proses *boot*.
* **Kriteria Kelulusan (*Pass Criteria*):**
  * [ ] Nilai `ssid`, `password`, dan `brightness` terbaca identik dengan data sebelum daya dicabut.
  * [ ] Tidak muncul pesan error `LittleFS Mount Failed` atau kegagalan parsing JSON.

### Tahap 2: Verifikasi Saklar Fisik GPIO & Stabilitas Restart
* **Tujuan:** Memastikan perpindahan saklar memicu *restart* bersih tepat satu kali tanpa *bouncing* atau *restart loop*.
* **Langkah Pengujian:**
  1. Pastikan saklar berada di posisi **AP (HIGH)**, nyalakan ESP32, dan pastikan sistem masuk ke Mode AP.
  2. Ubah posisi saklar dengan cepat ke posisi **STA (LOW)** sebanyak 3 kali dalam selang waktu berbeda.
  3. Kembalikan saklar ke posisi **AP (HIGH)**.
  4. Pantau log Serial Monitor dan tampilan panel LED.
* **Kriteria Kelulusan (*Pass Criteria*):**
  * [ ] ESP32 hanya melakukan `ESP.restart()` **1 kali** untuk setiap perubahan posisi saklar yang stabil.
  * [ ] Tidak terjadi *boot loop* atau *watchdog timer (WDT) reset*.
  * [ ] Tampilan panel LED tidak mengalami *freeze* saat saklar diam pada salah satu posisi.

### Tahap 3: Verifikasi Mode AP, Wi-Fi Scan, dan Simpan Kredensial
* **Tujuan:** Memastikan ESP32 mampu memindai jaringan sekitar dan menyimpan kredensial tanpa langsung berpindah mode.
* **Langkah Pengujian:**
  1. Posisikan saklar pada **Mode AP**.
  2. Hubungkan ponsel Android ke hotspot Wi-Fi ESP32.
  3. Akses endpoint scan (`GET /api/scan`) dari aplikasi Android atau browser/Postman.
  4. Pilih salah satu SSID router yang tersedia, masukkan password yang benar, lalu kirim ke endpoint simpan (`POST /api/wifi`).
* **Kriteria Kelulusan (*Pass Criteria*):**
  * [ ] Daftar SSID sekitar muncul lengkap beserta kekuatan sinyal (RSSI) tanpa membuat koneksi hotspot terputus.
  * [ ] Setelah menekan simpan, API mengembalikan respon sukses (`200 OK`), dan **ESP32 tetap bertahan di Mode AP** (tidak restart otomatis sampai saklar dipindahkan).
  * [ ] Log Serial Monitor mengonfirmasi kredensial baru telah tersimpan di NVS.

### Tahap 4: Verifikasi Mode STA & Indikator Panel LED
* **Tujuan:** Memastikan ESP32 mampu terhubung ke internet menggunakan kredensial tersimpan dan memberikan umpan balik visual yang jelas pada panel LED.
* **Langkah Pengujian:**
  1. Pindahkan saklar fisik dari posisi AP ke posisi **STA**.
  2. Amati proses *boot* dan tampilan pada panel LED matriks.
  3. Lakukan uji negatif dengan memasukkan password Wi-Fi yang salah pada Tahap 3, lalu pindahkan saklar ke **STA**.
* **Kriteria Kelulusan (*Pass Criteria*):**
  * [ ] Panel LED menampilkan status proses koneksi (misal: `"CONNECTING..."`).
  * [ ] Setelah terhubung ke router dan internet, panel LED menampilkan indikator keberhasilan (misal: `"ONLINE - READY"`).
  * [ ] Pada skenario password salah, ESP32 tidak *hang* dan panel LED menampilkan indikator gagal (misal: `"WIFI FAILED"`).

### Tahap 5: Verifikasi Sinkronisasi Konfigurasi dari Web/Server
* **Tujuan:** Memastikan konfigurasi yang disimulasikan di aplikasi Web berhasil diterima, divalidasi, dan diterapkan oleh ESP32.
* **Langkah Pengujian:**
  1. Dalam kondisi ESP32 **Online (Mode STA)**, ubah beberapa parameter di aplikasi Web (misal: teks berjalan masjid, durasi iqomah Subuh, dan koordinat kota).
  2. Kirim konfigurasi tersebut ke ESP32.
  3. Uji juga pengiriman payload JSON yang tidak lengkap/rusak untuk menguji ketahanan sistem.
* **Kriteria Kelulusan (*Pass Criteria*):**
  * [ ] Panel LED menampilkan notifikasi singkat bahwa konfigurasi berhasil diterima/diperbarui.
  * [ ] Tampilan pada panel LED langsung berubah sesuai parameter baru dari Web.
  * [ ] Payload rusak ditolak dengan aman tanpa menimpa konfigurasi valid sebelumnya.

### Tahap 6: Verifikasi Siklus Penuh (Kembali ke Mode AP & Operasi Mandiri)
* **Tujuan:** Memastikan perangkat dapat kembali beroperasi secara mandiri (offline) dengan membawa konfigurasi terbaru hasil sinkronisasi web.
* **Langkah Pengujian:**
  1. Setelah Tahap 5 berhasil, pindahkan saklar fisik kembali ke posisi **AP**.
  2. Tunggu ESP32 selesai me-restart.
  3. Matikan router internet / jauhkan perangkat dari jangkauan internet.
  4. Cabut daya ESP32, pasang kembali, dan biarkan berjalan selama minimal 15 menit.
* **Kriteria Kelulusan (*Pass Criteria*):**
  * [ ] ESP32 kembali memancarkan hotspot AP lokal.
  * [ ] Seluruh jadwal sholat, teks berjalan, dan pengaturan terbaru dari Web tetap tampil akurat di panel LED meskipun tidak ada koneksi internet.
  * [ ] Tidak ada penurunan performa atau *flicker* pada panel LED selama pengujian operasional berlangsung.
```

Dokumen lengkap tersebut sudah siap digunakan sebagai referensi teknis maupun *system prompt* untuk AI saat men-generate kode firmware ESP32 kamu. Jika kamu ingin melanjutkan ke tahap pembuatan struktur JSON konfigurasi atau langsung mulai menulis kerangka kodenya, beri tahu saja bagian mana yang ingin dikerjakan terlebih dahulu.