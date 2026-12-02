# Catatan Saklar WiFi Switch (`AP` / `STA`) — JWS Al-JANNAH

Dokumen ini mencatat mekanisme perpindahan mode WiFi **Single-Mode** (`JWS_MODE_AP` atau `JWS_MODE_STA`, tidak pernah `WIFI_AP_STA`), penggunaan tombol fisik **BOOT (`GPIO 0`)**, status pin warisan **`GPIO 34` (`MODE_SWITCH_PIN`)**, serta kendali lewat jaringan dan pengaman anti-terkunci.

---

## 1. Prinsip Kerja Saat Ini

1. **Awal Menyala Selalu Mode AP (`<Nama Masjid/Mushola>_JWS-XXXXXX-XXXX` / `11.11.11.11`)**:
   - Pada `setup()` di `src/main.cpp`, firmware memuat kredensial WiFi dari NVS namespace `wifi_creds` melalui `loadWifiCreds()`. Sandi WiFi AP bawaan diturunkan unik per unit (`JWS@XXXXXXXX` lewat `HMAC-SHA256`) sehingga tidak memakai `123456789` generik, sementara Aplikasi Android resmi terhubung otomatis saat mengetuk SSID `<Masjid>_JWS-XXXXXX-XXXX`.
   - Perangkat hanya masuk ke **`JWS_MODE_STA`** apabila seluruh syarat terpenuhi:
     - `hasStaCreds == true`
     - `staSsid.length() > 0`
     - `staModeEnabled == true` (`sta_mode` di NVS `wifi_creds`)
   - Jika salah satu syarat belum terpenuhi (board baru di-flash, belum pernah diisi router WiFi, atau sudah dikembalikan ke AP), perangkat **selalu menyala dalam `JWS_MODE_AP`**.
2. **Transisi Mode AP -> Router WiFi -> Restart -> Mode STA**:
   - Ketika konfigurasi router disimpan (`POST /api/wifi`, `POST /api/wifi/config`, atau dari Aplikasi Android menu **Sistem -> Hotspot AP & Router STA**), firmware menyimpan `sta_ssid`, `sta_pw`, menyetel `sta_mode = true`, serta mereset flag `sta_ok = false`.
   - Restart hanya dijalankan bila diminta (`restart_now: true` / `1`, lewat endpoint pindah mode, perintah TCP `ZST` / `ZRB`, atau cabut-pasang daya). Setelah restart, ESP32 otomatis masuk **`JWS_MODE_STA`**.

```mermaid
flowchart TD
    BOOT["Power On / Restart ESP32"] --> NVS["Baca NVS wifi_creds (loadWifiCreds)"]
    NVS --> CEK{"has_creds & sta_ssid != '' & sta_mode == true?"}
    CEK -- "Tidak" --> AP["Jalankan Single-Mode AP (11.11.11.11)"]
    AP --> CFG["Konfigurasi sta_ssid & sta_pw + restart_now"]
    CFG --> BOOT
    CEK -- "Ya" --> STA["Jalankan Single-Mode STA (Hubung Router)"]
    STA --> CONN{"WL_CONNECTED?"}
    CONN -- "Ya" --> OK["Set sta_ok = true (Siap Cloud Sync & OTA)"]
    CONN -- "Gagal >= 45 detik & sta_ok == false" --> FB["Set sta_mode = false lalu Restart ke AP"]
    OK --> HOLD{"Tombol BOOT GPIO 0 >= 3s / ZAP / mode AP?"}
    STA --> HOLD
    HOLD -- "Ya" --> AP_RST["Simpan sta_mode = false lalu Restart ke AP"]
    AP_RST --> BOOT
    FB --> BOOT
```

---

## 2. Status Saklar Fisik (`GPIO 0` vs `GPIO 34`)

