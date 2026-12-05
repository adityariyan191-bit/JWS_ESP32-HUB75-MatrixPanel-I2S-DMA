import type {
  AppRelease,
  DeviceLicense,
  DomainCloudflareSettings,
  FirmwareRelease,
  FirmwareReleaseStatus,
  JwsModuleAddon,
  JwsOrder,
  JwsPackageItem,
  LicenseTier,
  PendingJwsConfig,
  PcbTargetKey,
  PortalRole,
  PortalUser,
  SyncedDevice,
} from '@jws/shared';

export interface PublicManifest {
  protocolVersion: string;
  baseUrl: string;
  compatibility: { compatible: boolean; reason: string };
  latestFirmware: (FirmwareRelease & { downloadUrl: string }) | null;
  latestFirmwareByPcb?: Partial<Record<PcbTargetKey, (FirmwareRelease & { downloadUrl: string }) | null>>;
  latestApp: (AppRelease & { downloadUrl: string }) | null;
  firmwares: Array<FirmwareRelease & { downloadUrl: string }>;
  apps: Array<AppRelease & { downloadUrl: string }>;
  catalog: {
    packages: JwsPackageItem[];
    modules: JwsModuleAddon[];
  };
  domain: {
    domain: string;
    cloudflareProxied: boolean;
    sslMode: string;
  };
}

export function formatIdr(amount: number): string {
  return new Intl.NumberFormat('id-ID', {
    style: 'currency',
    currency: 'IDR',
    maximumFractionDigits: 0,
  }).format(amount);
}

export function formatBytes(bytes: number): string {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
}

export function formatWaktuRilis(iso?: string): string {
  if (!iso) return '-';
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return iso;
  return new Intl.DateTimeFormat('id-ID', {
    dateStyle: 'medium',
    timeStyle: 'short',
  }).format(d);
}

export interface SavedLoginAccount {
  email: string;
  name: string;
  role: PortalRole;
  lastLoginAt: string;
  token?: string;
}

const SAVED_ACCOUNTS_KEY = 'jws_saved_accounts';

export function bacaRiwayatLogin(): SavedLoginAccount[] {
  try {
    const raw = localStorage.getItem(SAVED_ACCOUNTS_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw) as unknown;
    if (!Array.isArray(parsed)) return [];
    return parsed
      .filter(
        (item): item is SavedLoginAccount =>
          Boolean(item && typeof item === 'object' && typeof (item as SavedLoginAccount).email === 'string'),
      )
      .slice(0, 5);
  } catch {
    return [];
  }
}

function tulisRiwayatLogin(list: SavedLoginAccount[]): SavedLoginAccount[] {
  const sliced = list.slice(0, 5);
  try {
    localStorage.setItem(SAVED_ACCOUNTS_KEY, JSON.stringify(sliced));
  } catch {
    // Abaikan kuota penyimpanan peramban penuh
  }
  return sliced;
}

export function simpanRiwayatLogin(
  user: PortalUser,
  token?: string,
  rememberSession = true,
): SavedLoginAccount[] {
  const current = bacaRiwayatLogin().filter(
    (item) => item.email.toLowerCase() !== user.email.toLowerCase(),
  );
  const entry: SavedLoginAccount = {
    email: user.email,
    name: user.name,
    role: user.role,
    lastLoginAt: new Date().toISOString(),
    token: rememberSession ? token : undefined,
  };
  return tulisRiwayatLogin([entry, ...current]);
}

export function cabutTokenRiwayatLogin(email: string): SavedLoginAccount[] {
  const updated = bacaRiwayatLogin().map((item) =>
    item.email.toLowerCase() === email.toLowerCase()
      ? { email: item.email, name: item.name, role: item.role, lastLoginAt: item.lastLoginAt }
      : item,
  );
  return tulisRiwayatLogin(updated);
}

export function hapusRiwayatLogin(email: string): SavedLoginAccount[] {
  const updated = bacaRiwayatLogin().filter(
    (item) => item.email.toLowerCase() !== email.toLowerCase(),
  );
  return tulisRiwayatLogin(updated);
}

