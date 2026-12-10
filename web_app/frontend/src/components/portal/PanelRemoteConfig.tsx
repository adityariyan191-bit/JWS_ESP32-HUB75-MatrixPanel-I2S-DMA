import { useState } from 'react';
import {
  buildDefaultApSsid,
  type DeviceLicense,
  type PendingJwsConfig,
} from '@jws/shared';
import { Download, Send, Upload } from 'lucide-react';
import { portalApi } from '../../api';

type JumatPetugasDraft = { khatib: string; imam: string; muadzin: string; bilal: string };

const rakitTeksJumat = (d: JumatPetugasDraft): string =>
  [
    d.khatib.trim() ? `Khatib : ${d.khatib.trim()}` : '',
    d.imam.trim() ? `Imam : ${d.imam.trim()}` : '',
    d.muadzin.trim() ? `Muadzin : ${d.muadzin.trim()}` : '',
    d.bilal.trim() ? `Bilal : ${d.bilal.trim()}` : '',
  ]
    .filter(Boolean)
    .join(' | ')
    .slice(0, 139);

const uraiTeksJumat = (raw: string): JumatPetugasDraft => {
  const out: JumatPetugasDraft = { khatib: '', imam: '', muadzin: '', bilal: '' };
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

interface PanelRemoteConfigProps {
  token: string;
  busy: boolean;
  licenses: DeviceLicense[];
  selectedDevId: string;
  jumatNextInfo: { pNama: string; pKey: string; waktuLabel: string; tglText: string };
  onSelectDevice: (deviceId: string) => void;
  onSetBusy: (next: boolean) => void;
  onToast: (msg: string) => void;
  onError: (msg: string) => void;
  onReloadWorkspace: () => Promise<void>;
}

/** Panel simulasi & pengiriman konfigurasi jarak jauh (Mode STA) lengkap beserta ekspor/impor JSON. */
export function PanelRemoteConfig({
  token,
  busy,
  licenses,
  selectedDevId,
  jumatNextInfo,
  onSelectDevice,
  onSetBusy,
  onToast,
  onError,
  onReloadWorkspace,
}: PanelRemoteConfigProps) {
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
  const [cfgJumatPasaran, setCfgJumatPasaran] = useState<Record<string, JumatPetugasDraft>>({
    jumat_legi: { khatib: '', imam: '', muadzin: '', bilal: '' },
    jumat_pahing: { khatib: '', imam: '', muadzin: '', bilal: '' },
    jumat_pon: { khatib: '', imam: '', muadzin: '', bilal: '' },
    jumat_wage: { khatib: '', imam: '', muadzin: '', bilal: '' },
    jumat_kliwon: { khatib: '', imam: '', muadzin: '', bilal: '' },
  });
  const [activeJumatKey, setActiveJumatKey] = useState<string>(jumatNextInfo.pKey);
  const [editedJumatKeys, setEditedJumatKeys] = useState<Set<string>>(() => new Set());
  const [cfgBundleExtra, setCfgBundleExtra] = useState<Partial<PendingJwsConfig> | null>(null);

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

  const pushConfig = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedDevId || busy) return;
    onSetBusy(true);
    onToast('');
    onError('');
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
      onToast(
        `Konfigurasi diantrekan untuk ${selectedDevId}. ESP32 akan menariknya otomatis saat terhubung ke router (Mode STA).`,
      );
      await onReloadWorkspace();
    } catch (err) {
      onError(err instanceof Error ? err.message : 'Gagal mengirim konfigurasi');
    } finally {
      onSetBusy(false);
    }
  };

  const handleImportConfigTemplate = async (file: File | null) => {
    if (!file) return;
    onToast('');
    onError('');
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
      onToast(
        `File config ${file.name} dimuat (${parsed.pcb_config ? `PCB ${parsed.pcb_config}` : 'umum'}). Klik Antrekan Sinkronisasi untuk mengirim ke perangkat.`,
      );
    } catch (err) {
      onError(err instanceof Error ? err.message : 'Format jws_config.json tidak valid');
    }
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

  return (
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
              MODE {cfgDisplayMode} &bull; IQOMAH {cfgIqom1}m &bull; BRIGHT {cfgBrightness}/255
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
            onChange={(e) => onSelectDevice(e.target.value)}
            required
          >
            <option value="">-- Pilih Device_ID --</option>
            {licenses
              .filter((l) => !l.revoked)
              .map((l, idx) => (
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
            SSID AP Default: {buildDefaultApSsid(cfgMasjid, selectedDevId || 'JWS-A4CF12-89B0')}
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
                gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 120px), 1fr))',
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
                gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 120px), 1fr))',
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
                gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 150px), 1fr))',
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
                  gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 140px), 1fr))',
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
              Jum&apos;at Berikutnya: Jum&apos;at {jumatNextInfo.pNama} ({jumatNextInfo.waktuLabel}{' '}
              &bull; {jumatNextInfo.tglText})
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
                  {k === jumatNextInfo.pKey ? `${lbl} ★` : lbl}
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
              {cfgBundleExtra.panel_width
                ? ` • Panel ${cfgBundleExtra.panel_width}x${cfgBundleExtra.panel_height} x${cfgBundleExtra.panel_count ?? 2}`
                : ''}
              {cfgBundleExtra.pins ? ' • Custom Pinout GPIO siap' : ''}
            </span>
            <button type="button" className="btn" onClick={() => setCfgBundleExtra(null)}>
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
          <button type="button" className="btn" onClick={handleExportConfigTemplate}>
            <Download size={15} /> Ekspor Templat
          </button>
        </div>
      </form>
    </div>
  );
}
