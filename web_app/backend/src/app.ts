import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import cors from 'cors';
import express, { NextFunction, Request, Response } from 'express';
import {
  AppRelease,
  DomainCloudflareSettings,
  FirmwareRelease,
  JwsOrder,
  PROTOCOL_VERSION,
  SyncedDevice,
  checkCompatibility,
} from '@jws/shared';
import { PortalStore } from './store.js';
import { parseMultipartUpload } from './upload.js';

export function buildNginxConfigText(domain: DomainCloudflareSettings): string {
  const cfRealIpLines = domain.cloudflareProxied
    ? [
        '    # Cloudflare real client IP restoration',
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
    : '    # Cloudflare Proxy OFF (Direct DNS)';

  return `# Konfigurasi Reverse Proxy untuk Nginx UI (Proxmox VM/LXC)
# SSL Cloudflare mode: ${domain.sslMode}
server {
    listen 80;
    server_name ${domain.domain};

    client_max_body_size 120M;
${cfRealIpLines}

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

export function createApp(store: PortalStore, frontendDistDir?: string) {
  const app = express();
  app.set('trust proxy', true);
  app.use(cors());
  app.use(express.json({ limit: '4mb' }));

  const requireAuth = (req: Request, res: Response, next: NextFunction) => {
    const ciToken = req.header('X-CI-Token');
    const configuredCi = process.env.CI_PUBLISH_TOKEN;
    if (configuredCi && ciToken && ciToken === configuredCi) {
      return next();
    }
    const authHeader = req.header('Authorization') || '';
    const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
    if (!token || !store.verifyToken(token)) {
      res.status(401).json({ error: 'Autentikasi admin diperlukan' });
      return;
    }
    next();
  };

  // --- Health & Public Manifest ---
  app.get('/api/health', (_req, res) => {
    const db = store.snapshot;
    res.json({
      status: 'ok',
      protocolVersion: PROTOCOL_VERSION,
      domain: db.domain.domain,
      latestFirmware: db.firmwares[0]?.version ?? null,
      latestApp: db.apps[0]?.versionName ?? null,
      uptimeSeconds: Math.floor(process.uptime()),
    });
  });

  app.get('/api/public/manifest', (req, res) => {
    const db = store.snapshot;
    const baseUrl = `${req.protocol}://${req.get('host')}`;
    const latestFw = db.firmwares[0] ?? null;
    const latestApp = db.apps[0] ?? null;
    const compat = latestFw && latestApp
      ? checkCompatibility({
          firmwareVersion: latestFw.version,
          appVersion: latestApp.versionName,
          minAppVersion: latestFw.minAppVersion,
          minFirmwareVersion: latestApp.minFirmwareVersion,
        })
      : { compatible: true, reason: 'Siap rilis' };

    res.json({
      protocolVersion: PROTOCOL_VERSION,
      baseUrl,
      compatibility: compat,
      latestFirmware: latestFw
        ? { ...latestFw, downloadUrl: `${baseUrl}/api/public/download/firmware/${latestFw.id}` }
        : null,
      latestApp: latestApp
        ? { ...latestApp, downloadUrl: `${baseUrl}/api/public/download/app/${latestApp.id}` }
        : null,
      firmwares: db.firmwares.map((f) => ({
        ...f,
        downloadUrl: `${baseUrl}/api/public/download/firmware/${f.id}`,
      })),
      apps: db.apps.map((a) => ({
        ...a,
        downloadUrl: `${baseUrl}/api/public/download/app/${a.id}`,
      })),
      catalog: {
        packages: db.packages.filter((p) => p.active),
        modules: db.modules.filter((m) => m.active),
      },
      domain: {
        domain: db.domain.domain,
        cloudflareProxied: db.domain.cloudflareProxied,
        sslMode: db.domain.sslMode,
      },
    });
  });

  // Compact endpoint for ESP32 StaticJsonDocument<512>
  app.get('/api/public/firmware/latest', (req, res) => {
    const pcb = req.query.pcb?.toString() || 'all';
    const fw =
      store.snapshot.firmwares.find((f) => f.pcbType === pcb || f.pcbType === 'all') ??
      store.snapshot.firmwares[0];
    if (!fw) {
      res.status(404).json({ error: 'Belum ada rilis firmware' });
      return;
    }
    const baseUrl = `${req.protocol}://${req.get('host')}`;
    res.json({
      version: fw.version,
      size: fw.sizeBytes,
      sha256: fw.sha256,
      minApp: fw.minAppVersion,
      url: `${baseUrl}/api/public/download/firmware/${fw.id}`,
    });
  });

  // --- Downloads ---
  app.get('/api/public/download/firmware/:id', async (req, res) => {
    const db = store.snapshot;
    const target =
      req.params.id === 'latest.bin'
        ? db.firmwares[0]
        : db.firmwares.find((f) => f.id === req.params.id);
    if (!target) {
      res.status(404).json({ error: 'Firmware tidak ditemukan' });
      return;
    }
    const filePath = path.join(store.firmwareDir, path.basename(target.storedName));
    if (!fs.existsSync(filePath)) {
      res.status(404).json({ error: 'File biner firmware hilang di server' });
      return;
    }
    target.downloads += 1;
    await store.save();
    res.setHeader('X-Checksum-SHA256', target.sha256);
    res.setHeader('Content-Length', String(target.sizeBytes));
    res.download(filePath, target.fileName);
  });

  app.get('/api/public/download/app/:id', async (req, res) => {
    const db = store.snapshot;
    const target =
      req.params.id === 'latest.apk'
        ? db.apps[0]
        : db.apps.find((a) => a.id === req.params.id);
    if (!target) {
      res.status(404).json({ error: 'APK aplikasi tidak ditemukan' });
      return;
    }
    const filePath = path.join(store.apkDir, path.basename(target.storedName));
    if (!fs.existsSync(filePath)) {
      res.status(404).json({ error: 'File APK hilang di server' });
      return;
    }
    target.downloads += 1;
    await store.save();
    res.setHeader('X-Checksum-SHA256', target.sha256);
    res.setHeader('Content-Length', String(target.sizeBytes));
    res.download(filePath, target.fileName);
  });

  // --- Cross-Device Sync (ESP32 <-> Web <-> Android) ---
  app.post('/api/public/device/sync', async (req, res) => {
    const body = (req.body ?? {}) as Partial<SyncedDevice>;
    const deviceId = (body.deviceId || '').trim();
    if (!deviceId) {
      res.status(400).json({ error: 'deviceId wajib diisi' });
      return;
    }

    const db = store.snapshot;
    const idx = db.devices.findIndex((d) => d.deviceId === deviceId);
    const existing = idx >= 0 ? db.devices[idx] : undefined;

    const updated: SyncedDevice = {
      deviceId,
      name: (body.name ?? existing?.name ?? `JWS ${deviceId}`).toString().slice(0, 64),
      firmwareVersion: (body.firmwareVersion ?? existing?.firmwareVersion ?? 'v1.3.0').toString(),
      appVersion: (body.appVersion ?? existing?.appVersion ?? '1.0.0').toString(),
      pcbType: Number(body.pcbType ?? existing?.pcbType ?? 1) || 1,
      ipAddress: (body.ipAddress ?? existing?.ipAddress ?? req.ip ?? '').toString(),
      pendingOtaVersion:
        body.pendingOtaVersion === null
          ? null
          : (body.pendingOtaVersion ?? existing?.pendingOtaVersion ?? null),
      settingsSnapshot:
        body.settingsSnapshot !== undefined
          ? body.settingsSnapshot
          : (existing?.settingsSnapshot ?? null),
      audioSnapshot:
        body.audioSnapshot !== undefined
          ? body.audioSnapshot
          : (existing?.audioSnapshot ?? null),
      lastSeenAt: new Date().toISOString(),
      updatedBy:
        body.updatedBy === 'esp32' || body.updatedBy === 'android' || body.updatedBy === 'web'
          ? body.updatedBy
          : 'android',
    };

    if (idx >= 0) db.devices[idx] = updated;
    else db.devices.unshift(updated);

    await store.save();
    const latestFw = db.firmwares[0] ?? null;
    res.json({
      status: 'synced',
      device: updated,
      latestFirmwareVersion: latestFw?.version ?? null,
      latestAppVersion: db.apps[0]?.versionName ?? null,
      shouldUpdateFirmware: Boolean(
        updated.pendingOtaVersion && updated.pendingOtaVersion !== updated.firmwareVersion,
      ),
    });
  });

  app.get('/api/public/device/sync/:deviceId', (req, res) => {
    const dev = store.snapshot.devices.find((d) => d.deviceId === req.params.deviceId);
    if (!dev) {
      res.status(404).json({ error: 'Perangkat belum tersinkron' });
      return;
    }
    res.json({ device: dev });
  });

  // --- Orders from Pricing Calculator ---
  app.post('/api/public/orders', async (req, res) => {
    const {
      customerName = '',
      mosqueName = '',
      phone = '',
      packageId = '',
      panelCount = 2,
      moduleIds = [],
      notes = '',
    } = (req.body ?? {}) as Record<string, unknown>;

    const pkg = store.snapshot.packages.find((p) => p.id === String(packageId));
    if (!pkg) {
      res.status(400).json({ error: 'Paket JWS tidak valid' });
      return;
    }
    if (!String(customerName).trim() || !String(phone).trim()) {
      res.status(400).json({ error: 'Nama pemesan dan nomor WhatsApp wajib diisi' });
      return;
    }

    const count = Math.max(1, Number(panelCount) || pkg.defaultPanelCount);
    const extraPanels = Math.max(0, count - pkg.defaultPanelCount);
    const selectedModuleIds = Array.isArray(moduleIds) ? moduleIds.map(String) : [];
    const modsTotal = store.snapshot.modules
      .filter((m) => selectedModuleIds.includes(m.id))
      .reduce((acc, m) => acc + m.priceIdr, 0);
    const totalPriceIdr = pkg.basePriceIdr + extraPanels * pkg.pricePerExtraPanelIdr + modsTotal;

    const order: JwsOrder = {
      id: `ORD-${Date.now().toString(36).toUpperCase()}`,
      customerName: String(customerName).trim(),
      mosqueName: String(mosqueName).trim(),
      phone: String(phone).trim(),
      packageId: pkg.id,
      packageName: pkg.name,
      panelCount: count,
      moduleIds: selectedModuleIds,
      totalPriceIdr,
      notes: String(notes).trim(),
      status: 'Baru',
      createdAt: new Date().toISOString(),
    };

    store.snapshot.orders.unshift(order);
    await store.save();
    res.status(201).json({ order });
  });

  // --- Admin Auth ---
  app.post('/api/auth/login', (req, res) => {
    const { email = '', password = '' } = (req.body ?? {}) as Record<string, string>;
    if (!store.verifyAdminCredentials(email, password)) {
      res.status(401).json({ error: 'Email atau password salah' });
      return;
    }
    res.json({
      token: store.signToken(store.snapshot.adminEmail),
      email: store.snapshot.adminEmail,
    });
  });

  app.post('/api/admin/password', requireAuth, async (req, res) => {
    const { newPassword = '' } = (req.body ?? {}) as Record<string, string>;
    if (newPassword.length < 6) {
      res.status(400).json({ error: 'Password minimal 6 karakter' });
      return;
    }
    await store.updateAdminPassword(newPassword);
    res.json({ status: 'ok' });
  });

  // --- Admin Firmware & App Releases ---
  app.post('/api/admin/firmware', requireAuth, async (req, res) => {
    try {
      const parsed = await parseMultipartUpload(req, store.firmwareDir, ['.bin'], 16 * 1024 * 1024);
      if (!parsed.file) {
        res.status(400).json({ error: 'File .bin firmware wajib diunggah' });
        return;
      }
      const version = (parsed.fields.version || '').trim();
      if (!version) {
        await fsp.rm(parsed.file.fullPath, { force: true });
        res.status(400).json({ error: 'Versi firmware wajib diisi (contoh: v1.4.0)' });
        return;
      }

      const rel: FirmwareRelease = {
        id: `fw-${crypto.randomBytes(5).toString('hex')}`,
        version,
        pcbType: parsed.fields.pcbType || 'all',
        minAppVersion: parsed.fields.minAppVersion || '1.0.0',
        changelog: parsed.fields.changelog || 'Pembaruan firmware JWS',
        fileName: parsed.file.originalName,
        storedName: parsed.file.storedName,
        sizeBytes: parsed.file.sizeBytes,
        sha256: parsed.file.sha256,
        downloads: 0,
        createdAt: new Date().toISOString(),
      };
      store.snapshot.firmwares.unshift(rel);
      await store.save();
      res.status(201).json({ firmware: rel });
    } catch (err) {
      res.status(400).json({ error: err instanceof Error ? err.message : String(err) });
    }
  });

  app.delete('/api/admin/firmware/:id', requireAuth, async (req, res) => {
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

  app.post('/api/admin/app', requireAuth, async (req, res) => {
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
        minFirmwareVersion: parsed.fields.minFirmwareVersion || 'v1.3.0',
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

  app.delete('/api/admin/app/:id', requireAuth, async (req, res) => {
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

  // --- Admin Pricing & Modules ---
  app.get('/api/admin/pricing', requireAuth, (_req, res) => {
    res.json({
      packages: store.snapshot.packages,
      modules: store.snapshot.modules,
    });
  });

  app.put('/api/admin/pricing', requireAuth, async (req, res) => {
    const { packages, modules } = (req.body ?? {}) as Partial<typeof store.snapshot>;
    if (Array.isArray(packages)) store.snapshot.packages = packages;
    if (Array.isArray(modules)) store.snapshot.modules = modules;
    await store.save();
    res.json({
      packages: store.snapshot.packages,
      modules: store.snapshot.modules,
    });
  });

  // --- Admin Domain, Cloudflare & Nginx UI ---
  app.get('/api/admin/domain', requireAuth, (_req, res) => {
    const domain = store.snapshot.domain;
    res.json({
      domain,
      nginxConfig: buildNginxConfigText(domain),
    });
  });

  app.put('/api/admin/domain', requireAuth, async (req, res) => {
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
      nginxConfig: buildNginxConfigText(store.snapshot.domain),
    });
  });

  app.post('/api/admin/domain/cloudflare-sync', requireAuth, async (req, res) => {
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

  // --- Admin Devices & Orders ---
  app.get('/api/admin/devices', requireAuth, (_req, res) => {
    res.json({ devices: store.snapshot.devices });
  });

  app.post('/api/admin/devices/:deviceId/ota', requireAuth, async (req, res) => {
    const dev = store.snapshot.devices.find((d) => d.deviceId === req.params.deviceId);
    if (!dev) {
      res.status(404).json({ error: 'Perangkat tidak ditemukan' });
      return;
    }
    const targetVer =
      (req.body as { version?: string })?.version || store.snapshot.firmwares[0]?.version || null;
    dev.pendingOtaVersion = targetVer;
    await store.save();
    res.json({ device: dev });
  });

  app.get('/api/admin/orders', requireAuth, (_req, res) => {
    res.json({ orders: store.snapshot.orders });
  });

  app.put('/api/admin/orders/:id', requireAuth, async (req, res) => {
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

  // --- Serve Built Frontend SPA ---
  if (frontendDistDir && fs.existsSync(frontendDistDir)) {
    app.use(express.static(frontendDistDir));
    app.get('*', (req, res, next) => {
      if (req.path.startsWith('/api/')) return next();
      res.sendFile(path.join(frontendDistDir, 'index.html'));
    });
  }

  return app;
}
