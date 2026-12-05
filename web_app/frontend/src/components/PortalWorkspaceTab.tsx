import { useCallback, useEffect, useState } from 'react';
import {
  buildDefaultApSsid,
  PANEL_MODULE_PRESETS,
  PCB_TARGET_LIST,
  PCB_TARGET_META,
  normalizePcbType,
  parseRequestLisensiString,
  type DeviceLicense,
  type FirmwareRelease,
  type LicenseTier,
  type PendingJwsConfig,
  type PortalUser,
  type SyncedDevice,
} from '@jws/shared';
import {
  CheckCircle2,
  Cpu,
  Download,
  KeyRound,
  LogOut,
  Plus,
  Send,
  ShieldAlert,
  Smartphone,
  Upload,
} from 'lucide-react';
import {
  formatBytes,
  formatWaktuRilis,
  portalApi,
  type PublicManifest,
  type SavedLoginAccount,
} from '../api';
import { AuthPortalView } from './AuthPortalView';
import {
  BadgeTargetPcb,
  FilterPcbTabs,
  RingkasanRilisPcb,
  filterFirmwaresByPcb,
  type FilterPcbPilihan,
} from './FilterPcbRilis';

interface Props {
  manifest: PublicManifest;
  token: string | null;
  user: PortalUser | null;
  initialAuthTab?: 'login' | 'register';
  initialEmail?: string;
  authIntentSeq?: number;
  savedAccounts?: SavedLoginAccount[];
  onAuth: (token: string, user: PortalUser, remember?: boolean) => void;
  onResumeSavedAccount?: (account: SavedLoginAccount) => void;
  onRemoveSavedAccount?: (email: string) => void;
  onLogout: () => void;
  onRefreshManifest: () => Promise<void>;
}

