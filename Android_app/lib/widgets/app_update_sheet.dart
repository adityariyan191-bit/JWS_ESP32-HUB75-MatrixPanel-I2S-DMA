import 'package:flutter/material.dart';

import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import 'common_widgets.dart';

/// Membuka lembar bawah (bottom sheet) untuk cek, unduh, & pasang update APK OTA langsung dari server Portal.
Future<void> showAppOtaUpdateSheet(BuildContext context, JwsController jws) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: AppUpdateSheet(jws: jws),
    ),
  );
}

class AppUpdateSheet extends StatefulWidget {
  final JwsController jws;

  const AppUpdateSheet({super.key, required this.jws});

  @override
  State<AppUpdateSheet> createState() => _AppUpdateSheetState();
}

class _AppUpdateSheetState extends State<AppUpdateSheet> {
  late final TextEditingController _urlCtrl;
  double? _progress;
  bool _checking = false;
  bool _installing = false;
  String? _statusMsg;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.jws.portalUrl);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _cekServer() async {
    setState(() {
      _checking = true;
      _statusMsg = null;
      _isError = false;
    });
    await widget.jws.setPortalUrl(_urlCtrl.text);
    try {
      final manifest = await widget.jws.checkPortalUpdates();
      if (!mounted) return;
      final app = manifest.latestApp;
      setState(() {
        _isError = false;
        if (app == null) {
          _statusMsg = 'Belum ada rilis APK di server Portal.';
        } else if (widget.jws.hasAppUpdateAvailable) {
          _statusMsg = 'Tersedia versi baru v${app.version} (build ${app.versionCode}).';
        } else {
          _statusMsg = 'Aplikasi sudah versi terbaru (v${widget.jws.appVersion}).';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _statusMsg = 'Gagal menghubungi server: $e';
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _unduhDanPasang() async {
    await widget.jws.setPortalUrl(_urlCtrl.text);
    setState(() {
      _installing = true;
      _progress = 0.0;
      _statusMsg = 'Mengunduh paket APK dari server...';
      _isError = false;
    });
    try {
      final res = await widget.jws.downloadAndInstallAppUpdate((p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!mounted) return;
      setState(() {
        _progress = 1.0;
        _isError = false;
        _statusMsg = switch (res) {
          'NEEDS_PERMISSION' =>
            'Aktifkan izin "Izinkan instalasi dari sumber ini", lalu ketuk Unduh & Pasang ulang.',
          'UNSUPPORTED' => 'Installer APK hanya tersedia di perangkat Android.',
          _ => 'Installer Android dibuka. Ikuti konfirmasi sistem untuk menyelesaikan update.',
        };
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _statusMsg = 'Gagal update aplikasi: $e';
      });
    } finally {
      if (mounted) setState(() => _installing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final remote = widget.jws.portalManifest?.latestApp;
        final adaBaru = widget.jws.hasAppUpdateAvailable;
        final mb = remote != null ? (remote.sizeBytes / (1024 * 1024)).toStringAsFixed(1) : null;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: AppTheme.primaryAmber,
                    foregroundColor: Color(0xFF0F172A),
                    child: Icon(Icons.system_update_rounded),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Update Aplikasi Android (OTA)',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Terpasang: v${widget.jws.appVersion} (build ${widget.jws.appVersionCode})',
                          style: TextStyle(fontSize: 12, color: context.statusColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  if (adaBaru)
                    StatusPill(label: 'Baru', color: context.statusColors.success),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _urlCtrl,
                enabled: !_checking && !_installing,
                decoration: const InputDecoration(
                  labelText: 'URL Server Portal',
                  hintText: 'https://jws.aljannah.my.id atau http://192.168.100.103:4000',
                  prefixIcon: Icon(Icons.cloud_outlined),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: (_checking || _installing) ? null : _cekServer,
                icon: _checking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
                label: const Text('Cek Versi Terbaru di Server'),
              ),
              if (remote != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.statusColors.border.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rilis Server: v${remote.version} (build ${remote.versionCode}) • $mb MB',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (remote.waktuRilisLokal.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Dirilis: ${remote.waktuRilisLokal}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: context.statusColors.textMuted,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(remote.changelog, style: const TextStyle(fontSize: 13)),
                      if (remote.sha256.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'SHA-256: ${remote.sha256.substring(0, remote.sha256.length.clamp(0, 16))}...',
                          style: TextStyle(
                            fontSize: 11,
                            color: context.statusColors.textMuted,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              if (_progress != null) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(value: _progress),
                const SizedBox(height: 4),
                Text(
                  '${((_progress ?? 0) * 100).toStringAsFixed(0)}% diunduh',
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
              if (_statusMsg != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMsg!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _isError ? context.statusColors.danger : context.statusColors.success,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: (_checking || _installing) ? null : _unduhDanPasang,
                icon: const Icon(Icons.download_for_offline_rounded),
                label: Text(_installing ? 'Mengunduh APK...' : 'Unduh & Pasang Update OTA'),
              ),
            ],
          ),
        );
      },
    );
  }
}
