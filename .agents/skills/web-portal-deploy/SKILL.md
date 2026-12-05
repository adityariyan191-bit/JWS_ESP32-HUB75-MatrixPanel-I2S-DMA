---
name: web-portal-deploy
description: >-
  Digunakan saat menyunting, menguji, atau memaketkan monorepo web_app/ (shared, backend, frontend), mengatur PM2 ecosystem.config.cjs, templat Nginx UI Proxmox, sinkronisasi DNS Cloudflare, atau deployment GitHub Actions.
---

# Keahlian Monorepo Portal Web & Deployment

## Prosedur
1. **Workspace Monorepo** (`web_app/`):
   - `shared/` (`@jws/shared`): versi protokol, pemeriksa kompatibilitas semver, katalog paket default.
   - `backend/` (`@jws/backend`): TypeScript murni -> `dist/`, tanpa addon C++ native, penyimpanan JSON atomik (`DATA_DIR/db.json`) + `uploads/`.
   - `frontend/` (`@jws/frontend`): aplikasi React + Vite SPA yang disajikan statis oleh backend pada mode produksi.
2. **Gerbang Build, Uji & Bundel**:
   ```powershell
   cd web_app
   npm run build
   npm test
   npm run check:sync
   npm run bundle
   ```
3. **Audit UI Layar Penuh & Reaktivitas State**:
   - Wajib terapkan `.agents/rules/04-responsive-ui-and-viewport.md`, `.agents/rules/08-reaktivitas-state-ui.md` (refresh state usai mutasi, hindari refetch saat opsi lokal berubah, loading/retry eksplisit), serta `.agents/skills/responsive-ui-audit/SKILL.md`.
   - Uji di peramban headless untuk ukuran HP (`360x800`), Tablet (`768x1024`), Laptop (`1366x768`), dan Desktop (`1920x1080`): nol scroll horizontal, tinggi penuh `100dvh`, dan nol elemen bertumpuk.
4. **Verifikasi Bundel Build-Only**:
   - Periksa `web_app/deploy-bundle/` — wajib hanya berisi berkas hasil kompilasi `dist/` JS/CSS/HTML, `package.json`, `ecosystem.config.cjs`, serta `nginx/` (dilarang menyertakan sumber mentah `.ts`/`.tsx`).
5. **PM2 Native Proxmox & Nginx UI**:
   - Pada VM/LXC Proxmox: `cd /opt/jws-portal && npm install --omit=dev && pm2 startOrReload ecosystem.config.cjs --env production && pm2 save`.
   - Pada Nginx UI: terapkan templat `web_app/nginx/jws-portal.conf.template` (`client_max_body_size 120M`, `CF-Connecting-IP` Cloudflare, proxy ke `127.0.0.1:4000`).
