export const PROTOCOL_VERSION = '2026.11';

export type PortalRole = 'CUSTOMER' | 'PROGRAMMER' | 'SUPER_ADMIN';
export type FirmwareReleaseStatus = 'DRAFT' | 'PUBLISHED' | 'DEPRECATED';
export type ReleaseChannel = 'Stable' | 'Beta' | 'VIP';
export type LicenseTier = 'STD' | 'PRO';

export interface PortalUser {
  id: string;
  name: string;
  email: string;
  role: PortalRole;
  licenseQuota: number;
  // Penanda akun dimatikan Super Admin agar tidak dapat login/memakai token aktif
  disabled?: boolean;
  createdAt: string;
}

export interface DeviceLicense {
  deviceId: string;
  ownerUserId: string;
  ownerEmail: string;
  deviceName: string;
  tier: LicenseTier;
  activationCode: string;
  panelWidth?: number;
  panelHeight?: number;
  panelCols?: number;
  panelRows?: number;
  licenseEpoch?: number;
  defaultApSsid?: string;
  defaultApPassword?: string;
  revoked: boolean;
  hardwareVariant: string;
  createdAt: string;
}

export type JwsPinoutMap = Record<string, number>;

export interface PendingJwsConfig {
  n_masjid?: string;
  info1?: string;
  info2?: string;
  info3?: string;
  teks_sholat?: string;
  teks_jumat?: string;
  jumat_legi?: string;
  jumat_pahing?: string;
  jumat_pon?: string;
  jumat_wage?: string;
  jumat_kliwon?: string;
  teks_kas?: string;
  iqom1?: number;
  iqom4?: number;
  iqom5?: number;
  iqom6?: number;
  iqom7?: number;
  kecerahan?: number;
  display_mode?: number;
  auto_mode_sec?: number;
  night_en?: number;
  night_sh?: number;
  night_sm?: number;
  night_eh?: number;
  night_em?: number;
  latitude?: number;
  longitude?: number;
  altitude?: number;
  zonawaktu?: number;
  pcb_config?: number;
  panel_width?: number;
  panel_height?: number;
  panel_cols?: number;
  panel_rows?: number;
  panel_count?: number;
  panel_scan?: number;
  panel_driver?: number;
  panel_chain?: number;
  pins?: JwsPinoutMap;
  cloud_url?: string;
  auto_ota?: number;
  audio?: Record<string, number>;
  tema_warna?: Record<string, { m: number; c: number; d: number }>;
  configVersion: number;
  updatedAt: string;
}

export interface FirmwareRelease {
  id: string;
  version: string;
  versionCode: number;
  hardwareVariant: string;
  pcbType: string; // 'all' (semua PCB) atau '1' | '2' | '3' | '4'
  minAppVersion: string;
  minLicensedTier: LicenseTier;
  channel?: ReleaseChannel;
  status: FirmwareReleaseStatus;
  uploadedBy: string;
  changelog: string;
  fileName: string;
  storedName: string;
  sizeBytes: number;
  sha256: string;
  downloads: number;
  createdAt: string;
  publishedAt?: string;
}

export interface AppRelease {
  id: string;
  versionName: string;
  versionCode: number;
  minFirmwareVersion: string;
  changelog: string;
  fileName: string;
  storedName: string;
  sizeBytes: number;
  sha256: string;
  downloads: number;
  createdAt: string;
  publishedAt?: string;
}

export interface JwsPackageItem {
  id: string;
  name: string;
  panelSpec: string;
  description: string;
  basePriceIdr: number;
  defaultPanelCount: number;
  pricePerExtraPanelIdr: number;
  features: string[];
  popular?: boolean;
  active: boolean;
}

export interface JwsModuleAddon {
  id: string;
  name: string;
  category: 'audio' | 'hardware' | 'sensor' | 'enclosure' | 'service';
  description: string;
  priceIdr: number;
  active: boolean;
}

export interface DomainCloudflareSettings {
  domain: string;
  cloudflareProxied: boolean;
  sslMode: 'full_strict' | 'full' | 'flexible';
  backendPort: number;
  upstreamHost: string;
  cfZoneId: string;
  cfRecordType: 'A' | 'CNAME';
  cfTargetIpOrHost: string;
  cfApiTokenConfigured: boolean;
  lastCfSyncAt: string | null;
  lastCfStatus: string | null;
}

