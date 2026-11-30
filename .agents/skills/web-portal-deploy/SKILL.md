---
name: web-portal-deploy
description: >-
  Use when editing, testing, or bundling the web_app/ monorepo (shared, backend, frontend), configuring PM2 ecosystem.config.cjs, Proxmox Nginx UI templates, Cloudflare DNS sync, or GitHub Actions deployment.
---

# Web Portal Monorepo & Deployment Skill

## Procedure
1. **Monorepo Workspaces** (`web_app/`):
   - `shared/` (`@jws/shared`): protocol version, semver compatibility, catalog defaults.
   - `backend/` (`@jws/backend`): pure TypeScript -> `dist/`, zero native C++ addons, atomic JSON store (`DATA_DIR/db.json`) + `uploads/`.
   - `frontend/` (`@jws/frontend`): React + Vite SPA served statically by backend in production.
2. **Build, Test & Bundle Gate**:
   ```powershell
   cd web_app
   npm run build
   npm test
   npm run check:sync
   npm run bundle
   ```
3. **Responsive Full-Screen UI Audit**:
   - Wajib terapkan `.agents/rules/04-responsive-ui-and-viewport.md` dan `.agents/skills/responsive-ui-audit/SKILL.md`.
   - Uji di browser headless untuk viewport HP (`360x800`), Tablet (`768x1024`), Laptop (`1366x768`), dan Desktop (`1920x1080`): nol horizontal overflow, shell penuh `100dvh`, dan nol elemen bertumpuk.
4. **Verify Build-Only Bundle**:
   - Inspect `web_app/deploy-bundle/` — must contain only compiled `dist/` JS/CSS/HTML, `package.json`, `ecosystem.config.cjs`, and `nginx/` (never raw `.ts`/`.tsx` source).
5. **Proxmox Native PM2 & Nginx UI**:
   - On Proxmox VM/LXC: `cd /opt/jws-portal && npm install --omit=dev && pm2 startOrReload ecosystem.config.cjs --env production && pm2 save`.
   - In Nginx UI: apply `web_app/nginx/jws-portal.conf.template` (`client_max_body_size 120M`, Cloudflare `CF-Connecting-IP`, proxy to `127.0.0.1:4000`).
