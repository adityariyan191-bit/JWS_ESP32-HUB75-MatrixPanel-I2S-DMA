import assert from 'node:assert/strict';
import test from 'node:test';
import { buildDefaultApSsid, checkCompatibility, compareSemver } from './index.js';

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
