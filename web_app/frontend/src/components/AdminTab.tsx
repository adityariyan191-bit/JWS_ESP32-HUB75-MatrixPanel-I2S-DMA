import { useEffect, useState } from 'react';
import type {
  DomainCloudflareSettings,
  JwsModuleAddon,
  JwsOrder,
  JwsPackageItem,
  SyncedDevice,
} from '@jws/shared';
import { Cloud, Copy, LogOut, Plus, Save, Server, Trash2, Upload } from 'lucide-react';
import { formatBytes, formatIdr, portalApi, type PublicManifest } from '../api';

interface Props {
  manifest: PublicManifest;
  token: string | null;
  onLogin: (token: string) => void;
  onLogout: () => void;
  onRefresh: () => Promise<void>;
}

export function AdminTab({ manifest, token, onLogin, onLogout, onRefresh }: Props) {
  const [email, setEmail] = useState('admin@aljannah.id');
  const [password, setPassword] = useState('');
  const [loginErr, setLoginErr] = useState('');

  const [section, setSection] = useState<'releases' | 'pricing' | 'domain' | 'fleet'>('releases');
  const [toast, setToast] = useState<string>('');

  // Release upload states
  const [fwVersion, setFwVersion] = useState('v1.4.0');
  const [fwPcb, setFwPcb] = useState('all');
  const [fwMinApp, setFwMinApp] = useState('1.0.0');
  const [fwLog, setFwLog] = useState('');
  const [fwFile, setFwFile] = useState<File | null>(null);

  const [apkVerName, setApkVerName] = useState('1.1.0');
  const [apkVerCode, setApkVerCode] = useState('2');
  const [apkMinFw, setApkMinFw] = useState('v1.3.0');
  const [apkLog, setApkLog] = useState('');
  const [apkFile, setApkFile] = useState<File | null>(null);

  // Pricing states
  const [packages, setPackages] = useState<JwsPackageItem[]>(manifest.catalog.packages);
  const [modules, setModules] = useState<JwsModuleAddon[]>(manifest.catalog.modules);

  // Domain & Cloudflare states
  const [domainCfg, setDomainCfg] = useState<DomainCloudflareSettings | null>(null);
  const [cfTokenInput, setCfTokenInput] = useState('');
  const [nginxConfig, setNginxConfig] = useState('');

  // Fleet & Orders
  const [devices, setDevices] = useState<SyncedDevice[]>([]);
  const [orders, setOrders] = useState<JwsOrder[]>([]);

  useEffect(() => {
    setPackages(manifest.catalog.packages);
    setModules(manifest.catalog.modules);
  }, [manifest]);

  useEffect(() => {
    if (!token) return;
    Promise.all([
      portalApi.getDomain(token),
      portalApi.getDevices(token),
      portalApi.getOrders(token),
    ])
      .then(([d, dev, ord]) => {
        setDomainCfg(d.domain);
        setNginxConfig(d.nginxConfig);
        setDevices(dev.devices);
        setOrders(ord.orders);
      })
      .catch(() => {});
  }, [token]);

  const handleLogin = async (e: React.FormEvent) => {
    e.preventDefault();
    setLoginErr('');
    try {
      const res = await portalApi.login(email, password);
      onLogin(res.token);
      setPassword('');
    } catch (err) {
      setLoginErr(err instanceof Error ? err.message : 'Login gagal');
    }
  };

  if (!token) {
    return (
      <div className="card" style={{ maxWidth: 420, margin: '24px auto' }}>
        <h2 style={{ marginTop: 0 }}>Login Admin Portal</h2>
        <p className="muted" style={{ fontSize: '0.88rem' }}>
          Masuk untuk unggah firmware OTA, rilis APK, atur pricing, Cloudflare DNS, dan Nginx UI.
        </p>
        <form onSubmit={handleLogin}>
          <div className="field">
            <label>Email Admin</label>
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
          <button type="submit" className="btn btn-primary" style={{ width: '100%' }}>
            Masuk Admin
          </button>
        </form>
      </div>
    );
  }

  const uploadFw = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!fwFile) return;
    const fd = new FormData();
    fd.append('version', fwVersion);
    fd.append('pcbType', fwPcb);
    fd.append('minAppVersion', fwMinApp);
    fd.append('changelog', fwLog);
    fd.append('file', fwFile);
    await portalApi.uploadFirmware(token, fd);
    setFwFile(null);
    setToast('Firmware OTA berhasil diunggah');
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
        <div className="nav-tabs">
          <button
            type="button"
            className={`tab-btn ${section === 'releases' ? 'active' : ''}`}
            onClick={() => setSection('releases')}
          >
            Firmware &amp; APK OTA
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'pricing' ? 'active' : ''}`}
            onClick={() => setSection('pricing')}
          >
            Kelola Pricing
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'domain' ? 'active' : ''}`}
            onClick={() => setSection('domain')}
          >
            Domain, Cloudflare &amp; Nginx UI
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'fleet' ? 'active' : ''}`}
            onClick={() => setSection('fleet')}
          >
            Perangkat &amp; Pesanan ({orders.length})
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
            <h3 style={{ marginTop: 0 }}>Unggah Firmware ESP32 (.bin)</h3>
            <form onSubmit={uploadFw}>
              <div className="field">
                <label>Versi Firmware</label>
                <input className="input" value={fwVersion} onChange={(e) => setFwVersion(e.target.value)} required />
              </div>
              <div className="grid-2">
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
                <Upload size={16} /> Terbitkan Firmware OTA
              </button>
            </form>
            <hr style={{ margin: '18px 0', borderColor: 'var(--border)' }} />
            <div className="stack">
              {manifest.firmwares.map((fw) => (
                <div key={fw.id} className="row between">
                  <div>
                    <strong>{fw.version}</strong> ({formatBytes(fw.sizeBytes)})
                    <div className="muted mono" style={{ fontSize: '0.75rem' }}>
                      SHA256: {fw.sha256.slice(0, 16)}...
                    </div>
                  </div>
                  <button
                    type="button"
                    className="btn btn-danger"
                    onClick={async () => {
                      await portalApi.deleteFirmware(token, fw.id);
                      await onRefresh();
                    }}
                  >
                    <Trash2 size={15} />
                  </button>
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
