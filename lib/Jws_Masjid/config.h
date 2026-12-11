#pragma once
#include <Arduino.h>

#ifndef FIRMWARE_VERSION
#define FIRMWARE_VERSION "v1.7.54"
#endif

#ifndef FIRMWARE_VERSION_CODE
#define FIRMWARE_VERSION_CODE 224
#endif

// PCB bawaan firmware sementara: 1 = PCB Merah (PCB_A: E=13, BUZZ=12, SDA=32, SCL=33, RXD2=35, TXD2=23, Relay=BUSY DFPlayer)
#ifndef DEFAULT_PCB
#define DEFAULT_PCB 1
#endif

#define HARDWARE_VARIANT "ESP32_HUB75"
#define PROTOCOL_VERSION_STR "2026.11"

// GPIO 34 adalah pin input-only non-strapping yang aman pada seluruh layout PCB_A..D
// (GPIO 25, 26, 32, 33 sudah terpakai HUB75 LAT/OE dan I2C RTC pada PCB_A/B/D).
// Catatan hardware: GPIO 34–39 tidak memiliki internal pull-up; gunakan pull-up 10k ke 3.3V
// bila memakai saklar SPST ke GND (HIGH = Mode AP, LOW = Mode STA).
#define MODE_SWITCH_PIN 34
#define SWITCH_BOOT_DEBOUNCE_MS 100
#define SWITCH_RUNTIME_DEBOUNCE_MS 150
#define STA_CONNECT_TIMEOUT_MS 20000UL
#define STA_SYNC_INTERVAL_MS 60000UL
#define STA_UNLICENSED_POLL_MS 15000UL

#define JWS_CONFIG_PATH "/jws_config.json"
#define JWS_CONFIG_TMP_PATH "/jws_config.tmp"

#ifndef DEFAULT_MASJID_NAME
#define DEFAULT_MASJID_NAME "MASJID AL-JANNAH"
#endif
#define DEFAULT_AP_SSID "AL_JANNAH_JWS" // Fallback warisan bila SSID default belum dibentuk
#define DEFAULT_AP_PW "123456789"
#define DEFAULT_CLOUD_URL "https://jws.aljannah.my.id"

enum JwsRunMode : uint8_t {
  JWS_MODE_AP = 0,
  JWS_MODE_STA = 1,
};
