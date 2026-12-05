import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import cors from 'cors';
import express, { NextFunction, Request, Response } from 'express';
import {
  DeviceLicense,
  FirmwareRelease,
  FirmwareReleaseStatus,
  JwsOrder,
  LicenseTier,
  PROTOCOL_VERSION,
  PendingJwsConfig,
  PortalRole,
  SyncedDevice,
  buildLatestFirmwareByPcb,
  checkCompatibility,
  isValidPcbTypeInput,
  normalizePcbType,
  selectFirmwareForPcb,
  sortFirmwaresTerbaru,
} from '@jws/shared';
import {
  PortalStore,
  StoredPortalUser,
  TokenClaims,
  buildEncryptedFirmwareFileName,
  toPublicUser,
} from './store.js';
import { buatTeksKonfigurasiNginx, daftarRuteAdmin } from './rute-admin.js';
import { parseMultipartUpload } from './upload.js';

export { buatTeksKonfigurasiNginx as buildNginxConfigText };

// Pembatas laju permintaan sederhana di memori untuk rute autentikasi
function buatPembatasLaju(maksPermintaan = 25, jendelaMs = 60_000) {
  const catatanIp = new Map<string, { jumlah: number; resetPada: number }>();
  return (req: Request, res: Response, next: NextFunction) => {
    const sekarang = Date.now();
    const kunci = req.ip || 'lokal';
    const data = catatanIp.get(kunci);
    if (!data || sekarang >= data.resetPada) {
      if (catatanIp.size > 1000) {
        for (const [k, v] of catatanIp) {
          if (sekarang >= v.resetPada) catatanIp.delete(k);
        }
      }
      catatanIp.set(kunci, { jumlah: 1, resetPada: sekarang + jendelaMs });
      next();
      return;
    }
    data.jumlah += 1;
    if (data.jumlah > maksPermintaan) {
      res.status(429).json({
        error: 'Terlalu banyak percobaan autentikasi. Silakan tunggu 1 menit sebelum mencoba lagi.',
      });
      return;
    }
    next();
  };
}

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

