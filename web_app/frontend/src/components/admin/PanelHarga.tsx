// Panel pengaturan katalog harga paket JWS dan modul tambahan
import { useEffect, useState } from 'react';
import type { JwsModuleAddon, JwsPackageItem } from '@jws/shared';
import { Plus, Save, Trash2 } from 'lucide-react';
import { portalApi } from '../../api';

interface Props {
  token: string;
  initialPackages: JwsPackageItem[];
  initialModules: JwsModuleAddon[];
  onRefresh: () => Promise<void>;
  onToast: (pesan: string) => void;
  onError?: (pesan: string) => void;
}

export function PanelHarga({
  token,
  initialPackages,
  initialModules,
  onRefresh,
  onToast,
  onError,
}: Props) {
  const [packages, setPackages] = useState<JwsPackageItem[]>(initialPackages);
  const [modules, setModules] = useState<JwsModuleAddon[]>(initialModules);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    setPackages(initialPackages);
    setModules(initialModules);
  }, [initialPackages, initialModules]);

  return (
    <div className="card stack">
      <div className="row between">
        <h3 style={{ margin: 0 }}>Pengaturan Harga Paket JWS &amp; Modul</h3>
        <button
          type="button"
          className="btn btn-primary"
          disabled={busy}
          onClick={async () => {
            setBusy(true);
            onError?.('');
            try {
              await portalApi.savePricing(token, packages, modules);
              onToast('Harga paket dan modul diperbarui');
              await onRefresh();
            } catch (err) {
              onError?.(err instanceof Error ? err.message : 'Gagal menyimpan daftar harga');
            } finally {
              setBusy(false);
            }
          }}
        >
          <Save size={16} /> Simpan Semua Harga
        </button>
      </div>
      <h4>Paket Utama</h4>
      {packages.map((pkg, idx) => (
        <div key={pkg.id} className="admin-price-row">
          <div className="field">
            <label>Nama Paket ({pkg.id})</label>
            <input
              className="input"
              value={pkg.name}
              onChange={(e) => {
                const next = [...packages];
                next[idx] = { ...pkg, name: e.target.value };
                setPackages(next);
              }}
            />
          </div>
          <div className="field">
            <label>Harga Dasar (Rp)</label>
            <input
              className="input"
              type="number"
              value={pkg.basePriceIdr}
              onChange={(e) => {
                const next = [...packages];
                next[idx] = { ...pkg, basePriceIdr: Number(e.target.value) || 0 };
                setPackages(next);
              }}
            />
          </div>
          <div className="field">
            <label>Extra Panel / Unit (Rp)</label>
            <input
              className="input"
              type="number"
              value={pkg.pricePerExtraPanelIdr}
              onChange={(e) => {
                const next = [...packages];
                next[idx] = { ...pkg, pricePerExtraPanelIdr: Number(e.target.value) || 0 };
                setPackages(next);
              }}
            />
          </div>
        </div>
      ))}
      <div className="row between">
        <h4>Modul Tambahan</h4>
        <button
          type="button"
          className="btn"
          onClick={() =>
            setModules((prev) => [
              ...prev,
              {
                id: `mod-${Date.now()}`,
                name: 'Modul Baru',
                category: 'hardware',
                description: 'Deskripsi modul tambahan',
                priceIdr: 100000,
                active: true,
              },
            ])
          }
        >
          <Plus size={16} /> Tambah Modul
        </button>
      </div>
      {modules.map((mod, idx) => (
        <div key={mod.id} className="admin-price-row">
          <div className="field">
            <label>Nama Modul</label>
            <input
              className="input"
              value={mod.name}
              onChange={(e) => {
                const next = [...modules];
                next[idx] = { ...mod, name: e.target.value };
                setModules(next);
              }}
            />
          </div>
          <div className="field">
            <label>Harga Modul (Rp)</label>
            <input
              className="input"
              type="number"
              value={mod.priceIdr}
              onChange={(e) => {
                const next = [...modules];
                next[idx] = { ...mod, priceIdr: Number(e.target.value) || 0 };
                setModules(next);
              }}
            />
          </div>
          <div className="field" style={{ justifyContent: 'flex-end' }}>
            <label>Aksi</label>
            <button
              type="button"
              className="btn btn-danger"
              onClick={() => setModules((prev) => prev.filter((m) => m.id !== mod.id))}
            >
              <Trash2 size={15} /> Hapus
            </button>
          </div>
        </div>
      ))}
    </div>
  );
}
