import { lazy, Suspense, useCallback, useEffect, useState } from 'react';
import {
  PCB_TARGET_LIST,
  PCB_TARGET_META,
  normalizePcbType,
  type DeviceLicense,
  type DomainCloudflareSettings,
  type FirmwareRelease,
  type JwsOrder,
  type LicenseTier,
  type PortalUser,
  type SyncedDevice,
} from '@jws/shared';
import { CheckCircle2, LogOut, ShieldAlert, Trash2, Upload } from 'lucide-react';
import {
  formatBytes,
  formatWaktuRilis,
  portalApi,
  type PublicManifest,
} from '../api';
import {
  BadgeTargetPcb,
  FilterPcbTabs,
  RingkasanRilisPcb,
  filterFirmwaresByPcb,
  type FilterPcbPilihan,
} from './FilterPcbRilis';

// Muat modul admin sekunder secara malas agar ukuran awal Admin Studio lebih kecil
const PanelAkses = lazy(() =>
  import('./admin/PanelAkses').then((m) => ({ default: m.PanelAkses })),
);
const PanelArmada = lazy(() =>
  import('./admin/PanelArmada').then((m) => ({ default: m.PanelArmada })),
);
const PanelDomain = lazy(() =>
  import('./admin/PanelDomain').then((m) => ({ default: m.PanelDomain })),
);
const PanelHarga = lazy(() =>
  import('./admin/PanelHarga').then((m) => ({ default: m.PanelHarga })),
);

type AdminSection = 'releases' | 'access' | 'pricing' | 'domain' | 'fleet';

interface Props {
  manifest: PublicManifest;
  token: string;
  user: PortalUser;
  onLogout: () => void;
  onRefresh: () => Promise<void>;
}

