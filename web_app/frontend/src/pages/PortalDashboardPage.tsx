import { ArrowRight, KeyRound, LogIn, UserPlus } from 'lucide-react';
import type { PortalUser } from '@jws/shared';
import type { PublicManifest } from '../api';
import { PortalWorkspaceTab } from '../components/PortalWorkspaceTab';
import type { PageId } from '../router';

interface PortalDashboardPageProps {
  manifest: PublicManifest;
  token: string | null;
  user: PortalUser | null;
  onLogout: () => void;
  onRefreshManifest: () => Promise<void>;
  onNavigate: (page: PageId, nextTarget?: PageId | null) => void;
}

/** Halaman Portal Perangkat, Lisensi & Konfigurasi Jarak Jauh dengan route guard ke /login. */
export function PortalDashboardPage({
  manifest,
  token,
  user,
  onLogout,
  onRefreshManifest,
  onNavigate,
}: PortalDashboardPageProps) {
  if (!token || !user) {
    return (
      <section className="card stack guard-card page-enter">
        <div className="row">
          <div className="feature-icon-pill">
            <KeyRound size={20} />
          </div>
          <div>
            <h2 style={{ margin: 0 }}>Masuk Diperlukan untuk Membuka Portal</h2>
            <p className="muted" style={{ margin: '4px 0 0' }}>
              Halaman Login dan Daftar kini terpisah agar akses lebih fokus dan cepat.
            </p>
          </div>
        </div>
        <div className="row">
          <button
            type="button"
            className="btn btn-primary"
            onClick={() => onNavigate('login', 'portal')}
          >
            <LogIn size={16} /> Masuk Akun <ArrowRight size={15} />
          </button>
          <button
            type="button"
            className="btn"
            onClick={() => onNavigate('register', 'portal')}
          >
            <UserPlus size={16} /> Daftar Customer Baru
          </button>
        </div>
      </section>
    );
  }

  return (
    <div className="page-enter">
      <PortalWorkspaceTab
        manifest={manifest}
        token={token}
        user={user}
        onLogout={onLogout}
        onRefreshManifest={onRefreshManifest}
      />
    </div>
  );
}
