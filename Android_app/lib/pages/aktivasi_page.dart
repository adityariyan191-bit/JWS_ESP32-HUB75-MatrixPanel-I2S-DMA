import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/jws_models.dart';
import '../services/jws_protocol.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import '../widgets/menu_ikon_grid.dart';
import '../widgets/panel_config_section.dart';

/// Wizard 2-langkah: wajib menyetel & menguji batas panel LED (1x1..6x6)
/// di panel fisik sebelum memasukkan kode aktivasi lisensi terikat panel (JWS2).
class AktivasiPage extends StatefulWidget {
  final JwsController jws;
  final VoidCallback onOpenWifi;

  const AktivasiPage({
    super.key,
    required this.jws,
    required this.onOpenWifi,
  });

  @override
  State<AktivasiPage> createState() => _AktivasiPageState();
}

class _AktivasiPageState extends State<AktivasiPage> {
  late final TextEditingController _codeCtrl;
  bool _submitting = false;
  bool _savingPanel = false;

  int _panelWidth = 64;
  int _panelHeight = 32;
  int _panelCols = 2;
  int _panelRows = 1;
  int _panelScan = 0;
  int _panelDriver = 0;
  int _panelChain = 0;
  JwsSettings? _lastSynced;

  @override
  void initState() {
    super.initState();
    _codeCtrl = TextEditingController();
    _sinkronDraftPanel(widget.jws.settings);
  }

