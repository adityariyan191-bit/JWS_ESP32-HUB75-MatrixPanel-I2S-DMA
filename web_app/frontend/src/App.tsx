import { lazy, Suspense, useCallback, useEffect, useState } from 'react';
import {
  Cpu,
  Download,
  Home,
  Menu,
  Moon,
  RefreshCw,
  Settings,
  ShoppingBag,
  Sun,
  X,
} from 'lucide-react';
import type { PortalUser } from '@jws/shared';
import { portalApi, type PublicManifest } from './api';
import { LandingTab } from './components/LandingTab';

// Muat tab sekunder secara malas agar pemuatan awal halaman Beranda lebih ringan
const AdminTab = lazy(() =>
  import('./components/AdminTab').then((m) => ({ default: m.AdminTab })),
);
const PortalWorkspaceTab = lazy(() =>
  import('./components/PortalWorkspaceTab').then((m) => ({ default: m.PortalWorkspaceTab })),
);
const PricingTab = lazy(() =>
  import('./components/PricingTab').then((m) => ({ default: m.PricingTab })),
);
const SyncTab = lazy(() => import('./components/SyncTab').then((m) => ({ default: m.SyncTab })));

type Tab = 'landing' | 'downloads' | 'pricing' | 'sync' | 'admin';

export function App() {
  const [dark, setDark] = useState<boolean>(() => localStorage.getItem('jws_theme') === 'dark');
  const [tab, setTab] = useState<Tab>('landing');
  const [mobileNavOpen, setMobileNavOpen] = useState(false);
  const [manifest, setManifest] = useState<PublicManifest | null>(null);
  const [error, setError] = useState('');
  const [token, setToken] = useState<string | null>(() => localStorage.getItem('jws_admin_token'));
  const [user, setUser] = useState<PortalUser | null>(null);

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

  useEffect(() => {
    if (!token) {
      setUser(null);
      return;
    }
    portalApi
      .me(token)
      .then((res) => setUser(res.user))
      .catch(() => {
        localStorage.removeItem('jws_admin_token');
        setToken(null);
        setUser(null);
      });
  }, [token]);

  const saveSession = (nextToken: string, nextUser?: PortalUser) => {
    localStorage.setItem('jws_admin_token', nextToken);
    setToken(nextToken);
    if (nextUser) setUser(nextUser);
  };

  const clearSession = () => {
    localStorage.removeItem('jws_admin_token');
    setToken(null);
    setUser(null);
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
          <Suspense fallback={<div className="card">Memuat tampilan...</div>}>
            {tab === 'landing' && (
              <LandingTab manifest={manifest} onNavigate={(next) => setTab(next)} />
            )}

            {tab === 'downloads' && (
              <PortalWorkspaceTab
                manifest={manifest}
                token={token}
                user={user}
                onAuth={saveSession}
                onLogout={clearSession}
                onRefreshManifest={loadManifest}
              />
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
                user={user}
                onLogin={saveSession}
                onLogout={clearSession}
                onRefresh={loadManifest}
              />
            )}
          </Suspense>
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
