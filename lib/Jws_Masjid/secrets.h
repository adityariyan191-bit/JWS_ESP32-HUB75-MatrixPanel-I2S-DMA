#pragma once
#include <stdint.h>

// Opsional: muat secret produksi lokal (di-ignore Git) sebelum fallback dev
#if __has_include("secrets.local.h")
#include "secrets.local.h"
#endif

// Kunci publik ECDSA P-256 (secp256r1, 65 byte uncompressed 0x04||X||Y) untuk memverifikasi:
// 1. Kode aktivasi lisensi resmi (JWS1.<P|S>.<sig>)
// 2. Tanda tangan kapsul OTA terenkripsi (JWSPKG02)
// Kunci privat pasangan HANYA disimpan di server resmi Portal Web — mustahil membuat keygen dari firmware/APK.
static const uint8_t kJwsAuthPubKey[65] = {
    0x04, 0x87, 0x8C, 0xE7, 0x17, 0x8D, 0x18, 0xF9, 0x74, 0x75, 0xF0, 0xE8, 0xAE,
    0x66, 0x58, 0xE3, 0xBE, 0x04, 0x38, 0xA2, 0x27, 0xD2, 0xC0, 0x19, 0xE8, 0x35,
    0xBB, 0x2A, 0x99, 0xC1, 0x26, 0x90, 0xAE, 0x2B, 0xEC, 0xA2, 0x07, 0x02, 0x8F,
    0x12, 0xEB, 0x8B, 0xE6, 0x55, 0x18, 0x49, 0x83, 0xD2, 0x68, 0xC5, 0x77, 0x01,
    0xF5, 0x41, 0x49, 0x69, 0x2D, 0xD0, 0xB6, 0x86, 0x5A, 0x49, 0x74, 0x6B, 0xE0,
};

// Kunci enkripsi payload kapsul OTA JWSPKG02 (TIDAK PERNAH ditanam di APK Android).
// Pada build produksi, override lewat secrets.local.h atau build_flags (-DJWS_OTA_SECRET=\"...\").
#ifndef JWS_OTA_SECRET
#define JWS_OTA_SECRET "JWS-DEV-OTA-ENC-KEY-GANTI-DI-PRODUKSI"
#endif

// Kunci pembuktian perangkat ESP32 ke endpoint Cloud STA (/api/device/status & /api/firmware/check).
#ifndef JWS_DEVICE_SYNC_KEY
#define JWS_DEVICE_SYNC_KEY "JWS-DEV-SYNC-KEY-GANTI-DI-PRODUKSI"
#endif

// Kunci terpisah khusus penurunan sandi WiFi AP bawaan pabrik sebelum pengguna mengganti sandi WiFi.
#ifndef JWS_WIFI_AP_SECRET
#define JWS_WIFI_AP_SECRET "JWS-ALJANNAH-WIFI-AP-PROV-2026"
#endif
