---
name: protocol-sync-guard
description: >-
  Digunakan setiap kali menambah atau mengubah endpoint HTTP API, perintah TCP port 137, field JSON, versi firmware/aplikasi, atau offset EEPROM agar ESP32, Android Flutter, dan Portal Web tetap sinkron.
---

# Keahlian Penjaga Sinkronisasi Protokol Lintas Target

## Sumber Kebenaran
- HTTP Firmware: `lib/Jws_Masjid/WebHandler.cpp`
- TCP Firmware: `lib/Jws_Masjid/Bagian_Remot_Wifi.cpp`
- Protokol & Klien Android: `Android_app/lib/services/jws_protocol.dart`, `jws_client.dart`, `lib/models/jws_models.dart`
- Kontrak Bersama Web: `web_app/shared/src/index.ts`
- Pemeriksa Sinkronisasi: `web_app/scripts/check-sync.mjs`

## Langkah Kerja
1. Perbarui handler firmware, klien Android, dan tipe/model bersama dalam satu sesi perubahan yang sama.
2. Bila menambah endpoint HTTP baru di bawah `/api/`, daftarkan endpoint tersebut pada `requiredFirmwareEndpoints` di `web_app/scripts/check-sync.mjs`.
3. Perbarui `PROTOCOL_VERSION` atau metadata kompatibilitas di `web_app/shared/src/index.ts` apabila ada perubahan protokol besar.
4. Jalankan validasi sinkronisasi:
   ```powershell
   cd web_app
   npm run check:sync
   ```
   Pastikan keluaran menampilkan `"status": "SYNC_OK"`.
