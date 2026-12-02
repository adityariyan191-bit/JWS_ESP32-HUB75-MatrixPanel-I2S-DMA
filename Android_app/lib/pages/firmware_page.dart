import 'package:flutter/material.dart';

import '../services/platform_bridge.dart';
import '../state/auth_controller.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'app_update_page.dart';

class FirmwarePage extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;
  final VoidCallback? onOpenAppUpdatePage;

  const FirmwarePage({
    super.key,
    required this.jws,
    required this.auth,
    this.onOpenAppUpdatePage,
  });

  @override
  State<FirmwarePage> createState() => _FirmwarePageState();
}

class _FirmwarePageState extends State<FirmwarePage> {
  late final TextEditingController _portalUrlCtrl;
  late final TextEditingController _portalEmailCtrl;
  late final TextEditingController _portalPwCtrl;
  late final TextEditingController _licenseCtrl;
  bool _autoOta = false;
  bool _autoOtaInitialized = false;

  PickedBinFile? _selectedFile;
  bool _uploading = false;
  double _progress = 0.0;
  String _statusText = '';

  @override
  void initState() {
    super.initState();
    _portalUrlCtrl = TextEditingController(text: widget.jws.portalUrl);
    _portalEmailCtrl = TextEditingController(text: widget.jws.portalEmail ?? '');
    _portalPwCtrl = TextEditingController();
    _licenseCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _portalUrlCtrl.dispose();
    _portalEmailCtrl.dispose();
    _portalPwCtrl.dispose();
    _licenseCtrl.dispose();
    super.dispose();
  }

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

