// Panel pemantauan armada perangkat ESP32 tersinkron dan pesanan pembelian JWS
import { useState } from 'react';
import type { JwsOrder, SyncedDevice } from '@jws/shared';
import { formatIdr, portalApi, type PublicManifest } from '../../api';

interface Props {
  token: string;
  manifest: PublicManifest;
  devices: SyncedDevice[];
  orders: JwsOrder[];
  onUpdateDevices: (devices: SyncedDevice[]) => void;
  onUpdateOrders: (orders: JwsOrder[]) => void;
  onToast: (pesan: string) => void;
  onError?: (pesan: string) => void;
}

export function PanelArmada({
  token,
  manifest,
  devices,
  orders,
  onUpdateDevices,
  onUpdateOrders,
  onToast,
  onError,
}: Props) {
  const [busyId, setBusyId] = useState<string | null>(null);
  return (
    <div className="grid-2">
      <div className="card stack">
        <h3 style={{ marginTop: 0 }}>Perangkat ESP32 Tersinkron ({devices.length})</h3>
        {devices.length === 0 && <div className="muted">Belum ada perangkat melakukan sync.</div>}
        {devices.map((d) => (
          <div key={d.deviceId} style={{ borderBottom: '1px solid var(--border)', paddingBottom: 10 }}>
            <div className="row between">
              <strong>
                {d.name} ({d.deviceId})
              </strong>
              <span className="pill pill-info">{d.firmwareVersion}</span>
            </div>
            <div className="muted" style={{ fontSize: '0.82rem' }}>
              App: {d.appVersion} • IP: {d.ipAddress} • Update via {d.updatedBy}
            </div>
            <div className="row between" style={{ marginTop: 8 }}>
              <span className="muted" style={{ fontSize: '0.8rem' }}>
                Antrian OTA: {d.pendingOtaVersion || 'Tidak ada'}
              </span>
              <button
                type="button"
                className="btn btn-primary"
                disabled={!manifest.latestFirmware || busyId === d.deviceId}
                onClick={async () => {
                  setBusyId(d.deviceId);
                  onError?.('');
                  try {
                    await portalApi.triggerDeviceOta(token, d.deviceId, manifest.latestFirmware?.version);
                    const updated = await portalApi.getDevices(token);
                    onUpdateDevices(updated.devices);
                    onToast(`OTA ${manifest.latestFirmware?.version} dijadwalkan untuk ${d.deviceId}`);
                  } catch (err) {
                    onError?.(err instanceof Error ? err.message : 'Gagal menjadwalkan Cloud OTA');
                  } finally {
                    setBusyId(null);
                  }
                }}
              >
                Jadwalkan Cloud OTA
              </button>
            </div>
          </div>
        ))}
      </div>

      <div className="card stack">
        <h3 style={{ marginTop: 0 }}>Pesanan Pembelian JWS ({orders.length})</h3>
        {orders.length === 0 && <div className="muted">Belum ada pesanan masuk.</div>}
        {orders.map((ord) => (
          <div key={ord.id} style={{ borderBottom: '1px solid var(--border)', paddingBottom: 10 }}>
            <div className="row between">
              <strong>
                {ord.id} • {ord.customerName}
              </strong>
              <strong>{formatIdr(ord.totalPriceIdr)}</strong>
            </div>
            <div className="muted" style={{ fontSize: '0.83rem' }}>
              {ord.mosqueName || '-'} • WA {ord.phone} • {ord.packageName} ({ord.panelCount} panel)
            </div>
            <div className="row" style={{ marginTop: 8 }}>
              <select
                className="select"
                value={ord.status}
                disabled={busyId === ord.id}
                onChange={async (e) => {
                  const nextStatus = e.target.value as JwsOrder['status'];
                  setBusyId(ord.id);
                  onError?.('');
                  try {
                    await portalApi.updateOrderStatus(token, ord.id, nextStatus);
                    const list = await portalApi.getOrders(token);
                    onUpdateOrders(list.orders);
                    onToast(`Status pesanan ${ord.id} diubah ke ${nextStatus}`);
                  } catch (err) {
                    onError?.(err instanceof Error ? err.message : 'Gagal memperbarui status pesanan');
                  } finally {
                    setBusyId(null);
                  }
                }}
              >
                <option value="Baru">Baru</option>
                <option value="Diproses">Diproses</option>
                <option value="Selesai">Selesai</option>
              </select>
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}