export function PortalWorkspaceTab({
  manifest,
  token,
  user,
  initialAuthTab = 'login',
  initialEmail = '',
  authIntentSeq = 0,
  savedAccounts = [],
  onAuth,
  onResumeSavedAccount,
  onRemoveSavedAccount,
  onLogout,
  onRefreshManifest,
}: Props) {
  const [authError, setAuthError] = useState('');
  const [busy, setBusy] = useState(false);

  const [licenses, setLicenses] = useState<DeviceLicense[]>([]);
  const [devices, setDevices] = useState<SyncedDevice[]>([]);
  const [quotaUsed, setQuotaUsed] = useState(0);
  const [licenseQuota, setLicenseQuota] = useState(0);
  const [firmwares, setFirmwares] = useState<Array<FirmwareRelease & { downloadUrl: string }>>([]);
  const [toast, setToast] = useState('');
  const [errToast, setErrToast] = useState('');

  // State pendaftaran perangkat & spesifikasi panel terikat
  const [newDeviceId, setNewDeviceId] = useState('');
  const [newDeviceName, setNewDeviceName] = useState('');
  const [newTier, setNewTier] = useState<LicenseTier>('PRO');
  const [newPanelW, setNewPanelW] = useState('64');
  const [newPanelH, setNewPanelH] = useState('32');
  const [newPanelCols, setNewPanelCols] = useState('2');
  const [newPanelRows, setNewPanelRows] = useState('1');
  const [newPanelEpoch, setNewPanelEpoch] = useState('1');

  // State dorong konfigurasi jarak jauh STA
  const [selectedDevId, setSelectedDevId] = useState('');
  const [cfgMasjid, setCfgMasjid] = useState('MASJID AL-JANNAH');
  const [cfgInfo1, setCfgInfo1] = useState('Selamat Datang di Masjid Al-JANNAH');
  const [cfgIqom1, setCfgIqom1] = useState('12');
  const [cfgBrightness, setCfgBrightness] = useState('200');
  const [cfgDisplayMode, setCfgDisplayMode] = useState('0');
  const [cfgAutoSecVal, setCfgAutoSecVal] = useState('15');
  const [cfgAutoSecUnit, setCfgAutoSecUnit] = useState<'sec' | 'min' | 'hour'>('sec');
  const [cfgNightEn, setCfgNightEn] = useState(false);
  const [cfgNightStart, setCfgNightStart] = useState('22:00');
  const [cfgNightEnd, setCfgNightEnd] = useState('04:00');
  const [cfgJfMode, setCfgJfMode] = useState('1');
  const [cfgJfFixTime, setCfgJfFixTime] = useState('11:50');
  const [cfgJfStopTime, setCfgJfStopTime] = useState('11:50');
  const [cfgJfLead, setCfgJfLead] = useState('60');
  const [cfgJfTrk, setCfgJfTrk] = useState('1');
  const [cfgJfFixAdhan, setCfgJfFixAdhan] = useState(true);
  const [cfgImsakOff, setCfgImsakOff] = useState('10');
  const [cfgImsakEn, setCfgImsakEn] = useState(false);
  const [cfgJumatPasaran, setCfgJumatPasaran] = useState<Record<string, { khatib: string; imam: string; muadzin: string; bilal: string }>>({
    jumat_legi: { khatib: '', imam: '', muadzin: '', bilal: '' },
    jumat_pahing: { khatib: '', imam: '', muadzin: '', bilal: '' },
    jumat_pon: { khatib: '', imam: '', muadzin: '', bilal: '' },
    jumat_wage: { khatib: '', imam: '', muadzin: '', bilal: '' },
    jumat_kliwon: { khatib: '', imam: '', muadzin: '', bilal: '' },
  });
  const infoJumatBerikutnya = (() => {
    const daftarPasaran = ['Legi', 'Pahing', 'Pon', 'Wage', 'Kliwon'];
    const skr = new Date();
    const sisa = (5 - skr.getDay() + 7) % 7;
    const tglJumat = new Date(skr.getFullYear(), skr.getMonth(), skr.getDate() + sisa);
    const diffHari = Math.round(
      (Date.UTC(tglJumat.getFullYear(), tglJumat.getMonth(), tglJumat.getDate()) - Date.UTC(1945, 7, 17)) / 86400000,
    );
    const pIdx = ((diffHari % 5) + 5) % 5;
    const pNama = daftarPasaran[pIdx];
    const pKey = `jumat_${pNama.toLowerCase()}`;
    const waktuLabel = sisa === 0 ? "Hari Ini Jum'at" : sisa === 1 ? "Besok Jum'at" : `${sisa} Hari Lagi`;
    return { pNama, pKey, waktuLabel, tglText: tglJumat.toLocaleDateString('id-ID', { day: 'numeric', month: 'short', year: 'numeric' }) };
  })();
  const [activeJumatKey, setActiveJumatKey] = useState<string>(infoJumatBerikutnya.pKey);
  const [editedJumatKeys, setEditedJumatKeys] = useState<Set<string>>(() => new Set());
  const [cfgBundleExtra, setCfgBundleExtra] = useState<Partial<PendingJwsConfig> | null>(null);

  const rakitTeksJumat = (d: { khatib: string; imam: string; muadzin: string; bilal: string }): string =>
    [
      d.khatib.trim() ? `Khatib : ${d.khatib.trim()}` : '',
      d.imam.trim() ? `Imam : ${d.imam.trim()}` : '',
      d.muadzin.trim() ? `Muadzin : ${d.muadzin.trim()}` : '',
      d.bilal.trim() ? `Bilal : ${d.bilal.trim()}` : '',
    ]
      .filter(Boolean)
      .join(' | ')
      .slice(0, 139);

  const uraiTeksJumat = (raw: string): { khatib: string; imam: string; muadzin: string; bilal: string } => {
    const out = { khatib: '', imam: '', muadzin: '', bilal: '' };
    for (const seg of raw.split(/[|;]/)) {
      const idx = seg.indexOf(':');
      if (idx <= 0) continue;
      const lbl = seg.slice(0, idx).trim().toLowerCase();
      const val = seg.slice(idx + 1).trim();
      if (lbl.includes('khatib')) out.khatib = val;
      else if (lbl.includes('imam')) out.imam = val;
      else if (lbl.includes('muadzin')) out.muadzin = val;
      else if (lbl.includes('bilal')) out.bilal = val;
    }
    return out;
  };

  // State unggah rilis Programmer
  const [fwVersion, setFwVersion] = useState('v1.6.2');
  const [fwVersionCode, setFwVersionCode] = useState('162');
  const [fwVariant, setFwVariant] = useState('ESP32_HUB75');
  const [fwTier, setFwTier] = useState<LicenseTier>('STD');
  const [fwChannel, setFwChannel] = useState<'Stable' | 'Beta' | 'VIP'>('Stable');
  const [fwPcb, setFwPcb] = useState('all');
  const [fwFilterPcb, setFwFilterPcb] = useState<FilterPcbPilihan>('semua');
  const [fwChangelog, setFwChangelog] = useState('');
  const [fwFile, setFwFile] = useState<File | null>(null);

  const loadWorkspace = useCallback(async () => {
    if (!token || !user) return;
    try {
      const devData = await portalApi.getCustomerDevices(token);
      setLicenses(devData.licenses);
      setDevices(devData.devices);
      setQuotaUsed(devData.quotaUsed);
      setLicenseQuota(devData.licenseQuota);
      if (devData.licenses.length > 0) {
        setSelectedDevId((prev) => prev || devData.licenses[0].deviceId);
      }
      if (user.role === 'PROGRAMMER' || user.role === 'SUPER_ADMIN') {
        const fwRes = await portalApi.getProgrammerFirmwares(token);
        setFirmwares(fwRes.firmwares);
      } else {
        const fwRes = await portalApi.getCustomerFirmwares(token);
        setFirmwares(fwRes.firmwares);
      }
    } catch {
      // Kesalahan ditangani pada tiap aksi pengguna
    }
  }, [token, user]);

  useEffect(() => {
    void loadWorkspace();
  }, [loadWorkspace]);

  const handleLogin = async (loginEmail: string, loginPass: string, remember = true) => {
    setAuthError('');
    setBusy(true);
    try {
      const res = await portalApi.login(loginEmail, loginPass);
      onAuth(res.token, res.user, remember);
    } catch (err) {
      setAuthError(err instanceof Error ? err.message : 'Autentikasi gagal');
    } finally {
      setBusy(false);
    }
  };

  const handleRegister = async (
    regName: string,
    regEmail: string,
    regPass: string,
    remember = true,
  ) => {
    setAuthError('');
    setBusy(true);
    try {
      const res = await portalApi.register(regName, regEmail, regPass);
      onAuth(res.token, res.user, remember);
    } catch (err) {
      setAuthError(err instanceof Error ? err.message : 'Pendaftaran akun gagal');
    } finally {
      setBusy(false);
    }
  };

  if (!token || !user) {
    return (
      <AuthPortalView
        mode="portal"
        manifest={manifest}
        initialEmail={initialEmail}
        initialAuthTab={initialAuthTab}
        authIntentSeq={authIntentSeq}
        savedAccounts={savedAccounts}
        onResumeAccount={onResumeSavedAccount}
        onRemoveAccount={onRemoveSavedAccount}
        busy={busy}
        error={authError}
        onLogin={handleLogin}
        onRegister={handleRegister}
      />
    );
  }

  const registerDevice = async (e: React.FormEvent) => {
    e.preventDefault();
    if (busy) return;
    setBusy(true);
    setToast('');
    setErrToast('');
    try {
      const res = await portalApi.registerDeviceLicense(token, {
        deviceId: newDeviceId,
        deviceName: newDeviceName || `JWS ${newDeviceId}`,
        tier: newTier,
        panelWidth: Number.parseInt(newPanelW, 10) || 64,
        panelHeight: Number.parseInt(newPanelH, 10) || 32,
        panelCols: Number.parseInt(newPanelCols, 10) || 2,
        panelRows: Number.parseInt(newPanelRows, 10) || 1,
        licenseEpoch: Number.parseInt(newPanelEpoch, 10) || 1,
      });
      setSelectedDevId(res.license.deviceId);
      setNewDeviceId('');
      setNewDeviceName('');
      setToast(`Perangkat ${res.license.deviceId} aktif! Kode: ${res.license.activationCode}`);
      await loadWorkspace();
    } catch (err) {
      setErrToast(err instanceof Error ? err.message : 'Gagal mendaftarkan Device_ID');
    } finally {
      setBusy(false);
    }
  };

  const pushConfig = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedDevId || busy) return;
    setBusy(true);
    setToast('');
    setErrToast('');
    try {
      const jumatPayload = Object.fromEntries(
        Object.entries(cfgJumatPasaran)
          .map(([k, v]) => [k, rakitTeksJumat(v)] as const)
          .filter(([k, raw]) => raw.length > 0 || editedJumatKeys.has(k)),
      );
      await portalApi.pushDeviceConfig(token, selectedDevId, {
        ...(cfgBundleExtra ?? {}),
        ...jumatPayload,
        ...rakitPayloadModeDasar(),
      });
      setToast(
        `Konfigurasi diantrekan untuk ${selectedDevId}. ESP32 akan menariknya otomatis saat terhubung ke router (Mode STA).`,
      );
      await loadWorkspace();
    } catch (err) {
      setErrToast(err instanceof Error ? err.message : 'Gagal mengirim konfigurasi');
    } finally {
      setBusy(false);
    }
  };

  const handleImportConfigTemplate = async (file: File | null) => {
    if (!file) return;
    setToast('');
    setErrToast('');
    try {
      const parsed = JSON.parse(await file.text()) as Partial<PendingJwsConfig>;
      if (!parsed || typeof parsed !== 'object') {
        throw new Error('Isi berkas JSON bukan objek config JWS');
      }
      if (typeof parsed.n_masjid === 'string') setCfgMasjid(parsed.n_masjid);
      if (typeof parsed.info1 === 'string') setCfgInfo1(parsed.info1);
      if (typeof parsed.iqom1 === 'number') setCfgIqom1(String(parsed.iqom1));
      if (typeof parsed.kecerahan === 'number') setCfgBrightness(String(parsed.kecerahan));
      if (typeof parsed.display_mode === 'number') setCfgDisplayMode(String(parsed.display_mode));
      if (typeof parsed.auto_mode_sec === 'number') {
        const total = Math.max(3, Math.min(86400, Math.trunc(parsed.auto_mode_sec)));
        if (total >= 3600 && total % 3600 === 0) {
          setCfgAutoSecVal(String(total / 3600));
          setCfgAutoSecUnit('hour');
        } else if (total >= 60 && total % 60 === 0) {
          setCfgAutoSecVal(String(total / 60));
          setCfgAutoSecUnit('min');
        } else {
          setCfgAutoSecVal(String(total));
          setCfgAutoSecUnit('sec');
        }
      }
      if (typeof parsed.night_en === 'number') setCfgNightEn(parsed.night_en !== 0);
      if (typeof parsed.night_sh === 'number' || typeof parsed.night_sm === 'number') {
        const hh = String(Math.max(0, Math.min(23, Math.trunc(parsed.night_sh ?? 22)))).padStart(2, '0');
        const mm = String(Math.max(0, Math.min(59, Math.trunc(parsed.night_sm ?? 0)))).padStart(2, '0');
        setCfgNightStart(`${hh}:${mm}`);
      }
      if (typeof parsed.night_eh === 'number' || typeof parsed.night_em === 'number') {
        const hh = String(Math.max(0, Math.min(23, Math.trunc(parsed.night_eh ?? 4)))).padStart(2, '0');
        const mm = String(Math.max(0, Math.min(59, Math.trunc(parsed.night_em ?? 0)))).padStart(2, '0');
        setCfgNightEnd(`${hh}:${mm}`);
      }
      if (parsed.audio && typeof parsed.audio === 'object') {
        const a = parsed.audio;
        if (typeof a.jf_mode === 'number') setCfgJfMode(String(Math.max(0, Math.min(2, Math.trunc(a.jf_mode)))));
        if (typeof a.jf_lead === 'number') setCfgJfLead(String(Math.max(1, Math.min(120, Math.trunc(a.jf_lead)))));
        if (typeof a.jf_trk === 'number') setCfgJfTrk(String(Math.max(1, Math.min(99, Math.trunc(a.jf_trk)))));
        if (typeof a.jf_fix_adhan === 'number') setCfgJfFixAdhan(a.jf_fix_adhan !== 0);
        if (typeof a.jf_fix_h === 'number' || typeof a.jf_fix_m === 'number') {
          setCfgJfFixTime(
            `${String(Math.max(0, Math.min(23, Math.trunc(a.jf_fix_h ?? 11)))).padStart(2, '0')}:${String(Math.max(0, Math.min(59, Math.trunc(a.jf_fix_m ?? 50)))).padStart(2, '0')}`,
          );
        }
        if (typeof a.jf_stop_h === 'number' || typeof a.jf_stop_m === 'number') {
          setCfgJfStopTime(
            `${String(Math.max(0, Math.min(23, Math.trunc(a.jf_stop_h ?? 11)))).padStart(2, '0')}:${String(Math.max(0, Math.min(59, Math.trunc(a.jf_stop_m ?? 50)))).padStart(2, '0')}`,
          );
        }
        if (typeof a.imsak_off === 'number') setCfgImsakOff(String(Math.max(5, Math.min(30, Math.trunc(a.imsak_off)))));
        if (typeof a.imsak_en === 'number') setCfgImsakEn(a.imsak_en !== 0);
      }
      const jumatLoaded = { ...cfgJumatPasaran };
      const nextEdited = new Set(editedJumatKeys);
      for (const jk of ['jumat_legi', 'jumat_pahing', 'jumat_pon', 'jumat_wage', 'jumat_kliwon'] as const) {
        if (typeof parsed[jk] === 'string') {
          jumatLoaded[jk] = uraiTeksJumat(parsed[jk]);
          nextEdited.add(jk);
        }
      }
      setCfgJumatPasaran(jumatLoaded);
      setEditedJumatKeys(nextEdited);
      setCfgBundleExtra(parsed);
      setToast(
        `File config ${file.name} dimuat (${parsed.pcb_config ? `PCB ${parsed.pcb_config}` : 'umum'}). Klik Antrekan Sinkronisasi untuk mengirim ke perangkat.`,
      );
    } catch (err) {
      setErrToast(err instanceof Error ? err.message : 'Format jws_config.json tidak valid');
    }
  };

  const rakitPayloadModeDasar = () => {
    const clampNum = (raw: string | undefined, min: number, max: number, fallback: number) => {
      const n = Number.parseInt(raw ?? '', 10);
      return Number.isFinite(n) ? Math.max(min, Math.min(max, n)) : fallback;
    };
    const [nShStr, nSmStr] = cfgNightStart.split(':');
    const [nEhStr, nEmStr] = cfgNightEnd.split(':');
    const [jfFhStr, jfFmStr] = cfgJfFixTime.split(':');
    const [jfShStr, jfSmStr] = cfgJfStopTime.split(':');
    const pengali = cfgAutoSecUnit === 'hour' ? 3600 : cfgAutoSecUnit === 'min' ? 60 : 1;
    const rawAuto = (Number.parseInt(cfgAutoSecVal, 10) || 15) * pengali;
    return {
      n_masjid: cfgMasjid,
      info1: cfgInfo1,
      iqom1: Number.parseInt(cfgIqom1, 10) || 12,
      kecerahan: Number.parseInt(cfgBrightness, 10) || 200,
      display_mode: Number.parseInt(cfgDisplayMode, 10) || 0,
      auto_mode_sec: Math.max(3, Math.min(86400, rawAuto)),
      night_en: cfgNightEn ? 1 : 0,
      night_sh: clampNum(nShStr, 0, 23, 22),
      night_sm: clampNum(nSmStr, 0, 59, 0),
      night_eh: clampNum(nEhStr, 0, 23, 4),
      night_em: clampNum(nEmStr, 0, 59, 0),
      audio: {
        ...(cfgBundleExtra?.audio ?? {}),
        jf_mode: clampNum(cfgJfMode, 0, 2, 1),
        jf_lead: clampNum(cfgJfLead, 1, 120, 60),
        jf_trk: clampNum(cfgJfTrk, 1, 99, 1),
        jf_fix_h: clampNum(jfFhStr, 0, 23, 11),
        jf_fix_m: clampNum(jfFmStr, 0, 59, 50),
        jf_stop_h: clampNum(jfShStr, 0, 23, 11),
        jf_stop_m: clampNum(jfSmStr, 0, 59, 50),
        jf_fix_adhan: cfgJfFixAdhan ? 1 : 0,
        imsak_off: clampNum(cfgImsakOff, 5, 30, 10),
        imsak_en: cfgImsakEn ? 1 : 0,
      },
    };
  };

  const handleExportConfigTemplate = () => {
    const jumatPayload = Object.fromEntries(
      Object.entries(cfgJumatPasaran)
        .map(([k, v]) => [k, rakitTeksJumat(v)] as const)
        .filter(([k, raw]) => raw.length > 0 || editedJumatKeys.has(k)),
    );
    const template = {
      ...(cfgBundleExtra ?? {}),
      ...jumatPayload,
      ...rakitPayloadModeDasar(),
      pcb_config: cfgBundleExtra?.pcb_config ?? 2,
      panel_width: cfgBundleExtra?.panel_width ?? 64,
      panel_height: cfgBundleExtra?.panel_height ?? 32,
      panel_count: cfgBundleExtra?.panel_count ?? 2,
      panel_scan: cfgBundleExtra?.panel_scan ?? 0,
      panel_driver: cfgBundleExtra?.panel_driver ?? 0,
    };
    const blob = new Blob([JSON.stringify(template, null, 2)], { type: 'application/json' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'jws_config.json';
    a.click();
    URL.revokeObjectURL(a.href);
  };

  const uploadDraftFw = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!fwFile || busy) return;
    setBusy(true);
    setToast('');
    setErrToast('');
    try {
      const fd = new FormData();
      fd.append('version', fwVersion);
      fd.append('versionCode', fwVersionCode);
      fd.append('hardwareVariant', fwVariant);
      fd.append('minLicensedTier', fwTier);
      fd.append('channel', fwChannel);
      fd.append('pcbType', fwPcb);
      fd.append('changelog', fwChangelog);
      fd.append('file', fwFile);
      await portalApi.uploadDraftFirmware(token, fd);
      setFwFile(null);
      setToast('Firmware diunggah sebagai DRAFT menunggu review Super Admin.');
      await Promise.all([loadWorkspace(), onRefreshManifest()]);
    } catch (err) {
      setErrToast(err instanceof Error ? err.message : 'Upload gagal');
    } finally {
      setBusy(false);
    }
  };

  const canUpload = user.role === 'PROGRAMMER' || user.role === 'SUPER_ADMIN';

  return (
    <div className="stack">
      <div className="card row between">
        <div className="stack" style={{ gap: 4 }}>
          <div className="row">
            <strong>{user.name}</strong>
            <span className="pill pill-info">{user.role}</span>
            <span className="pill pill-warn">
              Kuota Lisensi: {quotaUsed}/{licenseQuota}
            </span>
          </div>
          <span className="muted mono" style={{ fontSize: '0.82rem' }}>
            {user.email}
          </span>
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

      {/* Bagian Unggah Rilis Draf Programmer */}
      {canUpload && (
        <div className="card stack">
          <div className="row between">
            <h3 style={{ margin: 0 }}>Programmer Studio — Upload Firmware (Otomatis Dienkripsi .jwspkg)</h3>
            <span className="pill pill-warn">Status Awal: DRAFT</span>
          </div>
          <form onSubmit={uploadDraftFw} className="stack">
            <div className="grid-3">
              <div className="field">
                <label>Versi Semver</label>
                <input
                  className="input"
                  value={fwVersion}
                  onChange={(e) => setFwVersion(e.target.value)}
                  required
                />
              </div>
              <div className="field">
                <label>Version Code</label>
                <input
                  className="input"
                  type="number"
                  value={fwVersionCode}
                  onChange={(e) => setFwVersionCode(e.target.value)}
                  required
                />
              </div>
              <div className="field">
                <label>Min. Tier Lisensi</label>
                <select
                  className="select"
                  value={fwTier}
                  onChange={(e) => setFwTier(e.target.value as LicenseTier)}
                >
                  <option value="STD">STANDARD (STD)</option>
                  <option value="PRO">PRO (STD + PRO)</option>
                </select>
              </div>
            </div>
            <div className="grid-3">
              <div className="field">
                <label>Varian Hardware</label>
                <input
                  className="input"
                  value={fwVariant}
                  onChange={(e) => setFwVariant(e.target.value)}
                />
              </div>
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
                <label>File Firmware (.bin)</label>
                <input
                  className="input"
                  type="file"
                  accept=".bin"
                  onChange={(e) => setFwFile(e.target.files?.[0] || null)}
                  required
                />
              </div>
            </div>
            <div className="grid-2">
              <div className="field">
                <label>Release Channel</label>
                <select
                  className="select"
                  value={fwChannel}
                  onChange={(e) => setFwChannel(e.target.value as 'Stable' | 'Beta' | 'VIP')}
                >
                  <option value="Stable">Stable</option>
                  <option value="Beta">Beta</option>
                  <option value="VIP">Customer VIP</option>
                </select>
              </div>
              <div className="field">
                <label>Changelog</label>
                <input
                  className="input"
                  value={fwChangelog}
                  onChange={(e) => setFwChangelog(e.target.value)}
                  placeholder="Catatan perubahan firmware..."
                />
              </div>
            </div>
            <button type="submit" className="btn btn-primary" disabled={!fwFile || busy}>
              <Upload size={16} /> Kirim ke Review Super Admin (DRAFT)
            </button>
          </form>
        </div>
      )}

      {/* Registrasi Perangkat Pelanggan & Konfigurasi Jarak Jauh STA */}
      <div className="grid-2">
        <div className="card stack">
          <div className="row">
            <KeyRound size={20} color="var(--primary)" />
            <h3 style={{ margin: 0 }}>Registrasi &amp; Aktivasi Device_ID (HMAC)</h3>
          </div>
          <form onSubmit={registerDevice} className="stack">
            <div className="field">
              <label>Device_ID atau String Request HP (`ID|LxT|KxB|E1`)</label>
              <input
                className="input mono"
                value={newDeviceId}
                onChange={(e) => {
                  const val = e.target.value;
                  const parsed = parseRequestLisensiString(val);
                  if (parsed) {
                    setNewDeviceId(parsed.deviceId);
                    if (parsed.panelWidth) setNewPanelW(String(parsed.panelWidth));
                    if (parsed.panelHeight) setNewPanelH(String(parsed.panelHeight));
                    if (parsed.panelCols) setNewPanelCols(String(parsed.panelCols));
                    if (parsed.panelRows) setNewPanelRows(String(parsed.panelRows));
                    if (parsed.licenseEpoch) setNewPanelEpoch(String(parsed.licenseEpoch));
                  } else {
                    setNewDeviceId(val.toUpperCase());
                  }
                }}
                placeholder="JWS-A4CF12-89B0 atau JWS-A4CF12-89B0|64x32|2x1|E1"
                required
              />
            </div>
            <div className="grid-2">
              <div className="field">
                <label>Nama Masjid / Lokasi</label>
                <input
                  className="input"
                  value={newDeviceName}
                  onChange={(e) => setNewDeviceName(e.target.value)}
                  placeholder="Masjid Al-Jannah"
                />
              </div>
              <div className="field">
                <label>Tier &amp; Preset Panel</label>
                <div className="grid-2">
                  <select
                    className="select"
                    value={newTier}
                    onChange={(e) => setNewTier(e.target.value as LicenseTier)}
                  >
                    <option value="PRO">PRO</option>
                    <option value="STD">STD</option>
                  </select>
                  <select
                    className="select"
                    value=""
                    onChange={(e) => {
                      const p = PANEL_MODULE_PRESETS.find((item) => item.id === e.target.value);
                      if (p) {
                        setNewPanelW(String(p.width));
                        setNewPanelH(String(p.height));
                      }
                    }}
                  >
                    <option value="">Pilih Preset...</option>
                    {PANEL_MODULE_PRESETS.map((p) => (
                      <option key={p.id} value={p.id}>
                        {p.label}
                      </option>
                    ))}
                  </select>
                </div>
              </div>
            </div>
            <div className="grid-3">
              <div className="field">
                <label>Modul (L × T px)</label>
                <div className="grid-2">
                  <input
                    className="input mono"
                    type="number"
                    min={8}
                    max={255}
                    value={newPanelW}
                    onChange={(e) => setNewPanelW(e.target.value)}
                    title="Lebar modul (px)"
                  />
                  <input
                    className="input mono"
                    type="number"
                    min={8}
                    max={255}
                    value={newPanelH}
                    onChange={(e) => setNewPanelH(e.target.value)}
                    title="Tinggi modul (px)"
                  />
                </div>
              </div>
              <div className="field">
                <label>Susunan (Kol × Brs)</label>
                <div className="grid-2">
                  <input
                    className="input mono"
                    type="number"
                    min={1}
                    max={6}
                    value={newPanelCols}
                    onChange={(e) => setNewPanelCols(e.target.value)}
                    title="Kolom horizontal (1..6)"
                  />
                  <input
                    className="input mono"
                    type="number"
                    min={1}
                    max={6}
                    value={newPanelRows}
                    onChange={(e) => setNewPanelRows(e.target.value)}
                    title="Baris vertikal (1..6)"
                  />
                </div>
              </div>
              <div className="field">
                <label>Sesi / Epoch Panel</label>
                <input
                  className="input mono"
                  type="number"
                  min={1}
                  value={newPanelEpoch}
                  onChange={(e) => setNewPanelEpoch(e.target.value)}
                />
              </div>
            </div>
            <div className="muted" style={{ fontSize: '0.8rem' }}>
              Total layar:{' '}
              <strong>
                {(Number.parseInt(newPanelW, 10) || 64) * (Number.parseInt(newPanelCols, 10) || 2)}×
                {(Number.parseInt(newPanelH, 10) || 32) * (Number.parseInt(newPanelRows, 10) || 1)} px
              </strong>
              {' '}• Mengganti panel setelah aktivasi akan mencabut kode lama permanen dan memotong kuota baru.
            </div>
            <button type="submit" className="btn btn-primary" disabled={busy}>
              <Plus size={16} /> Daftarkan &amp; Buat Kode Aktivasi
            </button>
          </form>

          <hr style={{ borderColor: 'var(--border)', width: '100%' }} />

          {licenses.length === 0 ? (
            <p className="muted" style={{ margin: 0 }}>
              Belum ada perangkat terdaftar pada akun ini.
            </p>
          ) : (
            <div className="stack">
              {licenses.map((lic) => {
                const synced = devices.find(
                  (d) => d.deviceId.toUpperCase() === lic.deviceId.toUpperCase(),
                );
                return (
                  <div key={lic.activationCode} className="stat-chip stack" style={{ gap: 6 }}>
                    <div className="row between">
                      <strong className="mono">{lic.deviceId}</strong>
                      <span className={`pill ${lic.revoked ? 'pill-danger' : 'pill-success'}`}>
                        {lic.revoked ? (
                          <>
                            <ShieldAlert size={13} /> Hangus / Dicabut
                          </>
                        ) : (
                          <>
                            <CheckCircle2 size={13} /> Aktif ({lic.tier}) • Sesi #{lic.licenseEpoch ?? 1}
                          </>
                        )}
                      </span>
                    </div>
                    <div className="muted" style={{ fontSize: '0.84rem' }}>
                      {lic.deviceName} • Panel {lic.panelWidth ?? 64}x{lic.panelHeight ?? 32} (
                      {lic.panelCols ?? 2}x{lic.panelRows ?? 1})
                      {synced ? ` • FW ${synced.firmwareVersion} • Mode ${synced.mode || 'STA'}` : ''}
                    </div>
                    {synced?.settingsSnapshot && (
                      <div className="muted" style={{ fontSize: '0.78rem' }}>
                        Jum&apos;at {infoJumatBerikutnya.pNama}:{' '}
                        {String(
                          synced.settingsSnapshot[infoJumatBerikutnya.pKey] ||
                            synced.settingsSnapshot.teks_jumat ||
                            'Belum diisi',
                        )}
                      </div>
                    )}
                    <div className="muted mono" style={{ fontSize: '0.78rem', overflowWrap: 'anywhere' }}>
                      SSID AP Default: {lic.defaultApSsid || buildDefaultApSsid(lic.deviceName, lic.deviceId)}
                      {lic.defaultApPassword ? ` • Sandi Standar: ${lic.defaultApPassword}` : ''}
                    </div>
                    <div className="code-box mono">Activation Code: {lic.activationCode}</div>
                  </div>
                );
              })}
            </div>
          )}
        </div>

        <div className="card stack">
          <div className="row">
            <Send size={20} color="var(--info)" />
            <h3 style={{ margin: 0 }}>Simulasi &amp; Push Config ke ESP32 (Mode STA)</h3>
          </div>
          <div className="led-bezel" aria-label="Simulasi Panel LED Customer">
            <div className="led-matrix-grid stack" style={{ gap: 10 }}>
              <div className="row between" style={{ fontSize: '0.78rem', color: '#94a3b8' }}>
                <span className="mono">{cfgMasjid || 'JWS AL-JANNAH'}</span>
                <span className="mono">
                  MODE {cfgDisplayMode} • IQOMAH {cfgIqom1}m • BRIGHT {cfgBrightness}/255
                </span>
              </div>
              <div className="led-clock" style={{ fontSize: 'clamp(1.35rem, 3vw, 2rem)' }}>
                {cfgMasjid || 'MASJID AL-JANNAH'}
              </div>
              <div className="led-marquee-wrap">
                <span className="led-marquee-text">
                  {cfgInfo1 || 'Selamat Datang di Masjid Al-JANNAH'}
                </span>
              </div>
            </div>
          </div>
          <form onSubmit={pushConfig} className="stack">
            <div className="field">
              <label>Pilih Perangkat Terdaftar</label>
              <select
                className="select"
                value={selectedDevId}
                onChange={(e) => setSelectedDevId(e.target.value)}
                required
              >
                <option value="">-- Pilih Device_ID --</option>
                {licenses.filter((l) => !l.revoked).map((l, idx) => (
                  <option key={`${l.deviceId}-${idx}`} value={l.deviceId}>
                    {l.deviceId} — {l.deviceName} ({l.panelCols ?? 2}x{l.panelRows ?? 1})
                  </option>
                ))}
              </select>
            </div>
            <div className="field">
              <label>Nama Masjid Utama</label>
              <input
                className="input"
                maxLength={69}
                value={cfgMasjid}
                onChange={(e) => setCfgMasjid(e.target.value)}
              />
              <span className="muted mono" style={{ fontSize: '0.76rem', overflowWrap: 'anywhere' }}>
                SSID AP Default:{' '}
                {buildDefaultApSsid(cfgMasjid, selectedDevId || 'JWS-A4CF12-89B0')}
              </span>
            </div>
            <div className="field">
              <label>Pesan Running Text Info 1</label>
              <input
                className="input"
                maxLength={139}
                value={cfgInfo1}
                onChange={(e) => setCfgInfo1(e.target.value)}
              />
            </div>
            <div className="grid-2">
              <div className="field">
                <label>Iqomah Subuh (menit)</label>
                <input
                  className="input"
                  type="number"
                  min={0}
                  max={30}
                  value={cfgIqom1}
                  onChange={(e) => setCfgIqom1(e.target.value)}
                />
              </div>
              <div className="field">
                <label>Kecerahan Panel (5–255)</label>
                <input
                  className="input"
                  type="number"
                  min={5}
                  max={255}
                  value={cfgBrightness}
                  onChange={(e) => setCfgBrightness(e.target.value)}
                />
              </div>
            </div>
            <div className="field">
              <label style={{ display: 'flex', alignItems: 'center', gap: 8, cursor: 'pointer', marginBottom: 6 }}>
                <input
                  type="checkbox"
                  checked={cfgDisplayMode === '5'}
                  onChange={(e) => setCfgDisplayMode(e.target.checked ? '5' : '0')}
                />
                <span>Mode Tampilan Otomatis (Putar Semua Mode 0 sampai Terakhir)</span>
              </label>
              {cfgDisplayMode === '5' && (
                <div
                  style={{
                    display: 'grid',
                    gridTemplateColumns: 'repeat(auto-fit, minmax(120px, 1fr))',
                    gap: 8,
                    marginBottom: 8,
                  }}
                >
                  <label style={{ display: 'flex', flexDirection: 'column', gap: 4, fontSize: '0.82rem' }}>
                    <span>Jeda Ganti Mode</span>
                    <input
                      type="number"
                      min={1}
                      max={86400}
                      className="input"
                      value={cfgAutoSecVal}
                      onChange={(e) => setCfgAutoSecVal(e.target.value)}
                    />
                  </label>
                  <label style={{ display: 'flex', flexDirection: 'column', gap: 4, fontSize: '0.82rem' }}>
                    <span>Satuan Durasi</span>
                    <select
                      className="select"
                      value={cfgAutoSecUnit}
                      onChange={(e) => setCfgAutoSecUnit(e.target.value as 'sec' | 'min' | 'hour')}
                    >
                      <option value="sec">Detik</option>
                      <option value="min">Menit</option>
                      <option value="hour">Jam</option>
                    </select>
                  </label>
                </div>
              )}
              <label>Mode Tampilan Manual Panel LED</label>
              <select
                className="select"
                disabled={cfgDisplayMode === '5'}
                value={cfgDisplayMode === '5' ? '0' : cfgDisplayMode}
                onChange={(e) => setCfgDisplayMode(e.target.value)}
              >
                <option value="0">0 — Kaligrafi Hijau &amp; Jadwal</option>
                <option value="1">1 — Bingkai Emas &amp; Jadwal Berikut</option>
                <option value="2">2 — Multi-Jadwal Lengkap</option>
                <option value="3">3 — Kufi Biru &amp; Petugas Jum&apos;at</option>
                <option value="4">4 — Minimalis Malam</option>
                <option value="6">6 — Jam Besar &amp; Info (Layar Penuh)</option>
                <option value="7">7 — Running Text Penuh (RGB Layar Penuh)</option>
                <option value="8">8 — Kalender Hijriah &amp; Jawa</option>
                <option value="9">9 — Laporan Kas &amp; Infaq Masjid</option>
                <option value="10">10 — Jam Penuh &amp; Jadwal (Adaptif P10/P5/P2)</option>
                <option value="11">11 — Jam Tumpuk Detik &amp; Jadwal (Adaptif P10/P5/P2)</option>
              </select>
              <label style={{ display: 'flex', alignItems: 'center', gap: 8, cursor: 'pointer', marginTop: 10 }}>
                <input
                  type="checkbox"
                  checked={cfgNightEn}
                  onChange={(e) => setCfgNightEn(e.target.checked)}
                />
                <span>Jadwal Mode Malam Otomatis (Mode 4 Minimalis Malam)</span>
              </label>
              {cfgNightEn && (
                <div
                  style={{
                    display: 'grid',
                    gridTemplateColumns: 'repeat(auto-fit, minmax(120px, 1fr))',
                    gap: 8,
                    marginTop: 6,
                  }}
                >
                  <label style={{ display: 'flex', flexDirection: 'column', gap: 4, fontSize: '0.82rem' }}>
                    <span>Mulai Mode Malam</span>
                    <input
                      type="time"
                      className="input"
                      value={cfgNightStart}
                      onChange={(e) => setCfgNightStart(e.target.value)}
                    />
                  </label>
                  <label style={{ display: 'flex', flexDirection: 'column', gap: 4, fontSize: '0.82rem' }}>
                    <span>Kembali Mode Pagi</span>
                    <input
                      type="time"
                      className="input"
                      value={cfgNightEnd}
                      onChange={(e) => setCfgNightEnd(e.target.value)}
                    />
                  </label>
                </div>
              )}
              <div style={{ marginTop: 12, paddingTop: 10, borderTop: '1px solid var(--border, #334155)' }}>
                <label style={{ fontWeight: 600 }}>Qori / Qiro Jum&apos;at Otomatis (2 Mode) &amp; Imsak</label>
                <div
                  style={{
                    display: 'grid',
                    gridTemplateColumns: 'repeat(auto-fit, minmax(150px, 1fr))',
                    gap: 8,
                    marginTop: 6,
                  }}
                >
                  <label style={{ display: 'flex', flexDirection: 'column', gap: 4, fontSize: '0.82rem' }}>
                    <span>Mode Qori Jum&apos;at</span>
                    <select className="select" value={cfgJfMode} onChange={(e) => setCfgJfMode(e.target.value)}>
                      <option value="0">Mati</option>
                      <option value="1">Mode 1: Mengikuti Jadwal GPS</option>
                      <option value="2">Mode 2: Waktu Paten / Permanen</option>
                    </select>
                  </label>
                  <label style={{ display: 'flex', flexDirection: 'column', gap: 4, fontSize: '0.82rem' }}>
                    <span>Durasi Qori (mnt sblm selesai)</span>
                    <input
                      type="number"
                      min={1}
                      max={120}
                      className="input"
                      value={cfgJfLead}
                      onChange={(e) => setCfgJfLead(e.target.value)}
                    />
                  </label>
                  <label style={{ display: 'flex', flexDirection: 'column', gap: 4, fontSize: '0.82rem' }}>
                    <span>Track Qori Jum&apos;at</span>
                    <input
                      type="number"
                      min={1}
                      max={99}
                      className="input"
                      value={cfgJfTrk}
                      onChange={(e) => setCfgJfTrk(e.target.value)}
                    />
                  </label>
                  <label style={{ display: 'flex', flexDirection: 'column', gap: 4, fontSize: '0.82rem' }}>
                    <span>Offset Imsak (mnt sblm Subuh)</span>
                    <input
                      type="number"
                      min={5}
                      max={30}
                      className="input"
                      value={cfgImsakOff}
                      onChange={(e) => setCfgImsakOff(e.target.value)}
                    />
                  </label>
                </div>
                {cfgJfMode === '2' && (
                  <div
                    style={{
                      display: 'grid',
                      gridTemplateColumns: 'repeat(auto-fit, minmax(140px, 1fr))',
                      gap: 8,
                      marginTop: 8,
                    }}
                  >
                    <label style={{ display: 'flex', flexDirection: 'column', gap: 4, fontSize: '0.82rem' }}>
                      <span>Jam Paten Jum&apos;at (11:50 / 12:00)</span>
                      <input
                        type="time"
                        className="input"
                        value={cfgJfFixTime}
                        onChange={(e) => setCfgJfFixTime(e.target.value)}
                      />
                    </label>
                    <label style={{ display: 'flex', flexDirection: 'column', gap: 4, fontSize: '0.82rem' }}>
                      <span>Jam Qori Mati Otomatis</span>
                      <input
                        type="time"
                        className="input"
                        value={cfgJfStopTime}
                        onChange={(e) => setCfgJfStopTime(e.target.value)}
                      />
                    </label>
                    <label style={{ display: 'flex', alignItems: 'center', gap: 8, cursor: 'pointer', fontSize: '0.82rem' }}>
                      <input
                        type="checkbox"
                        checked={cfgJfFixAdhan}
                        onChange={(e) => setCfgJfFixAdhan(e.target.checked)}
                      />
                      <span>Ikutkan Adzan Jum&apos;at</span>
                    </label>
                  </div>
                )}
                <label style={{ display: 'flex', alignItems: 'center', gap: 8, cursor: 'pointer', marginTop: 6, fontSize: '0.82rem' }}>
                  <input
                    type="checkbox"
                    checked={cfgImsakEn}
                    onChange={(e) => setCfgImsakEn(e.target.checked)}
                  />
                  <span>Bunyikan Audio Otomatis Saat Tiba Waktu Imsak</span>
                </label>
              </div>
            </div>
            <div className="stat-chip stack" style={{ gap: 8, padding: '10px 12px' }}>
              <div className="row between" style={{ flexWrap: 'wrap', gap: 6 }}>
                <strong style={{ fontSize: '0.88rem' }}>
                  Jum&apos;at Berikutnya: Jum&apos;at {infoJumatBerikutnya.pNama} ({infoJumatBerikutnya.waktuLabel} • {infoJumatBerikutnya.tglText})
                </strong>
                <div className="row" style={{ gap: 4, flexWrap: 'wrap' }}>
                  {[
                    ['jumat_legi', 'Legi'],
                    ['jumat_pahing', 'Pahing'],
                    ['jumat_pon', 'Pon'],
                    ['jumat_wage', 'Wage'],
                    ['jumat_kliwon', 'Kliwon'],
                  ].map(([k, lbl]) => (
                    <button
                      key={k}
                      type="button"
                      className={activeJumatKey === k ? 'btn btn-primary' : 'btn'}
                      style={{ padding: '4px 8px', fontSize: '0.76rem' }}
                      onClick={() => setActiveJumatKey(k)}
                    >
                      {k === infoJumatBerikutnya.pKey ? `${lbl} ★` : lbl}
                    </button>
                  ))}
                </div>
              </div>
              <div className="grid-2" style={{ gap: 8 }}>
                {(
                  [
                    ['khatib', 'Khatib'],
                    ['imam', 'Imam'],
                    ['muadzin', 'Muadzin'],
                    ['bilal', 'Bilal'],
                  ] as const
                ).map(([fKey, fLbl]) => (
                  <div className="field" key={fKey} style={{ marginBottom: 0 }}>
                    <label style={{ fontSize: '0.78rem' }}>{fLbl}</label>
                    <input
                      className="input"
                      placeholder={`Nama ${fLbl}`}
                      value={cfgJumatPasaran[activeJumatKey]?.[fKey] ?? ''}
                      onChange={(e) => {
                        setCfgJumatPasaran((prev) => ({
                          ...prev,
                          [activeJumatKey]: { ...prev[activeJumatKey], [fKey]: e.target.value },
                        }));
                        setEditedJumatKeys((prev) => {
                          const next = new Set(prev);
                          next.add(activeJumatKey);
                          return next;
                        });
                      }}
                    />
                  </div>
                ))}
              </div>
            </div>
            {cfgBundleExtra?.pcb_config && (
              <div className="stat-chip row between" style={{ fontSize: '0.82rem' }}>
                <span>
                  Paket File Config aktif: PCB {cfgBundleExtra.pcb_config}
                  {cfgBundleExtra.panel_width ? ` • Panel ${cfgBundleExtra.panel_width}x${cfgBundleExtra.panel_height} x${cfgBundleExtra.panel_count ?? 2}` : ''}
                  {cfgBundleExtra.pins ? ' • Custom Pinout GPIO siap' : ''}
                </span>
                <button
                  type="button"
                  className="btn"
                  onClick={() => setCfgBundleExtra(null)}
                >
                  Reset File
                </button>
              </div>
            )}
            <div className="row" style={{ gap: 8 }}>
              <button type="submit" className="btn btn-primary" disabled={!selectedDevId || busy}>
                <Send size={16} /> Antrekan Sinkronisasi Web -&gt; STA
              </button>
              <label className="btn" style={{ cursor: 'pointer' }}>
                <Upload size={15} /> Muat jws_config.json
                <input
                  type="file"
                  accept=".json,application/json"
                  style={{ display: 'none' }}
                  onChange={(e) => void handleImportConfigTemplate(e.target.files?.[0] ?? null)}
                />
              </label>
              <button
                type="button"
                className="btn"
                onClick={handleExportConfigTemplate}
              >
                <Download size={15} /> Ekspor Templat
              </button>
            </div>
          </form>
        </div>
      </div>

      {/* Unduhan Terproteksi Autentikasi & Lisensi */}
      <div className="grid-2">
        <div className="card stack">
          <div className="row between">
            <div className="row">
              <Cpu size={20} />
              <h3 style={{ margin: 0 }}>Firmware ESP32 Tersedia per PCB</h3>
            </div>
            <span className="pill pill-info">{firmwares.length} Rilis</span>
          </div>
          <RingkasanRilisPcb
            manifest={manifest}
            selected={fwFilterPcb}
            onSelect={setFwFilterPcb}
          />
          <FilterPcbTabs
            selected={fwFilterPcb}
            onSelect={setFwFilterPcb}
            firmwares={firmwares}
          />
          {(() => {
            const devAktif = devices.find((d) => d.deviceId === selectedDevId);
            const devPcbKey = devAktif ? normalizePcbType(devAktif.pcbType) : null;
            const daftarTampil = filterFirmwaresByPcb(firmwares, fwFilterPcb);

            return (
              <div className="stack">
                {devAktif && (
                  <div className="stat-chip row between" style={{ gap: 8 }}>
                    <span style={{ fontSize: '0.82rem' }}>
                      Perangkat aktif <strong className="mono">{devAktif.deviceId}</strong> memakai{' '}
                      <strong>{PCB_TARGET_META[devPcbKey || 'all'].label}</strong>
                    </span>
                    {devPcbKey && devPcbKey !== 'all' && (
                      <button
                        type="button"
                        className="btn"
                        style={{ padding: '4px 10px', fontSize: '0.78rem' }}
                        onClick={() => setFwFilterPcb(devPcbKey)}
                      >
                        Filter {PCB_TARGET_META[devPcbKey].shortLabel}
                      </button>
                    )}
                  </div>
                )}
                {daftarTampil.length === 0 ? (
                  <p className="muted" style={{ margin: 0 }}>
                    Belum ada rilis firmware PUBLISHED untuk filter PCB ini.
                  </p>
                ) : (
                  daftarTampil.map((fw) => {
                    const fwPcbKey = normalizePcbType(fw.pcbType);
                    const tidakCocokPcb =
                      Boolean(devPcbKey && devPcbKey !== 'all' && fwPcbKey !== 'all' && fwPcbKey !== devPcbKey);

                    return (
                      <div key={fw.id} className="stat-chip stack" style={{ gap: 6 }}>
                        <div className="row between">
                          <div className="row" style={{ gap: 8 }}>
                            <strong>
                              {fw.version} (code {fw.versionCode}) • Tier {fw.minLicensedTier}
                            </strong>
                            <BadgeTargetPcb pcbType={fw.pcbType} />
                          </div>
                          <span
                            className={`pill ${fw.status === 'PUBLISHED'
                              ? 'pill-success'
                              : fw.status === 'DRAFT'
                                ? 'pill-warn'
                                : 'pill-danger'
                              }`}
                          >
                            {fw.status}
                          </span>
                        </div>
                        <div className="muted" style={{ fontSize: '0.84rem' }}>
                          {fw.changelog} • {formatBytes(fw.sizeBytes)}
                        </div>
                        <div className="muted mono" style={{ fontSize: '0.74rem' }}>
                          Target: {PCB_TARGET_META[fwPcbKey].label} • Dirilis:{' '}
                          {formatWaktuRilis(fw.publishedAt || fw.createdAt)} • SHA256: {fw.sha256}
                        </div>
                        {tidakCocokPcb && (
                          <div className="alert" style={{ color: 'var(--danger)', fontSize: '0.78rem' }}>
                            Peringatan: kapsul ini untuk {PCB_TARGET_META[fwPcbKey].label}, tidak cocok
                            dengan {PCB_TARGET_META[devPcbKey || 'all'].label} perangkat {devAktif?.deviceId}.
                          </div>
                        )}
                        {user.role === 'CUSTOMER' ? (
                          <div className="stat-chip" style={{ fontSize: '0.8rem', color: 'var(--info)' }}>
                            Terproteksi Kapsul Terenkripsi (.jwspkg): Unduh &amp; pasang langsung lewat
                            menu <strong>Update Firmware JWS</strong> di Aplikasi Android agar berkas tetap
                            terlindungi dan terverifikasi untuk {PCB_TARGET_META[fwPcbKey].label}.
                          </div>
                        ) : (
                          <button
                            type="button"
                            className="btn btn-primary"
                            disabled={tidakCocokPcb}
                            onClick={async () => {
                              setErrToast('');
                              try {
                                await portalApi.downloadLicensedFirmware(
                                  token,
                                  fw.id,
                                  selectedDevId,
                                  fw.fileName,
                                );
                              } catch (err) {
                                setErrToast(err instanceof Error ? err.message : 'Download ditolak');
                              }
                            }}
                          >
                            <Download size={16} /> Unduh Kapsul {PCB_TARGET_META[fwPcbKey].shortLabel} (.jwspkg)
                          </button>
                        )}
                      </div>
                    );
                  })
                )}
              </div>
            );
          })()}
        </div>

        <div className="card stack">
          <div className="row between">
            <div className="row">
              <Smartphone size={20} />
              <h3 style={{ margin: 0 }}>Aplikasi Android JWS Al-JANNAH</h3>
            </div>
            <span className="pill pill-success">
              {manifest.latestApp ? `v${manifest.latestApp.versionName}` : 'Siap rilis'}
            </span>
          </div>
          {manifest.latestApp ? (
            <>
              <p style={{ margin: 0 }}>{manifest.latestApp.changelog}</p>
              <div className="muted mono">
                File: {manifest.latestApp.fileName} • {formatBytes(manifest.latestApp.sizeBytes)} • Min FW{' '}
                {manifest.latestApp.minFirmwareVersion}
              </div>
              <div className="muted mono" style={{ fontSize: '0.78rem' }}>
                Dirilis: {formatWaktuRilis(manifest.latestApp.createdAt)} • SHA256:{' '}
                {manifest.latestApp.sha256}
              </div>
              <a
                className="btn btn-primary"
                href={`/api/public/download/app/${manifest.latestApp.id}`}
                download={manifest.latestApp.fileName}
              >
                <Download size={16} /> Unduh Aplikasi (.apk)
              </a>
            </>
          ) : (
            <p className="muted" style={{ margin: 0 }}>
              Belum ada APK diterbitkan. Unggah dari Admin Studio atau CI.
            </p>
          )}
        </div>
      </div>
    </div>
  );
}
