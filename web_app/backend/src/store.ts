import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import util from 'node:util';
import {
  AppRelease,
  DEFAULT_DOMAIN_SETTINGS,
  DEFAULT_MODULES,
  DEFAULT_PACKAGES,
  DeviceLicense,
  DomainCloudflareSettings,
  FirmwareRelease,
  JwsModuleAddon,
  JwsOrder,
  JwsPackageItem,
  LicenseTier,
  PortalRole,
  PortalUser,
  SyncedDevice,
  buildDefaultApSsid,
} from '@jws/shared';

export interface StoredPortalUser extends PortalUser {
  salt: string;
  passwordHash: string;
  hashAlgo: 'scrypt' | 'sha256';
}

export interface PortalDb {
  tokenSecret: string;
  licensePrivateKeyPem: string;
  licensePublicKeyHex: string;
  otaEncSecret: string;
  deviceSyncKey: string;
  wifiApSecret: string;
  cfApiToken: string;
  users: StoredPortalUser[];
  licenses: DeviceLicense[];
  firmwares: FirmwareRelease[];
  apps: AppRelease[];
  packages: JwsPackageItem[];
  modules: JwsModuleAddon[];
  domain: DomainCloudflareSettings;
  devices: SyncedDevice[];
  orders: JwsOrder[];
}

export interface TokenClaims {
  userId: string;
  email: string;
  role: PortalRole;
  exp: number;
}

const scryptAsync = util.promisify(crypto.scrypt);

export function hashPasswordScrypt(password: string, salt: string): string {
  return crypto.scryptSync(password, salt, 64).toString('hex');
}

export async function hashPasswordScryptAsync(password: string, salt: string): Promise<string> {
  const derived = (await scryptAsync(password, salt, 64)) as Buffer;
  return derived.toString('hex');
}

export function hashPasswordLegacySha256(password: string, salt: string): string {
  return crypto.createHash('sha256').update(`${salt}:${password}`).digest('hex');
}

export function toPublicUser(user: StoredPortalUser): PortalUser {
  return {
    id: user.id,
    name: user.name,
    email: user.email,
    role: user.role,
    licenseQuota: user.licenseQuota,
    disabled: Boolean(user.disabled),
    createdAt: user.createdAt,
  };
}

/// Membentuk nama file paket firmware OTA terenkripsi (.jwspkg).
export function buildEncryptedFirmwareFileName(originalName: string): string {
  const base = path.basename(originalName || 'firmware.bin').replace(/\.(bin|jwspkg)$/i, '');
  const cleanBase = base.replace(/[^a-zA-Z0-9._-]+/g, '_') || 'jws_firmware';
  return `${cleanBase}.jwspkg`;
}

export class PortalStore {
  readonly dataDir: string;
  readonly dbPath: string;
  readonly uploadsDir: string;
  readonly firmwareDir: string;
  readonly apkDir: string;
  private db: PortalDb;
  private writeChain: Promise<void> = Promise.resolve();
  private saveTimer: ReturnType<typeof setTimeout> | null = null;
  private hasPendingSave = false;

  constructor(dataDir: string) {
    this.dataDir = path.resolve(dataDir);
    this.dbPath = path.join(this.dataDir, 'db.json');
    this.uploadsDir = path.join(this.dataDir, 'uploads');
    this.firmwareDir = path.join(this.uploadsDir, 'firmware');
    this.apkDir = path.join(this.uploadsDir, 'apk');
    this.db = this.createInitialDb();
  }

  private async createUserRecordAsync(params: {
    id: string;
    name: string;
    email: string;
    password: string;
    role: PortalRole;
    licenseQuota: number;
  }): Promise<StoredPortalUser> {
    const salt = crypto.randomBytes(16).toString('hex');
    return {
      id: params.id,
      name: params.name,
      email: params.email.trim().toLowerCase(),
      role: params.role,
      licenseQuota: params.licenseQuota,
      disabled: false,
      salt,
      passwordHash: await hashPasswordScryptAsync(params.password, salt),
      hashAlgo: 'scrypt',
      createdAt: new Date().toISOString(),
    };
  }

