import 'package:flutter/material.dart';

import '../models/jws_models.dart';
import '../state/auth_controller.dart';
import '../state/jws_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/common_widgets.dart';
import 'app_update_page.dart';

/// Halaman alur terkunci pembaruan firmware 3 langkah berbasis kapsul terenkripsi (.jwspkg).
class FirmwarePage extends StatefulWidget {
  final JwsController jws;
  final AuthController auth;
  final VoidCallback? onOpenAppUpdatePage;
  final VoidCallback? onOpenWifiPage;
  final VoidCallback? onOpenActivationPage;

  const FirmwarePage({
    super.key,
    required this.jws,
    required this.auth,
    this.onOpenAppUpdatePage,
    this.onOpenWifiPage,
    this.onOpenActivationPage,
  });

  @override
  State<FirmwarePage> createState() => _FirmwarePageState();
}

class _FirmwarePageState extends State<FirmwarePage> {
  late final TextEditingController _portalUrlCtrl;
  late final TextEditingController _portalEmailCtrl;
  late final TextEditingController _portalPwCtrl;
  bool _autoOta = false;
  bool _autoOtaInitialized = false;

  bool _downloading = false;
  bool _uploading = false;
  double _progress = 0.0;
  String _statusText = '';

  @override
  void initState() {
    super.initState();
    _portalUrlCtrl = TextEditingController(text: widget.jws.portalUrl);
    _portalEmailCtrl = TextEditingController(text: widget.jws.portalEmail ?? '');
    _portalPwCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _portalUrlCtrl.dispose();
    _portalEmailCtrl.dispose();
    _portalPwCtrl.dispose();
    super.dispose();
  }

