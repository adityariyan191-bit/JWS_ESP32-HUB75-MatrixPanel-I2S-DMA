import type { RefObject } from 'react';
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
import type { SavedLoginAccount } from '../api';
import type { PageId } from '../router';

const NAV_MENU_ITEMS: Array<{ id: PageId; label: string; icon: typeof Home }> = [
  { id: 'landing', label: 'Beranda', icon: Home },
  { id: 'ota', label: 'Update & OTA', icon: Download },
  { id: 'pricing', label: 'Pricing JWS', icon: ShoppingBag },
  { id: 'sync', label: 'Sinkronisasi', icon: RefreshCw },
];

function initialsFrom(nameOrEmail: string): string {
  const clean = nameOrEmail.trim();
  if (!clean) return 'JW';
  const parts = clean.split(/\s+/);
  if (parts.length >= 2) return `${parts[0][0]}${parts[1][0]}`.toUpperCase();
  return clean.slice(0, 2).toUpperCase();
}

interface TopbarNavProps {
  page: PageId;
  dark: boolean;
  domainTitle?: string;
  user: PortalUser | null;
  savedAccounts: SavedLoginAccount[];
  otherSavedAccounts: SavedLoginAccount[];
  accountMenuOpen: boolean;
  mobileNavOpen: boolean;
  accountMenuRef: RefObject<HTMLDivElement | null>;
  onNavigate: (page: PageId) => void;
  onToggleTheme: () => void;
  onToggleAccountMenu: () => void;
  onToggleMobileNav: () => void;
  onResumeSavedAccount: (acc: SavedLoginAccount) => void;
  onRemoveSavedAccount: (email: string) => void;
  onLogout: () => void;
}

/** Header navigasi terpadu untuk halaman Auth fokus tinggi dan Workspace utama 3 zona. */
export function TopbarNav({
  page,
  dark,
  domainTitle,
  user,
  savedAccounts,
  otherSavedAccounts,
  accountMenuOpen,
  mobileNavOpen,
  accountMenuRef,
  onNavigate,
  onToggleTheme,
  onToggleAccountMenu,
  onToggleMobileNav,
  onResumeSavedAccount,
  onRemoveSavedAccount,
  onLogout,
}: TopbarNavProps) {
  const isAuthPage = page === 'login' || page === 'register';
  const workspacePage: PageId = user?.role === 'SUPER_ADMIN' ? 'admin' : 'portal';

  if (isAuthPage) {
    return (
      <header className="topbar topbar-auth">
        <div className="container topbar-inner">
          <button
            type="button"
            className="nav-btn-login"
            aria-label="Kembali ke Beranda"
            onClick={() => onNavigate('landing')}
          >
            <ArrowLeft size={15} />
            <span>Kembali ke Beranda</span>
          </button>

          <div className="auth-top-switch" role="navigation" aria-label="Pindah Halaman Autentikasi">
            <button
              type="button"
              className={`auth-top-tab ${page === 'login' ? 'active' : ''}`}
              onClick={() => onNavigate('login')}
            >
              <LogIn size={14} /> Masuk
            </button>
            <button
              type="button"
              className={`auth-top-tab ${page === 'register' ? 'active' : ''}`}
              onClick={() => onNavigate('register')}
            >
              <UserPlus size={14} /> Daftar
            </button>
          </div>

          <button
            type="button"
            className="icon-circle-btn"
            title="Ganti Tema Terang/Gelap"
            aria-label="Ganti Tema Terang/Gelap"
            onClick={onToggleTheme}
          >
            {dark ? <Sun size={16} /> : <Moon size={16} />}
          </button>
        </div>
      </header>
    );
  }

  return (
    <header className="topbar">
      <div className="container topbar-inner">
        <button type="button" className="brand brand-btn" onClick={() => onNavigate('landing')}>
          <div className="brand-badge">
            <Cpu size={20} />
          </div>
          <div className="brand-copy">
            <div className="brand-title">JWS Al-JANNAH</div>
            <div className="brand-sub">{domainTitle || 'OTA, APK & Pricing Hub'}</div>
          </div>
        </button>

        <nav className="nav-cluster" aria-label="Navigasi Utama">
          {NAV_MENU_ITEMS.map(({ id, label, icon: Icon }) => (
            <button
              key={id}
              type="button"
              className={`nav-link ${page === id ? 'active' : ''}`}
              onClick={() => onNavigate(id)}
            >
              <Icon size={15} /> <span>{label}</span>
            </button>
          ))}
        </nav>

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
                      onClick={onToggleAccountMenu}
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
                                onClick={() => onResumeSavedAccount(acc)}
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
                                onClick={() => onRemoveSavedAccount(acc.email)}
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

                <button type="button" className="nav-btn-login" onClick={() => onNavigate('login')}>
                  <LogIn size={15} />
                  <span>Masuk</span>
                </button>

                <button
                  type="button"
                  className="nav-btn-register"
                  onClick={() => onNavigate('register')}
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
                  onClick={() => onNavigate(workspacePage)}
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
                    onClick={onToggleAccountMenu}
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
                        onClick={() => onNavigate(workspacePage)}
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
                                onClick={() => onResumeSavedAccount(acc)}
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

                      <button type="button" className="popover-action-btn danger" onClick={onLogout}>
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
            onClick={onToggleTheme}
          >
            {dark ? <Sun size={16} /> : <Moon size={16} />}
          </button>

          <button
            type="button"
            className="icon-circle-btn menu-toggle"
            aria-label={mobileNavOpen ? 'Tutup menu navigasi' : 'Buka menu navigasi'}
            aria-expanded={mobileNavOpen}
            onClick={onToggleMobileNav}
          >
            {mobileNavOpen ? <X size={18} /> : <Menu size={18} />}
          </button>
        </div>
      </div>

      {mobileNavOpen && (
        <div className="mobile-drawer">
          <div className="container stack" style={{ gap: 12 }}>
            <div className="mobile-nav-grid">
              {NAV_MENU_ITEMS.map(({ id, label, icon: Icon }) => (
                <button
                  key={id}
                  type="button"
                  className={`nav-link ${page === id ? 'active' : ''}`}
                  onClick={() => onNavigate(id)}
                >
                  <Icon size={16} /> {label}
                </button>
              ))}
            </div>

            <div className="mobile-auth-bar">
              {!user ? (
                <>
                  <button
                    type="button"
                    className="nav-btn-login"
                    onClick={() => onNavigate('login')}
                  >
                    <LogIn size={16} /> Masuk
                  </button>
                  <button
                    type="button"
                    className="nav-btn-register"
                    onClick={() => onNavigate('register')}
                  >
                    <UserPlus size={16} /> Daftar Akun
                  </button>
                </>
              ) : (
                <div className="row between" style={{ width: '100%' }}>
                  <button
                    type="button"
                    className="nav-btn-workspace active"
                    onClick={() => onNavigate(workspacePage)}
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
                  <button type="button" className="btn btn-danger" onClick={onLogout}>
                    <LogOut size={15} /> Keluar
                  </button>
                </div>
              )}
            </div>
          </div>
        </div>
      )}
    </header>
  );
}
