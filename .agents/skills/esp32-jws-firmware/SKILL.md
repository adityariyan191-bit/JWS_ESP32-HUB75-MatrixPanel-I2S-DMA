---
name: esp32-jws-firmware
description: >-
  Use when modifying, building, flashing, or debugging the ESP32 JWS firmware in src/ or lib/Jws_Masjid/, including HUB75 panel config, EEPROM map, TCP:137 commands, HTTP:80 endpoints, DFPlayer audio, or Cloud OTA.
---

# ESP32 JWS Firmware Skill

## Procedure
1. **Locate symbols first** with `Select-String` in `src/main.cpp` and `lib/Jws_Masjid/`. Do not read `WebPage.h` or `lib/Adafruit-GFX-Library-master/Fonts/` in full unless editing them.
2. **Respect EEPROM layout (`EEPROM.begin(2048)`)**: Verify new addresses against `ARCHITECTURE.md` (`0..35` params, `100..789` messages+styles, `800..964` AP/PCB/panel, `1100` `PrmAudio`, `1200..1303` STA WiFi, `1350..1512` Cloud OTA).
3. **Hardware & Non-Blocking Rules**:
   - Use `ACTIVE_PIN.*`; guard `if (ACTIVE_PIN.RELAY != -1)` before pin operations.
   - Keep `loop()`, `Tampilan.cpp`, and `handleCloudTasks()` non-blocking (use `millis()` timers).
   - Bump `FIRMWARE_VERSION` & `FIRMWARE_VERSION_CODE` in `lib/Jws_Masjid/config.h` when preparing an OTA release.
4. **Build & Verify**:
   ```powershell
   pio run
   ```
   - Confirm `[SUCCESS]` and **Flash <= 90%** (`1.31 MB` OTA partition).
   - If HTTP endpoints changed, run `node web_app/scripts/check-sync.mjs` and update `Android_app/`.
5. **Flash / Monitor** (when hardware connected):
   - USB flash: `pio run -t upload`
   - Serial monitor: `pio device monitor -b 115200`
   - OTA binary output: `.pio/build/esp32doit-devkit-v1/firmware.bin`
