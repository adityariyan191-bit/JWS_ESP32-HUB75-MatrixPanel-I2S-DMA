// Panel manajemen akun pengguna, kuota lisensi, serta override/pencabutan lisensi HMAC
import { useState } from 'react';
import {
  PANEL_MODULE_PRESETS,
  parseRequestLisensiString,
  type DeviceLicense,
  type LicenseTier,
  type PortalRole,
  type PortalUser,
} from '@jws/shared';
import { KeyRound, Plus, UserCheck, UserX } from 'lucide-react';
import { portalApi } from '../../api';

interface Props {
  token: string;
  currentUserId?: string;
  users: PortalUser[];
  licenses: DeviceLicense[];
  onReload: () => Promise<void>;
  onToast: (pesan: string) => void;
  onError?: (pesan: string) => void;
}

export function PanelAkses({ token, currentUserId, users, licenses, onReload, onToast, onError }: Props) {
  const [busy, setBusy] = useState(false);
  const [newUserName, setNewUserName] = useState('');
  const [newUserEmail, setNewUserEmail] = useState('');
  const [newUserPw, setNewUserPw] = useState('');
  const [newUserRole, setNewUserRole] = useState<PortalRole>('PROGRAMMER');
  const [newUserQuota, setNewUserQuota] = useState('10');

  const [ovDevId, setOvDevId] = useState('');
  const [ovDevName, setOvDevName] = useState('');
  const [ovOwnerEmail, setOvOwnerEmail] = useState('');
  const [ovTier, setOvTier] = useState<LicenseTier>('PRO');
  const [ovPanelW, setOvPanelW] = useState('64');
  const [ovPanelH, setOvPanelH] = useState('32');
  const [ovPanelCols, setOvPanelCols] = useState('2');
  const [ovPanelRows, setOvPanelRows] = useState('1');
  const [ovEpoch, setOvEpoch] = useState('1');

  return (
    <div className="grid-2">
      <div className="card stack">
        <h3 style={{ margin: 0 }}>Manajemen Akun &amp; Kuota Lisensi ({users.length})</h3>
        <form
          className="stack"
          onSubmit={async (e) => {
            e.preventDefault();
            if (busy) return;
            setBusy(true);
            onError?.('');
            try {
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
              onToast('Akun baru berhasil dibuat');
              await onReload();
            } catch (err) {
              onError?.(err instanceof Error ? err.message : 'Gagal membuat akun baru');
            } finally {
              setBusy(false);
            }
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
          <button type="submit" className="btn btn-primary" disabled={busy}>
            <Plus size={16} /> Tambah User
          </button>
        </form>
        <hr style={{ borderColor: 'var(--border)', width: '100%' }} />
        <div className="stack">
          {users.map((u) => {
            const isProtected = u.id === 'usr-super-admin' || u.id === currentUserId;
            const isDisabled = Boolean(u.disabled);
            return (
              <div
                key={u.id}
                className="stat-chip stack"
                style={{ gap: 8, opacity: isDisabled ? 0.78 : 1 }}
              >
                <div className="row between">
                  <div>
                    <strong>{u.name}</strong>
                    <div className="muted mono" style={{ fontSize: '0.8rem' }}>
                      {u.email}
                    </div>
                  </div>
                  <div className="row" style={{ gap: 6 }}>
                    <span className="pill pill-info">{u.role}</span>
                    <span className={`pill ${isDisabled ? 'pill-danger' : 'pill-success'}`}>
                      {isDisabled ? 'NONAKTIF' : 'AKTIF'}
                    </span>
                  </div>
                </div>
                <div className="row between">
                  <span className="muted" style={{ fontSize: '0.82rem' }}>
                    Kuota Lisensi: <strong>{u.licenseQuota}</strong>
                  </span>
                  <div className="row">
                    <button
                      type="button"
                      className="btn"
                      disabled={busy || u.licenseQuota <= 0}
                      onClick={async () => {
                        setBusy(true);
                        onError?.('');
                        try {
                          await portalApi.updateUser(token, u.id, {
                            licenseQuota: Math.max(0, u.licenseQuota - 1),
                          });
                          await onReload();
                        } catch (err) {
                          onError?.(err instanceof Error ? err.message : 'Gagal mengurangi kuota');
                        } finally {
                          setBusy(false);
                        }
                      }}
                    >
                      -1 Kuota
                    </button>
                    <button
                      type="button"
                      className="btn btn-primary"
                      disabled={busy}
                      onClick={async () => {
                        setBusy(true);
                        onError?.('');
                        try {
                          await portalApi.updateUser(token, u.id, {
                            licenseQuota: u.licenseQuota + 1,
                          });
                          await onReload();
                        } catch (err) {
                          onError?.(err instanceof Error ? err.message : 'Gagal menambah kuota');
                        } finally {
                          setBusy(false);
                        }
                      }}
                    >
                      +1 Kuota
                    </button>
                    <button
                      type="button"
                      className={`btn ${isDisabled ? 'btn-primary' : 'btn-danger'}`}
                      disabled={busy || isProtected}
                      title={
                        isProtected
                          ? 'Akun Super Admin utama / sedang login tidak dapat dimatikan'
                          : isDisabled
                            ? 'Aktifkan kembali akun user'
                            : 'Matikan user agar tidak dapat login'
                      }
                      onClick={async () => {
                        setBusy(true);
                        onError?.('');
                        try {
                          await portalApi.updateUser(token, u.id, { disabled: !isDisabled });
                          onToast(
                            isDisabled
                              ? `Akun ${u.email} diaktifkan kembali`
                              : `Akun ${u.email} dinonaktifkan`,
                          );
                          await onReload();
                        } catch (err) {
                          onError?.(err instanceof Error ? err.message : 'Gagal mengubah status akun');
                        } finally {
                          setBusy(false);
                        }
                      }}
                    >
                      {isDisabled ? <UserCheck size={15} /> : <UserX size={15} />}
                      {isDisabled ? 'Aktifkan User' : 'Matikan User'}
                    </button>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      </div>

      <div className="card stack">
        <div className="row">
          <KeyRound size={20} color="var(--primary)" />
          <h3 style={{ margin: 0 }}>Override &amp; Revoke Lisensi ECDSA Panel ({licenses.length})</h3>
        </div>
        <form
          className="stack"
          onSubmit={async (e) => {
            e.preventDefault();
            if (busy) return;
            setBusy(true);
            onError?.('');
            try {
              const res = await portalApi.overrideLicense(token, {
                deviceId: ovDevId,
                deviceName: ovDevName || `JWS ${ovDevId}`,
                tier: ovTier,
                ownerEmail: ovOwnerEmail || undefined,
                panelWidth: Number.parseInt(ovPanelW, 10) || 64,
                panelHeight: Number.parseInt(ovPanelH, 10) || 32,
                panelCols: Number.parseInt(ovPanelCols, 10) || 2,
                panelRows: Number.parseInt(ovPanelRows, 10) || 1,
                licenseEpoch: Number.parseInt(ovEpoch, 10) || 1,
              });
              setOvDevId('');
              setOvDevName('');
              onToast(`Kode aktivasi ${res.license.deviceId}: ${res.license.activationCode}`);
              await onReload();
            } catch (err) {
              onError?.(err instanceof Error ? err.message : 'Gagal membuat lisensi override');
            } finally {
              setBusy(false);
            }
          }}
        >
          <div className="grid-2">
            <div className="field">
              <label>Device_ID / String Request HP</label>
              <input
                className="input mono"
                value={ovDevId}
                onChange={(e) => {
                  const parsed = parseRequestLisensiString(e.target.value);
                  if (parsed) {
                    setOvDevId(parsed.deviceId);
                    if (parsed.panelWidth) setOvPanelW(String(parsed.panelWidth));
                    if (parsed.panelHeight) setOvPanelH(String(parsed.panelHeight));
                    if (parsed.panelCols) setOvPanelCols(String(parsed.panelCols));
                    if (parsed.panelRows) setOvPanelRows(String(parsed.panelRows));
                    if (parsed.licenseEpoch) setOvEpoch(String(parsed.licenseEpoch));
                  } else {
                    setOvDevId(e.target.value.toUpperCase());
                  }
                }}
                placeholder="JWS-A4CF12-89B0|64x32|2x1|E1"
                required
              />
            </div>
            <div className="field">
              <label>Tier &amp; Preset Panel</label>
              <div className="grid-2">
                <select
                  className="select"
                  value={ovTier}
                  onChange={(e) => setOvTier(e.target.value as LicenseTier)}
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
                      setOvPanelW(String(p.width));
                      setOvPanelH(String(p.height));
                    }
                  }}
                >
                  <option value="">Preset...</option>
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
                  value={ovPanelW}
                  onChange={(e) => setOvPanelW(e.target.value)}
                />
                <input
                  className="input mono"
                  type="number"
                  min={8}
                  max={255}
                  value={ovPanelH}
                  onChange={(e) => setOvPanelH(e.target.value)}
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
                  value={ovPanelCols}
                  onChange={(e) => setOvPanelCols(e.target.value)}
                />
                <input
                  className="input mono"
                  type="number"
                  min={1}
                  max={6}
                  value={ovPanelRows}
                  onChange={(e) => setOvPanelRows(e.target.value)}
                />
              </div>
            </div>
            <div className="field">
              <label>Sesi / Epoch</label>
              <input
                className="input mono"
                type="number"
                min={1}
                value={ovEpoch}
                onChange={(e) => setOvEpoch(e.target.value)}
              />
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
          <button type="submit" className="btn btn-primary" disabled={busy}>
            <KeyRound size={16} /> Generate Kode Aktivasi (Admin Override)
          </button>
        </form>
        <hr style={{ borderColor: 'var(--border)', width: '100%' }} />
        <div className="stack">
          {licenses.map((lic) => (
            <div key={lic.activationCode} className="stat-chip stack" style={{ gap: 6 }}>
              <div className="row between">
                <strong className="mono">{lic.deviceId}</strong>
                <span className={`pill ${lic.revoked ? 'pill-danger' : 'pill-success'}`}>
                  {lic.revoked
                    ? `REVOKED • #${lic.licenseEpoch ?? 1}`
                    : `ACTIVE (${lic.tier}) • Sesi #${lic.licenseEpoch ?? 1}`}
                </span>
              </div>
              <div className="muted" style={{ fontSize: '0.82rem' }}>
                Pemilik: {lic.ownerEmail} • {lic.deviceName} • Panel {lic.panelWidth ?? 64}x
                {lic.panelHeight ?? 32} ({lic.panelCols ?? 2}x{lic.panelRows ?? 1})
              </div>
              {(lic.defaultApSsid || lic.defaultApPassword) && (
                <div className="muted mono" style={{ fontSize: '0.78rem', overflowWrap: 'anywhere' }}>
                  {lic.defaultApSsid ? `SSID: ${lic.defaultApSsid}` : ''}
                  {lic.defaultApPassword ? ` • Sandi WiFi: ${lic.defaultApPassword}` : ''}
                </div>
              )}
              <div className="code-box mono">{lic.activationCode}</div>
              <button
                type="button"
                className={`btn ${lic.revoked ? 'btn-primary' : 'btn-danger'}`}
                disabled={busy}
                onClick={async () => {
                  setBusy(true);
                  onError?.('');
                  try {
                    await portalApi.revokeLicense(token, lic.deviceId, !lic.revoked, lic.activationCode);
                    onToast(
                      lic.revoked
                        ? `Lisensi ${lic.deviceId} diaktifkan kembali`
                        : `Lisensi ${lic.deviceId} dicabut`,
                    );
                    await onReload();
                  } catch (err) {
                    onError?.(err instanceof Error ? err.message : 'Gagal mengubah status lisensi');
                  } finally {
                    setBusy(false);
                  }
                }}
              >
                {lic.revoked ? 'Aktifkan Kembali' : 'Cabut Lisensi (Revoke)'}
              </button>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
