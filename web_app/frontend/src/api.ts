import type {
  AppRelease,
  DomainCloudflareSettings,
  FirmwareRelease,
  JwsModuleAddon,
  JwsOrder,
  JwsPackageItem,
  SyncedDevice,
} from '@jws/shared';

export interface PublicManifest {
  protocolVersion: string;
  baseUrl: string;
  compatibility: { compatible: boolean; reason: string };
  latestFirmware: (FirmwareRelease & { downloadUrl: string }) | null;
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

async function parseJson<T>(res: Response): Promise<T> {
  const data = (await res.json().catch(() => ({}))) as T & { error?: string };
  if (!res.ok) {
    throw new Error(data.error || `HTTP ${res.status}`);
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

  login: (email: string, password: string) =>
    fetch('/api/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password }),
    }).then((r) => parseJson<{ token: string; email: string }>(r)),

  uploadFirmware: (token: string, formData: FormData) =>
    fetch('/api/admin/firmware', {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: formData,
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
