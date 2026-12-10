import { useState } from 'react';
import {
  ArrowRight,
  Clock,
  Cloud,
  Download,
  LogIn,
  RefreshCw,
  ShieldCheck,
  ShoppingBag,
  Smartphone,
  Sparkles,
  UserPlus,
  Volume2,
} from 'lucide-react';
import type { PortalRole } from '@jws/shared';
import { formatBytes, formatIdr, formatWaktuRilis, type PublicManifest } from '../api';
import { RingkasanRilisPcb } from '../components/FilterPcbRilis';
import { LedSimulatorBezel } from '../components/LedSimulatorBezel';
import type { PageId } from '../router';

interface LandingPageProps {
  manifest: PublicManifest;
  isLoggedIn?: boolean;
  userRole?: PortalRole;
  onNavigate: (page: PageId) => void;
}

const ECOSYSTEM_STEPS = [
  {
    id: 'esp32',
    step: '01',
    title: 'Controller ESP32 HUB75',
    badge: 'Single-Mode AP / STA',
    summary:
      'Awal menyala membuka Mode AP lokal 11.11.11.11 agar stabil, lalu otomatis berpindah ke Mode STA sinkron Cloud & NTP setelah kredensial router disimpan.',
    points: [
      '4 tata letak PCB standar (A–D) + pemetaan pinout GPIO kustom 5',
      'Panel adaptif P10 / P5 / P4 / P2 dari 1×1 hingga 6×6 modul',
      'Audio DFPlayer 99 track, Equalizer 0–5, Soft-Start & volume per modul',
    ],
    ctaLabel: 'Lihat Alur Protokol',
    ctaTarget: 'sync' as PageId,
  },
  {
    id: 'android',
    step: '02',
    title: 'Aplikasi Flutter Android',
    badge: 'Lokal-First + Brankas OTA',
    summary:
      'Mengatur seluruh jadwal sholat, warna RGB565, kecerahan, volume tiap modul, hingga mengunduh kapsul terenkripsi saat online untuk di-flash tanpa internet.',
    points: [
      'Konektivitas cepat TCP:137 real-time & HTTP Port 80 lokal',
      'Hisab Kemenag RI, Hijriah & Pasaran Jawa serta kompas arah Kiblat',
      'RBAC 3 peran (Admin, Manager, Operator) & progres OTA langsung di panel LED',
    ],
    ctaLabel: 'Unduh APK Terbaru',
    ctaTarget: 'ota' as PageId,
  },
  {
    id: 'cloud',
    step: '03',
    title: 'Portal Web & Cloud OTA',
    badge: 'ECDSA P-256 + AES-256-CTR',
    summary:
      'Menerbitkan kode lisensi JWS2 terikat panel, mengirim pembaruan pendingConfig dari jarak jauh ke perangkat Mode STA, dan verifikasi SHA-256 otomatis.',
    points: [
      'Halaman Masuk, Daftar, OTA, Pricing, & Workspace terstruktur',
      'Kapsul firmware terenkripsi per target PCB (ALL, A, B, C, D)',
      'Dikelola dengan PM2 native di balik Nginx UI dan Cloudflare',
    ],
    ctaLabel: 'Masuk ke Portal',
    ctaTarget: 'portal' as PageId,
  },
];

