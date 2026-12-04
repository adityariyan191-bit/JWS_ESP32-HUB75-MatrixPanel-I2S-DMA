import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/jws_protocol.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Halaman khusus aktivasi lisensi perangkat JWS sebelum seluruh pengaturan dapat diakses.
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

  @override
  void initState() {
    super.initState();
    _codeCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _salinDeviceId(String deviceId) async {
    await Clipboard.setData(ClipboardData(text: deviceId));
    if (!mounted) return;
    showAppSnackBar(
      context,
      'Device_ID $deviceId disalin. Kirimkan ke Admin untuk membuat Kode Aktivasi.',
      isSuccess: true,
    );
  }

  Future<void> _aktifkan() async {
    final kode = JwsProtocol.normalizeLicenseCode(_codeCtrl.text);
    if (kode.isEmpty) {
      showAppSnackBar(
        context,
        'Masukkan Kode Aktivasi resmi (format JWS1.P.... / JWS1.S....)',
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
        'Aktivasi berhasil! Seluruh menu pengaturan JWS kini terbuka.',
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
        final info = widget.jws.deviceInfo;
        final devId = info.deviceId.isNotEmpty ? info.deviceId : '-';

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SectionCard(
              title: 'Aktivasi Lisensi Perangkat Diperlukan',
              subtitle:
                  'Menu pengaturan JWS terkunci sampai kode aktivasi dari Admin dimasukkan',
              trailing: StatusPill(
                label: 'Terkunci',
                color: context.statusColors.danger,
                icon: Icons.lock_outline_rounded,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                          'ID Aktivasi Perangkat (Device_ID)',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                devId,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: info.deviceId.isEmpty
                                  ? null
                                  : () => _salinDeviceId(info.deviceId),
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              label: const Text('Salin ID'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'SSID Aktif: ${info.ssid} • Mode: ${info.mode}',
                          style: TextStyle(fontSize: 12, color: context.statusColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _codeCtrl,
                    enabled: !_submitting && !widget.jws.isBusy,
                    textCapitalization: TextCapitalization.none,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'Kode Aktivasi Resmi (JWS1.P / JWS1.S)',
                      hintText: 'JWS1.P....',
                      prefixIcon: Icon(Icons.vpn_key_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: (!_submitting && !widget.jws.isBusy) ? _aktifkan : null,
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
            const SizedBox(height: 14),
            SectionCard(
              title: 'Alur Aktivasi Perangkat',
              child: Text(
                '1. Salin ID Aktivasi (Device_ID) di atas atau lihat di SSID WiFi / panel LED.\n'
                '2. Kirimkan ID tersebut ke Admin untuk dibuatkan Activation Code.\n'
                '3. Masukkan Activation Code yang dikirim Admin lalu tekan Aktivasi.\n'
                '4. Setelah aktif, seluruh menu Dashboard dan pengaturan JWS terbuka otomatis.',
                style: TextStyle(fontSize: 12.5, height: 1.5, color: context.statusColors.textMuted),
              ),
            ),
          ],
        );
      },
    );
  }
}
