# Kustomisasi Ruang Kerja (`.agents/`)

Direktori ini berisi konfigurasi agen, aturan modular, definisi persona sub-agen, dan keahlian (*skill*) operasional untuk monorepo **JWS Al-JANNAH**.

- `rules/` — Aturan domain yang melengkapi `AGENTS.md` di root (termasuk kewajiban Bahasa Indonesia, pengikatan workflow spesifik `06-ikuti-workflow-spesifik.md`, pembuatan bitmap multi-panel `1x1..6x6` & lisensi panel `07-bitmap-multipanel-dan-lisensi.md`, responsivitas lintas layar, modularisasi, Graphify, dan gerbang build/Git).
- `workflows/` — Panduan operasional langkah demi langkah (`01-workflow-firmware-esp32.md` s.d. `05-workflow-kualitas-bahasa-dan-git.md`) untuk ESP32, Android Flutter, Portal Web & DevOps, Rilis OTA & Sinkronisasi Kontrak, serta Kualitas/Bahasa/Git.
- `agents/` — Spesifikasi peran agen/sub-agen spesialis per target (`esp32-embedded`, `flutter-android`, `web-devops`, `jws-orchestrator`).
- `skills/` — Panduan kerja terstruktur (`esp32-jws-firmware`, `flutter-android-jws`, `web-portal-deploy`, `protocol-sync-guard`, `responsive-ui-audit`, `git-build-release`) yang didaftarkan melalui `skills.json`.
- Peta graf pengetahuan kode berada di `../graphify-out/` (`GRAPH_REPORT.md`, `graph.json`, `graph.html`).
