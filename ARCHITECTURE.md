# Arsitektur Sistem — Monorepo JWS Al-JANNAH

Dokumen ini menjelaskan arsitektur teknis end-to-end ekosistem **JWS Al-JANNAH** yang menyatukan tiga komponen utama: **Controller ESP32 (Embedded)**, **Aplikasi Android (Flutter + Kotlin Native)**, dan **Portal Web OTA & Manajemen (`web_app/` Monorepo)**.

---

## 1. Gambaran Umum Sistem

```mermaid
flowchart LR
    subgraph ESP32["ESP32 Controller (Hardware JWS)"]
        HUB["HUB75 LED Matrix (PCB A-D)"]
        RTC["DS3231 RTC"]
        DFP["DFPlayer Mini + Relay"]
        TCP137["TCP Server :137 (Real-time Cmd)"]
        HTTP80["HTTP Server :80 (REST & OTA)"]
        CLOUDC["Cloud OTA & Sync Client (STA)"]
    end

    subgraph ANDROID["Aplikasi Android (Flutter + Kotlin)"]
        UI["UI Layer (Light/Dark #FDBA21 + RBAC)"]
        STATE["State (AuthController & JwsController)"]
        CLIENT["JwsClient (dart:io TCP + HTTP)"]
        KOTLIN["MainActivity.kt (WiFi Bind, GPS, mDNS, Picker, Kompas)"]
    end

    subgraph SERVER["Proxmox VM/LXC + Cloudflare"]
        CF["Cloudflare DNS & SSL Proxy"]
        NGINX["Nginx UI Reverse Proxy (:80/:443 -> :4000)"]
        PM2["PM2 Native Service (Node.js dist/)"]
        STORE["Atomic Store (data/db.json + uploads/)"]
    end

    subgraph CI["GitHub Actions CI/CD"]
        SYNC["check-sync.mjs (Contract Guard)"]
        BUILDS["PIO Build + Flutter APK + Web Bundle"]
    end

    ANDROID -- "AP Lokal (11.11.11.11) / STA" --> TCP137
    ANDROID -- "AP Lokal / STA HTTP" --> HTTP80
    ESP32 -- "WiFi STA Internet (HTTPS/HTTP)" --> CF
    ANDROID -- "Internet (Cek Manifest, Download APK/BIN, Sync)" --> CF
    CF --> NGINX --> PM2 --> STORE
    CI -- "Deploy build-only bundle via SSH + Auto-publish .bin/.apk" --> PM2
```

---

## 2. Arsitektur Embedded ESP32 (`src/`, `lib/Jws_Masjid/`)