  private createUserRecord(params: {
    id: string;
    name: string;
    email: string;
    password: string;
    role: PortalRole;
    licenseQuota: number;
  }): StoredPortalUser {
    const salt = crypto.randomBytes(16).toString('hex');
    return {
      id: params.id,
      name: params.name,
      email: params.email.trim().toLowerCase(),
      role: params.role,
      licenseQuota: params.licenseQuota,
      disabled: false,
      salt,
      passwordHash: hashPasswordScrypt(params.password, salt),
      hashAlgo: 'scrypt',
      createdAt: new Date().toISOString(),
    };
  }

  private loadPrivateKeyFromEnv(): string | null {
    const inlinePem = (process.env.LICENSE_PRIVATE_KEY || '').trim();
    if (inlinePem) return inlinePem.replace(/\\n/g, '\n');

    const keyFile = (process.env.LICENSE_PRIVATE_KEY_FILE || '').trim();
    if (!keyFile) return null;
    const candidates = [
      path.isAbsolute(keyFile) ? keyFile : '',
      path.resolve(process.cwd(), keyFile),
      path.resolve(this.dataDir, keyFile),
      path.resolve(this.dataDir, '..', keyFile),
    ].filter(Boolean);
    for (const p of candidates) {
      if (fs.existsSync(p)) return fs.readFileSync(p, 'utf8').trim();
    }
    return null;
  }

  private static derivePublicKeyHex(privPem: string): string {
    const spkiDer = crypto
      .createPublicKey(privPem)
      .export({ type: 'spki', format: 'der' });
    return spkiDer.subarray(-65).toString('hex').toUpperCase();
  }

  private createInitialDb(seedUsers = true): PortalDb {
    const isProd = process.env.NODE_ENV === 'production';
    const adminPass = process.env.ADMIN_INITIAL_PASSWORD || (isProd ? '' : 'admin1234');
    const adminEmail = process.env.ADMIN_EMAIL || 'admin@aljannah.id';
    const progPass = process.env.PROGRAMMER_INITIAL_PASSWORD || (isProd ? '' : 'prog1234');
    const progEmail = process.env.PROGRAMMER_EMAIL || 'programmer@aljannah.id';

    let privPem = this.loadPrivateKeyFromEnv() || '';
    if (!privPem && !isProd) {
      const pair = crypto.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
      privPem = pair.privateKey.export({ type: 'pkcs8', format: 'pem' }).toString();
    }
    const pubHex = privPem ? PortalStore.derivePublicKeyHex(privPem) : '';

    return {
      tokenSecret: process.env.JWT_SECRET || (isProd ? '' : crypto.randomBytes(32).toString('hex')),
      licensePrivateKeyPem: privPem,
      licensePublicKeyHex: pubHex,
      otaEncSecret:
        process.env.OTA_ENC_SECRET || (isProd ? '' : crypto.randomBytes(32).toString('hex')),
      deviceSyncKey:
        process.env.DEVICE_SYNC_KEY || (isProd ? '' : crypto.randomBytes(32).toString('hex')),
      wifiApSecret: process.env.WIFI_AP_SECRET || 'JWS-ALJANNAH-WIFI-AP-PROV-2026',
      cfApiToken: '',
      users: seedUsers
        ? [
            this.createUserRecord({
              id: 'usr-super-admin',
              name: 'Super Admin JWS',
              email: adminEmail,
              password: adminPass || crypto.randomBytes(24).toString('hex'),
              role: 'SUPER_ADMIN',
              licenseQuota: 9999,
            }),
            this.createUserRecord({
              id: 'usr-programmer',
              name: 'Firmware Programmer',
              email: progEmail,
              password: progPass || crypto.randomBytes(24).toString('hex'),
              role: 'PROGRAMMER',
              licenseQuota: 10,
            }),
          ]
        : [],
      licenses: [],
      firmwares: [],
      apps: [],
      packages: structuredClone(DEFAULT_PACKAGES),
      modules: structuredClone(DEFAULT_MODULES),
      domain: structuredClone(DEFAULT_DOMAIN_SETTINGS),
      devices: [],
      orders: [],
    };
  }

