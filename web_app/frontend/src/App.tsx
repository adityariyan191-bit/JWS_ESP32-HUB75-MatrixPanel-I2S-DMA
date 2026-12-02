import { lazy, Suspense, useCallback, useEffect, useRef, useState } from 'react';
import {
  ArrowRight,
  ChevronDown,
  Cpu,
  Download,
  History,
  Home,
  LayoutDashboard,
  LogIn,
  LogOut,
  Menu,
  Moon,
  RefreshCw,
  Settings,
  ShoppingBag,
  Sun,
  Trash2,
  UserPlus,
  X,
} from 'lucide-react';
import type { PortalUser } from '@jws/shared';
import {
  ApiError,
  bacaRiwayatLogin,
  cabutTokenRiwayatLogin,
  hapusRiwayatLogin,
  portalApi,
  simpanRiwayatLogin,
  type PublicManifest,
  type SavedLoginAccount,
} from './api';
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

type Tab = 'landing' | 'downloads' | 'pricing' | 'sync' | 'portal';

const TAB_HASH: Record<Tab, string> = {
  landing: '#beranda',
  downloads: '#ota',
  pricing: '#pricing',
  sync: '#sinkronisasi',
  portal: '#portal',
};

function parseTabFromHash(): Tab {
  const h = window.location.hash.replace(/^#\/?/, '').toLowerCase();
  if (h === 'ota' || h === 'downloads') return 'downloads';
  if (h === 'pricing') return 'pricing';
  if (h === 'sinkronisasi' || h === 'sync') return 'sync';
  if (h === 'portal' || h === 'admin') return 'portal';
  return 'landing';
}

function bacaUserTersimpan(): PortalUser | null {
  try {
    const raw = localStorage.getItem('jws_portal_user');
    return raw ? (JSON.parse(raw) as PortalUser) : null;
  } catch {
    return null;
  }
}

function bacaAuthTabTersimpan(): 'login' | 'register' {
  return sessionStorage.getItem('jws_auth_tab') === 'register' ? 'register' : 'login';
}

function initialsFrom(nameOrEmail: string): string {
  const clean = nameOrEmail.trim();
  if (!clean) return 'JW';
  const parts = clean.split(/\s+/);
  if (parts.length >= 2) return `${parts[0][0]}${parts[1][0]}`.toUpperCase();
  return clean.slice(0, 2).toUpperCase();
}

export function App() {
  const [dark, setDark] = useState<boolean>(() => localStorage.getItem('jws_theme') === 'dark');
  const [tab, setTab] = useState<Tab>(() => parseTabFromHash());
  const [authTab, setAuthTab] = useState<'login' | 'register'>(() => bacaAuthTabTersimpan());
  const [prefillEmail, setPrefillEmail] = useState('');
  const [authSeq, setAuthSeq] = useState(0);
  const [mobileNavOpen, setMobileNavOpen] = useState(false);
  const [accountMenuOpen, setAccountMenuOpen] = useState(false);
  const [manifest, setManifest] = useState<PublicManifest | null>(null);
  const [error, setError] = useState('');
  const [token, setToken] = useState<string | null>(() => localStorage.getItem('jws_admin_token'));
  const [user, setUser] = useState<PortalUser | null>(() =>
    localStorage.getItem('jws_admin_token') ? bacaUserTersimpan() : null,
  );
  const [savedAccounts, setSavedAccounts] = useState<SavedLoginAccount[]>(() =>
    bacaRiwayatLogin(),
  );
  const [verifyingSession, setVerifyingSession] = useState<boolean>(() =>
    Boolean(localStorage.getItem('jws_admin_token') && !bacaUserTersimpan()),
  );

  const accountMenuRef = useRef<HTMLDivElement | null>(null);

  const selectTab = useCallback(
    (next: Tab, nextAuthTab?: 'login' | 'register', targetEmail?: string) => {
      if (nextAuthTab) {
        setAuthTab(nextAuthTab);
        sessionStorage.setItem('jws_auth_tab', nextAuthTab);
        if (targetEmail !== undefined) setPrefillEmail(targetEmail);
        setAuthSeq((n) => n + 1);
      }
      setTab(next);
      if (window.location.hash !== TAB_HASH[next]) {
        window.location.hash = TAB_HASH[next];
      }
      setMobileNavOpen(false);
      setAccountMenuOpen(false);
    },
    [],
  );

  useEffect(() => {
    const onHashChange = () => setTab(parseTabFromHash());
    window.addEventListener('hashchange', onHashChange);
    return () => window.removeEventListener('hashchange', onHashChange);
  }, []);

  useEffect(() => {
    document.documentElement.classList.toggle('dark', dark);
    localStorage.setItem('jws_theme', dark ? 'dark' : 'light');
  }, [dark]);

  useEffect(() => {
    const onClickOutside = (ev: MouseEvent) => {
      if (
        accountMenuOpen &&
        accountMenuRef.current &&
        !accountMenuRef.current.contains(ev.target as Node)
      ) {
        setAccountMenuOpen(false);
      }
    };
    const onEsc = (ev: KeyboardEvent) => {
      if (ev.key === 'Escape') {
        setAccountMenuOpen(false);
        setMobileNavOpen(false);
      }
    };
    window.addEventListener('mousedown', onClickOutside);
    window.addEventListener('keydown', onEsc);
    return () => {
      window.removeEventListener('mousedown', onClickOutside);
      window.removeEventListener('keydown', onEsc);
    };
  }, [accountMenuOpen]);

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

  const saveSession = useCallback(
    (nextToken: string, nextUser?: PortalUser, rememberDevice = true) => {
      localStorage.setItem('jws_admin_token', nextToken);
      if (nextUser) {
        localStorage.setItem('jws_portal_user', JSON.stringify(nextUser));
        setUser(nextUser);
        setSavedAccounts(simpanRiwayatLogin(nextUser, nextToken, rememberDevice));
      }
      setVerifyingSession(false);
      setToken(nextToken);
      setAccountMenuOpen(false);
      setMobileNavOpen(false);
    },
    [],
  );

  const clearSession = useCallback(() => {
    const activeEmail = user?.email;
    localStorage.removeItem('jws_admin_token');
    localStorage.removeItem('jws_portal_user');
    sessionStorage.setItem('jws_auth_tab', 'login');
    if (activeEmail) {
      setSavedAccounts(cabutTokenRiwayatLogin(activeEmail));
    }
    setToken(null);
    setUser(null);
    setVerifyingSession(false);
    setAuthTab('login');
    setAuthSeq((n) => n + 1);
    setAccountMenuOpen(false);
    setMobileNavOpen(false);
  }, [user]);

  const handleResumeSavedAccount = useCallback(
    (acc: SavedLoginAccount) => {
      if (acc.token) {
        saveSession(
          acc.token,
          {
            id: `saved-${acc.email}`,
            name: acc.name,
            email: acc.email,
            role: acc.role,
            licenseQuota: 3,
            createdAt: acc.lastLoginAt,
          },
          true,
        );
        selectTab('portal');
        return;
      }
      selectTab('portal', 'login', acc.email);
    },
    [saveSession, selectTab],
  );

  const handleRemoveSavedAccount = useCallback((email: string) => {
    setSavedAccounts(hapusRiwayatLogin(email));
  }, []);

  useEffect(() => {
    if (!token) {
      setUser(null);
      setVerifyingSession(false);
      return;
    }
    let aktif = true;
    portalApi
      .me(token)
      .then((res) => {
        if (!aktif) return;
        localStorage.setItem('jws_portal_user', JSON.stringify(res.user));
        setUser(res.user);
        setSavedAccounts(simpanRiwayatLogin(res.user, token, true));
      })
      .catch((err) => {
        if (!aktif) return;
        if (err instanceof ApiError && (err.status === 401 || err.status === 403)) {
          clearSession();
        }
      })
      .finally(() => {
        if (aktif) setVerifyingSession(false);
      });
    return () => {
      aktif = false;
    };
  }, [token, clearSession]);

  const otherSavedAccounts = user
    ? savedAccounts.filter((a) => a.email.toLowerCase() !== user.email.toLowerCase())
    : savedAccounts;

  return (
    <div className="app-shell">
      <header className="topbar">
        <div className="container topbar-inner">
          {/* Zona Kiri: Identitas Brand */}
          <button
            type="button"
            className="brand brand-btn"
            onClick={() => selectTab('landing')}
          >
            <div className="brand-badge">
              <Cpu size={20} />
            </div>
            <div className="brand-copy">
              <div className="brand-title">JWS Al-JANNAH</div>
              <div className="brand-sub">{manifest?.domain.domain || 'OTA, APK & Pricing Hub'}</div>
            </div>
          </button>

          {/* Zona Tengah: Rel Pill Navigasi Utama */}
          <nav className="nav-cluster" aria-label="Navigasi Utama">
            <button
              type="button"
              className={`nav-link ${tab === 'landing' ? 'active' : ''}`}
              onClick={() => selectTab('landing')}
            >
              <Home size={15} /> <span>Beranda</span>
            </button>
            <button
              type="button"
              className={`nav-link ${tab === 'downloads' ? 'active' : ''}`}
              onClick={() => selectTab('downloads')}
            >
              <Download size={15} /> <span>Update &amp; OTA</span>
            </button>
            <button
              type="button"
              className={`nav-link ${tab === 'pricing' ? 'active' : ''}`}
              onClick={() => selectTab('pricing')}
            >
              <ShoppingBag size={15} /> <span>Pricing JWS</span>
            </button>
            <button
              type="button"
              className={`nav-link ${tab === 'sync' ? 'active' : ''}`}
              onClick={() => selectTab('sync')}
            >
              <RefreshCw size={15} /> <span>Sinkronisasi</span>
            </button>
          </nav>

          {/* Zona Kanan: Aksi Interaktif Autentikasi, Profil, Tema & Menu Mobile */}
          <div className="topbar-actions" ref={accountMenuRef}>
            <div className="topbar-desktop-auth">
              {!user ? (
                <div className="nav-auth-group">
                  {savedAccounts.length > 0 && (
                    <div className="account-wrapper">
                      <button
                        type="button"
                        className="nav-btn-history"
                        aria-expanded={accountMenuOpen}
                        onClick={() => setAccountMenuOpen((o) => !o)}
                        title="Riwayat Akun Perangkat Ini"
                      >
                        <History size={15} />
                        <span>Riwayat ({savedAccounts.length})</span>
                        <ChevronDown
                          size={14}
                          className={`chevron-rot ${accountMenuOpen ? 'open' : ''}`}
                        />
                      </button>
                      {accountMenuOpen && (
                        <div className="account-popover" role="menu">
                          <div className="popover-head">
                            <strong>Riwayat Akun Perangkat</strong>
                            <span>Pilih untuk isi email atau lanjutkan sesi</span>
                          </div>
                          <div className="popover-list">
                            {savedAccounts.map((acc) => (
                              <div key={acc.email} className="popover-account-row">
                                <button
                                  type="button"
                                  className="popover-account-btn"
                                  onClick={() => handleResumeSavedAccount(acc)}
                                >
                                  <div className="account-avatar sm">
                                    {initialsFrom(acc.name || acc.email)}
                                  </div>
                                  <div className="popover-account-info">
                                    <strong>{acc.name || acc.email}</strong>
                                    <span>
                                      {acc.email} &bull; {acc.role}
                                    </span>
                                  </div>
                                  <span className={`pill ${acc.token ? 'pill-success' : 'pill-info'}`}>
                                    {acc.token ? 'Masuk' : 'Isi'}
                                  </span>
                                </button>
                                <button
                                  type="button"
                                  className="saved-account-del"
                                  aria-label={`Hapus ${acc.email}`}
                                  onClick={() => handleRemoveSavedAccount(acc.email)}
                                >
                                  <Trash2 size={13} />
                                </button>
                              </div>
                            ))}
                          </div>
                        </div>
                      )}
                    </div>
                  )}

                  <button
                    type="button"
                    className={`nav-btn-login ${
                      tab === 'portal' && authTab === 'login' ? 'active' : ''
                    }`}
                    onClick={() => selectTab('portal', 'login')}
                  >
                    <LogIn size={15} />
                    <span>Masuk</span>
                  </button>

                  <button
                    type="button"
                    className={`nav-btn-register ${
                      tab === 'portal' && authTab === 'register' ? 'active' : ''
                    }`}
                    onClick={() => selectTab('portal', 'register')}
                  >
                    <UserPlus size={15} />
                    <span>Daftar</span>
                    <ArrowRight size={14} className="cta-arrow" />
                  </button>
                </div>
              ) : (
                <div className="nav-auth-group">
                  <button
                    type="button"
                    className={`nav-btn-workspace ${tab === 'portal' ? 'active' : ''}`}
                    onClick={() => selectTab('portal')}
                  >
                    {user.role === 'SUPER_ADMIN' ? (
                      <Settings size={15} />
                    ) : (
                      <LayoutDashboard size={15} />
                    )}
                    <span>{user.role === 'SUPER_ADMIN' ? 'Admin Studio' : 'Portal Saya'}</span>
                  </button>

                  <div className="account-wrapper">
                    <button
                      type="button"
                      className="account-trigger"
                      aria-expanded={accountMenuOpen}
                      onClick={() => setAccountMenuOpen((o) => !o)}
                    >
                      <span className="account-avatar">{initialsFrom(user.name || user.email)}</span>
                      <span className="account-trigger-copy">
                        <strong>{user.name}</strong>
                        <span>{user.role}</span>
                      </span>
                      <ChevronDown
                        size={14}
                        className={`chevron-rot ${accountMenuOpen ? 'open' : ''}`}
                      />
                    </button>

                    {accountMenuOpen && (
                      <div className="account-popover" role="menu">
                        <div className="popover-head">
                          <strong>{user.name}</strong>
                          <span className="mono">{user.email}</span>
                        </div>
                        <button
                          type="button"
                          className="popover-action-btn"
                          onClick={() => selectTab('portal')}
                        >
                          {user.role === 'SUPER_ADMIN' ? (
                            <Settings size={15} />
                          ) : (
                            <LayoutDashboard size={15} />
                          )}
                          <span>
                            Buka {user.role === 'SUPER_ADMIN' ? 'Admin Studio' : 'Portal & Lisensi'}
                          </span>
                        </button>

                        {otherSavedAccounts.length > 0 && (
                          <div className="popover-divider-section">
                            <div className="popover-subhead">Tukar Akun Tersimpan</div>
                            {otherSavedAccounts.map((acc) => (
                              <div key={acc.email} className="popover-account-row">
                                <button
                                  type="button"
                                  className="popover-account-btn"
                                  onClick={() => handleResumeSavedAccount(acc)}
                                >
                                  <div className="account-avatar sm">
                                    {initialsFrom(acc.name || acc.email)}
                                  </div>
                                  <div className="popover-account-info">
                                    <strong>{acc.name || acc.email}</strong>
                                    <span>{acc.email}</span>
                                  </div>
                                </button>
                              </div>
                            ))}
                          </div>
                        )}

                        <button
                          type="button"
                          className="popover-action-btn danger"
                          onClick={clearSession}
                        >
                          <LogOut size={15} />
                          <span>Keluar Sesi</span>
                        </button>
                      </div>
                    )}
                  </div>
                </div>
              )}
            </div>

            <button
              type="button"
              className="icon-circle-btn"
              title="Ganti Tema Terang/Gelap"
              aria-label="Ganti Tema Terang/Gelap"
              onClick={() => setDark((d) => !d)}
            >
              {dark ? <Sun size={16} /> : <Moon size={16} />}
            </button>

            <button
              type="button"
              className="icon-circle-btn menu-toggle"
              aria-label={mobileNavOpen ? 'Tutup menu navigasi' : 'Buka menu navigasi'}
              aria-expanded={mobileNavOpen}
              onClick={() => setMobileNavOpen((open) => !open)}
            >
              {mobileNavOpen ? <X size={18} /> : <Menu size={18} />}
            </button>
          </div>
        </div>

        {/* Panel Navigasi Mobile & Tablet (< 1040px) */}
        {mobileNavOpen && (
          <div className="mobile-drawer">
            <div className="container stack" style={{ gap: 12 }}>
              <div className="mobile-nav-grid">
                <button
                  type="button"
                  className={`nav-link ${tab === 'landing' ? 'active' : ''}`}
                  onClick={() => selectTab('landing')}
                >
                  <Home size={16} /> Beranda
                </button>
                <button
                  type="button"
                  className={`nav-link ${tab === 'downloads' ? 'active' : ''}`}
                  onClick={() => selectTab('downloads')}
                >
                  <Download size={16} /> Update &amp; OTA
                </button>
                <button
                  type="button"
                  className={`nav-link ${tab === 'pricing' ? 'active' : ''}`}
                  onClick={() => selectTab('pricing')}
                >
                  <ShoppingBag size={16} /> Pricing JWS
                </button>
                <button
                  type="button"
                  className={`nav-link ${tab === 'sync' ? 'active' : ''}`}
                  onClick={() => selectTab('sync')}
                >
                  <RefreshCw size={16} /> Sinkronisasi
                </button>
              </div>

              <div className="mobile-auth-bar">
                {!user ? (
                  <>
                    <button
                      type="button"
                      className="nav-btn-login"
                      onClick={() => selectTab('portal', 'login')}
                    >
                      <LogIn size={16} /> Masuk
                    </button>
                    <button
                      type="button"
                      className="nav-btn-register"
                      onClick={() => selectTab('portal', 'register')}
                    >
                      <UserPlus size={16} /> Daftar Akun
                    </button>
                  </>
                ) : (
                  <div className="row between" style={{ width: '100%' }}>
                    <button
                      type="button"
                      className="nav-btn-workspace active"
                      onClick={() => selectTab('portal')}
                    >
                      {user.role === 'SUPER_ADMIN' ? (
                        <Settings size={15} />
                      ) : (
                        <LayoutDashboard size={15} />
                      )}
                      <span>
                        {user.role === 'SUPER_ADMIN' ? 'Admin Studio' : 'Portal Saya'} ({user.name})
                      </span>
                    </button>
                    <button type="button" className="btn btn-danger" onClick={clearSession}>
                      <LogOut size={15} /> Keluar
                    </button>
                  </div>
                )}
              </div>
            </div>
          </div>
        )}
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
                <LandingTab
                  manifest={manifest}
                  isLoggedIn={Boolean(user)}
                  userRole={user?.role}
                  onNavigate={selectTab}
                />
              )}

              {tab === 'downloads' &&
                (verifyingSession ? (
                  <div className="card">Memulihkan sesi portal...</div>
                ) : (
                  <PortalWorkspaceTab
                    manifest={manifest}
                    token={token}
                    user={user}
                    initialAuthTab={authTab}
                    initialEmail={prefillEmail}
                    authIntentSeq={authSeq}
                    savedAccounts={savedAccounts}
                    onAuth={saveSession}
                    onResumeSavedAccount={handleResumeSavedAccount}
                    onRemoveSavedAccount={handleRemoveSavedAccount}
                    onLogout={clearSession}
                    onRefreshManifest={loadManifest}
                  />
                ))}

              {tab === 'pricing' && (
                <PricingTab
                  packages={manifest.catalog.packages}
                  modules={manifest.catalog.modules}
                />
              )}

              {tab === 'sync' && <SyncTab manifest={manifest} />}

              {tab === 'portal' &&
                (verifyingSession ? (
                  <div className="card">Memulihkan sesi portal...</div>
                ) : token && user?.role === 'SUPER_ADMIN' ? (
                  <AdminTab
                    manifest={manifest}
                    token={token}
                    user={user}
                    savedAccounts={savedAccounts}
                    onLogin={saveSession}
                    onResumeSavedAccount={handleResumeSavedAccount}
                    onRemoveSavedAccount={handleRemoveSavedAccount}
                    onLogout={clearSession}
                    onRefresh={loadManifest}
                  />
                ) : (
                  <PortalWorkspaceTab
                    manifest={manifest}
                    token={token}
                    user={user}
                    initialAuthTab={authTab}
                    initialEmail={prefillEmail}
                    authIntentSeq={authSeq}
                    savedAccounts={savedAccounts}
                    onAuth={saveSession}
                    onResumeSavedAccount={handleResumeSavedAccount}
                    onRemoveSavedAccount={handleRemoveSavedAccount}
                    onLogout={clearSession}
                    onRefreshManifest={loadManifest}
                  />
                ))}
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