### 2.1 Komponen & Tanggung Jawab
| Berkas | Peran |
| :--- | :--- |
| `src/main.cpp` | Boot Single-Mode dari NVS `wifi_creds` (`WIFI_AP` saat awal nyala, `WIFI_STA` sesudah simpan kredensial WiFi & restart; tanpa `WIFI_AP_STA`), init `PCB_A..D` (`ACTIVE_PIN`), HUB75 dini, mDNS `jws.local`, pantau tombol `BOOT` (`GPIO 0`, tahan `>= 3s` saat STA -> `ESP.restart()` ke AP), serta license guard. |
| `lib/Jws_Masjid/config.h`, `secrets.h`, `cloud_ca.h` | Konstanta firmware (`v1.7.23`, pin warisan `MODE_SWITCH_PIN = 34`, timeout STA `20s`, path `/jws_config.json`), Public Key ECDSA `kJwsAuthPubKey[65]` (+ override lokal `secrets.local.h`), dan Root CA TLS Cloud (`ISRG Root X1` & `GTS Root R4`). |
| `lib/Jws_Masjid/gpio_switch.cpp`, `storage_manager.cpp` | Reset darurat tombol `BOOT` (`GPIO 0`) ke Mode AP, persistensi **NVS (`Preferences`)** (`wifi_creds` + `sta_mode`/`sta_ok`, `sys_state`, `nvs_license`, `cloud_cfg`, `hw_cfg`), serta **LittleFS JSON** `/jws_config.json` (+ fallback `loadDefaultConfig()` & cermin EEPROM legacy). |
| `lib/Jws_Masjid/license_manager.cpp`, `ota_capsule.cpp`, `jws_display.cpp` | `Device_ID` deterministik dari `ESP.getEfuseMac()`, verifikasi tanda tangan asimetris **ECDSA P-256** (`JWS1` lisensi & `JWSPKG02` kapsul OTA AES-256-CTR), proof sinkronisasi `X-JWS-Proof`, serta layar kunci `UNLICENSED` & status overlay. |
| `lib/Jws_Masjid/wifi_portal.cpp`, `web_sync.cpp` | State machine Single-Mode AP (`11.11.11.11`) vs Mode STA non-blocking (verifikasi TLS Root CA, `Zero-Touch Activation` `/api/device/status`, tarik `pendingConfig` via `/api/public/device/sync`, dan Cloud OTA HTTPS `/api/firmware/check`). |
| `lib/Jws_Masjid/Tampilan.cpp` | Renderer panel HUB75 DMA (`JamBesar`, `Animasi_tanggal`, `jadwalSholat`, `informasi`, `drawQori`, `drawTarkhim`, `drawAzzan`, `drawIqomah1`, `blinkBlock`). |
| `lib/Jws_Masjid/PRayer.cpp` | Kalkulasi hisab sholat standar Kemenag RI, konversi Hijriah Kuwaiti, dan hari pasaran Jawa. |
| `lib/Jws_Masjid/Bagian_Remot_Wifi.cpp` | Parser TCP socket port `137` (dengan license guard) dan helper EEPROM (`SavePrm`). |
| `lib/Jws_Masjid/WebHandler.cpp` | WebServer port `80`: endpoint `/api/settings`, `/api/config`, `/api/scan`, `/api/wifi` (simpan ke NVS tanpa restart paksa), `/api/activate`, `/api/audio`, `/api/ota`, dan `/api/cloud*`. |
| `lib/Jws_Masjid/Common.h`, `Definition.h` | Struct data (`struct_prm`, `AudioConfig`, `MessageStyle`, `pin_config_t`) dan deklarasi global. |

### 2.2 Peta Alokasi EEPROM (`2048` Byte)
| Rentang Alamat | Isi Data | Keterangan |
| :--- | :--- | :--- |
| `0..35` | `struct_prm` + `Iqomah[1,4,5,6,7]` + `k1..k7` | Koordinat, timezone, kecerahan, ikhtiyati, koreksi hijriah, buzzer, lama sholat/jumat, iqomah & koreksi sholat |
| `100..249` | `info1` (140 B) + `MessageStyle i1` (addr 240) | Pesan berjalan 1 + gaya RGB565 |
| `250..399` | `info2` (140 B) + `MessageStyle i2` (addr 390) | Pesan berjalan 2 + gaya RGB565 |
| `400..549` | `info3` (140 B) + `MessageStyle i3` (addr 540) | Pesan berjalan 3 + gaya RGB565 |
| `550..629` | `n_masjid` (70 B) + `MessageStyle pesan` (addr 620) | Nama masjid / pesan utama + gaya RGB565 |
| `630..709` | `teks_sholat` (70 B) + `MessageStyle shl` (addr 700) | Pesan saat sholat + gaya RGB565 |
| `710..789` | `teks_jumat` (70 B) + `MessageStyle jum` (addr 780) | Pesan saat Jumat + gaya RGB565 |
| `800..964` | AP SSID, AP Password, Hide SSID, PCB Default/Active, Panel W/H/Count/Scan/Driver | Pengaturan jaringan AP & HUB75 |
| `1100..1159` | `AudioConfig PrmAudio` | Konfigurasi `q/t/a/i` 5 sholat, alarm (`al_*`), jadwal (`sc_*`), volume (`vol`) |
| `1200..1303` | `sta_ssid` (1200) & `sta_pw` (1240) | Kredensial router WiFi Bridge/STA |
| `1350..1512` | `cloud_url` (1350, 128 B), `device_id` (1480, 32 B), `auto_ota` (1512, 1 B) | Konfigurasi Cloud OTA & Device Sync |
| `1700..1760` | `TemaWarnaPanel` (`magic 0xB7` + `el[10]`) | Tema warna elemen teks/jam/jadwal & ikon bitmap (mode Bawaan/Statik/Auto RGB + `delayMs`) |

