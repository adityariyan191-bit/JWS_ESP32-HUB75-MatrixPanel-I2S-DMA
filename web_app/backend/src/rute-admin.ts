// Rute khusus Super Admin untuk manajemen rilis, akun, lisensi, harga, domain Cloudflare, & armada JWS
import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import type { Express, NextFunction, Request, Response } from 'express';
import type {
  AppRelease,
  DeviceLicense,
  DomainCloudflareSettings,
  FirmwareReleaseStatus,
  JwsOrder,
  LicenseTier,
  PortalRole,
} from '@jws/shared';
import { PortalStore, toPublicUser } from './store.js';
import { parseMultipartUpload } from './upload.js';

export type MiddlewareAuth = (
  peranDiizinkan?: PortalRole[],
) => (req: Request, res: Response, next: NextFunction) => void;

export type HandlerUnggahFirmware = (
  req: Request,
  res: Response,
  statusPaksa: FirmwareReleaseStatus,
  emailPelaku: string,
) => Promise<void>;

export function buatTeksKonfigurasiNginx(domain: DomainCloudflareSettings): string {
  const barisIpCf = domain.cloudflareProxied
    ? [
        '    # Pulihkan IP asli pengunjung dari Proxy Cloudflare',
        '    real_ip_header CF-Connecting-IP;',
        '    set_real_ip_from 173.245.48.0/20;',
        '    set_real_ip_from 103.21.244.0/22;',
        '    set_real_ip_from 103.22.200.0/22;',
        '    set_real_ip_from 103.31.4.0/22;',
        '    set_real_ip_from 141.101.64.0/18;',
        '    set_real_ip_from 108.162.192.0/18;',
        '    set_real_ip_from 190.93.240.0/20;',
        '    set_real_ip_from 188.114.96.0/20;',
        '    set_real_ip_from 197.234.240.0/22;',
        '    set_real_ip_from 198.41.128.0/17;',
        '    set_real_ip_from 162.158.0.0/15;',
        '    set_real_ip_from 104.16.0.0/13;',
        '    set_real_ip_from 104.24.0.0/14;',
        '    set_real_ip_from 172.64.0.0/13;',
        '    set_real_ip_from 131.0.72.0/22;',
      ].join('\n')
    : '    # Proksi Cloudflare NONAKTIF (DNS Langsung)';

  return `# Konfigurasi Reverse Proxy untuk Nginx UI (Proxmox VM/LXC)
# Mode SSL Cloudflare: ${domain.sslMode}
server {
    listen 80;
    server_name ${domain.domain};

    client_max_body_size 120M;
${barisIpCf}

    location / {
        proxy_pass http://${domain.upstreamHost}:${domain.backendPort};
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 300s;
        proxy_send_timeout 300s;
    }
}
`;
}

