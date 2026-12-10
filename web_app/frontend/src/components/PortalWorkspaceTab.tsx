import { useCallback, useEffect, useMemo, useState } from 'react';
import type {
  DeviceLicense,
  FirmwareRelease,
  PortalUser,
  SyncedDevice,
} from '@jws/shared';
import { LogOut } from 'lucide-react';
import { portalApi, type PublicManifest } from '../api';
import { PanelKatalogFirmwarePortal } from './portal/PanelKatalogFirmwarePortal';
import { PanelLisensiPerangkat } from './portal/PanelLisensiPerangkat';
import { PanelProgrammerDraft } from './portal/PanelProgrammerDraft';
import { PanelRemoteConfig } from './portal/PanelRemoteConfig';

interface Props {
  manifest: PublicManifest;
  token: string;
  user: PortalUser;
  onLogout: () => void;
  onRefreshManifest: () => Promise<void>;
}

/** Orkestrator workspace terpadu untuk Customer & Programmer dengan sub-panel modular. */
export function PortalWorkspaceTab({
  manifest,
  token,
  user,
  onLogout,
  onRefreshManifest,
}: Props) {
  const [busy, setBusy] = useState(false);
  const [licenses, setLicenses] = useState<DeviceLicense[]>([]);
  const [devices, setDevices] = useState<SyncedDevice[]>([]);
  const [quotaUsed, setQuotaUsed] = useState(0);
  const [licenseQuota, setLicenseQuota] = useState(0);
  const [firmwares, setFirmwares] = useState<Array<FirmwareRelease & { downloadUrl: string }>>([]);
  const [selectedDevId, setSelectedDevId] = useState('');
  const [toast, setToast] = useState('');
  const [errToast, setErrToast] = useState('');

  const jumatNextInfo = useMemo(() => {
    const daftarPasaran = ['Legi', 'Pahing', 'Pon', 'Wage', 'Kliwon'];
    const skr = new Date();
    const sisa = (5 - skr.getDay() + 7) % 7;
    const tglJumat = new Date(skr.getFullYear(), skr.getMonth(), skr.getDate() + sisa);
    const diffHari = Math.round(
      (Date.UTC(tglJumat.getFullYear(), tglJumat.getMonth(), tglJumat.getDate()) -
        Date.UTC(1945, 7, 17)) /
        86400000,
    );
    const pIdx = ((diffHari % 5) + 5) % 5;
    const pNama = daftarPasaran[pIdx];
    const pKey = `jumat_${pNama.toLowerCase()}`;
    const waktuLabel =
      sisa === 0 ? "Hari Ini Jum'at" : sisa === 1 ? "Besok Jum'at" : `${sisa} Hari Lagi`;
    return {
      pNama,
      pKey,
      waktuLabel,
      tglText: tglJumat.toLocaleDateString('id-ID', {
        day: 'numeric',
        month: 'short',
        year: 'numeric',
      }),
    };
  }, []);

  const loadWorkspace = useCallback(async () => {
    try {
      const [devData, fwRes] = await Promise.all([
        portalApi.getCustomerDevices(token),
        user.role === 'PROGRAMMER' || user.role === 'SUPER_ADMIN'
          ? portalApi.getProgrammerFirmwares(token)
          : portalApi.getCustomerFirmwares(token),
      ]);
      setLicenses(devData.licenses);
      setDevices(devData.devices);
      setQuotaUsed(devData.quotaUsed);
      setLicenseQuota(devData.licenseQuota);
      if (devData.licenses.length > 0) {
        setSelectedDevId((prev) => prev || devData.licenses[0].deviceId);
      }
      setFirmwares(fwRes.firmwares);
    } catch {
      // Kesalahan ditangani pada tiap aksi pengguna
    }
  }, [token, user.role]);

  useEffect(() => {
    void loadWorkspace();
  }, [loadWorkspace]);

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

      {canUpload && (
        <PanelProgrammerDraft
          token={token}
          busy={busy}
          onSetBusy={setBusy}
          onToast={setToast}
          onError={setErrToast}
          onSuccessReload={async () => {
            await Promise.all([loadWorkspace(), onRefreshManifest()]);
          }}
        />
      )}

      <div className="grid-2">
        <PanelLisensiPerangkat
          token={token}
          busy={busy}
          licenses={licenses}
          devices={devices}
          jumatNextInfo={jumatNextInfo}
          onSetBusy={setBusy}
          onToast={setToast}
          onError={setErrToast}
          onDeviceRegistered={async (deviceId) => {
            setSelectedDevId(deviceId);
            await loadWorkspace();
          }}
        />

        <PanelRemoteConfig
          token={token}
          busy={busy}
          licenses={licenses}
          selectedDevId={selectedDevId}
          jumatNextInfo={jumatNextInfo}
          onSelectDevice={setSelectedDevId}
          onSetBusy={setBusy}
          onToast={setToast}
          onError={setErrToast}
          onReloadWorkspace={loadWorkspace}
        />
      </div>

      <PanelKatalogFirmwarePortal
        token={token}
        user={user}
        manifest={manifest}
        firmwares={firmwares}
        devices={devices}
        selectedDevId={selectedDevId}
        onError={setErrToast}
      />
    </div>
  );
}
