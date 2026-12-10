import { useEffect, useState } from 'react';
import { BellRing } from 'lucide-react';

const PREVIEW_COLORS = [
  { label: 'Kuning', value: '#facc15' },
  { label: 'Hijau', value: '#22c55e' },
  { label: 'Merah', value: '#ef4444' },
  { label: 'Cyan', value: '#22d3ee' },
  { label: 'Putih', value: '#f8fafc' },
];

type SimMode = 'klasik' | 'countdown' | 'multi' | 'malam' | 'iqomah';

const SIM_MODES: Array<{ id: SimMode; label: string; tag: string }> = [
  { id: 'klasik', label: 'Mode 0 Klasik', tag: '128×32 px' },
  { id: 'countdown', label: 'Mode 1 Countdown', tag: 'Hitung Mundur' },
  { id: 'multi', label: 'Mode 2 Multi', tag: 'Ringkas 2 Kolom' },
  { id: 'malam', label: 'Mode 4 Malam', tag: 'Minimalis Hemat Daya' },
  { id: 'iqomah', label: 'Simulasi Iqomah', tag: 'Muadzin Timer' },
];

/** Komponen bezel simulator LED terisolasi agar timer 1 detik tidak me-render ulang seluruh LandingPage. */
export function LedSimulatorBezel() {
  const [now, setNow] = useState<Date>(() => new Date());
  const [demoText, setDemoText] = useState(
    'SELAMAT DATANG DI MASJID JWS AL-JANNAH — LURUSKAN DAN RAPATKAN SHAF',
  );
  const [ledColor, setLedColor] = useState('#facc15');
  const [simMode, setSimMode] = useState<SimMode>('klasik');
  const [iqomahSec, setIqomahSec] = useState(418);

  useEffect(() => {
    const id = window.setInterval(() => {
      setNow(new Date());
      if (simMode === 'iqomah') {
        setIqomahSec((s) => (s > 1 ? s - 1 : 480));
      }
    }, 1000);
    return () => window.clearInterval(id);
  }, [simMode]);

  const clockStr = now.toLocaleTimeString('id-ID', {
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hour12: false,
  });

  const dateStr = now.toLocaleDateString('id-ID', {
    weekday: 'long',
    day: 'numeric',
    month: 'short',
    year: 'numeric',
  });

  const iqMin = String(Math.floor(iqomahSec / 60)).padStart(2, '0');
  const iqDet = String(iqomahSec % 60).padStart(2, '0');
  const simInfo = SIM_MODES.find((m) => m.id === simMode) || SIM_MODES[0];

  return (
    <div className="led-bezel">
      <div className="row between" style={{ gap: 8, fontSize: '0.78rem' }}>
        <span style={{ color: '#fdba21', fontWeight: 700 }}>SIMULATOR LIVE PANEL P5 RGB</span>
        <span
          className="pill"
          style={{ color: '#38bdf8', borderColor: '#38bdf844', fontSize: '0.72rem' }}
        >
          {simInfo.tag}
        </span>
      </div>

      <div className="sim-mode-bar" role="tablist" aria-label="Pilih Mode Simulasi Panel LED">
        {SIM_MODES.map((m) => (
          <button
            key={m.id}
            type="button"
            role="tab"
            aria-selected={simMode === m.id}
            className={`sim-mode-btn ${simMode === m.id ? 'active' : ''}`}
            onClick={() => setSimMode(m.id)}
          >
            {m.label}
          </button>
        ))}
      </div>

      <div className={`led-matrix-grid ${simMode === 'malam' ? 'led-dim' : ''}`}>
        {simMode === 'iqomah' ? (
          <div className="stack" style={{ gap: 10, paddingBlock: 10, textAlign: 'center' }}>
            <div
              style={{
                color: '#22d3ee',
                fontWeight: 800,
                fontSize: '0.84rem',
                letterSpacing: '0.08em',
              }}
            >
              <BellRing size={14} style={{ verticalAlign: 'middle', marginRight: 6 }} />
              MENUJU IQOMAH DZUHUR
            </div>
            <div className="led-clock" style={{ color: '#4ade80' }}>
              {iqMin}:{iqDet}
            </div>
            <div style={{ color: '#e2e8f0', fontSize: '0.78rem' }}>
              Harap matikan atau senyapkan nada dering ponsel Anda
            </div>
          </div>
        ) : simMode === 'malam' ? (
          <div className="stack" style={{ gap: 6, paddingBlock: 12, textAlign: 'center' }}>
            <div style={{ color: '#94a3b8', fontSize: '0.74rem', letterSpacing: '0.08em' }}>
              MODE HEMAT MALAM AKTIF (22:00 – 04:00)
            </div>
            <div className="led-clock" style={{ color: '#38bdf8', opacity: 0.85 }}>
              {clockStr}
            </div>
            <div style={{ color: '#fdba21', fontSize: '0.78rem' }}>
              Berikutnya: SUBUH 04:28 (-05:40:12)
            </div>
          </div>
        ) : (
          <>
            <div className="row between" style={{ flexWrap: 'wrap', gap: 8 }}>
              <div className="led-clock">{clockStr}</div>
              <div style={{ textAlign: 'right', minWidth: 0, overflowWrap: 'anywhere' }}>
                <div style={{ color: '#38bdf8', fontWeight: 700, fontSize: '0.84rem' }}>
                  {simMode === 'countdown' ? 'MAGHRIB DALAM 01:14:22' : dateStr}
                </div>
                <div style={{ color: '#a3e635', fontSize: '0.76rem', fontWeight: 600 }}>
                  WiFi AP: MSJ AL-JANNAH_JWS-A4CF12-89B0
                </div>
              </div>
            </div>

            <div
              className="led-prayers"
              style={
                simMode === 'multi'
                  ? { gridTemplateColumns: 'repeat(3, minmax(0, 1fr))' }
                  : undefined
              }
            >
              {(simMode === 'multi'
                ? [
                    ['ASHAR', '15:14'],
                    ['MAGHRIB', '17:56'],
                    ['ISYA', '19:08'],
                  ]
                : [
                    ['SUBUH', '04:28'],
                    ['DZUHUR', '11:51'],
                    ['ASHAR', '15:14'],
                    ['MAGHRIB', '17:56'],
                    ['ISYA', '19:08'],
                  ]
              ).map(([name, time]) => (
                <div key={name} className="led-prayer-cell">
                  <span>{name}</span>
                  <strong>{time}</strong>
                </div>
              ))}
            </div>
          </>
        )}

        <div className="led-marquee-wrap">
          <div
            className="led-marquee-text"
            style={{
              color: ledColor,
              textShadow: `0 0 10px ${ledColor}88`,
            }}
          >
            {demoText || 'JWS AL-JANNAH SMART CONTROLLER'}
          </div>
        </div>
      </div>

      <div className="row" style={{ gap: 8 }}>
        <input
          className="input"
          aria-label="Coba teks berjalan simulator panel LED"
          style={{
            flex: 1,
            background: '#0f172a',
            borderColor: '#334155',
            color: '#f8fafc',
            fontSize: '0.84rem',
            padding: '7px 10px',
          }}
          value={demoText}
          onChange={(e) => setDemoText(e.target.value)}
          placeholder="Coba ketik teks berjalan di panel..."
        />
        <div className="row" style={{ gap: 6 }}>
          {PREVIEW_COLORS.map((c) => (
            <button
              key={c.value}
              type="button"
              title={c.label}
              aria-label={`Warna LED ${c.label}`}
              onClick={() => setLedColor(c.value)}
              style={{
                width: 22,
                height: 22,
                borderRadius: 999,
                background: c.value,
                border: ledColor === c.value ? '2px solid #fdba21' : '1px solid #475569',
                cursor: 'pointer',
              }}
            />
          ))}
        </div>
      </div>
    </div>
  );
}
