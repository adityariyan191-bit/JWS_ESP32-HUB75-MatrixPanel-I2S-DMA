import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, '..', '..');

function read(rel) {
  return fs.readFileSync(path.join(repoRoot, rel), 'utf8');
}

const webHandler = read('lib/Jws_Masjid/WebHandler.cpp');
const firmwareConfig = read('lib/Jws_Masjid/config.h');
const flutterClient = read('Android_app/lib/services/jws_client.dart');
const flutterPubspec = read('Android_app/pubspec.yaml');
const sharedCode = read('web_app/shared/src/index.ts');

const requiredFirmwareEndpoints = [
  '/api/settings',
  '/api/system',
  '/api/info',
  '/api/ota',
  '/api/config/import',
  '/api/wifi/scan',
  '/api/wifi/config',
  '/api/wifi/mode',
  '/api/activate',
  '/api/audio',
  '/api/play',
  '/api/stop',
  '/api/volume',
  '/api/relay',
  '/api/cloud',
  '/api/cloud/ota',
  '/api/cloud/sync',
];

const firmwareBlueprintAliases = ['/api/scan', '/api/wifi', '/api/config'];
const missingBlueprintAliases = firmwareBlueprintAliases.filter((ep) => !webHandler.includes(ep));

const missingInFirmware = requiredFirmwareEndpoints.filter((ep) => !webHandler.includes(ep));
const missingInFlutter = requiredFirmwareEndpoints.filter((ep) => !flutterClient.includes(ep));

if (missingInFirmware.length || missingInFlutter.length || missingBlueprintAliases.length) {
  console.error('Ketidakcocokan kontrak protokol terdeteksi!');
  if (missingInFirmware.length) console.error('Belum ada di ESP32 WebHandler.cpp:', missingInFirmware);
  if (missingBlueprintAliases.length) console.error('Alias rute belum ada di WebHandler.cpp:', missingBlueprintAliases);
  if (missingInFlutter.length) console.error('Belum ada di Flutter jws_client.dart:', missingInFlutter);
  process.exit(1);
}

const fwVersionMatch = (firmwareConfig + '\n' + webHandler).match(/#define\s+FIRMWARE_VERSION\s+"([^"]+)"/g);
const latestFwVersion = fwVersionMatch?.at(-1)?.match(/"([^"]+)"/)?.[1] ?? 'unknown';
const appVersion = flutterPubspec.match(/^version:\s*(.+)$/m)?.[1]?.trim() ?? 'unknown';
const protoVersion = sharedCode.match(/PROTOCOL_VERSION\s*=\s*'([^']+)'/)?.[1] ?? 'unknown';

console.log(
  JSON.stringify(
    {
      status: 'SYNC_OK',
      protocolVersion: protoVersion,
      firmwareVersion: latestFwVersion,
      androidAppVersion: appVersion,
      checkedEndpoints: requiredFirmwareEndpoints.length,
    },
    null,
    2,
  ),
);