export function createApp(store: PortalStore, frontendDistDir?: string) {
  const app = express();
  app.set('trust proxy', true);
  app.use(cors());
  app.use(express.json({ limit: '4mb' }));
  const limiterAuth = buatPembatasLaju(25, 60_000);

  const resolveTokenState = (req: Request): { actor: AuthActor | null; disabled: boolean } => {
    const ciToken = req.header('X-CI-Token');
    const configuredCi = process.env.CI_PUBLISH_TOKEN;
    if (configuredCi && ciToken && ciToken === configuredCi) {
      return {
        actor: { userId: 'ci-runner', email: 'ci@github-actions', role: 'SUPER_ADMIN' },
        disabled: false,
      };
    }
    const authHeader = req.header('Authorization') || '';
    const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
    if (!token) return { actor: null, disabled: false };
    const claims: TokenClaims | null = store.verifyToken(token);
    if (!claims) return { actor: null, disabled: false };
    const user: StoredPortalUser | undefined = store.findUserById(claims.userId);
    if (!user) return { actor: null, disabled: false };
    if (user.disabled) return { actor: null, disabled: true };
    return {
      actor: {
        userId: user.id,
        email: user.email,
        role: user.role,
      },
      disabled: false,
    };
  };

  const resolveActor = (req: Request): AuthActor | null => resolveTokenState(req).actor;

  const requireAuth = (allowedRoles?: PortalRole[]) => {
    return (req: Request, res: Response, next: NextFunction) => {
      const { actor, disabled } = resolveTokenState(req);
      if (disabled) {
        res.status(403).json({ error: 'Akun dinonaktifkan oleh Super Admin. Hubungi administrator.' });
        return;
      }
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

      const versionCode = Number.parseInt(parsed.fields.versionCode || '150', 10) || 150;
      const rawPcbField = parsed.fields.pcbType?.trim();
      if (!isValidPcbTypeInput(rawPcbField)) {
        await fsp.rm(parsed.file.fullPath, { force: true });
        res.status(400).json({ error: 'Target pcbType harus all atau 1..4' });
        return;
      }
      const pcbType = normalizePcbType(rawPcbField);
      let packed: ReturnType<PortalStore['packageFirmwareCapsule']>;
      try {
        const rawBin = await fsp.readFile(parsed.file.fullPath);
        packed = store.packageFirmwareCapsule(rawBin, { version, versionCode, pcbType });
      } finally {
        // Pastikan berkas .bin mentah tidak pernah tersimpan di disk server
        await fsp.rm(parsed.file.fullPath, { force: true });
      }

      const storedBase = path.basename(parsed.file.storedName, path.extname(parsed.file.storedName));
      const storedName = `${storedBase}.jwspkg`;
      await fsp.writeFile(path.join(store.firmwareDir, storedName), packed.capsule);

      const rawChan = parsed.fields.channel;
      const channel = rawChan === 'Beta' || rawChan === 'VIP' ? rawChan : 'Stable';
      const nowIso = new Date().toISOString();
      const rel: FirmwareRelease = {
        id: `fw-${crypto.randomBytes(5).toString('hex')}`,
        version,
        versionCode,
        hardwareVariant: parsed.fields.hardwareVariant || 'ESP32_HUB75',
        pcbType,
        minAppVersion: parsed.fields.minAppVersion || '1.0.0',
        minLicensedTier: parsed.fields.minLicensedTier === 'PRO' ? 'PRO' : 'STD',
        channel,
        status: forcedStatus,
        uploadedBy: actorEmail,
        changelog: parsed.fields.changelog || 'Pembaruan firmware JWS',
        fileName: buildEncryptedFirmwareFileName(parsed.file.originalName),
        storedName,
        sizeBytes: packed.sizeBytes,
        sha256: packed.sha256,
        downloads: 0,
        createdAt: nowIso,
        publishedAt: forcedStatus === 'PUBLISHED' ? nowIso : undefined,
      };
      store.snapshot.firmwares.unshift(rel);
      await store.save();
      res.status(201).json({ firmware: rel });
    } catch (err) {
      res.status(400).json({ error: err instanceof Error ? err.message : String(err) });
    }
  };

  // --- Kesehatan Server & Manifes Publik (Hanya rilis firmware PUBLISHED, terurut versi tertinggi) ---
  app.get('/api/health', (_req, res) => {
    const db = store.snapshot;
    const publishedFw = sortFirmwaresTerbaru(db.firmwares.filter((f) => f.status === 'PUBLISHED'))[0] ?? null;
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
    const publishedFws = sortFirmwaresTerbaru(db.firmwares.filter((f) => f.status === 'PUBLISHED'));
    const mappedFws = publishedFws.map((f) => ({
      ...f,
      downloadUrl: `${baseUrl}/api/public/download/firmware/${f.id}`,
    }));
    const latestFw = mappedFws[0] ?? null;
    const latestFirmwareByPcb = buildLatestFirmwareByPcb(mappedFws);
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
      latestFirmware: latestFw,
      latestFirmwareByPcb,
      latestApp: latestApp
        ? { ...latestApp, downloadUrl: `${baseUrl}/api/public/download/app/${latestApp.id}` }
        : null,
      firmwares: mappedFws,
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
    const fw = selectFirmwareForPcb(published, pcb);
    if (!fw) {
      res.status(404).json({ error: 'Belum ada rilis firmware PUBLISHED yang sesuai untuk PCB ini' });
      return;
    }
    const baseUrl = `${req.protocol}://${req.get('host')}`;
    const actor = resolveActor(req);
    const proof = req.header('X-JWS-Proof') || '';
    const verifiedCaller =
      Boolean(lic) &&
      (actor?.role === 'SUPER_ADMIN' || store.verifyDeviceSyncProof(devId, proof));
    const signedUrl = lic && verifiedCaller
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
    const lic =
      store.snapshot.licenses.find((l) => l.deviceId.toUpperCase() === id && !l.revoked) ??
      store.snapshot.licenses.find((l) => l.deviceId.toUpperCase() === id);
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
    const qPw = Number.parseInt(req.query.pw?.toString() || '0', 10);
    const qPh = Number.parseInt(req.query.ph?.toString() || '0', 10);
    const qPc = Number.parseInt(req.query.pc?.toString() || '0', 10);
    const qPr = Number.parseInt(req.query.pr?.toString() || '0', 10);
    const qEp = Number.parseInt(req.query.ep?.toString() || '0', 10);
    const panelCocok =
      !qPw ||
      ((lic.panelWidth ?? 64) === qPw &&
        (lic.panelHeight ?? 32) === qPh &&
        (lic.panelCols ?? 2) === qPc &&
        (lic.panelRows ?? 1) === qPr &&
        (lic.licenseEpoch ?? 1) === qEp);
    const actor = resolveActor(req);
    const proof = req.header('X-JWS-Proof') || '';
    const bolehLihatKode =
      actor?.role === 'SUPER_ADMIN' ||
      actor?.userId === 'ci-runner' ||
      store.verifyDeviceSyncProof(id, proof);
    const aktif = !lic.revoked && panelCocok;
    res.json({
      deviceId: lic.deviceId,
      registered: true,
      licensed: aktif,
      revoked: lic.revoked || !panelCocok,
      tier: lic.tier,
      panelWidth: lic.panelWidth ?? 64,
      panelHeight: lic.panelHeight ?? 32,
      panelCols: lic.panelCols ?? 2,
      panelRows: lic.panelRows ?? 1,
      licenseEpoch: lic.licenseEpoch ?? 1,
      activationCode: aktif && bolehLihatKode ? lic.activationCode : null,
    });
  });

  app.get('/api/firmware/check', (req, res) => {
    const devId = (req.query.device_id?.toString() || '').trim().toUpperCase();
    const curVer = Number.parseInt(req.query.current_version?.toString() || '0', 10) || 0;
    const pcb = req.query.pcb?.toString() || 'all';

    const lic = devId
      ? store.snapshot.licenses.find((l) => l.deviceId.toUpperCase() === devId && !l.revoked)
      : undefined;
    if (!lic || lic.revoked) {
      res.status(403).json({ error: 'Device Not Licensed' });
      return;
    }
    const actor = resolveActor(req);
    const proof = req.header('X-JWS-Proof') || '';
    if (
      actor?.role !== 'SUPER_ADMIN' &&
      actor?.userId !== 'ci-runner' &&
      !store.verifyDeviceSyncProof(devId, proof)
    ) {
      res.status(403).json({ error: 'Device Sync Proof invalid' });
      return;
    }
    const devTierRank = tierRank(lic.tier);
    const published = store.snapshot.firmwares.filter(
      (f) => f.status === 'PUBLISHED' && tierRank(f.minLicensedTier) <= devTierRank,
    );
    const fw = selectFirmwareForPcb(published, pcb);
    if (!fw) {
      res.status(404).json({ error: 'Tidak ada rilis PUBLISHED untuk perangkat & PCB ini' });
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
      pcbType: fw.pcbType,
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
        ? selectFirmwareForPcb(published, req.query.pcb?.toString())
        : db.firmwares.find((f) => f.id === req.params.id);
    if (!target || target.status !== 'PUBLISHED') {
      res.status(404).json({ error: 'Firmware PUBLISHED tidak ditemukan' });
      return;
    }

    const actor = resolveActor(req);
    const qDevId = (req.query.device_id?.toString() || req.query.deviceId?.toString() || '').trim().toUpperCase();
    const qSig = (req.query.sig?.toString() || '').trim();

    if (qDevId && qSig) {
      const lic = db.licenses.find((l) => l.deviceId.toUpperCase() === qDevId && !l.revoked);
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
    store.scheduleSave();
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
    store.scheduleSave();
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
    const actor = resolveActor(req);
    const proof = req.header('X-JWS-Proof') || '';
    const validProof = store.verifyDeviceSyncProof(deviceId, proof);
    if (body.updatedBy === 'esp32' && !validProof) {
      res.status(403).json({ error: 'Device Sync Proof tidak valid' });
      return;
    }
    const bolehLihatKode = validProof || actor?.role === 'SUPER_ADMIN';

    const db = store.snapshot;
    const idx = db.devices.findIndex((d) => d.deviceId.toUpperCase() === deviceId);
    const existing = idx >= 0 ? db.devices[idx] : undefined;

    let nextPendingConfig = existing?.pendingConfig ?? null;
    const ackVer = Number(body.ackConfigVersion || 0);
    const configAcked = Boolean(nextPendingConfig && ackVer >= nextPendingConfig.configVersion);
    if (configAcked) {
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
      licenseEpoch:
        typeof body.licenseEpoch === 'number' && body.licenseEpoch > 0
          ? Math.trunc(body.licenseEpoch)
          : existing?.licenseEpoch,
      panelWidth:
        typeof body.panelWidth === 'number' && body.panelWidth >= 8
          ? Math.trunc(body.panelWidth)
          : existing?.panelWidth,
      panelHeight:
        typeof body.panelHeight === 'number' && body.panelHeight >= 8
          ? Math.trunc(body.panelHeight)
          : existing?.panelHeight,
      panelCols:
        typeof body.panelCols === 'number' && body.panelCols >= 1
          ? Math.trunc(body.panelCols)
          : existing?.panelCols,
      panelRows:
        typeof body.panelRows === 'number' && body.panelRows >= 1
          ? Math.trunc(body.panelRows)
          : existing?.panelRows,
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

    // Tunda penulisan JSON saat sekadar telemetri rutin; tulis seketika bila ada perangkat baru atau ack config
    if (idx < 0 || configAcked) {
      await store.save();
    } else {
      store.scheduleSave();
    }

    const latestFw =
      selectFirmwareForPcb(
        db.firmwares.filter((f) => f.status === 'PUBLISHED'),
        updated.pcbType,
      ) ?? null;
    const lic =
      db.licenses.find((l) => l.deviceId.toUpperCase() === deviceId && !l.revoked) ??
      db.licenses.find((l) => l.deviceId.toUpperCase() === deviceId);
    const panelCocok =
      !lic ||
      typeof body.panelWidth !== 'number' ||
      ((lic.panelWidth ?? 64) === Math.trunc(body.panelWidth) &&
        (lic.panelHeight ?? 32) === Math.trunc(Number(body.panelHeight) || 32) &&
        (lic.panelCols ?? 2) === Math.trunc(Number(body.panelCols) || 2) &&
        (lic.panelRows ?? 1) === Math.trunc(Number(body.panelRows) || 1) &&
        (lic.licenseEpoch ?? 1) === Math.trunc(Number(body.licenseEpoch) || 1));
    res.json({
      status: 'synced',
      device: updated,
      latestFirmwareVersion: latestFw?.version ?? null,
      latestAppVersion: db.apps[0]?.versionName ?? null,
      shouldUpdateFirmware: Boolean(
        updated.pendingOtaVersion && updated.pendingOtaVersion !== updated.firmwareVersion,
      ),
      pendingConfig: updated.pendingConfig ?? null,
      license: lic
        ? {
            registered: true,
            licensed: !lic.revoked && panelCocok,
            revoked: lic.revoked || !panelCocok,
            tier: lic.tier,
            activationCode: !lic.revoked && panelCocok && bolehLihatKode ? lic.activationCode : null,
          }
        : {
            registered: false,
            licensed: false,
            revoked: false,
            tier: 'STD',
            activationCode: null,
          },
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
  app.post('/api/auth/register', limiterAuth, async (req, res) => {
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

  app.post('/api/auth/login', limiterAuth, async (req, res) => {
    const { email = '', password = '' } = (req.body ?? {}) as Record<string, string>;
    const user = await store.verifyUserCredentials(email, password);
    if (!user) {
      res.status(401).json({ error: 'Email atau password salah' });
      return;
    }
    if (user.disabled) {
      res.status(403).json({ error: 'Akun dinonaktifkan oleh Super Admin. Tidak dapat login.' });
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
      licenses: licenses.map((l) => store.withWifiDefaults(l)),
      devices: syncedDevices,
      licenseQuota: user?.licenseQuota ?? 0,
      quotaUsed: db.licenses.filter((l) => l.ownerUserId === actor.userId).length,
    });
  });

  app.post('/api/customer/devices', requireAuth(), async (req, res) => {
    const actor = req.actor!;
    const user = store.findUserById(actor.userId);
    const rawBody = (req.body ?? {}) as Record<string, unknown>;
    const deviceId = String(rawBody.deviceId ?? '');
    const deviceName = String(rawBody.deviceName ?? 'JWS Masjid');
    const tier = String(rawBody.tier ?? 'PRO');
    const hardwareVariant = String(rawBody.hardwareVariant ?? 'ESP32_HUB75');
    const panelWidth = Math.max(8, Math.min(255, Math.trunc(Number(rawBody.panelWidth) || 64)));
    const panelHeight = Math.max(8, Math.min(255, Math.trunc(Number(rawBody.panelHeight) || 32)));
    const panelCols = Math.max(1, Math.min(6, Math.trunc(Number(rawBody.panelCols) || 2)));
    const panelRows = Math.max(1, Math.min(6, Math.trunc(Number(rawBody.panelRows) || 1)));
    const licenseEpoch = Math.max(1, Math.trunc(Number(rawBody.licenseEpoch) || 1));

    const cleanId = deviceId.trim().toUpperCase();
    if (!/^[A-Z0-9_-]{6,32}$/.test(cleanId)) {
      res.status(400).json({ error: 'Format Device_ID tidak valid (contoh: JWS-A4CF12-89B0)' });
      return;
    }

    const db = store.snapshot;
    const ownerConflict = db.licenses.find(
      (l) => l.deviceId.toUpperCase() === cleanId && l.ownerUserId !== actor.userId && !l.revoked,
    );
    if (ownerConflict && actor.role !== 'SUPER_ADMIN') {
      res.status(409).json({ error: 'Device_ID sudah terdaftar aktif di akun lain' });
      return;
    }
    const exactExisting = db.licenses.find(
      (l) =>
        l.deviceId.toUpperCase() === cleanId &&
        !l.revoked &&
        l.ownerUserId === actor.userId &&
        (l.panelWidth ?? 64) === panelWidth &&
        (l.panelHeight ?? 32) === panelHeight &&
        (l.panelCols ?? 2) === panelCols &&
        (l.panelRows ?? 1) === panelRows &&
        (l.licenseEpoch ?? 1) === licenseEpoch,
    );
    if (exactExisting) {
      res.json({ license: store.withWifiDefaults(exactExisting) });
      return;
    }

    // Aturan 2A: Switch panel / sesi baru memakai 1 kuota CUSTOMER baru, kode lama hangus permanen
    const used = db.licenses.filter((l) => l.ownerUserId === actor.userId).length;
    if (actor.role === 'CUSTOMER' && user && used >= user.licenseQuota) {
      res.status(403).json({
        error: `Kuota aktivasi Anda (${user.licenseQuota} lisensi) sudah habis. Switch panel membutuhkan kuota baru.`,
      });
      return;
    }

    for (const old of db.licenses) {
      if (old.deviceId.toUpperCase() === cleanId) old.revoked = true;
    }
    const chosenTier: LicenseTier = tier === 'STD' ? 'STD' : 'PRO';
    const activationCode = store.generateActivationCode(cleanId, chosenTier, {
      panelWidth,
      panelHeight,
      panelCols,
      panelRows,
      licenseEpoch,
    });
    const rec: DeviceLicense = {
      deviceId: cleanId,
      ownerUserId: actor.userId,
      ownerEmail: actor.email,
      deviceName: deviceName.trim().slice(0, 64) || `JWS ${cleanId}`,
      tier: chosenTier,
      activationCode,
      panelWidth,
      panelHeight,
      panelCols,
      panelRows,
      licenseEpoch,
      revoked: false,
      hardwareVariant: hardwareVariant || 'ESP32_HUB75',
      createdAt: new Date().toISOString(),
    };
    db.licenses.unshift(rec);
    await store.save();
    res.status(201).json({ license: store.withWifiDefaults(rec) });
  });

  app.post('/api/customer/devices/:deviceId/config', requireAuth(), async (req, res) => {
    const actor = req.actor!;
    const cleanId = String(req.params.deviceId || '').trim().toUpperCase();
    const db = store.snapshot;
    const lic =
      db.licenses.find((l) => l.deviceId.toUpperCase() === cleanId && !l.revoked) ??
      db.licenses.find((l) => l.deviceId.toUpperCase() === cleanId);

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
    let sanitizedAudio: Record<string, number> | undefined;
    if (body.audio && typeof body.audio === 'object' && !Array.isArray(body.audio)) {
      sanitizedAudio = {};
      for (const [k, rawVal] of Object.entries(body.audio)) {
        if (/^[a-z0-9_]{2,20}$/.test(k) && typeof rawVal === 'number' && Number.isFinite(rawVal)) {
          sanitizedAudio[k] = Math.max(0, Math.min(255, Math.trunc(rawVal)));
        }
      }
      if (Object.keys(sanitizedAudio).length === 0) sanitizedAudio = undefined;
    }

    let sanitizedTemaWarna: Record<string, { m: number; c: number; d: number }> | undefined;
    if (body.tema_warna && typeof body.tema_warna === 'object' && !Array.isArray(body.tema_warna)) {
      const allowedTemaKeys = new Set([
        'jam', 'lbl', 'jdw', 'tgl', 'srt', 'tks', 'b_kiri', 'b_knan', 'b_frm', 'b_ikn',
      ]);
      sanitizedTemaWarna = {};
      for (const [k, rawEl] of Object.entries(body.tema_warna)) {
        if (!allowedTemaKeys.has(k) || !rawEl || typeof rawEl !== 'object') continue;
        const m = typeof rawEl.m === 'number' && Number.isFinite(rawEl.m)
          ? Math.max(0, Math.min(2, Math.trunc(rawEl.m)))
          : 0;
        const c = typeof rawEl.c === 'number' && Number.isFinite(rawEl.c)
          ? Math.max(0, Math.min(0xFFFF, Math.trunc(rawEl.c)))
          : 0xFFE0;
        const d = typeof rawEl.d === 'number' && Number.isFinite(rawEl.d)
          ? Math.max(10, Math.min(10000, Math.trunc(rawEl.d)))
          : 40;
        sanitizedTemaWarna[k] = { m, c, d };
      }
      if (Object.keys(sanitizedTemaWarna).length === 0) sanitizedTemaWarna = undefined;
    }

    let sanitizedPins: Record<string, number> | undefined;
    if (body.pins && typeof body.pins === 'object') {
      const outputKeys = new Set([
        'r1', 'g1', 'b1', 'r2', 'g2', 'b2', 'a', 'b', 'c', 'd', 'e',
        'lat', 'oe', 'clk', 'buzz', 'sda', 'scl', 'txd2', 'relay',
      ]);
      const allowedKeys = new Set([...outputKeys, 'rxd2', 'switch_pin', 'buzz_on', 'buzz_off']);
      sanitizedPins = {};
      for (const [k, rawVal] of Object.entries(body.pins)) {
        if (!allowedKeys.has(k) || typeof rawVal !== 'number' || !Number.isInteger(rawVal)) continue;
        if (k === 'buzz_on' || k === 'buzz_off') {
          if (rawVal === 0 || rawVal === 1) sanitizedPins[k] = rawVal;
          continue;
        }
        if (rawVal >= 6 && rawVal <= 11) {
          res.status(400).json({ error: `Pin ${k.toUpperCase()} (GPIO ${rawVal}) terpakai Flash SPI` });
          return;
        }
        if (outputKeys.has(k) && rawVal >= 34 && rawVal <= 39) {
          res.status(400).json({ error: `Pin output ${k.toUpperCase()} (GPIO ${rawVal}) khusus input-only` });
          return;
        }
        if (rawVal >= -1 && rawVal <= 39) sanitizedPins[k] = rawVal;
      }
    }

    const pendingConfig: PendingJwsConfig = {
      ...(typeof body.n_masjid === 'string' ? { n_masjid: body.n_masjid.slice(0, 69) } : {}),
      ...(typeof body.info1 === 'string' ? { info1: body.info1.slice(0, 139) } : {}),
      ...(typeof body.info2 === 'string' ? { info2: body.info2.slice(0, 139) } : {}),
      ...(typeof body.info3 === 'string' ? { info3: body.info3.slice(0, 139) } : {}),
      ...(typeof body.teks_sholat === 'string' ? { teks_sholat: body.teks_sholat.slice(0, 69) } : {}),
      ...(typeof body.teks_jumat === 'string' ? { teks_jumat: body.teks_jumat.slice(0, 69) } : {}),
      ...(typeof body.jumat_legi === 'string' ? { jumat_legi: body.jumat_legi.slice(0, 139) } : {}),
      ...(typeof body.jumat_pahing === 'string' ? { jumat_pahing: body.jumat_pahing.slice(0, 139) } : {}),
      ...(typeof body.jumat_pon === 'string' ? { jumat_pon: body.jumat_pon.slice(0, 139) } : {}),
      ...(typeof body.jumat_wage === 'string' ? { jumat_wage: body.jumat_wage.slice(0, 139) } : {}),
      ...(typeof body.jumat_kliwon === 'string' ? { jumat_kliwon: body.jumat_kliwon.slice(0, 139) } : {}),
      ...(typeof body.teks_kas === 'string' ? { teks_kas: body.teks_kas.slice(0, 139) } : {}),
      ...(typeof body.iqom1 === 'number' ? { iqom1: Math.max(0, Math.min(30, body.iqom1)) } : {}),
      ...(typeof body.iqom4 === 'number' ? { iqom4: Math.max(0, Math.min(30, body.iqom4)) } : {}),
      ...(typeof body.iqom5 === 'number' ? { iqom5: Math.max(0, Math.min(30, body.iqom5)) } : {}),
      ...(typeof body.iqom6 === 'number' ? { iqom6: Math.max(0, Math.min(30, body.iqom6)) } : {}),
      ...(typeof body.iqom7 === 'number' ? { iqom7: Math.max(0, Math.min(30, body.iqom7)) } : {}),
      ...(typeof body.kecerahan === 'number'
        ? { kecerahan: Math.max(5, Math.min(255, body.kecerahan)) }
        : {}),
      ...(typeof body.display_mode === 'number'
        ? { display_mode: Math.max(0, Math.min(11, Math.trunc(body.display_mode))) }
        : {}),
      ...(typeof body.auto_mode_sec === 'number'
        ? { auto_mode_sec: Math.max(3, Math.min(86400, Math.trunc(body.auto_mode_sec))) }
        : {}),
      ...(typeof body.night_en === 'number'
        ? { night_en: body.night_en ? 1 : 0 }
        : {}),
      ...(typeof body.night_sh === 'number'
        ? { night_sh: Math.max(0, Math.min(23, Math.trunc(body.night_sh))) }
        : {}),
      ...(typeof body.night_sm === 'number'
        ? { night_sm: Math.max(0, Math.min(59, Math.trunc(body.night_sm))) }
        : {}),
      ...(typeof body.night_eh === 'number'
        ? { night_eh: Math.max(0, Math.min(23, Math.trunc(body.night_eh))) }
        : {}),
      ...(typeof body.night_em === 'number'
        ? { night_em: Math.max(0, Math.min(59, Math.trunc(body.night_em))) }
        : {}),
      ...(typeof body.latitude === 'number' ? { latitude: body.latitude } : {}),
      ...(typeof body.longitude === 'number' ? { longitude: body.longitude } : {}),
      ...(typeof body.altitude === 'number' ? { altitude: body.altitude } : {}),
      ...(typeof body.zonawaktu === 'number' ? { zonawaktu: body.zonawaktu } : {}),
      ...(typeof body.pcb_config === 'number' && body.pcb_config >= 1 && body.pcb_config <= 5
        ? { pcb_config: Math.trunc(body.pcb_config) }
        : {}),
      ...(typeof body.panel_width === 'number'
        ? { panel_width: Math.max(8, Math.min(255, Math.trunc(body.panel_width))) }
        : {}),
      ...(typeof body.panel_height === 'number'
        ? { panel_height: Math.max(8, Math.min(255, Math.trunc(body.panel_height))) }
        : {}),
      ...(typeof body.panel_cols === 'number'
        ? { panel_cols: Math.max(1, Math.min(6, Math.trunc(body.panel_cols))) }
        : {}),
      ...(typeof body.panel_rows === 'number'
        ? { panel_rows: Math.max(1, Math.min(6, Math.trunc(body.panel_rows))) }
        : {}),
      ...(typeof body.panel_count === 'number'
        ? { panel_count: Math.max(1, Math.min(36, Math.trunc(body.panel_count))) }
        : {}),
      ...(typeof body.panel_scan === 'number'
        ? { panel_scan: Math.max(0, Math.min(4, Math.trunc(body.panel_scan))) }
        : {}),
      ...(typeof body.panel_driver === 'number'
        ? { panel_driver: Math.max(0, Math.min(3, Math.trunc(body.panel_driver))) }
        : {}),
      ...(typeof body.panel_chain === 'number'
        ? { panel_chain: Math.max(0, Math.min(8, Math.trunc(body.panel_chain))) }
        : {}),
      ...(sanitizedPins && Object.keys(sanitizedPins).length > 0 ? { pins: sanitizedPins } : {}),
      ...(sanitizedAudio ? { audio: sanitizedAudio } : {}),
      ...(sanitizedTemaWarna ? { tema_warna: sanitizedTemaWarna } : {}),
      ...(typeof body.cloud_url === 'string' && body.cloud_url.trim().length > 0
        ? { cloud_url: body.cloud_url.trim().slice(0, 127) }
        : {}),
      ...(typeof body.auto_ota === 'number' ? { auto_ota: body.auto_ota === 1 ? 1 : 0 } : {}),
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
        (l) =>
          l.ownerUserId === actor.userId &&
          !l.revoked &&
          (!deviceId || l.deviceId.toUpperCase() === deviceId),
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
    store.scheduleSave();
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

  // Daftarkan seluruh rute khusus Super Admin dari modul terpisah
  daftarRuteAdmin(app, store, requireAuth, handleFirmwareUpload);

  // --- Penyajian Berkas Statis Frontend SPA (dengan cache optimal) ---
  if (frontendDistDir && fs.existsSync(frontendDistDir)) {
    const assetsDir = path.join(frontendDistDir, 'assets');
    if (fs.existsSync(assetsDir)) {
      app.use('/assets', express.static(assetsDir, { maxAge: '7d', immutable: true }));
    }
    app.use(express.static(frontendDistDir, { index: false }));
    app.get('*', (req, res, next) => {
      if (req.path.startsWith('/api/')) return next();
      res.setHeader('Cache-Control', 'no-cache');
      res.sendFile(path.join(frontendDistDir, 'index.html'));
    });
  }

  return app;
}
