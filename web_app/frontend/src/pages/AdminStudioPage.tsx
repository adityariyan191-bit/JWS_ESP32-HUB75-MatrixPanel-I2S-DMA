import { ArrowRight, LogIn, ShieldAlert } from 'lucide-react';
import type { PortalUser } from '@jws/shared';
import type { PublicManifest } from '../api';
import { AdminTab } from '../components/AdminTab';
import type { PageId } from '../router';

interface AdminStudioPageProps {
  manifest: PublicManifest;
  token: string | null;
  user: PortalUser | null;
  onLogout: () => void;
  onRefresh: () => Promise<void>;
  onNavigate: (page: PageId, nextTarget?: PageId | null) => void;
}

/** Halaman Super Admin Studio dengan penjagaan otorisasi terpisah dari form login. */
export function AdminStudioPage({
  manifest,
  token,
  user,
  onLogout,
  onRefresh,
  onNavigate,
}: AdminStudioPageProps) {
  if (!token || !user) {
    return (
      <section className="card stack guard-card page-enter">
        <div className="row">
          <div className="feature-icon-pill">
            <ShieldAlert size={20} />
          </div>
          <div>
            <h2 style={{ margin: 0 }}>Otorisasi Super Admin Diperlukan</h2>
            <p className="muted" style={{ margin: '4px 0 0' }}>
              Silakan masuk melalui halaman Login dengan akun Super Admin untuk membuka konsol.
            </p>
          </div>
        </div>
        <div className="row">
          <button
            type="button"
            className="btn btn-primary"
            onClick={() => onNavigate('login', 'admin')}
          >
            <LogIn size={16} /> Masuk Super Admin <ArrowRight size={15} />
          </button>
          <button type="button" className="btn" onClick={() => onNavigate('landing')}>
            Kembali ke Beranda
          </button>
        </div>
      </section>
    );
  }

  return (
    <div className="page-enter">
      <AdminTab
        manifest={manifest}
        token={token}
        user={user}
        onLogout={onLogout}
        onRefresh={onRefresh}
      />
    </div>
  );
}
