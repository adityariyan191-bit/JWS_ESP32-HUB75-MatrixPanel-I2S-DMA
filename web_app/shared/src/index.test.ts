import assert from 'node:assert/strict';
import test from 'node:test';
import { checkCompatibility, compareSemver } from './index.js';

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
