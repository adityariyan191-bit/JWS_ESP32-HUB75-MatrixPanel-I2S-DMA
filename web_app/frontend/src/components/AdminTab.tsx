import { useCallback, useEffect, useState } from 'react';
import type {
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
} from '@jws/shared';
import {
  CheckCircle2,
  Cloud,
  Copy,
  KeyRound,
  LogOut,
  Plus,
  Save,
  Server,
  ShieldAlert,
  Trash2,
  Upload,
} from 'lucide-react';
import { formatBytes, formatIdr, portalApi, type PublicManifest } from '../api';

interface Props {
  manifest: PublicManifest;
  token: string | null;
  user: PortalUser | null;
  onLogin: (token: string, user?: PortalUser) => void;
  onLogout: () => void;
  onRefresh: () => Promise<void>;
}

export function AdminTab({ manifest, token, user, onLogin, onLogout, onRefresh }: Props) {
  const [email, setEmail] = useState('admin@aljannah.id');
  const [password, setPassword] = useState('');
  const [loginErr, setLoginErr] = useState('');

  const [section, setSection] = useState<'releases' | 'access' | 'pricing' | 'domain' | 'fleet'>(
    'releases',
  );
  const [toast, setToast] = useState<string>('');

  // State unggah & tinjauan rilis
  const [allFirmwares, setAllFirmwares] = useState<Array<FirmwareRelease & { downloadUrl: string }>>([]);
  const [fwVersion, setFwVersion] = useState('v1.5.0');
  const [fwVersionCode, setFwVersionCode] = useState('150');
  const [fwTier, setFwTier] = useState<LicenseTier>('STD');
  const [fwChannel, setFwChannel] = useState<'Stable' | 'Beta' | 'VIP'>('Stable');
  const [fwPcb, setFwPcb] = useState('all');
  const [fwMinApp, setFwMinApp] = useState('1.0.0');
  const [fwLog, setFwLog] = useState('');
  const [fwFile, setFwFile] = useState<File | null>(null);

  const [apkVerName, setApkVerName] = useState('1.1.0');
  const [apkVerCode, setApkVerCode] = useState('2');
  const [apkMinFw, setApkMinFw] = useState('v1.4.0');
  const [apkLog, setApkLog] = useState('');
  const [apkFile, setApkFile] = useState<File | null>(null);

  // State pengguna & lisensi
  const [users, setUsers] = useState<PortalUser[]>([]);
  const [licenses, setLicenses] = useState<DeviceLicense[]>([]);
  const [newUserName, setNewUserName] = useState('');
  const [newUserEmail, setNewUserEmail] = useState('');
  const [newUserPw, setNewUserPw] = useState('');
  const [newUserRole, setNewUserRole] = useState<PortalRole>('PROGRAMMER');
  const [newUserQuota, setNewUserQuota] = useState('10');

  const [ovDevId, setOvDevId] = useState('');
  const [ovDevName, setOvDevName] = useState('');
  const [ovOwnerEmail, setOvOwnerEmail] = useState('');
  const [ovTier, setOvTier] = useState<LicenseTier>('PRO');

  // State paket harga & modul
  const [packages, setPackages] = useState<JwsPackageItem[]>(manifest.catalog.packages);
  const [modules, setModules] = useState<JwsModuleAddon[]>(manifest.catalog.modules);

  // State domain & Cloudflare
  const [domainCfg, setDomainCfg] = useState<DomainCloudflareSettings | null>(null);
  const [cfTokenInput, setCfTokenInput] = useState('');
  const [nginxConfig, setNginxConfig] = useState('');

  // State armada perangkat & pesanan
  const [devices, setDevices] = useState<SyncedDevice[]>([]);
  const [orders, setOrders] = useState<JwsOrder[]>([]);

  useEffect(() => {
    setPackages(manifest.catalog.packages);
    setModules(manifest.catalog.modules);
  }, [manifest]);

  const loadAdminData = useCallback(async () => {
    if (!token || user?.role !== 'SUPER_ADMIN') return;
    try {
      const [d, dev, ord, fws, usrs, lics] = await Promise.all([
        portalApi.getDomain(token),
        portalApi.getDevices(token),
        portalApi.getOrders(token),
        portalApi.getProgrammerFirmwares(token),
        portalApi.getUsers(token),
        portalApi.getLicenses(token),
      ]);
      setDomainCfg(d.domain);
      setNginxConfig(d.nginxConfig);
      setDevices(dev.devices);
      setOrders(ord.orders);
      setAllFirmwares(fws.firmwares);
      setUsers(usrs.users);
      setLicenses(lics.licenses);
    } catch {
      // Kesalahan ditangani di tingkat pemanggilan aksi
    }
  }, [token, user]);

  useEffect(() => {
    void loadAdminData();
  }, [loadAdminData]);

  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoginErr('');
    try {
      const res = await portalApi.login(email, password);
      onLogin(res.token, res.user);
      setPassword('');
    } catch (err) {
      setLoginErr(err instanceof Error ? err.message : 'Login gagal');
    }
  };

  if (!token) {
    return (
      <div className="card" style={{ maxWidth: 440, margin: '24px auto' }}>
        <h2 style={{ marginTop: 0 }}>Login Super Admin Studio</h2>
        <p className="muted" style={{ fontSize: '0.88rem' }}>
          Khusus Super Admin untuk menyetujui rilis DRAFT menjadi PUBLISHED, kelola user &amp; kuota
          lisensi, pricing, Cloudflare DNS, dan Nginx UI.
        </p>
        <form onSubmit={handleLogin}>
          <div className="field">
            <label>Email Super Admin</label>
            <input
              className="input"
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              required
            />
          </div>
          <div className="field">
            <label>Password</label>
            <input
              className="input"
              type="password"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              placeholder="Default: admin1234"
              required
            />
          </div>
          {loginErr && (
            <div className="alert" style={{ color: 'var(--danger)', marginBottom: 12 }}>
              {loginErr}
            </div>
          )}
          <button type="submit" className="btn btn-primary" style={{ width: '100%', marginTop: 8 }}>
            Masuk Super Admin
          </button>
        </form>
      </div>
    );
  }

  if (user && user.role !== 'SUPER_ADMIN') {
    return (
      <div className="card stack" style={{ maxWidth: 540, margin: '24px auto' }}>
        <div className="row">
          <ShieldAlert size={22} color="var(--warning)" />
          <h3 style={{ margin: 0 }}>Akses Terbatas (Super Admin Only)</h3>
        </div>
        <p className="muted" style={{ margin: 0 }}>
          Anda sedang masuk sebagai <strong>{user.email}</strong> (role:{' '}
          <span className="pill pill-info">{user.role}</span>). Silakan gunakan tab{' '}
          <strong>Update &amp; OTA</strong> untuk dashboard sesuai role Anda, atau keluar untuk login
          sebagai Super Admin.
        </p>
        <button type="button" className="btn btn-danger" onClick={onLogout}>
          <LogOut size={16} /> Keluar Akun
        </button>
      </div>
    );
  }

  const uploadFw = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!fwFile) return;
    const fd = new FormData();
    fd.append('version', fwVersion);
    fd.append('versionCode', fwVersionCode);
    fd.append('minLicensedTier', fwTier);
    fd.append('channel', fwChannel);
    fd.append('pcbType', fwPcb);
    fd.append('minAppVersion', fwMinApp);
    fd.append('changelog', fwLog);
    fd.append('file', fwFile);
    await portalApi.uploadFirmware(token, fd);
    setFwFile(null);
    setToast('Firmware OTA diterbitkan (PUBLISHED)');
    await loadAdminData();
    await onRefresh();
  };

  const uploadApk = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!apkFile) return;
    const fd = new FormData();
    fd.append('versionName', apkVerName);
    fd.append('versionCode', apkVerCode);
    fd.append('minFirmwareVersion', apkMinFw);
    fd.append('changelog', apkLog);
    fd.append('file', apkFile);
    await portalApi.uploadApp(token, fd);
    setApkFile(null);
    setToast('APK Android berhasil diunggah');
    await onRefresh();
  };

  return (
    <div className="stack">
      <div className="card row between">
        <div className="row">
          <button
            type="button"
            className={`tab-btn ${section === 'releases' ? 'active' : ''}`}
            onClick={() => setSection('releases')}
          >
            Rilis &amp; Review ({allFirmwares.filter((f) => f.status === 'DRAFT').length} DRAFT)
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'access' ? 'active' : ''}`}
            onClick={() => setSection('access')}
          >
            User &amp; Lisensi ({licenses.length})
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'pricing' ? 'active' : ''}`}
            onClick={() => setSection('pricing')}
          >
            Pricing
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'domain' ? 'active' : ''}`}
            onClick={() => setSection('domain')}
          >
            Cloudflare &amp; Nginx
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'fleet' ? 'active' : ''}`}
            onClick={() => setSection('fleet')}
          >
            Sync Device &amp; Order ({orders.length})
          </button>
        </div>
        <button type="button" className="btn btn-danger" onClick={onLogout}>
          <LogOut size={16} /> Keluar
        </button>
      </div>

      {toast && (
        <div className="alert" style={{ color: 'var(--success)' }}>
          {toast}
        </div>
      )}

      {section === 'releases' && (
        <div className="grid-2">
          <div className="card">
            <h3 style={{ marginTop: 0 }}>Unggah &amp; Review Firmware ESP32 (.bin)</h3>
            <form onSubmit={uploadFw} className="stack">
              <div className="grid-3">
                <div className="field">
                  <label>Versi Semver</label>
                  <input className="input" value={fwVersion} onChange={(e) => setFwVersion(e.target.value)} required />
                </div>
                <div className="field">
                  <label>Version Code</label>
                  <input className="input" type="number" value={fwVersionCode} onChange={(e) => setFwVersionCode(e.target.value)} required />
                </div>
                <div className="field">
                  <label>Min. Tier</label>
                  <select className="select" value={fwTier} onChange={(e) => setFwTier(e.target.value as LicenseTier)}>
                    <option value="STD">STD</option>
                    <option value="PRO">PRO</option>
                  </select>
                </div>
              </div>
              <div className="grid-3">
                <div className="field">
                  <label>Target PCB</label>
                  <select className="select" value={fwPcb} onChange={(e) => setFwPcb(e.target.value)}>
                    <option value="all">Semua PCB (A–D)</option>
                    <option value="1">PCB Tipe A</option>
                    <option value="2">PCB Tipe B</option>
                    <option value="3">PCB Tipe C</option>
                    <option value="4">PCB Tipe D</option>
                  </select>
                </div>
                <div className="field">
                  <label>Channel</label>
                  <select
                    className="select"
                    value={fwChannel}
                    onChange={(e) => setFwChannel(e.target.value as 'Stable' | 'Beta' | 'VIP')}
                  >
                    <option value="Stable">Stable</option>
                    <option value="Beta">Beta</option>
                    <option value="VIP">VIP</option>
                  </select>
                </div>
                <div className="field">
                  <label>Min. Versi Aplikasi</label>
                  <input className="input" value={fwMinApp} onChange={(e) => setFwMinApp(e.target.value)} />
                </div>
              </div>
              <div className="field">
                <label>Catatan Rilis</label>
                <input className="input" value={fwLog} onChange={(e) => setFwLog(e.target.value)} placeholder="Perbaikan & fitur baru..." />
              </div>
              <div className="field">
                <label>File Binary (.bin)</label>
                <input className="input" type="file" accept=".bin" onChange={(e) => setFwFile(e.target.files?.[0] || null)} required />
              </div>
              <button type="submit" className="btn btn-primary" disabled={!fwFile}>
                <Upload size={16} /> Terbitkan Langsung (PUBLISHED)
              </button>
            </form>
            <hr style={{ margin: '18px 0', borderColor: 'var(--border)' }} />
            <div className="stack">
              {allFirmwares.map((fw) => (
                <div key={fw.id} className="stat-chip stack" style={{ gap: 6 }}>
                  <div className="row between">
                    <strong>
                      {fw.version} (code {fw.versionCode}) • {formatBytes(fw.sizeBytes)}
                    </strong>
                    <span
                      className={`pill ${
                        fw.status === 'PUBLISHED'
                          ? 'pill-success'
                          : fw.status === 'DRAFT'
                            ? 'pill-warn'
                            : 'pill-danger'
                      }`}
                    >
                      {fw.status}
                    </span>
                  </div>
                  <div className="muted mono" style={{ fontSize: '0.75rem' }}>
                    Uploader: {fw.uploadedBy} • Tier {fw.minLicensedTier} • SHA256: {fw.sha256.slice(0, 16)}...
                  </div>
                  <div className="row">
                    {fw.status !== 'PUBLISHED' && (
                      <button
                        type="button"
                        className="btn btn-primary"
                        onClick={async () => {
                          await portalApi.updateFirmwareStatus(token, fw.id, 'PUBLISHED');
                          setToast(`${fw.version} disetujui menjadi PUBLISHED`);
                          await loadAdminData();
                          await onRefresh();
                        }}
                      >
                        <CheckCircle2 size={15} /> Approve &amp; Publish
                      </button>
                    )}
                    {fw.status === 'PUBLISHED' && (
                      <button
                        type="button"
                        className="btn"
                        onClick={async () => {
                          await portalApi.updateFirmwareStatus(token, fw.id, 'DEPRECATED');
                          await loadAdminData();
                          await onRefresh();
                        }}
                      >
                        Arsipkan (DEPRECATED)
                      </button>
                    )}
                    <button
                      type="button"
                      className="btn btn-danger"
                      onClick={async () => {
                        await portalApi.deleteFirmware(token, fw.id);
                        await loadAdminData();
                        await onRefresh();
                      }}
                    >
                      <Trash2 size={15} />
                    </button>
                  </div>
                </div>
              ))}
            </div>
          </div>

          <div className="card">
            <h3 style={{ marginTop: 0 }}>Unggah Aplikasi Android (.apk)</h3>
            <form onSubmit={uploadApk}>
              <div className="grid-2">
                <div className="field">
                  <label>Version Name</label>
                  <input className="input" value={apkVerName} onChange={(e) => setApkVerName(e.target.value)} required />
                </div>
                <div className="field">
                  <label>Version Code</label>
                  <input className="input" type="number" value={apkVerCode} onChange={(e) => setApkVerCode(e.target.value)} />
                </div>
              </div>
              <div className="field">
                <label>Min. Versi Firmware ESP32</label>
                <input className="input" value={apkMinFw} onChange={(e) => setApkMinFw(e.target.value)} />
              </div>
              <div className="field">
                <label>Catatan Rilis</label>
                <input className="input" value={apkLog} onChange={(e) => setApkLog(e.target.value)} placeholder="Update UI & OTA sync..." />
              </div>
              <div className="field">
                <label>File APK (.apk)</label>
                <input className="input" type="file" accept=".apk" onChange={(e) => setApkFile(e.target.files?.[0] || null)} required />
              </div>
              <button type="submit" className="btn btn-primary" disabled={!apkFile}>
                <Upload size={16} /> Terbitkan APK Android
              </button>
            </form>
            <hr style={{ margin: '18px 0', borderColor: 'var(--border)' }} />
            <div className="stack">
              {manifest.apps.map((app) => (
                <div key={app.id} className="row between">
                  <div>
                    <strong>v{app.versionName}</strong> (build {app.versionCode}) • {formatBytes(app.sizeBytes)}
                    <div className="muted mono" style={{ fontSize: '0.75rem' }}>
                      SHA256: {app.sha256.slice(0, 16)}...
                    </div>
                  </div>
                  <button
                    type="button"
                    className="btn btn-danger"
                    onClick={async () => {
                      await portalApi.deleteApp(token, app.id);
                      await onRefresh();
                    }}
                  >
                    <Trash2 size={15} />
                  </button>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}

      {section === 'access' && (
        <div className="grid-2">
          <div className="card stack">
            <h3 style={{ margin: 0 }}>Manajemen Akun &amp; Kuota Lisensi ({users.length})</h3>
            <form
              className="stack"
              onSubmit={async (e) => {
                e.preventDefault();
                await portalApi.createUser(token, {
                  name: newUserName,
                  email: newUserEmail,
                  password: newUserPw,
                  role: newUserRole,
                  licenseQuota: Number.parseInt(newUserQuota, 10) || 3,
                });
                setNewUserName('');
                setNewUserEmail('');
                setNewUserPw('');
                setToast('Akun baru berhasil dibuat');
                await loadAdminData();
              }}
            >
              <div className="grid-2">
                <div className="field">
                  <label>Nama</label>
                  <input
                    className="input"
                    value={newUserName}
                    onChange={(e) => setNewUserName(e.target.value)}
                    required
                  />
                </div>
                <div className="field">
                  <label>Email</label>
                  <input
                    className="input"
                    type="email"
                    value={newUserEmail}
                    onChange={(e) => setNewUserEmail(e.target.value)}
                    required
                  />
                </div>
              </div>
              <div className="grid-3">
                <div className="field">
                  <label>Password</label>
                  <input
                    className="input"
                    type="password"
                    minLength={6}
                    value={newUserPw}
                    onChange={(e) => setNewUserPw(e.target.value)}
                    required
                  />
                </div>
                <div className="field">
                  <label>Role</label>
                  <select
                    className="select"
                    value={newUserRole}
                    onChange={(e) => setNewUserRole(e.target.value as PortalRole)}
                  >
                    <option value="CUSTOMER">CUSTOMER</option>
                    <option value="PROGRAMMER">PROGRAMMER</option>
                    <option value="SUPER_ADMIN">SUPER_ADMIN</option>
                  </select>
                </div>
                <div className="field">
                  <label>Kuota Lisensi</label>
                  <input
                    className="input"
                    type="number"
                    min={0}
                    value={newUserQuota}
                    onChange={(e) => setNewUserQuota(e.target.value)}
                  />
                </div>
              </div>
              <button type="submit" className="btn btn-primary">
                <Plus size={16} /> Tambah User
              </button>
            </form>
            <hr style={{ borderColor: 'var(--border)', width: '100%' }} />
            <div className="stack">
              {users.map((u) => (
                <div key={u.id} className="stat-chip stack" style={{ gap: 8 }}>
                  <div className="row between">
                    <div>
                      <strong>{u.name}</strong>
                      <div className="muted mono" style={{ fontSize: '0.8rem' }}>
                        {u.email}
                      </div>
                    </div>
                    <span className="pill pill-info">{u.role}</span>
                  </div>
                  <div className="row between">
                    <span className="muted" style={{ fontSize: '0.82rem' }}>
                      Kuota Lisensi: <strong>{u.licenseQuota}</strong>
                    </span>
                    <div className="row">
                      <button
                        type="button"
                        className="btn"
                        disabled={u.licenseQuota <= 0}
                        onClick={async () => {
                          await portalApi.updateUser(token, u.id, {
                            licenseQuota: Math.max(0, u.licenseQuota - 1),
                          });
                          await loadAdminData();
                        }}
                      >
                        -1 Kuota
                      </button>
                      <button
                        type="button"
                        className="btn btn-primary"
                        onClick={async () => {
                          await portalApi.updateUser(token, u.id, {
                            licenseQuota: u.licenseQuota + 1,
                          });
                          await loadAdminData();
                        }}
                      >
                        +1 Kuota
                      </button>
                    </div>
                  </div>
                </div>
              ))}
            </div>
          </div>

          <div className="card stack">
            <div className="row">
              <KeyRound size={20} color="var(--primary)" />
              <h3 style={{ margin: 0 }}>Override &amp; Revoke Lisensi HMAC ({licenses.length})</h3>
            </div>
            <form
              className="stack"
              onSubmit={async (e) => {
                e.preventDefault();
                const res = await portalApi.overrideLicense(token, {
                  deviceId: ovDevId,
                  deviceName: ovDevName || `JWS ${ovDevId}`,
                  tier: ovTier,
                  ownerEmail: ovOwnerEmail || undefined,
                });
                setOvDevId('');
                setOvDevName('');
                setToast(`Kode aktivasi ${res.license.deviceId}: ${res.license.activationCode}`);
                await loadAdminData();
              }}
            >
              <div className="grid-2">
                <div className="field">
                  <label>Device_ID</label>
                  <input
                    className="input mono"
                    value={ovDevId}
                    onChange={(e) => setOvDevId(e.target.value.toUpperCase())}
                    placeholder="JWS-A4CF12-89B0"
                    required
                  />
                </div>
                <div className="field">
                  <label>Tier Lisensi</label>
                  <select
                    className="select"
                    value={ovTier}
                    onChange={(e) => setOvTier(e.target.value as LicenseTier)}
                  >
                    <option value="PRO">PRO</option>
                    <option value="STD">STD</option>
                  </select>
                </div>
              </div>
              <div className="grid-2">
                <div className="field">
                  <label>Nama Perangkat</label>
                  <input
                    className="input"
                    value={ovDevName}
                    onChange={(e) => setOvDevName(e.target.value)}
                    placeholder="Masjid Agung"
                  />
                </div>
                <div className="field">
                  <label>Email Pemilik (opsional)</label>
                  <input
                    className="input"
                    type="email"
                    value={ovOwnerEmail}
                    onChange={(e) => setOvOwnerEmail(e.target.value)}
                  />
                </div>
              </div>
              <button type="submit" className="btn btn-primary">
                <KeyRound size={16} /> Generate Kode Aktivasi (Admin Override)
              </button>
            </form>
            <hr style={{ borderColor: 'var(--border)', width: '100%' }} />
            <div className="stack">
              {licenses.map((lic) => (
                <div key={lic.deviceId} className="stat-chip stack" style={{ gap: 6 }}>
                  <div className="row between">
                    <strong className="mono">{lic.deviceId}</strong>
                    <span className={`pill ${lic.revoked ? 'pill-danger' : 'pill-success'}`}>
                      {lic.revoked ? 'REVOKED' : `ACTIVE (${lic.tier})`}
                    </span>
                  </div>
                  <div className="muted" style={{ fontSize: '0.82rem' }}>
                    Pemilik: {lic.ownerEmail} • {lic.deviceName}
                  </div>
                  <div className="code-box mono">{lic.activationCode}</div>
                  <button
                    type="button"
                    className={`btn ${lic.revoked ? 'btn-primary' : 'btn-danger'}`}
                    onClick={async () => {
                      await portalApi.revokeLicense(token, lic.deviceId, !lic.revoked);
                      await loadAdminData();
                    }}
                  >
                    {lic.revoked ? 'Aktifkan Kembali' : 'Cabut Lisensi (Revoke)'}
                  </button>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}

      {section === 'pricing' && (
        <div className="card stack">
          <div className="row between">
            <h3 style={{ margin: 0 }}>Pengaturan Harga Paket JWS &amp; Modul</h3>
            <button
              type="button"
              className="btn btn-primary"
              onClick={async () => {
                await portalApi.savePricing(token, packages, modules);
                setToast('Harga paket dan modul diperbarui');
                await onRefresh();
              }}
            >
              <Save size={16} /> Simpan Semua Harga
            </button>
          </div>
          <h4>Paket Utama</h4>
          {packages.map((pkg, idx) => (
            <div key={pkg.id} className="admin-price-row">
              <div className="field">
                <label>Nama Paket ({pkg.id})</label>
                <input
                  className="input"
                  value={pkg.name}
                  onChange={(e) => {
                    const next = [...packages];
                    next[idx] = { ...pkg, name: e.target.value };
                    setPackages(next);
                  }}
                />
              </div>
              <div className="field">
                <label>Harga Dasar (Rp)</label>
                <input
                  className="input"
                  type="number"
                  value={pkg.basePriceIdr}
                  onChange={(e) => {
                    const next = [...packages];
                    next[idx] = { ...pkg, basePriceIdr: Number(e.target.value) || 0 };
                    setPackages(next);
                  }}
                />
              </div>
              <div className="field">
                <label>Extra Panel / Unit (Rp)</label>
                <input
                  className="input"
                  type="number"
                  value={pkg.pricePerExtraPanelIdr}
                  onChange={(e) => {
                    const next = [...packages];
                    next[idx] = { ...pkg, pricePerExtraPanelIdr: Number(e.target.value) || 0 };
                    setPackages(next);
                  }}
                />
              </div>
            </div>
          ))}
          <div className="row between">
            <h4>Modul Tambahan</h4>
            <button
              type="button"
              className="btn"
              onClick={() =>
                setModules((prev) => [
                  ...prev,
                  {
                    id: `mod-${Date.now()}`,
                    name: 'Modul Baru',
                    category: 'hardware',
                    description: 'Deskripsi modul tambahan',
                    priceIdr: 100000,
                    active: true,
                  },
                ])
              }
            >
              <Plus size={16} /> Tambah Modul
            </button>
          </div>
          {modules.map((mod, idx) => (
            <div key={mod.id} className="admin-price-row">
              <div className="field">
                <label>Nama Modul</label>
                <input
                  className="input"
                  value={mod.name}
                  onChange={(e) => {
                    const next = [...modules];
                    next[idx] = { ...mod, name: e.target.value };
                    setModules(next);
                  }}
                />
              </div>
              <div className="field">
                <label>Harga Modul (Rp)</label>
                <input
                  className="input"
                  type="number"
                  value={mod.priceIdr}
                  onChange={(e) => {
                    const next = [...modules];
                    next[idx] = { ...mod, priceIdr: Number(e.target.value) || 0 };
                    setModules(next);
                  }}
                />
              </div>
              <div className="field" style={{ justifyContent: 'flex-end' }}>
                <label>Aksi</label>
                <button
                  type="button"
                  className="btn btn-danger"
                  onClick={() => setModules((prev) => prev.filter((m) => m.id !== mod.id))}
                >
                  <Trash2 size={15} /> Hapus
                </button>
              </div>
            </div>
          ))}
        </div>
      )}

      {section === 'domain' && domainCfg && (
        <div className="grid-2">
          <div className="card">
            <div className="row">
              <Cloud size={20} />
              <h3 style={{ margin: 0 }}>Pengaturan Domain &amp; Cloudflare</h3>
            </div>
            <div className="field" style={{ marginTop: 12 }}>
              <label>Domain Publik (untuk Web, APK &amp; ESP32 OTA)</label>
              <input
                className="input"
                value={domainCfg.domain}
                onChange={(e) => setDomainCfg({ ...domainCfg, domain: e.target.value })}
              />
            </div>
            <div className="grid-2">
              <div className="field">
                <label>Tipe Record DNS</label>
                <select
                  className="select"
                  value={domainCfg.cfRecordType}
                  onChange={(e) =>
                    setDomainCfg({ ...domainCfg, cfRecordType: e.target.value as 'A' | 'CNAME' })
                  }
                >
                  <option value="A">A Record (IP Publik Proxmox)</option>
                  <option value="CNAME">CNAME (Tunnel / DDNS)</option>
                </select>
              </div>
              <div className="field">
                <label>Target IP / Hostname Server</label>
                <input
                  className="input"
                  value={domainCfg.cfTargetIpOrHost}
                  onChange={(e) => setDomainCfg({ ...domainCfg, cfTargetIpOrHost: e.target.value })}
                  placeholder="203.0.113.10"
                />
              </div>
            </div>
            <div className="grid-2">
              <div className="field">
                <label>Cloudflare Zone ID</label>
                <input
                  className="input"
                  value={domainCfg.cfZoneId}
                  onChange={(e) => setDomainCfg({ ...domainCfg, cfZoneId: e.target.value })}
                />
              </div>
              <div className="field">
                <label>Mode SSL Cloudflare</label>
                <select
                  className="select"
                  value={domainCfg.sslMode}
                  onChange={(e) =>
                    setDomainCfg({
                      ...domainCfg,
                      sslMode: e.target.value as DomainCloudflareSettings['sslMode'],
                    })
                  }
                >
                  <option value="full_strict">Full (Strict)</option>
                  <option value="full">Full</option>
                  <option value="flexible">Flexible</option>
                </select>
              </div>
            </div>
            <div className="grid-2">
              <div className="field">
                <label>Upstream Host PM2</label>
                <input
                  className="input"
                  value={domainCfg.upstreamHost}
                  onChange={(e) => setDomainCfg({ ...domainCfg, upstreamHost: e.target.value })}
                />
              </div>
              <div className="field">
                <label>Port PM2 Backend</label>
                <input
                  className="input"
                  type="number"
                  value={domainCfg.backendPort}
                  onChange={(e) =>
                    setDomainCfg({ ...domainCfg, backendPort: Number(e.target.value) || 4000 })
                  }
                />
              </div>
            </div>
            <div className="field">
              <label>
                Cloudflare API Token ({domainCfg.cfApiTokenConfigured ? 'Tersimpan di server' : 'Belum diisi'})
              </label>
              <input
                className="input"
                type="password"
                value={cfTokenInput}
                onChange={(e) => setCfTokenInput(e.target.value)}
                placeholder="Isi token DNS Edit untuk sinkron otomatis"
              />
            </div>
            <label className="row" style={{ marginBottom: 12 }}>
              <input
                type="checkbox"
                checked={domainCfg.cloudflareProxied}
                onChange={(e) => setDomainCfg({ ...domainCfg, cloudflareProxied: e.target.checked })}
              />
              <span>Aktifkan Cloudflare Orange Cloud (Proxied + CF-Connecting-IP)</span>
            </label>
            {domainCfg.lastCfStatus && (
              <div className="muted" style={{ fontSize: '0.84rem', marginBottom: 10 }}>
                Status terakhir: {domainCfg.lastCfStatus}
              </div>
            )}
            <div className="row">
              <button
                type="button"
                className="btn btn-primary"
                onClick={async () => {
                  const res = await portalApi.saveDomain(token, {
                    ...domainCfg,
                    cfApiToken: cfTokenInput || undefined,
                  });
                  setDomainCfg(res.domain);
                  setNginxConfig(res.nginxConfig);
                  setCfTokenInput('');
                  setToast('Konfigurasi domain & Nginx UI disimpan');
                }}
              >
                <Save size={16} /> Simpan Pengaturan
              </button>
              <button
                type="button"
                className="btn"
                onClick={async () => {
                  try {
                    const res = await portalApi.syncCloudflare(token, cfTokenInput || undefined);
                    setDomainCfg(res.domain);
                    setToast('DNS Cloudflare berhasil disinkronkan');
                  } catch (err) {
                    setToast(err instanceof Error ? err.message : 'Gagal sinkron Cloudflare');
                  }
                }}
              >
                <Cloud size={16} /> Sinkron DNS ke Cloudflare
              </button>
            </div>
          </div>

          <div className="card stack">
            <div className="row between">
              <div className="row">
                <Server size={20} />
                <h3 style={{ margin: 0 }}>Template Nginx UI (Proxmox) &amp; PM2</h3>
              </div>
              <button
                type="button"
                className="btn"
                onClick={() => {
                  navigator.clipboard.writeText(nginxConfig);
                  setToast('Konfigurasi Nginx disalin');
                }}
              >
                <Copy size={15} /> Salin Nginx
              </button>
            </div>
            <pre className="code-box mono">{nginxConfig}</pre>
            <h4 style={{ margin: 0 }}>Perintah PM2 Native di Server</h4>
            <pre className="code-box mono">{`cd /opt/jws-portal
npm ci --omit=dev
pm2 start ecosystem.config.cjs --env production
pm2 save`}</pre>
          </div>
        </div>
      )}

      {section === 'fleet' && (
        <div className="grid-2">
          <div className="card stack">
            <h3 style={{ marginTop: 0 }}>Perangkat ESP32 Tersinkron ({devices.length})</h3>
            {devices.length === 0 && <div className="muted">Belum ada perangkat melakukan sync.</div>}
            {devices.map((d) => (
              <div key={d.deviceId} style={{ borderBottom: '1px solid var(--border)', paddingBottom: 10 }}>
                <div className="row between">
                  <strong>{d.name} ({d.deviceId})</strong>
                  <span className="pill pill-info">{d.firmwareVersion}</span>
                </div>
                <div className="muted" style={{ fontSize: '0.82rem' }}>
                  App: {d.appVersion} • IP: {d.ipAddress} • Update via {d.updatedBy}
                </div>
                <div className="row between" style={{ marginTop: 8 }}>
                  <span className="muted" style={{ fontSize: '0.8rem' }}>
                    Antrian OTA: {d.pendingOtaVersion || 'Tidak ada'}
                  </span>
                  <button
                    type="button"
                    className="btn btn-primary"
                    disabled={!manifest.latestFirmware}
                    onClick={async () => {
                      await portalApi.triggerDeviceOta(token, d.deviceId, manifest.latestFirmware?.version);
                      const updated = await portalApi.getDevices(token);
                      setDevices(updated.devices);
                      setToast(`OTA ${manifest.latestFirmware?.version} dijadwalkan untuk ${d.deviceId}`);
                    }}
                  >
                    Jadwalkan Cloud OTA
                  </button>
                </div>
              </div>
            ))}
          </div>

          <div className="card stack">
            <h3 style={{ marginTop: 0 }}>Pesanan Pembelian JWS ({orders.length})</h3>
            {orders.length === 0 && <div className="muted">Belum ada pesanan masuk.</div>}
            {orders.map((ord) => (
              <div key={ord.id} style={{ borderBottom: '1px solid var(--border)', paddingBottom: 10 }}>
                <div className="row between">
                  <strong>{ord.id} • {ord.customerName}</strong>
                  <strong>{formatIdr(ord.totalPriceIdr)}</strong>
                </div>
                <div className="muted" style={{ fontSize: '0.83rem' }}>
                  {ord.mosqueName || '-'} • WA {ord.phone} • {ord.packageName} ({ord.panelCount} panel)
                </div>
                <div className="row" style={{ marginTop: 8 }}>
                  <select
                    className="select"
                    value={ord.status}
                    onChange={async (e) => {
                      await portalApi.updateOrderStatus(token, ord.id, e.target.value as JwsOrder['status']);
                      const list = await portalApi.getOrders(token);
                      setOrders(list.orders);
                    }}
                  >
                    <option value="Baru">Baru</option>
                    <option value="Diproses">Diproses</option>
                    <option value="Selesai">Selesai</option>
                  </select>
                </div>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  );
}
