// Panel manajemen akun pengguna, kuota lisensi, serta override/pencabutan lisensi HMAC
import { useState } from 'react';
import type { DeviceLicense, LicenseTier, PortalRole, PortalUser } from '@jws/shared';
import { KeyRound, Plus, UserCheck, UserX } from 'lucide-react';
import { portalApi } from '../../api';

interface Props {
  token: string;
  currentUserId?: string;
  users: PortalUser[];
  licenses: DeviceLicense[];
  onReload: () => Promise<void>;
  onToast: (pesan: string) => void;
}

export function PanelAkses({ token, currentUserId, users, licenses, onReload, onToast }: Props) {
  const [newUserName, setNewUserName] = useState('');
  const [newUserEmail, setNewUserEmail] = useState('');
  const [newUserPw, setNewUserPw] = useState('');
  const [newUserRole, setNewUserRole] = useState<PortalRole>('PROGRAMMER');
  const [newUserQuota, setNewUserQuota] = useState('10');

  const [ovDevId, setOvDevId] = useState('');
  const [ovDevName, setOvDevName] = useState('');
  const [ovOwnerEmail, setOvOwnerEmail] = useState('');
  const [ovTier, setOvTier] = useState<LicenseTier>('PRO');

  return (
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
            onToast('Akun baru berhasil dibuat');
            await onReload();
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
                      disabled={u.licenseQuota <= 0}
                      onClick={async () => {
                        await portalApi.updateUser(token, u.id, {
                          licenseQuota: Math.max(0, u.licenseQuota - 1),
                        });
                        await onReload();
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
                        await onReload();
                      }}
                    >
                      +1 Kuota
                    </button>
                    <button
                      type="button"
                      className={`btn ${isDisabled ? 'btn-primary' : 'btn-danger'}`}
                      disabled={isProtected}
                      title={
                        isProtected
                          ? 'Akun Super Admin utama / sedang login tidak dapat dimatikan'
                          : isDisabled
                            ? 'Aktifkan kembali akun user'
                            : 'Matikan user agar tidak dapat login'
                      }
                      onClick={async () => {
                        try {
                          await portalApi.updateUser(token, u.id, { disabled: !isDisabled });
                          onToast(
                            isDisabled
                              ? `Akun ${u.email} diaktifkan kembali`
                              : `Akun ${u.email} dinonaktifkan`,
                          );
                          await onReload();
                        } catch (err) {
                          onToast(err instanceof Error ? err.message : 'Gagal mengubah status akun');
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
            onToast(`Kode aktivasi ${res.license.deviceId}: ${res.license.activationCode}`);
            await onReload();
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
                onClick={async () => {
                  await portalApi.revokeLicense(token, lic.deviceId, !lic.revoked);
                  await onReload();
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
