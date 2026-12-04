---
name: esp32-jws-firmware
description: >-
  Digunakan saat mengubah, mengompilasi, mem-flash, atau men-debug firmware ESP32 JWS di src/ atau lib/Jws_Masjid/, termasuk konfigurasi panel HUB75, peta EEPROM, perintah TCP:137, endpoint HTTP:80, audio DFPlayer, maupun Cloud OTA.
---

# Keahlian Firmware ESP32 JWS

## Prosedur
1. **Cari simbol terlebih dahulu** memakai `Select-String` di `src/main.cpp` dan `lib/Jws_Masjid/`. Hindari membaca penuh `WebPage.h` atau `lib/Adafruit-GFX-Library-master/Fonts/` kecuali sedang menyuntingnya.
2. **Patuhi peta EEPROM (`EEPROM.begin(2048)`)**: Verifikasi alamat baru terhadap `ARCHITECTURE.md` (`0..35` parameter, `100..789` pesan+gaya, `800..964` AP/PCB/panel, `1100` `PrmAudio`, `1200..1303` WiFi STA, `1350..1512` Cloud OTA).
3. **Aturan Perangkat Keras, Non-Blokir & Bahasa Indonesia**:
   - Gunakan pin melalui `ACTIVE_PIN.*`; selalu periksa `if (ACTIVE_PIN.RELAY != -1)` sebelum mengoperasikan pin.
   - Jaga `loop()`, `Tampilan.cpp`, dan `handleCloudTasks()` tetap non-blokir (gunakan timer `millis()`).
   - Naikkan `FIRMWARE_VERSION` & `FIRMWARE_VERSION_CODE` di `lib/Jws_Masjid/config.h` saat menyiapkan rilis OTA baru.
   - Patuhi `.agents/rules/07-bitmap-multipanel-dan-lisensi.md` saat membuat bitmap/tampilan baru (rancang PROGMEM, simpan audit PNG di `Contoh Data/tampilan/`, adaptasi `P10/P5/P4/P2` grid `1x1..6x6`) serta wajib mencabut lisensi & menaikkan `lic_epoch` ketika panel berubah.
- Tulis seluruh komentar dan catatan kode dalam Bahasa Indonesia sesuai `.agents/rules/05-bahasa-indonesia-wajib.md`.
4. **Kompilasi & Verifikasi**:
   ```powershell
   pio run
   ```
   - Pastikan `[SUCCESS]` dan pemakaian **Flash <= 90%** (partisi OTA `1.31 MB`).
   - Bila endpoint HTTP berubah, jalankan `node web_app/scripts/check-sync.mjs` dan perbarui `Android_app/`.
5. **Unggah USB & Monitor Serial** (saat perangkat terhubung):
   - Flash via USB: `pio run -t upload`
   - Monitor Serial: `pio device monitor -b 115200`
   - Keluaran biner OTA: `.pio/build/esp32doit-devkit-v1/firmware.bin`
