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

async function ambilHeadersAuth({ baseUrl, ciToken, adminEmail, adminPassword }) {
  const headersAuth = {};
  if (ciToken) {
    headersAuth['X-CI-Token'] = ciToken;
    return headersAuth;
  }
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
  return headersAuth;
}

async function verifikasiEndpointPublik(
  baseUrl,
  { meta, fwTargets, headersAuth, apkSha256, apkSize, expectApk, expectFw },
) {
  const resManifest = await fetch(`${baseUrl}/api/public/manifest`, {
    signal: AbortSignal.timeout(4000),
  });
  if (!resManifest.ok) {
    throw new Error(`Verifikasi manifes gagal di ${baseUrl}: HTTP ${resManifest.status}`);
  }
  const manifest = await resManifest.json();
  if (expectFw) {
    const topFw = manifest.latestFirmware;
    if (!topFw || topFw.version !== meta.fwVersion || topFw.versionCode !== meta.fwVersionCode) {
      throw new Error(
        `Manifes latestFirmware tidak sinkron: server=${topFw?.version ?? 'null'} (+${topFw?.versionCode ?? 0}), harapan=${meta.fwVersion} (+${meta.fwVersionCode})`,
      );
    }
    const byPcb = manifest.latestFirmwareByPcb || {};
    for (const target of fwTargets) {
      const entry = byPcb[target.pcbType];
      if (!entry || entry.version !== meta.fwVersion || entry.versionCode !== meta.fwVersionCode) {
        throw new Error(
          `Target PCB '${target.pcbType}' di manifes tertinggal (${entry?.version ?? 'null'} +${entry?.versionCode ?? 0} != ${meta.fwVersion} +${meta.fwVersionCode})`,
        );
      }
      const headFw = await fetch(`${baseUrl}/api/public/download/firmware/${entry.id}`, {
        method: 'HEAD',
        headers: headersAuth,
        signal: AbortSignal.timeout(4000),
      });
      if (!headFw.ok) {
        throw new Error(`Verifikasi HEAD kapsul ${target.label} gagal: HTTP ${headFw.status}`);
      }
      const fwLen = Number.parseInt(headFw.headers.get('content-length') || '0', 10);
      if (fwLen <= 0 || (entry.sizeBytes && fwLen !== entry.sizeBytes)) {
        throw new Error(`Ukuran kapsul ${target.label} tidak cocok (${fwLen} != ${entry.sizeBytes})`);
      }
    }
    console.log(
      `Manifes Firmware aktif terverifikasi: ${topFw.version} (kode ${topFw.versionCode})`,
    );
    const ringkas = ['all', '1', '2', '3', '4']
      .filter((k) => byPcb[k])
      .map((k) => `${k === 'all' ? 'ALL' : `PCB${k}`}=${byPcb[k].version}`)
      .join(', ');
    if (ringkas) console.log(`Manifes seluruh target PCB: ${ringkas}`);
  }
  if (expectApk) {
    const latestApp = manifest.latestApp;
    if (!latestApp) {
      throw new Error('Manifes tidak memuat latestApp setelah unggah APK.');
    }
    if (latestApp.versionName !== meta.appVerName || latestApp.versionCode !== meta.appVerCode) {
      throw new Error(
        `Versi latestApp tidak cocok (${latestApp.versionName}+${latestApp.versionCode} != ${meta.appVerName}+${meta.appVerCode}).`,
      );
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
  fwTargets,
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

  const prosesFw = !apkOnly && fwTargets.length > 0;
  const prosesApk = !fwOnly && fs.existsSync(apkPath);

  const byPcbMap = manifestSekarang?.latestFirmwareByPcb || {};
  const fwToUpload = prosesFw
    ? fwTargets.filter((t) => {
        if (force) return true;
        // Bandingkan masing-masing target secara ketat terhadap entry PCB sendiri (termasuk 'all')
        const cur = byPcbMap[t.pcbType]?.pcbType === t.pcbType ? byPcbMap[t.pcbType] : null;
        return !(cur?.version === meta.fwVersion && cur?.versionCode === meta.fwVersionCode);
      })
    : [];

  const apkSha256 = prosesApk ? await hitungSha256(apkPath) : '';
  const apkStat = prosesApk ? await fsp.stat(apkPath) : null;
  const apkSudahSama =
    !force &&
    manifestSekarang?.latestApp?.versionName === meta.appVerName &&
    manifestSekarang?.latestApp?.versionCode === meta.appVerCode &&
    manifestSekarang?.latestApp?.sha256 === apkSha256;

  const perluUnggahFw = fwToUpload.length > 0;
  const perluUnggahApk = prosesApk && !apkSudahSama;

  const headersAuth = await ambilHeadersAuth({
    baseUrl,
    ciToken,
    adminEmail,
    adminPassword,
  });

  if (perluUnggahFw || perluUnggahApk) {

    for (const fwTarget of fwToUpload) {
      const fwForm = new FormData();
      fwForm.append('version', meta.fwVersion);
      fwForm.append('versionCode', String(meta.fwVersionCode));
      fwForm.append('pcbType', fwTarget.pcbType);
      fwForm.append('minAppVersion', '1.0.0');
      fwForm.append('minLicensedTier', 'STD');
      fwForm.append('channel', 'Stable');
      fwForm.append(
        'changelog',
        `Rilis resmi firmware ${meta.fwVersion} (${fwTarget.label}) — Kapsul OTA ECDSA JWSPKG02`,
      );
      fwForm.append(
        'file',
        new Blob([await fsp.readFile(fwTarget.binPath)]),
        fwTarget.pcbType === 'all'
          ? `JWS_Al-JANNAH_FW_${meta.fwVersion}.bin`
          : `JWS_Al-JANNAH_FW_${meta.fwVersion}_${fwTarget.fileTag}.bin`,
      );
      const resFw = await fetch(`${baseUrl}/api/admin/firmware`, {
        method: 'POST',
        headers: headersAuth,
        body: fwForm,
      });
      if (!resFw.ok) throw new Error(`Unggah firmware (${fwTarget.label}) gagal: HTTP ${resFw.status}`);
      const bodyFw = await resFw.json();
      console.log(
        `Firmware terbit via HTTP [${fwTarget.label}]: ${bodyFw.firmware.version} (${bodyFw.firmware.fileName})`,
      );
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

  if (prosesFw && fwToUpload.length === 0) {
    console.log(`Firmware ${meta.fwVersion} untuk seluruh target PCB sudah terbit di ${baseUrl} (dilewati).`);
  }
  if (prosesApk && apkSudahSama) {
    console.log(`APK v${meta.appVerName} (+${meta.appVerCode}) sudah terbit di ${baseUrl} (dilewati).`);
  }

  await verifikasiEndpointPublik(baseUrl, {
    meta,
    fwTargets,
    headersAuth,
    apkSha256,
    apkSize: apkStat?.size ?? 0,
    expectApk: prosesApk,
    expectFw: prosesFw,
  });
}

async function terbitkanLokal({ dataDir, meta, apkPath, fwTargets, apkOnly, fwOnly, force }) {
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

  if (!apkOnly && fwTargets.length > 0) {
    for (const fwTarget of fwTargets) {
      const rawBin = await fsp.readFile(fwTarget.binPath);
      const packed = store.packageFirmwareCapsule(rawBin, {
        version: meta.fwVersion,
        versionCode: meta.fwVersionCode,
        pcbType: fwTarget.pcbType,
      });
      const sudahAda =
        !force &&
        store.snapshot.firmwares.some(
          (f) =>
            f.version === meta.fwVersion &&
            f.pcbType === fwTarget.pcbType &&
            f.sha256 === packed.sha256 &&
            f.status === 'PUBLISHED',
        );
      if (!sudahAda) {
        const storedName = `${Date.now()}-jws_${meta.fwVersion}_${fwTarget.fileTag}.jwspkg`;
        await fsp.writeFile(path.join(store.firmwareDir, storedName), packed.capsule);
        store.snapshot.firmwares.unshift({
          id: `fw-${crypto.randomBytes(5).toString('hex')}`,
          version: meta.fwVersion,
          versionCode: meta.fwVersionCode,
          hardwareVariant: 'ESP32_HUB75',
          pcbType: fwTarget.pcbType,
          minAppVersion: '1.0.0',
          minLicensedTier: 'STD',
          channel: 'Stable',
          status: 'PUBLISHED',
          uploadedBy: 'rilis-lokal@aljannah.id',
          changelog: `Rilis resmi firmware ${meta.fwVersion} (${fwTarget.label}) — Kapsul OTA ECDSA JWSPKG02`,
          fileName:
            fwTarget.pcbType === 'all'
              ? `JWS_Al-JANNAH_FW_${meta.fwVersion}.jwspkg`
              : `JWS_Al-JANNAH_FW_${meta.fwVersion}_${fwTarget.fileTag}.jwspkg`,
          storedName,
          sizeBytes: packed.sizeBytes,
          sha256: packed.sha256,
          downloads: 0,
          createdAt: new Date().toISOString(),
          publishedAt: new Date().toISOString(),
        });
        console.log(
          `Firmware kapsul .jwspkg tersimpan [${fwTarget.label}]: ${meta.fwVersion} (${packed.sizeBytes} byte)`,
        );
      } else {
        console.log(`Firmware ${meta.fwVersion} (${fwTarget.label}) dengan SHA-256 sama sudah PUBLISHED.`);
      }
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

function kumpulkanTargetFirmware(pcbFilter) {
  // Seluruh 5 target wajib ikut terbit agar rilis 'all' (Universal) & PCB 1..4 selalu seragam versinya
  const daftarPcb = [
    { pcbType: '1', fileTag: 'PCB_A', label: 'PCB A Microten', binPath: path.join(repoRoot, '.pio', 'build', 'pcb_a', 'firmware.bin') },
    { pcbType: '2', fileTag: 'PCB_B', label: 'PCB B Hijau', binPath: path.join(repoRoot, '.pio', 'build', 'pcb_b', 'firmware.bin') },
    { pcbType: '3', fileTag: 'PCB_C', label: 'PCB C', binPath: path.join(repoRoot, '.pio', 'build', 'pcb_c', 'firmware.bin') },
    { pcbType: '4', fileTag: 'PCB_D', label: 'PCB D', binPath: path.join(repoRoot, '.pio', 'build', 'pcb_d', 'firmware.bin') },
    { pcbType: 'all', fileTag: 'Universal', label: 'Semua PCB (Universal)', binPath: path.join(repoRoot, '.pio', 'build', 'esp32doit-devkit-v1', 'firmware.bin') },
  ];
  let aktif = daftarPcb.filter((item) => fs.existsSync(item.binPath));
  if (pcbFilter) {
    aktif = aktif.filter((item) => item.pcbType === pcbFilter);
  }
  return { aktif, hilang: daftarPcb.filter((item) => !fs.existsSync(item.binPath)) };
}

async function jalankan() {
  const arg = bacaArgumen();
  const apkOnly = arg['apk-only'] === 'true';
  const fwOnly = arg['fw-only'] === 'true';
  const force = arg.force === 'true';
  const pcbFilter = arg.pcb ? String(arg.pcb).trim() : '';
  const meta = bacaMetadataVersi();
  const apkPath = path.join(repoRoot, 'Android_app', 'build', 'app', 'outputs', 'flutter-apk', 'app-release.apk');
  const { aktif: fwTargets, hilang: fwHilang } = kumpulkanTargetFirmware(pcbFilter);

  if (!fwOnly && !fs.existsSync(apkPath)) {
    throw new Error(`APK belum dibangun di ${apkPath}. Jalankan flutter build apk --release dulu.`);
  }
  if (!apkOnly && !pcbFilter && fwHilang.length > 0) {
    const daftar = fwHilang.map((x) => `${x.label} (${x.binPath})`).join(', ');
    throw new Error(
      `Build firmware belum lengkap! Jalankan 'pio run -e esp32doit-devkit-v1 -e pcb_a -e pcb_b -e pcb_c -e pcb_d'. Hilang: ${daftar}`,
    );
  }
  if (fwOnly && fwTargets.length === 0) {
    throw new Error('Firmware belum dikompilasi. Jalankan pio run -e esp32doit-devkit-v1 -e pcb_a -e pcb_b -e pcb_c -e pcb_d dulu.');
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
      fwTargets,
      apkOnly,
      fwOnly,
      force,
    });
    return;
  }

  const dataDir = arg.dataDir || process.env.DATA_DIR || path.join(webRoot, 'data');
  await terbitkanLokal({ dataDir, meta, apkPath, fwTargets, apkOnly, fwOnly, force });
}

jalankan().catch((err) => {
  console.error(err);
  process.exit(1);
});