---

## 3. Arsitektur Aplikasi Android (`Android_app/`)

### 3.1 Struktur Lapisan (Unidirectional Dependency)
```
lib/pages/ & lib/widgets/     (Pure UI, Material 3 Light/Dark #FDBA21, RBAC Guards)
        │
        ▼
lib/state/                    (AuthController [RBAC + SHA-256] & JwsController)
        │
        ├──► lib/utils/       (PrayerCalculator: Kemenag RI, Kuwaiti Hijri, Jawa, Kiblat)
        ├──► lib/services/    (JwsProtocol, JwsClient [TCP:137 + HTTP:80 + Portal], PlatformBridge)
        └──► lib/models/      (Immutable Models, JSON serialization, RGB565 <-> Color)
```

### 3.2 Native Bridge (`MainActivity.kt`)
Seluruh operasi sistem Android ditangani langsung melalui `MethodChannel` (`com.albarokah.jws/platform`) dan `EventChannel` (`com.albarokah.jws/compass`) tanpa ketergantungan plugin eksternal yang rapuh:
- **WiFi Scan & Bind**: `WifiManager.startScan()`, `WifiNetworkSpecifier` + `bindProcessToNetwork` (API 29+), dan fallback `WifiManager` (API 24–28) agar trafik lokal ke `11.11.11.11` tidak dialihkan ke data seluler.
- **Discovery, GPS, OTA Picker & Kompas**: lookup `jws.local`, `LocationManager`, `ACTION_OPEN_DOCUMENT` dengan ukuran byte akurat, `Intent.ACTION_VIEW` untuk unduh `.apk`, dan `SensorManager` untuk kompas Kiblat.

---

## 4. Arsitektur Portal Web & Sync (`web_app/`)

### 4.1 Struktur Monorepo (`npm workspaces`)
- `web_app/shared/` (`@jws/shared`): kontrak protokol tunggal (`PROTOCOL_VERSION`), helper semver/kompatibilitas, dan katalog default harga JWS & modul.
- `web_app/backend/` (`@jws/backend`): Express TypeScript -> `dist/` (nol addon C++ native). Menangani autentikasi admin, upload multipart streaming + SHA-256 (`busboy`), download `.bin`/`.apk`, sinkronisasi perangkat (`/api/public/device/sync`), order kalkulator pricing, integrasi Cloudflare DNS API v4, generator template Nginx UI, serta penyajian static SPA frontend.
- `web_app/frontend/` (`@jws/frontend`): React 19 + Vite (Download & OTA Center, Kalkulator Pricing JWS + Modul, Sync Monitor, Admin Studio).
- `web_app/scripts/`: `build-deploy-bundle.mjs` (menghasilkan `deploy-bundle/` khusus hasil kompilasi tanpa source `.ts`/`.tsx`) dan `check-sync.mjs` (menjaga paritas endpoint ESP32 <-> Flutter <-> Web).

### 4.2 Alur Deployment Proxmox + PM2 + Nginx UI + Cloudflare
1. GitHub Actions menjalankan `check-sync.mjs`, `pio run`, `flutter test`/`build apk`, serta `npm run bundle`.
2. Hanya isi `web_app/deploy-bundle/` yang dikirim ke server Proxmox (`/opt/jws-portal`) dan dijalankan native oleh PM2 (`ecosystem.config.cjs`, port internal `127.0.0.1:4000`, `DATA_DIR=/opt/jws-portal-data`).
3. Nginx UI di Proxmox me-reverse-proxy domain ke `http://127.0.0.1:4000` dengan header `CF-Connecting-IP` dan `client_max_body_size 120M` di belakang proxy & SSL Cloudflare.
4. CI otomatis mempublikasikan `firmware.bin` & `app-release.apk` ke portal memakai `X-CI-Token`.