  private ensureProductionSecretsReady(hadExistingDb: boolean): void {
    if (process.env.NODE_ENV !== 'production') return;
    if (!this.db.licensePrivateKeyPem || !this.db.otaEncSecret || !this.db.deviceSyncKey || !this.db.tokenSecret) {
      throw new Error(
        'Konfigurasi produksi tidak lengkap: wajib atur LICENSE_PRIVATE_KEY(_FILE), OTA_ENC_SECRET, DEVICE_SYNC_KEY, dan JWT_SECRET.',
      );
    }
    if (!hadExistingDb && (!process.env.ADMIN_INITIAL_PASSWORD || !process.env.PROGRAMMER_INITIAL_PASSWORD)) {
      throw new Error(
        'Inisialisasi DB produksi wajib menyertakan ADMIN_INITIAL_PASSWORD dan PROGRAMMER_INITIAL_PASSWORD di .env.',
      );
    }
  }

  async init(): Promise<void> {
    await fsp.mkdir(this.firmwareDir, { recursive: true });
    await fsp.mkdir(this.apkDir, { recursive: true });
    const hadDb = fs.existsSync(this.dbPath);
    if (hadDb) {
      try {
        const raw = await fsp.readFile(this.dbPath, 'utf8');
        const parsed = JSON.parse(raw) as Partial<PortalDb> & {
          adminEmail?: string;
          adminSalt?: string;
          adminPasswordHash?: string;
        };
        const hasSavedUsers = Array.isArray(parsed.users) && parsed.users.length > 0;
        const fresh = this.createInitialDb(!hasSavedUsers);
        const users = hasSavedUsers ? parsed.users! : fresh.users;

        // Migrasi dari db.json lama yang hanya punya adminEmail
        if (!parsed.users && parsed.adminEmail && parsed.adminSalt && parsed.adminPasswordHash) {
          const superIdx = users.findIndex((u) => u.role === 'SUPER_ADMIN');
          if (superIdx >= 0) {
            users[superIdx].email = parsed.adminEmail.toLowerCase();
            users[superIdx].salt = parsed.adminSalt;
            users[superIdx].passwordHash = parsed.adminPasswordHash;
            users[superIdx].hashAlgo = 'sha256';
          }
        }

        const firmwares: FirmwareRelease[] = (parsed.firmwares ?? []).map((f, idx) => ({
          ...f,
          versionCode: f.versionCode ?? Math.max(100, 140 - idx),
          hardwareVariant: f.hardwareVariant || 'ESP32_HUB75',
          minLicensedTier: f.minLicensedTier || 'STD',
          channel: f.channel || 'Stable',
          status: f.status || 'PUBLISHED',
          uploadedBy: f.uploadedBy || 'admin@aljannah.id',
        }));

        const envPriv = this.loadPrivateKeyFromEnv();
        const activePriv = envPriv || parsed.licensePrivateKeyPem || fresh.licensePrivateKeyPem;
        const activePub = activePriv ? PortalStore.derivePublicKeyHex(activePriv) : '';

        this.db = {
          ...fresh,
          ...parsed,
          tokenSecret: process.env.JWT_SECRET || parsed.tokenSecret || fresh.tokenSecret,
          licensePrivateKeyPem: activePriv,
          licensePublicKeyHex: activePub,
          otaEncSecret: process.env.OTA_ENC_SECRET || parsed.otaEncSecret || fresh.otaEncSecret,
          deviceSyncKey: process.env.DEVICE_SYNC_KEY || parsed.deviceSyncKey || fresh.deviceSyncKey,
          wifiApSecret: process.env.WIFI_AP_SECRET || parsed.wifiApSecret || fresh.wifiApSecret,
          users,
          licenses: Array.isArray(parsed.licenses) ? parsed.licenses : [],
          firmwares,
          domain: { ...fresh.domain, ...(parsed.domain ?? {}) },
          packages: parsed.packages?.length ? parsed.packages : fresh.packages,
          modules: parsed.modules?.length ? parsed.modules : fresh.modules,
        };
        this.ensureProductionSecretsReady(true);
      } catch (err) {
        if (process.env.NODE_ENV === 'production') throw err;
        await this.save();
      }
    } else {
      this.ensureProductionSecretsReady(false);
      await this.save();
    }
  }

