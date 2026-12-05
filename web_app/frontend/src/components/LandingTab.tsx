import { useEffect, useState } from 'react';
import {
  ArrowRight,
  Clock,
  Cloud,
  Cpu,
  Download,
  LogIn,
  RefreshCw,
  ShieldCheck,
  ShoppingBag,
  Smartphone,
  UserPlus,
  Volume2,
} from 'lucide-react';
import type { PortalRole } from '@jws/shared';
import { formatBytes, formatIdr, formatWaktuRilis, type PublicManifest } from '../api';
import { RingkasanRilisPcb } from './FilterPcbRilis';

interface Props {
  manifest: PublicManifest;
  isLoggedIn?: boolean;
  userRole?: PortalRole;
  onNavigate: (
    tab: 'downloads' | 'pricing' | 'sync' | 'portal',
    authTab?: 'login' | 'register',
  ) => void;
}

const PREVIEW_COLORS = [
  { label: 'Kuning', value: '#facc15' },
  { label: 'Hijau', value: '#22c55e' },
  { label: 'Merah', value: '#ef4444' },
  { label: 'Cyan', value: '#22d3ee' },
  { label: 'Putih', value: '#f8fafc' },
];

export function LandingTab({ manifest, isLoggedIn = false, userRole, onNavigate }: Props) {
  const [now, setNow] = useState<Date>(() => new Date());
  const [demoText, setDemoText] = useState(
    'SELAMAT DATANG DI MASJID JWS AL-JANNAH — LURUSKAN DAN RAPATKAN SHAF',
  );
  const [ledColor, setLedColor] = useState('#facc15');

  useEffect(() => {
    const id = window.setInterval(() => setNow(new Date()), 1000);
    return () => window.clearInterval(id);
  }, []);

  const clockStr = now.toLocaleTimeString('id-ID', {
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hour12: false,
  });

  const dateStr = now.toLocaleDateString('id-ID', {
    weekday: 'long',
    day: 'numeric',
    month: 'short',
    year: 'numeric',
  });

  return (
    <div className="stack">
      {/* Bagian Hero Utama */}
      <section className="hero">
        <div>
          <span className="pill pill-warn">ESP32 HUB75 • Flutter Android • Cloud OTA</span>
          <h1 className="hero-title">
            JWS Al-JANNAH — Jam Jadwal Sholat Digital Modern &amp; Terintegrasi
          </h1>
          <p className="muted" style={{ fontSize: '1.02rem', lineHeight: 1.6 }}>
            Solusi papan informasi masjid presisi tinggi berbasis ESP32 HUB75 RGB dengan kontrol
            penuh dari aplikasi Android, audio murottal &amp; adzan otomatis, serta portal OTA
            terpusat yang otomatis menyinkronkan firmware dan aplikasi.
          </p>

          <div className="row" style={{ marginTop: 18 }}>
            {manifest.latestApp && (
              <a
                className="btn btn-primary"
                href={`/api/public/download/app/${manifest.latestApp.id}`}
                download={manifest.latestApp.fileName}
              >
                <Download size={18} /> Unduh APK v{manifest.latestApp.versionName} (
                {formatBytes(manifest.latestApp.sizeBytes)})
              </a>
            )}
            <button
              type="button"
              className={`btn ${manifest.latestApp ? '' : 'btn-primary'}`}
              onClick={() => onNavigate('portal', 'login')}
            >
              <LogIn size={18} />{' '}
              {!isLoggedIn
                ? 'Masuk / Daftar Portal'
                : userRole === 'SUPER_ADMIN'
                  ? 'Buka Admin Studio'
                  : 'Buka Portal Akun'}
            </button>
            <button type="button" className="btn" onClick={() => onNavigate('pricing')}>
              <ShoppingBag size={18} /> Hitung Harga &amp; Pesan
            </button>
            <button type="button" className="btn" onClick={() => onNavigate('downloads')}>
              <Download size={18} /> Update &amp; Firmware OTA
            </button>
          </div>

          <div className="hero-stats">
            <div className="stat-chip">
              <strong>Kemenag RI</strong>
              <span>Hisab + Hijriah + Jawa</span>
            </div>
            <div className="stat-chip">
              <strong>20 Track MP3</strong>
              <span>Qori, Tarkhim, Adzan</span>
            </div>
            <div className="stat-chip">
              <strong>6 Slot Teks</strong>
              <span>Warna RGB565 Kustom</span>
            </div>
            <div className="stat-chip">
              <strong>Cloud OTA</strong>
              <span>Sync ESP32 &amp; Android</span>
            </div>
          </div>
        </div>

        {/* Pratinjau Simulasi Panel LED Interaktif */}
        <div className="led-bezel">
          <div className="row between" style={{ marginBottom: 10, fontSize: '0.78rem' }}>
            <span style={{ color: '#fdba21', fontWeight: 700 }}>
              LIVE PREVIEW PANEL P5 RGB • JWS Al-JANNAH
            </span>
            <span style={{ color: '#94a3b8' }}>128×32 px</span>
          </div>

          <div className="led-matrix-grid">
            <div className="row between" style={{ flexWrap: 'wrap', gap: 8 }}>
              <div className="led-clock">{clockStr}</div>
              <div style={{ textAlign: 'right', minWidth: 0, overflowWrap: 'anywhere' }}>
                <div style={{ color: '#38bdf8', fontWeight: 700, fontSize: '0.85rem' }}>
                  {dateStr}
                </div>
                <div style={{ color: '#a3e635', fontSize: '0.78rem', fontWeight: 600 }}>
                  WiFi AP: MSJ AL-JANNAH_JWS-A4CF12-89B0
                </div>
              </div>
            </div>

            <div className="led-prayers">
              {[
                ['SUBUH', '04:28'],
                ['DZUHUR', '11:51'],
                ['ASHAR', '15:14'],
                ['MAGHRIB', '17:56'],
                ['ISYA', '19:08'],
              ].map(([name, time]) => (
                <div key={name} className="led-prayer-cell">
                  <span>{name}</span>
                  <strong>{time}</strong>
                </div>
              ))}
            </div>

            <div className="led-marquee-wrap">
              <div
                className="led-marquee-text"
                style={{
                  color: ledColor,
                  textShadow: `0 0 10px ${ledColor}88`,
                }}
              >
                {demoText || 'JWS AL-JANNAH SMART CONTROLLER'}
              </div>
            </div>
          </div>

          <div className="row" style={{ marginTop: 12 }}>
            <input
              className="input"
              style={{
                flex: 1,
                background: '#0f172a',
                borderColor: '#334155',
                color: '#f8fafc',
                fontSize: '0.85rem',
                padding: '7px 10px',
              }}
              value={demoText}
              onChange={(e) => setDemoText(e.target.value)}
              placeholder="Coba ketik teks berjalan di panel..."
            />
            <div className="row" style={{ gap: 6 }}>
              {PREVIEW_COLORS.map((c) => (
                <button
                  key={c.value}
                  type="button"
                  title={c.label}
                  onClick={() => setLedColor(c.value)}
                  style={{
                    width: 22,
                    height: 22,
                    borderRadius: 999,
                    background: c.value,
                    border: ledColor === c.value ? '2px solid #fdba21' : '1px solid #475569',
                    cursor: 'pointer',
                  }}
                />
              ))}
            </div>
          </div>
        </div>
      </section>

      {/* Kartu Keunggulan Fitur */}
      <section className="stack">
        <div className="row between">
          <div>
            <h2 style={{ margin: 0 }}>Keunggulan Ekosistem JWS Al-JANNAH</h2>
            <p className="muted" style={{ margin: '4px 0 0' }}>
              Dirancang khusus untuk kemudahan takmir masjid dan kestabilan perangkat 24/7.
            </p>
          </div>
        </div>

        <div className="grid-4">
          <div className="card stack">
            <Clock size={26} color="var(--warning)" />
            <h3 style={{ margin: 0 }}>Hisab &amp; Iqomah Akurat</h3>
            <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
              Kalkulasi jadwal sholat standar Kemenag RI, tanggal Hijriah &amp; Pasaran Jawa,
              koreksi menit per waktu, serta countdown iqomah otomatis.
            </p>
          </div>

          <div className="card stack">
            <Smartphone size={26} color="var(--warning)" />
            <h3 style={{ margin: 0 }}>Kontrol Android Lokal-First</h3>
            <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
              Berjalan penuh tanpa internet lewat WiFi AP controller, lengkap dengan kompas Kiblat,
              simulasi running text, dan manajemen akun RBAC.
            </p>
          </div>

          <div className="card stack">
            <Volume2 size={26} color="var(--warning)" />
            <h3 style={{ margin: 0 }}>Audio &amp; Relay Amplifier</h3>
            <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
              Terintegrasi DFPlayer Mini 20 track (Qori, Tarkhim, Adzan, Iqomah), alarm harian,
              dan kontrol relay toa masjid otomatis.
            </p>
          </div>

          <div className="card stack">
            <RefreshCw size={26} color="var(--warning)" />
            <h3 style={{ margin: 0 }}>Auto-Sync &amp; Cloud OTA</h3>
            <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
              Firmware ESP32 dan aplikasi Android selalu terverifikasi kompatibilitasnya via SHA-256
              dari server Proxmox + Cloudflare.
            </p>
          </div>
        </div>
      </section>

      {/* Alur Sinkronisasi Ekosistem */}
      <section className="card stack">
        <div className="row between">
          <div>
            <h2 style={{ margin: 0 }}>Alur Kerja Terpadu: Embedded • Android • Web Portal</h2>
            <p className="muted" style={{ margin: '4px 0 0' }}>
              Pembaruan mudah baik saat perangkat terhubung ke router masjid maupun mode offline AP.
            </p>
          </div>
          <button type="button" className="btn" onClick={() => onNavigate('sync')}>
            Lihat Detail Protokol <ArrowRight size={16} />
          </button>
        </div>

        <div className="grid-3">
          <div className="stat-chip">
            <div className="row" style={{ marginBottom: 6 }}>
              <Cpu size={18} color="var(--info)" />
              <strong>1. Controller ESP32</strong>
            </div>
            <span>
              Mendukung 4 layout PCB (A–D), panel P10/P5 hingga chain 16 panel, serta endpoint OTA
              lokal &amp; HTTPS Cloud OTA.
            </span>
          </div>

          <div className="stat-chip">
            <div className="row" style={{ marginBottom: 6 }}>
              <Smartphone size={18} color="var(--success)" />
              <strong>2. Aplikasi Flutter Android</strong>
            </div>
            <span>
              Unduh kapsul terenkripsi dari portal saat online ke brankas aplikasi, lalu flash ke
              JWS secara offline lewat WiFi AP{' '}
              <code className="mono">&lt;Masjid&gt;_JWS-XXXXXX-XXXX</code>.
            </span>
          </div>

          <div className="stat-chip">
            <div className="row" style={{ marginBottom: 6 }}>
              <Cloud size={18} color="var(--warning)" />
              <strong>3. Server Proxmox + Cloudflare</strong>
            </div>
            <span>
              Berjalan native via PM2 di balik Nginx UI dan Cloudflare, diotomatisasi penuh oleh
              GitHub Actions CI/CD.
            </span>
          </div>
        </div>
      </section>

      {/* Pratinjau Paket Populer */}
      <section className="stack">
        <div className="row between">
          <div>
            <h2 style={{ margin: 0 }}>Pilihan Paket &amp; Modul JWS Al-JANNAH</h2>
            <p className="muted" style={{ margin: '4px 0 0' }}>
              Pilih paket siap pasang atau rakit sesuai ukuran dinding masjid dan modul audio.
            </p>
          </div>
          <button type="button" className="btn btn-primary" onClick={() => onNavigate('pricing')}>
            Buka Kalkulator Harga <ArrowRight size={16} />
          </button>
        </div>

        <div className="grid-3">
          {manifest.catalog.packages.map((pkg) => (
            <div
              key={pkg.id}
              className="card stack"
              style={{
                borderColor: pkg.popular ? 'var(--primary)' : 'var(--border)',
                borderWidth: pkg.popular ? 2 : 1,
              }}
            >
              <div className="row between">
                <strong>{pkg.name}</strong>
                {pkg.popular && <span className="pill pill-warn">Terlaris</span>}
              </div>
              <div className="muted" style={{ fontSize: '0.84rem' }}>
                {pkg.panelSpec}
              </div>
              <div style={{ fontSize: '1.45rem', fontWeight: 900 }}>
                {formatIdr(pkg.basePriceIdr)}
              </div>
              <p className="muted" style={{ margin: 0, fontSize: '0.88rem' }}>
                {pkg.description}
              </p>
              <button
                type="button"
                className={`btn ${pkg.popular ? 'btn-primary' : ''}`}
                onClick={() => onNavigate('pricing')}
              >
                Kustomisasi Paket
              </button>
            </div>
          ))}
        </div>
      </section>

      {/* Spanduk Ringkas OTA & Rilis */}
      <section className="card row between">
        <div className="row">
          <ShieldCheck size={28} color="var(--success)" />
          <div>
            <strong>Pusat Update Firmware &amp; Aplikasi Resmi JWS Al-JANNAH</strong>
            <div className="muted" style={{ fontSize: '0.86rem' }}>
              Firmware terbaru:{' '}
              <strong>{manifest.latestFirmware?.version || 'Siap terbit'}</strong>
              {manifest.latestFirmware
                ? ` (${formatWaktuRilis(manifest.latestFirmware.publishedAt || manifest.latestFirmware.createdAt)})`
                : ''}{' '}
              • Aplikasi Android:{' '}
              <strong>
                {manifest.latestApp ? `v${manifest.latestApp.versionName}` : 'Siap terbit'}
              </strong>
              {manifest.latestApp ? ` (${formatWaktuRilis(manifest.latestApp.createdAt)})` : ''} •
              Protokol v{manifest.protocolVersion}
            </div>
          </div>
        </div>
        <div className="row">
          {manifest.latestApp && (
            <a
              className="btn btn-primary"
              href={`/api/public/download/app/${manifest.latestApp.id}`}
              download={manifest.latestApp.fileName}
            >
              <Download size={16} /> Unduh APK v{manifest.latestApp.versionName}
            </a>
          )}
          <button
            type="button"
            className={`btn ${manifest.latestApp ? '' : 'btn-primary'}`}
            onClick={() => onNavigate('portal', isLoggedIn ? 'login' : 'register')}
          >
            <UserPlus size={16} />{' '}
            {!isLoggedIn
              ? 'Daftar Akun Portal'
              : userRole === 'SUPER_ADMIN'
                ? 'Buka Admin Studio'
                : 'Buka Portal Akun'}
          </button>
          <button type="button" className="btn" onClick={() => onNavigate('downloads')}>
            <Download size={16} /> Halaman Download &amp; OTA
          </button>
        </div>
      </section>
      <section className="card stack">
        <strong>Versi Firmware Terbit per Tipe PCB</strong>
        <RingkasanRilisPcb
          manifest={manifest}
          onSelect={() => onNavigate('downloads')}
        />
      </section>
    </div>
  );
}