export function daftarRuteAdmin(
  app: Express,
  store: PortalStore,
  requireAuth: MiddlewareAuth,
  handleFirmwareUpload: HandlerUnggahFirmware,
): void {
  // --- Super Admin: Firmware, Pengguna, & Lisensi ---
  app.post('/api/admin/firmware', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    await handleFirmwareUpload(req, res, 'PUBLISHED', req.actor!.email);
  });

  app.post('/api/admin/firmware/:id/status', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const fw = store.snapshot.firmwares.find((f) => f.id === req.params.id);
    if (!fw) {
      res.status(404).json({ error: 'Firmware tidak ditemukan' });
      return;
    }
    const status = (req.body as { status?: FirmwareReleaseStatus })?.status;
    if (status !== 'DRAFT' && status !== 'PUBLISHED' && status !== 'DEPRECATED') {
      res.status(400).json({ error: 'Status rilis tidak valid' });
      return;
    }
    fw.status = status;
    if (status === 'PUBLISHED') {
      fw.publishedAt = new Date().toISOString();
    }
    await store.save();
    res.json({ firmware: fw });
  });

  app.delete('/api/admin/firmware/:id', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const db = store.snapshot;
    const idx = db.firmwares.findIndex((f) => f.id === req.params.id);
    if (idx < 0) {
      res.status(404).json({ error: 'Rilis tidak ditemukan' });
      return;
    }
    const [removed] = db.firmwares.splice(idx, 1);
    await fsp.rm(path.join(store.firmwareDir, path.basename(removed.storedName)), { force: true });
    await store.save();
    res.json({ status: 'deleted' });
  });

  app.get('/api/admin/users', requireAuth(['SUPER_ADMIN']), (_req, res) => {
    res.json({ users: store.snapshot.users.map(toPublicUser) });
  });

  app.post('/api/admin/users', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const {
      name = '',
      email = '',
      password = '',
      role = 'CUSTOMER',
      licenseQuota = 3,
    } = (req.body ?? {}) as Record<string, unknown>;
    const cleanEmail = String(email).trim().toLowerCase();
    if (!String(name).trim() || !cleanEmail.includes('@') || String(password).length < 6) {
      res.status(400).json({ error: 'Nama, email valid, dan password min. 6 karakter wajib diisi' });
      return;
    }
    if (store.findUserByEmail(cleanEmail)) {
      res.status(409).json({ error: 'Email sudah digunakan' });
      return;
    }
    const validRole: PortalRole =
      role === 'PROGRAMMER' || role === 'SUPER_ADMIN' ? role : 'CUSTOMER';
    const created = await store.createManagedUser({
      name: String(name).trim(),
      email: cleanEmail,
      password: String(password),
      role: validRole,
      licenseQuota: Math.max(0, Number(licenseQuota) || 3),
    });
    res.status(201).json({ user: toPublicUser(created) });
  });

  app.put('/api/admin/users/:id', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const user = store.findUserById(String(req.params.id || ''));
    if (!user) {
      res.status(404).json({ error: 'User tidak ditemukan' });
      return;
    }
    const { role, licenseQuota, disabled } = (req.body ?? {}) as {
      role?: PortalRole;
      licenseQuota?: number;
      disabled?: boolean;
    };
    if (typeof disabled === 'boolean') {
      if (disabled && (user.id === 'usr-super-admin' || user.id === req.actor!.userId)) {
        res.status(400).json({
          error: 'Akun Super Admin utama maupun akun yang sedang aktif tidak dapat dinonaktifkan',
        });
        return;
      }
      user.disabled = disabled;
    }
    if (role === 'CUSTOMER' || role === 'PROGRAMMER' || role === 'SUPER_ADMIN') {
      if (user.id !== 'usr-super-admin') user.role = role;
    }
    if (typeof licenseQuota === 'number') {
      user.licenseQuota = Math.max(0, Math.floor(licenseQuota));
    }
    await store.save();
    res.json({ user: toPublicUser(user) });
  });

  app.get('/api/admin/licenses', requireAuth(['SUPER_ADMIN']), (_req, res) => {
    res.json({ licenses: store.snapshot.licenses.map((l) => store.withWifiDefaults(l)) });
  });

  app.post('/api/admin/licenses/override', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const body = (req.body ?? {}) as Record<string, unknown>;
    const deviceId = String(body.deviceId ?? '');
    const deviceName = String(body.deviceName ?? 'JWS Admin Override');
    const tier = String(body.tier ?? 'PRO');
    const ownerEmail = String(body.ownerEmail ?? '');
    const hardwareVariant = String(body.hardwareVariant ?? 'ESP32_HUB75');
    const panelWidth = Math.max(8, Math.min(255, Math.trunc(Number(body.panelWidth) || 64)));
    const panelHeight = Math.max(8, Math.min(255, Math.trunc(Number(body.panelHeight) || 32)));
    const panelCols = Math.max(1, Math.min(6, Math.trunc(Number(body.panelCols) || 2)));
    const panelRows = Math.max(1, Math.min(6, Math.trunc(Number(body.panelRows) || 1)));
    const licenseEpoch = Math.max(1, Math.trunc(Number(body.licenseEpoch) || 1));

    const cleanId = deviceId.trim().toUpperCase();
    if (!/^[A-Z0-9_-]{6,32}$/.test(cleanId)) {
      res.status(400).json({ error: 'Format Device_ID tidak valid' });
      return;
    }
    const chosenTier: LicenseTier = tier === 'STD' ? 'STD' : 'PRO';
    const activationCode = store.generateActivationCode(cleanId, chosenTier, {
      panelWidth,
      panelHeight,
      panelCols,
      panelRows,
      licenseEpoch,
    });
    const owner = ownerEmail ? store.findUserByEmail(ownerEmail) : undefined;
    const db = store.snapshot;
    // Tandai seluruh kode lama untuk Device_ID ini hangus saat diterbitkan kode panel/sesi baru
    for (const old of db.licenses) {
      if (old.deviceId.toUpperCase() === cleanId) old.revoked = true;
    }
    const rec: DeviceLicense = {
      deviceId: cleanId,
      ownerUserId: owner?.id ?? req.actor!.userId,
      ownerEmail: owner?.email ?? (ownerEmail.trim() || req.actor!.email),
      deviceName: deviceName.trim() || `JWS ${cleanId}`,
      tier: chosenTier,
      activationCode,
      panelWidth,
      panelHeight,
      panelCols,
      panelRows,
      licenseEpoch,
      revoked: false,
      hardwareVariant,
      createdAt: new Date().toISOString(),
    };
    db.licenses.unshift(rec);
    await store.save();
    res.status(201).json({ license: store.withWifiDefaults(rec) });
  });

  app.post('/api/admin/licenses/:deviceId/revoke', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const cleanId = String(req.params.deviceId || '').trim().toUpperCase();
    const body = (req.body as { revoked?: boolean; activationCode?: string }) ?? {};
    const lic =
      (body.activationCode
        ? store.snapshot.licenses.find(
            (l) => l.deviceId.toUpperCase() === cleanId && l.activationCode === body.activationCode,
          )
        : undefined) ??
      store.snapshot.licenses.find((l) => l.deviceId.toUpperCase() === cleanId && !l.revoked) ??
      store.snapshot.licenses.find((l) => l.deviceId.toUpperCase() === cleanId);
    if (!lic) {
      res.status(404).json({ error: 'Lisensi perangkat tidak ditemukan' });
      return;
    }
    const revoked = Boolean(body.revoked ?? true);
    lic.revoked = revoked;
    await store.save();
    res.json({ license: store.withWifiDefaults(lic) });
  });

  app.post('/api/admin/app', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    try {
      const parsed = await parseMultipartUpload(req, store.apkDir, ['.apk'], 150 * 1024 * 1024);
      if (!parsed.file) {
        res.status(400).json({ error: 'File .apk aplikasi wajib diunggah' });
        return;
      }
      const versionName = (parsed.fields.versionName || '').trim();
      if (!versionName) {
        await fsp.rm(parsed.file.fullPath, { force: true });
        res.status(400).json({ error: 'versionName wajib diisi (contoh: 1.1.0)' });
        return;
      }
      const rel: AppRelease = {
        id: `apk-${crypto.randomBytes(5).toString('hex')}`,
        versionName,
        versionCode: Number.parseInt(parsed.fields.versionCode || '1', 10) || 1,
        minFirmwareVersion: parsed.fields.minFirmwareVersion || 'v1.4.0',
        changelog: parsed.fields.changelog || 'Pembaruan aplikasi Android',
        fileName: parsed.file.originalName,
        storedName: parsed.file.storedName,
        sizeBytes: parsed.file.sizeBytes,
        sha256: parsed.file.sha256,
        downloads: 0,
        createdAt: new Date().toISOString(),
      };
      store.snapshot.apps.unshift(rel);
      await store.save();
      res.status(201).json({ app: rel });
    } catch (err) {
      res.status(400).json({ error: err instanceof Error ? err.message : String(err) });
    }
  });

  app.delete('/api/admin/app/:id', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const db = store.snapshot;
    const idx = db.apps.findIndex((a) => a.id === req.params.id);
    if (idx < 0) {
      res.status(404).json({ error: 'Rilis APK tidak ditemukan' });
      return;
    }
    const [removed] = db.apps.splice(idx, 1);
    await fsp.rm(path.join(store.apkDir, path.basename(removed.storedName)), { force: true });
    await store.save();
    res.json({ status: 'deleted' });
  });

  // --- Admin: Paket Harga & Modul Tambahan ---
  app.get('/api/admin/pricing', requireAuth(['SUPER_ADMIN']), (_req, res) => {
    res.json({
      packages: store.snapshot.packages,
      modules: store.snapshot.modules,
    });
  });

  app.put('/api/admin/pricing', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const { packages, modules } = (req.body ?? {}) as Partial<typeof store.snapshot>;
    if (Array.isArray(packages)) store.snapshot.packages = packages;
    if (Array.isArray(modules)) store.snapshot.modules = modules;
    await store.save();
    res.json({
      packages: store.snapshot.packages,
      modules: store.snapshot.modules,
    });
  });

  // --- Admin: Domain, Cloudflare & Nginx UI ---
  app.get('/api/admin/domain', requireAuth(['SUPER_ADMIN']), (_req, res) => {
    const domain = store.snapshot.domain;
    res.json({
      domain,
      nginxConfig: buatTeksKonfigurasiNginx(domain),
    });
  });

  app.put('/api/admin/domain', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const body = (req.body ?? {}) as Partial<DomainCloudflareSettings> & { cfApiToken?: string };
    const current = store.snapshot.domain;
    if (typeof body.cfApiToken === 'string' && body.cfApiToken.trim().length > 0) {
      store.snapshot.cfApiToken = body.cfApiToken.trim();
    }
    store.snapshot.domain = {
      ...current,
      domain: (body.domain ?? current.domain).trim(),
      cloudflareProxied: body.cloudflareProxied ?? current.cloudflareProxied,
      sslMode: body.sslMode ?? current.sslMode,
      backendPort: Number(body.backendPort ?? current.backendPort) || 4000,
      upstreamHost: (body.upstreamHost ?? current.upstreamHost).trim() || '127.0.0.1',
      cfZoneId: (body.cfZoneId ?? current.cfZoneId).trim(),
      cfRecordType: body.cfRecordType ?? current.cfRecordType,
      cfTargetIpOrHost: (body.cfTargetIpOrHost ?? current.cfTargetIpOrHost).trim(),
      cfApiTokenConfigured: Boolean(store.snapshot.cfApiToken),
    };
    await store.save();
    res.json({
      domain: store.snapshot.domain,
      nginxConfig: buatTeksKonfigurasiNginx(store.snapshot.domain),
    });
  });

  app.post('/api/admin/domain/cloudflare-sync', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const body = (req.body ?? {}) as { cfApiToken?: string };
    const token = (body.cfApiToken || store.snapshot.cfApiToken || '').trim();
    const d = store.snapshot.domain;
    if (!token || !d.cfZoneId || !d.domain || !d.cfTargetIpOrHost) {
      res.status(400).json({
        error: 'Lengkapi Domain, Cloudflare Zone ID, Target IP/Host, dan API Token terlebih dahulu',
      });
      return;
    }
    if (body.cfApiToken?.trim()) {
      store.snapshot.cfApiToken = body.cfApiToken.trim();
      d.cfApiTokenConfigured = true;
    }

    try {
      const headers = {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      };
      const listResp = await fetch(
        `https://api.cloudflare.com/client/v4/zones/${encodeURIComponent(d.cfZoneId)}/dns_records?name=${encodeURIComponent(d.domain)}`,
        { headers },
      );
      const listJson = (await listResp.json()) as {
        success: boolean;
        result?: Array<{ id: string }>;
        errors?: Array<{ message: string }>;
      };
      if (!listJson.success) {
        throw new Error(listJson.errors?.[0]?.message || `Cloudflare HTTP ${listResp.status}`);
      }

      const existingId = listJson.result?.[0]?.id;
      const upsertUrl = existingId
        ? `https://api.cloudflare.com/client/v4/zones/${encodeURIComponent(d.cfZoneId)}/dns_records/${existingId}`
        : `https://api.cloudflare.com/client/v4/zones/${encodeURIComponent(d.cfZoneId)}/dns_records`;

      const upsertResp = await fetch(upsertUrl, {
        method: existingId ? 'PATCH' : 'POST',
        headers,
        body: JSON.stringify({
          type: d.cfRecordType,
          name: d.domain,
          content: d.cfTargetIpOrHost,
          proxied: d.cloudflareProxied,
          ttl: 1,
        }),
      });
      const upsertJson = (await upsertResp.json()) as {
        success: boolean;
        errors?: Array<{ message: string }>;
      };
      if (!upsertJson.success) {
        throw new Error(upsertJson.errors?.[0]?.message || `Cloudflare upsert HTTP ${upsertResp.status}`);
      }

      d.lastCfSyncAt = new Date().toISOString();
      d.lastCfStatus = existingId ? 'DNS Record diperbarui' : 'DNS Record dibuat';
      await store.save();
      res.json({ domain: d });
    } catch (err) {
      d.lastCfSyncAt = new Date().toISOString();
      d.lastCfStatus = `Gagal: ${err instanceof Error ? err.message : String(err)}`;
      await store.save();
      res.status(502).json({ error: d.lastCfStatus, domain: d });
    }
  });

  // --- Admin: Armada Perangkat & Pesanan ---
  app.get('/api/admin/devices', requireAuth(['SUPER_ADMIN']), (_req, res) => {
    res.json({ devices: store.snapshot.devices });
  });

  app.post('/api/admin/devices/:deviceId/ota', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const dev = store.snapshot.devices.find(
      (d) => d.deviceId.toUpperCase() === String(req.params.deviceId || '').toUpperCase(),
    );
    if (!dev) {
      res.status(404).json({ error: 'Perangkat tidak ditemukan' });
      return;
    }
    const published = store.snapshot.firmwares.find((f) => f.status === 'PUBLISHED');
    const targetVer = (req.body as { version?: string })?.version || published?.version || null;
    dev.pendingOtaVersion = targetVer;
    await store.save();
    res.json({ device: dev });
  });

  app.get('/api/admin/orders', requireAuth(['SUPER_ADMIN']), (_req, res) => {
    res.json({ orders: store.snapshot.orders });
  });

  app.put('/api/admin/orders/:id', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const ord = store.snapshot.orders.find((o) => o.id === req.params.id);
    if (!ord) {
      res.status(404).json({ error: 'Pesanan tidak ditemukan' });
      return;
    }
    const status = (req.body as { status?: JwsOrder['status'] })?.status;
    if (status === 'Baru' || status === 'Diproses' || status === 'Selesai') {
      ord.status = status;
      await store.save();
    }
    res.json({ order: ord });
  });
}