export class ApiError extends Error {
  readonly status: number;

  constructor(message: string, status: number) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
  }
}

async function parseJson<T>(res: Response): Promise<T> {
  const data = (await res.json().catch(() => ({}))) as T & { error?: string };
  if (!res.ok) {
    throw new ApiError(data.error || `HTTP ${res.status}`, res.status);
  }
  return data;
}

export const portalApi = {
  getManifest: () => fetch('/api/public/manifest').then((r) => parseJson<PublicManifest>(r)),

  submitOrder: (body: {
    customerName: string;
    mosqueName: string;
    phone: string;
    packageId: string;
    panelCount: number;
    moduleIds: string[];
    notes: string;
  }) =>
    fetch('/api/public/orders', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    }).then((r) => parseJson<{ order: JwsOrder }>(r)),

  register: (name: string, email: string, password: string) =>
    fetch('/api/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name, email, password }),
    }).then((r) => parseJson<{ token: string; email: string; user: PortalUser }>(r)),

  login: (email: string, password: string) =>
    fetch('/api/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password }),
    }).then((r) => parseJson<{ token: string; email: string; user: PortalUser }>(r)),

  me: (token: string) =>
    fetch('/api/auth/me', {
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) => parseJson<{ user: PortalUser }>(r)),

  // Portal Pelanggan
  getCustomerDevices: (token: string) =>
    fetch('/api/customer/devices', {
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) =>
      parseJson<{
        licenses: DeviceLicense[];
        devices: SyncedDevice[];
        licenseQuota: number;
        quotaUsed: number;
      }>(r),
    ),

  registerDeviceLicense: (
    token: string,
    payload: {
      deviceId: string;
      deviceName: string;
      tier: LicenseTier;
      hardwareVariant?: string;
      panelWidth?: number;
      panelHeight?: number;
      panelCols?: number;
      panelRows?: number;
      licenseEpoch?: number;
    },
  ) =>
    fetch('/api/customer/devices', {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    }).then((r) => parseJson<{ license: DeviceLicense }>(r)),

  pushDeviceConfig: (token: string, deviceId: string, config: Partial<PendingJwsConfig>) =>
    fetch(`/api/customer/devices/${encodeURIComponent(deviceId)}/config`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(config),
    }).then((r) => parseJson<{ status: string; pendingConfig: PendingJwsConfig }>(r)),

  getCustomerFirmwares: (token: string) =>
    fetch('/api/customer/firmwares', {
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) => parseJson<{ firmwares: Array<FirmwareRelease & { downloadUrl: string }> }>(r)),

  downloadLicensedFirmware: async (token: string, firmwareId: string, deviceId: string, fileName: string) => {
    const res = await fetch(
      `/api/customer/firmware/${encodeURIComponent(firmwareId)}/download?deviceId=${encodeURIComponent(deviceId)}`,
      { headers: { Authorization: `Bearer ${token}` } },
    );
    if (!res.ok) {
      const data = (await res.json().catch(() => ({}))) as { error?: string };
      throw new Error(data.error || `HTTP ${res.status}`);
    }
    const blob = await res.blob();
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = fileName;
    a.click();
    URL.revokeObjectURL(url);
  },

  // Studio Programmer
  getProgrammerFirmwares: (token: string) =>
    fetch('/api/programmer/firmwares', {
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) => parseJson<{ firmwares: Array<FirmwareRelease & { downloadUrl: string }> }>(r)),

  uploadDraftFirmware: (token: string, formData: FormData) =>
    fetch('/api/programmer/firmware', {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: formData,
    }).then((r) => parseJson<{ firmware: FirmwareRelease }>(r)),

  // Studio Super Admin
  uploadFirmware: (token: string, formData: FormData) =>
    fetch('/api/admin/firmware', {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: formData,
    }).then((r) => parseJson<{ firmware: FirmwareRelease }>(r)),

  updateFirmwareStatus: (token: string, id: string, status: FirmwareReleaseStatus) =>
    fetch(`/api/admin/firmware/${encodeURIComponent(id)}/status`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ status }),
    }).then((r) => parseJson<{ firmware: FirmwareRelease }>(r)),

  deleteFirmware: (token: string, id: string) =>
    fetch(`/api/admin/firmware/${id}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) => parseJson<{ status: string }>(r)),

  uploadApp: (token: string, formData: FormData) =>
    fetch('/api/admin/app', {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: formData,
    }).then((r) => parseJson<{ app: AppRelease }>(r)),

  deleteApp: (token: string, id: string) =>
    fetch(`/api/admin/app/${id}`, {
      method: 'DELETE',
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) => parseJson<{ status: string }>(r)),

  getUsers: (token: string) =>
    fetch('/api/admin/users', {
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) => parseJson<{ users: PortalUser[] }>(r)),

  createUser: (
    token: string,
    payload: { name: string; email: string; password: string; role: PortalRole; licenseQuota: number },
  ) =>
    fetch('/api/admin/users', {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    }).then((r) => parseJson<{ user: PortalUser }>(r)),

  updateUser: (
    token: string,
    id: string,
    payload: { role?: PortalRole; licenseQuota?: number; disabled?: boolean },
  ) =>
    fetch(`/api/admin/users/${encodeURIComponent(id)}`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    }).then((r) => parseJson<{ user: PortalUser }>(r)),

  getLicenses: (token: string) =>
    fetch('/api/admin/licenses', {
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) => parseJson<{ licenses: DeviceLicense[] }>(r)),

  overrideLicense: (
    token: string,
    payload: {
      deviceId: string;
      deviceName: string;
      tier: LicenseTier;
      ownerEmail?: string;
      panelWidth?: number;
      panelHeight?: number;
      panelCols?: number;
      panelRows?: number;
      licenseEpoch?: number;
    },
  ) =>
    fetch('/api/admin/licenses/override', {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    }).then((r) => parseJson<{ license: DeviceLicense }>(r)),

  revokeLicense: (token: string, deviceId: string, revoked: boolean, activationCode?: string) =>
    fetch(`/api/admin/licenses/${encodeURIComponent(deviceId)}/revoke`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ revoked, activationCode }),
    }).then((r) => parseJson<{ license: DeviceLicense }>(r)),

  savePricing: (token: string, packages: JwsPackageItem[], modules: JwsModuleAddon[]) =>
    fetch('/api/admin/pricing', {
      method: 'PUT',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ packages, modules }),
    }).then((r) => parseJson<{ packages: JwsPackageItem[]; modules: JwsModuleAddon[] }>(r)),

  getDomain: (token: string) =>
    fetch('/api/admin/domain', {
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) => parseJson<{ domain: DomainCloudflareSettings; nginxConfig: string }>(r)),

  saveDomain: (token: string, payload: Partial<DomainCloudflareSettings> & { cfApiToken?: string }) =>
    fetch('/api/admin/domain', {
      method: 'PUT',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
    }).then((r) => parseJson<{ domain: DomainCloudflareSettings; nginxConfig: string }>(r)),

  syncCloudflare: (token: string, cfApiToken?: string) =>
    fetch('/api/admin/domain/cloudflare-sync', {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ cfApiToken }),
    }).then((r) => parseJson<{ domain: DomainCloudflareSettings }>(r)),

  getDevices: (token: string) =>
    fetch('/api/admin/devices', {
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) => parseJson<{ devices: SyncedDevice[] }>(r)),

  triggerDeviceOta: (token: string, deviceId: string, version?: string) =>
    fetch(`/api/admin/devices/${encodeURIComponent(deviceId)}/ota`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ version }),
    }).then((r) => parseJson<{ device: SyncedDevice }>(r)),

  getOrders: (token: string) =>
    fetch('/api/admin/orders', {
      headers: { Authorization: `Bearer ${token}` },
    }).then((r) => parseJson<{ orders: JwsOrder[] }>(r)),

  updateOrderStatus: (token: string, id: string, status: JwsOrder['status']) =>
    fetch(`/api/admin/orders/${id}`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ status }),
    }).then((r) => parseJson<{ order: JwsOrder }>(r)),
};
