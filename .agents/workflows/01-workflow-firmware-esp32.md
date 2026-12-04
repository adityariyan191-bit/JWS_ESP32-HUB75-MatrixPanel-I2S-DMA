# Workflow Detail 01: Pengembangan, Konfigurasi Pinout, & Build Firmware ESP32 JWS

Dokumen ini menjadi panduan langkah demi langkah bagi agen AI saat menyunting firmware ESP32 di `src/`, `lib/Jws_Masjid/`, dan `platformio.ini`.

---

## 1. Peta Berkas & Batas Tanggung Jawab
- `src/main.cpp`: Inisialisasi awal sistem, preset pinout `PCB_A..PCB_D`, loop utama non-blokir, manajemen kecerahan malam (`23:00–03:30` diredupkan ke `10`), pembacaan RTC `DS3231` tiap `200 ms`, dan pantauan tombol darurat `BOOT` (`GPIO 0`).
- `lib/Jws_Masjid/config.h`: `FIRMWARE_VERSION` (`v1.7.23`), `FIRMWARE_VERSION_CODE` (`193`), **`DEFAULT_PCB` (`2` = PCB Hijau / `PCB_B`)**, pin warisan `MODE_SWITCH_PIN` (`34`), jalur `/jws_config.json`, serta interval sinkronisasi STA.
- `lib/Jws_Masjid/secrets.h` & `cloud_ca.h`: Public Key ECDSA P-256 `kJwsAuthPubKey`, secret terpisah (`JWS_OTA_SECRET`, `JWS_DEVICE_SYNC_KEY`, `JWS_WIFI_AP_SECRET` via `secrets.local.h`), serta Root CA pinning HTTPS Cloud OTA (`ISRG Root X1` & `GTS Root R4`).
- `lib/Jws_Masjid/Definition.h` & `Common.h`: Struct `pin_config_t` (termasuk `SWITCH_PIN`), `struct_prm`, `AudioConfig`, dan `MessageStyle`.
- `lib/Jws_Masjid/gpio_switch.*`: Manajemen mode boot Single-Mode (`AP` saat awal menyala / belum dikonfigurasi WiFi, `STA` setelah kredensial STA disimpan dan direstart) + deteksi tombol `BOOT` (`GPIO 0`, tahan `>= 3 detik` saat STA) untuk reset darurat ke Mode AP.
- `lib/Jws_Masjid/storage_manager.*`: Persistensi **NVS (`Preferences`)** (`wifi_creds`, `sys_state`, `nvs_license`, `cloud_cfg`, `hw_cfg`), validasi pinout `validasiPinoutJws()`, **LittleFS `/jws_config.json`** (`DynamicJsonDocument(6144)` + tulis atomik `.tmp`), serta cermin EEPROM `2048 B`.
- `lib/Jws_Masjid/license_manager.*`, `ota_capsule.*`, & `jws_display.*`: `Device_ID` dari eFuse MAC, aktivasi/pencabutan asimetris `ECDSA P-256`, dekripsi kapsul OTA `JWSPKG02` (AES-256-CTR + `ECDSA P-256`), bukti sinkronisasi HMAC `X-JWS-Proof`, serta layar status/kunci panel LED.
- `lib/Jws_Masjid/wifi_portal.*` & `web_sync.*`: Manajemen Single-Mode (`WIFI_AP` atau `WIFI_STA`, DILARANG `WIFI_AP_STA`), klien HTTPS `setReuse(true)`, Cloud Sync `/api/public/device/sync`, Cloud OTA SHA-256, dan penerapan `pendingConfig` memakai `uint64_t cfg_ver`.
- `lib/Jws_Masjid/WebHandler.cpp` & `WebPage.h`: Server HTTP port `80` serta portal cadangan HTML terkompresi Gzip (`WEB_PAGE_HTML_GZ`).
- `lib/Jws_Masjid/Tampilan.*`, `PRayer.*`, `Bagian_Remot_Wifi.*`: Renderer panel HUB75 dengan cache RAM 6 slot pesan (`gCachePesan`), hisab sholat/Hijriah/Jawa, serta parser TCP port `137`.