  get snapshot(): PortalDb {
    return this.db;
  }

  async save(): Promise<void> {
    if (this.saveTimer) {
      clearTimeout(this.saveTimer);
      this.saveTimer = null;
    }
    this.hasPendingSave = false;
    // Padatkan db.json di mode produksi untuk mengurangi ukuran tulis & waktu serialisasi
    const payload =
      process.env.NODE_ENV === 'production'
        ? JSON.stringify(this.db)
        : JSON.stringify(this.db, null, 2);
    this.writeChain = this.writeChain.then(async () => {
      const tmp = `${this.dbPath}.tmp`;
      await fsp.writeFile(tmp, payload, 'utf8');
      await fsp.rename(tmp, this.dbPath);
    });
    await this.writeChain;
  }

  // Tunda penulisan berulang untuk penghitung unduhan dan telemetri perangkat
  scheduleSave(delayMs = 2500): void {
    this.hasPendingSave = true;
    if (this.saveTimer) return;
    this.saveTimer = setTimeout(() => {
      this.saveTimer = null;
      void this.save();
    }, delayMs);
    this.saveTimer.unref?.();
  }

  async flushPendingSave(): Promise<void> {
    if (this.saveTimer || this.hasPendingSave) {
      await this.save();
    } else {
      await this.writeChain;
    }
  }

  findUserByEmail(email: string): StoredPortalUser | undefined {
    const clean = email.trim().toLowerCase();
    return this.db.users.find((u) => u.email.toLowerCase() === clean);
  }

  findUserById(id: string): StoredPortalUser | undefined {
    return this.db.users.find((u) => u.id === id);
  }

  async verifyUserCredentials(email: string, password: string): Promise<StoredPortalUser | null> {
    const user = this.findUserByEmail(email);
    if (!user || !password) return null;
    const expected = user.hashAlgo === 'sha256'
      ? hashPasswordLegacySha256(password, user.salt)
      : await hashPasswordScryptAsync(password, user.salt);
    const a = Buffer.from(expected, 'utf8');
    const b = Buffer.from(user.passwordHash, 'utf8');
    if (a.length !== b.length) return null;
    return crypto.timingSafeEqual(a, b) ? user : null;
  }

  async registerCustomer(name: string, email: string, password: string): Promise<StoredPortalUser> {
    const user = await this.createUserRecordAsync({
      id: `usr-${crypto.randomBytes(5).toString('hex')}`,
      name: name.trim(),
      email,
      password,
      role: 'CUSTOMER',
      // Kuota bawaan 0: lisensi wajib melalui persetujuan / pemberian kuota Super Admin
      licenseQuota: 0,
    });
    this.db.users.push(user);
    await this.save();
    return user;
  }

  async createManagedUser(params: {
    name: string;
    email: string;
    password: string;
    role: PortalRole;
    licenseQuota: number;
  }): Promise<StoredPortalUser> {
    const user = await this.createUserRecordAsync({
      id: `usr-${crypto.randomBytes(5).toString('hex')}`,
      ...params,
    });
    this.db.users.push(user);
    await this.save();
    return user;
  }

