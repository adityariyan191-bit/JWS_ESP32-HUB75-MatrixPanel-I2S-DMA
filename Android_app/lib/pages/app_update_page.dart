import 'package:flutter/material.dart';

import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

/// Halaman khusus pembaruan aplikasi Android via OTA langsung dari server Portal Web.
class AppUpdatePage extends StatefulWidget {
  final JwsController jws;

  const AppUpdatePage({super.key, required this.jws});

  @override
  State<AppUpdatePage> createState() => _AppUpdatePageState();
}

class _AppUpdatePageState extends State<AppUpdatePage> {
  static const String _defaultPortalUrl = 'https://jws.aljannah.my.id';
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
          _statusMsg = 'Aplikasi sudah menggunakan versi terbaru (v${widget.jws.appVersion}).';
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
          _ => 'Installer Android dibuka. Ikuti konfirmasi sistem untuk menyelesaikan pembaruan.',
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
        final busy = _checking || _installing;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SectionCard(
              title: 'Update Aplikasi Android (OTA)',
              subtitle: 'Unduh dan pasang APK resmi langsung dari server Portal Web',
              trailing: StatusPill(
                label: adaBaru ? 'Update Tersedia' : 'Terpasang',
                color: adaBaru ? context.statusColors.success : AppTheme.primaryAmberDark,
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 22,
                    backgroundColor: AppTheme.primaryAmber,
                    foregroundColor: Color(0xFF0F172A),
                    child: Icon(Icons.system_update_alt_rounded),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Versi Terpasang: v${widget.jws.appVersion}',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                        Text(
                          'Build ${widget.jws.appVersionCode} • Protokol JWS Al-JANNAH',
                          style: TextStyle(fontSize: 12.5, color: context.statusColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Server Portal OTA',
              subtitle: 'Koneksi WiFi lokal JWS otomatis dilepas sementara saat cek atau unduh server',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _urlCtrl,
                    enabled: !busy,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'URL Server Portal',
                      hintText: 'https://jws.aljannah.my.id atau http://192.168.100.103:4000',
                      prefixIcon: Icon(Icons.cloud_outlined),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.public_rounded, size: 16),
                        label: const Text('Portal Resmi'),
                        onPressed: busy
                            ? null
                            : () => setState(() => _urlCtrl.text = _defaultPortalUrl),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.lan_rounded, size: 16),
                        label: const Text('Server Lokal LAN'),
                        onPressed: busy
                            ? null
                            : () => setState(() => _urlCtrl.text = 'http://192.168.100.103:4000'),
                      ),
                      for (final urlHist in widget.jws.portalUrlHistory.where(
                        (u) => u != _defaultPortalUrl && u != 'http://192.168.100.103:4000',
                      ))
                        ActionChip(
                          avatar: const Icon(Icons.history_rounded, size: 16),
                          label: Text(
                            urlHist.replaceFirst(RegExp(r'^https?://'), ''),
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: busy ? null : () => setState(() => _urlCtrl.text = urlHist),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: busy ? null : _cekServer,
                    icon: _checking
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded),
                    label: const Text('Cek Versi Terbaru di Server'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Rilis Server & Instalasi',
              subtitle: remote != null
                  ? 'Rilis v${remote.version} (build ${remote.versionCode}) • $mb MB'
                  : 'Tekan "Cek Versi Terbaru di Server" untuk melihat detail rilis',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (remote != null)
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
                                fontSize: 12,
                                color: context.statusColors.textMuted,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(remote.changelog, style: const TextStyle(fontSize: 13)),
                          if (remote.sha256.isNotEmpty) ...[
                            const SizedBox(height: 6),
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
                    )
                  else
                    Text(
                      'Belum ada metadata rilis dimuat. Pastikan HP terhubung ke internet atau jaringan LAN Portal Web.',
                      style: TextStyle(fontSize: 13, color: context.statusColors.textMuted),
                    ),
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
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: (_isError ? context.statusColors.danger : context.statusColors.success)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _statusMsg!,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _isError ? context.statusColors.danger : context.statusColors.success,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: (!busy && remote != null && adaBaru) ? _unduhDanPasang : null,
                    icon: const Icon(Icons.download_for_offline_rounded),
                    label: Text(
                      _installing
                          ? 'Mengunduh APK...'
                          : (remote == null
                              ? 'Cek Versi di Server Dulu'
                              : (adaBaru
                                  ? 'Unduh & Pasang Update v${remote.version}'
                                  : 'Aplikasi Sudah Versi Terbaru')),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: 'Alur Keamanan Pemasangan',
              child: Text(
                '1. APK diunduh langsung ke cache privat aplikasi.\n'
                '2. Checksum SHA-256 berkas diverifikasi sebelum installer dijalankan.\n'
                '3. Pada Android 8+, aktifkan izin sumber tidak dikenal jika diminta sistem.',
                style: TextStyle(fontSize: 12.5, height: 1.5, color: context.statusColors.textMuted),
              ),
            ),
          ],
        );
      },
    );
  }
}