export interface SyncedDevice {
  deviceId: string;
  name: string;
  firmwareVersion: string;
  firmwareVersionCode?: number;
  hardwareVariant?: string;
  appVersion: string;
  pcbType: number;
  ipAddress: string;
  mode?: 'AP' | 'STA';
  isLicensed?: boolean;
  licenseTier?: string;
  licenseEpoch?: number;
  panelWidth?: number;
  panelHeight?: number;
  panelCols?: number;
  panelRows?: number;
  pendingOtaVersion: string | null;
  settingsSnapshot: Record<string, unknown> | null;
  audioSnapshot: Record<string, unknown> | null;
  pendingConfig?: PendingJwsConfig | null;
  ackConfigVersion?: number;
  lastSeenAt: string;
  updatedBy: 'esp32' | 'android' | 'web';
}

export interface JwsOrder {
  id: string;
  customerName: string;
  mosqueName: string;
  phone: string;
  packageId: string;
  packageName: string;
  panelCount: number;
  moduleIds: string[];
  totalPriceIdr: number;
  notes: string;
  status: 'Baru' | 'Diproses' | 'Selesai';
  createdAt: string;
}

export interface PanelModulePreset {
  id: string;
  label: string;
  width: number;
  height: number;
  scan: number;
}

export const PANEL_MODULE_PRESETS: PanelModulePreset[] = [
  { id: 'p10_14', label: 'P10 (32x16 • 1/4 Scan)', width: 32, height: 16, scan: 2 },
  { id: 'p10_18', label: 'P10/P8 (32x16 • 1/8 Scan)', width: 32, height: 16, scan: 1 },
  { id: 'p5_116', label: 'P5 / P4 (64x32 • 1/16 Scan)', width: 64, height: 32, scan: 0 },
  { id: 'p4_80', label: 'P4 Lebar (80x40 • 1/20 Scan)', width: 80, height: 40, scan: 4 },
  { id: 'p2_64', label: 'P2.5 / P2 (64x64 • 1/32 Scan)', width: 64, height: 64, scan: 3 },
  { id: 'p2_128', label: 'P2 Lebar (128x64 • 1/32 Scan)', width: 128, height: 64, scan: 3 },
];

/// Mengurai ringkasan permintaan aktivasi Android, misal `JWS-A4CF12-89B0|64x32|2x1|E1`.
export function parseRequestLisensiString(raw: string): {
  deviceId: string;
  panelWidth?: number;
  panelHeight?: number;
  panelCols?: number;
  panelRows?: number;
  licenseEpoch?: number;
} | null {
  const clean = raw.trim().toUpperCase();
  const m = clean.match(
    /^([A-Z0-9_-]{6,32})\s*[|/;]\s*(\d+)X(\d+)\s*[|/;]\s*(\d+)X(\d+)\s*[|/;]\s*E?(\d+)$/,
  );
  if (!m) return null;
  return {
    deviceId: m[1],
    panelWidth: Math.max(8, Math.min(255, Number.parseInt(m[2], 10))),
    panelHeight: Math.max(8, Math.min(255, Number.parseInt(m[3], 10))),
    panelCols: Math.max(1, Math.min(6, Number.parseInt(m[4], 10))),
    panelRows: Math.max(1, Math.min(6, Number.parseInt(m[5], 10))),
    licenseEpoch: Math.max(1, Number.parseInt(m[6], 10)),
  };
}

export function normalizeSemver(raw: string): [number, number, number] {
  const cleaned = raw.trim().replace(/^v/i, '').split('+')[0].split('-')[0];
  const parts = cleaned.split('.').map((p) => Number.parseInt(p, 10) || 0);
  return [parts[0] ?? 0, parts[1] ?? 0, parts[2] ?? 0];
}

export function compareSemver(a: string, b: string): number {
  const pa = normalizeSemver(a);
  const pb = normalizeSemver(b);
  for (let i = 0; i < 3; i++) {
    if (pa[i] > pb[i]) return 1;
    if (pa[i] < pb[i]) return -1;
  }
  return 0;
}

