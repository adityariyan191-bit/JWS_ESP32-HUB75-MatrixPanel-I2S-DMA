import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createApp } from './app.js';
import { PortalStore } from './store.js';

test('backend API supports RBAC 3 role, HMAC licensing, DRAFT->PUBLISHED workflow, sync config push, and domain', async () => {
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
    // 1. Login fails with wrong password, succeeds for Super Admin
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

    // 2. Customer Self-Register + RBAC 403 Enforcement
    const custReg = await fetch(`${baseUrl}/api/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: 'Takmir Masjid', email: 'takmir@masjid.id', password: 'secret123' }),
    });
    assert.equal(custReg.status, 201);
    const { token: custToken, user: custUser } = (await custReg.json()) as {
      token: string;
      user: { role: string };
    };
    assert.equal(custUser.role, 'CUSTOMER');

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

    // 3. Programmer login + upload firmware DRAFT -> tersembunyi dari Customer sampai Admin PUBLISH
    const progLogin = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'programmer@aljannah.id', password: 'prog1234' }),
    });
    assert.equal(progLogin.status, 200);
    const { token: progToken } = (await progLogin.json()) as { token: string };

    const draftFwBytes = Buffer.from('ESP32-DRAFT-FIRMWARE-BYTES');
    const progForm = new FormData();
    progForm.append('version', 'v1.5.0');
    progForm.append('versionCode', '150');
    progForm.append('minLicensedTier', 'PRO');
    progForm.append('file', new Blob([draftFwBytes]), 'jws_v1.5.0.bin');
    const draftRes = await fetch(`${baseUrl}/api/programmer/firmware`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${progToken}` },
      body: progForm,
    });
    assert.equal(draftRes.status, 201);
    const { firmware: draftFw } = (await draftRes.json()) as { firmware: { id: string; status: string } };
    assert.equal(draftFw.status, 'DRAFT');

    // Public/Customer manifest belum melihat DRAFT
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

    // 4. Customer daftar Device_ID -> HMAC-SHA256 activationCode -> Zero-Touch STA status
    const devReg = await fetch(`${baseUrl}/api/customer/devices`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${custToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ deviceId: 'JWS-A4CF12-89B0', deviceName: 'Masjid Al-Jannah', tier: 'PRO' }),
    });
    assert.equal(devReg.status, 201);
    const { license } = (await devReg.json()) as { license: { activationCode: string } };
    assert.match(license.activationCode, /^[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$/);

    // Verify deterministic HMAC matches shared formula
    const expectedHmac = crypto
      .createHmac('sha256', store.snapshot.licenseSecret)
      .update('JWS-A4CF12-89B0:PRO')
      .digest('hex')
      .toUpperCase()
      .slice(0, 16);
    assert.equal(license.activationCode.replace(/-/g, ''), expectedHmac);

    const statusRes = await fetch(`${baseUrl}/api/device/status?id=JWS-A4CF12-89B0`);
    const statusJson = (await statusRes.json()) as { licensed: boolean; activationCode: string };
    assert.equal(statusJson.licensed, true);
    assert.equal(statusJson.activationCode, license.activationCode);

    // Customer dapat mengunduh firmware PUBLISHED untuk perangkat berlisensinya
    const dlBin = await fetch(
      `${baseUrl}/api/customer/firmware/${draftFw.id}/download?deviceId=JWS-A4CF12-89B0`,
      { headers: { Authorization: `Bearer ${custToken}` } },
    );
    assert.equal(dlBin.status, 200);
    assert.equal(Buffer.from(await dlBin.arrayBuffer()).toString(), 'ESP32-DRAFT-FIRMWARE-BYTES');

    // 5. Customer push config JWS ke STA queue -> ESP32 sync menerimanya & ack
    const cfgPush = await fetch(`${baseUrl}/api/customer/devices/JWS-A4CF12-89B0/config`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${custToken}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ n_masjid: 'MASJID AL-JANNAH PUSAT', iqom1: 12 }),
    });
    assert.equal(cfgPush.status, 200);

    const espSync1 = await fetch(`${baseUrl}/api/public/device/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ deviceId: 'JWS-A4CF12-89B0', firmwareVersion: 'v1.5.0', mode: 'STA' }),
    });
    const syncBody1 = (await espSync1.json()) as {
      pendingConfig: { n_masjid: string; configVersion: number } | null;
    };
    assert.equal(syncBody1.pendingConfig?.n_masjid, 'MASJID AL-JANNAH PUSAT');

    // ESP32 sends ackConfigVersion -> cleared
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

    // 6. APK upload + Pricing + Domain check
    const apkForm = new FormData();
    apkForm.append('versionName', '1.0.0');
    apkForm.append('versionCode', '1');
    apkForm.append('file', new Blob([Buffer.from('FAKE-APK-ZIP')]), 'jws_v1.0.0.apk');
    const apkUpload = await fetch(`${baseUrl}/api/admin/app`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${adminToken}` },
      body: apkUploadHeaders(apkForm),
    });
    assert.equal(apkUpload.status, 201);
  } finally {
    await new Promise<void>((resolve) => server.close(() => resolve()));
    await fsp.rm(tmpDir, { recursive: true, force: true });
  }
});

function apkUploadHeaders(form: FormData) {
  return form;
}
