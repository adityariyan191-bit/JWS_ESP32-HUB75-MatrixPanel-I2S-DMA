import { Cpu, Download, KeyRound, ShieldCheck, Sliders, Smartphone } from 'lucide-react';
import { formatBytes, formatWaktuRilis, type PublicManifest } from '../api';
import type { PageId } from '../router';

interface AuthShowcasePanelProps {
  variant: 'login' | 'register';
  manifest: PublicManifest;
  onNavigate: (page: PageId) => void;
}

/** Panel visual kiri pada halaman Login & Daftar agar informasi ekosistem selalu konsisten. */
export function AuthShowcasePanel({ variant, manifest, onNavigate }: AuthShowcasePanelProps) {
  const isRegister = variant === 'register';

  return (
    <aside className="auth-showcase" aria-label="Ringkasan Ekosistem JWS Al-JANNAH">
      <div className="stack" style={{ gap: 20 }}>
        <div className="row between">
          <div className="row" style={{ gap: 10 }}>
            <div className="brand-badge">
              <Cpu size={20} />
            </div>
            <div>
              <div style={{ fontWeight: 800, fontSize: '1.02rem', color: '#f8fafc' }}>
                JWS Al-JANNAH Cloud
              </div>
              <div style={{ fontSize: '0.78rem', color: '#94a3b8' }}>
                {manifest.domain.domain || 'jws.aljannah.my.id'}
              </div>
            </div>
          </div>
          <span className="auth-badge-dark">Protokol v{manifest.protocolVersion}</span>
        </div>

        <div className="stack" style={{ gap: 8 }}>
          <h1 className="auth-showcase-title">
            {isRegister
              ? 'Daftarkan Akun Takmir & Kelola JWS Jarak Jauh'
              : 'Satu Portal untuk Lisensi, Konfigurasi & OTA Resmi'}
          </h1>
          <p className="auth-showcase-sub">
            {isRegister
              ? 'Buat akun Customer dalam hitungan detik untuk mengaktifkan Device_ID ECDSA, antrekan jadwal sholat jarak jauh saat Mode STA, dan akses rilis resmi.'
              : 'Masuk untuk mengatur perangkat ESP32 berlisensi, menerbitkan pembaruan firmware terenkripsi .jwspkg, serta menyinkronkan jadwal seluruh masjid.'}
          </p>
        </div>

        <div className="auth-feature-list">
          <div className="auth-feature-item">
            <div className="auth-feature-icon">
              <KeyRound size={17} />
            </div>
            <div>
              <strong>Lisensi Asimetris ECDSA P-256 (JWS2)</strong>
              <span>Kode aktivasi terikat dimensi panel fisik &amp; sinkron otomatis via STA.</span>
            </div>
          </div>
          <div className="auth-feature-item">
            <div className="auth-feature-icon">
              <Sliders size={17} />
            </div>
            <div>
              <strong>Remote Config &amp; Impor `jws_config.json`</strong>
              <span>Atur jadwal Jum&apos;at, volume audio per modul, kecerahan &amp; GPIO jarak jauh.</span>
            </div>
          </div>
          <div className="auth-feature-item">
            <div className="auth-feature-icon">
              <ShieldCheck size={17} />
            </div>
            <div>
              <strong>Kapsul OTA Terenkripsi AES-256-CTR</strong>
              <span>Setiap biner ESP32 dan APK Android diverifikasi SHA-256 sebelum dipasang.</span>
            </div>
          </div>
        </div>
      </div>

      {/* Kartu Ringkasan Rilis & APK Resmi */}
      <div className="auth-download-dock">
        <div className="row between" style={{ gap: 8 }}>
          <div className="row" style={{ gap: 8 }}>
            <Smartphone size={18} color="#fdba21" />
            <strong style={{ color: '#f8fafc', fontSize: '0.94rem' }}>
              Rilis Aplikasi &amp; Firmware Resmi
            </strong>
          </div>
          <span className="auth-version-pill">
            {manifest.latestApp ? `APK v${manifest.latestApp.versionName}` : 'Portal Aktif'}
          </span>
        </div>

        <div className="auth-release-mini-grid">
          <div>
            <span>Firmware Publik</span>
            <strong style={{ color: '#fdba21' }}>
              {manifest.latestFirmware?.version || '-'}
            </strong>
          </div>
          <div>
            <span>APK Android</span>
            <strong style={{ color: '#4ade80' }}>
              {manifest.latestApp ? `v${manifest.latestApp.versionName}` : '-'}
            </strong>
          </div>
          <div>
            <span>Diperbarui</span>
            <strong>
              {manifest.latestApp
                ? formatWaktuRilis(manifest.latestApp.createdAt)
                : formatWaktuRilis(manifest.latestFirmware?.publishedAt)}
            </strong>
          </div>
        </div>

        <div className="row" style={{ gap: 8 }}>
          {manifest.latestApp && (
            <a
              className="btn btn-primary"
              href={`/api/public/download/app/${manifest.latestApp.id}`}
              download={manifest.latestApp.fileName}
            >
              <Download size={15} /> Unduh APK ({formatBytes(manifest.latestApp.sizeBytes)})
            </a>
          )}
          <button
            type="button"
            className="btn auth-btn-ghost"
            onClick={() => onNavigate('ota')}
          >
            Semua Rilis OTA
          </button>
        </div>
      </div>
    </aside>
  );
}
