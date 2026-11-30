import assert from 'node:assert/strict';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { createApp } from './app.js';
import { PortalStore } from './store.js';

test('backend API supports auth, firmware/apk upload, download, sync, pricing, and domain config', async () => {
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
    // 1. Login fails with wrong password, succeeds with default
    const badLogin = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'admin@albarokah.id', password: 'wrong' }),
    });
    assert.equal(badLogin.status, 401);

    const loginRes = await fetch(`${baseUrl}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'admin@albarokah.id', password: 'admin1234' }),
    });
    assert.equal(loginRes.status, 200);
    const { token } = (await loginRes.json()) as { token: string };
    assert(token.length > 10);

    // 2. Upload Firmware .bin and Android .apk
    const fwForm = new FormData();
    fwForm.append('version', 'v1.4.0');
    fwForm.append('minAppVersion', '1.0.0');
    fwForm.append('changelog', 'Tambah Cloud OTA');
    fwForm.append('file', new Blob([Uint8Array.from([0xe9, 1, 2, 3, 4])]), 'firmware.bin');

    const fwUp = await fetch(`${baseUrl}/api/admin/firmware`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: fwForm,
    });
    assert.equal(fwUp.status, 201);

    const apkForm = new FormData();
    apkForm.append('versionName', '1.1.0');
    apkForm.append('versionCode', '2');
    apkForm.append('minFirmwareVersion', 'v1.3.0');
    apkForm.append('file', new Blob([Buffer.from('PK\x03\x04dummyapk')]), 'jws.apk');

    const apkUp = await fetch(`${baseUrl}/api/admin/app`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: apkForm,
    });
    assert.equal(apkUp.status, 201);

    // 3. Manifest & compact ESP32 endpoint + downloads
    const manifestRes = await fetch(`${baseUrl}/api/public/manifest`);
    const manifest = (await manifestRes.json()) as {
      latestFirmware: { version: string; downloadUrl: string };
      latestApp: { versionName: string; downloadUrl: string };
      compatibility: { compatible: boolean };
    };
    assert.equal(manifest.latestFirmware.version, 'v1.4.0');
    assert.equal(manifest.latestApp.versionName, '1.1.0');
    assert.equal(manifest.compatibility.compatible, true);

    const fwDl = await fetch(manifest.latestFirmware.downloadUrl);
    assert.equal(fwDl.status, 200);
    assert.equal((await fwDl.arrayBuffer()).byteLength, 5);

    // 4. Device cross-sync + pricing order + domain config
    const syncRes = await fetch(`${baseUrl}/api/public/device/sync`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        deviceId: 'JWS-TEST01',
        firmwareVersion: 'v1.3.0',
        appVersion: '1.0.0',
        updatedBy: 'android',
      }),
    });
    assert.equal(syncRes.status, 200);

    const orderRes = await fetch(`${baseUrl}/api/public/orders`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        customerName: 'Takmir Al-Barokah',
        mosqueName: 'Masjid Al-Barokah',
        phone: '08123456789',
        packageId: 'pkg-p5-indoor',
        panelCount: 3,
        moduleIds: ['mod-dfplayer'],
      }),
    });
    assert.equal(orderRes.status, 201);
    const orderData = (await orderRes.json()) as { order: { totalPriceIdr: number } };
    assert.equal(orderData.order.totalPriceIdr, 2450000 + 450000 + 185000);

    const domainRes = await fetch(`${baseUrl}/api/admin/domain`, {
      method: 'PUT',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ domain: 'ota.masjid.id', backendPort: 4100 }),
    });
    assert.equal(domainRes.status, 200);
    const domainJson = (await domainRes.json()) as { nginxConfig: string };
    assert(domainJson.nginxConfig.includes('server_name ota.masjid.id;'));
    assert(domainJson.nginxConfig.includes('proxy_pass http://127.0.0.1:4100;'));
  } finally {
    server.closeAllConnections();
    await new Promise<void>((resolve) => server.close(() => resolve()));
    if (fs.existsSync(tmpDir)) {
      await fsp.rm(tmpDir, { recursive: true, force: true });
    }
  }
});