  Future<void> _downloadFirmware(PortalReleaseSummary fw) async {
    await widget.jws.setPortalUrl(_portalUrlCtrl.text);
    setState(() {
      _downloading = true;
      _progress = 0.0;
      _statusText = 'Mengunduh kapsul terenkripsi ${fw.version}...';
    });
    try {
      await widget.jws.downloadPortalFirmwareToCache(fw, (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = 1.0;
        _statusText =
            'Kapsul ${fw.version} tersimpan aman di brankas privat aplikasi.';
      });
      showAppSnackBar(
        context,
        'Kapsul ${fw.version} terverifikasi dan siap dipasang (Langkah 2 -> 3).',
        isSuccess: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _statusText = 'Gagal mengunduh kapsul: $e';
      });
      showAppSnackBar(context, 'Gagal mengunduh firmware: $e', isError: true);
    }
  }

  Future<void> _flashVaultCapsule() async {
    final ver = widget.jws.cachedFirmwareVersion ?? 'Baru';
    final verCode = widget.jws.cachedFirmwareVersionCode ?? 0;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mulai Update Firmware JWS?'),
        content: Text(
          'Kapsul Terenkripsi: $ver (kode $verCode)\n'
          'Target Perangkat: ${widget.jws.deviceInfo.deviceId.isNotEmpty ? widget.jws.deviceInfo.deviceId : widget.jws.ipAddress}\n\n'
          'Pastikan daya listrik ESP32 stabil hingga perangkat selesai restart.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Pasang')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() {
      _uploading = true;
      _progress = 0.0;
      _statusText = 'Mengirim kapsul terenkripsi ke ${widget.jws.ipAddress}...';
    });
    try {
      await widget.jws.uploadCachedFirmwareOta((p) {
        if (!mounted) return;
        setState(() {
          _progress = p;
          _statusText = p >= 0.99
              ? 'ESP32 memverifikasi HMAC, mendekripsi & menulis flash...'
              : 'Mengirim ${(p * 100).toStringAsFixed(0)}%';
        });
      });
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _progress = 1.0;
        _statusText = 'Pembaruan berhasil! ESP32 sedang restart otomatis.';
      });
      showAppSnackBar(
        context,
        'Firmware berhasil diperbarui. ESP32 restart...',
        isSuccess: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _statusText = 'Gagal memperbarui firmware: $e';
      });
      showAppSnackBar(context, 'Update OTA gagal: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.auth.canManageSystem) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.security_rounded, size: 52, color: context.statusColors.danger),
              const SizedBox(height: 12),
              const Text(
                'Akses ditolak. Update Firmware JWS hanya untuk Admin atau Manager.',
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
        final jws = widget.jws;
        final info = jws.deviceInfo;
        final terhubung = jws.isConnected && jws.isDataLoaded;
        final teraktivasi = terhubung && info.isLicensed;

        if (!_autoOtaInitialized && jws.isDataLoaded) {
          _autoOta = info.autoOta;
          if (info.cloudUrl.isNotEmpty) {
            _portalUrlCtrl.text = info.cloudUrl;
          }
          _autoOtaInitialized = true;
        }

        final manifest = jws.portalManifest;
        final latestFw = manifest?.latestFirmware;
        final step1Done = jws.hasValidFirmwareCapsule;
        final step2Done = teraktivasi;
        final pcbSesuai = !step1Done || !step2Done || jws.isCachedFirmwareCompatibleWithDevice();

        final cachedCode = jws.cachedFirmwareVersionCode;
        final isSameVersion =
            step1Done && step2Done && cachedCode != null && cachedCode == info.versionCode;
        final isOlderVersion =
            step1Done && step2Done && cachedCode != null && cachedCode < info.versionCode;
        final canFlashNow =
            !_uploading && !_downloading && step1Done && step2Done && pcbSesuai && !isSameVersion && !isOlderVersion;

        final isAlreadyInVault =
            latestFw != null && step1Done && jws.cachedFirmwareSha256 == latestFw.sha256;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SectionCard(
                      title: 'Alur Aman Update Firmware JWS',
                      subtitle:
                          'Kapsul terenkripsi JWSPKG01 diunduh saat online ke brankas privat aplikasi, lalu dipasang offline ke perangkat.',
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          StatusPill(
                            label: '1. Unduh Paket',
                            color: step1Done
                                ? builderCtx.statusColors.success
                                : AppTheme.primaryAmberDark,
                            icon: step1Done ? Icons.check_circle_rounded : Icons.cloud_download_rounded,
                          ),
                          StatusPill(
                            label: '2. WiFi & Lisensi',
                            color: step2Done
                                ? builderCtx.statusColors.success
                                : builderCtx.statusColors.warning,
                            icon: step2Done ? Icons.verified_user_rounded : Icons.wifi_rounded,
                          ),
                          StatusPill(
                            label: '3. Pasang ke ESP32',
                            color: isSameVersion
                                ? builderCtx.statusColors.success
                                : (canFlashNow
                                    ? builderCtx.statusColors.info
                                    : builderCtx.statusColors.textMuted),
                            icon: isSameVersion ? Icons.verified_rounded : Icons.system_update_rounded,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SectionCard(
                      title: 'Langkah 1 — Unduh Firmware dari Portal (Online Internet)',
                      subtitle:
                          'Pastikan HP terhubung internet/WiFi rumah. Berkas disimpan terenkripsi & tidak dapat dibuka manual.',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _portalUrlCtrl,
                            decoration: const InputDecoration(
                              labelText: 'URL Web Portal',
                              hintText: 'https://jws.aljannah.my.id',
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (jws.isPortalLoggedIn)
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Text(
                                  'Akun Portal aktif: ${jws.portalEmail ?? '-'}',
                                  style: TextStyle(
                                    color: builderCtx.statusColors.success,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextButton(
                                  onPressed: jws.isBusy
                                      ? null
                                      : () => jws.logoutPortalAccount(),
                                  child: const Text('Keluar Portal'),
                                ),
                              ],
                            )
                          else ...[
                            TextField(
                              controller: _portalEmailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'Email Portal Web (untuk autentikasi unduhan)',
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
                              onPressed: jws.isBusy
                                  ? null
                                  : () async {
                                      await jws.setPortalUrl(_portalUrlCtrl.text);
                                      try {
                                        await jws.loginPortalAccount(
                                          _portalEmailCtrl.text,
                                          _portalPwCtrl.text,
                                        );
                                        _portalPwCtrl.clear();
                                        if (builderCtx.mounted) {
                                          showAppSnackBar(
                                            builderCtx,
                                            'Login Portal Web berhasil',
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
                          FilledButton.tonalIcon(
                            onPressed: (jws.isBusy || _downloading || _uploading)
                                ? null
                                : () async {
                                    await jws.setPortalUrl(_portalUrlCtrl.text);
                                    try {
                                      await jws.checkPortalUpdates();
                                      if (builderCtx.mounted) {
                                        showAppSnackBar(
                                          builderCtx,
                                          'Daftar rilis Portal berhasil dimuat',
                                          isSuccess: true,
                                        );
                                      }
                                    } catch (e) {
                                      if (builderCtx.mounted) {
                                        showAppSnackBar(
                                          builderCtx,
                                          'Gagal mengecek Portal (pastikan HP online): $e',
                                          isError: true,
                                        );
                                      }
                                    }
                                  },
                            icon: const Icon(Icons.cloud_sync_rounded, size: 18),
                            label: const Text('Cek Rilis Firmware Terbaru'),
                          ),
                          if (latestFw != null) ...[
                            const Divider(height: 22),
                            _InfoRow('Rilis Server', '${latestFw.version} (kode ${latestFw.versionCode})'),
                            _InfoRow(
                              'Target PCB',
                              latestFw.pcbType == 'all'
                                  ? 'Semua Tipe PCB (A-D)'
                                  : 'PCB Tipe ${latestFw.pcbType}',
                            ),
                            _InfoRow(
                              'Ukuran Kapsul',
                              '${(latestFw.sizeBytes / 1024).toStringAsFixed(1)} KB',
                            ),
                            if (latestFw.waktuRilisLokal.isNotEmpty)
                              _InfoRow('Waktu Rilis', latestFw.waktuRilisLokal),
                            const SizedBox(height: 6),
                            Text(
                              latestFw.changelog,
                              style: Theme.of(builderCtx).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 10),
                            FilledButton.icon(
                              onPressed: (jws.isBusy || _downloading || _uploading || isAlreadyInVault)
                                  ? null
                                  : () => _downloadFirmware(latestFw),
                              icon: Icon(
                                isAlreadyInVault
                                    ? Icons.verified_rounded
                                    : Icons.downloading_rounded,
                              ),
                              label: Text(
                                isAlreadyInVault
                                    ? 'Sudah Diunduh di Brankas'
                                    : 'Unduh Kapsul Firmware ke Brankas',
                              ),
                            ),
                          ],
                          if (manifest?.latestApp != null && jws.hasAppUpdateAvailable) ...[
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () {
                                if (widget.onOpenAppUpdatePage != null) {
                                  widget.onOpenAppUpdatePage!();
                                } else {
                                  Navigator.of(builderCtx).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => Scaffold(
                                        appBar: AppBar(title: const Text('Update Aplikasi OTA')),
                                        body: AppUpdatePage(jws: jws),
                                      ),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.android_rounded, size: 18),
                              label: Text('Update Aplikasi v${manifest!.latestApp!.version} Tersedia'),
                            ),
                          ],
                          if (step1Done) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: builderCtx.statusColors.success.withValues(alpha: 0.12),
                                border: Border.all(
                                  color: builderCtx.statusColors.success.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.lock_rounded, color: builderCtx.statusColors.success),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Brankas Terisi: ${jws.cachedFirmwareVersion} (kode ${jws.cachedFirmwareVersionCode ?? '-'})'
                                      '\nKapsul terenkripsi siap dikirim offline.',
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: (_uploading || _downloading)
                                        ? null
                                        : () => jws.clearCachedFirmwareVault(),
                                    child: const Text('Hapus'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SectionCard(
                      title: 'Langkah 2 — Pindah ke WiFi Perangkat & Verifikasi Lisensi',
                      subtitle:
                          'Setelah paket berada di brankas, sambungkan HP ke WiFi AP perangkat JWS.',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _InfoRow(
                            'WiFi Tersambung',
                            jws.connectedSsid ?? 'Belum tersambung ke WiFi JWS',
                          ),
                          _InfoRow(
                            'Koneksi Perangkat',
                            terhubung
                                ? 'Terhubung (${jws.ipAddress})'
                                : 'Belum tersambung ke ESP32',
                          ),
                          _InfoRow(
                            'Status Lisensi',
                            !terhubung
                                ? 'Menunggu koneksi ESP32'
                                : (info.isLicensed
                                    ? 'Aktif (${info.licenseTier})'
                                    : 'Terkunci (Butuh Aktivasi)'),
                          ),
                          if (terhubung) ...[
                            _InfoRow('Device ID', info.deviceId.isNotEmpty ? info.deviceId : '-'),
                            _InfoRow('Versi Aktif', '${info.version} (kode ${info.versionCode})'),
                            _InfoRow('Tipe PCB', 'PCB Tipe ${info.pcbConfig}'),
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: widget.onOpenWifiPage,
                                icon: const Icon(Icons.wifi_rounded, size: 18),
                                label: Text(terhubung ? 'Ganti WiFi' : 'Sambungkan WiFi JWS'),
                              ),
                              if (jws.canSync)
                                FilledButton.tonalIcon(
                                  onPressed: (jws.isBusy || _uploading)
                                      ? null
                                      : () async {
                                          try {
                                            await jws.syncAll();
                                          } catch (e) {
                                            if (builderCtx.mounted) {
                                              showAppSnackBar(
                                                builderCtx,
                                                'Gagal membaca perangkat: $e',
                                                isError: true,
                                              );
                                            }
                                          }
                                        },
                                  icon: const Icon(Icons.refresh_rounded, size: 18),
                                  label: const Text('Cek Ulang Perangkat'),
                                ),
                              if (terhubung && !info.isLicensed && widget.onOpenActivationPage != null)
                                FilledButton.icon(
                                  onPressed: widget.onOpenActivationPage,
                                  icon: const Icon(Icons.key_rounded, size: 18),
                                  label: const Text('Aktivasi Lisensi'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SectionCard(
                      title: 'Langkah 3 — Pasang Kapsul Firmware ke ESP32',
                      subtitle:
                          'Pembaruan hanya berasal dari brankas terenkripsi terverifikasi (tidak ada pemilihan .bin bebas).',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!step1Done)
                            Text(
                              '• Lengkapi Langkah 1 terlebih dahulu untuk mengunduh kapsul terenkripsi.',
                              style: TextStyle(color: builderCtx.statusColors.textMuted),
                            )
                          else if (!step2Done)
                            Text(
                              '• Lengkapi Langkah 2: sambungkan HP ke WiFi perangkat JWS & pastikan lisensi aktif.',
                              style: TextStyle(color: builderCtx.statusColors.warning),
                            )
                          else if (!pcbSesuai)
                            Text(
                              '• Kapsul untuk PCB Tipe ${jws.cachedFirmwarePcbMask} tidak cocok dengan perangkat (PCB ${info.pcbConfig}).',
                              style: TextStyle(
                                color: builderCtx.statusColors.danger,
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          else if (isSameVersion)
                            Text(
                              '✓ Perangkat JWS sudah menjalankan firmware versi ${info.version} (kode ${info.versionCode}).',
                              style: TextStyle(
                                color: builderCtx.statusColors.success,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          else if (isOlderVersion)
                            Text(
                              '• Versi kapsul (${jws.cachedFirmwareVersion}) lebih lama daripada firmware perangkat (${info.version}).',
                              style: TextStyle(color: builderCtx.statusColors.warning),
                            )
                          else
                            Text(
                              'Siap dipasang: ${jws.cachedFirmwareVersion} (kode ${jws.cachedFirmwareVersionCode}) -> menggantikan ${info.version}.',
                              style: TextStyle(
                                color: builderCtx.statusColors.success,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: canFlashNow ? _flashVaultCapsule : null,
                            icon: const Icon(Icons.system_update_rounded),
                            label: Text(
                              isSameVersion
                                  ? 'Firmware Sudah Terbaru'
                                  : 'Mulai Update Firmware JWS',
                            ),
                          ),
                          if (_downloading || _uploading || _statusText.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            LinearProgressIndicator(
                              value: (_downloading || _uploading)
                                  ? _progress
                                  : (_progress == 1 ? 1 : 0),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _statusText,
                              textAlign: TextAlign.center,
                              style: Theme.of(builderCtx).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (teraktivasi) ...[
                      const SizedBox(height: 14),
                      SectionCard(
                        title: 'Diagnostik & Cloud OTA Langsung (Mode STA)',
                        subtitle:
                            'Aktif jika ESP32 sudah tersambung ke WiFi router masjid yang memiliki internet.',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _InfoRow('Uptime', info.formattedUptime),
                            _InfoRow(
                              'Free Heap',
                              '${(info.freeHeapBytes / 1024).toStringAsFixed(1)} KB',
                            ),
                            _InfoRow(
                              'Flash Size',
                              '${(info.flashSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB',
                            ),
                            _InfoRow(
                              'WiFi Router (STA)',
                              info.staConnected ? 'Terhubung' : 'Offline (Mode AP)',
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Auto-OTA di ESP32 saat Mode STA online'),
                              value: _autoOta,
                              onChanged: (v) => setState(() => _autoOta = v),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: jws.isBusy
                                      ? null
                                      : () async {
                                          try {
                                            await jws.saveEspCloudConfig(
                                              cloudUrl: _portalUrlCtrl.text.trim(),
                                              autoOta: _autoOta,
                                            );
                                            if (builderCtx.mounted) {
                                              showAppSnackBar(
                                                builderCtx,
                                                'Pengaturan Cloud OTA disimpan ke ESP32',
                                                isSuccess: true,
                                              );
                                            }
                                          } catch (e) {
                                            if (builderCtx.mounted) {
                                              showAppSnackBar(
                                                builderCtx,
                                                'Gagal menyimpan: $e',
                                                isError: true,
                                              );
                                            }
                                          }
                                        },
                                  icon: const Icon(Icons.save_outlined, size: 18),
                                  label: const Text('Simpan URL Cloud ke ESP32'),
                                ),
                                if (info.staConnected)
                                  FilledButton.tonalIcon(
                                    onPressed: jws.isBusy
                                        ? null
                                        : () async {
                                            try {
                                              final msg = await jws.triggerEspCloudOta();
                                              if (builderCtx.mounted) {
                                                showAppSnackBar(builderCtx, msg, isSuccess: true);
                                              }
                                            } catch (e) {
                                              if (builderCtx.mounted) {
                                                showAppSnackBar(
                                                  builderCtx,
                                                  'Cloud OTA gagal: $e',
                                                  isError: true,
                                                );
                                              }
                                            }
                                          },
                                    icon: const Icon(Icons.cloud_download_rounded, size: 18),
                                    label: const Text('Jalankan Cloud OTA di ESP32'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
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
