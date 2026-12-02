import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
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
  licenseSecret: string;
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

export function hashPasswordScrypt(password: string, salt: string): string {
  return crypto.scryptSync(password, salt, 64).toString('hex');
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
      salt,
      passwordHash: hashPasswordScrypt(params.password, salt),
      hashAlgo: 'scrypt',
      createdAt: new Date().toISOString(),
    };
  }

  private createInitialDb(): PortalDb {
    const adminPass = process.env.ADMIN_INITIAL_PASSWORD || 'admin1234';
    const adminEmail = process.env.ADMIN_EMAIL || 'admin@aljannah.id';
    const progPass = process.env.PROGRAMMER_INITIAL_PASSWORD || 'prog1234';
    const progEmail = process.env.PROGRAMMER_EMAIL || 'programmer@aljannah.id';

    return {
      tokenSecret: process.env.JWT_SECRET || crypto.randomBytes(32).toString('hex'),
      licenseSecret: process.env.LICENSE_SECRET_KEY || 'JWS-ALJANNAH-2026-HMAC-SECRET',
      cfApiToken: '',
      users: [
        this.createUserRecord({
          id: 'usr-super-admin',
          name: 'Super Admin JWS',
          email: adminEmail,
          password: adminPass,
          role: 'SUPER_ADMIN',
          licenseQuota: 9999,
        }),
        this.createUserRecord({
          id: 'usr-programmer',
          name: 'Firmware Programmer',
          email: progEmail,
          password: progPass,
          role: 'PROGRAMMER',
          licenseQuota: 10,
        }),
      ],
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

  async init(): Promise<void> {
    await fsp.mkdir(this.firmwareDir, { recursive: true });
    await fsp.mkdir(this.apkDir, { recursive: true });
    if (fs.existsSync(this.dbPath)) {
      try {
        const raw = await fsp.readFile(this.dbPath, 'utf8');
        const parsed = JSON.parse(raw) as Partial<PortalDb> & {
          adminEmail?: string;
          adminSalt?: string;
          adminPasswordHash?: string;
        };
        const fresh = this.createInitialDb();
        const users = Array.isArray(parsed.users) && parsed.users.length > 0
          ? parsed.users
          : fresh.users;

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

        this.db = {
          ...fresh,
          ...parsed,
          licenseSecret: process.env.LICENSE_SECRET_KEY || parsed.licenseSecret || fresh.licenseSecret,
          users,
          licenses: Array.isArray(parsed.licenses) ? parsed.licenses : [],
          firmwares,
          domain: { ...fresh.domain, ...(parsed.domain ?? {}) },
          packages: parsed.packages?.length ? parsed.packages : fresh.packages,
          modules: parsed.modules?.length ? parsed.modules : fresh.modules,
        };
      } catch {
        await this.save();
      }
    } else {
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
    const payload = JSON.stringify(this.db, null, 2);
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

  verifyUserCredentials(email: string, password: string): StoredPortalUser | null {
    const user = this.findUserByEmail(email);
    if (!user || !password) return null;
    const expected = user.hashAlgo === 'sha256'
      ? hashPasswordLegacySha256(password, user.salt)
      : hashPasswordScrypt(password, user.salt);
    const a = Buffer.from(expected, 'utf8');
    const b = Buffer.from(user.passwordHash, 'utf8');
    if (a.length !== b.length) return null;
    return crypto.timingSafeEqual(a, b) ? user : null;
  }

  async registerCustomer(name: string, email: string, password: string): Promise<StoredPortalUser> {
    const user = this.createUserRecord({
      id: `usr-${crypto.randomBytes(5).toString('hex')}`,
      name: name.trim(),
      email,
      password,
      role: 'CUSTOMER',
      licenseQuota: 3,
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
    const user = this.createUserRecord({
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
    user.passwordHash = hashPasswordScrypt(newPassword, salt);
    user.hashAlgo = 'scrypt';
    await this.save();
  }

  generateActivationCode(deviceId: string, tier: LicenseTier): string {
    const normalizedId = deviceId.trim().toUpperCase();
    const rawHex = crypto
      .createHmac('sha256', this.db.licenseSecret)
      .update(`${normalizedId}:${tier}`)
      .digest('hex')
      .toUpperCase()
      .slice(0, 16);
    return `${rawHex.slice(0, 4)}-${rawHex.slice(4, 8)}-${rawHex.slice(8, 12)}-${rawHex.slice(12, 16)}`;
  }

  /** Turunkan sandi WiFi AP standar unik per chip menggunakan HMAC-SHA256. */
  generateDefaultApPassword(deviceId: string): string {
    const normalizedId = deviceId.trim().toUpperCase() || 'JWS-000000-0000';
    const hex8 = crypto
      .createHmac('sha256', this.db.licenseSecret)
      .update(`wifi-ap:${normalizedId}`)
      .digest('hex')
      .toUpperCase()
      .slice(0, 8);
    return `JWS@${hex8}`;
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
      .createHmac('sha256', this.db.licenseSecret)
      .update(`dl:${deviceId.trim().toUpperCase()}:${firmwareId}`)
      .digest('hex')
      .slice(0, 24);
  }

  verifyDeviceDownload(deviceId: string, firmwareId: string, sig: string): boolean {
    const expected = this.signDeviceDownload(deviceId, firmwareId);
    if (!sig || sig.length !== expected.length) return false;
    return crypto.timingSafeEqual(Buffer.from(sig), Buffer.from(expected));
  }

  /// Membungkus gambar firmware ESP32 (.bin) menjadi kapsul terenkripsi JWSPKG01 (AES-256-CTR + HMAC-SHA256).
  packageFirmwareCapsule(
    rawBin: Buffer,
    meta: { version: string; versionCode: number; pcbType: string },
  ): { capsule: Buffer; sha256: string; sizeBytes: number; plainSha256: string } {
    if (rawBin.length < 32 || rawBin[0] !== 0xe9) {
      throw new Error('File .bin tidak valid: header biner ESP32 (0xE9) tidak ditemukan');
    }

    const header = Buffer.alloc(64);
    header.write('JWSPKG01', 0, 8, 'ascii');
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
      .update(`JWS-OTA-ENC:${this.db.licenseSecret}`)
      .digest();
    const cipher = crypto.createCipheriv('aes-256-ctr', encKey, iv);
    const encPayload = Buffer.concat([cipher.update(rawBin), cipher.final()]);

    const plainSha256 = crypto.createHash('sha256').update(rawBin).digest();
    const hmacSha256 = crypto
      .createHmac('sha256', this.db.licenseSecret)
      .update(header)
      .update(encPayload)
      .update(plainSha256)
      .digest();

    const capsule = Buffer.concat([header, encPayload, plainSha256, hmacSha256]);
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
