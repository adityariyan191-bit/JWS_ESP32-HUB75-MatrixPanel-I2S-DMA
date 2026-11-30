---
name: protocol-sync-guard
description: >-
  Use whenever adding or changing HTTP API endpoints, TCP port 137 commands, JSON fields, firmware/app versions, or EEPROM offsets to ensure ESP32, Flutter Android, and Web Portal stay synchronized.
---

# Cross-Target Protocol Sync Guard Skill

## Sources of Truth
- Firmware HTTP: `lib/Jws_Masjid/WebHandler.cpp`
- Firmware TCP: `lib/Jws_Masjid/Bagian_Remot_Wifi.cpp`
- Android Protocol & Client: `Android_app/lib/services/jws_protocol.dart`, `jws_client.dart`, `lib/models/jws_models.dart`
- Web Shared Contract: `web_app/shared/src/index.ts`
- Sync Checker: `web_app/scripts/check-sync.mjs`

## Steps
1. Update the firmware handler and Android client/model in the same change set.
2. If adding a new HTTP endpoint under `/api/`, add it to `requiredFirmwareEndpoints` in `web_app/scripts/check-sync.mjs`.
3. Update `PROTOCOL_VERSION` or compatibility metadata in `web_app/shared/src/index.ts` when breaking changes occur.
4. Run validation:
   ```powershell
   cd web_app
   npm run check:sync
   ```
   Confirm output `"status": "SYNC_OK"`.