---

## 2. Urutan Boot Wajib (DILARANG Diacak)
Di dalam `setup()` (`src/main.cpp`):
1. `EEPROM.begin(2048)` & `Serial.begin(115200)`.
2. `beginStorage()` -> mount LittleFS lebih awal.
3. `loadSystemConfig()` -> panggil `loadHardwareConfig(pcb, ACTIVE_PIN)` (**NVS `hw_cfg` -> factory `/jws_config.json` jika eksplisit -> fallback EEPROM `940..964` memakai `DEFAULT_PCB = 2` PCB Hijau**). Pastikan `ACTIVE_PIN` dan dimensi panel sudah benar **sebelum** menyentuh GPIO atau `Disp->begin()`.
4. Muat `wifiCreds` dari NVS `wifi_creds` -> awal nyala selalu `JWS_MODE_AP`, masuk `JWS_MODE_STA` hanya saat `hasStaCreds && staSsid.length() > 0 && staModeEnabled`, lalu panggil `gpioSwitch.beginMode(...)` untuk pantau tombol `BOOT` (`GPIO 0`).
5. `loadJwsConfig()` -> muat seluruh parameter sholat, iqomah, pesan RGB565, dan audio dari `/jws_config.json` lalu segarkan cache tampilan (`segarkanCacheTampilan()`).
6. `licenseManager.begin()` -> muat status lisensi `ECDSA P-256` dari NVS `nvs_license`.
7. Inisialisasi `MatrixPanel_I2S_DMA` (`ACTIVE_PIN.*`), baru WiFi Mode Tunggal (`initWifiApMode` atau `initWifiStaMode`), RTC (`Wire.begin(ACTIVE_PIN.SDA, ACTIVE_PIN.SCL)`), dan DFPlayer Mini.

---

## 3. Aturan Hardware PCB, Pinout GPIO Kustom (`pcb_config = 5`), & EEPROM

### 3.1 Preset Bawaan
- `1`: **PCB Tipe A (Microten)** (`BUZZ=12 LOW/HIGH`, `RXD2=14`, `TXD2=13`, `RELAY=-1`, `SWITCH=34`).
- `2`: **PCB Tipe B (PCB Hijau / Boney Hijau — DEFAULT BAWAAN)** (`BUZZ=23 HIGH/LOW`, `SDA=33`, `SCL=32`, `RXD2=13`, `TXD2=14`, `RELAY=12`, `SWITCH=34`).
- `3`: **PCB Tipe C** (`BUZZ=12 HIGH/LOW`, `SDA=23`, `SCL=13`, `RXD2=14`, `TXD2=27`, `RELAY=-1`, `SWITCH=34`).
- `4`: **PCB Tipe D** (`BUZZ=23 HIGH/LOW`, `SDA=32`, `SCL=33`, `RXD2=1`, `TXD2=-1`, `RELAY=-1`, `SWITCH=34`).
- `5`: **Custom Pinout GPIO** (disimpan di NVS `hw_cfg` `"pins"` + dicerminkan ke `"pins"` di `/jws_config.json`).

### 3.2 Validasi Anti-Brick (`validasiPinoutJws`)
Setiap input pinout dari HTTP `/api/system`, `/api/config/import`, atau `/jws_config.json` WAJIB divalidasi **sebelum** disimpan ke NVS/EEPROM:
1. Tolak GPIO **Flash SPI (`6–11`)** dan GPIO non-eksisten (`< -1`, `> 39`, `20`, `24`, `28–31`).
2. Tolak pin **input-only (`34–39`)** jika dipasang ke pin output (`R1..CLK`, `E_PIN`, `BUZZ`, `SDA`, `SCL`, `TXD2`, `RELAY`).
3. Pin wajib (`R1, G1, B1, R2, G2, B2, A, B, C, LAT, OE, CLK`) tidak boleh `-1`.
4. Pada mode `pcb_config = 5`, tolak nomor GPIO duplikat antar pin aktif (`!= -1`).
5. Periksa `if (ACTIVE_PIN.RELAY != -1)` dan `if (ACTIVE_PIN.BUZZ != -1)` sebelum `pinMode`/`digitalWrite`.

