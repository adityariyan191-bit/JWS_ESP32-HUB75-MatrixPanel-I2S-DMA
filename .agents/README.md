# Kustomisasi Ruang Kerja (`.agents/`)

Direktori ini berisi konfigurasi agen, aturan modular, definisi persona sub-agen, dan keahlian (*skill*) operasional untuk monorepo **JWS Al-JANNAH**.

- `rules/` — Aturan domain yang melengkapi `AGENTS.md` di root (termasuk kewajiban Bahasa Indonesia, responsivitas lintas layar, modularisasi, Graphify, dan gerbang build/Git).
- `agents/` — Spesifikasi peran agen/sub-agen spesialis per target (`esp32-embedded`, `flutter-android`, `web-devops`, `jws-orchestrator`).
- `skills/` — Panduan kerja terstruktur (`esp32-jws-firmware`, `flutter-android-jws`, `web-portal-deploy`, `protocol-sync-guard`, `responsive-ui-audit`, `git-build-release`) yang didaftarkan melalui `skills.json`.
- Peta graf pengetahuan kode berada di `../graphify-out/` (`GRAPH_REPORT.md`, `graph.json`, `graph.html`).