| Pin / Konstanta | Peran Saat Ini | Konfigurasi GPIO | Keterangan Teknis |
| :--- | :--- | :--- | :--- |
| **`GPIO 0`** (`Tombol BOOT`) | **Aktif (Reset Darurat ke AP)** | `INPUT_PULLUP` (Active-LOW, aktif hanya saat `JWS_MODE_STA`) | Dipasang via `gpioSwitch.beginMode(runMode, !pinZeroDipakai(ACTIVE_PIN), 0)`. Jika ditahan ke `GND` selama **`>= 3000 ms` (`3 detik`)**, firmware menampilkan `KE MODE AP... / RESTARTING...`, menyetel `sta_mode = false` & `sta_ok = false`, lalu `ESP.restart()`. Otomatis dinonaktifkan bila pinout `ACTIVE_PIN` memakai `GPIO 0`. |
| **`GPIO 34`** (`MODE_SWITCH_PIN` / `ACTIVE_PIN.SWITCH_PIN`) | **Warisan / Pasif** | Tidak di-poll saat boot maupun `loop()` | Tetap disimpan pada struct `PCB_A`..`PCB_D`, pinout kustom (`pcb_config == 5`), validasi `validasiPinoutJws()` (`wajib=false`, `inputOnlyBoleh=true`), serta JSON `/jws_config.json` (`switch_pin`) demi kompatibilitas konfigurasi hardware. |

### Mengapa `GPIO 34` Tidak Lagi Dipakai Sebagai Saklar Boot Otomatis?
- Pin **`GPIO 34` sampai `GPIO 39`** pada ESP32 adalah pin *input-only* yang **tidak memiliki resistor internal pull-up maupun pull-down**.
- Bila `GPIO 34` dibiarkan terbuka tanpa resistor pull-up eksternal (`10k` ohm ke `3.3V`), tegangannya mudah mengambang (*floating*). Pada versi sebelumnya (`INPUT`), pembacaan acak tersebut menyebabkan board langsung mencoba masuk Mode STA (`NO WIFI CREDS`) saat pertama menyala atau memicu reboot tak terduga di `loop()`.
- Untuk mencegah perangkat gagal boot ke AP di papan yang tidak memasang saklar + resistor eksternal pada `GPIO 34`, keputusan mode boot dipindahkan ke NVS (`wifi_creds`) dan tombol `BOOT` (`GPIO 0`) dijadikan reset fisik darurat.

### Catatan Hardware & Pemasangan Saklar Tambahan
1. **Memakai Tombol `BOOT` (`GPIO 0`)**:
   - **Peringatan strapping ESP32**: `GPIO 0` menentukan mode boot chip (`HIGH` = boot normal dari Flash, `LOW` = mode flash/download UART). **Jangan menekan atau menahan tombol `BOOT` saat menyalakan daya atau sesaat setelah reset**; tekan hanya setelah JWS sudah menyala penuh dalam Mode STA dan tahan minimal **3 detik** hingga muncul tulisan `KE MODE AP...` di panel LED.
2. **Bila di Masa Depan Ingin Memakai Saklar SPST Fisik di `GPIO 34`**:
   - Wajib pasang resistor **pull-up eksternal `10k` ohm dari `GPIO 34` ke `3.3V`**, lalu hubungkan saklar SPST antara `GPIO 34` dan `GND` (logika terbuka = `HIGH`, tertutup ke ground = `LOW`).
   - Tanpa resistor pull-up eksternal tersebut, jangan aktifkan kembali pembacaan `digitalRead(34)` pada firmware.
3. **Perbedaan Nilai `switch_pin` di JSON**:
   - Pada ekspor/impor konfigurasi `/jws_config.json` (`storage_manager.cpp`), key `"switch_pin"` berisi `ACTIVE_PIN.SWITCH_PIN` (bawaan `34`).
   - Pada status runtime `GET /api/info` (`handleGetInfo` di `lib/Jws_Masjid/WebHandler.cpp`), key `"switch_pin"` mengembalikan `gpioSwitch.switchPin()` yang saat ini bernilai `0` (mengacu ke tombol `BOOT` `GPIO 0`).

---

## 3. Pindah Mode Lewat Jaringan & Pengaman Anti-Terkunci

### A. HTTP API Port `80` (`WebHandler.cpp`)
- **`POST /api/wifi` & `POST /api/wifi/config`**:
  - Menerima `ssid`/`password` atau `sta_ssid`/`sta_pw`, opsional `sta_mode` (`0`/`1`), `ap_ssid`, `ap_pw`, `hide_ssid`, dan `restart_now` (`0`/`1`).
  - Menyimpan kredensial ke NVS `wifi_creds`, menyetel `sta_mode = true` bila `sta_ssid` terisi, lalu merespons `mode`, `next_boot_mode`, `sta_mode`, `restart_required`, dan `restarting`.
