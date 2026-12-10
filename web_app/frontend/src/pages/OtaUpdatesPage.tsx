import { useState } from 'react';
import {
  Check,
  Copy,
  Cpu,
  Download,
  ExternalLink,
  LogIn,
  ShieldCheck,
  Smartphone,
  UserPlus,
  Wifi,
} from 'lucide-react';
import { PCB_TARGET_META, normalizePcbType, type PortalUser } from '@jws/shared';
import { formatBytes, formatWaktuRilis, portalApi, type PublicManifest } from '../api';
import {
  BadgeTargetPcb,
  FilterPcbTabs,
  RingkasanRilisPcb,
  filterFirmwaresByPcb,
  type FilterPcbPilihan,
} from '../components/FilterPcbRilis';
import type { PageId } from '../router';

interface OtaUpdatesPageProps {
  manifest: PublicManifest;
  token: string | null;
  user: PortalUser | null;
  onNavigate: (page: PageId) => void;
}

/** Halaman khusus Update APK & Firmware OTA terpisah dari halaman Login/Register. */
export function OtaUpdatesPage({ manifest, token, user, onNavigate }: OtaUpdatesPageProps) {
  const [fwFilterPcb, setFwFilterPcb] = useState<FilterPcbPilihan>('semua');
  const [copiedId, setCopiedId] = useState<string>('');
  const [guideMode, setGuideMode] = useState<'ap' | 'sta'>('ap');
  const [dlError, setDlError] = useState<string>('');

  const handleCopySha = async (key: string, value: string) => {
    setDlError('');
    try {
      if (navigator.clipboard?.writeText) {
        await navigator.clipboard.writeText(value);
      } else {
        throw new Error('Clipboard API tidak tersedia');
      }
      setCopiedId(key);
      window.setTimeout(() => setCopiedId(''), 1800);
    } catch {
      // Fallback untuk akses HTTP LAN (non-HTTPS) saat navigator.clipboard diblokir browser
      try {
        const ta = document.createElement('textarea');
        ta.value = value;
        ta.setAttribute('readonly', '');
        ta.style.position = 'fixed';
        ta.style.opacity = '0';
        document.body.appendChild(ta);
        ta.select();
        const ok = document.execCommand('copy');
        document.body.removeChild(ta);
        if (!ok) throw new Error('execCommand ditolak');
        setCopiedId(key);
        window.setTimeout(() => setCopiedId(''), 1800);
      } catch {
        setDlError(`Salin manual SHA-256: ${value}`);
      }
    }
  };

  const firmwaresPublik = filterFirmwaresByPcb(manifest.firmwares, fwFilterPcb);
  const workspacePage: PageId = user?.role === 'SUPER_ADMIN' ? 'admin' : 'portal';

  return (
    <div className="stack page-enter">
      {/* Header Status OTA & Rilis Terbaru */}
      <section className="card ota-hero-banner">
        <div className="stack" style={{ gap: 8 }}>
          <div className="row" style={{ gap: 8 }}>
            <span className="pill pill-success">
              <ShieldCheck size={14} /> Pusat Update &amp; OTA Resmi
            </span>
            <span className="pill pill-info">Protokol v{manifest.protocolVersion}</span>
          </div>
          <h1 style={{ margin: 0, fontSize: 'clamp(1.35rem, 2.5vw, 1.95rem)' }}>
            Unduhan Aplikasi Android &amp; Katalog Firmware ESP32
          </h1>
          <p className="muted" style={{ margin: 0, maxWidth: '72ch' }}>
            Halaman rilis terpusat untuk memeriksa kompatibilitas versi APK, mengunduh installer
            Android resmi, dan memantau firmware terenkripsi{' '}
            <code className="mono">.jwspkg</code> untuk setiap varian PCB.
          </p>
        </div>

        <div className="row" style={{ alignItems: 'center' }}>
          {user ? (
            <button
              type="button"
              className="btn btn-primary"
              onClick={() => onNavigate(workspacePage)}
            >
              <ExternalLink size={16} />{' '}
              {user.role === 'SUPER_ADMIN' ? 'Kelola di Admin Studio' : 'Buka Portal Perangkat'}
            </button>
          ) : (
            <>
              <button type="button" className="btn btn-primary" onClick={() => onNavigate('login')}>
                <LogIn size={16} /> Masuk Portal
              </button>
              <button type="button" className="btn" onClick={() => onNavigate('register')}>
                <UserPlus size={16} /> Daftar Akun
              </button>
            </>
          )}
        </div>
      </section>

      {dlError && (
        <div className="alert" style={{ color: 'var(--danger)' }}>
          {dlError}
        </div>
      )}

      <div className="grid-2">
        {/* Kartu Unduhan APK Publik */}
        <section className="card stack">
          <div className="row between">
            <div className="row">
              <div className="feature-icon-pill">
                <Smartphone size={20} />
              </div>
              <div>
                <h2 style={{ margin: 0, fontSize: '1.15rem' }}>Aplikasi Android (.apk)</h2>
                <span className="muted" style={{ fontSize: '0.82rem' }}>
                  Kontrol Lokal AP/STA, Audio, Kiblat &amp; OTA
                </span>
              </div>
            </div>
            <span className="pill pill-success">
              {manifest.latestApp ? `v${manifest.latestApp.versionName}` : 'Belum Rilis'}
            </span>
          </div>

          {manifest.latestApp ? (
            <>
              <p style={{ margin: 0, fontSize: '0.92rem' }}>{manifest.latestApp.changelog}</p>
              <div className="stat-chip stack" style={{ gap: 6 }}>
                <div className="row between">
                  <span>Berkas Rilis</span>
                  <strong className="mono">{manifest.latestApp.fileName}</strong>
                </div>
                <div className="row between">
                  <span>Ukuran / Kode Versi</span>
                  <strong>
                    {formatBytes(manifest.latestApp.sizeBytes)} &bull; Build +
                    {manifest.latestApp.versionCode}
                  </strong>
                </div>
                <div className="row between">
                  <span>Min. Firmware ESP32</span>
                  <strong>{manifest.latestApp.minFirmwareVersion}</strong>
                </div>
                <div className="row between">
                  <span>Tanggal Rilis</span>
                  <span>{formatWaktuRilis(manifest.latestApp.createdAt)}</span>
                </div>
                <div className="row between" style={{ gap: 8 }}>
                  <span className="muted mono" style={{ fontSize: '0.75rem' }}>
                    SHA-256: {manifest.latestApp.sha256.slice(0, 24)}...
                  </span>
                  <button
                    type="button"
                    className="btn"
                    style={{ padding: '4px 10px', fontSize: '0.76rem' }}
                    onClick={() => handleCopySha('apk-sha', manifest.latestApp!.sha256)}
                  >
                    {copiedId === 'apk-sha' ? <Check size={14} /> : <Copy size={14} />}
                    {copiedId === 'apk-sha' ? 'Tersalin' : 'Salin SHA-256'}
                  </button>
                </div>
              </div>
              <div className="row">
                <a
                  className="btn btn-primary"
                  href={`/api/public/download/app/${manifest.latestApp.id}`}
                  download={manifest.latestApp.fileName}
                >
                  <Download size={16} /> Unduh APK v{manifest.latestApp.versionName}
                </a>
                <a
                  className="btn"
                  href="/api/public/download/app/latest.apk"
                  download={manifest.latestApp.fileName}
                >
                  Tautan Stabil `latest.apk`
                </a>
              </div>
            </>
          ) : (
            <p className="muted" style={{ margin: 0 }}>
              Belum ada berkas APK yang dipublikasikan.
            </p>
          )}
        </section>

        {/* Panduan Interaktif 2 Jalur Pembaruan */}
        <section className="card stack">
          <div className="row between">
            <h2 style={{ margin: 0, fontSize: '1.15rem' }}>Alur Update Firmware ESP32</h2>
            <div className="auth-switch" style={{ minWidth: 210 }}>
              <button
                type="button"
                className={`auth-switch-btn ${guideMode === 'ap' ? 'active' : ''}`}
                onClick={() => setGuideMode('ap')}
              >
                HP Offline (AP)
              </button>
              <button
                type="button"
                className={`auth-switch-btn ${guideMode === 'sta' ? 'active' : ''}`}
                onClick={() => setGuideMode('sta')}
              >
                Cloud OTA (STA)
              </button>
            </div>
          </div>

          {guideMode === 'ap' ? (
            <div className="stack" style={{ gap: 10 }}>
              <div className="stat-chip stack" style={{ gap: 4 }}>
                <div className="row">
                  <Smartphone size={16} color="var(--primary)" />
                  <strong>Langkah 1: Simpan Kapsul ke Brankas Android</strong>
                </div>
                <span className="muted" style={{ fontSize: '0.84rem' }}>
                  Buka aplikasi Android saat ponsel terhubung ke internet, masuk menu Update
                  Firmware JWS, lalu unduh kapsul <code className="mono">.jwspkg</code> sesuai tipe
                  PCB controller Anda.
                </span>
              </div>
              <div className="stat-chip stack" style={{ gap: 4 }}>
                <div className="row">
                  <Wifi size={16} color="var(--success)" />
                  <strong>Langkah 2: Flash Offline via WiFi AP</strong>
                </div>
                <span className="muted" style={{ fontSize: '0.84rem' }}>
                  Hubungkan ponsel ke hotspot JWS (<code className="mono">11.11.11.11</code>) lalu
                  kirim kapsul. Panel LED langsung menampilkan persentase <code className="mono">0%–100%</code>{' '}
                  hingga pesan update berhasil.
                </span>
              </div>
            </div>
          ) : (
            <div className="stack" style={{ gap: 10 }}>
              <div className="stat-chip stack" style={{ gap: 4 }}>
                <div className="row">
                  <Cpu size={16} color="var(--info)" />
                  <strong>Mode STA Terhubung Router Masjid</strong>
                </div>
                <span className="muted" style={{ fontSize: '0.84rem' }}>
                  ESP32 otomatis mengecek endpoint <code className="mono">/api/firmware/check</code>{' '}
                  memakai verifikasi TLS Root CA &amp; bukti perangkat <code className="mono">X-JWS-Proof</code>.
                </span>
              </div>
              <div className="stat-chip stack" style={{ gap: 4 }}>
                <div className="row">
                  <ShieldCheck size={16} color="var(--success)" />
                  <strong>Verifikasi Kapsul JWSPKG02</strong>
                </div>
                <span className="muted" style={{ fontSize: '0.84rem' }}>
                  Kapsul didekripsi streaming ke partisi OTA dan divalidasi tanda tangan ECDSA P-256 +
                  SHA-256 sebelum ESP32 restart otomatis.
                </span>
              </div>
            </div>
          )}
        </section>
      </div>

      {/* Ringkasan & Filter Firmware Resmi per PCB */}
      <section className="card stack">
        <div className="row between">
          <div>
            <h2 style={{ margin: 0, fontSize: '1.2rem' }}>Katalog Rilis Firmware per Tipe PCB</h2>
            <p className="muted" style={{ margin: '4px 0 0', fontSize: '0.88rem' }}>
              Pilih target PCB untuk menyaring rilis yang kompatibel dengan papan kontrol Anda.
            </p>
          </div>
          <span className="pill pill-info">{firmwaresPublik.length} Rilis Tampil</span>
        </div>

        <RingkasanRilisPcb
          manifest={manifest}
          selected={fwFilterPcb}
          onSelect={setFwFilterPcb}
        />

        <FilterPcbTabs
          selected={fwFilterPcb}
          onSelect={setFwFilterPcb}
          firmwares={manifest.firmwares}
        />

        {firmwaresPublik.length === 0 ? (
          <div className="stat-chip muted">
            Belum ada firmware terbit untuk kategori ini.
          </div>
        ) : (
          <div className="grid-2">
            {firmwaresPublik.map((fw) => {
              const pcbKey = normalizePcbType(fw.pcbType);
              const meta = PCB_TARGET_META[pcbKey];
              const canDirectDownload =
                Boolean(token && user && (user.role === 'SUPER_ADMIN' || user.role === 'PROGRAMMER'));

              return (
                <div key={fw.id} className="stat-chip stack" style={{ gap: 8 }}>
                  <div className="row between">
                    <div className="row" style={{ gap: 8 }}>
                      <strong>
                        {fw.version} (Build {fw.versionCode})
                      </strong>
                      <BadgeTargetPcb pcbType={fw.pcbType} />
                    </div>
                    <span className="pill pill-success">{fw.channel}</span>
                  </div>
                  <p className="muted" style={{ margin: 0, fontSize: '0.85rem' }}>
                    {fw.changelog}
                  </p>
                  <div className="muted mono" style={{ fontSize: '0.75rem' }}>
                    {meta.label} &bull; {formatBytes(fw.sizeBytes)} &bull; Min Tier{' '}
                    {fw.minLicensedTier} &bull; {formatWaktuRilis(fw.publishedAt || fw.createdAt)}
                  </div>
                  <div className="row between" style={{ gap: 8 }}>
                    <span className="muted mono" style={{ fontSize: '0.72rem' }}>
                      SHA256: {fw.sha256.slice(0, 18)}...
                    </span>
                    {canDirectDownload ? (
                      <button
                        type="button"
                        className="btn btn-primary"
                        style={{ padding: '6px 12px', fontSize: '0.82rem' }}
                        onClick={async () => {
                          setDlError('');
                          try {
                            await portalApi.downloadLicensedFirmware(token!, fw.id, '', fw.fileName);
                          } catch (err) {
                            setDlError(err instanceof Error ? err.message : 'Gagal mengunduh kapsul');
                          }
                        }}
                      >
                        <Download size={14} /> Unduh .jwspkg
                      </button>
                    ) : (
                      <button
                        type="button"
                        className="btn"
                        style={{ padding: '6px 12px', fontSize: '0.82rem' }}
                        onClick={() => onNavigate(user ? 'portal' : 'login')}
                      >
                        {user ? 'Kirim lewat Portal / APK' : 'Masuk untuk Akses'}
                      </button>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}
