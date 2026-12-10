import { lazy, Suspense, useCallback, useEffect, useRef, useState } from 'react';
import {
  ArrowLeft,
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
import { LandingPage } from './pages/LandingPage';
import {
  PAGE_PATH,
  PAGE_TITLE,
  bacaRedirectTujuan,
  bangunUrlAplikasi,
  parseLokasiAplikasi,
  type PageId,
} from './router';

// Muat halaman sekunder secara malas agar pemuatan awal Beranda tetap ringan
const OtaUpdatesPage = lazy(() =>
  import('./pages/OtaUpdatesPage').then((m) => ({ default: m.OtaUpdatesPage })),
);
const PricingPage = lazy(() =>
  import('./pages/PricingPage').then((m) => ({ default: m.PricingPage })),
);
const SyncGuidePage = lazy(() =>
  import('./pages/SyncGuidePage').then((m) => ({ default: m.SyncGuidePage })),
);
const LoginPage = lazy(() =>
  import('./pages/LoginPage').then((m) => ({ default: m.LoginPage })),
);
const RegisterPage = lazy(() =>
  import('./pages/RegisterPage').then((m) => ({ default: m.RegisterPage })),
);
const PortalDashboardPage = lazy(() =>
  import('./pages/PortalDashboardPage').then((m) => ({ default: m.PortalDashboardPage })),
);
const AdminStudioPage = lazy(() =>
  import('./pages/AdminStudioPage').then((m) => ({ default: m.AdminStudioPage })),
);

function bacaUserTersimpan(): PortalUser | null {
  try {
    const raw = localStorage.getItem('jws_portal_user');
    return raw ? (JSON.parse(raw) as PortalUser) : null;
  } catch {
    return null;
  }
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
  const [page, setPage] = useState<PageId>(() => {
    const parsed = parseLokasiAplikasi();
    if (parsed.migratedPath) {
      window.history.replaceState(null, '', parsed.migratedPath);
    }
    return parsed.page;
  });
  const [redirectNext, setRedirectNext] = useState<PageId | null>(() => bacaRedirectTujuan());
  const [prefillEmail, setPrefillEmail] = useState('');
  const [authBusy, setAuthBusy] = useState(false);
  const [authError, setAuthError] = useState('');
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

  const navigate = useCallback(
    (next: PageId, nextTarget: PageId | null = null, targetEmail?: string) => {
      setAuthError('');
      if (targetEmail !== undefined) setPrefillEmail(targetEmail);
      const effectiveNext =
        next === 'login' || next === 'register'
          ? nextTarget ?? (next === page ? redirectNext : null)
          : null;
      setRedirectNext(effectiveNext);

      const url = bangunUrlAplikasi(next, effectiveNext);
      if (`${window.location.pathname}${window.location.search}` !== url) {
        window.history.pushState(null, '', url);
      }
      setPage(next);
      setMobileNavOpen(false);
      setAccountMenuOpen(false);
      window.scrollTo({ top: 0, behavior: 'smooth' });
    },
    [page, redirectNext],
  );

  useEffect(() => {
    document.title = PAGE_TITLE[page];
  }, [page]);

  useEffect(() => {
    const onPopOrHash = () => {
      const parsed = parseLokasiAplikasi();
      if (parsed.migratedPath) {
        window.history.replaceState(null, '', parsed.migratedPath);
      }
      setPage(parsed.page);
      setRedirectNext(bacaRedirectTujuan());
      setMobileNavOpen(false);
      setAccountMenuOpen(false);
    };
    window.addEventListener('popstate', onPopOrHash);
    window.addEventListener('hashchange', onPopOrHash);
    return () => {
      window.removeEventListener('popstate', onPopOrHash);
      window.removeEventListener('hashchange', onPopOrHash);
    };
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

  const targetPascaAuth = useCallback(
    (u: PortalUser): PageId => {
      if (redirectNext === 'admin' && u.role === 'SUPER_ADMIN') return 'admin';
      if (redirectNext && redirectNext !== 'admin') return redirectNext;
      return u.role === 'SUPER_ADMIN' ? 'admin' : 'portal';
    },
    [redirectNext],
  );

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
    if (activeEmail) {
      setSavedAccounts(cabutTokenRiwayatLogin(activeEmail));
    }
    setToken(null);
    setUser(null);
    setVerifyingSession(false);
    setAuthError('');
    setAccountMenuOpen(false);
    setMobileNavOpen(false);
    if (page === 'portal' || page === 'admin') {
      navigate('login');
    }
  }, [user, page, navigate]);

  const handleLogin = useCallback(
    async (loginEmail: string, loginPass: string, remember = true) => {
      setAuthError('');
      setAuthBusy(true);
      try {
        const res = await portalApi.login(loginEmail, loginPass);
        saveSession(res.token, res.user, remember);
        navigate(targetPascaAuth(res.user));
      } catch (err) {
        setAuthError(err instanceof Error ? err.message : 'Email atau kata sandi salah');
      } finally {
        setAuthBusy(false);
      }
    },
    [saveSession, navigate, targetPascaAuth],
  );

  const handleRegister = useCallback(
    async (regName: string, regEmail: string, regPass: string, remember = true) => {
      setAuthError('');
      setAuthBusy(true);
      try {
        const res = await portalApi.register(regName, regEmail, regPass);
        saveSession(res.token, res.user, remember);
        navigate(targetPascaAuth(res.user));
      } catch (err) {
        setAuthError(err instanceof Error ? err.message : 'Pendaftaran akun gagal');
      } finally {
        setAuthBusy(false);
      }
    },
    [saveSession, navigate, targetPascaAuth],
  );

  const handleResumeSavedAccount = useCallback(
    (acc: SavedLoginAccount) => {
      if (acc.token) {
        const resumedUser: PortalUser = {
          id: `saved-${acc.email}`,
          name: acc.name,
          email: acc.email,
          role: acc.role,
          licenseQuota: 3,
          createdAt: acc.lastLoginAt,
        };
        saveSession(acc.token, resumedUser, true);
        navigate(resumedUser.role === 'SUPER_ADMIN' ? 'admin' : 'portal');
        return;
      }
      navigate('login', redirectNext, acc.email);
    },
    [saveSession, navigate, redirectNext],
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

  // Bila sudah terautentikasi dan membuka /login atau /register, arahkan otomatis ke workspace
  useEffect(() => {
    if (!verifyingSession && token && user && (page === 'login' || page === 'register')) {
      navigate(targetPascaAuth(user));
    }
  }, [verifyingSession, token, user, page, navigate, targetPascaAuth]);

  const otherSavedAccounts = user
    ? savedAccounts.filter((a) => a.email.toLowerCase() !== user.email.toLowerCase())
    : savedAccounts;

  const isAuthPage = page === 'login' || page === 'register';
  const workspacePage: PageId = user?.role === 'SUPER_ADMIN' ? 'admin' : 'portal';

  return (
    <div className={`app-shell ${isAuthPage ? 'app-shell-auth' : ''}`}>
      {isAuthPage ? (
        /* Header Minimalis Modern Khusus Halaman Login & Register */
        <header className="topbar topbar-auth">
          <div className="container topbar-inner">
            <button
              type="button"
              className="nav-btn-login"
              aria-label="Kembali ke Beranda"
              onClick={() => navigate('landing')}
            >
              <ArrowLeft size={15} />
              <span>Kembali ke Beranda</span>
            </button>

            <div className="auth-top-switch" role="navigation" aria-label="Pindah Halaman Autentikasi">
              <button
                type="button"
                className={`auth-top-tab ${page === 'login' ? 'active' : ''}`}
                onClick={() => navigate('login')}
              >
                <LogIn size={14} /> Masuk
              </button>
              <button
                type="button"
                className={`auth-top-tab ${page === 'register' ? 'active' : ''}`}
                onClick={() => navigate('register')}
              >
                <UserPlus size={14} /> Daftar
              </button>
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
          </div>
        </header>
      ) : (
        /* Header SaaS 3-Zona Terpadu untuk Halaman Utama & Workspace */
        <header className="topbar">
          <div className="container topbar-inner">
            {/* Zona Kiri: Identitas Brand */}
            <button
              type="button"
              className="brand brand-btn"
              onClick={() => navigate('landing')}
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
                className={`nav-link ${page === 'landing' ? 'active' : ''}`}
                onClick={() => navigate('landing')}
              >
                <Home size={15} /> <span>Beranda</span>
              </button>
              <button
                type="button"
                className={`nav-link ${page === 'ota' ? 'active' : ''}`}
                onClick={() => navigate('ota')}
              >
                <Download size={15} /> <span>Update &amp; OTA</span>
              </button>
              <button
                type="button"
                className={`nav-link ${page === 'pricing' ? 'active' : ''}`}
                onClick={() => navigate('pricing')}
              >
                <ShoppingBag size={15} /> <span>Pricing JWS</span>
              </button>
              <button
                type="button"
                className={`nav-link ${page === 'sync' ? 'active' : ''}`}
                onClick={() => navigate('sync')}
              >
                <RefreshCw size={15} /> <span>Sinkronisasi</span>
              </button>
            </nav>

            {/* Zona Kanan: Aksi Autentikasi Terpisah (/login & /register), Profil & Tema */}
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
                      className="nav-btn-login"
                      onClick={() => navigate('login')}
                    >
                      <LogIn size={15} />
                      <span>Masuk</span>
                    </button>

                    <button
                      type="button"
                      className="nav-btn-register"
                      onClick={() => navigate('register')}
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
                      className={`nav-btn-workspace ${
                        page === 'portal' || page === 'admin' ? 'active' : ''
                      }`}
                      onClick={() => navigate(workspacePage)}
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
                            onClick={() => navigate(workspacePage)}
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
                    className={`nav-link ${page === 'landing' ? 'active' : ''}`}
                    onClick={() => navigate('landing')}
                  >
                    <Home size={16} /> Beranda
                  </button>
                  <button
                    type="button"
                    className={`nav-link ${page === 'ota' ? 'active' : ''}`}
                    onClick={() => navigate('ota')}
                  >
                    <Download size={16} /> Update &amp; OTA
                  </button>
                  <button
                    type="button"
                    className={`nav-link ${page === 'pricing' ? 'active' : ''}`}
                    onClick={() => navigate('pricing')}
                  >
                    <ShoppingBag size={16} /> Pricing JWS
                  </button>
                  <button
                    type="button"
                    className={`nav-link ${page === 'sync' ? 'active' : ''}`}
                    onClick={() => navigate('sync')}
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
                        onClick={() => navigate('login')}
                      >
                        <LogIn size={16} /> Masuk
                      </button>
                      <button
                        type="button"
                        className="nav-btn-register"
                        onClick={() => navigate('register')}
                      >
                        <UserPlus size={16} /> Daftar Akun
                      </button>
                    </>
                  ) : (
                    <div className="row between" style={{ width: '100%' }}>
                      <button
                        type="button"
                        className="nav-btn-workspace active"
                        onClick={() => navigate(workspacePage)}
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
      )}

      <main className={`main-content ${isAuthPage ? 'main-content-auth' : ''}`}>
        <div className="container">
          {error && (
            <div className="alert" style={{ color: 'var(--danger)', marginBottom: 16 }}>
              {error}
            </div>
          )}

          {!manifest ? (
            <div className="card">Memuat portal JWS Al-JANNAH...</div>
          ) : (
            <Suspense fallback={<div className="card">Memuat halaman...</div>}>
              {page === 'landing' && (
                <LandingPage
                  manifest={manifest}
                  isLoggedIn={Boolean(user)}
                  userRole={user?.role}
                  onNavigate={(target) => navigate(target)}
                />
              )}

              {page === 'ota' && (
                <OtaUpdatesPage
                  manifest={manifest}
                  token={token}
                  user={user}
                  onNavigate={(target) => navigate(target)}
                />
              )}

              {page === 'pricing' && (
                <PricingPage
                  packages={manifest.catalog.packages}
                  modules={manifest.catalog.modules}
                />
              )}

              {page === 'sync' && <SyncGuidePage manifest={manifest} />}

              {page === 'login' && (
                <LoginPage
                  manifest={manifest}
                  initialEmail={prefillEmail}
                  redirectTarget={redirectNext}
                  savedAccounts={savedAccounts}
                  busy={authBusy}
                  error={authError}
                  onLogin={handleLogin}
                  onResumeAccount={handleResumeSavedAccount}
                  onRemoveAccount={handleRemoveSavedAccount}
                  onNavigate={(target) => navigate(target, redirectNext)}
                />
              )}

              {page === 'register' && (
                <RegisterPage
                  manifest={manifest}
                  busy={authBusy}
                  error={authError}
                  onRegister={handleRegister}
                  onNavigate={(target) => navigate(target, redirectNext)}
                />
              )}

              {page === 'portal' &&
                (verifyingSession ? (
                  <div className="card">Memulihkan sesi portal...</div>
                ) : (
                  <PortalDashboardPage
                    manifest={manifest}
                    token={token}
                    user={user}
                    onLogout={clearSession}
                    onRefreshManifest={loadManifest}
                    onNavigate={(target, nextTarget) => navigate(target, nextTarget)}
                  />
                ))}

              {page === 'admin' &&
                (verifyingSession ? (
                  <div className="card">Memulihkan sesi admin...</div>
                ) : (
                  <AdminStudioPage
                    manifest={manifest}
                    token={token}
                    user={user}
                    onLogout={clearSession}
                    onRefresh={loadManifest}
                    onNavigate={(target, nextTarget) => navigate(target, nextTarget)}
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
          <div className="footer-links">
            <a href={PAGE_PATH.landing} onClick={(e) => { e.preventDefault(); navigate('landing'); }}>Beranda</a>
            <a href={PAGE_PATH.ota} onClick={(e) => { e.preventDefault(); navigate('ota'); }}>Update &amp; OTA</a>
            <a href={PAGE_PATH.pricing} onClick={(e) => { e.preventDefault(); navigate('pricing'); }}>Pricing</a>
            <a href={PAGE_PATH.sync} onClick={(e) => { e.preventDefault(); navigate('sync'); }}>Sinkronisasi</a>
            {!user && (
              <>
                <a href={PAGE_PATH.login} onClick={(e) => { e.preventDefault(); navigate('login'); }}>Masuk</a>
                <a href={PAGE_PATH.register} onClick={(e) => { e.preventDefault(); navigate('register'); }}>Daftar</a>
              </>
            )}
          </div>
          <span>Domain aktif: {manifest?.domain.domain || 'jws.aljannah.id'}</span>
        </div>
      </footer>
    </div>
  );
}
