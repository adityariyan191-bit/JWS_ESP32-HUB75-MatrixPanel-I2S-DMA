// Skrip untuk menerbitkan biner Android (.apk) & Firmware ESP32 (.bin) ke Portal Web JWS Al-JANNAH
import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const webRoot = path.resolve(__dirname, '..');
const repoRoot = path.resolve(webRoot, '..');

function bacaArgumen() {
  const hasil = {};
  for (let i = 2; i < process.argv.length; i++) {
    const arg = process.argv[i];
    if (arg.startsWith('--') && i + 1 < process.argv.length && !process.argv[i + 1].startsWith('--')) {
      hasil[arg.slice(2)] = process.argv[++i];
    } else if (arg.startsWith('--')) {
      hasil[arg.slice(2)] = 'true';
    }
  }
  return hasil;
}

function hitungSha256(filePath) {
  return new Promise((resolve, reject) => {
    const hash = crypto.createHash('sha256');
    const stream = fs.createReadStream(filePath);
    stream.on('data', (chunk) => hash.update(chunk));
    stream.on('end', () => resolve(hash.digest('hex')));
    stream.on('error', reject);
  });
}

function bacaMetadataVersi() {
  const pubspecPath = path.join(repoRoot, 'Android_app', 'pubspec.yaml');
  const pubspec = fs.readFileSync(pubspecPath, 'utf8');
  const rawAppVer = pubspec.match(/^version:\s*(.+)$/m)?.[1]?.trim() || '1.0.0+1';
  const [appVerName, appVerCodeStr] = rawAppVer.split('+');
  const appVerCode = Number.parseInt(appVerCodeStr || '1', 10) || 1;

  const configPath = path.join(repoRoot, 'lib', 'Jws_Masjid', 'config.h');
  const configH = fs.readFileSync(configPath, 'utf8');
  const fwVersion = configH.match(/#define\s+FIRMWARE_VERSION\s+"([^"]+)"/)?.[1] || 'v1.5.0';
  const fwVersionCode = Number.parseInt(
    configH.match(/#define\s+FIRMWARE_VERSION_CODE\s+([0-9]+)/)?.[1] || '150',
    10,
  );

  return { appVerName, appVerCode, fwVersion, fwVersionCode };
}

async function cekPortalAktif(baseUrl) {
  try {
    const res = await fetch(`${baseUrl}/api/health`, {
      signal: AbortSignal.timeout(1500),
    });
    return res.ok;
  } catch {
    return false;
  }
}

async function verifikasiEndpointPublik(baseUrl, { apkSha256, apkSize, expectApk, expectFw }) {
  const resManifest = await fetch(`${baseUrl}/api/public/manifest`, {
    signal: AbortSignal.timeout(4000),
  });
  if (!resManifest.ok) {
    throw new Error(`Verifikasi manifes gagal di ${baseUrl}: HTTP ${resManifest.status}`);
  }
  const manifest = await resManifest.json();
  if (expectFw && manifest.latestFirmware) {
    console.log(
      `Manifes Firmware aktif: ${manifest.latestFirmware.version} (kode ${manifest.latestFirmware.versionCode})`,
    );
  }
  if (expectApk) {
    const latestApp = manifest.latestApp;
    if (!latestApp) {
      throw new Error('Manifes tidak memuat latestApp setelah unggah APK.');
    }
    if (apkSha256 && latestApp.sha256 !== apkSha256) {
      throw new Error(`SHA-256 latestApp tidak cocok (${latestApp.sha256} != ${apkSha256}).`);
    }
    const resHead = await fetch(`${baseUrl}/api/public/download/app/latest.apk`, {
      method: 'HEAD',
      signal: AbortSignal.timeout(4000),
    });
    if (!resHead.ok) {
      throw new Error(`Verifikasi HEAD latest.apk gagal: HTTP ${resHead.status}`);
    }
    const len = Number.parseInt(resHead.headers.get('content-length') || '0', 10);
    if (apkSize && len !== apkSize) {
      throw new Error(`Ukuran latest.apk tidak cocok (${len} != ${apkSize}).`);
    }
    console.log(
      `Manifes & OTA APK terverifikasi: v${latestApp.versionName} (+${latestApp.versionCode}) -> ${baseUrl}/api/public/download/app/latest.apk (${len} byte)`,
    );
  }
}

async function terbitkanKeHttp({
  baseUrl,
  ciToken,
  adminEmail,
  adminPassword,
  meta,
  apkPath,
  fwPath,
  apkOnly,
  fwOnly,
  force,
}) {
  // Ambil manifes saat ini agar biner identik tidak diunggah berulang kali
  let manifestSekarang = null;
  try {
    const resM = await fetch(`${baseUrl}/api/public/manifest`, { signal: AbortSignal.timeout(3000) });
    if (resM.ok) manifestSekarang = await resM.json();
  } catch {
    manifestSekarang = null;
  }

  const prosesFw = !apkOnly && fs.existsSync(fwPath);
  const prosesApk = !fwOnly && fs.existsSync(apkPath);

  const fwSudahSama =
    !force &&
    manifestSekarang?.latestFirmware?.version === meta.fwVersion &&
    manifestSekarang?.latestFirmware?.versionCode === meta.fwVersionCode;

  const apkSha256 = prosesApk ? await hitungSha256(apkPath) : '';
  const apkStat = prosesApk ? await fsp.stat(apkPath) : null;
  const apkSudahSama =
    !force &&
    manifestSekarang?.latestApp?.versionName === meta.appVerName &&
    manifestSekarang?.latestApp?.versionCode === meta.appVerCode &&
    manifestSekarang?.latestApp?.sha256 === apkSha256;

  const perluUnggahFw = prosesFw && !fwSudahSama;
  const perluUnggahApk = prosesApk && !apkSudahSama;

  if (perluUnggahFw || perluUnggahApk) {
    const headersAuth = {};
    if (ciToken) {
      headersAuth['X-CI-Token'] = ciToken;
    } else {
      const resLogin = await fetch(`${baseUrl}/api/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: adminEmail, password: adminPassword }),
      });
      if (!resLogin.ok) {
        throw new Error(`Login admin ke ${baseUrl} gagal: HTTP ${resLogin.status}`);
      }
      const { token } = await resLogin.json();
      headersAuth.Authorization = `Bearer ${token}`;
    }

    if (perluUnggahFw) {
      const fwForm = new FormData();
      fwForm.append('version', meta.fwVersion);
      fwForm.append('versionCode', String(meta.fwVersionCode));
      fwForm.append('pcbType', 'all');
      fwForm.append('minAppVersion', '1.0.0');
      fwForm.append('minLicensedTier', 'STD');
      fwForm.append('channel', 'Stable');
      fwForm.append(
        'changelog',
        `Rilis resmi firmware ${meta.fwVersion} (Kapsul OTA Terenkripsi & ECDSA JWSPKG02)`,
      );
      fwForm.append(
        'file',
        new Blob([await fsp.readFile(fwPath)]),
        `JWS_Al-JANNAH_FW_${meta.fwVersion}.bin`,
      );
      const resFw = await fetch(`${baseUrl}/api/admin/firmware`, {
        method: 'POST',
        headers: headersAuth,
        body: fwForm,
      });
      if (!resFw.ok) throw new Error(`Unggah firmware gagal: HTTP ${resFw.status}`);
      const bodyFw = await resFw.json();
      console.log(`Firmware terbit via HTTP: ${bodyFw.firmware.version} (${bodyFw.firmware.fileName})`);
    }

    if (perluUnggahApk) {
      const apkForm = new FormData();
      apkForm.append('versionName', meta.appVerName);
      apkForm.append('versionCode', String(meta.appVerCode));
      apkForm.append('minFirmwareVersion', meta.fwVersion);
      apkForm.append(
        'changelog',
        `Rilis aplikasi Android v${meta.appVerName}: penyederhanaan menu ikon, kendali WiFi lokal AP/STA, aktivasi HMAC, dan unduhan OTA Portal`,
      );
      apkForm.append(
        'file',
        new Blob([await fsp.readFile(apkPath)]),
        `JWS_Al-JANNAH_v${meta.appVerName}.apk`,
      );
      const resApk = await fetch(`${baseUrl}/api/admin/app`, {
        method: 'POST',
        headers: headersAuth,
        body: apkForm,
      });
      if (!resApk.ok) throw new Error(`Unggah APK gagal: HTTP ${resApk.status}`);
      const bodyApk = await resApk.json();
      console.log(`APK Android terbit via HTTP: v${bodyApk.app.versionName} (${bodyApk.app.fileName})`);
    }
  }

  if (prosesFw && fwSudahSama) {
    console.log(`Firmware ${meta.fwVersion} sudah terbit di ${baseUrl} (dilewati).`);
  }
  if (prosesApk && apkSudahSama) {
    console.log(`APK v${meta.appVerName} (+${meta.appVerCode}) sudah terbit di ${baseUrl} (dilewati).`);
  }

  await verifikasiEndpointPublik(baseUrl, {
    apkSha256,
    apkSize: apkStat?.size ?? 0,
    expectApk: prosesApk,
    expectFw: prosesFw,
  });
}

async function terbitkanLokal({ dataDir, meta, apkPath, fwPath, apkOnly, fwOnly, force }) {
  // Muat .env Portal lokal agar kunci ECDSA & OTA cocok dengan firmware ESP32
  const envPath = path.join(webRoot, '.env');
  if (fs.existsSync(envPath)) {
    for (const rawLine of fs.readFileSync(envPath, 'utf8').split(/\r?\n/)) {
      const line = rawLine.trim();
      if (!line || line.startsWith('#')) continue;
      const eq = line.indexOf('=');
      if (eq <= 0) continue;
      const k = line.slice(0, eq).trim();
      const v = line.slice(eq + 1).trim();
      if (process.env[k] === undefined) process.env[k] = v.replace(/\\n/g, '\n');
    }
  }
  const { PortalStore } = await import('../backend/dist/store.js');
  const store = new PortalStore(dataDir);
  await store.init();

  if (!apkOnly && fs.existsSync(fwPath)) {
    const rawBin = await fsp.readFile(fwPath);
    const packed = store.packageFirmwareCapsule(rawBin, {
      version: meta.fwVersion,
      versionCode: meta.fwVersionCode,
      pcbType: 'all',
    });
    const sudahAda =
      !force &&
      store.snapshot.firmwares.some(
        (f) => f.version === meta.fwVersion && f.sha256 === packed.sha256 && f.status === 'PUBLISHED',
      );
    if (!sudahAda) {
      const storedName = `${Date.now()}-jws_${meta.fwVersion}.jwspkg`;
      await fsp.writeFile(path.join(store.firmwareDir, storedName), packed.capsule);
      store.snapshot.firmwares.unshift({
        id: `fw-${crypto.randomBytes(5).toString('hex')}`,
        version: meta.fwVersion,
        versionCode: meta.fwVersionCode,
        hardwareVariant: 'ESP32_HUB75',
        pcbType: 'all',
        minAppVersion: '1.0.0',
        minLicensedTier: 'STD',
        channel: 'Stable',
        status: 'PUBLISHED',
        uploadedBy: 'rilis-lokal@aljannah.id',
        changelog: `Rilis resmi firmware ${meta.fwVersion} (Kapsul OTA Terenkripsi & ECDSA JWSPKG02)`,
        fileName: `JWS_Al-JANNAH_FW_${meta.fwVersion}.jwspkg`,
        storedName,
        sizeBytes: packed.sizeBytes,
        sha256: packed.sha256,
        downloads: 0,
        createdAt: new Date().toISOString(),
        publishedAt: new Date().toISOString(),
      });
      console.log(`Firmware kapsul .jwspkg tersimpan: ${meta.fwVersion} (${packed.sizeBytes} byte)`);
    } else {
      console.log(`Firmware ${meta.fwVersion} dengan SHA-256 sama sudah PUBLISHED.`);
    }
  }

  if (!fwOnly && fs.existsSync(apkPath)) {
    const sha256 = await hitungSha256(apkPath);
    const stat = await fsp.stat(apkPath);
    const sudahAda =
      !force &&
      store.snapshot.apps.some(
        (a) => a.versionName === meta.appVerName && a.versionCode === meta.appVerCode && a.sha256 === sha256,
      );
    if (!sudahAda) {
      const storedName = `${Date.now()}-jws_v${meta.appVerName}.apk`;
      await fsp.copyFile(apkPath, path.join(store.apkDir, storedName));
      store.snapshot.apps.unshift({
        id: `apk-${crypto.randomBytes(5).toString('hex')}`,
        versionName: meta.appVerName,
        versionCode: meta.appVerCode,
        minFirmwareVersion: meta.fwVersion,
        changelog: `Rilis aplikasi Android v${meta.appVerName}: penyederhanaan menu ikon, kendali WiFi lokal AP/STA, aktivasi HMAC, dan unduhan OTA Portal`,
        fileName: `JWS_Al-JANNAH_v${meta.appVerName}.apk`,
        storedName,
        sizeBytes: stat.size,
        sha256,
        downloads: 0,
        createdAt: new Date().toISOString(),
        publishedAt: new Date().toISOString(),
      });
      console.log(`APK Android lokal tersimpan: v${meta.appVerName} (+${meta.appVerCode}, ${stat.size} byte)`);
    } else {
      console.log(`APK v${meta.appVerName} dengan SHA-256 sama sudah terdaftar.`);
    }
  }

  await store.save();
}

async function jalankan() {
  const arg = bacaArgumen();
  const apkOnly = arg['apk-only'] === 'true';
  const fwOnly = arg['fw-only'] === 'true';
  const force = arg.force === 'true';
  const meta = bacaMetadataVersi();
  const apkPath = path.join(repoRoot, 'Android_app', 'build', 'app', 'outputs', 'flutter-apk', 'app-release.apk');
  const fwPath = path.join(repoRoot, '.pio', 'build', 'esp32doit-devkit-v1', 'firmware.bin');

  if (!fwOnly && !fs.existsSync(apkPath)) {
    throw new Error(`APK belum dibangun di ${apkPath}. Jalankan flutter build apk --release dulu.`);
  }
  if (fwOnly && !fs.existsSync(fwPath)) {
    throw new Error(`Firmware belum dikompilasi di ${fwPath}. Jalankan pio run dulu.`);
  }

  let portalUrl = arg.url || process.env.PORTAL_URL || '';
  if (!portalUrl && (await cekPortalAktif('http://127.0.0.1:4000'))) {
    portalUrl = 'http://127.0.0.1:4000';
  }

  if (portalUrl) {
    await terbitkanKeHttp({
      baseUrl: portalUrl.replace(/\/+$/, ''),
      ciToken: process.env.CI_PUBLISH_TOKEN || '',
      adminEmail: arg.email || process.env.ADMIN_EMAIL || 'admin@aljannah.id',
      adminPassword: arg.password || process.env.ADMIN_INITIAL_PASSWORD || 'admin1234',
      meta,
      apkPath,
      fwPath,
      apkOnly,
      fwOnly,
      force,
    });
    return;
  }

  const dataDir = arg.dataDir || process.env.DATA_DIR || path.join(webRoot, 'data');
  await terbitkanLokal({ dataDir, meta, apkPath, fwPath, apkOnly, fwOnly, force });
}

jalankan().catch((err) => {
  console.error(err);
  process.exit(1);
});
