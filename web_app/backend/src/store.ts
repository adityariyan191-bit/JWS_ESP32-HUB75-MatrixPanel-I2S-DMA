import crypto from 'node:crypto';
import fs from 'node:fs';
import fsp from 'node:fs/promises';
import path from 'node:path';
import {
  AppRelease,
  DEFAULT_DOMAIN_SETTINGS,
  DEFAULT_MODULES,
  DEFAULT_PACKAGES,
  DomainCloudflareSettings,
  FirmwareRelease,
  JwsModuleAddon,
  JwsOrder,
  JwsPackageItem,
  SyncedDevice,
} from '@jws/shared';

export interface PortalDb {
  adminEmail: string;
  adminSalt: string;
  adminPasswordHash: string;
  tokenSecret: string;
  cfApiToken: string;
  firmwares: FirmwareRelease[];
  apps: AppRelease[];
  packages: JwsPackageItem[];
  modules: JwsModuleAddon[];
  domain: DomainCloudflareSettings;
  devices: SyncedDevice[];
  orders: JwsOrder[];
}

export function hashPassword(password: string, salt: string): string {
  return crypto.createHash('sha256').update(`${salt}:${password}`).digest('hex');
}

export class PortalStore {
  readonly dataDir: string;
  readonly dbPath: string;
  readonly uploadsDir: string;
  readonly firmwareDir: string;
  readonly apkDir: string;
  private db: PortalDb;
  private writeChain: Promise<void> = Promise.resolve();

  constructor(dataDir: string) {
    this.dataDir = path.resolve(dataDir);
    this.dbPath = path.join(this.dataDir, 'db.json');
    this.uploadsDir = path.join(this.dataDir, 'uploads');
    this.firmwareDir = path.join(this.uploadsDir, 'firmware');
    this.apkDir = path.join(this.uploadsDir, 'apk');
    this.db = this.createInitialDb();
  }

  private createInitialDb(): PortalDb {
    const salt = crypto.randomBytes(16).toString('hex');
    const initialPass = process.env.ADMIN_INITIAL_PASSWORD || 'admin1234';
    return {
      adminEmail: process.env.ADMIN_EMAIL || 'admin@albarokah.id',
      adminSalt: salt,
      adminPasswordHash: hashPassword(initialPass, salt),
      tokenSecret: process.env.JWT_SECRET || crypto.randomBytes(32).toString('hex'),
      cfApiToken: '',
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
        const parsed = JSON.parse(raw) as Partial<PortalDb>;
        const fresh = this.createInitialDb();
        this.db = {
          ...fresh,
          ...parsed,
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
    const payload = JSON.stringify(this.db, null, 2);
    this.writeChain = this.writeChain.then(async () => {
      const tmp = `${this.dbPath}.tmp`;
      await fsp.writeFile(tmp, payload, 'utf8');
      await fsp.rename(tmp, this.dbPath);
    });
    await this.writeChain;
  }

  verifyAdminCredentials(email: string, password: string): boolean {
    if (email.trim().toLowerCase() !== this.db.adminEmail.toLowerCase()) return false;
    return hashPassword(password, this.db.adminSalt) === this.db.adminPasswordHash;
  }

  async updateAdminPassword(newPassword: string): Promise<void> {
    const salt = crypto.randomBytes(16).toString('hex');
    this.db.adminSalt = salt;
    this.db.adminPasswordHash = hashPassword(newPassword, salt);
    await this.save();
  }

  signToken(email: string): string {
    const payload = Buffer.from(
      JSON.stringify({ email, exp: Date.now() + 7 * 24 * 3600 * 1000 }),
    ).toString('base64url');
    const sig = crypto
      .createHmac('sha256', this.db.tokenSecret)
      .update(payload)
      .digest('base64url');
    return `${payload}.${sig}`;
  }

  verifyToken(token: string): boolean {
    const parts = token.split('.');
    if (parts.length !== 2) return false;
    const [payload, sig] = parts;
    const expected = crypto
      .createHmac('sha256', this.db.tokenSecret)
      .update(payload)
      .digest('base64url');
    if (sig.length !== expected.length) return false;
    if (!crypto.timingSafeEqual(Buffer.from(sig), Buffer.from(expected))) return false;
    try {
      const decoded = JSON.parse(Buffer.from(payload, 'base64url').toString('utf8')) as {
        exp?: number;
      };
      return typeof decoded.exp === 'number' && decoded.exp > Date.now();
    } catch {
      return false;
    }
  }
}