export function checkCompatibility(params: {
  firmwareVersion: string;
  appVersion: string;
  minAppVersion?: string;
  minFirmwareVersion?: string;
}): { compatible: boolean; reason: string } {
  const { firmwareVersion, appVersion, minAppVersion, minFirmwareVersion } = params;
  if (minAppVersion && compareSemver(appVersion, minAppVersion) < 0) {
    return {
      compatible: false,
      reason: `Aplikasi (${appVersion}) lebih lama dari minimum (${minAppVersion})`,
    };
  }
  if (minFirmwareVersion && compareSemver(firmwareVersion, minFirmwareVersion) < 0) {
    return {
      compatible: false,
      reason: `Firmware (${firmwareVersion}) lebih lama dari minimum (${minFirmwareVersion})`,
    };
  }
  return { compatible: true, reason: 'Firmware & Aplikasi tersinkron penuh' };
}

export const DEFAULT_PACKAGES: JwsPackageItem[] = [
  {
    id: 'pkg-p10-compact',
    name: 'JWS P10 Compact',
    panelSpec: 'P10 32x16 Single/Dual Color (1/4 Scan)',
    description: 'Paket ekonomis untuk mushola & surau dengan jam besar, jadwal 5 waktu, dan running text.',
    basePriceIdr: 1350000,
    defaultPanelCount: 2,
    pricePerExtraPanelIdr: 225000,
    features: [
      'Controller ESP32 Saklar AP/STA + RTC DS3231',
      'Kontrol via Aplikasi Android & Web Portal',
      'Update Firmware OTA Jarak Jauh & Lisensi Device-Bound',
    ],
    active: true,
  },
  {
    id: 'pkg-p5-indoor',
    name: 'JWS P5 Full Color HD',
    panelSpec: 'P5 RGB 64x32 (1/16 Scan)',
    description: 'Tampilan penuh warna tajam dengan multi-slot info, kalender Hijriah & Jawa, serta animasi halus.',
    basePriceIdr: 2450000,
    defaultPanelCount: 2,
    pricePerExtraPanelIdr: 450000,
    features: [
      'Panel P5 RGB High Brightness Indoor',
      '6 Slot Pesan Kustom Warna RGB565',
      'Sinkronisasi Otomatis Aplikasi + Cloud OTA',
    ],
    popular: true,
    active: true,
  },
  {
    id: 'pkg-p5-masjid-raya',
    name: 'JWS P5 Masjid Raya Pro',
    panelSpec: 'P5 RGB 64x32 Chain (3–4 Panel)',
    description: 'Paket lengkap masjid besar beserta modul audio murottal otomatis dan kontrol amplifier.',
    basePriceIdr: 3650000,
    defaultPanelCount: 3,
    pricePerExtraPanelIdr: 450000,
    features: [
      '3 Panel P5 RGB Lebar (192x32 px)',
      'PCB Tipe B/D Siap Relay Amplifier & Buzzer',
      'Garansi Hardware 1 Tahun & Setup Awal',
    ],
    active: true,
  },
];

export const DEFAULT_MODULES: JwsModuleAddon[] = [
  {
    id: 'mod-dfplayer',
    name: 'Modul Audio DFPlayer Mini + MicroSD',
    category: 'audio',
    description: 'Pemutar MP3 otomatis untuk Qori, Tarkhim, Adzan, dan Alarm Harian (20 track).',
    priceIdr: 185000,
    active: true,
  },
  {
    id: 'mod-relay-amp',
    name: 'Modul Relay Amplifier Otomatis',
    category: 'hardware',
    description: 'Menyalakan & mematikan amplifier toa masjid otomatis saat audio sholat berbunyi.',
    priceIdr: 120000,
    active: true,
  },
  {
    id: 'mod-rtc-ds3231',
    name: 'RTC Presisi Tinggi DS3231 + Baterai',
    category: 'sensor',
    description: 'Menjaga akurasi jam tetap berjalan saat listrik padam bertahun-tahun.',
    priceIdr: 75000,
    active: true,
  },
  {
    id: 'mod-pcb-pro',
    name: 'Upgrade PCB Multi-Driver Tipe B',
    category: 'hardware',
    description: 'Board PCB terintegrasi port HUB75, I2C, DFPlayer UART, buzzer & relay.',
    priceIdr: 165000,
    active: true,
  },
  {
    id: 'mod-frame-alu',
    name: 'Frame Aluminium Hitam + Akrilik Anti-Silau',
    category: 'enclosure',
    description: 'Casing kokoh siap gantung dinding masjid dengan filter akrilik gelap.',
    priceIdr: 420000,
    active: true,
  },
  {
    id: 'mod-install',
    name: 'Jasa Kalibrasi & Pemasangan Lokasi',
    category: 'service',
    description: 'Pemasangan di masjid, kalibrasi koordinat GPS, WiFi STA, dan pelatihan takmir.',
    priceIdr: 350000,
    active: true,
  },
];

