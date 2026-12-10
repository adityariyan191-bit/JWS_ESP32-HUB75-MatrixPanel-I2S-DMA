import { lazy, Suspense, useCallback, useEffect, useRef, useState } from 'react';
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
import { TopbarNav } from './components/TopbarNav';
import { LandingPage } from './pages/LandingPage';
import {
  PAGE_PATH,
  PAGE_TITLE,
  bacaRedirectTujuan,
  bangunUrlAplikasi,
  parseLokasiAplikasi,
  type PageId,
} from './router';

// Muat halaman sekunder secara malas agar bundel awal Beranda ringan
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

  useEffect(() => {
    if (!verifyingSession && token && user && (page === 'login' || page === 'register')) {
      navigate(targetPascaAuth(user));
    }
  }, [verifyingSession, token, user, page, navigate, targetPascaAuth]);

  const otherSavedAccounts = user
    ? savedAccounts.filter((a) => a.email.toLowerCase() !== user.email.toLowerCase())
    : savedAccounts;

  const isAuthPage = page === 'login' || page === 'register';

  return (
    <div className={`app-shell ${isAuthPage ? 'app-shell-auth' : ''}`}>
      <TopbarNav
        page={page}
        dark={dark}
        domainTitle={manifest?.domain.domain}
        user={user}
        savedAccounts={savedAccounts}
        otherSavedAccounts={otherSavedAccounts}
        accountMenuOpen={accountMenuOpen}
        mobileNavOpen={mobileNavOpen}
        accountMenuRef={accountMenuRef}
        onNavigate={(target) => navigate(target)}
        onToggleTheme={() => setDark((d) => !d)}
        onToggleAccountMenu={() => setAccountMenuOpen((o) => !o)}
        onToggleMobileNav={() => setMobileNavOpen((o) => !o)}
        onResumeSavedAccount={handleResumeSavedAccount}
        onRemoveSavedAccount={handleRemoveSavedAccount}
        onLogout={clearSession}
      />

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
