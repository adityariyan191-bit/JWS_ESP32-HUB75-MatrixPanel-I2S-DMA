import { Cpu, RefreshCw, Smartphone, Wifi } from 'lucide-react';
import type { PublicManifest } from '../api';

interface Props {
  manifest: PublicManifest;
}

export function SyncTab({ manifest }: Props) {
  const { compatibility, latestFirmware, latestApp, protocolVersion, baseUrl } = manifest;

  return (
    <div className="stack">
      <div className="card">
        <div className="row between">
          <div>
            <h2 style={{ margin: 0 }}>Sinkronisasi Embedded ESP32 &amp; Aplikasi Android</h2>
            <p className="muted" style={{ margin: '4px 0 0' }}>
              Kontrak protokol tunggal v{protocolVersion} menjamin firmware, aplikasi Flutter, dan web portal tetap serasi.
            </p>
          </div>
          <span className={`pill ${compatibility.compatible ? 'pill-success' : 'pill-danger'}`}>
            {compatibility.compatible ? 'Kompatibel' : 'Perlu Penyesuaian'}
          </span>
        </div>
        <p style={{ marginTop: 10, marginBottom: 0 }}>{compatibility.reason}</p>
      </div>

      <div className="grid-3">
        <div className="card">
          <div className="row">
            <Cpu size={20} />
            <strong>1. Firmware ESP32 (STA + AP)</strong>
          </div>
          <p className="muted" style={{ fontSize: '0.88rem' }}>
            Saat mode jembatan (STA) terhubung internet, ESP32 mengecek endpoint ringan di bawah secara otomatis atau lewat tombol Cloud OTA.
          </p>
          <pre className="code-box mono">{`GET ${baseUrl}/api/public/firmware/latest
POST ${baseUrl}/api/public/device/sync`}</pre>
          <div style={{ marginTop: 8, fontSize: '0.86rem' }}>
            Versi aktif portal: <strong>{latestFirmware?.version || 'Belum diunggah'}</strong>
          </div>
        </div>

        <div className="card">
          <div className="row">
            <Smartphone size={20} />
            <strong>2. Aplikasi Android Flutter</strong>
          </div>
          <p className="muted" style={{ fontSize: '0.88rem' }}>
            Saat ponsel online, aplikasi mengunduh APK terbaru atau cache file <code className="mono">.bin</code> beserta SHA-256 dari portal.
          </p>
          <pre className="code-box mono">{`GET ${baseUrl}/api/public/manifest
GET ${baseUrl}/api/public/download/app/latest.apk`}</pre>
          <div style={{ marginTop: 8, fontSize: '0.86rem' }}>
            Versi APK portal: <strong>{latestApp?.versionName || 'Belum diunggah'}</strong>
          </div>
        </div>

        <div className="card">
          <div className="row">
            <Wifi size={20} />
            <strong>3. Push Offline via AP Lokal</strong>
          </div>
          <p className="muted" style={{ fontSize: '0.88rem' }}>
            Jika ESP32 tidak tersambung internet, aplikasi Android menyambung ke WiFi <code className="mono">AL_BAROKAH_JWS</code> lalu flash <code className="mono">.bin</code> &amp; backup konfigurasi.
          </p>
          <pre className="code-box mono">{`POST http://11.11.11.11/api/ota
POST http://11.11.11.11/api/settings
POST http://11.11.11.11/api/audio`}</pre>
          <div className="row" style={{ marginTop: 8, fontSize: '0.85rem', color: 'var(--success)' }}>
            <RefreshCw size={15} />
            <span>Sinkron dua arah otomatis</span>
          </div>
        </div>
      </div>
    </div>
  );
}
