import { useCallback, useEffect, useState } from 'react';
import {
  Cpu,
  Download,
  Home,
  Menu,
  Moon,
  RefreshCw,
  Settings,
  ShoppingBag,
  Smartphone,
  Sun,
  X,
} from 'lucide-react';
import { formatBytes, portalApi, type PublicManifest } from './api';
import { AdminTab } from './components/AdminTab';
import { LandingTab } from './components/LandingTab';
import { PricingTab } from './components/PricingTab';
import { SyncTab } from './components/SyncTab';

type Tab = 'landing' | 'downloads' | 'pricing' | 'sync' | 'admin';

export function App() {
  const [dark, setDark] = useState<boolean>(() => localStorage.getItem('jws_theme') === 'dark');
  const [tab, setTab] = useState<Tab>('landing');
  const [mobileNavOpen, setMobileNavOpen] = useState(false);
  const [manifest, setManifest] = useState<PublicManifest | null>(null);
  const [error, setError] = useState('');
  const [token, setToken] = useState<string | null>(() => localStorage.getItem('jws_admin_token'));

  const selectTab = (next: Tab) => {
    setTab(next);
    setMobileNavOpen(false);
  };

  useEffect(() => {
    document.documentElement.classList.toggle('dark', dark);
    localStorage.setItem('jws_theme', dark ? 'dark' : 'light');
  }, [dark]);

  const loadManifest = useCallback(async () => {
    try {
      setError('');
      const data = await portalApi.getManifest();
      setManifest(data);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Gagal memuat manifest server');
    }
  }, []);

  useEffect(() => {
    void loadManifest();
  }, [loadManifest]);

  const saveToken = (next: string) => {
    localStorage.setItem('jws_admin_token', next);
    setToken(next);
  };

  const clearToken = () => {
    localStorage.removeItem('jws_admin_token');
    setToken(null);
  };

  return (
    <div className="app-shell">
      <header className="topbar">
        <div className="container topbar-inner">
          <div
            className="brand"
            style={{ cursor: 'pointer' }}
            onClick={() => selectTab('landing')}
          >
            <div className="brand-badge">
              <Cpu size={20} />
            </div>
            <div>
              <div style={{ fontWeight: 800 }}>JWS Al-JANNAH</div>
              <div className="muted" style={{ fontSize: '0.75rem', fontWeight: 500 }}>
                {manifest?.domain.domain || 'OTA, APK & Pricing Hub'}
              </div>
            </div>
          </div>

          <nav className={`nav-tabs ${mobileNavOpen ? 'open' : ''}`} aria-label="Navigasi Utama">
            <button
              type="button"
              className={`tab-btn ${tab === 'landing' ? 'active' : ''}`}
              onClick={() => selectTab('landing')}
            >
              <Home size={16} /> Beranda
            </button>
            <button
              type="button"
              className={`tab-btn ${tab === 'downloads' ? 'active' : ''}`}
              onClick={() => selectTab('downloads')}
            >
              <Download size={16} /> Update &amp; OTA
            </button>
            <button
              type="button"
              className={`tab-btn ${tab === 'pricing' ? 'active' : ''}`}
              onClick={() => selectTab('pricing')}
            >
              <ShoppingBag size={16} /> Pricing JWS
            </button>
            <button
              type="button"
              className={`tab-btn ${tab === 'sync' ? 'active' : ''}`}
              onClick={() => selectTab('sync')}
            >
              <RefreshCw size={16} /> Sinkronisasi
            </button>
            <button
              type="button"
              className={`tab-btn ${tab === 'admin' ? 'active' : ''}`}
              onClick={() => selectTab('admin')}
            >
              <Settings size={16} /> Admin Studio
            </button>
          </nav>

          <div className="topbar-actions">
            <button
              type="button"
              className="tab-btn"
              title="Ganti Tema Terang/Gelap"
              aria-label="Ganti Tema Terang/Gelap"
              onClick={() => setDark((d) => !d)}
            >
              {dark ? <Sun size={16} /> : <Moon size={16} />}
            </button>
            <button
              type="button"
              className="tab-btn menu-toggle"
              aria-label={mobileNavOpen ? 'Tutup menu navigasi' : 'Buka menu navigasi'}
              aria-expanded={mobileNavOpen}
              onClick={() => setMobileNavOpen((open) => !open)}
            >
              {mobileNavOpen ? <X size={18} /> : <Menu size={18} />}
            </button>
          </div>
        </div>
      </header>

      <main className="main-content">
        <div className="container">
        {error && (
          <div className="alert" style={{ color: 'var(--danger)', marginBottom: 16 }}>
            {error}
          </div>
        )}

        {!manifest ? (
          <div className="card">Memuat portal JWS Al-JANNAH...</div>
        ) : (
          <>
            {tab === 'landing' && (
              <LandingTab manifest={manifest} onNavigate={(next) => setTab(next)} />
            )}

            {tab === 'downloads' && (
              <div className="stack">
                <div className="grid-2">
                  <div className="card stack">
                    <div className="row between">
                      <div className="row">
                        <Cpu size={22} />
                        <h2 style={{ margin: 0 }}>Firmware ESP32 OTA</h2>
                      </div>
                      <span className="pill pill-info">
                        {manifest.latestFirmware?.version || 'Belum ada rilis'}
                      </span>
                    </div>
                    {manifest.latestFirmware ? (
                      <>
                        <p style={{ margin: 0 }}>{manifest.latestFirmware.changelog}</p>
                        <div className="muted mono">
                          File: {manifest.latestFirmware.fileName} •{' '}
                          {formatBytes(manifest.latestFirmware.sizeBytes)} • Min App{' '}
                          {manifest.latestFirmware.minAppVersion}
                        </div>
                        <div className="muted mono" style={{ wordBreak: 'break-all' }}>
                          SHA256: {manifest.latestFirmware.sha256}
                        </div>
                        <a
                          className="btn btn-primary"
                          href={manifest.latestFirmware.downloadUrl}
                          download
                        >
                          <Download size={18} /> Download Firmware (.bin)
                        </a>
                      </>
                    ) : (
                      <p className="muted">
                        Belum ada file `.bin` diterbitkan. Unggah dari Admin Studio atau GitHub Actions CI.
                      </p>
                    )}
                  </div>

                  <div className="card stack">
                    <div className="row between">
                      <div className="row">
                        <Smartphone size={22} />
                        <h2 style={{ margin: 0 }}>Aplikasi Android APK</h2>
                      </div>
                      <span className="pill pill-success">
                        {manifest.latestApp ? `v${manifest.latestApp.versionName}` : 'Belum ada rilis'}
                      </span>
                    </div>
                    {manifest.latestApp ? (
                      <>
                        <p style={{ margin: 0 }}>{manifest.latestApp.changelog}</p>
                        <div className="muted mono">
                          File: {manifest.latestApp.fileName} •{' '}
                          {formatBytes(manifest.latestApp.sizeBytes)} • Min Firmware{' '}
                          {manifest.latestApp.minFirmwareVersion}
                        </div>
                        <div className="muted mono" style={{ wordBreak: 'break-all' }}>
                          SHA256: {manifest.latestApp.sha256}
                        </div>
                        <a className="btn btn-primary" href={manifest.latestApp.downloadUrl} download>
                          <Download size={18} /> Download Aplikasi (.apk)
                        </a>
                      </>
                    ) : (
                      <p className="muted">
                        Belum ada file `.apk` diterbitkan. Unggah dari Admin Studio atau GitHub Actions CI.
                      </p>
                    )}
                  </div>
                </div>

                <div className="card">
                  <h3 style={{ marginTop: 0 }}>Riwayat Rilis &amp; Status Kontrak Sinkron</h3>
                  <div className="row between">
                    <span>Protokol API &amp; TCP: v{manifest.protocolVersion}</span>
                    <span
                      className={`pill ${
                        manifest.compatibility.compatible ? 'pill-success' : 'pill-warn'
                      }`}
                    >
                      {manifest.compatibility.reason}
                    </span>
                  </div>
                </div>
              </div>
            )}

            {tab === 'pricing' && (
              <PricingTab
                packages={manifest.catalog.packages}
                modules={manifest.catalog.modules}
              />
            )}

            {tab === 'sync' && <SyncTab manifest={manifest} />}

            {tab === 'admin' && (
              <AdminTab
                manifest={manifest}
                token={token}
                onLogin={saveToken}
                onLogout={clearToken}
                onRefresh={loadManifest}
              />
            )}
          </>
        )}
        </div>
      </main>

      <footer className="footer-bar">
        <div className="container footer row between">
          <span>
            &copy; {new Date().getFullYear()} JWS Al-JANNAH &bull; Digital Mosque Display &amp; OTA
            Hub
          </span>
          <span>Domain aktif: {manifest?.domain.domain || 'jws.aljannah.id'}</span>
        </div>
      </footer>
    </div>
  );
}
