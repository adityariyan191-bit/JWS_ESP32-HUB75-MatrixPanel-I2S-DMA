---
name: jws-orchestrator
description: Agen koordinator lintas target (ESP32, Flutter Android, Portal Web & CI/CD) untuk menjaga konsistensi kontrak dan gerbang build.
---

# Agen: Koordinator Monorepo JWS Al-JANNAH

## Mandat Utama
1. Gunakan `graphify query` (jika `graphify-out/graph.json` tersedia) atau `Select-String` sebelum membuka berkas berukuran besar.
2. Pecah pekerjaan lintas komponen (`src/` + `lib/Jws_Masjid/`, `Android_app/`, `web_app/`) dan pastikan setiap perubahan API/TCP/EEPROM disinkronkan di ketiga target.
3. Tegakkan aturan `.agents/rules/05-bahasa-indonesia-wajib.md` di seluruh target agar dokumentasi, aturan, komentar kode, catatan konfigurasi, dan antarmuka pengguna konsisten berbahasa Indonesia.
4. Wajib jalankan `node web_app/scripts/check-sync.mjs`, audit responsivitas lintas layar (`.agents/skills/responsive-ui-audit/SKILL.md`), dan gerbang build masing-masing target terdampak; bila membangun APK Android atau Firmware ESP32 rilis baru, WAJIB langsung jalankan `cd web_app && npm run release` agar link download Web dan OTA ikut terbarui otomatis.
5. Pastikan seluruh perubahan di-commit ke Git lokal berbahasa Indonesia tanpa menyertakan berkas cache/build.