export function LandingPage({
  manifest,
  isLoggedIn = false,
  userRole,
  onNavigate,
}: LandingPageProps) {
  const [activeEcoStep, setActiveEcoStep] = useState<string>('esp32');
  const activeStepData =
    ECOSYSTEM_STEPS.find((item) => item.id === activeEcoStep) || ECOSYSTEM_STEPS[0];

  const workspaceTarget: PageId = userRole === 'SUPER_ADMIN' ? 'admin' : 'portal';

  return (
    <div className="stack page-enter">
      {/* Bagian Hero Utama Modern & Simulator Panel Interaktif */}
      <section className="hero card">
        <div className="stack" style={{ gap: 16 }}>
          <div className="row" style={{ gap: 8 }}>
            <span className="pill pill-warn">
              <Sparkles size={13} /> ESP32 HUB75 &bull; Android &bull; Cloud OTA
            </span>
            {manifest.latestFirmware && (
              <button
                type="button"
                className="pill pill-success pill-btn"
                onClick={() => onNavigate('ota')}
              >
                Firmware {manifest.latestFirmware.version} Siap
              </button>
            )}
          </div>

          <h1 className="hero-title">
            JWS Al-JANNAH — Jam Jadwal Sholat Digital Modern &amp; Terintegrasi
          </h1>

          <p className="muted" style={{ fontSize: '1.02rem', lineHeight: 1.65, margin: 0 }}>
            Kendali penuh papan informasi masjid berbasis ESP32 HUB75 RGB, audio DFPlayer 99 track
            dengan Equalizer real-time &amp; volume per modul, serta pembaruan OTA terenkripsi yang
            terintegrasi dalam satu portal modern.
          </p>

          <div className="row" style={{ marginTop: 4 }}>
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
            {isLoggedIn ? (
              <button
                type="button"
                className={`btn ${manifest.latestApp ? '' : 'btn-primary'}`}
                onClick={() => onNavigate(workspaceTarget)}
              >
                <LogIn size={18} />{' '}
                {userRole === 'SUPER_ADMIN' ? 'Buka Admin Studio' : 'Buka Portal Saya'}
              </button>
            ) : (
              <>
                <button
                  type="button"
                  className={`btn ${manifest.latestApp ? '' : 'btn-primary'}`}
                  onClick={() => onNavigate('login')}
                >
                  <LogIn size={18} /> Masuk Portal
                </button>
                <button
                  type="button"
                  className="btn"
                  onClick={() => onNavigate('register')}
                >
                  <UserPlus size={18} /> Daftar Akun
                </button>
              </>
            )}
            <button type="button" className="btn" onClick={() => onNavigate('pricing')}>
              <ShoppingBag size={18} /> Kalkulator Harga
            </button>
          </div>

          <div className="hero-stats">
            <div className="stat-chip">
              <strong>Kemenag RI</strong>
              <span>Hisab + Hijriah + Jawa</span>
            </div>
            <div className="stat-chip">
              <strong>99 Track + EQ</strong>
              <span>Volume per Modul Audio</span>
            </div>
            <div className="stat-chip">
              <strong>ECDSA + AES</strong>
              <span>Lisensi &amp; Kapsul OTA</span>
            </div>
          </div>
        </div>

        {/* Simulator Panel LED P5 RGB Interaktif terisolasi */}
        <LedSimulatorBezel />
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
          <div className="card card-interactive stack">
            <div className="feature-icon-pill">
              <Clock size={22} />
            </div>
            <h3 style={{ margin: 0 }}>Hisab &amp; Iqomah Akurat</h3>
            <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
              Kalkulasi jadwal sholat standar Kemenag RI, tanggal Hijriah &amp; Pasaran Jawa,
              koreksi menit per waktu, serta durasi tampilan adzan &amp; countdown iqomah.
            </p>
          </div>

          <div className="card card-interactive stack">
            <div className="feature-icon-pill">
              <Smartphone size={22} />
            </div>
            <h3 style={{ margin: 0 }}>Kontrol Android Lokal-First</h3>
            <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
              Berjalan penuh tanpa internet lewat WiFi AP controller, lengkap dengan kompas Kiblat,
              simulasi running text, serta progres OTA langsung di panel LED.
            </p>
          </div>

          <div className="card card-interactive stack">
            <div className="feature-icon-pill">
              <Volume2 size={22} />
            </div>
            <h3 style={{ margin: 0 }}>Audio Pro, EQ &amp; Soft-Start</h3>
            <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
              Atur volume terpisah Qori Jum&apos;at, Sahur, Imsak, 5 waktu, alarm dinamis &amp; mode
              malam plus Equalizer real-time DFPlayer 99 track.
            </p>
          </div>

          <div className="card card-interactive stack">
            <div className="feature-icon-pill">
              <RefreshCw size={22} />
            </div>
            <h3 style={{ margin: 0 }}>Auto-Sync &amp; Cloud OTA</h3>
            <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
              Firmware terenkripsi AES-256-CTR + ECDSA per PCB dan aplikasi Android terverifikasi
              SHA-256 otomatis sinkron dari Portal Web.
            </p>
          </div>
        </div>
      </section>

      {/* Eksplorasi Ekosistem Terpadu Interaktif */}
      <section className="card stack">
        <div className="row between">
          <div>
            <h2 style={{ margin: 0 }}>Alur Terpadu: Embedded &bull; Android &bull; Web Portal</h2>
            <p className="muted" style={{ margin: '4px 0 0' }}>
              Pilih tiap komponen untuk melihat peran, kemampuan, dan akses halamannya.
            </p>
          </div>
          <button type="button" className="btn" onClick={() => onNavigate('sync')}>
            Lihat Detail Protokol <ArrowRight size={16} />
          </button>
        </div>

        <div className="eco-stepper" role="tablist" aria-label="Tahapan Ekosistem JWS">
          {ECOSYSTEM_STEPS.map((item) => (
            <button
              key={item.id}
              type="button"
              role="tab"
              aria-selected={activeEcoStep === item.id}
              className={`eco-step-tab ${activeEcoStep === item.id ? 'active' : ''}`}
              onClick={() => setActiveEcoStep(item.id)}
            >
              <span className="eco-step-num">{item.step}</span>
              <span className="eco-step-title">{item.title}</span>
            </button>
          ))}
        </div>

        <div className="eco-detail-panel">
          <div className="stack" style={{ gap: 8 }}>
            <div className="row between">
              <strong style={{ fontSize: '1.08rem' }}>{activeStepData.title}</strong>
              <span className="pill pill-info">{activeStepData.badge}</span>
            </div>
            <p className="muted" style={{ margin: 0 }}>
              {activeStepData.summary}
            </p>
            <ul className="eco-point-list">
              {activeStepData.points.map((pt) => (
                <li key={pt}>{pt}</li>
              ))}
            </ul>
          </div>
          <div className="row" style={{ alignItems: 'flex-end' }}>
            <button
              type="button"
              className="btn btn-primary"
              onClick={() => onNavigate(activeStepData.ctaTarget)}
            >
              {activeStepData.ctaLabel} <ArrowRight size={16} />
            </button>
          </div>
        </div>
      </section>

      {/* Pratinjau Paket Populer */}
      <section className="stack">
        <div className="row between">
          <div>
            <h2 style={{ margin: 0 }}>Pilihan Paket &amp; Modul JWS Al-JANNAH</h2>
            <p className="muted" style={{ margin: '4px 0 0' }}>
              Pilih paket siap pasang atau rakit sesuai ukuran dinding masjid dan kebutuhan audio.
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
              className="card card-interactive stack"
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
              &bull; Aplikasi Android:{' '}
              <strong>
                {manifest.latestApp ? `v${manifest.latestApp.versionName}` : 'Siap terbit'}
              </strong>
              {manifest.latestApp ? ` (${formatWaktuRilis(manifest.latestApp.createdAt)})` : ''} &bull;
              Protokol v{manifest.protocolVersion}
            </div>
          </div>
        </div>
        <div className="row">
          <button type="button" className="btn btn-primary" onClick={() => onNavigate('ota')}>
            <Download size={16} /> Buka Pusat OTA
          </button>
          <button
            type="button"
            className="btn"
            onClick={() => onNavigate(isLoggedIn ? workspaceTarget : 'register')}
          >
            {isLoggedIn ? <Cloud size={16} /> : <UserPlus size={16} />}
            {!isLoggedIn
              ? 'Daftar Akun Portal'
              : userRole === 'SUPER_ADMIN'
                ? 'Buka Admin Studio'
                : 'Buka Portal Saya'}
          </button>
        </div>
      </section>

      <section className="card stack">
        <strong>Versi Firmware Terbit per Tipe PCB</strong>
        <RingkasanRilisPcb manifest={manifest} onSelect={() => onNavigate('ota')} />
      </section>
    </div>
  );
}