  Future<void> _flashPath(String path, String label, int? sizeBytes) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mulai Update Firmware OTA?'),
        content: Text(
          'File: $label${sizeBytes != null ? ' (${(sizeBytes / 1024).toStringAsFixed(1)} KB)' : ''}\n'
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
      await widget.jws.uploadOtaFirmware(path, (p) {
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
      builder: (builderCtx, _) {
        final info = widget.jws.deviceInfo;
        if (!_autoOtaInitialized && widget.jws.isDataLoaded) {
          _autoOta = info.autoOta;
          if (info.cloudUrl.isNotEmpty) {
            _portalUrlCtrl.text = info.cloudUrl;
          }
          _autoOtaInitialized = true;
        }
        final manifest = widget.jws.portalManifest;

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
                  _InfoRow('Device ID', info.deviceId.isNotEmpty ? info.deviceId : '-'),
                  _InfoRow('Mode WiFi', '${info.mode} (Boot berikut: ${info.nextBootMode})'),
                  _InfoRow(
                    'Lisensi HMAC',
                    info.isLicensed ? 'Aktif (${info.licenseTier})' : 'Terkunci (UNLICENSED)',
                  ),
                  _InfoRow('Uptime', info.formattedUptime),
                  _InfoRow('Free Heap', '${(info.freeHeapBytes / 1024).toStringAsFixed(1)} KB'),
                  _InfoRow('Flash Size', '${(info.flashSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'),
                  _InfoRow('WiFi Internet (STA)', info.staConnected ? 'Terhubung' : 'Offline'),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'Aktivasi Lisensi Offline (HMAC-SHA256)',
              subtitle: 'Kirim kode aktivasi ke POST /api/activate saat terhubung di Mode AP',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _licenseCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Activation Code (XXXX-XXXX-XXXX-XXXX)',
                      hintText: '9F3A-8C12-7E4B-D091',
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: (widget.jws.canSync && !widget.jws.isBusy)
                        ? () async {
                            try {
                              await widget.jws.activateDeviceLicense(_licenseCtrl.text);
                              if (builderCtx.mounted) {
                                _licenseCtrl.clear();
                                showAppSnackBar(
                                  builderCtx,
                                  'Lisensi ESP32 berhasil diaktifkan',
                                  isSuccess: true,
                                );
                              }
                            } catch (e) {
                              if (builderCtx.mounted) {
                                showAppSnackBar(builderCtx, 'Aktivasi gagal: $e', isError: true);
                              }
                            }
                          }
                        : null,
                    icon: const Icon(Icons.key_rounded),
                    label: const Text('Kirim Kode Aktivasi ke ESP32'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'Portal Web Update & Sinkronisasi',
              subtitle: 'Unduh APK terbaru, cache firmware OTA dari server, atau sinkron langsung',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _portalUrlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'URL Web Portal (Domain Cloudflare)',
                      hintText: 'https://jws.aljannah.my.id',
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (widget.jws.isPortalLoggedIn)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Text(
                          'Portal terautentikasi: ${widget.jws.portalEmail ?? '-'}',
                          style: TextStyle(
                            color: context.statusColors.success,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextButton(
                          onPressed: widget.jws.isBusy
                              ? null
                              : () => widget.jws.logoutPortalAccount(),
                          child: const Text('Keluar Portal'),
                        ),
                      ],
                    )
                  else ...[
                    TextField(
                      controller: _portalEmailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email Portal Web (untuk unduh .bin terproteksi)',
                        hintText: 'customer@masjid.id',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _portalPwCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Password Portal Web'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: widget.jws.isBusy
                          ? null
                          : () async {
                              await widget.jws.setPortalUrl(_portalUrlCtrl.text);
                              try {
                                await widget.jws.loginPortalAccount(
                                  _portalEmailCtrl.text,
                                  _portalPwCtrl.text,
                                );
                                _portalPwCtrl.clear();
                                if (builderCtx.mounted) {
                                  showAppSnackBar(
                                    builderCtx,
                                    'Login Portal berhasil',
                                    isSuccess: true,
                                  );
                                }
                              } catch (e) {
                                if (builderCtx.mounted) {
                                  showAppSnackBar(
                                    builderCtx,
                                    'Login Portal gagal: $e',
                                    isError: true,
                                  );
                                }
                              }
                            },
                      icon: const Icon(Icons.login_rounded, size: 18),
                      label: const Text('Masuk Akun Portal'),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: widget.jws.isBusy
                            ? null
                            : () async {
                                await widget.jws.setPortalUrl(_portalUrlCtrl.text);
                                try {
                                  await widget.jws.checkPortalUpdates();
                                  if (builderCtx.mounted) {
                                    showAppSnackBar(builderCtx, 'Manifest portal diperbarui', isSuccess: true);
                                  }
                                } catch (e) {
                                  if (builderCtx.mounted) {
                                    showAppSnackBar(builderCtx, 'Gagal cek portal: $e', isError: true);
                                  }
                                }
                              },
                        icon: const Icon(Icons.cloud_download_rounded, size: 18),
                        label: const Text('Cek Update Portal'),
                      ),
                      OutlinedButton.icon(
                        onPressed: (widget.jws.canSync && !widget.jws.isBusy)
                            ? () async {
                                try {
                                  await widget.jws.saveEspCloudConfig(
                                    cloudUrl: _portalUrlCtrl.text.trim(),
                                    autoOta: _autoOta,
                                  );
                                  if (builderCtx.mounted) {
                                    showAppSnackBar(builderCtx, 'URL Portal disimpan ke ESP32', isSuccess: true);
                                  }
                                } catch (e) {
                                  if (builderCtx.mounted) {
                                    showAppSnackBar(builderCtx, 'Gagal: $e', isError: true);
                                  }
                                }
                              }
                            : null,
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('Simpan ke ESP32'),
                      ),
                      OutlinedButton.icon(
                        onPressed: widget.jws.isBusy
                            ? null
                            : () async {
                                await widget.jws.setPortalUrl(_portalUrlCtrl.text);
                                try {
                                  await widget.jws.pushSnapshotToPortal();
                                  if (builderCtx.mounted) {
                                    showAppSnackBar(builderCtx, 'Status perangkat disinkron ke portal', isSuccess: true);
                                  }
                                } catch (e) {
                                  if (builderCtx.mounted) {
                                    showAppSnackBar(builderCtx, 'Gagal sync: $e', isError: true);
                                  }
                                }
                              },
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: const Text('Sync Snapshot'),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Auto-OTA di ESP32 (jika WiFi STA online)'),
                    value: _autoOta,
                    onChanged: (v) => setState(() => _autoOta = v),
                  ),
                  if (info.staConnected && widget.jws.canSync)
                    OutlinedButton.icon(
                      onPressed: widget.jws.isBusy
                          ? null
                          : () async {
                              try {
                                final msg = await widget.jws.triggerEspCloudOta();
                                if (builderCtx.mounted) showAppSnackBar(builderCtx, msg, isSuccess: true);
                              } catch (e) {
                                if (builderCtx.mounted) showAppSnackBar(builderCtx, 'Cloud OTA: $e', isError: true);
                              }
                            },
                      icon: const Icon(Icons.cloud_sync_rounded),
                      label: const Text('Jalankan Cloud OTA Langsung di ESP32'),
                    ),
                  if (manifest != null) ...[
                    const Divider(height: 22),
                    Text(
                      'Status Protokol v${manifest.protocolVersion}: ${manifest.compatibilityReason}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: manifest.compatible
                            ? context.statusColors.success
                            : context.statusColors.warning,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (manifest.latestApp != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.android_rounded, color: AppTheme.primaryAmberDark),
                        title: Text('Aplikasi Terbaru: v${manifest.latestApp!.version}'),
                        subtitle: Text(
                          manifest.latestApp!.waktuRilisLokal.isNotEmpty
                              ? '${manifest.latestApp!.changelog}\nRilis: ${manifest.latestApp!.waktuRilisLokal}'
                              : manifest.latestApp!.changelog,
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: widget.jws.isBusy
                              ? null
                              : () {
                                  if (widget.onOpenAppUpdatePage != null) {
                                    widget.onOpenAppUpdatePage!();
                                  } else {
                                    Navigator.of(builderCtx).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => Scaffold(
                                          appBar: AppBar(title: const Text('Update Aplikasi OTA')),
                                          body: AppUpdatePage(jws: widget.jws),
                                        ),
                                      ),
                                    );
                                  }
                                },
                          child: const Text('Buka Update'),
                        ),
                      ),
                    if (manifest.latestFirmware != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.memory_rounded, color: AppTheme.primaryAmberDark),
                        title: Text('Firmware Terbaru: ${manifest.latestFirmware!.version}'),
                        subtitle: Text(
                          manifest.latestFirmware!.waktuRilisLokal.isNotEmpty
                              ? '${manifest.latestFirmware!.changelog}\nRilis: ${manifest.latestFirmware!.waktuRilisLokal}'
                              : manifest.latestFirmware!.changelog,
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: widget.jws.isBusy
                              ? null
                              : () async {
                                  try {
                                    await widget.jws.downloadPortalFirmwareToCache(
                                      manifest.latestFirmware!,
                                      (p) => setState(() => _progress = p),
                                    );
                                    if (builderCtx.mounted) {
                                      showAppSnackBar(
                                        builderCtx,
                                        'Firmware ${manifest.latestFirmware!.version} siap di cache',
                                        isSuccess: true,
                                      );
                                    }
                                  } catch (e) {
                                    if (builderCtx.mounted) {
                                      showAppSnackBar(builderCtx, 'Gagal unduh: $e', isError: true);
                                    }
                                  }
                                },
                          child: const Text('Cache .bin'),
                        ),
                      ),
                  ],
                  if (widget.jws.cachedFirmwarePath != null) ...[
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      onPressed: (!_uploading && widget.jws.canSync)
                          ? () => _flashPath(
                                widget.jws.cachedFirmwarePath!,
                                'Cache Portal ${widget.jws.cachedFirmwareVersion ?? ""}',
                                null,
                              )
                          : null,
                      icon: const Icon(Icons.flash_on_rounded),
                      label: Text('Flash Firmware Cached (${widget.jws.cachedFirmwareVersion}) ke ESP32'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            SectionCard(
              title: 'Update Firmware Manual (.bin Lokal)',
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
                              ? () => _flashPath(
                                    _selectedFile!.path,
                                    _selectedFile!.name,
                                    _selectedFile!.size,
                                  )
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Text(label, style: TextStyle(color: context.statusColors.textMuted)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
