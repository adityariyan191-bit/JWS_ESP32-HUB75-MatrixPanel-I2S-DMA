# Workspace Customizations (`.agents/`)

Direktori ini berisi konfigurasi agen, aturan modular, definisi persona sub-agen, dan skills operasional untuk monorepo **JWS Al-Barokah**.

- `rules/` — Aturan domain yang melengkapi `AGENTS.md` di root.
- `agents/` — Spesifikasi peran agen/subagen spesialis per target (`esp32-embedded`, `flutter-android`, `web-devops`, `jws-orchestrator`).
- `skills/` — Runbook prosedur terstruktur (`esp32-jws-firmware`, `flutter-android-jws`, `web-portal-deploy`, `protocol-sync-guard`, `git-build-release`) yang didaftarkan melalui `skills.json`.
- Knowledge graph kode berada di `../graphify-out/` (`GRAPH_REPORT.md`, `graph.json`, `graph.html`).
