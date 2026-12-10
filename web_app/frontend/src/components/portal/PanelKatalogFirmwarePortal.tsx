import { useState } from 'react';
import {
  PCB_TARGET_META,
  normalizePcbType,
  type FirmwareRelease,
  type PortalUser,
  type SyncedDevice,
} from '@jws/shared';
import { Cpu, Download, Smartphone } from 'lucide-react';
import { formatBytes, formatWaktuRilis, portalApi, type PublicManifest } from '../../api';
import {
  BadgeTargetPcb,
  FilterPcbTabs,
  RingkasanRilisPcb,
  filterFirmwaresByPcb,
  type FilterPcbPilihan,
} from '../FilterPcbRilis';

interface PanelKatalogFirmwarePortalProps {
  token: string;
  user: PortalUser;
  manifest: PublicManifest;
  firmwares: Array<FirmwareRelease & { downloadUrl: string }>;
  devices: SyncedDevice[];
  selectedDevId: string;
  onError: (msg: string) => void;
}

/** Panel unduhan firmware berlisensi per PCB & APK Android resmi di Portal. */
export function PanelKatalogFirmwarePortal({
  token,
  user,
  manifest,
  firmwares,
  devices,
  selectedDevId,
  onError,
}: PanelKatalogFirmwarePortalProps) {
  const [fwFilterPcb, setFwFilterPcb] = useState<FilterPcbPilihan>('semua');
  const devAktif = devices.find((d) => d.deviceId === selectedDevId);
  const devPcbKey = devAktif ? normalizePcbType(devAktif.pcbType) : null;
  const daftarTampil = filterFirmwaresByPcb(firmwares, fwFilterPcb);

  return (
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
              const tidakCocokPcb = Boolean(
                devPcbKey && devPcbKey !== 'all' && fwPcbKey !== 'all' && fwPcbKey !== devPcbKey,
              );

              return (
                <div key={fw.id} className="stat-chip stack" style={{ gap: 6 }}>
                  <div className="row between">
                    <div className="row" style={{ gap: 8 }}>
                      <strong>
                        {fw.version} (code {fw.versionCode}) &bull; Tier {fw.minLicensedTier}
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
                  <div className="muted" style={{ fontSize: '0.84rem' }}>
                    {fw.changelog} &bull; {formatBytes(fw.sizeBytes)}
                  </div>
                  <div className="muted mono" style={{ fontSize: '0.74rem' }}>
                    Target: {PCB_TARGET_META[fwPcbKey].label} &bull; Dirilis:{' '}
                    {formatWaktuRilis(fw.publishedAt || fw.createdAt)} &bull; SHA256: {fw.sha256}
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
                      menu <strong>Update Firmware JWS</strong> di Aplikasi Android agar berkas
                      tetap terlindungi dan terverifikasi untuk {PCB_TARGET_META[fwPcbKey].label}.
                    </div>
                  ) : (
                    <button
                      type="button"
                      className="btn btn-primary"
                      disabled={tidakCocokPcb}
                      onClick={async () => {
                        onError('');
                        try {
                          await portalApi.downloadLicensedFirmware(
                            token,
                            fw.id,
                            selectedDevId,
                            fw.fileName,
                          );
                        } catch (err) {
                          onError(err instanceof Error ? err.message : 'Download ditolak');
                        }
                      }}
                    >
                      <Download size={16} /> Unduh Kapsul {PCB_TARGET_META[fwPcbKey].shortLabel}{' '}
                      (.jwspkg)
                    </button>
                  )}
                </div>
              );
            })
          )}
        </div>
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
              File: {manifest.latestApp.fileName} &bull; {formatBytes(manifest.latestApp.sizeBytes)}{' '}
              &bull; Min FW {manifest.latestApp.minFirmwareVersion}
            </div>
            <div className="muted mono" style={{ fontSize: '0.78rem' }}>
              Dirilis: {formatWaktuRilis(manifest.latestApp.createdAt)} &bull; SHA256:{' '}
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
  );
}