  async updateUserPassword(userId: string, newPassword: string): Promise<void> {
    const user = this.findUserById(userId);
    if (!user) return;
    const salt = crypto.randomBytes(16).toString('hex');
    user.salt = salt;
    user.passwordHash = await hashPasswordScryptAsync(newPassword, salt);
    user.hashAlgo = 'scrypt';
    await this.save();
  }

  generateActivationCode(
    deviceId: string,
    tier: LicenseTier,
    opts?: {
      panelWidth?: number;
      panelHeight?: number;
      panelCols?: number;
      panelRows?: number;
      licenseEpoch?: number;
    },
  ): string {
    const normalizedId = deviceId.trim().toUpperCase();
    const pw = Math.max(8, Math.min(255, Math.trunc(opts?.panelWidth ?? 64)));
    const ph = Math.max(8, Math.min(255, Math.trunc(opts?.panelHeight ?? 32)));
    const pc = Math.max(1, Math.min(6, Math.trunc(opts?.panelCols ?? 2)));
    const pr = Math.max(1, Math.min(6, Math.trunc(opts?.panelRows ?? 1)));
    const ep = Math.max(1, Math.trunc(opts?.licenseEpoch ?? 1));
    const payload = Buffer.from(
      `JWS-LIC2:${normalizedId}:${tier}:${pw}x${ph}:${pc}x${pr}:${ep}`,
      'utf8',
    );
    const sig64 = crypto.sign('sha256', payload, {
      key: this.db.licensePrivateKeyPem,
      dsaEncoding: 'ieee-p1363',
    });
    const tierTag = tier === 'PRO' ? 'P' : 'S';
    return `JWS2.${tierTag}.${pw}x${ph}.${pc}x${pr}.${ep}.${sig64.toString('base64url')}`;
  }

  /** Turunkan sandi WiFi AP standar unik per chip memakai kunci WiFi pabrik terpisah. */
  generateDefaultApPassword(deviceId: string): string {
    const normalizedId = deviceId.trim().toUpperCase() || 'JWS-000000-0000';
    const hex8 = crypto
      .createHmac('sha256', this.db.wifiApSecret)
      .update(`wifi-ap:${normalizedId}`)
      .digest('hex')
      .toUpperCase()
      .slice(0, 8);
    return `JWS@${hex8}`;
  }

  /** Menghitung bukti autentikasi perangkat ESP32 (24 hex) untuk endpoint STA resmi. */
  computeDeviceSyncProof(deviceId: string): string {
    const normalizedId = deviceId.trim().toUpperCase();
    return crypto
      .createHmac('sha256', this.db.deviceSyncKey)
      .update(`sync:${normalizedId}`)
      .digest('hex')
      .slice(0, 24);
  }

  verifyDeviceSyncProof(deviceId: string, proof: string): boolean {
    if (!deviceId || !proof) return false;
    const expected = this.computeDeviceSyncProof(deviceId);
    const clean = proof.trim().toLowerCase();
    if (clean.length !== expected.length) return false;
    return crypto.timingSafeEqual(Buffer.from(clean), Buffer.from(expected));
  }

  withWifiDefaults(lic: DeviceLicense): DeviceLicense {
    return {
      ...lic,
      defaultApSsid: buildDefaultApSsid(lic.deviceName, lic.deviceId),
      defaultApPassword: this.generateDefaultApPassword(lic.deviceId),
    };
  }

  signDeviceDownload(deviceId: string, firmwareId: string): string {
    return crypto
      .createHmac('sha256', this.db.deviceSyncKey)
      .update(`dl:${deviceId.trim().toUpperCase()}:${firmwareId}`)
      .digest('hex')
      .slice(0, 24);
  }