export const DEFAULT_DOMAIN_SETTINGS: DomainCloudflareSettings = {
  domain: 'jws.aljannah.my.id',
  cloudflareProxied: true,
  sslMode: 'full_strict',
  backendPort: 4000,
  upstreamHost: '127.0.0.1',
  cfZoneId: '',
  cfRecordType: 'A',
  cfTargetIpOrHost: '',
  cfApiTokenConfigured: false,
  lastCfSyncAt: null,
  lastCfStatus: null,
};

export const DEFAULT_MASJID_NAME = 'MASJID AL-JANNAH';

export type PcbTargetKey = 'all' | '1' | '2' | '3' | '4';

export const PCB_TARGET_LIST: readonly PcbTargetKey[] = ['all', '1', '2', '3', '4'];

export const PCB_TARGET_META: Record<
  PcbTargetKey,
  { id: PcbTargetKey; label: string; shortLabel: string; hint: string }
> = {
  all: {
    id: 'all',
    label: 'Semua PCB (Universal)',
    shortLabel: 'Universal',
    hint: 'Paket umum OTA (memakai pinout tersimpan di NVS/LittleFS perangkat)',
  },
  '1': {
    id: '1',
    label: 'PCB A (Merah Microten)',
    shortLabel: 'PCB A',
    hint: 'BUZZ=12 Active-HIGH, SDA=32, SCL=33, RXD2=-1, TXD2=1 (DF RX), Relay via BUSY DFPlayer',
  },
  '2': {
    id: '2',
    label: 'PCB B (PCB Hijau)',
    shortLabel: 'PCB B',
    hint: 'BUZZ=23 Active-HIGH, SDA=32, SCL=33, RXD2=13, TXD2=14, RELAY=12',
  },
  '3': {
    id: '3',
    label: 'PCB C',
    shortLabel: 'PCB C',
    hint: 'BUZZ=12 Active-HIGH, SDA=23, SCL=13, RXD2=14, TXD2=27',
  },
  '4': {
    id: '4',
    label: 'PCB D',
    shortLabel: 'PCB D',
    hint: 'BUZZ=23 Active-HIGH, SDA=32, SCL=33, RXD2=1, TXD2=-1',
  },
};

export function normalizePcbType(raw?: string | number | null): PcbTargetKey {
  const s = String(raw ?? 'all').trim().toLowerCase();
  if (s === '1' || s === '2' || s === '3' || s === '4') return s;
  return 'all';
}

export function isValidPcbTypeInput(raw?: string | null): boolean {
  if (raw == null || raw.trim() === '') return true;
  const s = raw.trim().toLowerCase();
  return s === 'all' || s === '0' || s === '1' || s === '2' || s === '3' || s === '4';
}

/** Mengurutkan rilis firmware dari versi tertinggi (`versionCode`, semver, lalu waktu terbit). */
export function sortFirmwaresTerbaru<
  T extends { versionCode?: number; version?: string; publishedAt?: string; createdAt?: string },
>(items: T[]): T[] {
  return [...items].sort((a, b) => {
    const codeDiff = (b.versionCode ?? 0) - (a.versionCode ?? 0);
    if (codeDiff !== 0) return codeDiff;
    if (a.version && b.version) {
      const verDiff = compareSemver(b.version, a.version);
      if (verDiff !== 0) return verDiff;
    }
    const tsB = Date.parse(b.publishedAt || b.createdAt || '') || 0;
    const tsA = Date.parse(a.publishedAt || a.createdAt || '') || 0;
    return tsB - tsA;
  });
}

