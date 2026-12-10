import { useEffect, useRef, useState } from 'react';
import {
  AlertCircle,
  ArrowRight,
  Check,
  Eye,
  EyeOff,
  History,
  Lock,
  LogIn,
  Mail,
  ShieldCheck,
  Trash2,
  UserPlus,
} from 'lucide-react';
import type { PublicManifest, SavedLoginAccount } from '../api';
import { AuthShowcasePanel } from '../components/AuthShowcasePanel';
import type { PageId } from '../router';

interface LoginPageProps {
  manifest: PublicManifest;
  initialEmail?: string;
  redirectTarget?: PageId | null;
  savedAccounts?: SavedLoginAccount[];
  busy?: boolean;
  error?: string;
  onLogin: (email: string, password: string, remember: boolean) => Promise<void>;
  onResumeAccount?: (account: SavedLoginAccount) => void;
  onRemoveAccount?: (email: string) => void;
  onNavigate: (page: PageId) => void;
}

/** Halaman Masuk terpisah dengan riwayat akun perangkat & pengalihan rute pintar. */
export function LoginPage({
  manifest,
  initialEmail = '',
  redirectTarget = null,
  savedAccounts = [],
  busy = false,
  error = '',
  onLogin,
  onResumeAccount,
  onRemoveAccount,
  onNavigate,
}: LoginPageProps) {
  const [email, setEmail] = useState(initialEmail || savedAccounts[0]?.email || '');
  const [password, setPassword] = useState('');
  const [showPass, setShowPass] = useState(false);
  const [rememberMe, setRememberMe] = useState(true);
  const [pickedHint, setPickedHint] = useState('');
  const passInputRef = useRef<HTMLInputElement | null>(null);

  useEffect(() => {
    if (initialEmail) {
      setEmail(initialEmail);
      setPickedHint('');
    }
  }, [initialEmail]);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    await onLogin(email.trim(), password, rememberMe);
  };

  const handlePickSaved = (acc: SavedLoginAccount) => {
    if (acc.token && onResumeAccount) {
      onResumeAccount(acc);
      return;
    }
    setEmail(acc.email);
    setPassword('');
    setPickedHint(`Email ${acc.email} dipilih — masukkan kata sandi untuk masuk.`);
    window.setTimeout(() => passInputRef.current?.focus(), 40);
  };

  return (
    <section className="auth-split page-enter" aria-label="Halaman Masuk Akun">
      <AuthShowcasePanel variant="login" manifest={manifest} onNavigate={onNavigate} />

      <div className="auth-form-card">
        <div className="stack" style={{ gap: 8 }}>
          <div className="row between" style={{ gap: 8 }}>
            <span className="pill pill-info">
              <ShieldCheck size={14} /> Masuk Terproteksi RBAC
            </span>
            {redirectTarget && (
              <span className="pill pill-warn">
                Akan lanjut ke {redirectTarget === 'admin' ? 'Admin Studio' : 'Portal'}
              </span>
            )}
          </div>
          <h2 className="auth-form-title">Selamat Datang Kembali</h2>
          <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
            Masuk dengan akun Customer, Programmer, atau Super Admin JWS Al-JANNAH.
          </p>
        </div>

        {savedAccounts.length > 0 && (
          <div className="saved-history-box" aria-label="Riwayat Akun Tersimpan">
            <div className="row between" style={{ marginBottom: 8 }}>
              <span className="saved-history-label">
                <History size={14} /> Riwayat Akun Perangkat Ini
              </span>
              <span className="muted" style={{ fontSize: '0.73rem' }}>
                {savedAccounts.length} tersimpan
              </span>
            </div>
            <div className="saved-history-list">
              {savedAccounts.map((acc) => (
                <div
                  key={acc.email}
                  role="button"
                  tabIndex={0}
                  className={`saved-account-card ${
                    email.trim().toLowerCase() === acc.email.toLowerCase() ? 'selected' : ''
                  }`}
                  onClick={() => handlePickSaved(acc)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' || e.key === ' ') {
                      e.preventDefault();
                      handlePickSaved(acc);
                    }
                  }}
                >
                  <div className="account-avatar sm">
                    {(acc.name || acc.email).slice(0, 2).toUpperCase()}
                  </div>
                  <div className="saved-account-meta">
                    <strong>{acc.name || acc.email}</strong>
                    <span>
                      {acc.email} &bull; {acc.role}
                    </span>
                  </div>
                  <span className={`pill ${acc.token ? 'pill-success' : 'pill-info'}`}>
                    {acc.token ? '1-Klik Masuk' : 'Pilih'}
                  </span>
                  {onRemoveAccount && (
                    <button
                      type="button"
                      className="saved-account-del"
                      title={`Hapus ${acc.email} dari riwayat`}
                      aria-label={`Hapus ${acc.email}`}
                      onClick={(e) => {
                        e.stopPropagation();
                        onRemoveAccount(acc.email);
                      }}
                    >
                      <Trash2 size={14} />
                    </button>
                  )}
                </div>
              ))}
            </div>
          </div>
        )}

        <form onSubmit={handleSubmit} className="stack" style={{ gap: 15 }}>
          <div className="field">
            <label htmlFor="login-email">Alamat Email</label>
            <div className="input-wrap">
              <Mail size={16} className="input-icon-left" />
              <input
                id="login-email"
                className="input input-with-left"
                type="email"
                autoComplete="email"
                value={email}
                onChange={(e) => {
                  setEmail(e.target.value);
                  setPickedHint('');
                }}
                placeholder="nama@masjid.id"
                required
              />
            </div>
          </div>

          <div className="field">
            <label htmlFor="login-pass">Kata Sandi</label>
            <div className="input-wrap">
              <Lock size={16} className="input-icon-left" />
              <input
                ref={passInputRef}
                id="login-pass"
                className="input input-with-left input-with-right"
                type={showPass ? 'text' : 'password'}
                autoComplete="current-password"
                value={password}
                onChange={(e) => setPassword(e.target.value)}
                placeholder="Masukkan kata sandi"
                minLength={6}
                required
              />
              <button
                type="button"
                className="input-icon-right"
                onClick={() => setShowPass((v) => !v)}
                aria-label={showPass ? 'Sembunyikan kata sandi' : 'Tampilkan kata sandi'}
              >
                {showPass ? <EyeOff size={16} /> : <Eye size={16} />}
              </button>
            </div>
          </div>

          <label className="remember-check">
            <input
              type="checkbox"
              checked={rememberMe}
              onChange={(e) => setRememberMe(e.target.checked)}
            />
            <span className="remember-box" aria-hidden="true">
              {rememberMe && <Check size={12} />}
            </span>
            <span>Simpan sesi &amp; riwayat akun di perangkat ini</span>
          </label>

          {pickedHint && !error && (
            <div className="alert" style={{ color: 'var(--info)', fontSize: '0.84rem' }}>
              {pickedHint}
            </div>
          )}

          {error && (
            <div className="auth-error" role="alert">
              <AlertCircle size={16} style={{ flexShrink: 0 }} />
              <span>{error}</span>
            </div>
          )}

          <button type="submit" className="btn btn-primary auth-submit-btn" disabled={busy}>
            <LogIn size={17} />
            <span>{busy ? 'Memverifikasi Akun...' : 'Masuk ke Portal'}</span>
            <ArrowRight size={16} />
          </button>
        </form>

        <div className="auth-alt-box">
          <span>Belum punya akun JWS Al-JANNAH?</span>
          <button
            type="button"
            className="auth-inline-link"
            onClick={() => onNavigate('register')}
          >
            <UserPlus size={15} /> Daftar Akun Baru
          </button>
        </div>
      </div>
    </section>
  );
}