export function AdminTab({
  manifest,
  token,
  user,
  onLogout,
  onRefresh,
}: Props) {

  const [section, setSection] = useState<'releases' | 'access' | 'pricing' | 'domain' | 'fleet'>(
    () => {
      const saved = sessionStorage.getItem('jws_admin_section');
      if (
        saved === 'releases' ||
        saved === 'access' ||
        saved === 'pricing' ||
        saved === 'domain' ||
        saved === 'fleet'
      ) {
        return saved;
      }
      return 'releases';
    },
  );
  const pilihSection = (next: 'releases' | 'access' | 'pricing' | 'domain' | 'fleet') => {
    sessionStorage.setItem('jws_admin_section', next);
    setSection(next);
  };
  const [toast, setToast] = useState<string>('');
  const [errToast, setErrToast] = useState<string>('');
  const [busyAction, setBusyAction] = useState<boolean>(false);
  const [domainLoadErr, setDomainLoadErr] = useState<string>('');

  // State unggah & tinjauan rilis
  const [allFirmwares, setAllFirmwares] = useState<Array<FirmwareRelease & { downloadUrl: string }>>([]);
  const [fwFilterPcb, setFwFilterPcb] = useState<FilterPcbPilihan>('semua');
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

  // State pengguna, lisensi, domain, armada & pesanan
  const [users, setUsers] = useState<PortalUser[]>([]);
  const [licenses, setLicenses] = useState<DeviceLicense[]>([]);
  const [domainCfg, setDomainCfg] = useState<DomainCloudflareSettings | null>(null);
  const [nginxConfig, setNginxConfig] = useState('');
  const [devices, setDevices] = useState<SyncedDevice[]>([]);
  const [orders, setOrders] = useState<JwsOrder[]>([]);
  const [loadingTab, setLoadingTab] = useState(false);

  // Muat hanya API yang dibutuhkan sub-tab aktif agar Admin Studio cepat & hemat bandwidth
  const loadSectionData = useCallback(
    async (target: AdminSection = section) => {
      if (!token || user?.role !== 'SUPER_ADMIN') return;
      setLoadingTab(true);
      try {
        setDomainLoadErr('');
        if (target === 'releases') {
          const fws = await portalApi.getProgrammerFirmwares(token);
          setAllFirmwares(fws.firmwares);
        } else if (target === 'access') {
          const [usrs, lics] = await Promise.all([
            portalApi.getUsers(token),
            portalApi.getLicenses(token),
          ]);
          setUsers(usrs.users);
          setLicenses(lics.licenses);
        } else if (target === 'domain') {
          const d = await portalApi.getDomain(token);
          setDomainCfg(d.domain);
          setNginxConfig(d.nginxConfig);
        } else if (target === 'fleet') {
          const [dev, ord] = await Promise.all([
            portalApi.getDevices(token),
            portalApi.getOrders(token),
          ]);
          setDevices(dev.devices);
          setOrders(ord.orders);
        }
      } catch (err) {
        const pesan = err instanceof Error ? err.message : 'Gagal memuat data admin';
        setDomainLoadErr(pesan);
        setErrToast(pesan);
      } finally {
        setLoadingTab(false);
      }
    },
    [token, user, section],
  );

  const loadAdminData = useCallback(() => loadSectionData(section), [loadSectionData, section]);

  useEffect(() => {
    void loadSectionData(section);
  }, [loadSectionData, section]);

  if (user.role !== 'SUPER_ADMIN') {
    return (
      <div className="card stack" style={{ maxWidth: 540, margin: '24px auto' }}>
        <div className="row">
          <ShieldAlert size={22} color="var(--warning)" />
          <h3 style={{ margin: 0 }}>Akses Terbatas (Super Admin Only)</h3>
        </div>
        <p className="muted" style={{ margin: 0 }}>
          Anda sedang masuk sebagai <strong>{user.email}</strong> (role:{' '}
          <span className="pill pill-info">{user.role}</span>). Silakan gunakan halaman{' '}
          <strong>Portal Saya</strong> untuk dashboard sesuai role Anda, atau keluar untuk login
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
    if (!fwFile || busyAction) return;
    setBusyAction(true);
    setToast('');
    setErrToast('');
    try {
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
      await Promise.all([loadAdminData(), onRefresh()]);
    } catch (err) {
      setErrToast(err instanceof Error ? err.message : 'Gagal menerbitkan firmware');
    } finally {
      setBusyAction(false);
    }
  };

  const uploadApk = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!apkFile || busyAction) return;
    setBusyAction(true);
    setToast('');
    setErrToast('');
    try {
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
    } catch (err) {
      setErrToast(err instanceof Error ? err.message : 'Gagal mengunggah APK');
    } finally {
      setBusyAction(false);
    }
  };

  return (
    <div className="stack">
      <div className="card row between">
        <div className="row">
          <button
            type="button"
            className={`tab-btn ${section === 'releases' ? 'active' : ''}`}
            onClick={() => pilihSection('releases')}
          >
            Rilis &amp; Review ({allFirmwares.filter((f) => f.status === 'DRAFT').length} DRAFT)
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'access' ? 'active' : ''}`}
            onClick={() => pilihSection('access')}
          >
            User &amp; Lisensi{licenses.length > 0 ? ` (${licenses.length})` : ''}
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'pricing' ? 'active' : ''}`}
            onClick={() => pilihSection('pricing')}
          >
            Pricing
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'domain' ? 'active' : ''}`}
            onClick={() => pilihSection('domain')}
          >
            Cloudflare &amp; Nginx
          </button>
          <button
            type="button"
            className={`tab-btn ${section === 'fleet' ? 'active' : ''}`}
            onClick={() => pilihSection('fleet')}
          >
            Sync Device &amp; Order{orders.length > 0 ? ` (${orders.length})` : ''}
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
      {errToast && (
        <div className="alert" style={{ color: 'var(--danger)' }}>
          {errToast}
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
                    {PCB_TARGET_LIST.map((k) => (
                      <option key={k} value={k}>
                        {PCB_TARGET_META[k].label}
                      </option>
                    ))}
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
                <label>File Biner ESP32 (.bin — otomatis dienkripsi .jwspkg)</label>
                <input className="input" type="file" accept=".bin" onChange={(e) => setFwFile(e.target.files?.[0] || null)} required />
              </div>
              <button type="submit" className="btn btn-primary" disabled={!fwFile || busyAction}>
                <Upload size={16} /> Terbitkan Langsung (PUBLISHED)
              </button>
            </form>
            <hr style={{ margin: '18px 0', borderColor: 'var(--border)' }} />
            <div className="stack" style={{ gap: 12 }}>
              <RingkasanRilisPcb
                manifest={manifest}
                selected={fwFilterPcb}
                onSelect={setFwFilterPcb}
              />
              <FilterPcbTabs
                selected={fwFilterPcb}
                onSelect={setFwFilterPcb}
                firmwares={allFirmwares}
              />
              {filterFirmwaresByPcb(allFirmwares, fwFilterPcb).length === 0 ? (
                <div className="stat-chip muted">
                  Belum ada rilis untuk filter {fwFilterPcb === 'semua' ? 'ini' : PCB_TARGET_META[fwFilterPcb].label}.
                </div>
              ) : (
                filterFirmwaresByPcb(allFirmwares, fwFilterPcb).map((fw) => (
                <div key={fw.id} className="stat-chip stack" style={{ gap: 6 }}>
                  <div className="row between">
                    <div className="row" style={{ gap: 8 }}>
                      <strong>
                        {fw.version} (code {fw.versionCode}) • {formatBytes(fw.sizeBytes)}
                      </strong>
                      <BadgeTargetPcb pcbType={fw.pcbType} />
                    </div>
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
                    Target: {PCB_TARGET_META[normalizePcbType(fw.pcbType)].label} • Uploader: {fw.uploadedBy} • Tier{' '}
                    {fw.minLicensedTier} • Dirilis: {formatWaktuRilis(fw.publishedAt || fw.createdAt)} • SHA256:{' '}
                    {fw.sha256.slice(0, 16)}...
                  </div>
                  <div className="row">
                    {fw.status !== 'PUBLISHED' && (
                      <button
                        type="button"
                        className="btn btn-primary"
                        disabled={busyAction}
                        onClick={async () => {
                          setBusyAction(true);
                          setErrToast('');
                          try {
                            await portalApi.updateFirmwareStatus(token, fw.id, 'PUBLISHED');
                            setToast(`${fw.version} disetujui menjadi PUBLISHED`);
                            await Promise.all([loadAdminData(), onRefresh()]);
                          } catch (err) {
                            setErrToast(err instanceof Error ? err.message : 'Gagal approve firmware');
                          } finally {
                            setBusyAction(false);
                          }
                        }}
                      >
                        <CheckCircle2 size={15} /> Approve &amp; Publish
                      </button>
                    )}
                    {fw.status === 'PUBLISHED' && (
                      <button
                        type="button"
                        className="btn"
                        disabled={busyAction}
                        onClick={async () => {
                          setBusyAction(true);
                          setErrToast('');
                          try {
                            await portalApi.updateFirmwareStatus(token, fw.id, 'DEPRECATED');
                            setToast(`${fw.version} diarsipkan (DEPRECATED)`);
                            await Promise.all([loadAdminData(), onRefresh()]);
                          } catch (err) {
                            setErrToast(err instanceof Error ? err.message : 'Gagal mengarsipkan firmware');
                          } finally {
                            setBusyAction(false);
                          }
                        }}
                      >
                        Arsipkan (DEPRECATED)
                      </button>
                    )}
                    <button
                      type="button"
                      className="btn btn-danger"
                      disabled={busyAction}
                      onClick={async () => {
                        setBusyAction(true);
                        setErrToast('');
                        try {
                          await portalApi.deleteFirmware(token, fw.id);
                          setToast(`${fw.version} dihapus`);
                          await Promise.all([loadAdminData(), onRefresh()]);
                        } catch (err) {
                          setErrToast(err instanceof Error ? err.message : 'Gagal menghapus firmware');
                        } finally {
                          setBusyAction(false);
                        }
                      }}
                    >
                      <Trash2 size={15} />
                    </button>
                  </div>
                </div>
              )))}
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
              <button type="submit" className="btn btn-primary" disabled={!apkFile || busyAction}>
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
                      Dirilis: {formatWaktuRilis(app.createdAt)} • SHA256: {app.sha256.slice(0, 16)}...
                    </div>
                  </div>
                  <button
                    type="button"
                    className="btn btn-danger"
                    disabled={busyAction}
                    onClick={async () => {
                      setBusyAction(true);
                      setErrToast('');
                      try {
                        await portalApi.deleteApp(token, app.id);
                        setToast(`APK v${app.versionName} dihapus`);
                        await onRefresh();
                      } catch (err) {
                        setErrToast(err instanceof Error ? err.message : 'Gagal menghapus APK');
                      } finally {
                        setBusyAction(false);
                      }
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

      <Suspense fallback={<div className="card">Memuat modul admin...</div>}>
        {section === 'access' && (
          <PanelAkses
            token={token}
            currentUserId={user?.id}
            users={users}
            licenses={licenses}
            onReload={loadAdminData}
            onToast={setToast}
            onError={setErrToast}
          />
        )}

        {section === 'pricing' && (
          <PanelHarga
            token={token}
            initialPackages={manifest.catalog.packages}
            initialModules={manifest.catalog.modules}
            onRefresh={onRefresh}
            onToast={setToast}
            onError={setErrToast}
          />
        )}

        {section === 'domain' &&
          (domainCfg ? (
            <PanelDomain
              token={token}
              domainCfg={domainCfg}
              nginxConfig={nginxConfig}
              onUpdateDomain={(d, ng) => {
                setDomainCfg(d);
                if (ng !== undefined) setNginxConfig(ng);
              }}
              onToast={setToast}
              onError={setErrToast}
            />
          ) : (
            <div className="card row between">
              <span>
                {loadingTab
                  ? 'Memuat konfigurasi domain & Cloudflare...'
                  : domainLoadErr || 'Konfigurasi domain belum dimuat.'}
              </span>
              <button type="button" className="btn btn-primary" onClick={() => void loadAdminData()}>
                Muat Ulang
              </button>
            </div>
          ))}

        {section === 'fleet' && (
          <PanelArmada
            token={token}
            manifest={manifest}
            devices={devices}
            orders={orders}
            onUpdateDevices={setDevices}
            onUpdateOrders={setOrders}
            onToast={setToast}
            onError={setErrToast}
          />
        )}
      </Suspense>
    </div>
  );
}
