import { useState } from 'react';
import {
  AlertCircle,
  ArrowRight,
  Check,
  Eye,
  EyeOff,
  Lock,
  LogIn,
  Mail,
  ShieldCheck,
  User,
  UserPlus,
} from 'lucide-react';
import type { PublicManifest } from '../api';
import { AuthShowcasePanel } from '../components/AuthShowcasePanel';
import type { PageId } from '../router';

interface RegisterPageProps {
  manifest: PublicManifest;
  busy?: boolean;
  error?: string;
  onRegister: (name: string, email: string, password: string, remember: boolean) => Promise<void>;
  onNavigate: (page: PageId) => void;
}

function hitungKekuatanSandi(pass: string): { skor: number; label: string; warna: string } {
  if (!pass) return { skor: 0, label: 'Minimal 6 karakter', warna: 'var(--muted)' };
  let skor = 0;
  if (pass.length >= 6) skor += 1;
  if (pass.length >= 10) skor += 1;
  if (/[A-Z]/.test(pass) && /[a-z]/.test(pass)) skor += 1;
  if (/[0-9]/.test(pass) || /[^A-Za-z0-9]/.test(pass)) skor += 1;

  if (skor <= 1) return { skor: 1, label: 'Lemah — tambahkan huruf besar & angka', warna: 'var(--danger)' };
  if (skor === 2) return { skor: 2, label: 'Cukup — bisa diperkuat dengan simbol', warna: 'var(--warning)' };
  if (skor === 3) return { skor: 3, label: 'Baik — sandi aman', warna: 'var(--info)' };
  return { skor: 4, label: 'Kuat — sangat aman', warna: 'var(--success)' };
}

/** Halaman Pendaftaran Akun Customer terpisah dengan meter kekuatan kata sandi real-time. */
export function RegisterPage({
  manifest,
  busy = false,
  error = '',
  onRegister,
  onNavigate,
}: RegisterPageProps) {
  const [name, setName] = useState('');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [showPass, setShowPass] = useState(false);
  const [rememberMe, setRememberMe] = useState(true);
  const [localErr, setLocalErr] = useState('');

  const kekuatan = hitungKekuatanSandi(password);
  const sandiCocok = confirmPassword.length === 0 || password === confirmPassword;
  const pesanError = localErr || error;

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setLocalErr('');
    if (password.length < 6) {
      setLocalErr('Kata sandi minimal 6 karakter.');
      return;
    }
    if (password !== confirmPassword) {
      setLocalErr('Konfirmasi kata sandi tidak sama dengan kata sandi.');
      return;
    }
    await onRegister(name.trim(), email.trim(), password, rememberMe);
  };

  return (
    <section className="auth-split page-enter" aria-label="Halaman Daftar Akun">
      <AuthShowcasePanel variant="register" manifest={manifest} onNavigate={onNavigate} />

      <div className="auth-form-card">
        <div className="stack" style={{ gap: 8 }}>
          <span className="pill pill-success" style={{ alignSelf: 'flex-start' }}>
            <UserPlus size={14} /> Akun Customer Portal
          </span>
          <h2 className="auth-form-title">Buat Akun JWS Al-JANNAH</h2>
          <p className="muted" style={{ margin: 0, fontSize: '0.9rem' }}>
            Daftarkan masjid Anda untuk aktivasi perangkat ECDSA, remote config STA, dan sinkronisasi OTA.
          </p>
        </div>

        <form onSubmit={handleSubmit} className="stack" style={{ gap: 14 }}>
          <div className="field">
            <label htmlFor="reg-name">Nama Lengkap / Masjid</label>
            <div className="input-wrap">
              <User size={16} className="input-icon-left" />
              <input
                id="reg-name"
                className="input input-with-left"
                value={name}
                onChange={(e) => setName(e.target.value)}
                placeholder="Takmir Masjid Al-Jannah"
                required
              />
            </div>
          </div>

          <div className="field">
            <label htmlFor="reg-email">Alamat Email</label>
            <div className="input-wrap">
              <Mail size={16} className="input-icon-left" />
              <input
                id="reg-email"
                className="input input-with-left"
                type="email"
                autoComplete="email"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                placeholder="takmir@masjid.id"
                required
              />
            </div>
          </div>

          <div className="field">
            <label htmlFor="reg-pass">Kata Sandi</label>
            <div className="input-wrap">
              <Lock size={16} className="input-icon-left" />
              <input
                id="reg-pass"
                className="input input-with-left input-with-right"
                type={showPass ? 'text' : 'password'}
                autoComplete="new-password"
                value={password}
                onChange={(e) => {
                  setPassword(e.target.value);
                  setLocalErr('');
                }}
                placeholder="Minimal 6 karakter"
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
            {/* Meter kekuatan sandi interaktif */}
            <div className="strength-meter" aria-label="Kekuatan kata sandi">
              {[1, 2, 3, 4].map((lvl) => (
                <span
                  key={lvl}
                  className="strength-bar"
                  style={{
                    background: kekuatan.skor >= lvl ? kekuatan.warna : 'var(--border)',
                  }}
                />
              ))}
            </div>
            <span className="muted" style={{ fontSize: '0.75rem', color: kekuatan.skor ? kekuatan.warna : undefined }}>
              {kekuatan.label}
            </span>
          </div>

          <div className="field">
            <label htmlFor="reg-confirm">Konfirmasi Kata Sandi</label>
            <div className="input-wrap">
              <ShieldCheck size={16} className="input-icon-left" />
              <input
                id="reg-confirm"
                className="input input-with-left"
                type={showPass ? 'text' : 'password'}
                autoComplete="new-password"
                value={confirmPassword}
                onChange={(e) => {
                  setConfirmPassword(e.target.value);
                  setLocalErr('');
                }}
                placeholder="Ulangi kata sandi"
                minLength={6}
                required
              />
            </div>
            {!sandiCocok && (
              <span style={{ fontSize: '0.76rem', color: 'var(--danger)', fontWeight: 600 }}>
                Kata sandi dan konfirmasi belum sama.
              </span>
            )}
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
            <span>Ingat akun dan langsung masuk setelah mendaftar</span>
          </label>

          {pesanError && (
            <div className="auth-error" role="alert">
              <AlertCircle size={16} style={{ flexShrink: 0 }} />
              <span>{pesanError}</span>
            </div>
          )}

          <button type="submit" className="btn btn-primary auth-submit-btn" disabled={busy}>
            <UserPlus size={17} />
            <span>{busy ? 'Mendaftarkan Akun...' : 'Buat Akun Sekarang'}</span>
            <ArrowRight size={16} />
          </button>
        </form>

        <div className="auth-alt-box">
          <span>Sudah memiliki akun portal?</span>
          <button
            type="button"
            className="auth-inline-link"
            onClick={() => onNavigate('login')}
          >
            <LogIn size={15} /> Masuk di Sini
          </button>
        </div>
      </div>
    </section>
  );
}
