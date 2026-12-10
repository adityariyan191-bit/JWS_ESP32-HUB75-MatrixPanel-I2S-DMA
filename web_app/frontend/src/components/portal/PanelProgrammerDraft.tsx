import { useState } from 'react';
import { PCB_TARGET_LIST, PCB_TARGET_META, type LicenseTier } from '@jws/shared';
import { Upload } from 'lucide-react';
import { portalApi } from '../../api';

interface PanelProgrammerDraftProps {
  token: string;
  busy: boolean;
  onSetBusy: (next: boolean) => void;
  onToast: (msg: string) => void;
  onError: (msg: string) => void;
  onSuccessReload: () => Promise<void>;
}

/** Panel unggah firmware berstatus awal DRAFT khusus Programmer & Super Admin. */
export function PanelProgrammerDraft({
  token,
  busy,
  onSetBusy,
  onToast,
  onError,
  onSuccessReload,
}: PanelProgrammerDraftProps) {
  const [fwVersion, setFwVersion] = useState('v1.7.49');
  const [fwVersionCode, setFwVersionCode] = useState('219');
  const [fwVariant, setFwVariant] = useState('ESP32_HUB75');
  const [fwTier, setFwTier] = useState<LicenseTier>('STD');
  const [fwChannel, setFwChannel] = useState<'Stable' | 'Beta' | 'VIP'>('Stable');
  const [fwPcb, setFwPcb] = useState('all');
  const [fwChangelog, setFwChangelog] = useState('');
  const [fwFile, setFwFile] = useState<File | null>(null);

  const uploadDraftFw = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!fwFile || busy) return;
    onSetBusy(true);
    onToast('');
    onError('');
    try {
      const fd = new FormData();
      fd.append('version', fwVersion);
      fd.append('versionCode', fwVersionCode);
      fd.append('hardwareVariant', fwVariant);
      fd.append('minLicensedTier', fwTier);
      fd.append('channel', fwChannel);
      fd.append('pcbType', fwPcb);
      fd.append('changelog', fwChangelog);
      fd.append('file', fwFile);
      await portalApi.uploadDraftFirmware(token, fd);
      setFwFile(null);
      onToast('Firmware diunggah sebagai DRAFT menunggu review Super Admin.');
      await onSuccessReload();
    } catch (err) {
      onError(err instanceof Error ? err.message : 'Upload gagal');
    } finally {
      onSetBusy(false);
    }
  };

  return (
    <div className="card stack">
      <div className="row between">
        <h3 style={{ margin: 0 }}>Programmer Studio — Upload Firmware (Otomatis Dienkripsi .jwspkg)</h3>
        <span className="pill pill-warn">Status Awal: DRAFT</span>
      </div>
      <form onSubmit={uploadDraftFw} className="stack">
        <div className="grid-3">
          <div className="field">
            <label>Versi Semver</label>
            <input
              className="input"
              value={fwVersion}
              onChange={(e) => setFwVersion(e.target.value)}
              required
            />
          </div>
          <div className="field">
            <label>Version Code</label>
            <input
              className="input"
              type="number"
              value={fwVersionCode}
              onChange={(e) => setFwVersionCode(e.target.value)}
              required
            />
          </div>
          <div className="field">
            <label>Min. Tier Lisensi</label>
            <select
              className="select"
              value={fwTier}
              onChange={(e) => setFwTier(e.target.value as LicenseTier)}
            >
              <option value="STD">STANDARD (STD)</option>
              <option value="PRO">PRO (STD + PRO)</option>
            </select>
          </div>
        </div>
        <div className="grid-3">
          <div className="field">
            <label>Varian Hardware</label>
            <input
              className="input"
              value={fwVariant}
              onChange={(e) => setFwVariant(e.target.value)}
            />
          </div>
          <div className="field">
            <label>Target PCB</label>
            <select className="select" value={fwPcb} onChange={(e) => setFwPcb(e.target.value)}>
              {PCB_TARGET_LIST.map((k) => (
                <option key={k} value={k}>
                  {PCB_TARGET_META[k].label}
                </option>
              ))}
            </select>
          </div>
          <div className="field">
            <label>File Firmware (.bin)</label>
            <input
              className="input"
              type="file"
              accept=".bin"
              onChange={(e) => setFwFile(e.target.files?.[0] || null)}
              required
            />
          </div>
        </div>
        <div className="grid-2">
          <div className="field">
            <label>Release Channel</label>
            <select
              className="select"
              value={fwChannel}
              onChange={(e) => setFwChannel(e.target.value as 'Stable' | 'Beta' | 'VIP')}
            >
              <option value="Stable">Stable</option>
              <option value="Beta">Beta</option>
              <option value="VIP">Customer VIP</option>
            </select>
          </div>
          <div className="field">
            <label>Changelog</label>
            <input
              className="input"
              value={fwChangelog}
              onChange={(e) => setFwChangelog(e.target.value)}
              placeholder="Catatan perubahan firmware..."
            />
          </div>
        </div>
        <button type="submit" className="btn btn-primary" disabled={!fwFile || busy}>
          <Upload size={16} /> Kirim ke Review Super Admin (DRAFT)
        </button>
      </form>
    </div>
  );
}