- **`POST /api/wifi/mode`**:
  - Payload JSON: `{"mode": "AP", "restart": true}` atau `{"mode": "STA", "restart": true}`.
  - Mengubah `sta_mode` di NVS lalu menampilkan banner status dan me-restart ESP32 bila `restart` bernilai `true` (bawaan `true`). Permintaan `"STA"` tanpa `sta_ssid` tersimpan ditolak dengan **HTTP `400`**.
- **`GET /api/info`**:
  - Mengembalikan status `"mode"` (`"AP"`/`"STA"`), `"next_boot_mode"` (`"AP"`/`"STA"`), `"sta_verified"` (`true`/`false`), `"has_wifi_creds"`, `"sta_ssid"`, serta `"switch_pin"`.

### B. Perintah TCP Port `137` (`Bagian_Remot_Wifi.cpp`)
- **`ZAP`**: set `sta_mode = false` di NVS, tampilkan `KE MODE AP... / RESTARTING...`, lalu `ESP.restart()`.
- **`ZST`**: bila `hasStaCreds && staSsid.length() > 0`, set `sta_mode = true` di NVS, tampilkan `KE MODE STA... / RESTARTING...`, lalu `ESP.restart()`.
- **`ZRB`**: restart perangkat menggunakan flag mode yang sudah tersimpan di NVS.

### C. Aplikasi Android (`Android_app/lib/pages/sistem_page.dart`)
Pada tab **Sistem -> Hotspot AP & Router STA (Single-Mode NVS)**:
- **`Simpan WiFi`**: mengirim kredensial router ke NVS tanpa langsung restart (`restartNow: false`).
- **`Simpan & Restart -> Mode STA`**: menyimpan kredensial sekaligus me-restart ESP32 agar langsung mencoba terhubung ke router (`restartNow: true`).
- **`Kembali ke Mode AP`**: muncul saat `mode == 'STA'` atau `next_boot_mode == 'STA'` untuk mengirim `POST /api/wifi/mode` (`mode: 'AP'`, `restart: true`).

### D. Auto-Fallback `45 Detik` (`web_sync.cpp`)
- Timeout satu siklus sambung router pada `STA_CONNECT_TIMEOUT_MS` adalah `20000 ms` (`20 detik`).
- Jika kredensial router **belum pernah terverifikasi** (`sta_ok == false`) dan gagal tersambung sampai melewati **`45000 ms` (`45 detik`)** sejak mulai siklus boot STA (`gStaBootCycleAt`), ESP32 menampilkan `"WIFI GAGAL / KEMBALI MODE AP"`, menyetel `sta_mode = false` & `sta_ok = false`, lalu otomatis `ESP.restart()` kembali ke Mode AP agar perangkat tidak terkunci akibat salah sandi atau salah pilih SSID.
- Sebaliknya, begitu router berhasil tersambung (`WL_CONNECTED`), flag `sta_ok` disimpan `true` ke NVS; jika suatu saat router mati/terputus di tengah jalan, perangkat akan mencoba menyambung ulang tiap `30000 ms` (`30 detik`) tanpa tiba-tiba keluar dari Mode STA.

---

## 4. Berkas Terkait

- `src/main.cpp`: logika keputusan boot Single-Mode dari NVS `wifi_creds`, pemeriksaan `pinZeroDipakai()`, dan pantauan `gpioSwitch.pollSwitchChanged()` di `loop()`.
- `lib/Jws_Masjid/config.h`: konstanta `MODE_SWITCH_PIN` (`34`), `STA_CONNECT_TIMEOUT_MS` (`20000UL`), dan enum `JwsRunMode`.
- `lib/Jws_Masjid/gpio_switch.h` & `lib/Jws_Masjid/gpio_switch.cpp`: manajemen tombol `BOOT` (`GPIO 0`) selama `>= 3000 ms` pada Mode STA.
- `lib/Jws_Masjid/storage_manager.h` & `lib/Jws_Masjid/storage_manager.cpp`: persistensi flag `sta_mode`, `sta_ok`, dan validasi pinout `SWITCH_PIN`.
- `lib/Jws_Masjid/WebHandler.cpp`, `lib/Jws_Masjid/Bagian_Remot_Wifi.cpp`, `lib/Jws_Masjid/web_sync.cpp`: endpoint HTTP, parser TCP `ZAP`/`ZST`, dan auto-fallback STA 45 detik.
- `Android_app/lib/pages/sistem_page.dart`: UI kendali AP/STA di Aplikasi Android.
