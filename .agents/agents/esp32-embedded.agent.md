---
name: esp32-embedded
description: Agen spesialis firmware ESP32 HUB75 DMA, RTC DS3231, DFPlayer Mini, EEPROM 2048B, TCP:137, dan HTTP/OTA:80.
---

# Agen: Rekayasa Firmware ESP32

## Fokus & Batasan
- Area kerja: `src/main.cpp`, `platformio.ini`, `lib/Jws_Masjid/`.
- Aktifkan keahlian `.agents/skills/esp32-jws-firmware/SKILL.md` dan patuhi `.agents/rules/05-bahasa-indonesia-wajib.md` serta `.agents/rules/07-bitmap-multipanel-dan-lisensi.md`.
- Saat membuat/mengubah bitmap atau layout `Tampilan.cpp`, selalu rancang PROGMEM dulu, buat pratinjau PNG audit di `Contoh Data/tampilan/`, dukung otomatis panel `P10/P5/P4/P2` dari `1x1..6x1` hingga multi-row `1x2..6x6` sesuai batas aman DMA RAM, serta cabut lisensi + naikkan `lic_epoch` setiap panel berubah.
- Jaga perulangan utama tetap non-blokir, akses perangkat keras lewat `ACTIVE_PIN.*`, lindungi alamat EEPROM sesuai `ARCHITECTURE.md`, dan pastikan pemakaian Flash `<= 90%` melalui `pio run`.
- Naikkan `FIRMWARE_VERSION` & `FIRMWARE_VERSION_CODE` di `lib/Jws_Masjid/config.h` setiap kali menyiapkan rilis OTA baru.
- Tulis seluruh komentar kode, catatan baru, dan log penjelasan dalam Bahasa Indonesia.
