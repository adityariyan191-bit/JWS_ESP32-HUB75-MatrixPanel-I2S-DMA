# Workflow Detail 03: Pengembangan Portal Web, Jaringan LAN, UI Responsif, & Deployment

Panduan langkah demi langkah bagi agen AI saat menyunting `web_app/` (`shared`, `backend`, `frontend`, `scripts`, `nginx`, `ecosystem.config.cjs`) maupun `.github/workflows/ci-cd.yml`.

---

## 1. Struktur Monorepo & Aturan Teknologi
- `web_app/shared/` (`@jws/shared`): tipe TypeScript kontrak bersama (`PendingJwsConfig`, `FirmwareRelease`, `AppRelease`, `SyncedDevice`), `PROTOCOL_VERSION` (`2026.11`), dan `checkCompatibility()`.
- `web_app/backend/` (`@jws/backend`): Express TypeScript murni tanpa addon C++ native:
  - `store.ts`: persistensi atomik (`DATA_DIR/db.json`) via file `.tmp` + rename. Gunakan `store.save()` untuk mutasi penting (rilis, lisensi, `pendingConfig`, akui config) dan `store.scheduleSave(2500)` + `flushPendingSave()` saat `SIGINT`/`SIGTERM` untuk telemetri rutin dan konter unduhan.
  - `app.ts` & `rute-admin.ts`: pisahkan endpoint Super Admin (`/api/admin/*`) ke `rute-admin.ts`. Pasang pembatas laju `buatPembatasLaju(25, 60_000)` (`HTTP 429`) pada `/api/auth/login` dan `/api/auth/register`.
  - Validasi aman `pendingConfig` (`/api/customer/devices/:deviceId/config`): sanitasi `pins` (tolak Flash SPI `6–11` dan pin output `34–39`), batas panel (`8..255`, `1..16`), & `pcb_config` (`1..5`).
  - `/api/public/device/sync`: kembalikan `pendingConfig` **sekaligus** objek `license` agar ESP32 cukup 1 kali handshake HTTPS per siklus.
  - Cache statis produksi: `/assets/*` memakai `maxAge: '7d', immutable: true`, sedangkan `index.html` memakai `Cache-Control: no-cache`.
- `web_app/frontend/` (`@jws/frontend`): React 19 + Vite SPA:
  - Patuhi `.agents/rules/08-reaktivitas-state-ui.md`: seluruh mutasi data memakai `try/catch/finally` + state `busy`, langsung segarkan data lokal/`manifest`, jangan memicu ulang fetch API saat opsi dropdown lokal berubah, dan tampilkan indikator muat/ulangi saat data belum tersedia.
  - Gunakan `React.lazy` + `<Suspense>` di `App.tsx` untuk tab sekunder (`PortalWorkspaceTab`, `AdminTab`, `PricingTab`, `SyncTab`).
  - Topbar (`App.tsx` + `styles.css`): susunan SaaS 3 zona (`brand` kiri, rel pill `.nav-cluster` 4 menu halaman di tengah, aksi interaktif `Masuk` / `Daftar` CTA / menu profil `.account-popover` & riwayat akun `jws_saved_accounts` di kanan) + `.mobile-drawer` responsif di `<= 1040px`.
  - Pecah panel kompleks Admin Studio ke `components/admin/` (`PanelAkses.tsx`, `PanelHarga.tsx`, `PanelDomain.tsx`, `PanelArmada.tsx`).
  - Gunakan `AuthPortalView.tsx` untuk tampilan login split-screen profesional SaaS pada `Update & OTA` dan `Admin Studio` (ikon dalam input, tombol tampilkan sandi, segmented pill toggle, pemilih **Riwayat Login Perangkat Ini** `jws_saved_accounts` + opsi simpan sesi, responsif `order: -1` pada mobile `< 960px`, dan dock unduhan APK publik).

---

## 2. Konfigurasi Host, Port, & Akses IP LAN
- **Default Server Binding (`server.ts`, `dev.mjs`, `ecosystem.config.cjs`, `.env.example`)**: wajib memakai `HOST = 0.0.0.0` (dan `PORT = 4000`), **JANGAN** mengunci `127.0.0.1` pada `dev.mjs` atau `ecosystem.config.cjs` agar portal langsung dapat diakses lewat IP LAN PC (mis. `http://192.168.100.103:4000`) oleh browser lain maupun HP Android.
- **Vite Dev Server (`frontend/vite.config.ts`)**: wajib aktifkan `server.host: true` agar port dev `5173` juga terbuka di LAN.
- Saat menjalankan di belakang **Nginx UI Proxmox**: arahkan `proxy_pass http://127.0.0.1:4000`, pertahankan `CF-Connecting-IP` dan `client_max_body_size 120M` (`web_app/nginx/jws-portal.conf.template`).

---

## 3. Aturan Desain Layar Penuh & Audit Chrome Headless CDP
Sebelum menyatakan perubahan UI web selesai, pastikan seluruh persyaratan `.agents/rules/04-responsive-ui-and-viewport.md` lolos di **4 kelas ukuran layar** (`360x800`, `768x1024`, `1366x768`, `1920x1080`) serta Mode Terang & Gelap:
1. `document.documentElement.scrollWidth <= window.innerWidth` (`0` scroll horizontal di semua tab, termasuk sub-panel Admin Studio).
2. Tinggi utama mengisi penuh viewport (`scrollHeight >= innerHeight` / `100dvh`).
3. Tidak ada tombol atau elemen interaktif bertumpuk (`getBoundingClientRect` bebas interseksi).
4. CSS topbar `.topbar-actions .menu-toggle` tetap `display: none` di atas `1040px` dan `inline-flex` pada `<= 1040px`.
5. Periksa visual tangkapan layar pada tab yang diubah (terutama desktop `1366px` & HP `360px`).

---

## 4. Gerbang Build, Uji, & Bundel Deployment
```powershell
cd web_app
npm run build
npm test
npm run check:sync
npm run bundle
```
- Wajib verifikasi isi `web_app/deploy-bundle/` hanya berisi hasil kompilasi `dist/`, `package.json`, `ecosystem.config.cjs`, dan `nginx/` (nol berkas mentah `.ts`/`.tsx`).
- Di server Proxmox tujuan: `npm install --omit=dev && pm2 startOrReload ecosystem.config.cjs --env production && pm2 save`.
