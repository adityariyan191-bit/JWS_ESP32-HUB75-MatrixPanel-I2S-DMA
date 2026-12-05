import { Cpu, RefreshCw, ShieldCheck, Smartphone, Wifi } from 'lucide-react';
import { formatWaktuRilis, type PublicManifest } from '../api';
import { RingkasanRilisPcb } from './FilterPcbRilis';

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
            <h2 style={{ margin: 0 }}>Sinkronisasi Single-Mode AP/STA, Lisensi &amp; OTA</h2>
            <p className="muted" style={{ margin: '4px 0 0' }}>
              Kontrak protokol v{protocolVersion} menyatukan controller ESP32 (Boot AP -&gt; Config WiFi -&gt; Restart STA),
              Android Flutter, dan Portal Web berlisensi HMAC-SHA256.
            </p>
          </div>
          <span className={`pill ${compatibility.compatible ? 'pill-success' : 'pill-danger'}`}>
            {compatibility.compatible ? 'Kompatibel' : 'Perlu Penyesuaian'}
          </span>
        </div>
        <p style={{ marginTop: 10, marginBottom: 0 }}>{compatibility.reason}</p>
      </div>

      <div className="grid-2">
        <div className="card stack">
          <div className="row">
            <Wifi size={20} />
            <strong>1. Awal Nyala Mode AP Lokal</strong>
          </div>
          <p className="muted" style={{ fontSize: '0.88rem', margin: 0 }}>
            Saat awal menyala tanpa kredensial router, ESP32 membuka hotspot{' '}
            <code className="mono">&lt;Nama Masjid&gt;_JWS-XXXXXX-XXXX</code> (warisan:{' '}
            <code className="mono">AL_JANNAH_JWS</code>, <code className="mono">11.11.11.11</code>)
            tanpa <code className="mono">WIFI_AP_STA</code> agar RAM stabil. Simpan WiFi lewat{' '}
            <code className="mono">POST /api/wifi</code> lalu restart untuk berpindah ke Mode STA.
          </p>
          <pre className="code-box mono">{`GET  http://11.11.11.11/api/scan
POST http://11.11.11.11/api/wifi
POST http://11.11.11.11/api/wifi/mode
POST http://11.11.11.11/api/activate`}</pre>
        </div>

        <div className="card stack">
          <div className="row">
            <Cpu size={20} />
            <strong>2. Mode STA Online (Sesudah Konfigurasi &amp; Restart)</strong>
          </div>
          <p className="muted" style={{ fontSize: '0.88rem', margin: 0 }}>
            Setelah SSID &amp; sandi router disimpan dan ESP32 di-restart, perangkat otomatis masuk
            Mode STA, cek aktivasi Zero-Touch, menarik antrean config LittleFS, dan mengecek OTA. Bila
            sandi baru gagal &gt;45 detik atau tombol BOOT ditahan 3 detik, perangkat kembali ke Mode AP.
          </p>
          <pre className="code-box mono">{`GET  ${baseUrl}/api/device/status?id=JWS-...
POST ${baseUrl}/api/public/device/sync
GET  ${baseUrl}/api/firmware/check?device_id=...&pcb=1..4`}</pre>
          <div style={{ fontSize: '0.86rem' }}>
            Versi terbit portal: <strong>{latestFirmware?.version || 'Belum ada'}</strong>
            {latestFirmware && (
              <span className="muted">
                {' '}
                • Rilis {formatWaktuRilis(latestFirmware.publishedAt || latestFirmware.createdAt)}
              </span>
            )}
          </div>
          <RingkasanRilisPcb manifest={manifest} />
        </div>

        <div className="card stack">
          <div className="row">
            <Smartphone size={20} />
            <strong>3. Aplikasi Android &amp; Aktivasi HMAC</strong>
          </div>
          <p className="muted" style={{ fontSize: '0.88rem', margin: 0 }}>
            Aplikasi Android mengunduh kapsul firmware terenkripsi (AES-256-CTR + HMAC) saat online
            ke brankas privat aplikasi dan mengaktifkan perangkat offline dengan kode
            `XXXX-XXXX-XXXX-XXXX`.
          </p>
          <div style={{ fontSize: '0.86rem' }}>
            Versi APK portal: <strong>{latestApp?.versionName || 'Belum diunggah'}</strong>
            {latestApp && (
              <span className="muted"> • Rilis {formatWaktuRilis(latestApp.createdAt)}</span>
            )}
          </div>
        </div>

        <div className="card stack">
          <div className="row">
            <ShieldCheck size={20} color="var(--success)" />
            <strong>4. Workflow Rilis RBAC 3 Role</strong>
          </div>
          <p className="muted" style={{ fontSize: '0.88rem', margin: 0 }}>
            Programmer mengunggah `.bin` berstatus <code className="mono">DRAFT</code>. Hanya Super Admin
            yang dapat menyetujui menjadi <code className="mono">PUBLISHED</code> agar tersedia untuk
            Customer berlisensi aktif.
          </p>
          <div className="row" style={{ fontSize: '0.85rem', color: 'var(--success)' }}>
            <RefreshCw size={15} />
            <span>Sinkronisasi dua arah + NVS &amp; LittleFS /jws_config.json</span>
          </div>
        </div>
      </div>
    </div>
  );
}
