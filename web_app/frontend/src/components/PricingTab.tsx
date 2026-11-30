import { useState } from 'react';
import type { JwsModuleAddon, JwsPackageItem } from '@jws/shared';
import { Check, Minus, Plus, ShoppingBag } from 'lucide-react';
import { formatIdr, portalApi } from '../api';

interface Props {
  packages: JwsPackageItem[];
  modules: JwsModuleAddon[];
}

export function PricingTab({ packages, modules }: Props) {
  const [selectedPkgId, setSelectedPkgId] = useState<string>(packages[1]?.id || packages[0]?.id || '');
  const selectedPkg = packages.find((p) => p.id === selectedPkgId) || packages[0];

  const [panelCount, setPanelCount] = useState<number>(selectedPkg?.defaultPanelCount || 2);
  const [selectedMods, setSelectedMods] = useState<string[]>(['mod-dfplayer', 'mod-rtc-ds3231']);

  const [customerName, setCustomerName] = useState('');
  const [mosqueName, setMosqueName] = useState('');
  const [phone, setPhone] = useState('');
  const [notes, setNotes] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [message, setMessage] = useState<{ ok: boolean; text: string } | null>(null);

  if (!selectedPkg) {
    return <div className="card">Belum ada paket JWS tersedia.</div>;
  }

  const extraPanels = Math.max(0, panelCount - selectedPkg.defaultPanelCount);
  const modulesTotal = modules
    .filter((m) => selectedMods.includes(m.id))
    .reduce((sum, m) => sum + m.priceIdr, 0);
  const totalIdr =
    selectedPkg.basePriceIdr + extraPanels * selectedPkg.pricePerExtraPanelIdr + modulesTotal;

  const toggleMod = (id: string) => {
    setSelectedMods((prev) =>
      prev.includes(id) ? prev.filter((item) => item !== id) : [...prev, id],
    );
  };

  const handleOrder = async (e: React.FormEvent) => {
    e.preventDefault();
    setSubmitting(true);
    setMessage(null);
    try {
      const { order } = await portalApi.submitOrder({
        customerName,
        mosqueName,
        phone,
        packageId: selectedPkg.id,
        panelCount,
        moduleIds: selectedMods,
        notes,
      });
      setMessage({
        ok: true,
        text: `Pesanan ${order.id} diterima! Total estimasi ${formatIdr(order.totalPriceIdr)}.`,
      });
      setCustomerName('');
      setMosqueName('');
      setPhone('');
      setNotes('');
    } catch (err) {
      setMessage({ ok: false, text: err instanceof Error ? err.message : 'Gagal mengirim pesanan' });
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="stack">
      <div className="card">
        <h2 style={{ marginTop: 0 }}>1. Pilih Paket Panel LED JWS</h2>
        <div className="grid-3">
          {packages.map((pkg) => {
            const active = pkg.id === selectedPkg.id;
            return (
              <div
                key={pkg.id}
                className="card"
                onClick={() => {
                  setSelectedPkgId(pkg.id);
                  setPanelCount(pkg.defaultPanelCount);
                }}
                style={{
                  cursor: 'pointer',
                  borderColor: active ? 'var(--primary)' : 'var(--border)',
                  borderWidth: active ? 2 : 1,
                }}
              >
                <div className="row between">
                  <strong>{pkg.name}</strong>
                  {pkg.popular && <span className="pill pill-warn">Populer</span>}
                </div>
                <p className="muted" style={{ fontSize: '0.85rem' }}>
                  {pkg.panelSpec}
                </p>
                <div style={{ fontSize: '1.35rem', fontWeight: 800, margin: '8px 0' }}>
                  {formatIdr(pkg.basePriceIdr)}
                </div>
                <p style={{ fontSize: '0.86rem' }}>{pkg.description}</p>
                <ul style={{ paddingLeft: 18, margin: '8px 0 0', fontSize: '0.83rem' }}>
                  {pkg.features.map((f) => (
                    <li key={f}>{f}</li>
                  ))}
                </ul>
              </div>
            );
          })}
        </div>
      </div>

      <div className="grid-2">
        <div className="card">
          <h2 style={{ marginTop: 0 }}>2. Kustomisasi Panel &amp; Modul Tambahan</h2>
          <div className="row between" style={{ marginBottom: 14 }}>
            <div>
              <strong>Jumlah Panel Disambung (Chain)</strong>
              <div className="muted" style={{ fontSize: '0.83rem' }}>
                Default {selectedPkg.defaultPanelCount} panel • Tambahan{' '}
                {formatIdr(selectedPkg.pricePerExtraPanelIdr)}/panel
              </div>
            </div>
            <div className="row">
              <button
                type="button"
                className="btn"
                onClick={() => setPanelCount((c) => Math.max(1, c - 1))}
              >
                <Minus size={16} />
              </button>
              <strong style={{ minWidth: 28, textAlign: 'center' }}>{panelCount}</strong>
              <button
                type="button"
                className="btn"
                onClick={() => setPanelCount((c) => Math.min(8, c + 1))}
              >
                <Plus size={16} />
              </button>
            </div>
          </div>

          <div className="stack">
            {modules.map((mod) => {
              const checked = selectedMods.includes(mod.id);
              return (
                <div
                  key={mod.id}
                  onClick={() => toggleMod(mod.id)}
                  style={{
                    padding: 12,
                    borderRadius: 10,
                    border: `1px solid ${checked ? 'var(--primary)' : 'var(--border)'}`,
                    cursor: 'pointer',
                    display: 'flex',
                    alignItems: 'center',
                    justifyContent: 'space-between',
                    gap: 10,
                  }}
                >
                  <div>
                    <div style={{ fontWeight: 700 }}>{mod.name}</div>
                    <div className="muted" style={{ fontSize: '0.82rem' }}>
                      {mod.description}
                    </div>
                  </div>
                  <div className="row" style={{ flexShrink: 0 }}>
                    <strong>{formatIdr(mod.priceIdr)}</strong>
                    {checked && <Check size={18} color="var(--success)" />}
                  </div>
                </div>
              );
            })}
          </div>
        </div>

        <div className="card">
          <h2 style={{ marginTop: 0 }}>3. Ringkasan Biaya &amp; Pemesanan</h2>
          <div className="stack" style={{ marginBottom: 16 }}>
            <div className="row between">
              <span>{selectedPkg.name}</span>
              <strong>{formatIdr(selectedPkg.basePriceIdr)}</strong>
            </div>
            {extraPanels > 0 && (
              <div className="row between">
                <span>Tambahan {extraPanels} Panel</span>
                <strong>{formatIdr(extraPanels * selectedPkg.pricePerExtraPanelIdr)}</strong>
              </div>
            )}
            <div className="row between">
              <span>Modul Tambahan ({selectedMods.length} dipilih)</span>
              <strong>{formatIdr(modulesTotal)}</strong>
            </div>
            <hr style={{ width: '100%', borderColor: 'var(--border)' }} />
            <div className="row between" style={{ fontSize: '1.25rem' }}>
              <strong>Total Estimasi</strong>
              <strong style={{ color: 'var(--warning)' }}>{formatIdr(totalIdr)}</strong>
            </div>
          </div>

          <form onSubmit={handleOrder}>
            <div className="field">
              <label>Nama Pemesan / Takmir</label>
              <input
                className="input"
                required
                value={customerName}
                onChange={(e) => setCustomerName(e.target.value)}
                placeholder="Contoh: Ust. Ahmad"
              />
            </div>
            <div className="field">
              <label>Nama Masjid / Mushola</label>
              <input
                className="input"
                value={mosqueName}
                onChange={(e) => setMosqueName(e.target.value)}
                placeholder="Masjid Al-Barokah"
              />
            </div>
            <div className="field">
              <label>No. WhatsApp</label>
              <input
                className="input"
                required
                value={phone}
                onChange={(e) => setPhone(e.target.value)}
                placeholder="0812xxxxxxxx"
              />
            </div>
            <div className="field">
              <label>Catatan Tambahan</label>
              <textarea
                className="textarea"
                rows={2}
                value={notes}
                onChange={(e) => setNotes(e.target.value)}
                placeholder="Ukuran dinding, warna frame, atau request khusus..."
              />
            </div>
            {message && (
              <div
                className="alert"
                style={{
                  marginBottom: 12,
                  color: message.ok ? 'var(--success)' : 'var(--danger)',
                }}
              >
                {message.text}
              </div>
            )}
            <button type="submit" className="btn btn-primary" style={{ width: '100%' }} disabled={submitting}>
              <ShoppingBag size={18} />
              {submitting ? 'Mengirim...' : 'Kirim Permintaan Pembelian'}
            </button>
          </form>
        </div>
      </div>
    </div>
  );
}