### 3.3 Batas Penyimpanan
- **EEPROM `2048 B` sudah teralokasi (`0..1512`)** sesuai `ARCHITECTURE.md`. DILARANG menaruh konfigurasi pinout atau data baru ke offset yang bertabrakan; gunakan NVS (`Preferences`) dan LittleFS `/jws_config.json`.
- Setiap penyimpanan konfigurasi pesan atau jadwal wajib memanggil `segarkanCacheTampilan()` agar cache RAM `gCachePesan` langsung mutakhir tanpa membaca ulang EEPROM setiap frame.

---

## 4. Aturan Jaringan, Mode Tunggal AP/STA, & File Config
1. **DILARANG** memakai `WiFi.mode(WIFI_AP_STA)`.
2. Saat awal nyala (NVS `sta_mode == false` atau `has_creds == false`), ESP32 selalu masuk **Mode AP (`<Nama Masjid>_JWS-XXXXXX-XXXX` / `11.11.11.11`)**.
3. `POST /api/wifi` dan `POST /api/wifi/config` menyimpan kredensial router (`sta_ssid`, `sta_pw`, `sta_mode = true`) ke NVS `wifi_creds` lalu merespons `200 OK` (`next_boot_mode: "STA"`, `restart_required: true`) — tidak restart otomatis kecuali `"restart_now": true` atau memakai `POST /api/wifi/mode` / `ZRB` / `ZST`.
4. Jika kredensial router baru (`sta_ok == false`) gagal terhubung selama `>= 45 detik` setelah restart ke STA, perangkat otomatis fallback `sta_mode = false` dan restart kembali ke Mode AP agar tidak terkunci.
3. `POST /api/config/import` adalah endpoint transaksi Setup Awal 1-Langkah / impor file `jws_config.json` (`DynamicJsonDocument(6144)`): validasi `pins` dahulu (`400` jika tidak aman), baru simpan parameter sholat, pesan, audio, panel, pinout, WiFi, & Cloud. Hanya panggil `ESP.restart()` bila field hardware/panel/AP berubah.
4. `syncWithCloudPortal()` wajib membaca `configVersion` sebagai **`uint64_t`** (bukan `uint32_t`, karena `Date.now()` Portal Web bernilai ~`1.79e12`) dan menyimpannya ke NVS `sys_state` (`cfg_ver`) agar ACK `pendingConfig` tidak hilang saat restart.
5. `WebPage.h`: portal lokal AP (`WEB_PAGE_HTML_GZ`) terkompresi Gzip level 9. Jika mengubah HTML-nya, kompres ulang dengan Python `gzip.compress(..., compresslevel=9, mtime=0)`.

---

## 5. Optimasi Performa & Batas Memori
- Gunakan `#if CORE_DEBUG_LEVEL > 0` untuk log serial periodik; hindari alokasi `String` dinamis di dalam fungsi render (`Tampilan.cpp`, `PRayer.cpp`).
- Gunakan peredupan kecerahan malam (`23:00–03:30` -> `10`) di `matrix_init()` dengan menyimpan kecerahan terakhir agar tidak mengirim perintah berulang setiap frame.
- Pastikan pemakaian **Flash `<= 90%`** pada output `pio run` (partisi OTA `1.31 MB`). Bila melebihi `89%`, optimasi ukuran `WebPage.h` / font / string literal sebelum rilis OTA.

---

## 6. Prosedur Kompilasi & Verifikasi Firmware
```powershell
pio run
```
- Wajib keluar `[SUCCESS]` dengan `0` error dan `Flash <= 90%`.
- Jika mengubah endpoint `/api/...` atau field JSON di `WebHandler.cpp` / `storage_manager.cpp`, wajib sinkronkan `Android_app/` + `web_app/` dan jalankan `cd web_app && npm run check:sync`.
