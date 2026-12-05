// Panel pengaturan domain publik, DNS Cloudflare, dan templat Nginx UI Proxmox
import { useState } from 'react';
import type { DomainCloudflareSettings } from '@jws/shared';
import { Cloud, Copy, Save, Server } from 'lucide-react';
import { portalApi } from '../../api';

interface Props {
  token: string;
  domainCfg: DomainCloudflareSettings;
  nginxConfig: string;
  onUpdateDomain: (domain: DomainCloudflareSettings, nginx?: string) => void;
  onToast: (pesan: string) => void;
  onError?: (pesan: string) => void;
}

export function PanelDomain({ token, domainCfg, nginxConfig, onUpdateDomain, onToast, onError }: Props) {
  const [cfTokenInput, setCfTokenInput] = useState('');
  const [busy, setBusy] = useState(false);

  return (
    <div className="grid-2">
      <div className="card">
        <div className="row">
          <Cloud size={20} />
          <h3 style={{ margin: 0 }}>Pengaturan Domain &amp; Cloudflare</h3>
        </div>
        <div className="field" style={{ marginTop: 12 }}>
          <label>Domain Publik (untuk Web, APK &amp; ESP32 OTA)</label>
          <input
            className="input"
            value={domainCfg.domain}
            onChange={(e) => onUpdateDomain({ ...domainCfg, domain: e.target.value })}
          />
        </div>
        <div className="grid-2">
          <div className="field">
            <label>Tipe Record DNS</label>
            <select
              className="select"
              value={domainCfg.cfRecordType}
              onChange={(e) =>
                onUpdateDomain({ ...domainCfg, cfRecordType: e.target.value as 'A' | 'CNAME' })
              }
            >
              <option value="A">A Record (IP Publik Proxmox)</option>
              <option value="CNAME">CNAME (Tunnel / DDNS)</option>
            </select>
          </div>
          <div className="field">
            <label>Target IP / Hostname Server</label>
            <input
              className="input"
              value={domainCfg.cfTargetIpOrHost}
              onChange={(e) => onUpdateDomain({ ...domainCfg, cfTargetIpOrHost: e.target.value })}
              placeholder="203.0.113.10"
            />
          </div>
        </div>
        <div className="grid-2">
          <div className="field">
            <label>Cloudflare Zone ID</label>
            <input
              className="input"
              value={domainCfg.cfZoneId}
              onChange={(e) => onUpdateDomain({ ...domainCfg, cfZoneId: e.target.value })}
            />
          </div>
          <div className="field">
            <label>Mode SSL Cloudflare</label>
            <select
              className="select"
              value={domainCfg.sslMode}
              onChange={(e) =>
                onUpdateDomain({
                  ...domainCfg,
                  sslMode: e.target.value as DomainCloudflareSettings['sslMode'],
                })
              }
            >
              <option value="full_strict">Full (Strict)</option>
              <option value="full">Full</option>
              <option value="flexible">Flexible</option>
            </select>
          </div>
        </div>
        <div className="grid-2">
          <div className="field">
            <label>Upstream Host PM2</label>
            <input
              className="input"
              value={domainCfg.upstreamHost}
              onChange={(e) => onUpdateDomain({ ...domainCfg, upstreamHost: e.target.value })}
            />
          </div>
          <div className="field">
            <label>Port PM2 Backend</label>
            <input
              className="input"
              type="number"
              value={domainCfg.backendPort}
              onChange={(e) =>
                onUpdateDomain({ ...domainCfg, backendPort: Number(e.target.value) || 4000 })
              }
            />
          </div>
        </div>
        <div className="field">
          <label>
            Cloudflare API Token ({domainCfg.cfApiTokenConfigured ? 'Tersimpan di server' : 'Belum diisi'})
          </label>
          <input
            className="input"
            type="password"
            value={cfTokenInput}
            onChange={(e) => setCfTokenInput(e.target.value)}
            placeholder="Isi token DNS Edit untuk sinkron otomatis"
          />
        </div>
        <label className="row" style={{ marginBottom: 12 }}>
          <input
            type="checkbox"
            checked={domainCfg.cloudflareProxied}
            onChange={(e) => onUpdateDomain({ ...domainCfg, cloudflareProxied: e.target.checked })}
          />
          <span>Aktifkan Cloudflare Orange Cloud (Proxied + CF-Connecting-IP)</span>
        </label>
        {domainCfg.lastCfStatus && (
          <div className="muted" style={{ fontSize: '0.84rem', marginBottom: 10 }}>
            Status terakhir: {domainCfg.lastCfStatus}
          </div>
        )}
        <div className="row">
          <button
            type="button"
            className="btn btn-primary"
            disabled={busy}
            onClick={async () => {
              setBusy(true);
              onError?.('');
              try {
                const res = await portalApi.saveDomain(token, {
                  ...domainCfg,
                  cfApiToken: cfTokenInput || undefined,
                });
                onUpdateDomain(res.domain, res.nginxConfig);
                setCfTokenInput('');
                onToast('Konfigurasi domain & Nginx UI disimpan');
              } catch (err) {
                onError?.(err instanceof Error ? err.message : 'Gagal menyimpan pengaturan domain');
              } finally {
                setBusy(false);
              }
            }}
          >
            <Save size={16} /> Simpan Pengaturan
          </button>
          <button
            type="button"
            className="btn"
            disabled={busy}
            onClick={async () => {
              setBusy(true);
              onError?.('');
              try {
                const res = await portalApi.syncCloudflare(token, cfTokenInput || undefined);
                onUpdateDomain(res.domain);
                onToast('DNS Cloudflare berhasil disinkronkan');
              } catch (err) {
                onError?.(err instanceof Error ? err.message : 'Gagal sinkron Cloudflare');
              } finally {
                setBusy(false);
              }
            }}
          >
            <Cloud size={16} /> Sinkron DNS ke Cloudflare
          </button>
        </div>
      </div>

      <div className="card stack">
        <div className="row between">
          <div className="row">
            <Server size={20} />
            <h3 style={{ margin: 0 }}>Template Nginx UI (Proxmox) &amp; PM2</h3>
          </div>
          <button
            type="button"
            className="btn"
            onClick={() => {
              navigator.clipboard.writeText(nginxConfig);
              onToast('Konfigurasi Nginx disalin');
            }}
          >
            <Copy size={15} /> Salin Nginx
          </button>
        </div>
        <pre className="code-box mono">{nginxConfig}</pre>
        <h4 style={{ margin: 0 }}>Perintah PM2 Native di Server</h4>
        <pre className="code-box mono">{`cd /opt/jws-portal
npm ci --omit=dev
pm2 start ecosystem.config.cjs --env production
pm2 save`}</pre>
      </div>
    </div>
  );
}
