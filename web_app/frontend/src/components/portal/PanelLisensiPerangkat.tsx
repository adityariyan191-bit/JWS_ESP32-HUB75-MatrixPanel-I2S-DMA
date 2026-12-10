import { useState } from 'react';
import {
  PANEL_MODULE_PRESETS,
  buildDefaultApSsid,
  parseRequestLisensiString,
  type DeviceLicense,
  type LicenseTier,
  type SyncedDevice,
} from '@jws/shared';
import { CheckCircle2, KeyRound, Plus, ShieldAlert } from 'lucide-react';
import { portalApi } from '../../api';

interface PanelLisensiPerangkatProps {
  token: string;
  busy: boolean;
  licenses: DeviceLicense[];
  devices: SyncedDevice[];
  jumatNextInfo: { pNama: string; pKey: string };
  onSetBusy: (next: boolean) => void;
  onToast: (msg: string) => void;
  onError: (msg: string) => void;
  onDeviceRegistered: (deviceId: string) => Promise<void>;
}

/** Panel pendaftaran Device_ID terikat panel ECDSA JWS2 serta daftar lisensi perangkat. */
export function PanelLisensiPerangkat({
  token,
  busy,
  licenses,
  devices,
  jumatNextInfo,
  onSetBusy,
  onToast,
  onError,
  onDeviceRegistered,
}: PanelLisensiPerangkatProps) {
  const [newDeviceId, setNewDeviceId] = useState('');
  const [newDeviceName, setNewDeviceName] = useState('');
  const [newTier, setNewTier] = useState<LicenseTier>('PRO');
  const [newPanelW, setNewPanelW] = useState('64');
  const [newPanelH, setNewPanelH] = useState('32');
  const [newPanelCols, setNewPanelCols] = useState('2');
  const [newPanelRows, setNewPanelRows] = useState('1');
  const [newPanelEpoch, setNewPanelEpoch] = useState('1');

  const registerDevice = async (e: React.FormEvent) => {
    e.preventDefault();
    if (busy) return;
    onSetBusy(true);
    onToast('');
    onError('');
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
      setNewDeviceId('');
      setNewDeviceName('');
      onToast(`Perangkat ${res.license.deviceId} aktif! Kode: ${res.license.activationCode}`);
      await onDeviceRegistered(res.license.deviceId);
    } catch (err) {
      onError(err instanceof Error ? err.message : 'Gagal mendaftarkan Device_ID');
    } finally {
      onSetBusy(false);
    }
  };

  return (
    <div className="card stack">
      <div className="row">
        <KeyRound size={20} color="var(--primary)" />
        <h3 style={{ margin: 0 }}>Registrasi &amp; Aktivasi Device_ID (ECDSA)</h3>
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
          </strong>{' '}
          &bull; Mengganti panel setelah aktivasi akan mencabut kode lama permanen dan memotong
          kuota baru.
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
                        <CheckCircle2 size={13} /> Aktif ({lic.tier}) &bull; Sesi #
                        {lic.licenseEpoch ?? 1}
                      </>
                    )}
                  </span>
                </div>
                <div className="muted" style={{ fontSize: '0.84rem' }}>
                  {lic.deviceName} &bull; Panel {lic.panelWidth ?? 64}x{lic.panelHeight ?? 32} (
                  {lic.panelCols ?? 2}x{lic.panelRows ?? 1})
                  {synced ? ` • FW ${synced.firmwareVersion} • Mode ${synced.mode || 'STA'}` : ''}
                </div>
                {synced?.settingsSnapshot && (
                  <div className="muted" style={{ fontSize: '0.78rem' }}>
                    Jum&apos;at {jumatNextInfo.pNama}:{' '}
                    {String(
                      synced.settingsSnapshot[jumatNextInfo.pKey] ||
                        synced.settingsSnapshot.teks_jumat ||
                        'Belum diisi',
                    )}
                  </div>
                )}
                <div
                  className="muted mono"
                  style={{ fontSize: '0.78rem', overflowWrap: 'anywhere' }}
                >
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
  );
}
