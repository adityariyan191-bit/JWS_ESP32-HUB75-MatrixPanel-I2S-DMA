import assert from 'node:assert/strict';
import test from 'node:test';
import {
  buildDefaultApSsid,
  buildLatestFirmwareByPcb,
  checkCompatibility,
  compareSemver,
  isValidPcbTypeInput,
  parseRequestLisensiString,
  selectFirmwareForPcb,
} from './index.js';

test('parseRequestLisensiString mengurai format request aktivasi Android dengan benar', () => {
  const res = parseRequestLisensiString('jws-a4cf12-89b0|64x32|3x2|E4');
  assert.ok(res);
  assert.equal(res.deviceId, 'JWS-A4CF12-89B0');
  assert.equal(res.panelWidth, 64);
  assert.equal(res.panelHeight, 32);
  assert.equal(res.panelCols, 3);
  assert.equal(res.panelRows, 2);
  assert.equal(res.licenseEpoch, 4);
  assert.equal(parseRequestLisensiString('tidak-valid'), null);
});

test('compareSemver membandingkan versi semantik dengan benar', () => {
  assert.equal(compareSemver('v1.4.0', 'v1.3.0'), 1);
  assert.equal(compareSemver('1.0.0+1', '1.0.0'), 0);
  assert.equal(compareSemver('1.0.0', '1.2.0'), -1);
});

test('checkCompatibility menegakkan syarat minimum versi firmware dan aplikasi', () => {
  assert.equal(
    checkCompatibility({
      firmwareVersion: 'v1.4.0',
      appVersion: '1.0.0',
      minAppVersion: '1.0.0',
      minFirmwareVersion: 'v1.3.0',
    }).compatible,
    true,
  );
  assert.equal(
    checkCompatibility({
      firmwareVersion: 'v1.2.0',
      appVersion: '1.0.0',
      minFirmwareVersion: 'v1.3.0',
    }).compatible,
    false,
  );
});

test('buildDefaultApSsid menyusun SSID default dari nama masjid/mushola dan ID aktivasi', () => {
  const ssidMasjid = buildDefaultApSsid('MASJID AL-BAROKAH', 'jws-a4cf12-89b0');
  assert.equal(ssidMasjid, 'MSJ AL-BAROKAH_JWS-A4CF12-89B0');
  assert.ok(ssidMasjid.length <= 31);

  const ssidMushola = buildDefaultApSsid('Mushola Nurul Iman', 'JWS-123456-ABCD');
  assert.equal(ssidMushola, 'Msh Nurul Iman_JWS-123456-ABCD');
  assert.ok(ssidMushola.length <= 31);

  const ssidPendek = buildDefaultApSsid('Masjid Taqwa', 'JWS-A4CF12-89B0');
  assert.equal(ssidPendek, 'Masjid Taqwa_JWS-A4CF12-89B0');

  const ssidKosong = buildDefaultApSsid('', 'JWS-A4CF12-89B0');
  assert.equal(ssidKosong, 'MSJ AL-JANNAH_JWS-A4CF12-89B0');
});

test('selectFirmwareForPcb memilih PCB spesifik tanpa pernah fallback ke PCB lain', () => {
  const rilis = [
    { id: 'fw-b', pcbType: '2', version: 'v1.7.28' },
    { id: 'fw-all', pcbType: 'all', version: 'v1.7.20' },
  ];
  assert.equal(selectFirmwareForPcb(rilis, '2')?.id, 'fw-b');
  assert.equal(selectFirmwareForPcb(rilis, '1')?.id, 'fw-all');
  assert.equal(selectFirmwareForPcb([{ id: 'fw-b-only', pcbType: '2' }], '1'), null);

  const byPcb = buildLatestFirmwareByPcb(rilis);
  assert.equal(byPcb['2']?.id, 'fw-b');
  assert.equal(byPcb['1']?.id, 'fw-all');
  assert.equal(isValidPcbTypeInput('1'), true);
  assert.equal(isValidPcbTypeInput('99'), false);

  // Urutan array lama sebelum baru tetap wajib mengembalikan versionCode tertinggi
  const terbalik = [
    { id: 'fw-all-lama', pcbType: 'all', version: 'v1.7.27', versionCode: 197 },
    { id: 'fw-all-baru', pcbType: 'all', version: 'v1.7.32', versionCode: 202 },
    { id: 'fw-a-lama', pcbType: '1', version: 'v1.7.29', versionCode: 199 },
    { id: 'fw-a-baru', pcbType: '1', version: 'v1.7.32', versionCode: 202 },
  ];
  const indeksTertinggi = buildLatestFirmwareByPcb(terbalik);
  assert.equal(indeksTertinggi.all?.id, 'fw-all-baru');
  assert.equal(indeksTertinggi['1']?.id, 'fw-a-baru');
});