/** Pilih rilis firmware terbaik sesuai tipe PCB berdasarkan versi tertinggi tanpa fallback silang antar PCB 1..4. */
export function selectFirmwareForPcb<
  T extends { pcbType: string; versionCode?: number; version?: string; publishedAt?: string; createdAt?: string },
>(
  publishedFirmwares: T[],
  rawPcb?: string | number | null,
): T | null {
  const sorted = sortFirmwaresTerbaru(publishedFirmwares);
  const target = normalizePcbType(rawPcb);
  const universal = sorted.find((f) => normalizePcbType(f.pcbType) === 'all') ?? null;
  if (target === 'all') {
    return universal ?? sorted[0] ?? null;
  }
  const khusus = sorted.find((f) => normalizePcbType(f.pcbType) === target) ?? null;
  if (khusus && universal) {
    // Jika rilis universal lebih baru dari rilis khusus PCB ini, pilih yang lebih tinggi versionCode-nya
    return sortFirmwaresTerbaru([khusus, universal])[0];
  }
  return khusus ?? universal;
}

/** Susun indeks rilis terbaru untuk setiap tipe PCB dari daftar firmware PUBLISHED. */
export function buildLatestFirmwareByPcb<
  T extends { pcbType: string; versionCode?: number; version?: string; publishedAt?: string; createdAt?: string },
>(
  publishedFirmwares: T[],
): Record<PcbTargetKey, T | null> {
  const sorted = sortFirmwaresTerbaru(publishedFirmwares);
  return {
    all: sorted.find((f) => normalizePcbType(f.pcbType) === 'all') ?? null,
    '1': selectFirmwareForPcb(sorted, '1'),
    '2': selectFirmwareForPcb(sorted, '2'),
    '3': selectFirmwareForPcb(sorted, '3'),
    '4': selectFirmwareForPcb(sorted, '4'),
  };
}

function bersihkanNamaSsid(raw: string): string {
  return raw
    .replace(/[^\x20-\x7E]/g, ' ')
    .replace(/\s+/g, ' ')
    .replace(/^[ \-_]+/, '')
    .replace(/[ \-_.']+$/, '');
}

/** Bentuk SSID AP default `<Nama Masjid/Mushola>_<Device_ID>` maks 31 karakter. */
export function buildDefaultApSsid(masjidName: string, deviceId?: string): string {
  const rawId = (deviceId || '').trim().toUpperCase();
  const cleanId = rawId.length > 0 ? rawId : 'JWS-000000-0000';
  const suffix = `_${cleanId}`;
  const maxTotal = 31;
  const maxPrefix = Math.max(4, maxTotal - suffix.length);

  let prefix = bersihkanNamaSsid(masjidName || '');
  if (!prefix) {
    prefix = DEFAULT_MASJID_NAME;
  }
  if (prefix.length > maxPrefix) {
    const upper = prefix.toUpperCase();
    const semuaKapital = prefix.length > 1 && /[A-Z]/.test(prefix[1]);
    const peta: Array<[string, string, string]> = [
      ["MASJID JAMI' ", 'MSJ ', 'Msj '],
      ['MASJID JAMI ', 'MSJ ', 'Msj '],
      ['MASJID AGUNG ', 'MSJ ', 'Msj '],
      ['MASJID RAYA ', 'MSJ ', 'Msj '],
      ['MASJID ', 'MSJ ', 'Msj '],
      ['MUSHOLLA ', 'MSH ', 'Msh '],
      ['MUSHOLA ', 'MSH ', 'Msh '],
      ['MUSALA ', 'MSH ', 'Msh '],
      ['SURAU ', 'SR ', 'Sr '],
      ['LANGGAR ', 'LG ', 'Lg '],
    ];
    for (const [src, kap, mix] of peta) {
      if (upper.startsWith(src)) {
        prefix = `${semuaKapital ? kap : mix}${prefix.slice(src.length)}`;
        break;
      }
    }
    prefix = bersihkanNamaSsid(prefix);
  }
  if (prefix.length > maxPrefix) {
    prefix = bersihkanNamaSsid(prefix.slice(0, maxPrefix));
  }
  if (!prefix) {
    prefix = 'JWS';
  }
  return `${prefix}${suffix}`.slice(0, maxTotal);
}
