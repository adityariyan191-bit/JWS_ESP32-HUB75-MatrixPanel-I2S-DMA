import { useEffect, useRef, useState } from 'react';
import {
  AlertCircle,
  ArrowRight,
  Check,
  Cpu,
  Download,
  Eye,
  EyeOff,
  History,
  KeyRound,
  Lock,
  Mail,
  ShieldCheck,
  Sliders,
  Smartphone,
  Trash2,
  User,
} from 'lucide-react';
import {
  formatBytes,
  formatWaktuRilis,
  type PublicManifest,
  type SavedLoginAccount,
} from '../api';

interface AuthPortalViewProps {
  mode: 'portal' | 'admin';
  manifest: PublicManifest;
  initialEmail?: string;
  initialAuthTab?: 'login' | 'register';
  authIntentSeq?: number;
  savedAccounts?: SavedLoginAccount[];
  onResumeAccount?: (account: SavedLoginAccount) => void;
  onRemoveAccount?: (email: string) => void;
  busy?: boolean;
  error?: string;
  onLogin: (email: string, password: string, remember?: boolean) => Promise<void>;
  onRegister?: (name: string, email: string, password: string, remember?: boolean) => Promise<void>;
}

/** Tampilan login split-screen profesional responsif untuk Portal & Super Admin Studio. */
export function AuthPortalView({
  mode,
  manifest,
  initialEmail = '',
  initialAuthTab = 'login',
  authIntentSeq = 0,
  savedAccounts = [],
  onResumeAccount,
  onRemoveAccount,
  busy = false,
  error = '',
  onLogin,
  onRegister,
}: AuthPortalViewProps) {
  const isPortal = mode === 'portal';
  const [authTab, setAuthTab] = useState<'login' | 'register'>(initialAuthTab);
  const [name, setName] = useState('');
  const [email, setEmail] = useState(
    initialEmail || savedAccounts[0]?.email || '',
  );
  const [password, setPassword] = useState('');
  const [showPass, setShowPass] = useState(false);
  const [rememberMe, setRememberMe] = useState(true);
  const [pickedHint, setPickedHint] = useState('');
  const passInputRef = useRef<HTMLInputElement | null>(null);

  useEffect(() => {
    setAuthTab(initialAuthTab);
  }, [initialAuthTab, authIntentSeq]);

  useEffect(() => {
    if (initialEmail) {
      setEmail(initialEmail);
      setPickedHint('');
    }
  }, [initialEmail, authIntentSeq]);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (isPortal && authTab === 'register' && onRegister) {
      await onRegister(name, email, password, rememberMe);
    } else {
      await onLogin(email, password, rememberMe);
    }
  };

  const handlePickSavedAccount = (acc: SavedLoginAccount) => {
    if (acc.token && onResumeAccount) {
      onResumeAccount(acc);
      return;
    }
    setAuthTab('login');
    setEmail(acc.email);
    setPassword('');
    setPickedHint(`Email ${acc.email} dipilih — masukkan kata sandi untuk melanjutkan.`);
    window.setTimeout(() => passInputRef.current?.focus(), 40);
  };

  return (
    <section className="auth-split" aria-label={isPortal ? 'Portal Autentikasi' : 'Login Admin'}>
      {/* Panel Brand, Status Ekosistem, & Unduhan Publik */}
      <aside className="auth-showcase">
        <div className="stack" style={{ gap: 18 }}>
          <div className="row between">
            <div className="row" style={{ gap: 10 }}>
              <div className="brand-badge">
                <Cpu size={20} />
              </div>
              <div>
                <div style={{ fontWeight: 800, fontSize: '1.02rem', color: '#f8fafc' }}>
                  JWS Al-JANNAH Cloud
                </div>
                <div style={{ fontSize: '0.78rem', color: '#94a3b8' }}>
                  {manifest.domain.domain || 'jws.aljannah.my.id'}
                </div>
              </div>
            </div>
            <span className="auth-badge-dark">Protokol {manifest.protocolVersion}</span>
          </div>

          <div className="stack" style={{ gap: 8 }}>
            <h1 className="auth-showcase-title">
              {isPortal
                ? 'Kendali Penuh Armada JWS & Pembaruan OTA'
                : 'Konsol Pusat Rilis Firmware & Manajemen Armada'}
            </h1>
            <p className="auth-showcase-sub">
              {isPortal
                ? 'Kelola aktivasi lisensi perangkat, antrekan templat jws_config.json ke Mode STA, serta unduh firmware terverifikasi SHA-256 dari satu portal.'
                : 'Otorisasi persetujuan firmware DRAFT ke PUBLISHED, kelola kuota lisensi HMAC-SHA256, harga paket, serta sinkronisasi DNS Cloudflare.'}
            </p>
          </div>

          <div className="auth-feature-list">
            <div className="auth-feature-item">
              <div className="auth-feature-icon">
                <KeyRound size={17} />
              </div>
              <div>
                <strong>Lisensi Terikat Perangkat (HMAC-SHA256)</strong>
                <span>Aktivasi otomatis tanpa sentuh saat ESP32 masuk Mode STA.</span>
              </div>
            </div>
            <div className="auth-feature-item">
              <div className="auth-feature-icon">
                <Sliders size={17} />
              </div>
              <div>
                <strong>Setup 1-Langkah &amp; Pinout GPIO Kustom</strong>
                <span>Dukung PCB A–D, PCB Hijau default, maupun pemetaan GPIO bebas via JSON.</span>
              </div>
            </div>
          </div>
        </div>

        {/* Kartu Unduhan APK Publik di Panel Showcase Portal / Status Rilis Admin */}
        {isPortal ? (
          <div className="auth-download-dock">
            <div className="row between" style={{ gap: 8 }}>
              <div className="row" style={{ gap: 8 }}>
                <Smartphone size={18} color="#fdba21" />
                <strong style={{ color: '#f8fafc', fontSize: '0.94rem' }}>
                  Aplikasi Android Resmi (.apk)
                </strong>
              </div>
              <span className="auth-version-pill">
                {manifest.latestApp ? `v${manifest.latestApp.versionName}` : 'Belum Rilis'}
              </span>
            </div>

            {manifest.latestApp ? (
              <>
                <div style={{ fontSize: '0.8rem', color: '#cbd5e1' }}>
                  {formatBytes(manifest.latestApp.sizeBytes)} • Min FW{' '}
                  {manifest.latestApp.minFirmwareVersion} • SHA-256 terverifikasi
                </div>
                <div style={{ fontSize: '0.76rem', color: '#94a3b8' }}>
                  Dirilis: {formatWaktuRilis(manifest.latestApp.createdAt)}
                </div>
                <div className="row" style={{ gap: 8 }}>
                  <a
                    className="btn btn-primary"
                    href={`/api/public/download/app/${manifest.latestApp.id}`}
                    download={manifest.latestApp.fileName}
                  >
                    <Download size={15} /> Unduh APK v{manifest.latestApp.versionName}
                  </a>
                  <a
                    className="btn auth-btn-ghost"
                    href="/api/public/download/app/latest.apk"
                    download={manifest.latestApp.fileName}
                  >
                    Tautan Langsung
                  </a>
                </div>
              </>
            ) : (
              <div style={{ fontSize: '0.82rem', color: '#94a3b8' }}>
                Belum ada APK diterbitkan di repositori portal.
              </div>
            )}
          </div>
        ) : (
          <div className="auth-download-dock">
            <div className="row between" style={{ gap: 10 }}>
              <div>
                <div style={{ fontSize: '0.76rem', color: '#94a3b8' }}>Firmware Publik</div>
                <strong style={{ color: '#fdba21' }}>
                  {manifest.latestFirmware?.version || '-'}
                </strong>
                {manifest.latestFirmware && (
                  <div style={{ fontSize: '0.7rem', color: '#94a3b8' }}>
                    {formatWaktuRilis(
                      manifest.latestFirmware.publishedAt || manifest.latestFirmware.createdAt,
                    )}
                  </div>
                )}
              </div>
              <div>
                <div style={{ fontSize: '0.76rem', color: '#94a3b8' }}>APK Terbaru</div>
                <strong style={{ color: '#4ade80' }}>
                  {manifest.latestApp ? `v${manifest.latestApp.versionName}` : '-'}
                </strong>
                {manifest.latestApp && (
                  <div style={{ fontSize: '0.7rem', color: '#94a3b8' }}>
                    {formatWaktuRilis(manifest.latestApp.createdAt)}
                  </div>
                )}
              </div>
              <div>
                <div style={{ fontSize: '0.76rem', color: '#94a3b8' }}>Keamanan</div>
                <strong style={{ color: '#f8fafc' }}>RBAC + JWT</strong>
              </div>
            </div>
          </div>
        )}
      </aside>

      {/* Kartu Formulir Autentikasi Utama */}
      <div className="auth-form-card">
        <div className="stack" style={{ gap: 8 }}>
          <span className="pill pill-info" style={{ alignSelf: 'flex-start' }}>
            <ShieldCheck size={14} />
            {isPortal ? 'Akses Terproteksi RBAC' : 'Otorisasi Super Admin'}
          </span>
          <h2 className="auth-form-title">
            {isPortal
              ? authTab === 'login'
                ? 'Masuk ke Portal JWS'
                : 'Daftar Akun Customer'
              : 'Masuk Admin Studio'}
          </h2>
          <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
            {isPortal
              ? authTab === 'login'
                ? 'Gunakan email akun Portal Web (Customer, Programmer, atau Super Admin).'
                : 'Buat akun Customer untuk mendaftarkan Device_ID dan sinkronisasi jarak jauh.'
              : 'Masuk dengan kredensial Super Admin untuk mengelola rilis, lisensi, & server.'}
          </p>
        </div>

        {isPortal && onRegister && (
          <div className="auth-switch" role="tablist" aria-label="Mode Autentikasi">
            <button
              type="button"
              role="tab"
              aria-selected={authTab === 'login'}
              className={`auth-switch-btn ${authTab === 'login' ? 'active' : ''}`}
              onClick={() => {
                sessionStorage.setItem('jws_auth_tab', 'login');
                setAuthTab('login');
              }}
            >
              Masuk
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={authTab === 'register'}
              className={`auth-switch-btn ${authTab === 'register' ? 'active' : ''}`}
              onClick={() => {
                sessionStorage.setItem('jws_auth_tab', 'register');
                setAuthTab('register');
              }}
            >
              Daftar Akun
            </button>
          </div>
        )}

        {savedAccounts.length > 0 && authTab === 'login' && (
          <div className="saved-history-box" aria-label="Riwayat Login Tersimpan">
            <div className="row between" style={{ marginBottom: 8 }}>
              <span className="saved-history-label">
                <History size={14} /> Riwayat Login Perangkat Ini
              </span>
              <span className="muted" style={{ fontSize: '0.73rem' }}>
                {savedAccounts.length} akun tersimpan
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
                  onClick={() => handlePickSavedAccount(acc)}
                  onKeyDown={(e) => {
                    if (e.key === 'Enter' || e.key === ' ') {
                      e.preventDefault();
                      handlePickSavedAccount(acc);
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
                      title={`Hapus ${acc.email} dari riwayat perangkat`}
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

        <form onSubmit={handleSubmit} className="stack" style={{ gap: 16 }}>
          {isPortal && authTab === 'register' && (
            <div className="field">
              <label htmlFor="auth-name">Nama Lengkap / Masjid</label>
              <div className="input-wrap">
                <User size={16} className="input-icon-left" />
                <input
                  id="auth-name"
                  className="input input-with-left"
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  placeholder="Takmir Masjid Al-Jannah"
                  required
                />
              </div>
            </div>
          )}

          <div className="field">
            <label htmlFor={`auth-email-${mode}`}>Alamat Email</label>
            <div className="input-wrap">
              <Mail size={16} className="input-icon-left" />
              <input
                id={`auth-email-${mode}`}
                className="input input-with-left"
                type="email"
                autoComplete="email"
                value={email}
                onChange={(e) => {
                  setEmail(e.target.value);
                  setPickedHint('');
                }}
                placeholder={isPortal ? 'nama@masjid.id' : 'admin@aljannah.id'}
                required
              />
            </div>
          </div>

          <div className="field">
            <label htmlFor={`auth-pass-${mode}`}>Kata Sandi (min. 6 karakter)</label>
            <div className="input-wrap">
              <Lock size={16} className="input-icon-left" />
              <input
                ref={passInputRef}
                id={`auth-pass-${mode}`}
                className="input input-with-left input-with-right"
                type={showPass ? 'text' : 'password'}
                autoComplete={authTab === 'register' ? 'new-password' : 'current-password'}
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
            <span>
              {busy
                ? 'Memverifikasi...'
                : isPortal
                  ? authTab === 'login'
                    ? 'Masuk ke Portal'
                    : 'Buat Akun Customer'
                  : 'Masuk Super Admin'}
            </span>
            <ArrowRight size={17} />
          </button>
        </form>

        <div className="auth-foot-note">
          <ShieldCheck size={15} color="var(--success)" style={{ flexShrink: 0 }} />
          <span>
            Dilindungi pembatas laju login, enkripsi token JWT, &amp; pemisahan hak akses 3 peran.
          </span>
        </div>
      </div>
    </section>
  );
}
