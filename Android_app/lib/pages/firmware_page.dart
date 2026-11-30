import 'package:flutter/material.dart';

import '../services/platform_bridge.dart';
import '../state/auth_controller.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class FirmwarePage extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;

  const FirmwarePage({super.key, required this.jws, required this.auth});

  @override
  State<FirmwarePage> createState() => _FirmwarePageState();
}

class _FirmwarePageState extends State<FirmwarePage> {
  PickedBinFile? _selectedFile;
  bool _uploading = false;
  double _progress = 0.0;
  String _statusText = '';

  Future<void> _pickFile() async {
    try {
      final picked = await widget.jws.platform.pickBinFile();
      if (picked == null) return;
      if (!picked.name.toLowerCase().endsWith('.bin')) {
        if (mounted) {
          showAppSnackBar(context, 'Harap pilih file firmware berekstensi .bin', isError: true);
        }
        return;
      }
      setState(() {
        _selectedFile = picked;
        _progress = 0.0;
        _statusText = 'Siap diunggah';
      });
    } catch (e) {
      if (mounted) showAppSnackBar(context, 'Gagal memilih file: $e', isError: true);
    }
  }

  Future<void> _startOta() async {
    final file = _selectedFile;
    if (file == null || widget.jws.ipAddress.trim().isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mulai Update Firmware OTA?'),
        content: Text(
          'File: ${file.name} (${(file.size / 1024).toStringAsFixed(1)} KB)\n'
          'Pastikan daya listrik ESP32 stabil selama proses berlangsung.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Update')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() {
      _uploading = true;
      _progress = 0.0;
      _statusText = 'Mengunggah ke ${widget.jws.ipAddress}...';
    });

    try {
      await widget.jws.uploadOtaFirmware(file.path, (p) {
        if (!mounted) return;
        setState(() {
          _progress = p;
          _statusText = p >= 0.99
              ? 'Menulis firmware ke Flash ESP32...'
              : 'Mengunggah ${(p * 100).toStringAsFixed(0)}%';
        });
      });
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _selectedFile = null;
        _progress = 1.0;
        _statusText = 'Update berhasil! ESP32 sedang restart otomatis.';
      });
      showAppSnackBar(context, 'Firmware berhasil diperbarui. ESP32 restart...', isSuccess: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _statusText = 'Gagal: $e';
      });
      showAppSnackBar(context, 'Update OTA gagal: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.auth.canUploadFirmware) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.security_rounded, size: 52, color: context.statusColors.danger),
              const SizedBox(height: 12),
              const Text(
                'Akses ditolak. Update Firmware OTA hanya untuk role Admin.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: widget.jws,
      builder: (context, _) {
        final info = widget.jws.deviceInfo;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SectionCard(
              title: 'Informasi Perangkat ESP32',
              trailing: IconButton(
                tooltip: 'Segarkan Info',
                onPressed: widget.jws.canSync && !_uploading ? () => widget.jws.syncAll() : null,
                icon: const Icon(Icons.refresh_rounded),
              ),
              child: Column(
                children: [
                  _InfoRow('Versi Firmware', info.version),
                  _InfoRow('Uptime', info.formattedUptime),
                  _InfoRow('Free Heap', '${(info.freeHeapBytes / 1024).toStringAsFixed(1)} KB'),
                  _InfoRow('Flash Size', '${(info.flashSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'),
                  _InfoRow('SSID AP', info.ssid),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'Update Firmware Over-The-Air (OTA)',
              subtitle: 'Unggah file biner .bin ke http://${widget.jws.ipAddress}/api/ota',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: context.statusColors.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.memory_rounded, color: AppTheme.primaryAmberDark),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _selectedFile != null
                                ? '${_selectedFile!.name}\n${(_selectedFile!.size / 1024).toStringAsFixed(1)} KB'
                                : 'Belum ada file .bin dipilih',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _uploading ? null : _pickFile,
                          icon: const Icon(Icons.folder_open_rounded),
                          label: const Text('Pilih File .bin'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: (!_uploading && _selectedFile != null && widget.jws.canSync)
                              ? _startOta
                              : null,
                          icon: const Icon(Icons.system_update_rounded),
                          label: const Text('Mulai Update'),
                        ),
                      ),
                    ],
                  ),
                  if (_uploading || _statusText.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    LinearProgressIndicator(value: _uploading ? _progress : (_progress == 1 ? 1 : 0)),
                    const SizedBox(height: 6),
                    Text(
                      _statusText,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: context.statusColors.textMuted)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
