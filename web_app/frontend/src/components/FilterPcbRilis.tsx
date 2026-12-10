import {
  PCB_TARGET_LIST,
  PCB_TARGET_META,
  normalizePcbType,
  type FirmwareRelease,
  type PcbTargetKey,
} from '@jws/shared';
import type { PublicManifest } from '../api';

export type FilterPcbPilihan = 'semua' | PcbTargetKey;

const GAYA_BADGE_PCB: Record<PcbTargetKey, string> = {
  all: 'pill-info',
  '1': 'pill-danger',
  '2': 'pill-success',
  '3': 'pill-warn',
  '4': 'pill-info',
};

/** Lencana target PCB pada kartu rilis firmware. */
export function BadgeTargetPcb({ pcbType }: { pcbType?: string | number | null }) {
  const key = normalizePcbType(pcbType);
  const meta = PCB_TARGET_META[key];
  return (
    <span className={`pill ${GAYA_BADGE_PCB[key]}`} title={meta.hint}>
      {meta.label}
    </span>
  );
}

interface FilterTabsProps {
  selected: FilterPcbPilihan;
  onSelect: (next: FilterPcbPilihan) => void;
  firmwares: Array<{ pcbType: string }>;
}

/** Bar tab penyaring daftar rilis firmware per tipe PCB secara terpisah. */
export function FilterPcbTabs({ selected, onSelect, firmwares }: FilterTabsProps) {
  const counts: Record<FilterPcbPilihan, number> = {
    semua: firmwares.length,
    all: 0,
    '1': 0,
    '2': 0,
    '3': 0,
    '4': 0,
  };
  for (const fw of firmwares) {
    counts[normalizePcbType(fw.pcbType)] += 1;
  }

  const tabs: Array<{ key: FilterPcbPilihan; label: string }> = [
    { key: 'semua', label: 'Semua Rilis' },
    { key: '1', label: 'PCB A (Microten)' },
    { key: '2', label: 'PCB B (Hijau)' },
    { key: '3', label: 'PCB C' },
    { key: '4', label: 'PCB D' },
    { key: 'all', label: 'Universal' },
  ];

  return (
    <div className="row" style={{ flexWrap: 'wrap', gap: 6 }}>
      {tabs.map((item) => (
        <button
          key={item.key}
          type="button"
          className={`tab-btn ${selected === item.key ? 'active' : ''}`}
          style={{ padding: '6px 11px', fontSize: '0.82rem' }}
          onClick={() => onSelect(item.key)}
        >
          <span>{item.label}</span>
          <span style={{ opacity: 0.78 }}>({counts[item.key]})</span>
        </button>
      ))}
    </div>
  );
}

interface RingkasanProps {
  manifest: PublicManifest;
  selected?: FilterPcbPilihan;
  onSelect?: (next: FilterPcbPilihan) => void;
}

/** Kartu ringkasan versi firmware aktif terbaru per target PCB agar operator tidak salah unggah/pilih. */
export function RingkasanRilisPcb({ manifest, selected, onSelect }: RingkasanProps) {
  const map = manifest.latestFirmwareByPcb;
  const urutan: PcbTargetKey[] = ['1', '2', '3', '4', 'all'];

  return (
    <div
      style={{
        display: 'grid',
        gridTemplateColumns: 'repeat(auto-fit, minmax(min(100%, 150px), 1fr))',
        gap: 10,
      }}
    >
      {urutan.map((pcbKey) => {
        const meta = PCB_TARGET_META[pcbKey];
        const fw =
          map?.[pcbKey] ??
          manifest.firmwares.find((f) => normalizePcbType(f.pcbType) === pcbKey) ??
          null;
        const khususPcb = fw && normalizePcbType(fw.pcbType) === pcbKey;
        const aktif = selected === pcbKey;

        return (
          <button
            key={pcbKey}
            type="button"
            className="stat-chip stack"
            onClick={onSelect ? () => onSelect(aktif ? 'semua' : pcbKey) : undefined}
            style={{
              gap: 4,
              textAlign: 'left',
              cursor: onSelect ? 'pointer' : 'default',
              border: aktif ? '1.5px solid var(--primary)' : '1px solid var(--border)',
              background: aktif
                ? 'color-mix(in srgb, var(--primary) 12%, var(--surface))'
                : undefined,
            }}
            title={meta.hint}
          >
            <div className="row between" style={{ gap: 6 }}>
              <span style={{ fontSize: '0.78rem', fontWeight: 700 }}>{meta.label}</span>
              <span
                className={`pill ${fw ? (khususPcb ? GAYA_BADGE_PCB[pcbKey] : 'pill-info') : 'pill-warn'}`}
                style={{ fontSize: '0.68rem', padding: '2px 7px' }}
              >
                {fw ? (khususPcb ? 'Khusus' : 'Universal') : 'Kosong'}
              </span>
            </div>
            <strong className="mono" style={{ fontSize: '0.96rem' }}>
              {fw ? `${fw.version} (#${fw.versionCode})` : 'Belum rilis'}
            </strong>
            <span className="muted" style={{ fontSize: '0.72rem', lineHeight: 1.3 }}>
              {meta.hint}
            </span>
          </button>
        );
      })}
    </div>
  );
}

/** Menyaring array rilis firmware berdasarkan tab PCB terpilih. */
export function filterFirmwaresByPcb<T extends FirmwareRelease>(
  firmwares: T[],
  filter: FilterPcbPilihan,
): T[] {
  if (filter === 'semua') return firmwares;
  return firmwares.filter((f) => normalizePcbType(f.pcbType) === filter);
}

export { PCB_TARGET_LIST, PCB_TARGET_META, normalizePcbType };
