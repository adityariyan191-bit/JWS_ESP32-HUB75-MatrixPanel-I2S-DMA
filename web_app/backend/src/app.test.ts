import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createApp } from './app.js';
import { PortalStore } from './store.js';

test('API backend mendukung RBAC 3 peran, lisensi HMAC, alur DRAFT->PUBLISHED, dorong konfigurasi, dan domain', async () => {
  const tmpDir = await fsp.mkdtemp(path.join(os.tmpdir(), 'jws-portal-test-'));
  const store = new PortalStore(tmpDir);
  await store.init();
  const app = createApp(store);
  const server = app.listen(0, '127.0.0.1');
  await new Promise<void>((resolve) => server.once('listening', () => resolve()));
  const address = server.address();
  assert(address && typeof address === 'object');
  const baseUrl = `http://127.0.0.1:${address.port}`;

  try {
    // 1. Masuk gagal dengan sandi salah, berhasil untuk Super Admin
    const badLogin = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'admin@aljannah.id', password: 'wrong' }),
    });
    assert.equal(badLogin.status, 401);

    const loginRes = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'admin@aljannah.id', password: 'admin1234' }),
    });
    assert.equal(loginRes.status, 200);
    const { token: adminToken } = (await loginRes.json()) as { token: string };

    // 2. Daftar mandiri Pelanggan + penegakan RBAC 403
    const custReg = await fetch(`${baseUrl}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: 'Takmir Masjid', email: 'takmir@masjid.id', password: 'secret123' }),
    });
    assert.equal(custReg.status, 201);
    const { token: custToken, user: custUser } = (await custReg.json()) as {
      token: string;
      user: { id: string; role: string; licenseQuota: number };
    };
    assert.equal(custUser.role, 'CUSTOMER');
    assert.equal(custUser.licenseQuota, 0);

    // Customer ditolak upload firmware dan akses daftar user admin
    const custForbidden = await fetch(`${baseUrl}/api/admin/users`, {
      headers: { Authorization: `Bearer ${custToken}` },
    });
    assert.equal(custForbidden.status, 403);

    const progFormDenied = new FormData();
    progFormDenied.append('version', 'v1.5.0');
    const custUploadDenied = await fetch(`${baseUrl}/api/programmer/firmware`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${custToken}` },
      body: progFormDenied,
    });
    assert.equal(custUploadDenied.status, 403);

    // 3. Programmer masuk + unggah firmware DRAFT -> tersembunyi dari Pelanggan sampai Admin terbitkan (PUBLISHED)
    const progLogin = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'programmer@aljannah.id', password: 'prog1234' }),
    });
    assert.equal(progLogin.status, 200);
    const { token: progToken } = (await progLogin.json()) as { token: string };

    // Tolak berkas firmware palsu yang tidak diawali magic header ESP32 (0xE9)
    const invalidForm = new FormData();
    invalidForm.append('version', 'v1.5.0');
    invalidForm.append('file', new Blob([Buffer.from('NOT-AN-ESP32-BINARY-HEADER-INVALID-BYTES')]), 'palsu.bin');
    const invalidRes = await fetch(`${baseUrl}/api/programmer/firmware`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${progToken}` },
      body: invalidForm,
    });
    assert.equal(invalidRes.status, 400);

    const draftFwBytes = Buffer.concat([
      Buffer.from([0xe9, 0x04, 0x02, 0x20]),
      Buffer.from('ESP32-VALID-FIRMWARE-PAYLOAD-TEST-64B-SECRET-IMAGE'),
    ]);
    const progForm = new FormData();
    progForm.append('version', 'v1.5.0');
    progForm.append('versionCode', '150');
    progForm.append('pcbType', '2');
    progForm.append('minLicensedTier', 'PRO');
    progForm.append('file', new Blob([draftFwBytes]), 'jws_v1.5.0.bin');
    const draftRes = await fetch(`${baseUrl}/api/programmer/firmware`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${progToken}` },
      body: progForm,
    });
    assert.equal(draftRes.status, 201);
    const { firmware: draftFw } = (await draftRes.json()) as {
      firmware: { id: string; status: string; fileName: string; storedName: string; createdAt: string; publishedAt?: string };
    };
    assert.equal(draftFw.status, 'DRAFT');
    assert.equal(draftFw.fileName, 'jws_v1.5.0.jwspkg');
    assert.ok(draftFw.storedName.endsWith('.jwspkg'));
    assert.ok(Date.parse(draftFw.createdAt) > 0);
    assert.equal(draftFw.publishedAt, undefined);

    // Manifes publik/Pelanggan belum boleh melihat status DRAFT
    const custFwListBefore = await fetch(`${baseUrl}/api/customer/firmwares`, {
      headers: { Authorization: `Bearer ${custToken}` },
    });
    const { firmwares: fwsBefore } = (await custFwListBefore.json()) as { firmwares: unknown[] };
    assert.equal(fwsBefore.length, 0);

    // Super Admin publish DRAFT -> PUBLISHED
    const pubRes = await fetch(`${baseUrl}/api/admin/firmware/${draftFw.id}/status`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${adminToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ status: 'PUBLISHED' }),
    });
    assert.equal(pubRes.status, 200);
    const { firmware: pubFw } = (await pubRes.json()) as {
      firmware: { status: string; publishedAt?: string };
    };
    assert.equal(pubFw.status, 'PUBLISHED');
    assert.ok(pubFw.publishedAt && Date.parse(pubFw.publishedAt) > 0);

    // 4. Pelanggan kuota 0 DILARANG terbit lisensi sendiri; baru diizinkan setelah Admin memberi kuota
    const devRegDenied = await fetch(`${baseUrl}/api/customer/devices`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${custToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ deviceId: 'JWS-A4CF12-89B0', deviceName: 'Masjid Al-Jannah', tier: 'PRO' }),
    });
    assert.equal(devRegDenied.status, 403);

    const quotaRes = await fetch(`${baseUrl}/api/admin/users/${custUser.id}`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adminToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ licenseQuota: 1 }),
    });
    assert.equal(quotaRes.status, 200);

    const devReg = await fetch(`${baseUrl}/api/customer/devices`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${custToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        deviceId: 'JWS-A4CF12-89B0',
        deviceName: 'Masjid Al-Jannah',
        tier: 'PRO',
        panelWidth: 64,
        panelHeight: 32,
        panelCols: 2,
        panelRows: 1,
        licenseEpoch: 1,
      }),
    });
    assert.equal(devReg.status, 201);
    const { license } = (await devReg.json()) as {
      license: { activationCode: string; defaultApSsid?: string; defaultApPassword?: string };
    };
    assert.match(license.activationCode, /^JWS2\.P\.64x32\.2x1\.1\.[A-Za-z0-9_-]{86}$/);
    assert.equal(license.defaultApSsid, 'Msj Al-Jannah_JWS-A4CF12-89B0');
    assert.match(license.defaultApPassword || '', /^JWS@[0-9A-F]{8}$/);

    // Verifikasi tanda tangan ECDSA P-256 kode lisensi terikat panel hanya bermodal Public Key
    const pubKeyObj = crypto.createPublicKey(store.snapshot.licensePrivateKeyPem);
    const sigBytes = Buffer.from(license.activationCode.split('.')[5], 'base64url');
    assert.equal(sigBytes.length, 64);
    assert.equal(
      crypto.verify(
        'sha256',
        Buffer.from('JWS-LIC2:JWS-A4CF12-89B0:PRO:64x32:2x1:1'),
        { key: pubKeyObj, dsaEncoding: 'ieee-p1363' },
        sigBytes,
      ),
      true,
    );

    // Ganti panel saat kuota Customer=1 ditolak 403 karena wajib memotong kuota baru (Aturan 2A)
    const switchFail = await fetch(`${baseUrl}/api/customer/devices`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${custToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        deviceId: 'JWS-A4CF12-89B0',
        deviceName: 'Masjid Al-Jannah',
        tier: 'PRO',
        panelWidth: 64,
        panelHeight: 32,
        panelCols: 3,
        panelRows: 1,
        licenseEpoch: 2,
      }),
    });
    assert.equal(switchFail.status, 403);

    // Parameter panel/epoch lama tidak cocok dengan lisensi lain menolak kode lama di /api/device/status
    const mismatchStatus = (await (
      await fetch(`${baseUrl}/api/device/status?id=JWS-A4CF12-89B0&pw=64&ph=32&pc=2&pr=1&ep=2`)
    ).json()) as { licensed: boolean; revoked: boolean };
    assert.equal(mismatchStatus.licensed, false);
    assert.equal(mismatchStatus.revoked, true);

    // Query anonim ke /api/device/status TIDAK membocorkan activationCode; wajib X-JWS-Proof
    const anonStatus = (await (await fetch(`${baseUrl}/api/device/status?id=JWS-A4CF12-89B0`)).json()) as {
      licensed: boolean;
      activationCode: string | null;
    };
    assert.equal(anonStatus.licensed, true);
    assert.equal(anonStatus.activationCode, null);

    const devProof = store.computeDeviceSyncProof('JWS-A4CF12-89B0');
    const statusRes = await fetch(`${baseUrl}/api/device/status?id=JWS-A4CF12-89B0`, {
      headers: { 'X-JWS-Proof': devProof },
    });
    const statusJson = (await statusRes.json()) as { licensed: boolean; activationCode: string };
    assert.equal(statusJson.licensed, true);
    assert.equal(statusJson.activationCode, license.activationCode);

    // Download firmware publik anonim ditolak 401
    const anonDl = await fetch(`${baseUrl}/api/public/download/firmware/${draftFw.id}`);
    assert.equal(anonDl.status, 401);

    // Perangkat tak berlisensi atau tanpa proof ditolak 403 di /api/firmware/check
    const unregCheck = await fetch(`${baseUrl}/api/firmware/check?device_id=JWS-UNKNOWN-0001`);
    assert.equal(unregCheck.status, 403);
    const noProofCheck = await fetch(`${baseUrl}/api/firmware/check?device_id=JWS-A4CF12-89B0&current_version=140`);
    assert.equal(noProofCheck.status, 403);

    // Filter ketat PCB: rilis khusus pcb=2 TIDAK boleh dikirim ke perangkat pcb=1
    const wrongPcbCheck = await fetch(
      `${baseUrl}/api/firmware/check?device_id=JWS-A4CF12-89B0&current_version=140&pcb=1`,
      { headers: { 'X-JWS-Proof': devProof } },
    );
    assert.equal(wrongPcbCheck.status, 404);
    const pubManifest = (await (await fetch(`${baseUrl}/api/public/manifest`)).json()) as {
      latestFirmwareByPcb?: Record<string, { pcbType: string; version: string } | null>;
    };
    assert.equal(pubManifest.latestFirmwareByPcb?.['2']?.version, 'v1.5.0');
    assert.equal(pubManifest.latestFirmwareByPcb?.['1'], null);

    // Perangkat berlisensi aktif + proof sah mendapat URL OTA & kapsul JWSPKG02 bertanda tangan ECDSA P-256
    const licCheck = await fetch(`${baseUrl}/api/firmware/check?device_id=JWS-A4CF12-89B0&current_version=140&pcb=2`, {
      headers: { 'X-JWS-Proof': devProof },
    });
    assert.equal(licCheck.status, 200);
    const licCheckJson = (await licCheck.json()) as { updateAvailable: boolean; url: string };
    assert.equal(licCheckJson.updateAvailable, true);
    const signedDl = await fetch(licCheckJson.url);
    assert.equal(signedDl.status, 200);
    const capsuleBuf = Buffer.from(await signedDl.arrayBuffer());
    assert.equal(capsuleBuf.subarray(0, 8).toString('ascii'), 'JWSPKG02');
    assert.equal(capsuleBuf.includes(Buffer.from('ESP32-VALID-FIRMWARE')), false);
    assert.equal(capsuleBuf.length, 64 + draftFwBytes.length + 96);

    // Verifikasi ECDSA P-256, plaintext SHA-256, dan dekripsi AES-256-CTR identik dengan ESP32
    const verCode = capsuleBuf.readUInt32LE(8);
    const pcbMask = capsuleBuf.readUInt8(12);
    const pSize = capsuleBuf.readUInt32LE(16);
    const iv = capsuleBuf.subarray(20, 36);
    const encPayload = capsuleBuf.subarray(64, 64 + pSize);
    const plainSha = capsuleBuf.subarray(64 + pSize, 64 + pSize + 32);
    const ecdsaSig = capsuleBuf.subarray(64 + pSize + 32, 64 + pSize + 96);
    assert.equal(verCode, 150);
    assert.equal(pcbMask, 2);
    assert.equal(pSize, draftFwBytes.length);
    assert.equal(
      crypto.verify(
        'sha256',
        capsuleBuf.subarray(0, 64 + pSize + 32),
        { key: pubKeyObj, dsaEncoding: 'ieee-p1363' },
        ecdsaSig,
      ),
      true,
    );
    const encKey = crypto.createHash('sha256').update(`JWS-OTA2:${store.snapshot.otaEncSecret}`).digest();
    const decipher = crypto.createDecipheriv('aes-256-ctr', encKey, iv);
    const decryptedBin = Buffer.concat([decipher.update(encPayload), decipher.final()]);
    assert.equal(Buffer.compare(decryptedBin, draftFwBytes), 0);
    assert.equal(Buffer.compare(crypto.createHash('sha256').update(decryptedBin).digest(), plainSha), 0);

    // Endpoint customer juga mengembalikan kapsul JWSPKG02 identik untuk Aplikasi Android
    const dlBin = await fetch(
      `${baseUrl}/api/customer/firmware/${draftFw.id}/download?deviceId=JWS-A4CF12-89B0`,
      { headers: { Authorization: `Bearer ${custToken}` } },
    );
    assert.equal(dlBin.status, 200);
    assert.equal(Buffer.compare(Buffer.from(await dlBin.arrayBuffer()), capsuleBuf), 0);

    // Pencabutan lisensi memblokir status aktivasi & unduhan firmware
    const revRes = await fetch(`${baseUrl}/api/admin/licenses/JWS-A4CF12-89B0/revoke`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${adminToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ revoked: true }),
    });
    assert.equal(revRes.status, 200);
    const revStatus = await (
      await fetch(`${baseUrl}/api/device/status?id=JWS-A4CF12-89B0`, {
        headers: { 'X-JWS-Proof': devProof },
      })
    ).json() as {
      licensed: boolean;
      activationCode: string | null;
    };
    assert.equal(revStatus.licensed, false);
    assert.equal(revStatus.activationCode, null);
    assert.equal((await fetch(licCheckJson.url)).status, 403);

    // Pulihkan kembali sebelum uji kirim konfigurasi Pelanggan
    await fetch(`${baseUrl}/api/admin/licenses/JWS-A4CF12-89B0/revoke`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${adminToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ revoked: false }),
    });

    // 5. Pelanggan dorong konfigurasi JWS (termasuk hardware + pins) ke antrean STA -> ESP32 ack
    const cfgBadPin = await fetch(`${baseUrl}/api/customer/devices/JWS-A4CF12-89B0/config`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${custToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ pcb_config: 5, pins: { r1: 6 } }),
    });
    assert.equal(cfgBadPin.status, 400);

    const cfgPush = await fetch(`${baseUrl}/api/customer/devices/JWS-A4CF12-89B0/config`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${custToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        n_masjid: 'MASJID AL-JANNAH PUSAT',
        iqom1: 12,
        display_mode: 2,
        pcb_config: 5,
        pins: { r1: 2, switch_pin: 34 },
      }),
    });
    assert.equal(cfgPush.status, 200);

    const espSyncSpoof = await fetch(`${baseUrl}/api/public/device/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ deviceId: 'JWS-A4CF12-89B0', updatedBy: 'esp32', mode: 'STA' }),
    });
    assert.equal(espSyncSpoof.status, 403);

    const espSync1 = await fetch(`${baseUrl}/api/public/device/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-JWS-Proof': devProof },
      body: JSON.stringify({ deviceId: 'JWS-A4CF12-89B0', firmwareVersion: 'v1.6.0', mode: 'STA', updatedBy: 'esp32' }),
    });
    const syncBody1 = (await espSync1.json()) as {
      pendingConfig: { n_masjid: string; display_mode?: number; pcb_config?: number; configVersion: number } | null;
      license: { licensed: boolean; revoked: boolean; activationCode: string | null };
    };
    assert.equal(syncBody1.pendingConfig?.n_masjid, 'MASJID AL-JANNAH PUSAT');
    assert.equal(syncBody1.pendingConfig?.display_mode, 2);
    assert.equal(syncBody1.pendingConfig?.pcb_config, 5);
    assert.equal(syncBody1.license?.licensed, true);
    assert.equal(syncBody1.license?.activationCode, license.activationCode);

    // ESP32 mengirim ackConfigVersion -> antrean dibersihkan
    const espSync2 = await fetch(`${baseUrl}/api/public/device/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        deviceId: 'JWS-A4CF12-89B0',
        ackConfigVersion: syncBody1.pendingConfig!.configVersion,
      }),
    });
    const syncBody2 = (await espSync2.json()) as { pendingConfig: unknown };
    assert.equal(syncBody2.pendingConfig, null);

    // 6. Uji unggah APK + unduhan publik APK + Harga + Domain
    const apkForm = new FormData();
    apkForm.append('versionName', '1.1.0');
    apkForm.append('versionCode', '2');
    apkForm.append('file', new Blob([Buffer.from('FAKE-APK-ZIP')]), 'JWS_Al-JANNAH_v1.1.0.apk');
    const apkUpload = await fetch(`${baseUrl}/api/admin/app`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${adminToken}` },
      body: apkUploadHeaders(apkForm),
    });
    assert.equal(apkUpload.status, 201);

    // Unduhan APK publik via manifes & tautan latest.apk wajib terbuka tanpa login
    const manifestRes = await fetch(`${baseUrl}/api/public/manifest`);
    assert.equal(manifestRes.status, 200);
    const manifestJson = (await manifestRes.json()) as {
      latestApp: { versionName: string; downloadUrl: string } | null;
    };
    assert.equal(manifestJson.latestApp?.versionName, '1.1.0');

    const latestApkRes = await fetch(`${baseUrl}/api/public/download/app/latest.apk`);
    assert.equal(latestApkRes.status, 200);
    assert.ok(latestApkRes.headers.get('x-checksum-sha256'));
    assert.equal(Buffer.from(await latestApkRes.arrayBuffer()).toString(), 'FAKE-APK-ZIP');

    // 7. Super Admin mematikan user -> login & token aktif langsung ditolak 403; role lain dilarang
    const nonSuperDisable = await fetch(`${baseUrl}/api/admin/users/${custUser.id}`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${progToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ disabled: true }),
    });
    assert.equal(nonSuperDisable.status, 403);

    const disableSelf = await fetch(`${baseUrl}/api/admin/users/usr-super-admin`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adminToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ disabled: true }),
    });
    assert.equal(disableSelf.status, 400);

    const disableCust = await fetch(`${baseUrl}/api/admin/users/${custUser.id}`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adminToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ disabled: true }),
    });
    assert.equal(disableCust.status, 200);
    const disableCustJson = (await disableCust.json()) as { user: { disabled?: boolean } };
    assert.equal(disableCustJson.user.disabled, true);

    const custMeBlocked = await fetch(`${baseUrl}/api/auth/me`, {
      headers: { Authorization: `Bearer ${custToken}` },
    });
    assert.equal(custMeBlocked.status, 403);

    const custDevBlocked = await fetch(`${baseUrl}/api/customer/devices`, {
      headers: { Authorization: `Bearer ${custToken}` },
    });
    assert.equal(custDevBlocked.status, 403);

    const custLoginBlocked = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'takmir@masjid.id', password: 'secret123' }),
    });
    assert.equal(custLoginBlocked.status, 403);

    // Aktifkan kembali -> bisa login normal
    const enableCust = await fetch(`${baseUrl}/api/admin/users/${custUser.id}`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adminToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ disabled: false }),
    });
    assert.equal(enableCust.status, 200);
    const custLoginRestored = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'takmir@masjid.id', password: 'secret123' }),
    });
    assert.equal(custLoginRestored.status, 200);
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()));
    await fsp.rm(tmpDir, { recursive: true, force: true });
  }
});

function apkUploadHeaders(form: FormData) {
  return form;
}

test('pembatas laju autentikasi memblokir percobaan login berlebih dengan HTTP 429', async () => {
  const tmpDir = await fsp.mkdtemp(path.join(os.tmpdir(), 'jws-portal-rate-'));
  const store = new PortalStore(tmpDir);
  await store.init();
  const app = createApp(store);
  const server = app.listen(0, '127.0.0.1');
  await new Promise<void>((resolve) => server.once('listening', () => resolve()));
  const address = server.address();
  assert(address && typeof address === 'object');
  const baseUrl = `http://127.0.0.1:${address.port}`;

  try {
    let blockedStatus = 0;
    for (let i = 0; i < 28; i++) {
      const res = await fetch(`${baseUrl}/api/auth/login`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: 'admin@aljannah.id', password: 'salah' }),
      });
      if (res.status === 429) {
        blockedStatus = 429;
        break;
      }
    }
    assert.equal(blockedStatus, 429);
  } finally {
    await store.flushPendingSave().catch(() => {});
    await new Promise<void>((resolve) => server.close(() => resolve()));
    await fsp.rm(tmpDir, { recursive: true, force: true });
  }
});