  verifyDeviceDownload(deviceId: string, firmwareId: string, sig: string): boolean {
    const expected = this.signDeviceDownload(deviceId, firmwareId);
    if (!sig || sig.length !== expected.length) return false;
    return crypto.timingSafeEqual(Buffer.from(sig), Buffer.from(expected));
  }

  /// Membungkus biner ESP32 (.bin) menjadi kapsul terenkripsi JWSPKG02 (AES-256-CTR + SHA-256 + ECDSA P-256).
  packageFirmwareCapsule(
    rawBin: Buffer,
    meta: { version: string; versionCode: number; pcbType: string },
  ): { capsule: Buffer; sha256: string; sizeBytes: number; plainSha256: string } {
    if (rawBin.length < 32 || rawBin[0] !== 0xe9) {
      throw new Error('File .bin tidak valid: header biner ESP32 (0xE9) tidak ditemukan');
    }

    const header = Buffer.alloc(64);
    header.write('JWSPKG02', 0, 8, 'ascii');
    header.writeUInt32LE((meta.versionCode >>> 0), 8);
    const pcbNum = Number.parseInt(meta.pcbType || '0', 10);
    const pcbMask = pcbNum >= 1 && pcbNum <= 4 ? pcbNum : 0;
    header.writeUInt8(pcbMask, 12);
    header.writeUInt32LE((rawBin.length >>> 0), 16);

    const iv = crypto.randomBytes(16);
    iv.copy(header, 20);
    Buffer.from(meta.version.trim().slice(0, 28), 'ascii').copy(header, 36);

    const encKey = crypto
      .createHash('sha256')
      .update(`JWS-OTA2:${this.db.otaEncSecret}`)
      .digest();
    const cipher = crypto.createCipheriv('aes-256-ctr', encKey, iv);
    const encPayload = Buffer.concat([cipher.update(rawBin), cipher.final()]);

    const plainSha256 = crypto.createHash('sha256').update(rawBin).digest();
    const bodyToSign = Buffer.concat([header, encPayload, plainSha256]);
    const ecdsaSig = crypto.sign('sha256', bodyToSign, {
      key: this.db.licensePrivateKeyPem,
      dsaEncoding: 'ieee-p1363',
    });

    const capsule = Buffer.concat([header, encPayload, plainSha256, ecdsaSig]);
    const sha256 = crypto.createHash('sha256').update(capsule).digest('hex');
    return {
      capsule,
      sha256,
      sizeBytes: capsule.length,
      plainSha256: plainSha256.toString('hex'),
    };
  }

  signToken(user: Pick<StoredPortalUser, 'id' | 'email' | 'role'>): string {
    const payload = Buffer.from(
      JSON.stringify({
        userId: user.id,
        email: user.email,
        role: user.role,
        exp: Date.now() + 7 * 24 * 3600 * 1000,
      } satisfies TokenClaims),
    ).toString('base64url');
    const sig = crypto
      .createHmac('sha256', this.db.tokenSecret)
      .update(payload)
      .digest('base64url');
    return `${payload}.${sig}`;
  }

  verifyToken(token: string): TokenClaims | null {
    const parts = token.split('.');
    if (parts.length !== 2) return null;
    const [payload, sig] = parts;
    const expected = crypto
      .createHmac('sha256', this.db.tokenSecret)
      .update(payload)
      .digest('base64url');
    if (sig.length !== expected.length) return null;
    if (!crypto.timingSafeEqual(Buffer.from(sig), Buffer.from(expected))) return null;
    try {
      const decoded = JSON.parse(Buffer.from(payload, 'base64url').toString('utf8')) as Partial<TokenClaims>;
      if (
        typeof decoded.exp !== 'number' ||
        decoded.exp <= Date.now() ||
        !decoded.userId ||
        !decoded.email ||
        !decoded.role
      ) {
        return null;
      }
      return decoded as TokenClaims;
    } catch {
      return null;
    }
  }
}
