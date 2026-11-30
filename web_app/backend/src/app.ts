import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import cors from 'cors';
import express, { NextFunction, Request, Response } from 'express';
import {
  AppRelease,
  DeviceLicense,
  DomainCloudflareSettings,
  FirmwareRelease,
  FirmwareReleaseStatus,
  JwsOrder,
  LicenseTier,
  PROTOCOL_VERSION,
  PendingJwsConfig,
  PortalRole,
  SyncedDevice,
  checkCompatibility,
} from '@jws/shared';
import { PortalStore, StoredPortalUser, TokenClaims, toPublicUser } from './store.js';
import { parseMultipartUpload } from './upload.js';

interface AuthActor {
  userId: string;
  email: string;
  role: PortalRole;
}

declare module 'express-serve-static-core' {
  interface Request {
    actor?: AuthActor;
  }
}

function tierRank(t?: string): number {
  return t === 'PRO' ? 2 : 1;
}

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
    : '    # Proksi Cloudflare NONAKTIF (DNS Langsung)';

  return `# Konfigurasi Reverse Proxy untuk Nginx UI (Proxmox VM/LXC)
# Mode SSL Cloudflare: ${domain.sslMode}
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

  const resolveActor = (req: Request): AuthActor | null => {
    const ciToken = req.header('X-CI-Token');
    const configuredCi = process.env.CI_PUBLISH_TOKEN;
    if (configuredCi && ciToken && ciToken === configuredCi) {
      return { userId: 'ci-runner', email: 'ci@github-actions', role: 'SUPER_ADMIN' };
    }
    const authHeader = req.header('Authorization') || '';
    const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
    if (!token) return null;
    const claims: TokenClaims | null = store.verifyToken(token);
    if (!claims) return null;
    const user: StoredPortalUser | undefined = store.findUserById(claims.userId);
    return {
      userId: claims.userId,
      email: user?.email ?? claims.email,
      role: user?.role ?? claims.role,
    };
  };

  const requireAuth = (allowedRoles?: PortalRole[]) => {
    return (req: Request, res: Response, next: NextFunction) => {
      const actor = resolveActor(req);
      if (!actor) {
        res.status(401).json({ error: 'Autentikasi diperlukan. Silakan login terlebih dahulu.' });
        return;
      }
      if (allowedRoles && !allowedRoles.includes(actor.role)) {
        res.status(403).json({ error: `Akses ditolak: butuh role ${allowedRoles.join(' / ')}` });
        return;
      }
      req.actor = actor;
      next();
    };
  };

  const handleFirmwareUpload = async (
    req: Request,
    res: Response,
    forcedStatus: FirmwareReleaseStatus,
    actorEmail: string,
  ) => {
    try {
      const parsed = await parseMultipartUpload(req, store.firmwareDir, ['.bin'], 16 * 1024 * 1024);
      if (!parsed.file) {
        res.status(400).json({ error: 'File .bin firmware wajib diunggah' });
        return;
      }
      const version = (parsed.fields.version || '').trim();
      if (!version) {
        await fsp.rm(parsed.file.fullPath, { force: true });
        res.status(400).json({ error: 'Versi firmware wajib diisi (contoh: v1.5.0)' });
        return;
      }

      const rawChan = parsed.fields.channel;
      const channel = rawChan === 'Beta' || rawChan === 'VIP' ? rawChan : 'Stable';
      const rel: FirmwareRelease = {
        id: `fw-${crypto.randomBytes(5).toString('hex')}`,
        version,
        versionCode: Number.parseInt(parsed.fields.versionCode || '150', 10) || 150,
        hardwareVariant: parsed.fields.hardwareVariant || 'ESP32_HUB75',
        pcbType: parsed.fields.pcbType || 'all',
        minAppVersion: parsed.fields.minAppVersion || '1.0.0',
        minLicensedTier: parsed.fields.minLicensedTier === 'PRO' ? 'PRO' : 'STD',
        channel,
        status: forcedStatus,
        uploadedBy: actorEmail,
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
  };

  // --- Kesehatan Server & Manifes Publik (Hanya rilis firmware PUBLISHED) ---
  app.get('/api/health', (_req, res) => {
    const db = store.snapshot;
    const publishedFw = db.firmwares.find((f) => f.status === 'PUBLISHED') ?? null;
    res.json({
      status: 'ok',
      protocolVersion: PROTOCOL_VERSION,
      domain: db.domain.domain,
      latestFirmware: publishedFw?.version ?? null,
      latestApp: db.apps[0]?.versionName ?? null,
      uptimeSeconds: Math.floor(process.uptime()),
    });
  });

  app.get('/api/public/manifest', (req, res) => {
    const db = store.snapshot;
    const baseUrl = `${req.protocol}://${req.get('host')}`;
    const publishedFws = db.firmwares.filter((f) => f.status === 'PUBLISHED');
    const latestFw = publishedFws[0] ?? null;
    const latestApp = db.apps[0] ?? null;
    const compat =
      latestFw && latestApp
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
      firmwares: publishedFws.map((f) => ({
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

  // Endpoint ringkas untuk ESP32 StaticJsonDocument<512>
  app.get('/api/public/firmware/latest', (req, res) => {
    const pcb = req.query.pcb?.toString() || 'all';
    const devId = (req.query.device_id?.toString() || '').trim().toUpperCase();
    const lic = devId
      ? store.snapshot.licenses.find((l) => l.deviceId.toUpperCase() === devId && !l.revoked)
      : undefined;
    const published = store.snapshot.firmwares.filter((f) => f.status === 'PUBLISHED');
    const fw = published.find((f) => f.pcbType === pcb || f.pcbType === 'all') ?? published[0];
    if (!fw) {
      res.status(404).json({ error: 'Belum ada rilis firmware PUBLISHED' });
      return;
    }
    const baseUrl = `${req.protocol}://${req.get('host')}`;
    const signedUrl = lic
      ? `${baseUrl}/api/public/download/firmware/${fw.id}?device_id=${encodeURIComponent(lic.deviceId)}&sig=${store.signDeviceDownload(lic.deviceId, fw.id)}`
      : null;
    res.json({
      version: fw.version,
      versionCode: fw.versionCode,
      size: fw.sizeBytes,
      sha256: fw.sha256,
      minApp: fw.minAppVersion,
      url: signedUrl,
    });
  });

  // --- Aktivasi Tanpa Sentuh ESP32 Mode STA & Pemeriksaan Firmware ---
  app.get('/api/device/status', (req, res) => {
    const id = (req.query.id?.toString() || '').trim().toUpperCase();
    if (!id) {
      res.status(400).json({ error: 'Parameter id (Device_ID) wajib diisi' });
      return;
    }
    const lic = store.snapshot.licenses.find((l) => l.deviceId.toUpperCase() === id);
    if (!lic) {
      res.json({
        deviceId: id,
        registered: false,
        licensed: false,
        revoked: false,
        tier: 'STD',
        activationCode: null,
      });
      return;
    }
    res.json({
      deviceId: lic.deviceId,
      registered: true,
      licensed: !lic.revoked,
      revoked: lic.revoked,
      tier: lic.tier,
      activationCode: lic.revoked ? null : lic.activationCode,
    });
  });

  app.get('/api/firmware/check', (req, res) => {
    const devId = (req.query.device_id?.toString() || '').trim().toUpperCase();
    const curVer = Number.parseInt(req.query.current_version?.toString() || '0', 10) || 0;
    const pcb = req.query.pcb?.toString() || 'all';

    const lic = devId
      ? store.snapshot.licenses.find((l) => l.deviceId.toUpperCase() === devId)
      : undefined;
    if (!lic || lic.revoked) {
      res.status(403).json({ error: 'Device Not Licensed' });
      return;
    }
    const devTierRank = tierRank(lic.tier);
    const published = store.snapshot.firmwares.filter(
      (f) => f.status === 'PUBLISHED' && tierRank(f.minLicensedTier) <= devTierRank,
    );
    const fw = published.find((f) => f.pcbType === pcb || f.pcbType === 'all') ?? published[0];
    if (!fw) {
      res.status(404).json({ error: 'Tidak ada rilis PUBLISHED untuk perangkat ini' });
      return;
    }
    const baseUrl = `${req.protocol}://${req.get('host')}`;
    const devRecord = store.snapshot.devices.find((d) => d.deviceId.toUpperCase() === devId);
    const updateAvailable =
      Boolean(devRecord?.pendingOtaVersion && devRecord.pendingOtaVersion === fw.version) ||
      fw.versionCode > curVer;
    const sig = store.signDeviceDownload(lic.deviceId, fw.id);

    res.json({
      updateAvailable,
      version: fw.version,
      versionCode: fw.versionCode,
      size: fw.sizeBytes,
      sha256: fw.sha256,
      url: `${baseUrl}/api/public/download/firmware/${fw.id}?device_id=${encodeURIComponent(lic.deviceId)}&sig=${sig}`,
    });
  });

  // --- Unduhan Biner (Diproteksi JWT/Lisensi atau Tanda Tangan Perangkat STA) ---
  app.get('/api/public/download/firmware/:id', async (req, res) => {
    const db = store.snapshot;
    const published = db.firmwares.filter((f) => f.status === 'PUBLISHED');
    const target =
      req.params.id === 'latest.bin'
        ? published[0]
        : db.firmwares.find((f) => f.id === req.params.id);
    if (!target || target.status !== 'PUBLISHED') {
      res.status(404).json({ error: 'Firmware PUBLISHED tidak ditemukan' });
      return;
    }

    const actor = resolveActor(req);
    const qDevId = (req.query.device_id?.toString() || req.query.deviceId?.toString() || '').trim().toUpperCase();
    const qSig = (req.query.sig?.toString() || '').trim();

    if (qDevId && qSig) {
      const lic = db.licenses.find((l) => l.deviceId.toUpperCase() === qDevId);
      if (
        !lic ||
        lic.revoked ||
        !store.verifyDeviceDownload(qDevId, target.id, qSig) ||
        tierRank(lic.tier) < tierRank(target.minLicensedTier)
      ) {
        res.status(403).json({ error: 'Signature atau lisensi perangkat tidak valid' });
        return;
      }
    } else if (actor) {
      if (actor.role === 'CUSTOMER') {
        const lic = db.licenses.find(
          (l) =>
            l.ownerUserId === actor.userId &&
            (!qDevId || l.deviceId.toUpperCase() === qDevId) &&
            !l.revoked,
        );
        if (!lic || tierRank(lic.tier) < tierRank(target.minLicensedTier)) {
          res.status(403).json({ error: 'Diperlukan perangkat berlisensi aktif yang sesuai' });
          return;
        }
      }
    } else {
      res.status(401).json({
        error: 'Unduhan firmware diproteksi. Silakan login atau sertakan kredensial perangkat berlisensi.',
      });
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

  // --- Sinkronisasi Lintas Perangkat (ESP32 <-> Web <-> Android) ---
  app.post('/api/public/device/sync', async (req, res) => {
    const body = (req.body ?? {}) as Partial<SyncedDevice>;
    const deviceId = (body.deviceId || '').trim().toUpperCase();
    if (!deviceId) {
      res.status(400).json({ error: 'deviceId wajib diisi' });
      return;
    }

    const db = store.snapshot;
    const idx = db.devices.findIndex((d) => d.deviceId.toUpperCase() === deviceId);
    const existing = idx >= 0 ? db.devices[idx] : undefined;

    let nextPendingConfig = existing?.pendingConfig ?? null;
    const ackVer = Number(body.ackConfigVersion || 0);
    if (nextPendingConfig && ackVer >= nextPendingConfig.configVersion) {
      nextPendingConfig = null;
    }

    const updated: SyncedDevice = {
      deviceId,
      name: (body.name ?? existing?.name ?? `JWS ${deviceId}`).toString().slice(0, 64),
      firmwareVersion: (body.firmwareVersion ?? existing?.firmwareVersion ?? 'v1.5.0').toString(),
      firmwareVersionCode:
        Number(body.firmwareVersionCode ?? existing?.firmwareVersionCode ?? 150) || 150,
      hardwareVariant: (
        body.hardwareVariant ??
        existing?.hardwareVariant ??
        'ESP32_HUB75'
      ).toString(),
      appVersion: (body.appVersion ?? existing?.appVersion ?? '1.0.0').toString(),
      pcbType: Number(body.pcbType ?? existing?.pcbType ?? 1) || 1,
      ipAddress: (body.ipAddress ?? existing?.ipAddress ?? req.ip ?? '').toString(),
      mode: body.mode === 'STA' || body.mode === 'AP' ? body.mode : existing?.mode,
      isLicensed:
        typeof body.isLicensed === 'boolean' ? body.isLicensed : existing?.isLicensed,
      licenseTier: (body.licenseTier ?? existing?.licenseTier ?? 'STD').toString(),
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
      pendingConfig: nextPendingConfig,
      ackConfigVersion: ackVer || existing?.ackConfigVersion,
      lastSeenAt: new Date().toISOString(),
      updatedBy:
        body.updatedBy === 'esp32' || body.updatedBy === 'android' || body.updatedBy === 'web'
          ? body.updatedBy
          : 'android',
    };

    if (idx >= 0) db.devices[idx] = updated;
    else db.devices.unshift(updated);

    await store.save();
    const latestFw = db.firmwares.find((f) => f.status === 'PUBLISHED') ?? null;
    res.json({
      status: 'synced',
      device: updated,
      latestFirmwareVersion: latestFw?.version ?? null,
      latestAppVersion: db.apps[0]?.versionName ?? null,
      shouldUpdateFirmware: Boolean(
        updated.pendingOtaVersion && updated.pendingOtaVersion !== updated.firmwareVersion,
      ),
      pendingConfig: updated.pendingConfig ?? null,
    });
  });

  app.get('/api/public/device/sync/:deviceId', (req, res) => {
    const dev = store.snapshot.devices.find(
      (d) => d.deviceId.toUpperCase() === String(req.params.deviceId || '').toUpperCase(),
    );
    if (!dev) {
      res.status(404).json({ error: 'Perangkat belum tersinkron' });
      return;
    }
    res.json({ device: dev });
  });

  // --- Pesanan dari Kalkulator Harga ---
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

  // --- Autentikasi (Daftar Mandiri Pelanggan & Masuk Multi-Peran) ---
  app.post('/api/auth/register', async (req, res) => {
    const { name = '', email = '', password = '' } = (req.body ?? {}) as Record<string, string>;
    const cleanName = name.trim();
    const cleanEmail = email.trim().toLowerCase();
    if (!cleanName || !cleanEmail.includes('@') || password.length < 6) {
      res.status(400).json({ error: 'Nama, email valid, dan password min. 6 karakter wajib diisi' });
      return;
    }
    if (store.findUserByEmail(cleanEmail)) {
      res.status(409).json({ error: 'Email sudah terdaftar' });
      return;
    }
    const user = await store.registerCustomer(cleanName, cleanEmail, password);
    res.status(201).json({
      token: store.signToken(user),
      email: user.email,
      user: toPublicUser(user),
    });
  });

  app.post('/api/auth/login', (req, res) => {
    const { email = '', password = '' } = (req.body ?? {}) as Record<string, string>;
    const user = store.verifyUserCredentials(email, password);
    if (!user) {
      res.status(401).json({ error: 'Email atau password salah' });
      return;
    }
    res.json({
      token: store.signToken(user),
      email: user.email,
      user: toPublicUser(user),
    });
  });

  app.get('/api/auth/me', requireAuth(), (req, res) => {
    const user = store.findUserById(req.actor!.userId);
    if (!user) {
      res.status(404).json({ error: 'Akun tidak ditemukan' });
      return;
    }
    res.json({ user: toPublicUser(user) });
  });

  app.post('/api/admin/password', requireAuth(), async (req, res) => {
    const { newPassword = '' } = (req.body ?? {}) as Record<string, string>;
    if (newPassword.length < 6) {
      res.status(400).json({ error: 'Password minimal 6 karakter' });
      return;
    }
    await store.updateUserPassword(req.actor!.userId, newPassword);
    res.json({ status: 'ok' });
  });

  // --- Rute Pelanggan / Dasbor (CUSTOMER, PROGRAMMER, SUPER_ADMIN) ---
  app.get('/api/customer/devices', requireAuth(), (req, res) => {
    const actor = req.actor!;
    const user = store.findUserById(actor.userId);
    const db = store.snapshot;
    const licenses =
      actor.role === 'SUPER_ADMIN'
        ? db.licenses
        : db.licenses.filter((l) => l.ownerUserId === actor.userId);
    const ownedIds = new Set(licenses.map((l) => l.deviceId.toUpperCase()));
    const syncedDevices =
      actor.role === 'SUPER_ADMIN' || actor.role === 'PROGRAMMER'
        ? db.devices
        : db.devices.filter((d) => ownedIds.has(d.deviceId.toUpperCase()));

    res.json({
      licenses,
      devices: syncedDevices,
      licenseQuota: user?.licenseQuota ?? 0,
      quotaUsed: db.licenses.filter((l) => l.ownerUserId === actor.userId).length,
    });
  });

  app.post('/api/customer/devices', requireAuth(), async (req, res) => {
    const actor = req.actor!;
    const user = store.findUserById(actor.userId);
    const {
      deviceId = '',
      deviceName = 'JWS Masjid',
      tier = 'PRO',
      hardwareVariant = 'ESP32_HUB75',
    } = (req.body ?? {}) as Record<string, string>;

    const cleanId = deviceId.trim().toUpperCase();
    if (!/^[A-Z0-9_-]{6,32}$/.test(cleanId)) {
      res.status(400).json({ error: 'Format Device_ID tidak valid (contoh: JWS-A4CF12-89B0)' });
      return;
    }

    const db = store.snapshot;
    const existingLic = db.licenses.find((l) => l.deviceId.toUpperCase() === cleanId);
    if (existingLic) {
      if (existingLic.ownerUserId !== actor.userId && actor.role !== 'SUPER_ADMIN') {
        res.status(409).json({ error: 'Device_ID sudah terdaftar di akun lain' });
        return;
      }
      res.json({ license: existingLic });
      return;
    }

    const used = db.licenses.filter((l) => l.ownerUserId === actor.userId).length;
    if (actor.role === 'CUSTOMER' && user && used >= user.licenseQuota) {
      res.status(403).json({
        error: `Kuota aktivasi Anda (${user.licenseQuota} perangkat) sudah penuh. Hubungi Admin.`,
      });
      return;
    }

    const chosenTier: LicenseTier = tier === 'STD' ? 'STD' : 'PRO';
    const activationCode = store.generateActivationCode(cleanId, chosenTier);
    const rec: DeviceLicense = {
      deviceId: cleanId,
      ownerUserId: actor.userId,
      ownerEmail: actor.email,
      deviceName: deviceName.trim().slice(0, 64) || `JWS ${cleanId}`,
      tier: chosenTier,
      activationCode,
      revoked: false,
      hardwareVariant: hardwareVariant || 'ESP32_HUB75',
      createdAt: new Date().toISOString(),
    };
    db.licenses.unshift(rec);
    await store.save();
    res.status(201).json({ license: rec });
  });

  app.post('/api/customer/devices/:deviceId/config', requireAuth(), async (req, res) => {
    const actor = req.actor!;
    const cleanId = String(req.params.deviceId || '').trim().toUpperCase();
    const db = store.snapshot;
    const lic = db.licenses.find((l) => l.deviceId.toUpperCase() === cleanId);

    if (actor.role === 'CUSTOMER') {
      if (!lic || lic.ownerUserId !== actor.userId) {
        res.status(403).json({ error: 'Perangkat ini bukan milik akun Anda' });
        return;
      }
      if (lic.revoked) {
        res.status(403).json({ error: 'Lisensi perangkat sedang dicabut' });
        return;
      }
    }

    const body = (req.body ?? {}) as Partial<PendingJwsConfig>;
    const pendingConfig: PendingJwsConfig = {
      ...(typeof body.n_masjid === 'string' ? { n_masjid: body.n_masjid.slice(0, 69) } : {}),
      ...(typeof body.info1 === 'string' ? { info1: body.info1.slice(0, 139) } : {}),
      ...(typeof body.info2 === 'string' ? { info2: body.info2.slice(0, 139) } : {}),
      ...(typeof body.info3 === 'string' ? { info3: body.info3.slice(0, 139) } : {}),
      ...(typeof body.teks_sholat === 'string' ? { teks_sholat: body.teks_sholat.slice(0, 69) } : {}),
      ...(typeof body.teks_jumat === 'string' ? { teks_jumat: body.teks_jumat.slice(0, 69) } : {}),
      ...(typeof body.iqom1 === 'number' ? { iqom1: Math.max(0, Math.min(30, body.iqom1)) } : {}),
      ...(typeof body.iqom4 === 'number' ? { iqom4: Math.max(0, Math.min(30, body.iqom4)) } : {}),
      ...(typeof body.iqom5 === 'number' ? { iqom5: Math.max(0, Math.min(30, body.iqom5)) } : {}),
      ...(typeof body.iqom6 === 'number' ? { iqom6: Math.max(0, Math.min(30, body.iqom6)) } : {}),
      ...(typeof body.iqom7 === 'number' ? { iqom7: Math.max(0, Math.min(30, body.iqom7)) } : {}),
      ...(typeof body.kecerahan === 'number'
        ? { kecerahan: Math.max(5, Math.min(255, body.kecerahan)) }
        : {}),
      ...(typeof body.latitude === 'number' ? { latitude: body.latitude } : {}),
      ...(typeof body.longitude === 'number' ? { longitude: body.longitude } : {}),
      ...(typeof body.zonawaktu === 'number' ? { zonawaktu: body.zonawaktu } : {}),
      configVersion: Date.now(),
      updatedAt: new Date().toISOString(),
    };

    const idx = db.devices.findIndex((d) => d.deviceId.toUpperCase() === cleanId);
    if (idx >= 0) {
      db.devices[idx].pendingConfig = pendingConfig;
      db.devices[idx].updatedBy = 'web';
    } else {
      db.devices.unshift({
        deviceId: cleanId,
        name: lic?.deviceName || `JWS ${cleanId}`,
        firmwareVersion: 'v1.5.0',
        appVersion: '1.0.0',
        pcbType: 1,
        ipAddress: '',
        pendingOtaVersion: null,
        settingsSnapshot: null,
        audioSnapshot: null,
        pendingConfig,
        lastSeenAt: new Date().toISOString(),
        updatedBy: 'web',
      });
    }
    await store.save();
    res.json({ status: 'queued_for_sta_sync', deviceId: cleanId, pendingConfig });
  });

  app.get('/api/customer/firmwares', requireAuth(), (req, res) => {
    const baseUrl = `${req.protocol}://${req.get('host')}`;
    const published = store.snapshot.firmwares
      .filter((f) => f.status === 'PUBLISHED')
      .map((f) => ({
        ...f,
        downloadUrl: `${baseUrl}/api/customer/firmware/${f.id}/download`,
      }));
    res.json({ firmwares: published });
  });

  app.get('/api/customer/firmware/:id/download', requireAuth(), async (req, res) => {
    const actor = req.actor!;
    const db = store.snapshot;
    const target = db.firmwares.find((f) => f.id === req.params.id);
    if (!target) {
      res.status(404).json({ error: 'Firmware tidak ditemukan' });
      return;
    }
    if (actor.role === 'CUSTOMER') {
      if (target.status !== 'PUBLISHED') {
        res.status(403).json({ error: 'Rilis firmware belum dipublikasikan Admin' });
        return;
      }
      const deviceId = (req.query.deviceId?.toString() || '').trim().toUpperCase();
      const lic = db.licenses.find(
        (l) => l.ownerUserId === actor.userId && (!deviceId || l.deviceId.toUpperCase() === deviceId),
      );
      if (!lic || lic.revoked) {
        res.status(403).json({ error: 'Diperlukan perangkat berlisensi aktif milik Anda' });
        return;
      }
      if (tierRank(lic.tier) < tierRank(target.minLicensedTier)) {
        res.status(403).json({
          error: `Firmware ini memerlukan lisensi tier ${target.minLicensedTier}`,
        });
        return;
      }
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

  // --- Rute Programmer (PROGRAMMER & SUPER_ADMIN) ---
  app.get('/api/programmer/firmwares', requireAuth(['PROGRAMMER', 'SUPER_ADMIN']), (req, res) => {
    const baseUrl = `${req.protocol}://${req.get('host')}`;
    const all = store.snapshot.firmwares.map((f) => ({
      ...f,
      downloadUrl: `${baseUrl}/api/customer/firmware/${f.id}/download`,
    }));
    res.json({ firmwares: all });
  });

  app.post('/api/programmer/firmware', requireAuth(['PROGRAMMER', 'SUPER_ADMIN']), async (req, res) => {
    // Upload oleh Programmer selalu masuk status DRAFT untuk direview Super Admin
    await handleFirmwareUpload(req, res, 'DRAFT', req.actor!.email);
  });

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
    const { role, licenseQuota } = (req.body ?? {}) as {
      role?: PortalRole;
      licenseQuota?: number;
    };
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
    res.json({ licenses: store.snapshot.licenses });
  });

  app.post('/api/admin/licenses/override', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const {
      deviceId = '',
      deviceName = 'JWS Admin Override',
      tier = 'PRO',
      ownerEmail = '',
      hardwareVariant = 'ESP32_HUB75',
    } = (req.body ?? {}) as Record<string, string>;
    const cleanId = deviceId.trim().toUpperCase();
    if (!/^[A-Z0-9_-]{6,32}$/.test(cleanId)) {
      res.status(400).json({ error: 'Format Device_ID tidak valid' });
      return;
    }
    const chosenTier: LicenseTier = tier === 'STD' ? 'STD' : 'PRO';
    const activationCode = store.generateActivationCode(cleanId, chosenTier);
    const owner = ownerEmail ? store.findUserByEmail(ownerEmail) : undefined;
    const db = store.snapshot;
    const idx = db.licenses.findIndex((l) => l.deviceId.toUpperCase() === cleanId);
    const rec: DeviceLicense = {
      deviceId: cleanId,
      ownerUserId: owner?.id ?? req.actor!.userId,
      ownerEmail: owner?.email ?? (ownerEmail.trim() || req.actor!.email),
      deviceName: deviceName.trim() || `JWS ${cleanId}`,
      tier: chosenTier,
      activationCode,
      revoked: false,
      hardwareVariant,
      createdAt: new Date().toISOString(),
    };
    if (idx >= 0) db.licenses[idx] = rec;
    else db.licenses.unshift(rec);
    await store.save();
    res.status(201).json({ license: rec });
  });

  app.post('/api/admin/licenses/:deviceId/revoke', requireAuth(['SUPER_ADMIN']), async (req, res) => {
    const cleanId = String(req.params.deviceId || '').trim().toUpperCase();
    const lic = store.snapshot.licenses.find((l) => l.deviceId.toUpperCase() === cleanId);
    if (!lic) {
      res.status(404).json({ error: 'Lisensi perangkat tidak ditemukan' });
      return;
    }
    const revoked = Boolean((req.body as { revoked?: boolean })?.revoked ?? true);
    lic.revoked = revoked;
    await store.save();
    res.json({ license: lic });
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
      nginxConfig: buildNginxConfigText(domain),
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
      nginxConfig: buildNginxConfigText(store.snapshot.domain),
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

  // --- Penyajian Berkas Statis Frontend SPA ---
  if (frontendDistDir && fs.existsSync(frontendDistDir)) {
    app.use(express.static(frontendDistDir));
    app.get('*', (req, res, next) => {
      if (req.path.startsWith('/api/')) return next();
      res.sendFile(path.join(frontendDistDir, 'index.html'));
    });
  }

  return app;
}