  void _sinkronDraftPanel(JwsSettings s) {
    _lastSynced = s;
    _panelWidth = s.panelWidth;
    _panelHeight = s.panelHeight;
    _panelCols = s.panelCols;
    _panelRows = s.panelRows;
    _panelScan = s.panelScan;
    _panelDriver = s.panelDriver;
    _panelChain = s.panelChain;
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _salinTeks(String teks, String pesan) async {
    await Clipboard.setData(ClipboardData(text: teks));
    if (!mounted) return;
    showAppSnackBar(context, pesan, isSuccess: true);
  }

  Future<void> _simpanDanTesPanel() async {
    setState(() => _savingPanel = true);
    try {
      await widget.jws.saveHardwarePanel(
        buzzer: widget.jws.settings.buzzer,
        pcbConfig: widget.jws.settings.pcbConfig,
        useDefaultPcb: false,
        width: _panelWidth,
        height: _panelHeight,
        cols: _panelCols,
        rows: _panelRows,
        count: (_panelCols * _panelRows).clamp(1, 36),
        scan: _panelScan,
        driver: _panelDriver,
        chain: _panelChain,
      );
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Konfigurasi panel disimpan & ESP32 restart menampilkan bingkai TES PANEL. Periksa LED fisik lalu centang konfirmasi!',
        isSuccess: true,
      );
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, 'Gagal simpan konfigurasi panel: $e', isError: true);
    } finally {
      if (mounted) setState(() => _savingPanel = false);
    }
  }

  Future<void> _aktifkan(JwsDeviceInfo info) async {
    if (!widget.jws.isPanelVerifiedForActivation) {
      showAppSnackBar(
        context,
        'Selesaikan & centang verifikasi TES PANEL pada Langkah 1 terlebih dahulu.',
        isError: true,
      );
      return;
    }
    final kode = JwsProtocol.normalizeLicenseCode(_codeCtrl.text);
    final meta = JwsProtocol.parseLicenseCodeMeta(kode);
    if (kode.isEmpty || meta == null) {
      showAppSnackBar(
        context,
        'Format Kode Aktivasi tidak valid (wajib JWS2.<P|S>.<LxT>.<CxR>.<SESI>.<sig>)',
        isError: true,
      );
      return;
    }
    if (meta.width != info.panelWidth ||
        meta.height != info.panelHeight ||
        meta.cols != info.panelCols ||
        meta.rows != info.panelRows ||
        meta.epoch != info.licEpoch) {
      showAppSnackBar(
        context,
        'Kode lisensi untuk panel ${meta.width}×${meta.height} (${meta.cols}×${meta.rows}, Sesi #${meta.epoch}) '
        'tidak cocok dengan perangkat (${info.panelWidth}×${info.panelHeight} ${info.panelCols}×${info.panelRows}, Sesi #${info.licEpoch}).',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      await widget.jws.activateDeviceLicense(kode);
      if (!mounted) return;
      _codeCtrl.clear();
      showAppSnackBar(
        context,
        'Aktivasi JWS2 berhasil! Seluruh menu pengaturan JWS kini terbuka.',
        isSuccess: true,
      );
    } catch (e) {
      if (!mounted) return;
      showAppSnackBar(context, 'Aktivasi gagal: $e', isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        if (!identical(_lastSynced, widget.jws.settings) && widget.jws.isDataLoaded) {
          _sinkronDraftPanel(widget.jws.settings);
        }
        final info = widget.jws.deviceInfo;
        final devId = info.deviceId.isNotEmpty ? info.deviceId : '-';
        final status = context.statusColors;
        final cocokDenganAktif = _panelWidth == info.panelWidth &&
            _panelHeight == info.panelHeight &&
            _panelCols == info.panelCols &&
            _panelRows == info.panelRows &&
            _panelScan == info.panelScan &&
            _panelDriver == info.panelDriver &&
            _panelChain == info.panelChain;
        final panelTerverifikasi = widget.jws.isPanelVerifiedForActivation && cocokDenganAktif;
        final reqString = info.deviceId.isNotEmpty
            ? JwsProtocol.buildLicenseRequestString(
                deviceId: info.deviceId,
                panelWidth: info.panelWidth,
                panelHeight: info.panelHeight,
                panelCols: info.panelCols,
                panelRows: info.panelRows,
                licenseEpoch: info.licEpoch,
              )
            : '';

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            wadahKontenResponsif(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionCard(
                    title: 'Langkah 1 (Wajib): Atur & Uji Ukuran Panel LED',
                    subtitle:
                        'Tentukan modul P10/P5/P4/P2 & jumlah grid (1×1..6×6) sebelum meminta atau memasukkan lisensi',
                    trailing: StatusPill(
                      label: panelTerverifikasi ? 'Panel Teruji' : 'Wajib Uji',
                      color: panelTerverifikasi ? status.success : status.warning,
                      icon: panelTerverifikasi ? Icons.check_circle_outline : Icons.grid_on_rounded,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (info.panelDmaFallback) ...[
                          Container(
                            padding: const EdgeInsets.all(10),
                            margin: const EdgeInsets.only(bottom: 10),
                            decoration: BoxDecoration(
                              color: status.danger.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: status.danger.withValues(alpha: 0.45)),
                            ),
                            child: Text(
                              'Peringatan DMA: ESP32 memakai fallback 1×1 karena konfigurasi panel terlalu besar bagi RAM DMA internal.',
                              style: TextStyle(fontSize: 12, color: status.danger, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                        PanelConfigSection(
                          panelWidth: _panelWidth,
                          panelHeight: _panelHeight,
                          panelCols: _panelCols,
                          panelRows: _panelRows,
                          panelScan: _panelScan,
                          panelDriver: _panelDriver,
                          panelChain: _panelChain,
                          onChanged: ({width, height, cols, rows, scan, driver, chain}) {
                            setState(() {
                              if (width != null) _panelWidth = width;
                              if (height != null) _panelHeight = height;
                              if (cols != null) _panelCols = cols;
                              if (rows != null) _panelRows = rows;
                              if (scan != null) _panelScan = scan;
                              if (driver != null) _panelDriver = driver;
                              if (chain != null) _panelChain = chain;
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: (!_savingPanel && !widget.jws.isBusy && widget.jws.canSync)
                              ? _simpanDanTesPanel
                              : null,
                          icon: _savingPanel
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.tv_rounded),
                          label: Text(
                            _savingPanel
                                ? 'Menyimpan & Merestart LED...'
                                : 'Simpan Panel & Tampilkan Bingkai TES PANEL',
                          ),
                        ),
                        if (!cocokDenganAktif) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Draft panel diubah dan belum disimpan ke ESP32. Tekan tombol Simpan di atas dahulu.',
                            style: TextStyle(fontSize: 12, color: status.warning, fontWeight: FontWeight.w600),
                          ),
                        ],
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: !widget.jws.isBusy ? () => widget.jws.syncAll() : null,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Muat Ulang Status Setelah ESP32 Restart'),
                        ),
                        const SizedBox(height: 6),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: panelTerverifikasi,
                          onChanged: cocokDenganAktif
                              ? (checked) async {
                                  if (checked == true) {
                                    await widget.jws.confirmPanelVerified();
                                  } else {
                                    await widget.jws.resetPanelVerification();
                                  }
                                }
                              : null,
                          title: Text(
                            'Panel ${info.panelWidth}×${info.panelHeight} (${info.panelCols}×${info.panelRows}) tampil utuh, tidak terpotong & urutan benar',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Centang setelah memeriksa bingkai merah, sudut putih & info Sesi di panel fisik.',
                            style: TextStyle(fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SectionCard(
                    title: 'Langkah 2: Aktivasi Lisensi Terikat Panel (JWS2)',
                    subtitle: panelTerverifikasi
                        ? 'Panel terverifikasi. Masukkan kode JWS2 yang sesuai dengan spesifikasi panel aktif.'
                        : 'Selesaikan & centang Langkah 1 terlebih dahulu untuk membuka input lisensi.',
                    trailing: StatusPill(
                      label: panelTerverifikasi ? 'Siap Aktivasi' : 'Terkunci',
                      color: panelTerverifikasi ? status.info : status.danger,
                      icon: panelTerverifikasi ? Icons.vpn_key_outlined : Icons.lock_outline_rounded,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: status.danger.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: status.danger.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            'PERHATIAN PENTING: Lisensi terikat ketat ke ukuran & jumlah panel ini (Sesi #${info.licEpoch}). '
                            'Jika panel diganti di kemudian hari, lisensi otomatis hangus & sesi bertambah. '
                            'Kode lama tidak akan bisa dipakai lagi meskipun kembali ke panel semula.',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: status.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.primaryAmber.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppTheme.primaryAmber.withValues(alpha: 0.45)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Identitas Perangkat & Spesifikasi Panel Aktif',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 4),
                              SelectableText(
                                reqString.isNotEmpty ? reqString : devId,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Device_ID: $devId • Panel: ${info.panelWidth}×${info.panelHeight} px (${info.panelCols}×${info.panelRows}) • Sesi #${info.licEpoch} • SSID: ${info.ssid}',
                                style: TextStyle(fontSize: 11.5, color: status.textMuted),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: reqString.isEmpty
                                        ? null
                                        : () => _salinTeks(
                                              reqString,
                                              'Request Lisensi $reqString disalin. Kirim ke Admin / Portal Web.',
                                            ),
                                    icon: const Icon(Icons.copy_all_rounded, size: 16),
                                    label: const Text('Salin Request Panel'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: info.deviceId.isEmpty
                                        ? null
                                        : () => _salinTeks(
                                              info.deviceId,
                                              'Device_ID ${info.deviceId} disalin.',
                                            ),
                                    icon: const Icon(Icons.copy_rounded, size: 16),
                                    label: const Text('Salin ID Saja'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _codeCtrl,
                          enabled: panelTerverifikasi && !_submitting && !widget.jws.isBusy,
                          textCapitalization: TextCapitalization.none,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: const InputDecoration(
                            labelText: 'Kode Aktivasi Resmi (JWS2.<P|S>.<LxT>.<CxR>.<SESI>.<sig>)',
                            hintText: 'JWS2.P.64x32.2x1.1....',
                            prefixIcon: Icon(Icons.vpn_key_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: (panelTerverifikasi && !_submitting && !widget.jws.isBusy)
                              ? () => _aktifkan(info)
                              : null,
                          icon: _submitting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.verified_user_rounded),
                          label: Text(_submitting ? 'Memverifikasi...' : 'Aktivasi Perangkat Sekarang'),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: widget.onOpenWifi,
                            icon: const Icon(Icons.wifi_rounded, size: 18),
                            label: const Text('Ganti / Cek Koneksi WiFi'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
